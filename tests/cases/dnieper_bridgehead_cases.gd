extends RefCounted

## TTW 4.3：苏军第聂伯河桥头堡的兵种、6 RE 账本与攻击折算。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Bridgehead := preload("res://works/third-winter/rules/campaign_bridgehead.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 桥头堡数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var defs: Dictionary = data.view.catalog.definitions
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	var infantry: Dictionary = state.opening.units["campaign-setup:1"]
	expect.call(Bridgehead.infantry_type(infantry, defs), "01 步兵可走桥头堡")
	var tracked := infantry.duplicate(true)
	tracked["mobility"] = "track"
	expect.call(not Bridgehead.infantry_type(tracked, defs), "履带单位不能走桥头堡")
	var hq_hex := str(state.opening.units["campaign-setup:709"].hex)
	expect.call(Bridgehead.trace_ok(state, data, hq_hex), "攻势方面军 HQ 指挥半径内可追溯")
	expect.call(not Bridgehead.trace_ok(state, data, "A1.1"), "远离方面军 HQ 不能追溯")
	# TTW 4.0：4.3 是可选规则，未启用时不给过河资格、也不折算攻击。
	var gated := Bridgehead.crossing_allowed(state, data, infantry, hq_hex)
	expect.call(not gated.ok and gated.errorCode == "optional_4_3_disabled", "未启用 4.3 时桥头堡过河被拒")
	expect.call(not Bridgehead.attack_allowed(state, data, infantry, hq_hex), "未启用 4.3 时攻击不按桥头堡折算")
	var enabled_state := state.duplicate(true)
	enabled_state["optionalRules"] = ["4.3"]
	var allowed := Bridgehead.crossing_allowed(enabled_state, data, infantry, hq_hex)
	expect.call(allowed.ok, allowed.get("errorMessage", "启用 4.3 后桥头堡过河放行"))
	expect.call(Bridgehead.attack_allowed(enabled_state, data, infantry, hq_hex), "启用 4.3 后攻击按桥头堡折算")
	expect.call(Bridgehead.used(state, 1) == 0.0, "第 1 回合桥头堡账本为 0")
	Bridgehead.commit_crossing(state, 1, 4.0)
	expect.call(is_equal_approx(Bridgehead.used(state, 1), 4.0), "过河 4 RE 入账")
	expect.call(not Bridgehead.attack_limit_error(state, 3.0).ok, "再走 3 RE 超过每回合 6 RE")
	expect.call(Bridgehead.attack_limit_error(state, 2.0).ok, "剩余 2 RE 可用")
	expect.call(is_equal_approx(Bridgehead.attack_re(state, state.opening.units,
		["campaign-setup:1"]), float(Bridgehead.remaining_re(infantry))), "攻击 RE 按剩余步数计")
