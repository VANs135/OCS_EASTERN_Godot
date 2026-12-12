extends RefCounted

## TTW 07 「胡贝口袋」p.49 的三条硬约束：两个方面军全程进攻（姿态不可改）、
## RVGK 盒与标记都不使用（3.5b 最低保有量不查）、1 Pz A HQ 一次性转移已登记。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Posture := preload("res://works/third-winter/rules/campaign_posture.gd")
const Rvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const ScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const Luftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")
const OffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")

const PACK_REL := "works/third-winter/data/packs/%s"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var state := _state("07-opening-data.json", "07-hubes-pocket", expect)
	if state.is_empty():
		return
	_test_posture_lock(state, expect)
	_test_rvgk_exempt(state, expect)
	_test_hq_relocation(expect)
	_test_offmap_air_bases(expect)
	_test_luftflotte_immobile(state, expect)
	_test_campaign_contrast(expect)


## p.49：第 1、第 2 乌克兰全程 Offensive，任何切换都该被拒。
static func _test_posture_lock(state: Dictionary, expect: Callable) -> void:
	var fronts: Array = state.get("campaign", {}).get("fronts", [])
	expect.call(fronts.size() == 2, "07 两个方面军")
	for front: Dictionary in fronts:
		expect.call(bool(front.get("alwaysOffensive", false)), "07 方面军全程进攻标记")
	var armed: Dictionary = state.duplicate(true)
	armed["cursor"] = {"phase": "reinforcement", "phasing": "soviet"}
	var refused := Posture.apply(armed, "soviet", {"type": Posture.TYPE_CHANGE, "front": 1,
		"posture": "regrouping"}, {})
	expect.call(not refused.ok
		and str(refused.get("errorCode", "")) == "campaign_posture_scenario_locked",
		"07 姿态切换被剧本锁定")
	expect.call(str(Posture.front_by_number(armed, 1).get("posture", "")) == "offensive",
		"07 被拒后姿态不变")


## p.49：RVGK 盒与标记都不使用，3.5b 的最低保有量一律为 0。
static func _test_rvgk_exempt(state: Dictionary, expect: Callable) -> void:
	var data := _data("07-opening-data.json", "07-hubes-pocket")
	var report := Rvgk.minimums(state, data)
	expect.call(not report.is_empty(), "07 RVGK 报表可取")
	for key: String in report:
		expect.call(int(report[key].get("need", -1)) == 0, "07 RVGK %s 不设最低量" % key)
	expect.call(Rvgk.minimum_due(state, data) == "", "07 增援阶段不被 RVGK 最低量拦住")


## 1 Pz A HQ 一次性转移：剧本规则表登记在 campaign-scenario-rules.json。
static func _test_hq_relocation(expect: Callable) -> void:
	var raw := FileAccess.get_file_as_string(
		"res://works/third-winter/data/campaign-scenario-rules.json")
	var parsed: Variant = JSON.parse_string(raw)
	expect.call(parsed is Dictionary, "剧本规则表可读")
	if not parsed is Dictionary:
		return
	var row: Variant = (parsed as Dictionary).get("scenarios", {}).get("07-hubes-pocket", {})
	expect.call(row is Dictionary and (row as Dictionary).has("hqRelocation"),
		"07 登记 1 Pz A HQ 转移")
	if row is Dictionary:
		var spec: Dictionary = (row as Dictionary).get("hqRelocation", {})
		expect.call(str(spec.get("side", "")) == "axis", "转移只限轴心")
		expect.call(str(spec.get("definition", "")) != "", "转移指定 HQ 算子")


