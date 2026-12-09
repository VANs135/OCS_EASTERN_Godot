extends RefCounted

## TTW 3.3d-B：Regrouping Posture 的守势资格与守势炮击规格。
## 原文（TTW Exclusive Rules 3.3d-B）：位于方面军边界内、且能从「在 Front HQ
## Command Radius 内、已 Assigned 的 Army HQ」取得 trace supply 的单位，
## 若轴心攻击它们，则在战斗序列第 2 步后对每个攻击堆免费打一次 12-16 列、
## 无修正的炮击（不需火炮与补给，适用于 overrun 与普通战斗）。
## 边界与 Assigned Army HQ 是玩家增援阶段输入，不是 01 包静态数据；
## 这里守住规格与资格谓词，边界几何由 campaign_front_boundary 用例覆盖。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_spec(expect)
	_check_eligibility(expect)
	_check_targets(expect)
	_check_defender_units(expect)
	_check_attack_supply(expect)
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if bundle.ok:
		expect.call(CampaignPosture.posture_data_available(bundle.value),
			"方面军边界/编属按运行时玩家输入处理，不再依赖静态数据")


static func _check_spec(expect: Callable) -> void:
	var spec: Dictionary = CampaignPosture.DEFENSIVE_BARRAGE
	expect.call(str(spec.get("column", "")) == "12-16", "守势炮击固定 12-16 列")
	expect.call(int(spec.get("shifts", -1)) == 0, "守势炮击无修正")
	expect.call(int(spec.get("supplyCost", -1)) == 0, "守势炮击不付补给")
	expect.call(spec.get("requiresArtillery") == false, "守势炮击不需要火炮在射程内")
	expect.call(str(spec.get("timing", "")) == "after-combat-sequence-step-2",
		"守势炮击在战斗序列第 2 步后")
	expect.call((spec.get("appliesTo", []) as Array).has("combat")
		and (spec.get("appliesTo", []) as Array).has("overrun"), "适用于普通战斗与 overrun")
	expect.call(int(CampaignPosture.DEFENDING_AR_BONUS) == 1, "防御时领队 AR +1")
	expect.call(int(CampaignPosture.ATTACKING_AR_PENALTY) == 2, "进攻时领队 AR -2")


static func _check_eligibility(expect: Callable) -> void:
	var base := {"withinFrontBoundary": true, "traceFromAssignedArmyHq": true,
		"armyHqInCommandRadius": true, "posture": "regrouping"}
	expect.call(CampaignPosture.benefit_eligible(base), "四项条件齐备且 Regrouping 时享有收益")
	for key: String in ["withinFrontBoundary", "traceFromAssignedArmyHq", "armyHqInCommandRadius"]:
		var missing := base.duplicate()
		missing[key] = false
		expect.call(not CampaignPosture.benefit_eligible(missing), "缺少 %s 时不享有收益" % key)
	var offensive := base.duplicate()
	offensive["posture"] = "offensive"
	expect.call(not CampaignPosture.benefit_eligible(offensive), "Offensive Posture 不享有守势收益")


static func _check_targets(expect: Callable) -> void:
	expect.call(CampaignPosture.defensive_barrages(["A1", "A2", "A1"], true) == ["A1", "A2"],
		"每个攻击堆各打一次，重复格去重")
	expect.call(CampaignPosture.defensive_barrages(["A1"], false).is_empty(),
		"守方不合格时不触发守势炮击")


## 3.3d-B 按单位：混合堆只让合格单位免费，不能用“堆里有合格单位”整堆放行。
static func _check_defender_units(expect: Callable) -> void:
	var state := {"turn": 1, "opening": {"units": {
		"a": {"side": "soviet", "hex": "D59.29"},
		"b": {"side": "soviet", "hex": "D59.30"},
		"c": {"side": "soviet", "hex": "D59.31"},
	}}}
	var data := {"view": {"scenario": {"postureFacts": {
		"D59.29": {"withinFrontBoundary": true, "traceFromAssignedArmyHq": true,
			"armyHqInCommandRadius": true, "posture": "regrouping"},
		"D59.30": {"withinFrontBoundary": true, "traceFromAssignedArmyHq": false,
			"armyHqInCommandRadius": true, "posture": "regrouping"},
		"D59.31": {"withinFrontBoundary": true, "traceFromAssignedArmyHq": true,
			"armyHqInCommandRadius": true, "posture": "regrouping"},
	}}}}
	expect.call(CampaignPosture.defender_eligible_ids(state, data, ["a", "b"]) == ["a"],
		"混合堆只返回合格单位 a")
	expect.call(CampaignPosture.defender_eligible_ids(state, data, ["b"]).is_empty(),
		"不合格单位 b 不免费")
	expect.call(CampaignPosture.defender_eligible_ids(state, data, ["a", "c"]) == ["a", "c"],
		"两个合格单位分别列入免费名单")
	expect.call(CampaignPosture.defender_eligible(state, data, ["a", "b"]),
		"兼容谓词仍回答堆里至少有一个合格")
	expect.call(CampaignCombat.posture_defender_ar_bonus(state, data, "a", ["a", "b"]) == 1,
		"合格守方领队获得 AR +1")
	expect.call(CampaignCombat.posture_defender_ar_bonus(state, data, "b", ["a", "b"]) == 0,
		"不合格守方领队不获得 AR +1")


## 3.3d 末条：2 SP = 8T；按实际从 SP 支付的 T 累计，使用部队储备的单位不占额度。
static func _check_attack_supply(expect: Callable) -> void:
	var state := {"turn": 1, "opening": {"units": {
		"a": {"hex": "D59.29", "printedSteps": 3, "stepsLost": 0},
		"b": {"hex": "D59.30", "printedSteps": 3, "stepsLost": 0},
		"c": {"hex": "D59.31", "printedSteps": 3, "stepsLost": 0},
	}}, "campaign": {"frontBoundaries": {"ownership": {
		"D59.29": 1, "D59.30": 1, "D59.31": 1}}}}
	var units: Dictionary = state.opening.units
	expect.call(CampaignPosture.attack_supply_usage(state, {}, units, ["a"])["1"] == 3.0,
		"1 个 3 步师只记 3T，不是 3 SP")
	expect.call(CampaignPosture.attack_supply_check(state, {}, units, ["a", "b"]).ok,
		"6T 未超过 2 SP（8T）")
	var over := CampaignPosture.attack_supply_check(state, {}, units, ["a", "b", "c"])
	expect.call(not over.ok and over.errorCode == "campaign_attack_supply_cap",
		"9T 超过 2 SP 上限被拒绝")
	expect.call(CampaignPosture.attack_supply_usage(state, {}, units, ["a", "b", "c"], ["c"])["1"] == 6.0,
		"使用部队储备的单位不占 SP 额度")
	expect.call(CampaignPosture.attack_supply_check(state, {}, units, ["a", "b", "c"], ["c"]).ok,
		"排除储备单位后 6T 仍可攻击")
