extends RefCounted

## L3（联动层）：正式合并初设的共享动作链 —— 地面战斗子链（§9 九步 + §8.1 突袭）。
##
## 判据全在 L1：`scripts/rules/series/actions/combat_actions.gd`（九步、地形列、CRT、补给账本）
## 与 `overrun_actions.gd`（突袭）。本层只做四件事，一条规则都不复制：
##   1. 把合并视图装成 L1 战斗认的 `state`：单位归一（`merged_unit_view.gd`）+ 步数/印刷 RE +
##      `attacked`（本阶段已攻格）+ `phaseStartOrigins`（本阶段开始时的所在格，§8.1 同堆判据）+
##      三组地面天气；并就地按印面判 `attackCapable`（炮兵与 HQ 不作攻方参战，§9.1/§9.2）；
##   2. 把合并封版盘面装成 `board`：`cells`（带 `terrainsPresent`）、`neighbors`、`edgeOf`
##      （格边河档，`minor`/`major`/`lake`）、`cost`（三作印面 TEC 取费）、`features`
##      （#239 `merged_combat_terrain.gd` 归一后的战斗地形表）；
##   3. 转发 `declare`/`preview`/`choose_terrain`/`roll`/`settle`/`choose_retreat_path`/`advance`
##      与突袭三入口，把 patch 按「合并盘面真实字段」回灌（见 `_write_back`）；
##   4. 阶段切换时清 `attacked` 并重记 `phaseStartOrigins`（`phase_begin`，由 `merged_campaign.gd`
##      的 `_set_cursor` 调用）。
##
## 尚未接的部分（按拒绝码显式挡住，不猜规则）：
##   专规战斗修正（`combatModifier`）/ 守方选项强制（`combatOptionOverride`）/ 突袭专规禁项
##   （`overrunRefusal`）三处回调——三作合并数据里还没有这些专规判据，回调一律不给，
##   于是 L1 走通规口径；日后某作专规给出判据时由本层补回调，L1 不动。