## 06 p.43：两个离图 3 级基地，距 C 图东缘 10 格，免费整补、可收 SP、无巡逻区。
static func _test_offmap_air_bases(expect: Callable) -> void:
	var data := _data("06-opening-data.json", "06-rumanian-finish")
	if data.is_empty():
		expect.call(false, "06 数据包可读")
		return
	expect.call(OffmapAir.configured(data), "06 登记离图空军基地")
	expect.call(OffmapAir.base_count(data) == 2, "06 两处基地")
	expect.call(OffmapAir.level(data) == 3, "06 基地按 3 级")
	expect.call(OffmapAir.refit_capacity(data) == 6, "06 每处每阶段 6 架")
	expect.call(OffmapAir.free_refit(data), "06 免费整补")
	expect.call(OffmapAir.accepts_supply(data), "06 盒内可放到达 SP")
	expect.call(not OffmapAir.has_patrol_zone(data), "06 不设巡逻区")
	var box := {"kind": "off-map-air", "box": "east"}
	expect.call(OffmapAir.is_box(box), "认 06 离图盒位")
	expect.call(OffmapAir.usable(box, "soviet", data), "苏军可用")
	expect.call(not OffmapAir.usable(box, "axis", data), "轴心不可用")
	expect.call(not OffmapAir.usable({"kind": "off-map-air"}, "soviet", data),
		"1.3 罗马尼亚盒不算 06 盒")
	# 东缘某格恰 10 格；深入地图的格大于 10 格。
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var east := ""
	for hex: String in graph.get("neighbors", {}):
		if hex.begins_with("C") and OffmapAir.distance_to(hex, data) == 10:
			east = hex
			break
	expect.call(east != "", "存在距盒 10 格的 C 图东缘格")
	if east != "":
		expect.call(OffmapAir.short_range(east, data), "东缘格按短程")
		expect.call(OffmapAir.range_error(east, 10, data) == "", "东缘格在 10 格航程内")
		expect.call(OffmapAir.range_error(east, 9, data) == "barrage_range",
			"9 格航程到不了东缘（盒本身就在 10 格外）")
	var deep := "C5.10"
	expect.call(OffmapAir.distance_to(deep, data) > 10, "深入地图的格超过 10 格")
	expect.call(OffmapAir.range_error(deep, 4, data) == "barrage_range", "超出航程按 barrage_range 拒")


## 07 p.52：A1.30/A2.17 免费整补，但 Luftflotte 4 HQ 不得移动。
static func _test_luftflotte_immobile(state: Dictionary, expect: Callable) -> void:
	var data := _data("07-opening-data.json", "07-hubes-pocket")
	var bases: Array = state.get("opening", {}).get("airBases", [])
	var free := {}
	for base: Dictionary in bases:
		if bool(base.get("freeRefit", false)):
			free[str(base.get("hex", ""))] = true
	expect.call(free.has("A1.30") and free.has("A2.17"), "07 A1.30/A2.17 免费整补")
	expect.call(not free.has("A27.17"), "07 其他基地仍付 1T")
	var hq_id := ""
	for id: String in state.get("opening", {}).get("units", {}):
		if str(state.opening.units[id].get("definition", "")) == "luftflotte-hq:id:4359":
			hq_id = id
			break
	expect.call(hq_id != "", "07 库内有 Luftflotte 4 HQ")
	if hq_id == "":
		return
	var armed: Dictionary = state.duplicate(true)
	armed["cursor"] = {"phase": "movement", "phasing": "axis"}
	var refused := Luftflotte.check_move(armed, "axis", hq_id, ["A27.17"], data)
	expect.call(not bool(refused.get("ok", true))
		and str(refused.get("errorCode", "")) == "movement_scenario_immobile",
		"Luftflotte 4 HQ 移动被剧本锁拒")
	var hq: Dictionary = state.opening.units[hq_id]
	expect.call(ScenarioRules.immobile_error(data, hq) != "", "剧本锁给出说明")
	expect.call(ScenarioRules.immobile_error(data, {"definition": "hq:id:4146"}) == "",
		"1 Pz A HQ 不在锁名单里")


## 对照：01 仍按 3.5b 查最低保有量，说明 07 的豁免不是全局放宽。
static func _test_campaign_contrast(expect: Callable) -> void:
	var state := _state("01-opening-data.json", "01-dnepr-battles", expect)
	if state.is_empty():
		return
	var data := _data("01-opening-data.json", "01-dnepr-battles")
	var report := Rvgk.minimums(state, data)
	var nonzero := false
	for key: String in report:
		if int(report[key].get("need", 0)) > 0:
			nonzero = true
	expect.call(nonzero, "01 仍按 3.5b 设最低保有量")


static func _state(file: String, id: String, expect: Callable) -> Dictionary:
	var data := _data(file, id)
	if data.is_empty():
		expect.call(false, "%s 数据包可读" % id)
		return {}
	var made := Campaign.create_record(data.opening, 9.0, data)
	expect.call(made.ok, "%s 可建盘" % id)
	if not made.ok:
		return {}
	return made.value.state


static func _data(file: String, id: String) -> Dictionary:
	var bundle := ScorpionData.read_for(PACK_REL % file, id)
	return bundle.value if bundle.ok else {}