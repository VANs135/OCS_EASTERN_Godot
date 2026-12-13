extends RefCounted

## TTW 2.4e — 轴心 Kampfgruppe（战斗群）标记。
## 标记池为 4 个具名标记（Balck / Breith / Hube / Vorman），载体数据在数据包
## `opening.kgMarkers`，缺省时按池中 4 枚处理。
## 规则落点：
## - 只有与标记同格的单位在 KG 内；单位须为德军且移动面 MA 为轮式/履带（不必处于该模式）。
## - 一个 KG 最多 3 RE 再加一个连；密度最多按 3 RE 计（不足按实际）。
## - 移动阶段把标记放到合格单位上；单位自由进出，但始终至少一个合格单位同格；
##   后续任一轴心移动阶段可自愿收回，最后一个单位被消灭时立即收回。
## - 反应阶段掷 1 骰取半（向下）＝可行动 KG 数；这些单位本阶段按已释放预备、已加油处理；
##   实际动过的某个 KG 处放 2T。
## 数据缺口：单位表没有连级字段，这里以“RE=1 的合格单位”代理那个连，其余 RE 计入 3 RE 上限。

const Modes := preload("res://scripts/rules/series/modes.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")

const TYPE_ROLL := "roll-campaign-kampfgruppe"
const TYPE_CLAIM := "claim-campaign-kampfgruppe"
const TYPE_PLACE := "place-campaign-kampfgruppe"
const TYPE_RECALL := "recall-campaign-kampfgruppe"
const TYPE_SUPPLY := "place-campaign-kampfgruppe-supply"
const SUPPLY_TOKENS := 2
const MAX_RE := 3
const COMPANY_RE := 1

const MARKERS := {
	"kg-balck": "Balck",
	"kg-breith": "Breith",
	"kg-hube": "Hube",
	"kg-vorman": "Vorman",
}


## 2.4e：掷 1 骰，结果取半（向下）＝ 本反应阶段可行动的 KG 数。
static func quota_from_roll(roll: int) -> int:
	return floori(float(clampi(roll, 1, 6)) / 2.0)


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_ROLL:
		return roll(state, actor)
	if kind == TYPE_CLAIM:
		return claim(state, actor, str(action.get("marker", "")), data)
	if kind == TYPE_PLACE:
		return place(state, actor, str(action.get("marker", "")), str(action.get("hex", "")), data)
	if kind == TYPE_RECALL:
		return recall(state, actor, str(action.get("marker", "")))
	if kind == TYPE_SUPPLY:
		return place_supply(state, actor, str(action.get("marker", "")))
	return Result.failure("campaign_action_unavailable", "这项 KG 操作尚未迁移")


## 标记表：键为标记 id，值含 name / hex（空串表示在池中）/ turn（放下时的回合）。
## 包内显式写了空的 `kgMarkers` 表示本剧本没有 KG 标记（09 原文即无）；
## 只有完全没写这个键时才回落到四枚具名池。
static func marker_table(state: Dictionary) -> Dictionary:
	var opening: Variant = state.get("opening", {})
	var declared: Variant = (opening as Dictionary).get("kgMarkers", null) if opening is Dictionary else null
	if declared is Dictionary:
		var table: Dictionary = {}
		for key: String in (declared as Dictionary):
			var row: Variant = (declared as Dictionary)[key]
			var mark_name := str(MARKERS.get(key, key))
			var hex := ""
			var turn := 0
			if row is Dictionary:
				hex = str((row as Dictionary).get("hex", ""))
				mark_name = str((row as Dictionary).get("name", mark_name))
				turn = int((row as Dictionary).get("turn", 0))
			table[key] = {"name": mark_name, "hex": hex, "turn": turn}
		return table
	var pool: Dictionary = {}
	for key: String in MARKERS:
		pool[key] = {"name": str(MARKERS[key]), "hex": "", "turn": 0}
	return pool


