extends RefCounted

## L3（东线联动层）：9 月/1 月正式合并初设的跨图回合状态装配与回合驱动。
## 本文件只消费 `prepare` 已装载的合并初设快照，不另判规则、不改 L1/L2：
## - 装配盘面/盒内单位、飞机与池、标记、初始控制、算术定义与回合日历；
## - 跨图回合机沿用先手→后手→整回合→下一回合（天气回调返回新状态）口径，并按 OCS §2.2 / §7.0
##   维护阶段游标（航空整备在空军动作接入前自动跳过；反应阶段由非行动方结束）；
## - 到达只在行动方增援阶段列出与结算（`arrival_blocks`/`settle_arrivals`），并按印刷 channel 结算核心到达；
##   动作链、L3 投影与存档留待后续批次。
const Result := preload("res://scripts/core/result.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Stacking := preload("res://scripts/rules/series/stacking.gd")
const Turn := preload("res://scripts/rules/series/turn_machine.gd")
const Arrivals := preload("res://works/linked-campaigns/rules/arrivals.gd")
const MergedArrivals := preload("res://works/linked-campaigns/rules/merged_arrivals.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")
const MergedVictory := preload("res://works/linked-campaigns/rules/merged_victory.gd")
const MergedPhase := preload("res://works/linked-campaigns/rules/merged_phase.gd")
const MergedSupply := preload("res://works/linked-campaigns/rules/merged_supply.gd")
const CrimeaLink := preload("res://works/linked-campaigns/rules/third_winter_crimea.gd")
const Sword := preload("res://works/linked-campaigns/rules/sword_of_damocles.gd")
const LinkMap := preload("res://works/linked-campaigns/data/board.gd")
const UnitIdentity := preload("res://works/linked-campaigns/runtime/unit_identity.gd")
const MergedOverstack := preload("res://works/linked-campaigns/runtime/merged_overstack.gd")

const GROUPS := {
	"tfb-ttw": ["tfb", "third-winter"],
	"ttw-crimea": ["third-winter", "crimea"],
}
const WORK := {"ttw": "third-winter", "tfb": "tfb", "crimea": "crimea"}
const DATA_PACKS := {
	"tfb-ttw": ["tfb-ttw-september", "tfb-ttw-january"],
	"ttw-crimea": ["ttw-crimea-september"],
}
const MARKER_KINDS := ["marker", "air-army-hq", "luftflotte-hq"]
const GROUND_KINDS := ["unit", "land", "hq", "transport"]
const FORMATION_SUFFIXES := [" Div", " Corps", " Bde", " Brigade"]


## 在 `Linked.prepare(...)` 结果上装配正式合并初设回合状态。
static func build(prepared: Dictionary) -> Dictionary:
	var map_id := str(prepared.get("mapId", ""))
	if not GROUPS.has(map_id):
		return Result.failure("link:campaign-map", "未知联动地图组：%s" % map_id)
	var opening_v: Variant = prepared.get("opening", {})
	var data_v: Variant = prepared.get("openingData", {})
	if not opening_v is Dictionary or not data_v is Dictionary:
		return Result.failure("link:campaign-opening", "联动设置缺少 opening/openingData")
	var opening: Dictionary = opening_v
	var od: Dictionary = data_v
	var opening_id := str(opening.get("id", ""))
	var pack := str(opening.get("dataPack", ""))
	if not (DATA_PACKS.get(map_id, []) as Array).has(pack):
		return Result.failure("link:campaign-opening", "该联动的初设不是正式合并快照：%s/%s" % [map_id, opening_id])
	var scoring_v: Variant = od.get("ttwScoring", {})
	if not scoring_v is Dictionary or (scoring_v as Dictionary).is_empty():
		return Result.failure("link:campaign-scoring", "合并初设缺少第三冬 5.0a 计分配置：%s/%s" % [map_id, opening_id])
	var first := str(opening.get("firstSide", "soviet"))
	if first not in ["soviet", "axis"]:
		return Result.failure("link:campaign-opening", "合并初设先手无效：%s" % first)
	var meta_v: Variant = od.get("meta", {})
	var setup_v: Variant = od.get("setup", {})
	var dates_v: Variant = od.get("turnDates", [])
	var defs_v: Variant = od.get("unitDefinitions", od.get("pieces", {}))
	var control_v: Variant = od.get("initialHexControl", {})
	var objectives_v: Variant = od.get("objectives", {})
	if not meta_v is Dictionary or not setup_v is Dictionary or not dates_v is Array \
			or not defs_v is Dictionary or not control_v is Dictionary or not objectives_v is Dictionary:
		return Result.failure("link:campaign-opening-data", "合并初设缺少 meta/setup/turnDates/unitDefinitions/initialHexControl/objectives")
	var meta: Dictionary = meta_v
	var setup: Dictionary = setup_v
	var dates: Array = dates_v
	var defs: Dictionary = defs_v
	var control: Dictionary = control_v
	var objectives: Dictionary = objectives_v
	if str(meta.get("id", "")) != "%s/%s" % [map_id, opening_id]:
		return Result.failure("link:campaign-opening-data", "合并初设标识与设置索引不一致")
	if dates.is_empty() or dates.size() != int(opening.get("turns", dates.size())):
		return Result.failure("link:campaign-turn-dates", "合并初设回合日历与设置索引回合数不一致")
	if int(prepared.get("turn", 0)) != 1 or str(prepared.get("date", "")) != str(dates[0]):
		return Result.failure("link:campaign-turn-dates", "合并初设须从首回合日期装配")
	if not setup.get("units") is Array or not setup.get("air") is Array or not setup.get("markers") is Array:
		return Result.failure("link:campaign-setup", "合并初设 setup 缺少 units/air/markers 数组")
	if not objectives.get("terminal") is Dictionary:
		return Result.failure("link:campaign-objectives", "合并初设缺少终局回合配置")
	var terminal_turn := int((objectives.get("terminal") as Dictionary).get("turn", 0))
	if terminal_turn <= 0 or terminal_turn > dates.size():
		return Result.failure("link:campaign-objectives", "合并初设终局回合超出回合日历")
	var weather_v: Variant = prepared.get("weatherByGroup", {})
	if not weather_v is Dictionary or (weather_v as Dictionary).is_empty():
		return Result.failure("link:campaign-weather", "合并初设缺少首回合天气")
	var weather_by_group: Dictionary = weather_v
	for group: String in GROUPS[map_id]:
		if not weather_by_group.get(group) is Dictionary or (weather_by_group[group] as Dictionary).is_empty():
			return Result.failure("link:campaign-weather", "合并初设天气缺少地图组：%s" % group)

	var game := prepared.duplicate(false)
	game["campaignId"] = "%s/%s" % [map_id, opening_id]
	game["openingId"] = opening_id
	game["title"] = str(meta.get("title", opening_id))
	game["firstSide"] = first
	game["secondSide"] = "axis" if first == "soviet" else "soviet"
	game["activeSide"] = first
	game["turnDates"] = dates.duplicate(true)
	game["objectives"] = objectives.duplicate(true)
	game["groups"] = (GROUPS[map_id] as Array).duplicate()
	# §19.0f：海运力底值 `{side: SP}`。只抄成员作品剧本印值（不猜、不跨档顶替），
	# 缺数据的档给空表 —— 海运整链按 0 拒（`merged_sealift.sea_cap_of`）。
	game["seaCap"] = _sea_cap_table(map_id, opening_id, meta, str(prepared.get("date", "")))
	game["over"] = false
	game["terminalReached"] = false
	game["outcome"] = {}
	game["historyLog"] = []
	game["weatherByGroup"] = weather_by_group.duplicate(true)
	game["history"] = (prepared.get("history", {}) as Dictionary).duplicate(true) \
		if prepared.get("history") is Dictionary else {}
	game["weatherEffects"] = (prepared.get("weatherEffects", {}) as Dictionary).duplicate(true) \
		if prepared.get("weatherEffects") is Dictionary else {}
	game["weatherRolls"] = (prepared.get("weatherRolls", []) as Array).duplicate(true) \
		if prepared.get("weatherRolls") is Array else []
	game["rng"] = (prepared.get("rng", {}) as Dictionary).duplicate(true) \
		if prepared.get("rng") is Dictionary else {}
	game["openingUnitDefinitions"] = defs
	game["weatherMeta"] = (od.get("weather", {}) as Dictionary).duplicate(true) \
		if od.get("weather") is Dictionary else {}
	game["transfers"] = (od.get("transfers", []) as Array).duplicate(true) \
		if od.get("transfers") is Array else []

	var by_name := {}
	for raw_id: Variant in defs:
		var def: Variant = defs[raw_id]
		if not def is Dictionary:
			continue
		var key := str((def as Dictionary).get("source_db", "")) + "|" + str((def as Dictionary).get("name", ""))
		if not by_name.has(key):
			by_name[key] = str(raw_id)

	var built_units := _build_units(setup.get("units", []), defs, by_name)
	var built_air := _build_air(setup.get("air", []), defs, by_name)
	var built_markers := _build_markers(setup.get("markers", []), defs, by_name)
	var setup_refs: Dictionary = built_units.setup_refs
	for raw_plane: Variant in built_air.placed.values():
		var plane: Dictionary = raw_plane
		var plane_ref := str(plane.get("ref", ""))
		if plane_ref != "":
			setup_refs[plane_ref] = true
	game["units"] = built_units.units
	# §4.8a 的初设超堆叠基线（`openingOverstack`）由 X 会话层在 `open_merged` 里按**归一视图**写入：
	# 合并盘面有印值缺 RE / 归一后 RE 变大的件（`Counter.ground` 口径），必须与闸门同源才算得准，
	# 而本层不能 preload `merged_movement.gd`（后者已 preload 本层，会成环）。
	game["unitsByRef"] = built_units.by_ref
	game["rvgkBoxes"] = built_units.rvgk_boxes
	game["setupRefs"] = setup_refs
	game["placedUnitCount"] = built_units.placed
	game["boxedUnitCount"] = built_units.boxed
	game["unplacedUnitCount"] = built_units.unplaced
	game["unitMissingDefinitions"] = built_units.missing_defs
	game["aircraft"] = built_air.placed
	game["airPool"] = built_air.pool
	game["markers"] = built_markers.on_map
	game["markersByRef"] = built_markers.by_ref
	game["airBases"] = _build_airbases(built_markers.on_map)
	# §10.0 偏移表要「目标格环形工事等级」；合并层此前没有这张表，炮击只能按 0 算。
	# 这里把盘面 `Hedgehog N` 标记读成 `hex → level`（只读盘面事实，判定仍归 L1 `barrage_resolution.gd`）。
	game["hedgehogs"] = _build_hedgehogs(built_markers.on_map)
	# §10.0a/§10.1b：炮击台账（本阶段已轰格、已用炮兵、历史）。形状与 L1 patch 的 `barraged`/`spent` 同名。
	# 键名不复用 `barrage`：`merged_fuel.gd::bulk_window` 把 `game.barrage != null` 当「本阶段有炮击」传进
	# L1 `fuel.gd::bulk_window_open` 的 `has_barrage`（为真即关批量油窗），台账占用该键会误关全部的油。
	game["barrageLedger"] = {"spent": {}, "barraged": {}, "history": []}
	# §12.1：盘面 Supply Point 标记落成补给站台账（点数按印面 `count` 计 SP ×4T）。
	game["dumps"] = MergedSupply.dumps(built_markers.on_map)
	game["markerPool"] = []
	game["reserveMarkers"] = {"soviet": 0, "axis": 0}
	game["arrivalPool"] = []
	game["withdrawn"] = []
	game["arrivalGrants"] = []
	game["hexControl"] = control.duplicate(true)
	game["arrivalsByDate"] = (od.get("arrivalsByDate", {}) as Dictionary).duplicate(true) \
		if od.get("arrivalsByDate") is Dictionary else {}
	game["arrivalLog"] = {}
	game["arrivalSeq"] = 0
	game["deadPile"] = []

	var extras := {}
	for key: Variant in setup:
		if str(key) in ["units", "air", "markers"]:
			continue
		var value: Variant = setup[key]
		if value is Dictionary:
			extras[key] = (value as Dictionary).duplicate(true)
		elif value is Array:
			extras[key] = (value as Array).duplicate(true)
		else:
			extras[key] = value
	game["setupExtras"] = extras
	game["deadPile"] = _copy_array(extras.get("tfbDeadPile", []))
	game["pools"] = _copy_dict(extras.get("tfbPools", extras.get("crimeaPools", {})))
	game["randomAlerts"] = _copy_array(extras.get("tfbRandomAlerts", []))
	game["formationGroups"] = _copy_array(extras.get("tfbFormationGroups", []))
	game["pendingAirMarkers"] = _copy_array(extras.get("tfbPendingAirMarkers", []))
	game["rvgkBoxMarkers"] = _copy_dict(extras.get("ttwRvgkMarkers", {}))
	game["fortresses"] = _copy_array(extras.get("ttwFortresses", []))
	game["kampfgruppeMarkers"] = _copy_dict(extras.get("ttwKampfgruppeMarkers", {}))
	game["setupChoices"] = _copy_array(extras.get("ttwSetupChoices", []))
	game["tfbMarkers"] = _copy_dict(extras.get("tfbMarkers", {}))
	game["tfbPartisanSetup"] = _copy_dict(extras.get("tfbPartisanSetup", {}))
	game["tfbSupply"] = _copy_dict(extras.get("tfbSupply", {}))
	game["tfbRvgkBoxes"] = _copy_dict(extras.get("tfbRvgkBoxes", {}))
	game["crimeaPools"] = _copy_dict(extras.get("crimeaPools", {}))
	game["ignoredCrimeaConditional"] = _copy_dict(extras.get("ignoredCrimeaConditional", {}))
	game["ttwScoring"] = (scoring_v as Dictionary).duplicate(true)
	game["tfbScoring"] = _copy_dict(od.get("tfbScoring", {}))
	game["mergedTec"] = _copy_dict(od.get("mergedTec", {}))
	# #240：地面战斗需要 `#239` 归一后的战斗地形表，注入包随开局带进运行层
	# （与 `mergedTec` 同一条路：`prepare` 注入、存档不存、载入时重注入）。
	game["mergedCombatTerrain"] = _copy_dict(od.get("mergedCombatTerrain", {}))
	game["mergedUnitColors"] = _copy_dict(od.get("mergedUnitColors", {}))

	MergedVictory.setup(game)
	_begin_game_turn(game)
	return Result.success(game)


static func _copy_array(value: Variant) -> Array:
	return (value as Array).duplicate(true) if value is Array else []


## §19.0f 海运力底值查表：`{side: SP}`，数据来自成员作品剧本印值（L3 rules 常量，用例与作品
## 剧本 `data.json` 逐项对表）。两档 tfb-ttw 的 TFB/TTW 剧本本身没有 Sea Cap 印值，属数据缺口，
## 只有 1 月档沿用「达摩克利斯之剑」套装值（与 `january_campaign.gd::seaCapRemaining` 同源）；
## 没有数据的档返回空表，海运按 0 拒，不拿别的作品或别的年代档顶替。
## 剧本归属（克里米亚档 = 铁十字）由联动包映射数据保证，这里只按联动包 id 分档，不比较剧本号（R7b）。
static func _sea_cap_table(map_id: String, opening_id: String, _meta: Dictionary,
		date: String) -> Dictionary:
	if map_id == "ttw-crimea":
		return CrimeaLink.sea_cap_values(date)
	if map_id == "tfb-ttw" and opening_id == "january":
		return Sword.sea_cap_values()
	return {}


## §4.8a 段/阶段末堆叠闸门：本侧当前超上限、且不在初设基线内或已被加剧的格存在即拒
## （拒码 `link:overstack`，`hexes` 带逐格 RE 供 UI 直接开消灭窗）。判据全走 L1 `stacking.gd`。
## `units` 优先用调用方给的**归一视图**(`state_view().units`)：合并盘面里有印值缺 RE 的件
## （`re=0`，`Counter.ground` 归一后按算子面补成 1）与归一后 RE 变大的件，用原始盘面会漏拦
## （实测 `tfb-ttw/january` 原始 7/8/11 RE、视图 12/14/11 RE）；只有拿不到视图的兼容接口
## （`end_player_turn`）才退回原始盘面。
## 基线 `openingOverstack = {side: {hex: re}}` 由 X 会话层 `linked_campaigns.gd::open_merged`
## 按同一归一视图写入（本层不能 preload `merged_movement.gd`，会成环），本层只读。
## 盘面没有该键（最小测试盘面 / 旧存档）时降级为放行——没有可信基线时宁可漏拦，
## 也不把无法判定来源的格算到玩家头上。
static func overstack_gate(game: Dictionary, side: String, units: Dictionary = {}) -> Dictionary:
	var raw_all: Variant = game.get("openingOverstack", null)
	if not raw_all is Dictionary:
		return Result.success({})
	var pool: Dictionary = units
	if pool.is_empty():
		pool = game.get("units", {}) if game.get("units") is Dictionary else {}
	var baseline: Dictionary = {}
	if (raw_all as Dictionary).get(side) is Dictionary:
		baseline = (raw_all as Dictionary)[side]
	# 待裁决窗口与「拒绝体里给出的格」是同一份数据：`merged_overstack.window` 过滤基线内格，
	# 并逐格附候选明细（RE 降序），UI 拿到拒绝体即可直接开消灭窗，不必再自己算一次清单。
	var blocked: Array = MergedOverstack.window({"units": pool}, side, baseline)
	if blocked.is_empty():
		return Result.success({})
	var first: Dictionary = blocked[0]
	var refused := Result.failure("link:overstack",
		"§4.8a：%s 本方堆叠 %s RE，超过上限 %d RE，须由拥有方先消灭（待解 %d 格）" % [
			str(first.get("hex", "")), _stack_re_label(float(first.get("re", 0.0))),
			int(first.get("limit", Stacking.limit())), blocked.size()])
	refused["hexes"] = blocked
	refused["window"] = blocked
	return refused


static func _stack_re_label(re_value: float) -> String:
	return str(int(re_value)) if re_value == floorf(re_value) else str(re_value)


static func _copy_dict(value: Variant) -> Dictionary:
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


static func _definition_for(row: Dictionary, defs: Dictionary, by_name: Dictionary, group: String) -> Dictionary:
	var uid := str(row.get("unitId", ""))
	if uid != "" and defs.has(uid) and defs[uid] is Dictionary:
		return defs[uid]
	var key := group + "|" + str(row.get("ref", ""))
	if by_name.has(key):
		var resolved := str(by_name[key])
		if defs.has(resolved) and defs[resolved] is Dictionary:
			return defs[resolved]
	return {}


static func _row_side(row: Dictionary, definition: Dictionary) -> String:
	var side := str(row.get("side", ""))
	if side == "":
		side = str(definition.get("side", ""))
	return side


static func _work_of(source_db: String) -> String:
	return str(WORK.get(source_db, source_db))


static func _build_units(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var units := {}
	var by_ref := {}
	var rvgk_boxes := {}
	var setup_refs := {}
	var placed := 0
	var boxed := 0
	var unplaced := 0
	var missing_defs := 0
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		if definition.is_empty():
			missing_defs += 1
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:u:%d" % (index + 1)
		var box := str(row.get("rvgkBox", ""))
		var world := str(row.get("worldHex", ""))
		var status := "box" if box != "" else ("on-map" if world != "" else "unplaced")
		var piece := row.duplicate(true)
		var current_re := float(definition.get("re", 0.0))
		var formation_key := UnitIdentity.formation_of(row)
		# §12.5c-A：编队油的编队键＝印面编队（注记 → `stats.formation`）优先；印面没写编队归属的件
		# 回落到 5.0a 的军级归一（同一套名字空间，同名即同编队），否则这类 RE>1 的旅/团既不能自付油
		# 也进不了任何编队，12.5c 三步全走不通。
		var formation_label := UnitIdentity.label_of(row)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "units", "hex": world, "status": status,
			"hasProfile": definition.get("profile") is Dictionary,
			"combat": bool(definition.get("combat", false)),
			"re": current_re,
			"formation": formation_key,
			"formationLabel": formation_label if formation_label != "" else formation_key,
			"currentRe": current_re, "printedRe": current_re,
			"destroyed": false, "eliminated": false,
		}, true)
		units[id] = piece
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(id)
		if box != "":
			boxed += 1
			if not rvgk_boxes.has(box):
				rvgk_boxes[box] = []
			(rvgk_boxes[box] as Array).append(id)
		elif world != "":
			placed += 1
			setup_refs[ref] = true
		else:
			unplaced += 1
	return {"units": units, "by_ref": by_ref, "rvgk_boxes": rvgk_boxes,
		"setup_refs": setup_refs, "placed": placed, "boxed": boxed,
		"unplaced": unplaced, "missing_defs": missing_defs}


