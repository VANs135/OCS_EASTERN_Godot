extends RefCounted

## TTW S08 瓶中蝎 p.53 — 单位不得进入敌方图缘补给源格（可轰炸）。
## 本判定只挡“进入”；轰炸目标不受限制。

const CompiledRuleset := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")

const S08 := "08-korsun-pocket"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_entry_judge(expect)
	_test_overlay_veto(expect)
	_test_campaign_entry_gate(expect)
	_test_campaign_retreat_gate(expect)


static func _test_entry_judge(expect: Callable) -> void:
	var enemy := ["s1.03", "s1.06", "s7.01"]
	var denied: Variant = ScenarioJudges.scorpion_supply_source_entry_refusal("s1.06", enemy)
	expect.call(denied is Dictionary
		and str(denied.get("code", "")) == "s08:enemy-supply-source-entry",
		"08 进入敌方图缘补给源格被拒")
	expect.call(ScenarioJudges.scorpion_supply_source_entry_refusal("s2.02", enemy) == null,
		"08 非敌方补给源格可进入")
	expect.call(ScenarioJudges.scorpion_supply_source_entry_refusal("S1.03", enemy) != null,
		"08 补给源格判定不区分大小写")
	expect.call(ScenarioJudges.scorpion_supply_source_entry_refusal("s1.06", []) == null,
		"08 无敌方补给源时放行")
	expect.call(ScenarioJudges.supply_source_entry_refusal(S08, "s1.06", enemy) != null,
		"08 通过剧本门控拒绝进入")
	expect.call(ScenarioJudges.supply_source_entry_refusal("01-dnepr-battles", "s1.06", enemy) == null,
		"S08 图缘补给源禁入不外溢到其他剧本")


static func _test_overlay_veto(expect: Callable) -> void:
	var compiled: Dictionary = CompiledRuleset.compile("4.3", [ScenarioJudges.overlay(S08)])
	expect.call(compiled.ok, "08 剧本覆盖层可编译")
	if not compiled.ok:
		return
	var denied: Dictionary = CompiledRuleset.veto(compiled.value, "supplySourceEntry",
		{"hex": "s1.06", "enemySourceHexes": ["s1.03", "s1.06", "s7.01"]})
	expect.call(denied.ok and denied.value != null
		and str(denied.value.get("code", "")) == "s08:enemy-supply-source-entry",
		"08 否决链拒绝进入敌方补给源格")
	if denied.ok and denied.value != null:
		expect.call(str(denied.value.get("layer", "")) == "scenario"
			and str(denied.value.get("rule", "")) == "TTW S08 p.53", "08 补给源禁入带剧本层来源")
	var allowed: Dictionary = CompiledRuleset.veto(compiled.value, "supplySourceEntry",
		{"hex": "s2.02", "enemySourceHexes": ["s1.03", "s1.06", "s7.01"]})
	expect.call(allowed.ok and allowed.value == null, "08 否决链放行非补给源格")


static func _test_campaign_entry_gate(expect: Callable) -> void:
	var data := {"scenarioId": S08, "view": {"supplySources": {"axis": ["s1.06"]}}}
	var denied: Dictionary = CampaignCapture.resolve_entry({}, "soviet", "s1.06", [], data)
	expect.call(not denied.ok and str(denied.get("errorCode", "")) == "s08:enemy-supply-source-entry",
		"08 战役进格收口拒绝进入敌方图缘补给源格")
	var other := {"scenarioId": "01-dnepr-battles", "view": {"supplySources": {"axis": ["s1.06"]}}}
	var allowed: Dictionary = CampaignCapture.resolve_entry({}, "soviet", "s1.06", [], other)
	expect.call(allowed.ok, "非 08 剧本不受图缘补给源禁入影响")


static func _test_campaign_retreat_gate(expect: Callable) -> void:
	var state := {"opening": {"units": {
		"d1": {"side": "axis", "combat": true, "hex": "A01.01", "mobility": "leg",
			"printedSteps": 1, "printedRe": 1, "currentRe": 1, "stepsLost": 0}}},
		"cursor": {"phase": "combat"}, "rng": {}}
	var data := {"scenarioId": S08, "view": {
		"supplySources": {"soviet": ["A01.02"]},
		"mapGraph": {
			"neighbors": {"A01.01": ["A01.02"], "A01.02": ["A01.01"]},
			"terrains": {"A01.01": ["Open"], "A01.02": ["Open"]},
			"edges": {"A01.01|A01.02": {}}},
		"catalog": {"definitions": {}}}}
	var result := CampaignCombat._execute_retreat(state, "axis", ["d1"], 1,
		[{"units": ["d1"], "path": ["A01.02"]}], {}, data)
	expect.call(not result.ok
			and str(result.get("errorCode", "")) == "s08:enemy-supply-source-entry",
		"S08 p.53：战役撤退不得进入敌方图缘补给源格")