## 与某格同格、且符合 2.4e 资格的单位（同格即成员，不需另记名单）。
static func stacked(state: Dictionary, hex: String, data: Dictionary) -> Array:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var found: Array = []
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("hex", "")) != hex:
			continue
		if not eligible(unit, data):
			continue
		found.append(unit_id)
	return found


## “3 RE 再加一个连”：一个 RE=1 的合格单位当连，其他单位 RE 计入 3 RE 上限。
static func capacity(state: Dictionary, hex: String, data: Dictionary) -> Dictionary:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var re_sum := 0
	var company := false
	var count := 0
	for unit_id: String in stacked(state, hex, data):
		var definition: Dictionary = definitions.get(str(units[unit_id].get("definition", "")), {})
		var re := int(definition.get("re", 1))
		count += 1
		if re <= COMPANY_RE and not company:
			company = true
			continue
		re_sum += re
	return {"ok": re_sum <= MAX_RE, "re": re_sum, "count": count,
		"company": company, "limit": MAX_RE}


## 状态快照：每枚标记当前的格、是否有效（同格仍有合格单位）、RE 占用。
static func status(state: Dictionary, data: Dictionary) -> Dictionary:
	var table := marker_table(state)
	var rows: Dictionary = {}
	for key: String in table:
		var row: Dictionary = table[key]
		var hex := str(row.get("hex", ""))
		if hex == "":
			rows[key] = {"name": str(row.get("name", key)), "hex": "", "inPool": true,
				"units": [], "re": 0, "ok": true}
			continue
		var cap := capacity(state, hex, data)
		var members := stacked(state, hex, data)
		rows[key] = {"name": str(row.get("name", key)), "hex": hex, "inPool": false,
			"units": members, "re": int(cap.get("re", 0)), "ok": int(cap.get("count", 0)) > 0
				and bool(cap.get("ok", false))}
	return rows


## 2.4e 创建：轴心移动阶段把标记放到一个合格单位所在格。
static func place(state: Dictionary, actor: String, marker_id: String, hex: String,
		data: Dictionary) -> Dictionary:
	var gate := _movement_gate(state, actor)
	if not gate.ok:
		return gate
	var table := marker_table(state)
	if not table.has(marker_id):
		return Result.failure("kampfgruppe_marker", "没有这枚 KG 标记：%s" % marker_id)
	var row: Dictionary = table[marker_id]
	if str(row.get("hex", "")) != "":
		return Result.failure("kampfgruppe_marker_placed", "这枚 KG 标记已经在盘上")
	if hex == "":
		return Result.failure("kampfgruppe_hex", "请选择放置 KG 标记的格")
	if stacked(state, hex, data).is_empty():
		return Result.failure("kampfgruppe_units", "该格没有德军轮式/履带单位")
	var cap := capacity(state, hex, data)
	if not bool(cap.get("ok", false)):
		return Result.failure("kampfgruppe_re",
			"KG 最多 3 RE 再加一个连，该格已占 %d RE" % int(cap.get("re", 0)))
	var turn := int(state.get("cursor", {}).get("turn", 0))
	var next: Dictionary = state.duplicate(true)
	if not next.get("opening", {}).has("kgMarkers") or not next.opening.kgMarkers is Dictionary:
		next.opening["kgMarkers"] = table.duplicate(true)
	next.opening.kgMarkers[marker_id] = {"name": str(row.get("name", marker_id)), "hex": hex,
		"turn": turn}
	return Result.success(next)


## 2.4e 收回：后续任一轴心移动阶段自愿回池。
static func recall(state: Dictionary, actor: String, marker_id: String) -> Dictionary:
	var gate := _movement_gate(state, actor)
	if not gate.ok:
		return gate
	var table := marker_table(state)
	if not table.has(marker_id):
		return Result.failure("kampfgruppe_marker", "没有这枚 KG 标记：%s" % marker_id)
	var row: Dictionary = table[marker_id]
	if str(row.get("hex", "")) == "":
		return Result.failure("kampfgruppe_marker_pool", "这枚 KG 标记本来就在池中")
	var turn := int(state.get("cursor", {}).get("turn", 0))
	if int(row.get("turn", 0)) >= turn:
		return Result.failure("kampfgruppe_recall_turn", "标记只能在后续的轴心移动阶段收回")
	var next: Dictionary = state.duplicate(true)
	if not next.get("opening", {}).has("kgMarkers") or not next.opening.kgMarkers is Dictionary:
		next.opening["kgMarkers"] = table.duplicate(true)
	next.opening.kgMarkers[marker_id] = {"name": str(row.get("name", marker_id)), "hex": "",
		"turn": 0}
	return Result.success(next)