static func _build_air(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var placed := {}
	var pool: Array = []
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:a:%d" % (index + 1)
		var world := str(row.get("worldHex", ""))
		var entry := str(row.get("entry", ""))
		var placement := "hex" if world != "" else ("any_airbase" if entry == "any_airbase" else "pool")
		var piece := row.duplicate(true)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "air", "hex": world, "placement": placement,
			"status": "on-map" if world != "" else "pool",
			"hasProfile": definition.get("profile") is Dictionary,
			"reduced": bool(row.get("reduced", false)),
		}, true)
		if world != "":
			placed[id] = piece
		else:
			pool.append(piece)
	return {"placed": placed, "pool": pool}


static func _build_markers(rows: Array, defs: Dictionary, by_name: Dictionary) -> Dictionary:
	var on_map: Array = []
	var by_ref := {}
	for index in rows.size():
		var row: Dictionary = rows[index]
		var ref := str(row.get("ref", ""))
		var source_db := str(row.get("source_db", ""))
		var definition := _definition_for(row, defs, by_name, source_db)
		var uid := str(row.get("unitId", definition.get("id", "")))
		var id := "mc:m:%d" % (index + 1)
		var world := str(row.get("worldHex", ""))
		var piece := row.duplicate(true)
		piece.merge({
			"id": id, "unitId": uid, "definitionId": uid, "ref": ref,
			"side": _row_side(row, definition), "work": _work_of(source_db), "sourceDb": source_db,
			"group": "marker", "hex": world,
			"status": "on-map" if world != "" else "unplaced",
		}, true)
		on_map.append(piece)
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(id)
	return {"on_map": on_map, "by_ref": by_ref}