const Result := preload("res://scripts/core/result.gd")
const Combat := preload("res://scripts/rules/series/actions/combat_actions.gd")
const OverrunActions := preload("res://scripts/rules/series/actions/overrun_actions.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const StandardContext := preload("res://scripts/rules/series/standard_context.gd")
const StandardProfiles := preload("res://scripts/rules/series/standard_profiles.gd")
const MergedBarrage := preload("res://works/linked-campaigns/runtime/merged_barrage.gd")
const MergedPhase := preload("res://works/linked-campaigns/rules/merged_phase.gd")
const MergedUnitView := preload("res://works/linked-campaigns/rules/merged_unit_view.gd")
const MergedTec := preload("res://works/linked-campaigns/rules/merged_tec.gd")
const MergedBoard := preload("res://works/linked-campaigns/rules/merged_board.gd")
const MergedCombatTerrain := preload("res://works/linked-campaigns/rules/merged_combat_terrain.gd")
const LinkBoard := preload("res://works/linked-campaigns/data/board.gd")

const ATTACKED_KEY := "attacked"
const ORIGINS_KEY := "phaseStartOrigins"
## L1 `combat_actions.gd::RESOLUTION_STATE_KEYS` 的同一批键：结算 patch 只会带这些。
const RESOLUTION_KEYS := ["pending", "attacked", "deadPile", "control", "dumps", "rng",
	"airBases", "hedgehogs"]
## 战斗可以改动的盘面单位字段：恰好是「印面状态」那一层，`state_for` 补的派生键（`printedSteps`、
## `attackCapable`、`stats` 副本…）一律不写回，免得存档膨胀并与其它路径的条目形状打架。
## `internalStocks`（§12.10 战斗内部库存）也属盘面状态：L1 扣减后把单位置 `low`/`exhausted`，
## 必须随合并盘面写回，否则下一场战斗仍按满库存放行、存档也丢等级。
const UNIT_WRITE_KEYS := ["hex", "steps", "stepsLost", "mode", "disorganized", "exploit",
	"released", "lastAttack", "usedRe", "reduced", "internalStocks"]
## 不作攻方参战的编制档（§9.1：炮兵只炮击；§9.2：HQ 不计入攻方战力）。
const NON_ATTACK_KINDS := ["hq", "air-army-hq", "luftflotte-hq"]
const GROUND_WEATHER := ["dry", "mud", "freeze", "ice"]

## `features_of` 的一次性缓存（同 mapId+openingId 的战斗地形表）。三作 TEC 归一约几十毫秒，
## 逐件 `candidate` 会调用上千次，缓存后只剩一次 build。
static var _features_key := ""
static var _features_cache := {}
static var _defs_key := ""
static var _defs_cache := {}


## 阶段开始：清本阶段已攻格，并记下各单位此刻所在格（§8.1「一起突袭的攻方须本阶段开始时就同堆」）。
## 实现在 `merged_phase.gd`（阶段窗口的纯判定，且避免 `merged_campaign → 本文件 → merged_barrage →
## merged_campaign` 的 preload 环）；这里只留同名入口给外部与用例转调。
static func phase_begin(game: Dictionary) -> void:
	MergedPhase.begin_combat_window(game)


## 本阶段已攻击的格（只读，供共享 UI 置灰）。
static func attacked_hexes(game: Dictionary) -> Array:
	var attacked: Dictionary = game.get(ATTACKED_KEY, {}) if game.get(ATTACKED_KEY) is Dictionary else {}
	var out: Array = []
	for raw_key: Variant in attacked.keys():
		var parts := str(raw_key).split(":")
		var hex := str(parts[1]) if parts.size() >= 2 else ""
		if hex != "" and not out.has(hex):
			out.append(hex)
	return out


## 合并状态 → L1 战斗上下文。`features` 传 `#239` 归一后的 `features`（缺省则不给地形表，
## 此时 L1 按「没有地形行」处理：地形列 ×1，只有格边河流仍按印面取值）。
static func context(game: Dictionary, side: String, features: Dictionary = {}) -> Dictionary:
	var resolved := features if not features.is_empty() else features_of(game)
	# 单位走 `state_for` 那一份（它按印面 RE 补 `printedSteps`/`steps`）：L1 的 `_take_steps_work`
	# 只在 `steps` 上扣，若这里换成 `units_of` 的原始件（无 `steps`），吃损会静默扣 0 步。
	var state := MergedBarrage.state_for(game, {"units": MergedUnitView.units_of(game)}, side)
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	_mark_attack_capable(units)
	# 两个战斗窗口键要**深拷贝**进 state：`Support.state_of` 的工作副本只复制 state 这一层，
	# 若这里放的是 `game` 里的同一个字典，L1 在 work 上改 `attacked` 就会连带改到 `game`，
	# `patch_from_work` 比较「原值 vs 工作值」时两者恒等，于是 `stateSets.attacked` 永远不进 patch。
	state[ATTACKED_KEY] = _dict(game.get(ATTACKED_KEY)).duplicate(true)
	state[ORIGINS_KEY] = _dict(game.get(ORIGINS_KEY)).duplicate(true)
	state["weather"] = {"ground": _weather_ground_of(game, "")}
	var raw: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = raw.get("hexes", {}) if raw.get("hexes") is Dictionary else {}
	var tables := MergedTec.charts(game.get("mergedTec", {}) if game.get("mergedTec") is Dictionary else {})
	var edge_of := func(from: String, to: String) -> Dictionary:
		return _edge_river(raw, from, to)
	var cost := func(from: String, to: String, mobility: String) -> Variant:
		return _step_cost(game, tables, raw, hexes, from, to, mobility)
	var is_source := func(_hex: String, _owner: String) -> bool: return false
	var ctx := MergedBarrage.context(game, {"units": units}, side,
		{"features": resolved, "edgeOf": edge_of, "cost": cost, "isSource": is_source})
	ctx["state"] = state
	ctx[ORIGINS_KEY] = state[ORIGINS_KEY]
	# 印面 AR/炮击：`merged_barrage.gd` 的 `unitStats` 只认 `attack`/`artRange`/`barrage` 这组扁平键
	# （第三冬归一口径），TFB/克里米亚的印面件把值印在 `stats.front.A`/`A`/`AR` 上，走它一律得 0，
	# 于是 `can_attack` 的第 6 条会把全部 TFB/克里米亚件判成不能攻击。战斗链自带一套认两种方言的
	# 归一（`unit_stats_of`）来覆盖，不动共用炮击链。
	ctx["unitStats"] = func(unit: Dictionary) -> Dictionary: return unit_stats_of(unit)
	# 定义表同理：L1 `_strength` 读 `definition.factors[mode].attack` 与 `definition.classes.combatClass`，
	# 合并层的 `openingUnitDefinitions` 只有印面 `stats`（无 factors/classes），不补会一律算 0 战力。
	ctx["definitions"] = definitions_of(game)
	return ctx


## L1 动作层定义（含 `factors`/`classes`/`bracketed`/`antiTank`）：把合并层各作的印面 `stats`
## 先折成 `StandardProfiles.definition()` 认的 `front`/`back` 形状，再交给它生成，最后补回
## 名称/编制/是否战斗单位这些合并层字段。同开局结果不变，按 mapId+openingId 缓存。
static func definitions_of(game: Dictionary) -> Dictionary:
	var key := "%s|%s" % [str(game.get("mapId", "")), str(game.get("openingId", ""))]
	if key == _defs_key and not _defs_cache.is_empty():
		return _defs_cache
	var base: Dictionary = game.get("openingUnitDefinitions", {}) \
		if game.get("openingUnitDefinitions") is Dictionary else {}
	var out := {}
	for raw_id: Variant in base.keys():
		var id := str(raw_id)
		var source: Variant = base[raw_id]
		if not source is Dictionary:
			continue
		var def: Dictionary = source
		var stats: Dictionary = def.get("stats", {}) if def.get("stats") is Dictionary else {}
		var profile := _profile_for_standard(stats)
		var derived := StandardProfiles.definition(profile,
			{"id": id, "category": str(profile.get("combat_category", ""))})
		derived["name"] = str(def.get("name", ""))
		derived["kind"] = str(def.get("kind", ""))
		derived["combat"] = bool(def.get("combat", false))
		derived["side"] = str(def.get("side", ""))
		out[id] = derived
	_defs_key = key
	_defs_cache = out
	return out


## 印面 `stats` → `StandardProfiles.definition()` 认的档案：已有 `front`/`back` 的原样（TFB/克里米亚），
## 第三冬的扁平件（`attack`/`artRange`/`move`/`barrage`/`range`）折成同一形状。
static func _profile_for_standard(stats: Dictionary) -> Dictionary:
	if stats.get("front") is Dictionary:
		var copy: Dictionary = stats.duplicate(true)
		if not copy.has("bracketed"):
			copy["bracketed"] = false
		return copy
	var face := {
		"A": stats.get("attack", 0),
		"AR": stats.get("artRange", 0),
		"MA": stats.get("move", 0),
		"barrage": stats.get("barrage", 0),
		"range": stats.get("range", 0),
		"air_combat": stats.get("airCombat", 0),
		"bombing": stats.get("bombing", 0),
	}
	return {
		"front": face.duplicate(true),
		"back": face.duplicate(true),
		"combat_category": str(stats.get("combatClass", stats.get("category", ""))),
		"bracketed": bool(stats.get("defensiveOnly", false)),
		"antiTank": stats.get("antiTank", 0),
		"abilities": stats.get("abilities", []),
		"name": str(stats.get("id", "")),
	}


## 印面战斗值归一（两种方言）：
##   · 第三冬：`stats.attack`/`artRange`/`barrage`/`range`（已扁平）；
##   · TFB/克里米亚：`stats.front.A`（战斗面 A）/`AR`/`barrage`/`range`，移动面在 `stats.back`。
## `ar` 只取**不带括号**的 A 值（括号值按 §9.4a 只作防御用，攻方 AR 记 0）；`canAttack` 仍按
## 「印面有 A 值」放行，因为守方算术要用到括号值参与的那一侧。
static func unit_stats_of(unit: Dictionary) -> Dictionary:
	var printed := printed_values(unit)
	var combat_face: Dictionary = printed.get("combatFace", {}) \
		if printed.get("combatFace") is Dictionary else {}
	var ar := int(_num(combat_face.get("ar", 0)))
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		printed_re = 1.0
	var steps := MergedBarrage.printed_steps(printed_re)
	var effect := Modes.ground_mode_effect(StandardContext.mode_state(unit))
	return {
		"ar": ar,
		"canAttack": bool(printed.get("hasAr", false)),
		"canBarrage": bool(effect.get("canBarrage", true)) and _num(combat_face.get("barrage", 0)) > 0.0,
		"barrage": _num(combat_face.get("barrage", 0)),
		"range": int(_num(combat_face.get("range", 0))),
		"printedRe": printed_re,
		"remainingSteps": maxi(0, steps - int(unit.get("stepsLost", 0))),
		"usedRe": int(unit.get("usedRe", 0)),
		"independentRe": bool(unit.get("independentRe", false)),
		"barrageFactor": float(effect.get("barrageFactor", 1.0)),
	}


## 印面六值（A / AR / barrage / range）按面取：战斗面（`stats` 扁平或 `stats.front`）优先，
## 移动面（`stats.back`）只在 `mode=="move"` 时用。`A` 带括号即 `defensiveOnly`。
static func printed_values(unit: Dictionary) -> Dictionary:
	var stats: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
	var moving := str(unit.get("mode", "combat")) == "move" or bool(unit.get("moveMode", false))
	var face: Dictionary = stats
	if moving and stats.get("back") is Dictionary:
		face = stats.get("back")
	elif stats.get("front") is Dictionary:
		face = stats.get("front")
	var raw_a: Variant = face.get("A", null)
	if raw_a == null:
		raw_a = stats.get("attack", null)
	var raw_ar: Variant = face.get("AR", null)
	if raw_ar == null:
		raw_ar = stats.get("artRange", null)
	var text := str(raw_a).strip_edges() if raw_a != null else ""
	var bracketed := text.begins_with("(") and text.ends_with(")")
	var value := _num(text.trim_prefix("(").trim_suffix(")"))
	return {
		"combatFace": {
			"ar": 0.0 if bracketed else value,
			"barrage": _num(face.get("barrage", stats.get("barrage", 0))),
			"range": _num(face.get("range", stats.get("range", 0))),
		},
		"artRange": _num(str(raw_ar).trim_prefix("(").trim_suffix(")")),
		"hasAr": raw_a != null,
		"defensiveOnly": bracketed,
	}


## 战斗地形表：`game.mergedCombatTerrain` 是三作注入包（不是表本身），要经 `#239`
## `merged_combat_terrain.gd::build` 归一成 `features`。同开局结果不变，按 mapId+openingId 缓存，
## 免得逐件 `candidate` 反复解析三作 TEC。
static func features_of(game: Dictionary) -> Dictionary:
	var key := "%s|%s" % [str(game.get("mapId", "")), str(game.get("openingId", ""))]
	if key == _features_key and not _features_cache.is_empty():
		return _features_cache
	var built := MergedCombatTerrain.build(_dict(game.get("mergedCombatTerrain")))
	var features: Dictionary = built.get("features", {}) if built.get("features") is Dictionary else {}
	_features_key = key
	_features_cache = features
	return features


## 印面判「能否作攻方参战」：`combat` 为真、战斗面 A 值不带括号且 > 0（`printed_values`），
## 再排除炮兵编制（§9.1 只走炮击）与 HQ（§9.2 不计入攻方战力）。
## 守方参战不受此限——L1 `declare` 收守方只认 `combat`，不看本键，所以这里只改 state 副本。
static func _mark_attack_capable(units: Dictionary) -> void:
	for raw_id: Variant in units.keys():
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		var row: Dictionary = unit
		var printed := printed_values(row)
		var face: Dictionary = printed.get("combatFace", {})
		row["bracketed"] = bool(printed.get("defensiveOnly", false))
		var capable := bool(row.get("combat", false)) and _num(face.get("ar", 0)) > 0.0
		if _num(face.get("barrage", 0)) > 0.0 or _is_hq(row):
			capable = false
		row["attackCapable"] = capable


## HQ 判据不在 `kind` 一处：第三冬写 `kind`/`hqKind`，TFB/克里米亚只带 `combatCategory=="hq"`
## （与 `merged_unit_view.gd` 归一 `headquarters` 时同一口径）。
static func _is_hq(row: Dictionary) -> bool:
	if NON_ATTACK_KINDS.has(str(row.get("kind", ""))):
		return true
	if str(row.get("hqKind", "")) != "":
		return true
	return _is_hq_definition(row.get("stats", {}))


static func _is_hq_definition(stats: Variant) -> bool:
	if not stats is Dictionary:
		return false
	var row: Dictionary = stats
	if NON_ATTACK_KINDS.has(str(row.get("kind", ""))):
		return true
	if str(row.get("combatCategory", "")) == "hq":
		return true
	if str(row.get("hqKind", "")) != "":
		return true
	var front: Variant = row.get("front", null)
	if front is Dictionary:
		return str((front as Dictionary).get("combatCategory", "")) == "hq"
	return false


## 「哪些单位能打这一格」：一次建上下文，先按「在目标格或其一环邻格」预筛，再逐件判。
## 不做预筛就要对全部约 1500 件各跑一次 `candidate`（内含全场单位扫描），逐格点击会卡死；
## 预筛后真正进判据的通常不到二十件。
static func candidates(game: Dictionary, side: String, target: String,
		features: Dictionary = {}) -> Array:
	return candidates_with(context(game, side, features), target)


## 同上，但复用已建好的上下文（逐个目标格点选时只建一次 `board`/燃料网）。
static func candidates_with(ctx: Dictionary, target: String) -> Array:
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var near := {target: true}
	for raw: Variant in _ring_of(board, target):
		near[str(raw)] = true
	var units: Dictionary = ctx.get("state", {}).get("units", {})
	var out: Array = []
	for raw_id: Variant in units.keys():
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		if not near.has(str((unit as Dictionary).get("hex", ""))):
			continue
		if Combat.candidate(ctx, str(raw_id), target):
			out.append(str(raw_id))
	return out


## 本阶段可打的目标格（视图入口用，只读）：先按「我方可参战件所在格 + 一环」收窄候选格，
## 再对每格跑一次 `candidates_with` 过滤，最后按格号排序。每行 `{hex, defenders, candidates}`
## （守方件数 / 可参战攻方件数）；已攻格（§9.1 一格一阶段只能打一次）不进列表。
static func targets(game: Dictionary, side: String, features: Dictionary = {}) -> Array:
	var ctx := context(game, side, features)
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var state: Dictionary = ctx.get("state", {}) if ctx.get("state") is Dictionary else {}
	var units: Dictionary = state.get("units", {}) if state.get("units") is Dictionary else {}
	var ours := {}
	for raw_id: Variant in units.keys():
		var raw_unit: Variant = units[raw_id]
		if not raw_unit is Dictionary:
			continue
		var unit: Dictionary = raw_unit
		if str(unit.get("side", "")) != side or not bool(unit.get("attackCapable", false)):
			continue
		var from := str(unit.get("hex", ""))
		if from == "":
			continue
		ours[from] = true
		for raw_near: Variant in _ring_of(board, from):
			ours[str(raw_near)] = true
	var done := {}
	for raw_done: Variant in attacked_hexes(game):
		done[str(raw_done)] = true
	var out: Array = []
	for raw_hex: Variant in ours.keys():
		var hex := str(raw_hex)
		if done.has(hex):
			continue
		var defenders := 0
		for raw_other: Variant in units.keys():
			var other: Variant = units[raw_other]
			if not other is Dictionary:
				continue
			if str((other as Dictionary).get("side", "")) == side:
				continue
			if str((other as Dictionary).get("hex", "")) != hex:
				continue
			if bool((other as Dictionary).get("combat", false)):
				defenders += 1
		if defenders == 0:
			continue
		var ids := candidates_with(ctx, hex)
		if ids.is_empty():
			continue
		out.append({"hex": hex, "defenders": defenders, "candidates": ids.size()})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("hex", "")) < str(b.get("hex", "")))
	return out


