extends RefCounted

## TTW 4.5 推荐的两条通规可选：§21.2 比例损失与 House Rule HR-7 炮兵因子。
## 两条都在开局前选择、按 `seriesOptions` 装配（`ruleset.gd::OPTIONS`），缺省关闭；
## 本用例管纯判定口径与"装配 → 作品层"的接线，以及 4.1–4.4 的开局入册规则。

const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const WorkCombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const TABLE := {"Open": {"crt": "Open", "attack": [2, 2, 1]}}
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const SCENARIO := "01-dnepr-battles"
const REQUIRED := [SeriesRules.GROUND_TERRAIN, SeriesRules.GROUND_MODES, SeriesRules.GROUND_STACKING,
	SeriesRules.SUPPLY_TRACE, SeriesRules.SUPPLY_ATTRITION]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect

	# §21.2：11-3 师损 1 步，比例值 11×2/3=7.33，按 4.1 取整为 7；§9.11d 则是攻方直接减半。
	var facts := {"attacking": true, "strength": 11, "printedRe": 3.0, "printedSteps": 3,
		"stepsLost": 1, "combatClass": "other", "terrain": "Open", "supplied": true}
	expect.call(is_equal_approx(CombatTerrain.strength(facts, TABLE), 5.5),
		"未启用 21.2：攻方损 1 步按 9.11d 减半")
	expect.call(is_equal_approx(CombatTerrain.strength(facts, TABLE, {"proportionalLoss": true}), 7.0),
		"21.2：损 1 步按比例得 7")
	var two := facts.duplicate(true)
	two["stepsLost"] = 2
	expect.call(is_equal_approx(CombatTerrain.strength(two, TABLE, {"proportionalLoss": true}), 4.0),
		"21.2：损 2 步 11×1/3=3.67 取整为 4")
	# 同一开关也可由 facts 传（作品层把装配后的选项折进事实）。
	var carried := facts.duplicate(true)
	carried["proportionalLoss"] = true
	expect.call(is_equal_approx(CombatTerrain.strength(carried, TABLE), 7.0),
		"21.2 由 facts 携带时同样生效")

	# §21.2 替代 §9.11d 的"守方未达半不减"：损 1 步时守方也按比例。
	var defend := {"attacking": false, "strength": 11, "printedRe": 3.0, "printedSteps": 3,
		"stepsLost": 1, "combatClass": "other", "terrain": "Open", "supplied": true}
	expect.call(is_equal_approx(CombatTerrain.strength(defend, TABLE), 11.0),
		"未启用 21.2：守方损 1 步未达半，保持原值")
	expect.call(is_equal_approx(CombatTerrain.strength(defend, TABLE, {"proportionalLoss": true}), 7.0),
		"21.2：守方损 1 步即按比例")
	var defend_two := defend.duplicate(true)
	defend_two["stepsLost"] = 2
	expect.call(is_equal_approx(CombatTerrain.strength(defend_two, TABLE), 5.5),
		"未启用 21.2：守方损 2 步达到半，按 9.11d 减半")
	expect.call(is_equal_approx(CombatTerrain.strength(defend_two, TABLE, {"proportionalLoss": true}), 4.0),
		"21.2：守方损 2 步按比例 4")

	# HR-7：非独立炮兵可少打因子；未启用时拒绝。
	var battery := {"id": "b1", "strength": 9, "barrageFactor": 1, "firingFactors": 5}
	var refused := BarrageResolution.volley_strength([battery])
	expect.call(not refused.ok and refused.get("errorCode") == "barrage_battery",
		"未启用 HR-7：不许少打因子")
	var volley := BarrageResolution.volley_strength([battery], {"artilleryFactors": true})
	expect.call(volley.ok and is_equal_approx(volley.value.strength, 5.0), "HR-7：9 点印刷值只打 5 点")
	expect.call(volley.ok and int(volley.value.batteries[0].get("factors", 0)) == 5, "HR-7：战报记下实打因子")
	var too_many := battery.duplicate(true)
	too_many["firingFactors"] = 10
	expect.call(not BarrageResolution.volley_strength([too_many], {"artilleryFactors": true}).ok,
		"HR-7：超过印刷值被拒")
	var zero := battery.duplicate(true)
	zero["firingFactors"] = 0
	expect.call(not BarrageResolution.volley_strength([zero], {"artilleryFactors": true}).ok,
		"HR-7：0 因子被拒")
	var independent := {"id": "b2", "strength": 9, "printedRe": 3, "independentRe": true,
		"remainingSteps": 3, "barrageFactor": 1, "firingFactors": 2}
	expect.call(not BarrageResolution.volley_strength([independent], {"artilleryFactors": true}).ok,
		"独立 RE 炮兵只按 RE 选择，不再叠因子")

	# 装配开关：两条已在 OPTIONS 里标成已接通，空盘默认仍关闭。
	var active := SeriesRules.resolve(SeriesRules.VERSION, {}, REQUIRED)
	expect.call(active.ok and active.value.options.proportionalLoss == false
		and active.value.options.artilleryFactors == false, "装配缺省：21.2 与 HR-7 均关闭")
	var defaults := SeriesRules.options({})
	expect.call(defaults.get("proportionalLoss", false) == false
		and defaults.get("artilleryFactors", false) == false, "未装配时读取的也是缺省关闭")

	# 作品层从装配后的 data 读开关：同一事实在开/关两态下相差一档。
	var opened := SeriesRules.resolve(SeriesRules.VERSION,
		{"proportionalLoss": true, "artilleryFactors": true}, REQUIRED)
	expect.call(opened.ok, "两条可选可在装配时打开")
	if opened.ok:
		var data := {}
		data[SeriesRules.DATA_KEY] = opened.value
		expect.call(is_equal_approx(WorkCombatTerrain.combat_strength(facts, data), 7.0),
			"第三冬战斗从装配选项读 21.2")
		expect.call(is_equal_approx(WorkCombatTerrain.combat_strength(facts, {}), 5.5),
			"未装配的 data 仍按缺省（9.11d）")

	# 专规 4.1–4.4：开局请求入册，21.2 / HR-7 不进这张表。
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var seeded := OptionalRules.seed(["4.1", "4.2", "4.3", "4.4", "21.2", "HR-7"], bundle.value)
	for rule: String in ["4.1", "4.2", "4.3", "4.4"]:
		expect.call(seeded.has(rule), "开局入册保留专规可选 %s" % rule)
	expect.call(not seeded.has("21.2") and not seeded.has("HR-7"),
		"21.2 / HR-7 是通规选项，不进专规可选表")
	expect.call(OptionalRules.seed(["4.1"], {}).is_empty(),
		"剧本数据没有 4.1 批次时，4.1 勾了也不入册")
	expect.call(OptionalRules.seed(["9.9"], bundle.value).is_empty(), "未登记的可选规则号被丢弃")

	# 开局装配：4.1 只入册，部队真正上场时才记 +2 VP；4.2/4.4 只入册。
	var base := Campaign.create_record(bundle.value.opening, 9.0, bundle.value)
	expect.call(base.ok, "01 基线可开局")
	var with_rules: Dictionary = bundle.value.opening.duplicate(true)
	with_rules["optionalRules"] = ["4.1", "4.2", "4.4"]
	var record := Campaign.create_record(with_rules, 9.0, bundle.value)
	expect.call(record.ok, record.get("errorMessage", "带可选规则的 01 可开局"))
	if base.ok and record.ok:
		var state: Dictionary = record.value.state
		expect.call((state.optionalRules as Array).has("4.1") and (state.optionalRules as Array).has("4.2")
			and (state.optionalRules as Array).has("4.4"), "开局状态带上了勾选的专规可选")
		expect.call(int(state.campaign.vp.score) == int(base.value.state.campaign.vp.score),
			"勾选 4.1 本身不加 VP，等玛格丽特部队上场才记")
		CampaignReinforcement.optional_arrival_credit(state, {"optional": "4.1"})
		expect.call(int(state.campaign.vp.score) == int(base.value.state.campaign.vp.score) + 2,
			"4.1 部队上场时给苏军 +2 VP")
		CampaignReinforcement.optional_arrival_credit(state, {"optional": "4.1"})
		expect.call(int(state.campaign.vp.score) == int(base.value.state.campaign.vp.score) + 2,
			"4.1 的 +2 VP 只记一次")
		expect.call(OptionalRules.enabled(state, OptionalRules.BRIDGEHEAD) == false,
			"没勾的 4.3 不会顺带打开")