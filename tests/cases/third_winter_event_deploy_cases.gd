extends RefCounted

## TTW 1.9 R-41-42：事件结算时把可用要塞单位落到轴心控制城市。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignEventEffects := preload("res://works/third-winter/rules/campaign_event_effects.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（R-41）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	_strip_fortresses(state, data)
	var result: Dictionary = CampaignEventEffects._deploy_fortresses_alerts(state, {
		"kind": "deploy-fortresses-alerts", "side": "axis", "fortresses": "all", "alerts": 5}, data)
	expect.call(result.ok, result.get("error", "R-41 事件结算"))
	var detail: Dictionary = result.get("detail", {})
	var placed: Array = detail.get("placed", [])
	expect.call(not placed.is_empty(), "R-41 至少落一个可用要塞单位")
	if not placed.is_empty():
		var first: Dictionary = placed[0]
		var unit_id := str(first.get("unitId", ""))
		expect.call(state.opening.units.has(unit_id), "R-41 要塞单位写入盘面")
		expect.call(str(state.opening.units[unit_id].get("hex", "")) == str(first.get("hex", "")),
			"R-41 要塞单位落在登记的城格")
	expect.call(detail.get("alertsPending") == null, "R-41 有警戒池时不写 pending")
	var alerts_placed: Array = detail.get("alertsPlaced", [])
	expect.call(alerts_placed.size() == 3, "R-41 01 抽取后余 3 枚警戒营，事件落 3 枚")
	expect.call((state.opening.availableAlerts as Array).is_empty(), "R-41 01 事件落完后警戒池清空")
	_check_pack_pools(expect)
	_check_alert_pool_cap(expect)


static func _check_pack_pools(expect: Callable) -> void:
	var cases := [
		["01-dnepr-battles", "works/third-winter/data/packs/01-opening-data.json", 12],
		["02-gotterdammerung", "works/third-winter/data/packs/02-opening-data.json", 11],
		["07-hubes-pocket", "works/third-winter/data/packs/07-opening-data.json", 11],
		["08-korsun-pocket", "works/third-winter/data/packs/08-opening-data.json", 4],
		["09-kirovograd-armor-defense", "works/third-winter/data/packs/09-opening-data.json", 11],
	]
	for row: Array in cases:
		var bundle := ScorpionData.read_for(str(row[1]), str(row[0]))
		expect.call(bundle.ok, "%s 数据包可读（警戒池）" % str(row[0]))
		if bundle.ok:
			var pool: Array = Campaign._opening_alerts(bundle.value)
			expect.call(pool.size() == int(row[2]),
				"%s 警戒池按数据包上限为 %d" % [str(row[0]), int(row[2])])


static func _check_alert_pool_cap(expect: Callable) -> void:
	var profile := {
		"name": "Ge 2-2-2 Alert", "side": "axis", "kind": "land", "definition": "land:id:4013",
		"printedRe": 1.0, "stepsLost": 0, "combat": true, "mobility": "leg", "allowance": 2,
		"actionRating": 2, "strength": 2, "attackCapable": true, "abilities": ["alert_battalion"],
		"category": "infantry", "combatClass": "infantry", "antiTank": 0,
	}
	var data := {
		"view": {"catalog": {"definitions": {"land:id:4013": profile}},
			"mapGraph": {"cities": {
				"T1.1": {"name": "Test City One", "level": "Minor City"},
				"T2.1": {"name": "Test City Two", "level": "Minor City"},
				"T3.1": {"name": "Test City Three", "level": "Minor City"}}}},
		"opening": {"alertProfiles": {"land:id:4013": profile}},
	}
	var state := {"opening": {
		"units": {}, "hexControl": {"T1.1": "axis", "T2.1": "axis", "T3.1": "axis"},
		"availableAlerts": [
			{"id": "alert:test:1", "definition": "land:id:4013"},
			{"id": "alert:test:2", "definition": "land:id:4013"},
			{"id": "alert:test:3", "definition": "land:id:4013"}]},
		"campaign": {}}
	var result: Dictionary = CampaignEventEffects._deploy_fortresses_alerts(state, {
		"kind": "deploy-fortresses-alerts", "side": "axis", "fortresses": "all", "alerts": 5}, data)
	var detail: Dictionary = result.get("detail", {})
	var placed: Array = detail.get("alertsPlaced", [])
	expect.call(placed.size() == 3, "R-41 可用警戒池 3 枚时落 3 枚（事件上限 5）")
	expect.call(state.opening.units.size() == 3, "R-41 警戒营按池写入三枚算子")
	expect.call((state.opening.availableAlerts as Array).is_empty(), "R-41 落完后警戒池清空")
	expect.call(detail.get("alertsPending") == null, "R-41 池有上限时不写 pending")


static func _strip_fortresses(state: Dictionary, data: Dictionary) -> void:
	var definitions: Dictionary = data.view.catalog.definitions
	var units: Dictionary = state.opening.units
	for id: String in (units.keys() as Array).duplicate():
		var unit: Dictionary = units[id]
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		if str(definition.get("name", "")).contains("Fortress"):
			units.erase(id)
