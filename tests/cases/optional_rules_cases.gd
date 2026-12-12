extends RefCounted

## TTW 4.0 Optional Rules：4.1–4.4 整节都是可选规则。
## 本用例验 4.2/4.3/4.4 的可选清单与"未启用即不生效"，4.2 的完整行为在 jansen_fuel_cases。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const Bridgehead := preload("res://works/third-winter/rules/campaign_bridgehead.gd")
const SpecialRules := preload("res://works/third-winter/rules/campaign_special_rules.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 可选规则数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var listed := CampaignReinforcement.optional_rules(data)
	for rule: String in ["4.2", "4.3", "4.4"]:
		expect.call(listed.has(rule), "可选清单含 %s" % rule)
	expect.call(OptionalRules.enabled({}, "4.2") == false, "空状态默认没有开任何可选规则")

	# 4.4 山地：未启用不加 AR，启用后只在山地格 +1。
	var defs := {"mtn:demo": {"category": "mtn"}}
	var mountain := {"definition": "mtn:demo", "combat": true, "side": "soviet"}
	expect.call(SpecialRules.mountain_ar_bonus({}, mountain, defs, "Mountain") == 0,
		"未启用 4.4 时山地单位不加 AR")
	var on := {"optionalRules": ["4.4"]}
	expect.call(SpecialRules.mountain_ar_bonus(on, mountain, defs, "Mountain") == 1, "启用 4.4 后山地格 +1")
	expect.call(SpecialRules.mountain_ar_bonus(on, mountain, defs, "Open") == 0, "非山地格不加 AR")
	var foot := {"definition": "mtn:demo", "combat": true, "side": "soviet"}
	foot["definition"] = "plain:demo"
	var plain_defs := {"plain:demo": {"category": "infantry"}}
	expect.call(SpecialRules.mountain_ar_bonus(on, foot, plain_defs, "Mountain") == 0,
		"非山地单位即使在山地格也不加 AR")

	# 4.3 桥头堡：未启用不给过河资格。
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	var infantry: Dictionary = state.opening.units["campaign-setup:1"]
	var hq_hex := str(state.opening.units["campaign-setup:709"].hex)
	var gated := Bridgehead.crossing_allowed(state, data, infantry, hq_hex)
	expect.call(not gated.ok and gated.errorCode == "optional_4_3_disabled", "未启用 4.3 时桥头堡过河被拒")
	var enabled := state.duplicate(true)
	enabled["optionalRules"] = ["4.3"]
	var allowed := Bridgehead.crossing_allowed(enabled, data, infantry, hq_hex)
	expect.call(allowed.ok, allowed.get("errorMessage", "启用 4.3 后桥头堡过河放行"))