## 从盘面 “Airbase Strength N” 标记装配本方空军基地索引（hex → side / level）；
## 无格号（unplaced）的标记不入索引。同一格重复只保留首个（当前三快照无冲突）。
static func _build_airbases(markers: Array) -> Dictionary:
	var out := {}
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		var ref := _text(marker.get("ref", ""))
		if not ref.begins_with("Airbase Strength "):
			continue
		var hex := _text(marker.get("hex", ""))
		var level_text := ref.substr("Airbase Strength ".length()).strip_edges()
		if hex == "" or not level_text.is_valid_int() or out.has(hex):
			continue
		var level := int(level_text)
		if level > 0:
			out[hex] = {"side": _text(marker.get("side", "")), "level": level,
				"markerId": _text(marker.get("id", "")), "ref": ref}
	return out


## 从盘面 “Hedgehog N” 标记装配环形工事台账（hex → level），供 §10.0 偏移表读工事等级；
## 同一格多个标记取最高级（工事升级即换标记），非 `Hedgehog N` 形状的标记不入表。
static func _build_hedgehogs(markers: Array) -> Dictionary:
	var out := {}
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		var ref := _text(marker.get("ref", ""))
		if not ref.begins_with("Hedgehog "):
			continue
		var hex := _text(marker.get("hex", ""))
		var level_text := ref.substr("Hedgehog ".length()).strip_edges()
		if hex == "" or not level_text.is_valid_int():
			continue
		var level := int(level_text)
		if level <= 0:
			continue
		if level > int(out.get(hex, 0)):
			out[hex] = level
	return out


static func _set_cursor(game: Dictionary, phasing: String, phase_name: String) -> void:
	game["cursor"] = {"first": str(game.get("firstSide", "soviet")), "phasing": phasing,
		"phase": phase_name, "turn": int(game.get("turn", 1))}
	_sync_phase(game)
	# #240：每换阶段重开战斗窗口（§9.1 每格每阶段一次、§8.1 突袭同堆判据）。
	MergedPhase.begin_combat_window(game)


static func _sync_phase(game: Dictionary) -> void:
	var cursor_v: Variant = game.get("cursor", {})
	if not cursor_v is Dictionary:
		return
	var cursor: Dictionary = cursor_v
	var phasing := str(cursor.get("phasing", ""))
	var phase_name := str(cursor.get("phase", ""))
	game["phasing"] = phasing
	game["phase"] = phase_name
	if phasing != "":
		game["activeSide"] = phasing
	game["actor"] = Phase.conducted_by(phase_name, phasing) if Phase.is_phase(phase_name) else ""


## 当前阶段行动方：反应阶段为非行动方，其余阶段为行动方（OCS §2.2/§7.0）。
## 实现已下移到 `rules/merged_phase.gd`（#224：`merged_fuel.gd` 也要按行动方取判据，
## 若本文件被它 preload 就没法反过来用燃料网），这里保留同名入口给本文件与视图侧转调。
static func phase_actor(game: Dictionary) -> String:
	return MergedPhase.actor(game)


static func _skipped_phases() -> Array:
	## 航空整备尚未接空军动作，阶段机在过渡期跳过该阶段（后续空军批次移除）。
	return [Phase.AIRCRAFT_REFIT]


static func _begin_game_turn(game: Dictionary) -> void:
	var first := str(game.get("firstSide", "soviet"))
	_set_cursor(game, first, Phase.REINFORCEMENT)
	var date := str(game.get("date", ""))
	var blocks: Array = []
	if game.get("arrivalsByDate") is Dictionary:
		var raw_blocks: Variant = (game.arrivalsByDate as Dictionary).get(date, [])
		if raw_blocks is Array:
			blocks = (raw_blocks as Array).duplicate(false)
	var entries := 0
	for raw_block: Variant in blocks:
		if raw_block is Dictionary:
			entries += ((raw_block as Dictionary).get("entries", []) as Array).size()
	game["turnArrivals"] = {"date": date, "turn": int(game.get("turn", 1)), "blocks": blocks, "entries": entries}
	_log(game, "turn-begin", {"turn": int(game.get("turn", 1)), "date": date, "arrivals": entries,
		"phase": Phase.REINFORCEMENT})


static func _log(game: Dictionary, event: String, data: Dictionary = {}) -> void:
	if not game.get("historyLog") is Array:
		game["historyLog"] = []
	(game.historyLog as Array).append({"turn": int(game.get("turn", 1)), "event": event, "data": data})


static func _terminal_turn(game: Dictionary) -> int:
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	var terminal: Dictionary = objectives.get("terminal", {}) if objectives.get("terminal") is Dictionary else {}
	var turn := int(terminal.get("turn", 0))
	if turn <= 0:
		turn = (game.get("turnDates", []) as Array).size() if game.get("turnDates") is Array else 0
	return turn


## 当前日期 + 当前行动方的待办到达块（`arrivalLog` 已记的跳过）。
## 条目 `inPlay` 只认初设盘面已提供且当前仍有在场活跃单位的 ref（`setupRefs`，含已落盘飞机）；
## 撤编/消灭后同 ref 再次到达不再被跳过。块 `conditional` / `placement` 由合并到达规则模块给出，
## `needsChoice` 表示落盘需选格或盒。
static func _unit_active(unit: Dictionary) -> bool:
	if unit.is_empty():
		return false
	if str(unit.get("hex", "")) == "" or str(unit.get("status", "")) == "withdrawn":
		return false
	return not bool(unit.get("destroyed", false)) and not bool(unit.get("eliminated", false))


static func _setup_ref_active(game: Dictionary, ref: String) -> bool:
	if ref == "":
		return false
	var setup_refs: Dictionary = game.get("setupRefs", {}) if game.get("setupRefs") is Dictionary else {}
	if not setup_refs.has(ref):
		return false
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var by_ref: Dictionary = game.get("unitsByRef", {}) if game.get("unitsByRef") is Dictionary else {}
	for raw_id: Variant in by_ref.get(ref, []):
		var unit: Variant = units.get(str(raw_id))
		if unit is Dictionary and _unit_active(unit):
			return true
	var aircraft: Dictionary = game.get("aircraft", {}) if game.get("aircraft") is Dictionary else {}
	for raw_plane: Variant in aircraft.values():
		if not raw_plane is Dictionary:
			continue
		var plane: Dictionary = raw_plane
		if str(plane.get("ref", "")) == ref and str(plane.get("status", "")) != "withdrawn" \
				and str(plane.get("hex", "")) != "":
			return true
	return false


static func _prune_setup_ref(game: Dictionary, ref: String) -> void:
	if ref == "" or not (game.get("setupRefs") is Dictionary):
		return
	if not (game.setupRefs as Dictionary).has(ref):
		return
	if not _setup_ref_active(game, ref):
		(game.setupRefs as Dictionary).erase(ref)


static func arrival_blocks(game: Dictionary, side: String = "") -> Array:
	if bool(game.get("over", false)):
		return []
	if str(game.get("phase", "")) != Phase.REINFORCEMENT:
		return []
	var actor := side if side != "" else str(game.get("activeSide", ""))
	var date := str(game.get("date", ""))
	var out: Array = []
	var log: Dictionary = game.get("arrivalLog", {}) if game.get("arrivalLog") is Dictionary else {}
	var by_date: Dictionary = game.get("arrivalsByDate", {}) if game.get("arrivalsByDate") is Dictionary else {}
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) if game.get("openingUnitDefinitions") is Dictionary else {}
	var raw_blocks: Variant = by_date.get(date, [])
	var blocks: Array = raw_blocks if raw_blocks is Array else []
	for index in blocks.size():
		var block: Dictionary = blocks[index]
		if str(block.get("side", "")) != actor:
			continue
		var key := "%s|%s|%d" % [str(block.get("date", date)), str(block.get("side", actor)), index]
		if log.has(key):
			continue
		var channel := _text(block.get("channel", ""))
		var phase := _text(block.get("phase", ""))
		var conditional := _text(block.get("condition", "")).strip_edges() != ""
		var placement := MergedArrivals.placement_of(channel, phase, conditional)
		var block_source := _text(block.get("source_db", ""))
		var entries: Array = []
		for raw_entry: Variant in block.get("entries", []):
			var entry: Dictionary = raw_entry
			var uid := _text(entry.get("unitId", ""))
			var ref := _text(entry.get("ref", ""))
			var definition: Dictionary = defs.get(uid, {}) if uid != "" and defs.get(uid) is Dictionary else {}
			entries.append({
				"ref": ref,
				"unitId": uid,
				"note": _text(entry.get("note", "")),
				"qty": _quantity(entry),
				"stepsLost": _steps_lost(entry),
				"kind": _entry_kind(definition, entry),
				"definitionMissing": (uid != "" or ref != "") and definition.is_empty(),
				"sourceDb": _text(entry.get("source_db", block_source)),
				"inPlay": _setup_ref_active(game, ref),
				"resource": Arrivals.is_resource(ref),
			})
		out.append({
			"key": key, "index": index, "date": date, "side": actor,
			"phase": phase, "channel": channel,
			"sourceDb": block_source,
			"conditional": conditional, "placement": placement,
			"needsChoice": MergedArrivals.needs_choice(placement),
			"entries": entries,
		})
	return out


static func _text(value: Variant) -> String:
	return "" if value == null else str(value)


static func _entry_kind(definition: Dictionary, entry: Dictionary) -> String:
	if not definition.is_empty():
		var kind := _normalize_kind(_text(definition.get("kind", "")))
		if kind != "":
			return kind
	var raw_kind := _normalize_kind(_text(entry.get("kind", "")).strip_edges())
	if raw_kind != "":
		return raw_kind
	var counter_kind := _text(entry.get("counterKind", "")).strip_edges().to_lower()
	if counter_kind != "":
		return counter_kind
	return "event"