## 一环邻格：`StandardContext.build_board` 收到的 `neighbors` 是「hex → 数组」字典，
## 但共用契约也允许传回调，两种都要认。
static func _ring_of(board: Dictionary, hex: String) -> Array:
	var raw: Variant = board.get("neighbors")
	if raw is Dictionary:
		var row: Variant = (raw as Dictionary).get(hex, [])
		return row if row is Array else []
	if raw is Callable:
		var called: Variant = (raw as Callable).call(hex)
		return called if called is Array else []
	return []


## 单件判据（已建好的上下文；UI 逐格点时用 `candidates` 批量入口）。
static func candidate(ctx: Dictionary, unit_id: String, target: String) -> bool:
	return Combat.candidate(ctx, unit_id, target)


## 宣布战斗（只读，返回参战名单、补给方案与九步流程）。
static func declare(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	return Combat.declare(context(game, side, features), _ids(action), _hex(action))


## 宣布步的只读预览：不给战力比以外的战果（战雾口径由 UI 决定怎么显示）。
static func preview(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	return Combat.preview(context(game, side, features), _ids(action), _hex(action),
		bool(action.get("defenseSupplied", false)))


## §9.4b/§9.4c：守方整场选一种格内地形，每条攻方来向再选格内地形或所跨格边河流。
static func choose_terrain(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var terrains: Dictionary = action.get("attackerTerrains", {}) \
		if action.get("attackerTerrains") is Dictionary else {}
	return Combat.choose_terrain(context(game, side, features), _ids(action), _hex(action),
		bool(action.get("defenseSupplied", false)), str(action.get("defenderTerrain", "")), terrains)


## 掷骰 + 战斗补给付款。action 键：`sp`（攻方补给源）、`defenseSp`、`attackerLead`、
## `defenderLead`、`attackPayments`/`attackInternal`/`defensePayments`/`defenseInternal`、
## `defenderTerrain`、`attackerTerrains`。
static func roll(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var ctx := context(game, side, features)
	var planned := Combat.roll(ctx, _ids(action), _hex(action), str(action.get("sp", "")),
		str(action.get("defenseSp", "")), str(action.get("attackerLead", "")),
		str(action.get("defenderLead", "")),
		_array(action.get("attackPayments", [])), _array(action.get("attackInternal", [])),
		_array(action.get("defensePayments", [])), _array(action.get("defenseInternal", [])),
		false, str(action.get("defenderTerrain", "")),
		action.get("attackerTerrains", {}) if action.get("attackerTerrains") is Dictionary else {})
	if not planned.ok:
		return planned
	_write_back(game, planned.value.patch, _hex(action))
	_mark_attacked(game, ctx, _hex(action))
	return Result.success(game.get("pending", {}))


## 战果结算：吃损 / 撤退 / 推进资格。action 键：`attackingLosses`、`defendingLosses`（两者都是
## §9.9「选项额外损失」，掷骰表上的强制损失由 L1 从 `pending` 自己算，不要在这里重复给）、
## `chooseRetreat`（守方要撤时才置真）。
static func settle(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var planned := Combat.settle(context(game, side, features),
		int(action.get("attackingLosses", 0)), int(action.get("defendingLosses", 0)),
		bool(action.get("chooseRetreat", false)))
	if not planned.ok:
		return planned
	_write_back(game, planned.value.patch, _hex(action))
	return Result.success(true)


## 撤退路线：action 键 `path`（L1 只认 `pending.routes` 里已枚举的路线）。
static func choose_retreat_path(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var path: Array = action.get("path", []) if action.get("path") is Array else []
	var planned := Combat.choose_retreat_path(context(game, side, features), path)
	if not planned.ok:
		return planned
	_write_back(game, planned.value.patch, _hex(action))
	return Result.success(true)


## 战后推进：action 键 `unitIds`（L1 只放行 `pending.advance` 里的单位）。
static func advance(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var planned := Combat.advance_after_combat(context(game, side, features), _ids(action))
	if not planned.ok:
		return planned
	_write_back(game, planned.value.patch, _hex(action))
	return Result.success(true)


## 一步打完一场地面战斗（视图入口的「解算」按钮）：宣告 → 选地形 → 掷骰 → 结算。
## 掷骰用战前态上下文，写回后重建一次（结算要看到刚写的 `pending`）再结算。
## options 见 `_roll_stage` 与 `finish`。
static func resolve(game: Dictionary, side: String, target: String, options: Dictionary = {}) -> Dictionary:
	var staged := _roll_stage(game, side, target, options)
	if not staged.ok:
		return staged
	return finish(game, side, target, options)


## 掷骰段（宣告 → 选地形 → 掷骰 + 战斗补给付款）。成功时战果已写回 `game.pending`、已记 `attacked`。
## 单独成段是为了让面板能「先掷骰、把结果码亮出来，再决定 §9.9 选项损失吃多少」：
## `roll_only` / `finish` 两段与 `resolve` 共用同一条链，免得宣告与补给写两份口径。
## options 键：`unitIds`（缺省该格全部可参战件）、`defenderTerrain`（缺省按格内地形与 CRT 类别配）、
## `defenseSupplied`、`attackerLead`/`defenderLead`（缺省首件）、`useInternal`（缺省真）、
## `attackSource`（指定战斗补给源；指定后不再先试内部库存）。
static func _roll_stage(game: Dictionary, side: String, target: String, options: Dictionary) -> Dictionary:
	var ids: Array = options.get("unitIds", []) if options.get("unitIds") is Array else []
	if ids.is_empty():
		ids = candidates(game, side, target)
	if ids.is_empty():
		var empty := Result.failure("link:combat-target", "该格没有可参战的攻方单位")
		empty["step"] = "candidates"
		return empty
	var ctx := context(game, side)
	var declared := Combat.declare(ctx, ids, target)
	if not declared.ok:
		declared["step"] = "declare"
		return declared
	var setup: Dictionary = declared.value if declared.value is Dictionary else {}
	var previewed := Combat.preview(ctx, ids, target, bool(options.get("defenseSupplied", false)))
	var seen: Dictionary = previewed.value if previewed.ok and previewed.value is Dictionary else {}
	var terrain := str(options.get("defenderTerrain", ""))
	if terrain == "":
		terrain = _pick_terrain(_terrains_at(ctx, target), str(seen.get("category", "")))
	# §9.4b 每条攻方来向也要二选一：默认各来向都选守方那一项格内地形（等于没跨河）。
	var attacker_map := {}
	for raw: Variant in (setup.get("attackers", []) if setup.get("attackers") is Array else []):
		if not raw is Dictionary:
			continue
		var origin := str((raw as Dictionary).get("hex", ""))
		if origin != "":
			attacker_map[origin] = terrain
	var chosen := Combat.choose_terrain(ctx, ids, target, bool(options.get("defenseSupplied", false)),
		terrain, attacker_map)
	if not chosen.ok:
		chosen["step"] = "choose_terrain"
		return chosen
	# 补给（§9.5）：缺省让参战件各自吃内部库存，拿不到再退回第一条可支取的战斗补给源；
	# 玩家用 `attackSource` 点名补给源时不再先试内部库存。主位（AR 提供方）缺省取首个参战件。
	var attacker_lead := str(options.get("attackerLead", str(ids[0])))
	var defenders: Array = setup.get("defenders", []) if setup.get("defenders") is Array else []
	var defender_lead := str(options.get("defenderLead", ""))
	if defender_lead == "" and not defenders.is_empty() and defenders[0] is Dictionary:
		defender_lead = str((defenders[0] as Dictionary).get("id", ""))
	var forced_sp := str(options.get("attackSource", ""))
	var internal: Array = []
	if forced_sp == "" and bool(options.get("useInternal", true)):
		internal = ids.duplicate()
	var rolled := Combat.roll(ctx, ids, target, forced_sp, "", attacker_lead, defender_lead, [], internal,
		[], [], false, terrain, attacker_map)
	var notes: Array = []
	if not rolled.ok and forced_sp == "" and str(rolled.get("errorCode", "")).contains("combat-supply"):
		var sources: Array = setup.get("attackSources", []) if setup.get("attackSources") is Array else []
		if sources.is_empty():
			rolled["step"] = "roll"
			return rolled
		notes.append("内部库存不足，改用战斗补给源 %s" % str(sources[0]))
		rolled = Combat.roll(ctx, ids, target, str(sources[0]), "", attacker_lead, defender_lead, [], [], [], [],
			false, terrain, attacker_map)
	if not rolled.ok:
		rolled["step"] = "roll"
		return rolled
	_write_back(game, rolled.value.patch, target)
	_mark_attacked(game, ctx, target)
	return Result.success({"ids": ids.duplicate(), "terrain": terrain, "notes": notes, "ctx": ctx})


## §9.5 攻击战斗补给源清单（只读）：全体攻方参战件都够得着、且余额够付本次攻方补给点数的
## 盘上补给源（`Combat.declare` 的 `attackSources` 交集）。每行 `{id, hex, tokens}`；空清单
## 表示只能各件自付内部库存。`attackCost` 为本次攻方战斗补给点数之和。
static func attack_sources(game: Dictionary, side: String, target: String, ids: Array = []) -> Dictionary:
	var picked: Array = ids if not ids.is_empty() else candidates(game, side, target)
	if picked.is_empty():
		return Result.failure("link:combat-target", "该格没有可参战的攻方单位")
	var declared := Combat.declare(context(game, side), picked, target)
	if not declared.ok:
		return declared
	var setup: Dictionary = declared.value if declared.value is Dictionary else {}
	var rows: Array = []
	for raw: Variant in _array(setup.get("attackSources", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		rows.append({"id": str(row.get("id", "")), "hex": str(row.get("hex", "")),
			"tokens": int(row.get("tokens", 0))})
	return Result.success({"attackCost": int(setup.get("attackCost", 0)), "attackSources": rows})


## 战果待办（§9.11 撤退路线 / §9.13a 战后推进）：把 `game.pending` 归成面板好列的形状，
## 判据与合法清单全在 L1，本函数只读不改。
##   `{kind:"retreat", unitId, hex, routes:[路径(含起点)], remaining:<队列件数>}`
##   `{kind:"advance", hex, unitIds:[...]}`
## 掷骰后尚未结算的战果（pending 带 attacker/defender）与会话无关的 pending 一律回空字典。
static func pending_task(game: Dictionary) -> Dictionary:
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	if pending.is_empty():
		return {}
	if str(pending.get("kind", "")) == "retreat":
		var routes: Array = []
		for raw: Variant in _array(pending.get("routes", [])):
			if raw is Array and not (raw as Array).is_empty():
				routes.append((raw as Array).duplicate())
		if routes.is_empty():
			return {}
		var resolution: Dictionary = _dict(pending.get("resolution", {}))
		return {"kind": "retreat", "unitId": str(pending.get("unitId", "")),
			"hex": str(pending.get("hex", "")), "routes": routes,
			"remaining": _array(resolution.get("queue", [])).size()}
	if pending.get("advance") is Array and not (pending.get("advance") as Array).is_empty():
		return {"kind": "advance", "hex": str(pending.get("hex", "")),
			"unitIds": _array(pending.get("advance", [])).duplicate()}
	return {}


## 掷骰段的结果码与 §9.9 选项清单（战雾外的公开入口：面板要靠它列「吃几步」。
## 只掷骰不结算——这一步之后 `pending` 已写、`attacked` 已记，必须接着调 `finish` 收口。
static func roll_only(game: Dictionary, side: String, target: String, options: Dictionary = {}) -> Dictionary:
	var staged := _roll_stage(game, side, target, options)
	if not staged.ok:
		return staged
	var value: Dictionary = staged.value if staged.value is Dictionary else {}
	var ctx: Dictionary = value.get("ctx", {}) if value.get("ctx") is Dictionary else {}
	var notes: Array = value.get("notes", []) if value.get("notes") is Array else []
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	return Result.success(_report(pending, str(value.get("terrain", "")), notes,
		_loss_options(ctx, pending), false))


## 结算段（§9.9 选项损失 + §9.10 强制损失 + §9.11b 撤退排队），只消费 `pending` 里已有的战果。
## options 键：`attackingLosses`/`defendingLosses`（选项损失步数，缺省 0 = 双方都不吃、该撤就撤）、
## `chooseRetreat`（缺省按守方是否有强制损失）。
static func finish(game: Dictionary, side: String, target: String, options: Dictionary = {}) -> Dictionary:
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	if not pending.has("attacker") or not pending.has("defender"):
		var none := Result.failure("link:combat-result", "没有待结算的战果")
		none["step"] = "settle"
		return none
	var terrain := str(pending.get("defenderTerrain", ""))
	var defender_loss := int(_dict(pending.get("defender", {})).get("loss", 0))
	# 结算要看到刚写的 `pending`，因此重建成后态上下文。
	var settle_ctx := context(game, side)
	var settled := Combat.settle(settle_ctx, int(options.get("attackingLosses", 0)),
		int(options.get("defendingLosses", 0)), bool(options.get("chooseRetreat", defender_loss > 0)))
	if not settled.ok:
		settled["step"] = "settle"
		return settled
	_write_back(game, settled.value.patch, target)
	var left: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	var routes: Array = left.get("routes", []) if left.get("routes") is Array else []
	return Result.success(_report(pending, terrain, [], _loss_options(settle_ctx, pending),
		not routes.is_empty()))


## §9.9/§9.10 选项损失清单：双方各自「选项 o#、强制损失、可用步数、这次最多能吃几步」。
## 可用步数取参战件当前 `steps` 之和（`_take_steps_work` 扣的就是它）。
static func _loss_options(ctx: Dictionary, pending: Dictionary) -> Dictionary:
	var units: Dictionary = _dict(_dict(ctx.get("state", {})).get("units", {}))
	var out := {}
	for key: String in ["attacker", "defender"]:
		var row: Dictionary = _dict(pending.get(key, {}))
		var ids: Array = _array(pending.get("attackers" if key == "attacker" else "defenders", []))
		var available := 0
		for raw_id: Variant in ids:
			available += int(_dict(units.get(str(raw_id), {})).get("steps", 0))
		var mandatory := mini(available, int(row.get("loss", 0)))
		var option := int(row.get("option", 0))
		out[key] = {"option": option, "mandatory": mandatory, "available": available,
			"max": maxi(0, mini(option, available - mandatory)), "retreat": int(row.get("retreat", 0))}
	return out


## 返回体：面板只认这几个键（`options` 是 §9.9 清单，`retreat` 表示还要给守方选撤退路线）。
static func _report(pending: Dictionary, terrain: String, notes: Array, options: Dictionary,
		retreat: bool) -> Dictionary:
	return {"code": str(pending.get("code", "")), "column": int(pending.get("column", 0)),
		"row": int(pending.get("row", 0)), "attack": float(pending.get("attack", 0.0)),
		"defense": float(pending.get("defense", 0.0)), "terrain": terrain, "retreat": retreat,
		"notes": notes, "options": options}


## 目标格的格内地形清单（§9.4b 守方只在这一组里选）。
static func _terrains_at(ctx: Dictionary, hex: String) -> Array:
	var board: Dictionary = ctx.get("board", {}) if ctx.get("board") is Dictionary else {}
	var cells: Dictionary = board.get("cells", {}) if board.get("cells") is Dictionary else {}
	var cell: Dictionary = cells.get(hex, {}) if cells.get(hex) is Dictionary else {}
	var list: Variant = cell.get("terrainsPresent", [])
	return list if list is Array else []


## 守方选格内地形：优先取与 CRT 类别同名的行（`Open`↔`Open`），否则取清单第一个。
## 两作印面把林地写成 `Light Woods`/`Heavy Woods`，类别却是 `Close`，所以不能直接拿类别当地形名。
static func _pick_terrain(terrains: Array, category: String) -> String:
	if terrains.is_empty():
		return category
	if category != "" and terrains.has(category):
		return category
	for raw: Variant in terrains:
		if str(raw) != "":
			return str(raw)
	return category


## §8.1 突袭：先看能不能打（只读）。
static func overrun_options(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	return OverrunActions.options(context(game, side, features), _hex(action))


static func overrun_declare(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	return OverrunActions.declare(context(game, side, features), _ids(action), _hex(action))


static func overrun_roll(game: Dictionary, side: String, action: Dictionary,
		features: Dictionary = {}) -> Dictionary:
	var ctx := context(game, side, features)
	var planned := OverrunActions.roll(ctx, _ids(action), _hex(action), str(action.get("sp", "")),
		str(action.get("defenseSp", "")), str(action.get("attackerLead", "")),
		str(action.get("defenderLead", "")),
		_array(action.get("attackPayments", [])), _array(action.get("attackInternal", [])),
		_array(action.get("defensePayments", [])), _array(action.get("defenseInternal", [])),
		str(action.get("defenderTerrain", "")),
		action.get("attackerTerrains", {}) if action.get("attackerTerrains") is Dictionary else {})
	if not planned.ok:
		return planned
	_write_back(game, planned.value.patch, _hex(action))
	_mark_attacked(game, ctx, _hex(action))
	return Result.success(game.get("pending", {}))


## §9.1：一格每阶段只能打一次。L1 在 `_finish_work` 里把 `phase:hex` 记进工作副本的 `attacked`，
## 这里在合并层再确认一次——它的比较基准与工作副本可能同源，patch 未必带上这个键，而「已攻格」
## 若丢了会让同一格在同一阶段被重复宣布。
static func _mark_attacked(game: Dictionary, ctx: Dictionary, target: String) -> void:
	if target == "":
		return
	var phase := str(_dict(ctx.get("state")).get("phase", ""))
	var attacked: Dictionary = _dict(game.get(ATTACKED_KEY)).duplicate(true)
	attacked["%s:%s" % [phase, target]] = true
	game[ATTACKED_KEY] = attacked


## patch → 合并状态。只写盘面真实字段：单位按 `UNIT_WRITE_KEYS` 回灌（含 `hex`——撤退/推进/突袭
## 进格都会改它），消灭件从 `units` 摘除并连同 `stateSets.deadPile` 归一到合并层入堆形状；
## `control` 落 `game.hexControl`（合并层控制台账的键名与 L1 不同）。
static func _write_back(game: Dictionary, patch: Dictionary, battle_hex: String) -> void:
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var upserts: Dictionary = patch.get("unitUpserts", {}) if patch.get("unitUpserts") is Dictionary else {}
	for raw_id: Variant in upserts.keys():
		var id := str(raw_id)
		if not units.has(id) or not units[id] is Dictionary:
			continue
		var piece: Dictionary = units[id]
		var row: Dictionary = upserts[raw_id]
		for key: String in UNIT_WRITE_KEYS:
			if row.has(key):
				piece[key] = row[key]
		# §9.8：攻方掷骰后若被打乱，进击资格当回合作废（与 §12.5c 的 disorganize 同口径）。
		if bool(row.get("disorganized", false)):
			piece["exploit"] = false
	var removes: Array = patch.get("unitRemoves", []) if patch.get("unitRemoves") is Array else []
	for raw_id: Variant in removes:
		units.erase(str(raw_id))
	game["units"] = units
	_write_dumps(game, patch)
	var sets: Dictionary = patch.get("stateSets", {}) if patch.get("stateSets") is Dictionary else {}
	if sets.get("rng") is Dictionary:
		game["rng"] = (sets.get("rng") as Dictionary).duplicate(true)
	if sets.get("pending") is Dictionary:
		game["pending"] = (sets.get("pending") as Dictionary).duplicate(true)
	if sets.get(ATTACKED_KEY) is Dictionary:
		game[ATTACKED_KEY] = (sets.get(ATTACKED_KEY) as Dictionary).duplicate(true)
	if sets.get("deadPile") is Array:
		game["deadPile"] = _normalize_dead(sets.get("deadPile") as Array, game, battle_hex)
	if sets.get("control") is Dictionary:
		var control: Dictionary = game.get("hexControl", {}) if game.get("hexControl") is Dictionary else {}
		control.merge(sets.get("control") as Dictionary, true)
		game["hexControl"] = control
	if sets.get("hedgehogs") is Dictionary:
		game["hedgehogs"] = (sets.get("hedgehogs") as Dictionary).duplicate(true)
	if sets.get("airBases") is Array:
		_write_airbases(game, sets.get("airBases") as Array)
	if sets.get("markers") is Array:
		game["markers"] = (sets.get("markers") as Array).duplicate(true)
	if sets.get("portDamage") is Dictionary:
		game["portDamage"] = (sets.get("portDamage") as Dictionary).duplicate(true)
	var logs: Array = game.get("historyLog", []) if game.get("historyLog") is Array else []
	var patch_logs: Array = patch.get("logs", []) if patch.get("logs") is Array else []
	for raw: Variant in patch_logs:
		logs.append({"turn": int(game.get("turn", 1)),
			"phasing": str(_dict(game.get("cursor")).get("phasing", "")),
			"phase": str(_dict(game.get("cursor")).get("phase", "")),
			"kind": "combat", "text": str(raw)})
	game["historyLog"] = logs


## 入堆条目归一：合并层其它入堆路径都带 `source`/`note`/`date`/`hex`，
## 缺了它们按 `source` 分组的下游（投影、胜负台账）会漏掉战斗损失；派生键不写进存档。
static func _normalize_dead(rows: Array, game: Dictionary, battle_hex: String) -> Array:
	var out: Array = []
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		row.erase("destroyedByEnemy")
		for key: String in ["printedSteps", "attackCapable", "combat", "usedRe",
				"independentRe", "formation", "stats", "mobility"]:
			row.erase(key)
		if not row.has("source"):
			row["source"] = "link:combat"
			row["note"] = "§9 地面战斗损失"
			row["date"] = str(game.get("date", ""))
			row["hex"] = battle_hex
		out.append(row)
	return out


static func _write_dumps(game: Dictionary, patch: Dictionary) -> void:
	var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
	var upserts: Dictionary = patch.get("dumpUpserts", {}) \
		if patch.get("dumpUpserts") is Dictionary else {}
	for raw_id: Variant in upserts.keys():
		var id := str(raw_id)
		var row: Dictionary = (upserts[raw_id] as Dictionary).duplicate(true)
		if dumps.has(id) and dumps[id] is Dictionary:
			(dumps[id] as Dictionary).merge(row, true)
		else:
			dumps[id] = row
	var removes: Array = patch.get("dumpRemoves", []) if patch.get("dumpRemoves") is Array else []
	for raw_id: Variant in removes:
		dumps.erase(str(raw_id))
	game["dumps"] = dumps


## L1 的 `airBases` 是摊平数组，合并层是 `hex → 条目`；整表替换会丢 `markerId`/`ref`。
static func _write_airbases(game: Dictionary, rows: Array) -> void:
	var merged := {}
	var previous: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		if hex == "":
			continue
		var prev: Dictionary = (previous.get(hex, {}) as Dictionary).duplicate(true) \
			if previous.get(hex) is Dictionary else {}
		prev["side"] = str(row.get("side", prev.get("side", "")))
		prev["level"] = int(row.get("level", prev.get("level", 1)))
		merged[hex] = prev
	game["airBases"] = merged


## 格边河档：L1 `_river_multiplier` 只认 `minor`/`major`/`lake` 三档。
## 印面 `dnieper`（无桥不得越）在战斗列上与 `Major River` 同乘数，这里按 `major` 报；
## 真 `blocked`（不可越的壑/无桥且不可渡）不报河，攻方只能从其它格边来。
static func _edge_river(board: Dictionary, from: String, to: String) -> Dictionary:
	var row := LinkBoard.edge(board, from, to)
	if row.is_empty():
		return {}
	var barrier := MergedBoard.barrier_of(row.duplicate(true), [])
	var name := str(barrier.get("barrier", "none"))
	var special := str(barrier.get("special", ""))
	if name == "minor" or name == "major":
		return {"river": name, "special": special}
	if name != "blocked":
		return {}
	if special == "lake":
		return {"river": "lake", "special": special}
	if special == "dnieper":
		return {"river": "major", "special": special}
	return {}


static func _step_cost(game: Dictionary, tables: Dictionary, raw: Dictionary, hexes: Dictionary,
		from: String, to: String, mobility: String) -> Variant:
	var normalized := UnitModel.normalize_mobility(mobility)
	if not (UnitModel.MOBILITIES as Array).has(normalized):
		return null
	var cell: Variant = hexes.get(to, null)
	if not cell is Dictionary:
		return null
	var work := MergedTec.work_of(cell)
	if work == "":
		return null
	return MergedTec.step_cost(raw, tables, from, to, normalized, _weather_ground_of(game, work), {})


## 地面天气档：取该格印面归属作的地图组；缺组季时回落 `dry`（不凭空造天气）。
static func _weather_ground_of(game: Dictionary, group: String) -> String:
	var rows: Variant = game.get("weatherByGroup", {})
	if not rows is Dictionary:
		return "dry"
	if group != "":
		var row: Variant = (rows as Dictionary).get(group, {})
		if row is Dictionary:
			var ground := str((row as Dictionary).get("ground", ""))
			if GROUND_WEATHER.has(ground):
				return ground
			if ground != "":
				return ground
		return "dry"
	# 未指定组（突袭的全局天气闸门）：任何一组解冻都算解冻，宁可保守挡住。
	for raw_group: Variant in (rows as Dictionary).keys():
		var each: Variant = (rows as Dictionary)[raw_group]
		if each is Dictionary and str((each as Dictionary).get("ground", "")) == "thaw":
			return "thaw"
	return "dry"


static func _ids(action: Dictionary) -> Array:
	var raw: Variant = action.get("unitIds", action.get("ids", []))
	if raw is Array:
		return (raw as Array).duplicate()
	var single := str(action.get("unitId", ""))
	return [single] if single != "" else []


static func _hex(action: Dictionary) -> String:
	return str(action.get("hex", action.get("target", "")))


static func _num(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and (value as String).strip_edges().is_valid_float():
		return float((value as String).strip_edges())
	return 0.0


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _array(value: Variant) -> Array:
	return value if value is Array else []
