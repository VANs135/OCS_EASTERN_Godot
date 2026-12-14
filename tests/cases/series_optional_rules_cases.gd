extends RefCounted

## TTW 4.5 推荐的两条通规可选：§21.2 比例损失与 House Rule HR-7 炮兵因子。
## 本用例只管纯判定口径与开关接线；战场内的完整代价链由战役/08 用例覆盖。

const CombatTerrain := preload("res://scripts/rules/series/combat_terrain.gd")
const BarrageResolution := preload("res://scripts/rules/series/barrage_resolution.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const OptionalRules := preload("res://works/third-winter/rules/optional_rules.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const TABLE := {"Open": {"crt": "Open", "attack": [2, 2, 1]}}
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const SCENARIO := "01-dnepr-battles"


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
	# 同一开关也可由 facts 传（战役层按 state.optionalRules 折算后放进事实）。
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
	var active := SeriesRules.resolve(SeriesRules.VERSION, {},
		[SeriesRules.GROUND_TERRAIN, SeriesRules.GROUND_MODES, SeriesRules.GROUND_STACKING,
		SeriesRules.SUPPLY_TRACE, SeriesRules.SUPPLY_ATTRITION])
	expect.call(active.ok and active.value.options.proportionalLoss == false
		and active.value.options.artilleryFactors == false, "装配缺省：21.2 与 HR-7 均关闭")

	# 剧本可选清单与回合门槛。
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if bundle.ok:
		var listed := CampaignReinforcement.optional_rules(bundle.value)
		expect.call(listed.has(OptionalRules.PROPORTIONAL_LOSS) and listed.has(OptionalRules.ARTILLERY_FACTORS),
			"可选清单含 21.2 与 HR-7")
		expect.call(CampaignReinforcement.optional_rule_turn(bundle.value, OptionalRules.PROPORTIONAL_LOSS) == 1,
			"21.2 只在第 1 回合的增援窗口给入口")
		expect.call(CampaignReinforcement.optional_rule_turn(bundle.value, OptionalRules.ARTILLERY_FACTORS) == 1,
			"HR-7 只在第 1 回合的增援窗口给入口")
	var enabled := OptionalRules.enable({}, OptionalRules.PROPORTIONAL_LOSS)
	expect.call(enabled.ok and OptionalRules.enabled(enabled.value, OptionalRules.PROPORTIONAL_LOSS),
		"启用 21.2 写进 optionalRules")
	expect.call(not OptionalRules.enable(enabled.value, OptionalRules.PROPORTIONAL_LOSS).ok,
		"重复启用 21.2 被拒")