static func _normalize_kind(kind: String) -> String:
	if kind in MARKER_KINDS:
		return "marker"
	if kind == "aircraft":
		return "air"
	return kind


static func _quantity(entry: Dictionary) -> int:
	var raw: Variant = entry.get("qty", 1)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return maxi(1, int(raw))
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_int():
		return maxi(1, int(str(raw)))
	return 1


## 印刷到达条目的减阶数（CRM Playbook p.16 的 “-1 step”）。合并运行层尚无步损面状态，只随待办透出。
static func _steps_lost(entry: Dictionary) -> int:
	var raw: Variant = entry.get("steps_lost", 0)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return maxi(0, int(raw))
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_int():
		return maxi(0, int(str(raw)))
	return 0


## 结束当前阶段（OCS §2.2/§7.0）。返回 Result，value = {kind, state, previous, phase, phasing, actor, turn}。
## 阶段内推进/先手清理换手时原地更新 game（value.state == game）；后手清理跨回合成功时返回下一回合新状态，
## 不改写旧状态；反应阶段须由非行动方结束；失败不改写任何状态。
## `view_units` = 调用方已有的**归一视图**（`state_view().units`），用于 §4.8a 堆叠闸门；
## 不传时闸门退回原始盘面（兼容接口口径，见 `overstack_gate`）。
static func end_phase(game: Dictionary, side: String, next_weather: Callable = Callable(),
		view_units: Dictionary = {}) -> Dictionary:
	return _advance_phase(game, side, next_weather, view_units)


static func _advance_phase(game: Dictionary, side: String, next_weather: Callable = Callable(),
		view_units: Dictionary = {}) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var cursor_v: Variant = game.get("cursor", {})
	if not cursor_v is Dictionary or (cursor_v as Dictionary).is_empty():
		return Result.failure("link:campaign-phase", "对局缺少阶段游标")
	var cursor: Dictionary = cursor_v
	var phase_name := str(cursor.get("phase", ""))
	var phasing := str(cursor.get("phasing", ""))
	if not Phase.is_phase(phase_name) or Phase.other_side(phasing).is_empty():
		return Result.failure("link:campaign-phase", "当前阶段无效：%s" % phase_name)
	var actor := Phase.conducted_by(phase_name, phasing)
	if side != actor:
		return Result.failure("link:campaign-phase-actor", "当前阶段须由 %s 结束" % actor)
	# §4.8a：段/阶段末堆叠硬闸门（增援阶段不查）。放在行动方校验之后、所有推进分支之前，
	# 使 `complete_phase`、`end_player_turn`（整回合兼容接口）与反应阶段换手走同一条判据。
	if phase_name != Phase.REINFORCEMENT:
		var stacking_gate := overstack_gate(game, side, view_units)
		if not stacking_gate.ok:
			return stacking_gate
	if phase_name == Phase.CLEANUP and phasing == str(game.get("secondSide", "axis")):
		return _finish_game_turn(game, side, next_weather)
	# 第三冬 5.0a：苏军清整阶段末结时点条件（幂等，缺台账时无操作）。
	if phase_name == Phase.CLEANUP and phasing == "soviet":
		MergedVictory.settle_cleanup(game)
		# TTW 5.0/5.0b：记账后按当时分数判突然死亡（16 / −2），命中即中途终止本局。
		var sudden := MergedVictory.screen_sudden(game)
		if not sudden.is_empty():
			game["over"] = true
			game["endedEarly"] = true
			_log(game, "terminal", {"turn": int(game.get("turn", 1)),
				"date": str(game.get("date", "")),
				"status": str((game.get("outcome", {}) as Dictionary).get("status", ""))})
			return Result.success({"kind": "turn-end", "state": game, "previous": Phase.CLEANUP,
				"phase": phase_name, "phasing": phasing, "actor": actor, "turn": int(game.get("turn", 1))})
	var advanced := Turn.advance_skipping(cursor, side, false, _skipped_phases())
	if not advanced.ok:
		return advanced
	var kind := str((advanced.value as Dictionary).get("kind", ""))
	if kind == "turn-end":
		return _finish_game_turn(game, side, next_weather)
	var next_cursor_v: Variant = (advanced.value as Dictionary).get("cursor", {})
	if not next_cursor_v is Dictionary or (next_cursor_v as Dictionary).is_empty():
		return Result.failure("link:campaign-phase", "阶段推进缺少后继阶段")
	var next_cursor: Dictionary = (next_cursor_v as Dictionary).duplicate(true)
	next_cursor["turn"] = int(game.get("turn", 1))
	game["cursor"] = next_cursor
	_sync_phase(game)
	var next_phase := str(game.get("phase", ""))
	var next_phasing := str(game.get("phasing", ""))
	var result_kind := "handoff" if next_phasing != phasing else "phase"
	_log(game, "phase-end", {"side": side, "phase": phase_name, "next": next_phase,
		"phasing": phasing, "nextPhasing": next_phasing, "actor": str(game.get("actor", ""))})
	if next_phasing != phasing:
		_log(game, "side-end", {"side": phasing, "next": next_phasing})
	return Result.success({"kind": result_kind, "state": game, "previous": phase_name, "phase": next_phase,
		"phasing": next_phasing, "actor": str(game.get("actor", "")), "turn": int(game.get("turn", 1))})


## 后手清理阶段收口：终局就地按作品分栏结算（`merged_victory.settle_end`）；非终局校验天气回调后返回下一回合新状态。
static func _finish_game_turn(game: Dictionary, side: String, next_weather: Callable) -> Dictionary:
	var first := str(game.get("firstSide", "soviet"))
	var second := str(game.get("secondSide", "axis"))
	if side != second:
		return Result.failure("link:campaign-phase-actor", "当前阶段须由 %s 结束" % second)
	var turn := int(game.get("turn", 1))
	var terminal_turn := _terminal_turn(game)
	var dates: Array = game.get("turnDates", []) if game.get("turnDates") is Array else []
	if turn >= terminal_turn:
		_log(game, "phase-end", {"side": side, "phase": Phase.CLEANUP, "next": "", "phasing": second,
			"nextPhasing": first, "actor": first})
		_log(game, "side-end", {"side": second, "next": first})
		_set_cursor(game, first, Phase.REINFORCEMENT)
		game["terminalReached"] = true
		# 第三冬 5.0a 台账收口在置 over 之前（january_victory 对终局自带闸门）；TFB/CRM 未接项在 components 里写明。
		var outcome := MergedVictory.settle_end(game)
		game["over"] = true
		game["victory"] = (outcome.get("components", {}) as Dictionary).get("thirdWinter", {})
		_log(game, "terminal", {"turn": turn, "date": str(game.get("date", "")),
			"status": str(outcome.get("status", ""))})
		return Result.success({"kind": "turn-end", "state": game, "previous": Phase.CLEANUP,
			"phase": Phase.REINFORCEMENT, "phasing": first, "actor": first, "turn": turn})
	if next_weather.is_null() or not next_weather.is_valid():
		return Result.failure("link:campaign-weather-callback", "进入下一回合须提供天气推进回调")
	if turn >= dates.size():
		return Result.failure("link:campaign-turn-dates", "回合日期已用尽")
	var next_date := str(dates[turn])
	var advanced: Variant = next_weather.call(game, next_date)
	if not advanced is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进未返回结果")
	if not bool((advanced as Dictionary).get("ok", false)):
		return advanced
	var next_state: Variant = (advanced as Dictionary).get("value", {})
	if not next_state is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进缺少新状态")
	var next_game: Dictionary = next_state
	if str(next_game.get("campaignId", "")) != str(game.get("campaignId", "")) \
			or int(next_game.get("turn", 0)) != turn + 1 or str(next_game.get("date", "")) != next_date:
		return Result.failure("link:campaign-weather", "天气推进返回的回合/日期与当前回合不一致")
	var next_weather_by_group: Variant = next_game.get("weatherByGroup", {})
	if not next_weather_by_group is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进缺少 weatherByGroup")
	for group: String in (game.get("groups", []) as Array):
		if not (next_weather_by_group as Dictionary).get(group) is Dictionary \
				or ((next_weather_by_group as Dictionary).get(group, {}) as Dictionary).is_empty():
			return Result.failure("link:campaign-weather", "天气推进缺少地图组天气：%s" % group)
	if not next_game.get("units") is Dictionary or not next_game.get("hexControl") is Dictionary:
		return Result.failure("link:campaign-weather", "天气推进丢失盘面状态")
	next_game = next_game.duplicate(false)
	var next_log: Variant = next_game.get("historyLog", [])
	next_game["historyLog"] = (next_log as Array).duplicate(true) if next_log is Array else []
	_log(next_game, "phase-end", {"side": side, "phase": Phase.CLEANUP, "next": Phase.REINFORCEMENT,
		"phasing": second, "nextPhasing": first, "actor": first})
	_log(next_game, "side-end", {"side": second, "next": first})
	_begin_game_turn(next_game)
	return Result.success({"kind": "turn-end", "state": next_game, "previous": Phase.CLEANUP,
		"phase": Phase.REINFORCEMENT, "phasing": first, "actor": first, "turn": turn + 1})


## 兼容整回合推进：从当前阶段起把行动方剩余阶段走完（逐段仍按 §2.2/§7.0 校验）。
## 先手回合结束返回同一状态（已换手到后手增援阶段）；后手回合结束如跨回合返回新状态，
## 终局则就地标记；失败不推进也不改写状态。
static func end_player_turn(game: Dictionary, next_weather: Callable = Callable()) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	var cursor_v: Variant = game.get("cursor", {})
	if not cursor_v is Dictionary or (cursor_v as Dictionary).is_empty():
		return Result.failure("link:campaign-phase", "对局缺少阶段游标")
	var phasing := str((cursor_v as Dictionary).get("phasing", ""))
	if phasing == str(game.get("secondSide", "axis")):
		var work: Dictionary = game.duplicate(true)
		var result := _run_player_turn(work, next_weather)
		if not result.ok:
			return result
		if bool(work.get("over", false)):
			_replace_state(game, work)
			return Result.success(game)
		return Result.success(result.value)
	return _run_player_turn(game, next_weather)