## 2.4e：最后一个单位被消灭时标记立即回池（移动/战斗结算后调用）。
static func prune(state: Dictionary, data: Dictionary) -> Dictionary:
	var table := marker_table(state)
	var emptied := false
	for key: String in table:
		var row: Dictionary = table[key]
		var hex := str(row.get("hex", ""))
		if hex == "":
			continue
		if not stacked(state, hex, data).is_empty():
			continue
		table[key] = {"name": str(row.get("name", key)), "hex": "", "turn": 0}
		emptied = true
	if not emptied:
		return state
	var next: Dictionary = state.duplicate(true)
	next.opening["kgMarkers"] = table
	return next


## 每个轴心反应阶段只掷一次；返回的 quota 供认领。
static func roll(state: Dictionary, actor: String) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	if state.get("kampfgruppeReaction") != null:
		return Result.failure("kampfgruppe_rolled", "本反应阶段已经掷过 KG 骰")
	var draw := Rng.roll_die(state.get("rng", {}))
	if not draw.ok:
		return draw
	var next: Dictionary = state.duplicate(true)
	next["rng"] = draw.value.rng
	# C-63-64 让取半后 +1；C-65-66 锁死为 0（除非用预备标记，而预备不能被认领）。
	var quota := maxi(0, quota_from_roll(int(draw.value.value)) \
		+ int(state.get("kgReactionModifier", 0)))
	next["kampfgruppeReaction"] = {"quota": quota, "used": [], "supplyPlaced": false,
		"die": int(draw.value.value)}
	return Result.success(next)


## 认领一个 KG：标记须在盘、同格单位合规；本阶段按已释放预备、已加油处理。
static func claim(state: Dictionary, actor: String, marker_id: String, data: Dictionary) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	var reaction: Variant = state.get("kampfgruppeReaction")
	if not reaction is Dictionary:
		return Result.failure("kampfgruppe_not_rolled", "先掷 KG 反应骰")
	var window: Dictionary = reaction
	var used: Array = (window.get("used", []) as Array).duplicate()
	if used.size() >= int(window.get("quota", 0)):
		return Result.failure("kampfgruppe_quota", "本反应阶段可行动的 KG 已用完")
	var pruned := prune(state, data)
	var table := marker_table(pruned)
	if not table.has(marker_id):
		return Result.failure("kampfgruppe_marker", "没有这枚 KG 标记：%s" % marker_id)
	if str(table[marker_id].get("hex", "")) == "":
		return Result.failure("kampfgruppe_marker_pool", "这枚 KG 标记不在盘上")
	if used.has(marker_id):
		return Result.failure("kampfgruppe_claimed", "这枚 KG 本反应阶段已经认领过")
	var hex := str(table[marker_id].get("hex", ""))
	var members := stacked(pruned, hex, data)
	if members.is_empty():
		return Result.failure("kampfgruppe_units", "该格没有德军轮式/履带单位")
	var cap := capacity(pruned, hex, data)
	if not bool(cap.get("ok", false)):
		return Result.failure("kampfgruppe_re",
			"KG 最多 3 RE 再加一个连，该格已占 %d RE" % int(cap.get("re", 0)))
	var units: Dictionary = pruned.get("opening", {}).get("units", {})
	for unit_id: String in members:
		var unit: Dictionary = units[unit_id]
		if Modes.is_strategic(unit):
			return Result.failure("kampfgruppe_units", "战略模式单位不能作为 KG 行动：%s" % unit_id)
		if unit.has("reserve"):
			return Result.failure("kampfgruppe_units", "带预备标记的 KG 不能获得反应放行：%s" % unit_id)
	var next: Dictionary = pruned.duplicate(true)
	for unit_id: String in members:
		next.opening.units[unit_id]["released"] = true
		next.opening.units[unit_id]["fueled"] = true
	used.append(marker_id)
	next["kampfgruppeReaction"] = {"quota": int(window.get("quota", 0)), "used": used,
		"supplyPlaced": bool(window.get("supplyPlaced", false)),
		"die": int(window.get("die", 0))}
	return Result.success(next)


