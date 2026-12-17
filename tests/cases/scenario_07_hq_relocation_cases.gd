extends RefCounted

## 剧本 07 专规：1 Pz A HQ 一次性转移（剧本书 p.49）。
## 只在轴心移动阶段、目标为战区内另一可卸车格、整局一次；视作铁路移动。

const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const HubeRules := preload("res://works/third-winter/scenarios/07-hubes-pocket/hube_rules.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const PACK := "works/third-winter/data/packs/07-opening-data.json"
const SCENARIO := "07-hubes-pocket"
const HQ := "campaign-setup:268"
const START := "A21.9"
const TARNOPOL := "A14.22"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var loaded := ScorpionData.read_for(PACK, SCENARIO)
	expect.call(loaded.ok, "07 专规用例可读开局包")
	if not loaded.ok:
		return
	var data: Dictionary = loaded.value
	expect.call(str(HubeRules.HQ_RELOCATION.get("definition", "")) == "hq:id:4146", "07 专规登记 1 Pz A HQ")
	var state := _state(data)
	expect.call(CampaignScenarioRules.relocation(data).has("definition"), "07 专规可读出 HQ 转移条目")
	_test_offer(state, data, expect)
	_test_apply(state, data, expect)
	_test_refusals(state, data, expect)


static func _state(data: Dictionary) -> Dictionary:
	var units: Dictionary = data.opening.units
	return {
		"turn": 1,
		"cursor": {"first": "soviet", "phasing": "axis", "phase": "movement", "segment": "movement"},
		"opening": {"units": {HQ: (units[HQ] as Dictionary).duplicate(true)},
			"railheads": data.opening.railheads},
		"groundMovement": {"moved": [], "zocNegated": []},
	}


static func _test_offer(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	var row := CampaignScenarioRules.offer(state, data, {"unitId": HQ, "hex": TARNOPOL})
	expect.call(not row.is_empty(), "07 选中 HQ 与 Tarnopol 时给转移入口")
	expect.call(str(row.get("action", {}).get("type", "")) == CampaignScenarioRules.TYPE_RELOCATE_HQ,
		"07 转移入口动作类型")
	expect.call(CampaignScenarioRules.offer(state, data, {"unitId": HQ, "hex": START}).is_empty(),
		"07 同一格不给入口")
	# 第 25 行（含）以北不可去：A20.25 是铁路端点，正好卡界。
	expect.call(CampaignScenarioRules.offer(state, data, {"unitId": HQ, "hex": "A20.25"}).is_empty(),
		"07 北界第 25 行不给入口")
	# 南界：A13.5 是可卸车格但位于德涅斯特河以南的罗马尼亚境内。
	expect.call(CampaignScenarioRules.offer(state, data, {"unitId": HQ, "hex": "A13.5"}).is_empty(),
		"07 德涅斯特河以南不给入口")
	expect.call(CampaignScenarioRules.offer(state, data, {"unitId": "none", "hex": TARNOPOL}).is_empty(),
		"07 未选中 HQ 不给入口")


static func _test_apply(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	var moved: Dictionary = Campaign.apply(state, "axis",
		{"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": TARNOPOL}, data)
	expect.call(moved.ok, "07 HQ 可转移到 Tarnopol")
	if not moved.ok:
		return
	var next: Dictionary = moved.value
	expect.call(str(next.opening.units[HQ].get("hex", "")) == TARNOPOL, "07 HQ 落到目标格")
	expect.call(CampaignScenarioRules.used(next), "07 一次性标记已落")
	expect.call((next.groundMovement.get("moved", []) as Array).has(HQ), "07 转移计入本阶段已移动")
	expect.call(not (next.railTransport.get("moved", []) as Array).is_empty(), "07 转移记入铁路账本")
	var again: Dictionary = Campaign.apply(next, "axis",
		{"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": "A29.23"}, data)
	expect.call(not again.ok and str(again.errorCode) == "ttw_scenario_rule_once",
		"07 整局只允许转移一次")


static func _test_refusals(state: Dictionary, data: Dictionary, expect: Callable) -> void:
	var action := {"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": TARNOPOL}
	var wrong_seat: Dictionary = Campaign.apply(state, "soviet", action, data)
	expect.call(not wrong_seat.ok and str(wrong_seat.errorCode) == "ttw_scenario_rule_side",
		"07 苏军不能转移该 HQ")
	var not_city: Dictionary = Campaign.apply(state, "axis",
		{"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": "A21.10"}, data)
	expect.call(not not_city.ok and str(not_city.errorCode) == "ttw_scenario_rule_unload",
		"07 非可卸车格被拒")
	var north: Dictionary = Campaign.apply(state, "axis",
		{"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": "A20.25"}, data)
	expect.call(not north.ok and str(north.errorCode) == "ttw_scenario_rule_bound",
		"07 第 25 行（含）以北被拒")
	var south: Dictionary = Campaign.apply(state, "axis",
		{"type": CampaignScenarioRules.TYPE_RELOCATE_HQ, "unitId": HQ, "hex": "A13.5"}, data)
	expect.call(not south.ok and str(south.errorCode) == "ttw_scenario_rule_bound",
		"07 德涅斯特河以南被拒")
	var spent := _state(data)
	spent["groundMovement"]["moved"] = [HQ]
	var moved: Dictionary = Campaign.apply(spent, "axis", action, data)
	expect.call(not moved.ok and str(moved.errorCode) == "ttw_scenario_rule_moved",
		"07 本阶段已移动的 HQ 不能再转移")
	var unload: Dictionary = CampaignSupply.detrainable_hexes(data)
	expect.call(unload.has(TARNOPOL) and not unload.has("A21.10"), "07 可卸车格集合口径")