static func _run_player_turn(state: Dictionary, next_weather: Callable) -> Dictionary:
	var cursor_v: Variant = state.get("cursor", {})
	var start_phasing := str((cursor_v as Dictionary).get("phasing", "")) if cursor_v is Dictionary else ""
	if start_phasing == "":
		return Result.failure("link:campaign-phase", "对局缺少阶段游标")
	for _step in 16:
		var actor := phase_actor(state)
		if actor == "":
			return Result.failure("link:campaign-phase", "当前阶段没有合法行动方")
		var result := _advance_phase(state, actor, next_weather)
		if not result.ok:
			return result
		var kind := str((result.value as Dictionary).get("kind", ""))
		if kind == "turn-end":
			var next_state: Variant = (result.value as Dictionary).get("state", state)
			return Result.success(next_state if next_state is Dictionary else state)
		if str((result.value as Dictionary).get("phasing", "")) != start_phasing:
			return Result.success(state)
	return Result.failure("link:campaign-phase", "阶段推进超出上限")


static func _replace_state(game: Dictionary, source: Dictionary) -> void:
	game.clear()
	game.merge(source, true)


## 只读：某个待办到达块在当前盘面可用的落点（视图据此出行，不另写规则判据）。
## 返回 `{key, placement, channel, needsChoice, boxes, hexes, note}`：
## - `boxes` 只在 rvgk 块给（RVGK-1 / RVGK-2）；
## - `hexes` 与 `settle_arrivals` 内部 `_merged_hex_refusal` 同一套判据逐候选校验，
##   因此界面出的格就是能落的格，点了不会再被同一原因拒；
## - 未接线 / 条件 / 可选 / Deploy / 空 channel 块 `note` 给拒绝原文，`hexes` 为空。
static func arrival_options(game: Dictionary, key: String) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束")
	if str(game.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("link:campaign-arrival-phase", "到达只能在本方增援阶段结算")
	var block: Dictionary = {}
	for raw: Variant in arrival_blocks(game):
		if str((raw as Dictionary).get("key", "")) == key:
			block = raw
			break
	if block.is_empty():
		return Result.failure("link:campaign-arrival-stale", "该到达块不在当前日期与行动方的待办队列")
	var placement := str(block.get("placement", ""))
	var channel := str(block.get("channel", ""))
	var side := str(block.get("side", ""))
	var source_db := str(block.get("sourceDb", ""))
	var entries: Array = block.get("entries", []) if block.get("entries") is Array else []
	var options := {"key": key, "placement": placement, "channel": channel,
		"needsChoice": MergedArrivals.needs_choice(placement), "boxes": [], "hexes": [], "note": ""}
	var blocked: Variant = MergedArrivals.refusal(placement, channel)
	if blocked != null:
		options["note"] = str(blocked.message)
		return Result.success(options)
	var work := _work_of(source_db)
	match placement:
		"rvgk":
			options["boxes"] = ["RVGK-1", "RVGK-2"]
		"withdraw", "deadpile":
			options["note"] = "按印刷 channel 撤出/入死堆，无需选格"
		"available":
			options["note"] = "进 Available 池，无需选格"
		"fixed-hex":
			options["hexes"] = _fixed_hexes(game, channel, source_db)
		"sevastopol":
			var hex_list: Array = []
			for raw_hex: Variant in _sevastopol_city_hexes(game, work):
				var hex := str(raw_hex)
				if MergedControl.control_of(game, hex) == side and not hex_list.has(hex):
					hex_list.append(hex)
			options["hexes"] = hex_list
		_:
			var panels := MergedArrivals.panels_for(channel, entries)
			options["hexes"] = _arrival_hex_candidates(game, placement, side, entries, channel, source_db, panels)
	if (options["hexes"] as Array).is_empty() and str(options["note"]) == "":
		options["note"] = "盘面上找不到满足该块的落点"
	return Result.success(options)


## `arrival_options` 的候选格：先按落盘类别的结构条件收窄（HQ 格 / 空基格 / 可卸车格），
## 再用 `_merged_hex_refusal` 逐候选复核 —— 与 `settle_arrivals` 的校验是同一条路径。
static func _arrival_hex_candidates(game: Dictionary, placement: String, side: String,
		entries: Array, channel: String, source_db: String, panels: Array) -> Array:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var cells: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var seeds: Array = []
	if placement == "front-hq" or placement == "army-hq":
		for raw_unit: Variant in (game.units as Dictionary).values():
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			var hex := str(unit.get("hex", ""))
			if hex == "" or str(unit.get("side", "")) != side or not cells.has(hex):
				continue
			if bool(unit.get("destroyed", false)) or bool(unit.get("eliminated", false)):
				continue
			if not str(unit.get("ref", "")).contains("HQ"):
				continue
			if not seeds.has(hex):
				seeds.append(hex)
	elif placement == "airbase":
		var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		for raw_hex: Variant in bases.keys():
			var hex := str(raw_hex)
			var base: Dictionary = bases[raw_hex] if bases[raw_hex] is Dictionary else {}
			if str(base.get("side", "")) == side and not seeds.has(hex):
				seeds.append(hex)
	else:
		# detrainable：§13.3h 判「城市格或方面军 HQ 格」。城市格按 cell 属性直接收（与
		# `_detrainable_hex` 的 city_level 判据同一条）；非城市的前指 HQ 格另靠 `_front_hq_at` 收。
		for raw_hex: Variant in cells.keys():
			var cell: Dictionary = cells[raw_hex] if cells[raw_hex] is Dictionary else {}
			if not bool(cell.get("on_map", true)):
				continue
			if str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"]:
				seeds.append(str(raw_hex))
		for raw_unit: Variant in (game.units as Dictionary).values():
			if not raw_unit is Dictionary:
				continue
			var unit: Dictionary = raw_unit
			var hex := str(unit.get("hex", ""))
			if hex == "" or str(unit.get("side", "")) != side or not cells.has(hex):
				continue
			var cell_row: Dictionary = cells[hex] if cells[hex] is Dictionary else {}
			if str(cell_row.get("city_level", "")) in ["Village", "Minor City", "Major City"]:
				continue
			if _front_hq_at(game, hex) and not seeds.has(hex):
				seeds.append(hex)
	var out: Array = []
	for raw_seed: Variant in seeds:
		var hex := str(raw_seed)
		if _merged_hex_refusal(game, placement, hex, side, entries, channel, source_db, panels) == null:
			out.append(hex)
	return out


## 结算一个当前日期/当前行动方增援阶段的待办到达块。choice：{"hex": 盘面格, "airHex": 空军基地格, "box": "RVGK-1" / "RVGK-2"}。
## 落盘类别由 `MergedArrivals` 按印刷 channel 判定：withdraw / deadpile / available 无需选格；
## rvgk 选盒后直接进 RVGK 盒；front-hq / army-hq / airbase / sevastopol / fixed-hex / detrainable 校验落点后落盘
## （地面/标记进 `units`/`markers`，飞机进 `aircraft`，补给点/运输点进 `arrivalPool`，Pax/Eq/点数进 `arrivalGrants`）。
## 条件块、variable、可选规则 4.1、Deploy、未接线 channel 与未登记空 channel 均显式拒绝；失败不改写任何状态。
static func settle_arrivals(game: Dictionary, key: String, choice: Dictionary = {}) -> Dictionary:
	if bool(game.get("over", false)):
		return Result.failure("link:campaign-over", "对局已结束，不再结算到达")
	if str(game.get("phase", "")) != Phase.REINFORCEMENT:
		return Result.failure("link:campaign-arrival-phase", "到达只能在本方增援阶段结算")
	var block: Dictionary = {}
	for raw: Variant in arrival_blocks(game):
		if str((raw as Dictionary).get("key", "")) == key:
			block = raw
			break
	if block.is_empty():
		return Result.failure("link:campaign-arrival-stale", "该到达块不在当前日期与行动方的待办队列")
	var placement := str(block.get("placement", ""))
	var channel := str(block.get("channel", ""))
	var blocked: Variant = MergedArrivals.refusal(placement, channel)
	if blocked != null:
		return Result.failure(str(blocked.code), str(blocked.message))
	var side := str(block.get("side", ""))
	var source_db := str(block.get("sourceDb", ""))
	var entries: Array = block.get("entries", []) if block.get("entries") is Array else []
	var has_air := false
	var has_real := false
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var bad: Variant = _arrival_entry_refusal(entry, placement)
		if bad != null:
			return Result.failure(str(bad.code), str(bad.message))
		var kind := str(entry.get("kind", ""))
		if kind == "formation" or _is_grant(entry) or _is_reserve_marker(entry):
			continue
		has_real = true
		if kind == "air":
			has_air = true
	_ensure_arrival_ledgers(game)
	var entry_log := {"key": key, "date": str(block.get("date", "")), "side": side,
		"channel": channel, "sourceDb": source_db, "placement": placement,
		"hex": "", "airHex": "", "placed": [], "skipped": [], "withdrawn": [],
		"pooled": [], "grants": [], "applied": 0}
	var applied := 0
	if placement == "withdraw":
		applied = _settle_withdraw(game, entry_log, entries, block, key)
	elif placement == "deadpile":
		applied = _settle_deadpile(game, entry_log, entries, block, key)
	elif placement == "available":
		applied = _settle_available(game, entry_log, entries, block, key)
	elif placement == "rvgk":
		var box := str(choice.get("box", ""))
		if box not in ["RVGK-1", "RVGK-2"]:
			return Result.failure("link:campaign-arrival-box", "RVGK 到达须指定 RVGK-1 或 RVGK-2")
		for raw: Variant in entries:
			var entry: Dictionary = raw
			var kind := str(entry.get("kind", ""))
			if kind == "formation":
				continue
			if not (kind in GROUND_KINDS):
				return Result.failure("link:campaign-arrival-entry", "RVGK 到达仅支持地面单位：%s" % str(entry.get("ref", "")))
		if not (game.rvgkBoxes as Dictionary).has(box):
			(game.rvgkBoxes as Dictionary)[box] = []
		for raw: Variant in entries:
			var entry: Dictionary = raw
			var ref := str(entry.get("ref", ""))
			if str(entry.get("kind", "")) == "formation":
				(entry_log.skipped as Array).append({"ref": ref, "reason": "not-a-counter"})
				continue
			if bool(entry.get("inPlay", false)):
				(entry_log.skipped as Array).append({"ref": ref, "reason": "already-in-play"})
				continue
			for _n in int(entry.get("qty", 1)):
				var id := _place_arrival_unit(game, entry, side, "", box, key)
				if id == "":
					continue
				(entry_log.placed as Array).append({"ref": ref, "id": id, "box": box})
				applied += 1
	else:
		var hex := str(choice.get("hex", "")).strip_edges()
		var air_hex := str(choice.get("airHex", "")).strip_edges()
		if has_real:
			var refusal: Variant = null
			if placement == "airbase":
				if air_hex == "":
					air_hex = hex
				if hex == "":
					hex = air_hex
				refusal = _merged_hex_refusal(game, placement, air_hex, side, entries, channel, source_db, [])
			else:
				var panels := MergedArrivals.panels_for(channel, entries)
				refusal = _merged_hex_refusal(game, placement, hex, side, entries, channel, source_db, panels)
				if refusal == null and has_air:
					if air_hex == "":
						refusal = {"code": "link:campaign-arrival-airbase",
							"message": "该到达块的飞机条目须另给本方空军基地格（airHex）"}
					else:
						refusal = _merged_hex_refusal(game, "airbase", air_hex, side, entries, channel, source_db, [])
			if refusal != null:
				return Result.failure(str(refusal.code), str(refusal.message))
		entry_log["hex"] = hex
		entry_log["airHex"] = air_hex
		for raw: Variant in entries:
			var entry: Dictionary = raw
			var ref := str(entry.get("ref", ""))
			var kind := str(entry.get("kind", ""))
			if kind == "formation":
				(entry_log.skipped as Array).append({"ref": ref, "reason": "not-a-counter"})
				continue
			if _is_grant(entry):
				var grant := _grant_record(entry, side, block, key, hex)
				(game.arrivalGrants as Array).append(grant)
				(entry_log.grants as Array).append(grant)
				applied += 1
				continue
			if bool(entry.get("resource", false)):
				var qty := _resource_quantity(entry)
				(game.arrivalPool as Array).append({"ref": ref, "side": side, "qty": qty,
					"date": str(block.get("date", "")), "note": str(entry.get("note", "")),
					"hex": hex, "source": source_db, "channel": channel, "key": key})
				(entry_log.pooled as Array).append({"ref": ref, "qty": qty, "hex": hex, "reason": "resource"})
				applied += 1
				continue
			if bool(entry.get("inPlay", false)) and Arrivals.skippable(placement):
				(entry_log.skipped as Array).append({"ref": ref, "reason": "already-in-play"})
				continue
			for _n in int(entry.get("qty", 1)):
				var id := ""
				match kind:
					"air":
						id = _place_arrival_air(game, entry, side, air_hex, key)
					"marker":
						id = _place_arrival_marker(game, entry, side, hex, key)
					_:
						id = _place_arrival_unit(game, entry, side, hex, "", key)
				if id == "":
					continue
				(entry_log.placed as Array).append({"ref": ref, "id": id})
				applied += 1
	if applied == 0 and (entry_log.skipped as Array).is_empty():
		return Result.failure("link:campaign-arrival-empty", "该到达块没有任何可落盘条目")
	entry_log["applied"] = applied
	game.arrivalLog[key] = entry_log
	_log(game, "arrivals", {"key": key, "date": str(entry_log.date), "side": side, "channel": channel,
		"placement": placement, "applied": applied,
		"placed": (entry_log.placed as Array).size(), "withdrawn": (entry_log.withdrawn as Array).size(),
		"pooled": (entry_log.pooled as Array).size(), "grants": (entry_log.grants as Array).size()})
	return Result.success(entry_log)


static func _ensure_arrival_ledgers(game: Dictionary) -> void:
	if not game.get("arrivalLog") is Dictionary:
		game["arrivalLog"] = {}
	if not game.get("arrivalGrants") is Array:
		game["arrivalGrants"] = []
	if not game.get("arrivalPool") is Array:
		game["arrivalPool"] = []
	if not game.get("withdrawn") is Array:
		game["withdrawn"] = []
	if not game.get("deadPile") is Array:
		game["deadPile"] = []
	if not game.get("reserveMarkers") is Dictionary:
		game["reserveMarkers"] = {"soviet": 0, "axis": 0}
	if not game.get("markers") is Array:
		game["markers"] = []
	if not game.get("airPool") is Array:
		game["airPool"] = []
	if not game.get("aircraft") is Dictionary:
		game["aircraft"] = {}
	if not game.get("units") is Dictionary:
		game["units"] = {}
	if not game.get("unitsByRef") is Dictionary:
		game["unitsByRef"] = {}
	if not game.get("rvgkBoxes") is Dictionary:
		game["rvgkBoxes"] = {}
	if not game.get("arrivalSeq") is int and not game.get("arrivalSeq") is float:
		game["arrivalSeq"] = 0


static func _is_grant(entry: Dictionary) -> bool:
	if str(entry.get("ref", "")) != "":
		return false
	var kind := str(entry.get("kind", ""))
	return kind in ["points", "rp"] or (kind in ["", "event"] and not _grant_of(entry).is_empty())


## 预备队标记：TTW 为带 ref 的 marker；TFB 的无 ref 条目按印刷备注 “Reserve Marker” 识别（kind 常回退为 event）。
static func _is_reserve_marker(entry: Dictionary) -> bool:
	var ref := str(entry.get("ref", ""))
	if ref in ["Sov Reserve", "Axis Reserve"]:
		return true
	if ref != "":
		return false
	return str(entry.get("note", "")).to_lower().contains("reserve marker")


static func _arrival_entry_refusal(entry: Dictionary, placement: String) -> Variant:
	var ref := str(entry.get("ref", ""))
	var kind := str(entry.get("kind", ""))
	var note := str(entry.get("note", ""))
	var lower_note := note.to_lower()
	if kind == "formation":
		return null
	if _is_reserve_marker(entry):
		if placement != "available":
			return {"code": "link:campaign-arrival-entry",
				"message": "预备队标记到达只能出现在 Available 块"}
		return null
	if lower_note.contains("deploy") or lower_note.contains("heinrici"):
		return {"code": "link:campaign-arrival-deploy",
			"message": "Deploy / Heinrici 防御基地等部署到达规则尚未接线"}
	if ref == "":
		if _is_grant(entry):
			if _grant_of(entry).is_empty():
				return {"code": "link:campaign-arrival-entry", "message": "无 ref 补偿条目无法解析：%s" % note}
			return null
		if kind == "marker":
			return {"code": "link:campaign-arrival-entry", "message": "无 ref 标记条目无法结算：%s" % note}
		return {"code": "link:campaign-arrival-entry", "message": "无 ref 到达条目无法结算（%s）" % kind}
	if bool(entry.get("definitionMissing", false)):
		return {"code": "link:campaign-arrival-definition", "message": "到达条目缺少算子定义：%s" % ref}
	if placement == "available" and not (kind == "marker" or bool(entry.get("resource", false))):
		return {"code": "link:campaign-arrival-entry", "message": "Available 块仅支持标记类条目：%s" % ref}
	if kind == "air" or kind == "marker" or kind in GROUND_KINDS:
		return null
	return {"code": "link:campaign-arrival-entry", "message": "到达条目类别不可落盘（%s）：%s" % [kind, ref]}


## 无 ref 补偿条目（TFB 点数/补员）：truck/wagon points 与 Pax / Eq（AR4/AR5）逐条记账。混合多授予条目暂不解析。
## 原始条目有时缺 counterKind / kind（回退为 event），故同时按备注中是否含点数/补员关键字识别。
static func _grant_of(entry: Dictionary) -> Dictionary:
	var kind := str(entry.get("kind", ""))
	var note := str(entry.get("note", ""))
	var lower := note.to_lower()
	if kind in ["points", "rp"] or kind in ["", "event"]:
		if lower.contains("pax") and lower.contains("eq"):
			return {}
		if lower.contains("truck point") or lower.contains("wagon point"):
			var points := _first_int(note)
			if points <= 0:
				points = 1
			return {"grant": "truck-points" if lower.contains("truck point") else "wagon-points",
				"qty": points}
		if kind == "points":
			return {}
		if lower.contains("pax"):
			var pax := _first_int(note)
			if pax <= 0:
				pax = 1
			return {"grant": "pax", "qty": pax}
		if lower.contains("eq"):
			var eq := _first_int(note)
			if eq <= 0:
				eq = 1
			var armor := 0
			if lower.contains("ar5") or lower.contains("eq5"):
				armor = 5
			elif lower.contains("ar4") or lower.contains("eq4"):
				armor = 4
			return {"grant": "equipment", "qty": eq, "armorRating": armor}
	return {}


static func _grant_record(entry: Dictionary, side: String, block: Dictionary, key: String, hex: String) -> Dictionary:
	var parsed := _grant_of(entry)
	var out := {"date": str(block.get("date", "")), "side": side,
		"sourceDb": str(block.get("sourceDb", "")), "source": "link:campaign-arrival",
		"key": key, "ref": str(entry.get("ref", "")), "note": str(entry.get("note", "")),
		"grant": str(parsed.get("grant", "")), "qty": int(parsed.get("qty", 1))}
	if hex != "":
		out["hex"] = hex
	if parsed.has("armorRating"):
		out["armorRating"] = int(parsed.get("armorRating", 0))
	return out


static func _first_int(text: String) -> int:
	var digits := ""
	for index in text.length():
		var ch := text.substr(index, 1)
		if ch >= "0" and ch <= "9":
			digits += ch
		elif digits != "":
			break
	return int(digits) if digits != "" else 0


## 从关键字左侧最近一段数字取数量（如 “2 Truck Points”“1 Wagon Point”“4 SP”）；找不到返回 0。
static func _count_before(text: String, keyword: String) -> int:
	var lower := text.to_lower()
	var pos := lower.rfind(keyword)
	if pos < 0:
		return 0
	var index := pos - 1
	while index >= 0 and lower.substr(index, 1) == " ":
		index -= 1
	var end := index
	while index >= 0:
		var ch := lower.substr(index, 1)
		if ch >= "0" and ch <= "9":
			index -= 1
		else:
			break
	if index == end:
		return 0
	return int(lower.substr(index + 1, end - index))


static func _resource_quantity(entry: Dictionary) -> int:
	var ref := str(entry.get("ref", ""))
	var note := str(entry.get("note", ""))
	var found := 0
	if ref == "Supply Point":
		found = _count_before(note, "sp")
	elif ref.begins_with("Truck Points"):
		found = _count_before(note, "truck point")
	elif ref.begins_with("Wagon Points"):
		found = _count_before(note, "wagon point")
	if found > 0:
		return found
	return _quantity(entry)


static func _settle_withdraw(game: Dictionary, entry_log: Dictionary, entries: Array,
		block: Dictionary, key: String) -> int:
	var date := str(block.get("date", ""))
	var side := str(block.get("side", ""))
	var source_db := str(block.get("sourceDb", ""))
	var apply_expand := source_db == "tfb"
	var applied := 0
	var markers_changed := false
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var ref := str(entry.get("ref", ""))
		var kind := str(entry.get("kind", ""))
		var note := str(entry.get("note", ""))
		if kind == "formation":
			(entry_log.skipped as Array).append({"ref": ref, "reason": "not-a-counter"})
			continue
		if ref == "" and _is_grant(entry):
			var parsed := _grant_of(entry)
			var point_rec := {"kind": "grant", "grant": str(parsed.get("grant", "")),
				"qty": int(parsed.get("qty", 1)), "note": note, "date": date, "side": side,
				"key": key, "source": "link:campaign-arrival"}
			if parsed.has("armorRating"):
				point_rec["armorRating"] = int(parsed.get("armorRating", 0))
			(game.withdrawn as Array).append(point_rec)
			var point_log := {"ref": "", "note": note, "kind": "grant",
				"grant": str(parsed.get("grant", "")), "qty": int(parsed.get("qty", 1))}
			if parsed.has("armorRating"):
				point_log["armorRating"] = int(parsed.get("armorRating", 0))
			(entry_log.withdrawn as Array).append(point_log)
			applied += 1
			continue
		var done := 0
		match kind:
			"marker":
				var tiles: Array = game.markers
				for index in range(tiles.size() - 1, -1, -1):
					var tile: Dictionary = tiles[index]
					if str(tile.get("ref", "")) != ref or str(tile.get("hex", "")) == "" \
							or (side != "" and str(tile.get("side", "")) != side):
						continue
					var marker_id := str(tile.get("id", ""))
					tiles.remove_at(index)
					markers_changed = true
					(game.withdrawn as Array).append({"ref": ref, "id": marker_id, "date": date,
						"side": side, "source": "link:campaign-arrival", "kind": "marker", "key": key})
					(entry_log.withdrawn as Array).append({"ref": ref, "id": marker_id, "kind": "marker"})
					done += 1
			"air":
				var planes: Dictionary = game.aircraft
				for raw_id: Variant in planes.keys():
					var plane: Dictionary = planes[raw_id]
					if str(plane.get("ref", "")) != ref or str(plane.get("hex", "")) == "" \
							or str(plane.get("status", "")) == "withdrawn":
						continue
					if side != "" and str(plane.get("side", "")) != side:
						continue
					plane["hex"] = ""
					plane["status"] = "withdrawn"
					(game.withdrawn as Array).append({"ref": ref, "id": str(raw_id), "date": date,
						"side": side, "source": "link:campaign-arrival", "kind": "air", "key": key})
					(entry_log.withdrawn as Array).append({"ref": ref, "id": str(raw_id), "kind": "air"})
					done += 1
				var pool: Array = game.airPool
				for index in range(pool.size() - 1, -1, -1):
					var piece: Dictionary = pool[index]
					if str(piece.get("ref", "")) != ref:
						continue
					if side != "" and str(piece.get("side", "")) != side:
						continue
					var pool_id := str(piece.get("id", ""))
					pool.remove_at(index)
					(game.withdrawn as Array).append({"ref": ref, "id": pool_id, "date": date,
						"side": side, "source": "link:campaign-arrival", "kind": "air-pool", "key": key})
					(entry_log.withdrawn as Array).append({"ref": ref, "id": pool_id, "kind": "air-pool"})
					done += 1
				_prune_setup_ref(game, ref)
			_:
				for id: String in _withdraw_unit_ids(game, ref, side, apply_expand):
					var unit: Dictionary = (game.units as Dictionary)[id]
					if not unit.is_empty() and str(unit.get("hex", "")) != "" and not bool(unit.get("destroyed", false)):
						game["placedUnitCount"] = maxi(0, int(game.get("placedUnitCount", 0)) - 1)
					unit["hex"] = ""
					unit["status"] = "withdrawn"
					(game.withdrawn as Array).append({"ref": ref, "id": id, "date": date, "side": side,
						"source": "link:campaign-arrival", "kind": "ground", "key": key,
						"unitRef": str(unit.get("ref", ""))})
					(entry_log.withdrawn as Array).append({"ref": ref, "id": id, "kind": "ground",
						"unitRef": str(unit.get("ref", ""))})
					_prune_setup_ref(game, str(unit.get("ref", "")))
					done += 1
				if apply_expand:
					done += _withdraw_dead_pile(game, entry_log, ref, side, date, key)
		if done == 0:
			(entry_log.skipped as Array).append({"ref": ref, "reason": "not-in-play"})
			continue
		applied += done
	if markers_changed:
		_rebuild_marker_index(game)
	return applied


static func _withdraw_unit_ids(game: Dictionary, ref: String, side: String, allow_expand: bool) -> Array:
	var units: Dictionary = game.units
	var by_ref: Dictionary = game.unitsByRef
	var prefix := _formation_prefix(ref) if allow_expand else ""
	var ids: Array = []
	var seen := {}
	var raw_exact: Variant = by_ref.get(ref, [])
	for raw_id: Variant in raw_exact:
		var id := str(raw_id)
		var unit: Dictionary = units.get(id, {}) if units.get(id) is Dictionary else {}
		if _unit_withdrawable(unit, side):
			ids.append(id)
			seen[id] = true
	if prefix != "":
		var match_ref := "%s " % prefix
		for raw_id: Variant in units.keys():
			var id := str(raw_id)
			if seen.has(id):
				continue
			var unit: Dictionary = units[raw_id]
			if not str(unit.get("ref", "")).begins_with(match_ref):
				continue
			if not _unit_withdrawable(unit, side):
				continue
			ids.append(id)
			seen[id] = true
	return ids


static func _unit_withdrawable(unit: Dictionary, side: String) -> bool:
	if unit.is_empty() or str(unit.get("hex", "")) == "" or bool(unit.get("destroyed", false)):
		return false
	if side != "" and str(unit.get("side", "")) != side:
		return false
	return true


static func _formation_prefix(ref: String) -> String:
	for suffix: String in FORMATION_SUFFIXES:
		if ref.ends_with(suffix) and ref.length() > suffix.length():
			return ref.substr(0, ref.length() - suffix.length())
	return ""


static func _withdraw_dead_pile(game: Dictionary, entry_log: Dictionary, ref: String, side: String,
		date: String, key: String) -> int:
	var dead: Array = game.deadPile
	var prefix := _formation_prefix(ref)
	var match_prefix := "%s " % prefix if prefix != "" else ""
	var done := 0
	for index in range(dead.size() - 1, -1, -1):
		var row: Variant = dead[index]
		if not row is Dictionary:
			continue
		var dead_ref := str((row as Dictionary).get("ref", ""))
		var matched := dead_ref == ref or (match_prefix != "" and dead_ref.begins_with(match_prefix))
		if not matched:
			continue
		if side != "" and not str((row as Dictionary).get("side", "")).is_empty() \
				and str((row as Dictionary).get("side", "")) != side:
			continue
		dead.remove_at(index)
		(game.withdrawn as Array).append({"ref": dead_ref, "date": date, "side": side,
			"source": "link:campaign-arrival", "kind": "dead-pile", "forRef": ref, "key": key})
		(entry_log.withdrawn as Array).append({"ref": dead_ref, "kind": "dead-pile"})
		done += 1
	return done


static func _settle_deadpile(game: Dictionary, entry_log: Dictionary, entries: Array,
		block: Dictionary, key: String) -> int:
	var side := str(block.get("side", ""))
	var date := str(block.get("date", ""))
	var source_db := str(block.get("sourceDb", ""))
	var applied := 0
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var ref := str(entry.get("ref", ""))
		var kind := str(entry.get("kind", ""))
		if kind == "formation":
			(entry_log.skipped as Array).append({"ref": ref, "reason": "not-a-counter"})
			continue
		if _is_grant(entry):
			var grant := _grant_record(entry, side, block, key, "")
			(game.arrivalGrants as Array).append(grant)
			(entry_log.grants as Array).append(grant)
			applied += 1
			continue
		var qty := int(entry.get("qty", 1))
		for _n in qty:
			(game.deadPile as Array).append({"ref": ref, "side": side,
				"note": str(entry.get("note", "")), "source_db": source_db,
				"date": date, "source": "link:campaign-arrival", "key": key})
		(entry_log.pooled as Array).append({"ref": ref, "qty": qty, "pile": "dead"})
		applied += 1
	return applied


static func _settle_available(game: Dictionary, entry_log: Dictionary, entries: Array,
		block: Dictionary, key: String) -> int:
	var side := str(block.get("side", ""))
	var date := str(block.get("date", ""))
	var source_db := str(block.get("sourceDb", ""))
	var channel := str(block.get("channel", ""))
	var applied := 0
	for raw: Variant in entries:
		var entry: Dictionary = raw
		var ref := str(entry.get("ref", ""))
		var kind := str(entry.get("kind", ""))
		var qty := int(entry.get("qty", 1))
		if _is_reserve_marker(entry):
			var bucket: Dictionary = game.reserveMarkers
			bucket[side] = int(bucket.get(side, 0)) + qty
			(entry_log.pooled as Array).append({"ref": ref, "qty": qty, "reserve": true})
		else:
			(game.arrivalPool as Array).append({"ref": ref, "side": side, "qty": qty,
				"date": date, "note": str(entry.get("note", "")), "source": source_db,
				"kind": kind, "channel": channel, "key": key})
			(entry_log.pooled as Array).append({"ref": ref, "qty": qty, "reserve": false})
		applied += 1
	return applied


## 落点校验：盘面格/敌方战斗单位（§13.6b）、HQ 格与 Hungarian A/B 图限定、空军基地与 §14.2a 容量、
## 点名印刷格、塞瓦斯托波尔城格（CRM Playbook p.16 转隶到达）、可卸车格（城市格或方面军 HQ 格）。
## 塞瓦斯托波尔到达按地图库 `city_name` 派生两城格，并要求该格由到达方控制（与 06 层同一口径）：
## 控制方走 `merged_control.gd`（`hexControl` → 在场单位 → 初设归轴心），因此 9 月的轴心转隶到达
## 在苏军夺城后会被拒，而不是把轴心师塞进敌方城格。
static func _merged_hex_refusal(game: Dictionary, placement: String, hex: String, side: String,
		entries: Array, channel: String, source_db: String, panels: Array) -> Variant:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	if hex == "" or not hexes.has(hex):
		return {"code": "link:campaign-arrival-hex", "message": "到达落点必须是盘面格"}
	var cell: Dictionary = hexes[hex] if hexes[hex] is Dictionary else {}
	if not bool(cell.get("on_map", true)):
		return {"code": "link:campaign-arrival-hex", "message": "到达落点不在盘面内"}
	if _enemy_combat_at(game, hex, side):
		return {"code": "link:campaign-arrival-enemy-hex", "message": "到达落点不得有敌方战斗单位（§13.6b）"}
	if placement == "front-hq" or placement == "army-hq":
		if not panels.is_empty() and not Arrivals.hex_in_panels(board, hex, panels):
			return {"code": "link:campaign-arrival-panel", "message": "该到达块限 A/B 图上的 HQ 格"}
		if _hq_at(game, hex, side):
			return null
		return {"code": "link:campaign-arrival-hq",
			"message": "到达落点须为苏军方面军级 HQ 格" if placement == "front-hq" else "到达落点须为轴心集团军/集团军群级 HQ 格"}
	if placement == "airbase":
		var bases: Dictionary = game.get("airBases", {}) if game.get("airBases") is Dictionary else {}
		var base: Dictionary = bases.get(hex, {}) if bases.get(hex) is Dictionary else {}
		if base.is_empty() or str(base.get("side", "")) != side:
			return {"code": "link:campaign-arrival-airbase", "message": "到达落点须为本方空军基地格"}
		var need := 0
		for raw: Variant in entries:
			var entry: Dictionary = raw
			if str(entry.get("kind", "")) != "air":
				continue
			if bool(entry.get("inPlay", false)) and Arrivals.skippable(placement):
				continue
			need += int(entry.get("qty", 1))
		var used := 0
		for raw_plane: Variant in (game.aircraft as Dictionary).values():
			if str((raw_plane as Dictionary).get("hex", "")) == hex:
				used += 1
		if used + need > Arrivals.airbase_capacity(int(base.get("level", 0))):
			return {"code": "link:campaign-arrival-airbase-capacity",
				"message": "空军基地活跃飞机超出 §14.2a 容量（等级 +4）"}
		return null
	if placement == "sevastopol":
		var city := _sevastopol_city_hexes(game, _work_of(source_db))
		if city.is_empty():
			return {"code": "link:campaign-arrival-sevastopol", "message": "塞瓦斯托波尔城格无法在封版地图解析"}
		if not city.has(hex):
			return {"code": "link:campaign-arrival-sevastopol",
				"message": "塞瓦斯托波尔到达须落在 %s" % ", ".join(city)}
		var owner := MergedControl.control_of(game, hex)
		if owner != side:
			return {"code": "link:campaign-arrival-sevastopol",
				"message": "塞瓦斯托波尔到达须落在本方控制的城格（当前 %s）" % owner}
		return null
	if placement == "fixed-hex":
		var allowed := _fixed_hexes(game, channel, source_db)
		if allowed.is_empty():
			return {"code": "link:campaign-arrival-fixed-hex", "message": "该到达渠道的点名格无法解析"}
		if not allowed.has(hex):
			return {"code": "link:campaign-arrival-fixed-hex", "message": "该到达块须落在点名格（%s）" % ", ".join(allowed)}
		return null
	if placement == "detrainable":
		if not _detrainable_hex(game, hex):
			return {"code": "link:campaign-arrival-detrainable",
				"message": "到达落点须为可卸车格（城市格或方面军 HQ 格，§13.3h）"}
		return null
	return null


static func _enemy_combat_at(game: Dictionary, hex: String, side: String) -> bool:
	for raw: Variant in (game.units as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("hex", "")) != hex or str(unit.get("side", "")) == side:
			continue
		if bool(unit.get("combat", false)) and not bool(unit.get("destroyed", false)) \
				and not bool(unit.get("eliminated", false)):
			return true
	return false


static func _hq_at(game: Dictionary, hex: String, side: String) -> bool:
	for raw: Variant in (game.units as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("hex", "")) != hex or str(unit.get("side", "")) != side:
			continue
		if bool(unit.get("destroyed", false)) or bool(unit.get("eliminated", false)):
			continue
		var ref := str(unit.get("ref", ""))
		if ref.contains("HQ") and Arrivals.hq_site_ok(side, Arrivals.hq_level(ref)):
			return true
	return false


static func _front_hq_at(game: Dictionary, hex: String) -> bool:
	for raw: Variant in (game.units as Dictionary).values():
		if not raw is Dictionary:
			continue
		var unit: Dictionary = raw
		if str(unit.get("hex", "")) != hex:
			continue
		if bool(unit.get("destroyed", false)) or bool(unit.get("eliminated", false)):
			continue
		if Arrivals.hq_level(str(unit.get("ref", ""))) == "front":
			return true
	return false


static func _detrainable_hex(game: Dictionary, hex: String) -> bool:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	if not hexes.has(hex):
		return false
	var cell: Dictionary = hexes[hex] if hexes[hex] is Dictionary else {}
	if not bool(cell.get("on_map", true)):
		return false
	if str(cell.get("city_level", "")) in ["Village", "Minor City", "Major City"]:
		return true
	return _front_hq_at(game, hex)


static func _fixed_hexes(game: Dictionary, channel: String, source_db: String) -> Array:
	return _printed_hexes(game, _work_of(source_db), MergedArrivals.fixed_hex_tokens(channel))


## 印刷格 token（如 `D14.03`、`F10.04`）→ 合并封版地图世界格；先走 `LinkMap.to_world`，再按 `sources` 兜底。
static func _printed_hexes(game: Dictionary, work: String, tokens: Array) -> Array:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var out: Array = []
	for raw_token: Variant in tokens:
		var token := str(raw_token)
		var hex := LinkMap.to_world(board, work, token)
		if hex == "" or not hexes.has(hex):
			hex = ""
			for raw_hex: Variant in hexes.keys():
				var row: Dictionary = hexes[raw_hex] if hexes[raw_hex] is Dictionary else {}
				for raw_src: Variant in row.get("sources", []):
					if not raw_src is Dictionary:
						continue
					var src: Dictionary = raw_src
					if str(src.get("hex", "")).to_upper() == token \
							and (str(src.get("work", "")) == work or str(src.get("work", "")) == ""):
						hex = str(raw_hex)
						break
				if hex != "":
					break
		if hex != "" and not out.has(hex):
			out.append(hex)
	return out


## 塞瓦斯托波尔城格：按合并盘面地图库 `city_name=Sevastopol` 派生（CRM 10.04 / 11.05 → M80.4 / M81.5，
## 与 06 层同一口径）；盘面缺该地名时才回退 CRM 印刷格投影（`merged_arrivals.gd::sevastopol_hexes`）。
static func _sevastopol_city_hexes(game: Dictionary, work: String) -> Array:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var city := MergedControl.city_hexes(board, work, "Sevastopol")
	if city.is_empty():
		city = _printed_hexes(game, work, MergedArrivals.sevastopol_hexes())
	return city


static func _rebuild_marker_index(game: Dictionary) -> void:
	var by_ref := {}
	var tiles: Array = game.get("markers", []) if game.get("markers") is Array else []
	for raw: Variant in tiles:
		if not raw is Dictionary:
			continue
		var tile: Dictionary = raw
		var ref := str(tile.get("ref", ""))
		if ref == "" or str(tile.get("hex", "")) == "":
			continue
		if not by_ref.has(ref):
			by_ref[ref] = []
		(by_ref[ref] as Array).append(str(tile.get("id", "")))
	game["markersByRef"] = by_ref


static func _next_arrival_id(game: Dictionary, prefix: String) -> String:
	var seq := int(game.get("arrivalSeq", 0)) + 1
	game["arrivalSeq"] = seq
	return "mc:%s:r:%d" % [prefix, seq]


static func _place_arrival_unit(game: Dictionary, entry: Dictionary, side: String,
		hex: String, box: String, key: String) -> String:
	var uid := str(entry.get("unitId", ""))
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) if game.get("openingUnitDefinitions") is Dictionary else {}
	var definition: Dictionary = defs.get(uid, {}) if uid != "" and defs.get(uid) is Dictionary else {}
	if definition.is_empty() or str(entry.get("kind", "")) not in GROUND_KINDS:
		return ""
	var id := _next_arrival_id(game, "u")
	var ref := str(entry.get("ref", ""))
	_prune_setup_ref(game, ref)
	var source_db := str(entry.get("sourceDb", ""))
	var current_re := float(definition.get("re", 0.0))
	var formation_key := UnitIdentity.formation_of(entry)
	var formation_label := UnitIdentity.label_of(entry)
	var piece := {"id": id, "unitId": uid, "definitionId": uid, "ref": ref, "side": side,
		"work": _work_of(source_db), "sourceDb": source_db, "group": "units", "hex": hex,
		"status": "box" if box != "" else "on-map",
		"hasProfile": definition.get("profile") is Dictionary,
		"combat": bool(definition.get("combat", false)),
		"re": current_re,
		"formation": formation_key,
		"formationLabel": formation_label if formation_label != "" else formation_key,
		"currentRe": current_re, "printedRe": current_re,
		"destroyed": false, "eliminated": false,
		"source": "link:campaign-arrival", "arrivedOn": str(game.get("date", "")), "arrivalKey": key}
	if box != "":
		piece["rvgkBox"] = box
	(game.units as Dictionary)[id] = piece
	if not (game.unitsByRef as Dictionary).has(ref):
		(game.unitsByRef as Dictionary)[ref] = []
	(game.unitsByRef as Dictionary)[ref].append(id)
	if box != "":
		var boxes: Dictionary = game.rvgkBoxes
		if not boxes.has(box):
			boxes[box] = []
		(boxes[box] as Array).append(id)
		game["boxedUnitCount"] = int(game.get("boxedUnitCount", 0)) + 1
	else:
		game["placedUnitCount"] = int(game.get("placedUnitCount", 0)) + 1
	return id