## 2.4e：本反应阶段实际动过的 KG 所在格放 2T，每阶段一次。
static func place_supply(state: Dictionary, actor: String, marker_id: String) -> Dictionary:
	var gate := _reaction_gate(state, actor)
	if not gate.ok:
		return gate
	var reaction: Variant = state.get("kampfgruppeReaction")
	if not reaction is Dictionary:
		return Result.failure("kampfgruppe_not_rolled", "先掷 KG 反应骰")
	var window: Dictionary = reaction
	var used: Array = (window.get("used", []) as Array)
	if not used.has(marker_id):
		return Result.failure("kampfgruppe_idle", "这枚 KG 本反应阶段没有认领行动")
	if bool(window.get("supplyPlaced", false)):
		return Result.failure("kampfgruppe_supply_placed", "本反应阶段的 2T 已经放过")
	var table := marker_table(state)
	var hex := str(table.get(marker_id, {}).get("hex", ""))
	if hex == "":
		return Result.failure("kampfgruppe_supply_hex", "这枚 KG 标记不在盘上")
	var next: Dictionary = state.duplicate(true)
	var dumps: Dictionary = next.get("supplyDumps", {})
	var by_hex: Dictionary = dumps.get(actor, {})
	by_hex[hex] = int(by_hex.get(hex, 0)) + SUPPLY_TOKENS
	dumps[actor] = by_hex
	next["supplyDumps"] = dumps
	next["kampfgruppeReaction"] = {"quota": int(window.get("quota", 0)),
		"used": used.duplicate(), "supplyPlaced": true, "die": int(window.get("die", 0))}
	return Result.success(next)


## 德军判定沿用导出包的单位名首词（Ge）；移动面 MA 类型须为轮式/履带。
static func eligible(unit: Dictionary, data: Dictionary) -> bool:
	if str(unit.get("side", "")) != "axis":
		return false
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
	if not str(definition.get("name", "")).begins_with("Ge "):
		return false
	var profile: Variant = definition.get("moveProfile")
	if not profile is Dictionary:
		return false
	return UnitModel.is_fuel_mobility((profile as Dictionary).get("mobility", ""))


## 2.4e 放置/收回只在轴心的移动阶段（常规移动段）。
static func _movement_gate(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "movement":
		return Result.failure("kampfgruppe_phase", "KG 标记只在移动阶段增删")
	if actor != "axis":
		return Result.failure("kampfgruppe_side", "只有轴心有 KG 标记")
	if CampaignMovement.acting_side(cursor) != actor:
		return Result.failure("kampfgruppe_wrong_side", "当前不是轴心的移动阶段")
	if str(state.get("movementSegment", "movement")) != "movement":
		return Result.failure("kampfgruppe_segment", "突破段不再增删 KG 标记")
	return Result.success(true)


## 2.4e 反应能力只在轴心的反应阶段（苏军行动时的非行动方）。
static func _reaction_gate(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("kampfgruppe_phase", "KG 特别反应只在反应阶段")
	if actor != "axis":
		return Result.failure("kampfgruppe_side", "只有轴心有 KG 特别反应能力")
	if CampaignMovement.acting_side(cursor) != actor:
		return Result.failure("kampfgruppe_wrong_side", "当前不是轴心的反应阶段")
	if str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("kampfgruppe_segment", "反应移动段已经结束")
	return Result.success(true)