static func _place_arrival_air(game: Dictionary, entry: Dictionary, side: String,
		hex: String, key: String) -> String:
	if str(entry.get("kind", "")) != "air":
		return ""
	var id := _next_arrival_id(game, "a")
	var ref := str(entry.get("ref", ""))
	_prune_setup_ref(game, ref)
	var uid := str(entry.get("unitId", ""))
	var defs: Dictionary = game.get("openingUnitDefinitions", {}) if game.get("openingUnitDefinitions") is Dictionary else {}
	var definition: Dictionary = defs.get(uid, {}) if uid != "" and defs.get(uid) is Dictionary else {}
	var source_db := str(entry.get("sourceDb", ""))
	(game.aircraft as Dictionary)[id] = {"id": id, "unitId": uid, "definitionId": uid,
		"ref": str(entry.get("ref", "")), "side": side, "work": _work_of(source_db),
		"sourceDb": source_db, "group": "air", "hex": hex, "placement": "hex",
		"status": "on-map", "hasProfile": definition.get("profile") is Dictionary,
		"reduced": false, "source": "link:campaign-arrival",
		"arrivedOn": str(game.get("date", "")), "arrivalKey": key}
	return id


static func _place_arrival_marker(game: Dictionary, entry: Dictionary, side: String,
		hex: String, key: String) -> String:
	var id := _next_arrival_id(game, "m")
	var uid := str(entry.get("unitId", ""))
	var source_db := str(entry.get("sourceDb", ""))
	(game.markers as Array).append({"id": id, "unitId": uid, "definitionId": uid,
		"ref": str(entry.get("ref", "")), "side": side, "work": _work_of(source_db),
		"sourceDb": source_db, "group": "marker", "hex": hex, "status": "on-map",
		"source": "link:campaign-arrival", "arrivedOn": str(game.get("date", "")), "arrivalKey": key})
	_rebuild_marker_index(game)
	return id