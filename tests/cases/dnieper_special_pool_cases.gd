extends RefCounted

## TTW SR §1.7a/b：补员池的形状归一与特殊补员类别
##
## 01 数据包把 `campaign.replacementPools.<side>.special` 印成"数量"（0）而不是类别数组，
## 而补员模块按数组读。B4 前这条路径在真实数据上是运行时崩（`.duplicate()` 打在 int 上），
## 连"该类别尚未支持"的干净拒绝都到不了。本用例钉住：数量形状能归一、未知类别不瞎猜。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const ReplacementBank := preload("res://works/third-winter/rules/campaign_replacement_bank.gd")
const CampaignRebuild := preload("res://works/third-winter/rules/campaign_rebuild.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_shape_cases(expect)
	_real_pack_cases(expect)


static func _shape_cases(expect: Callable) -> void:
	# 数据给数组：原样保留，顺序不变。
	var declared := {"axis": {"special": ["hq", "artillery"]}, "soviet": {}}
	var pools := ReplacementBank.initial(declared)
	expect.call(pools.axis.special == ["hq", "artillery"], "数组形状原样保留")
	var state := {"campaign": {"replacementPools": declared}}
	expect.call(ReplacementBank.special_results(state, "axis") == ["hq", "artillery"],
		"声明过的类别按顺序列出")

	# 数据只给数量：按未分类占位，不猜成随便哪个类别。
	var legacy := {"axis": {"special": 2}, "soviet": {"special": 0}}
	var legacy_pools := ReplacementBank.initial(legacy)
	expect.call(legacy_pools.axis.special == ["untyped", "untyped"], "数量形状折成未分类占位")
	expect.call((legacy_pools.soviet.special as Array).is_empty(), "0 个特殊补员就是空数组")
	var legacy_state := {"campaign": {"replacementPools": legacy}}
	expect.call(ReplacementBank.special_results(legacy_state, "axis").size() == 2,
		"数量形状不会再崩在 int 上")
	expect.call(not CampaignRebuild.SPECIAL_CATEGORIES.has("untyped"),
		"未分类不在支持类别里，重建时应干净拒绝而不是瞎重建")

	# 虎式按 tiger 计数单独列出（TTW 用 Eq 重建虎式，见 §1.7b）。
	var tiger := {"axis": {"tiger": 1}, "soviet": {}}
	expect.call(ReplacementBank.special_results({"campaign": {"replacementPools": tiger}}, "axis") == ["tiger"],
		"tiger 计数进特殊补员结果")


static func _real_pack_cases(expect: Callable) -> void:
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var pools: Dictionary = bundle.value.campaign.replacementPools
	var special: Variant = (pools.get("axis", {}) as Dictionary).get("special", null)
	expect.call(special is int, "01 印刷表把 special 印成数量（这就是 B4 要归一的原因）")
	var state := {"campaign": {"replacementPools": {
		"axis": (pools.get("axis", {}) as Dictionary).duplicate(true),
		"soviet": (pools.get("soviet", {}) as Dictionary).duplicate(true)}}}
	var results: Array = ReplacementBank.special_results(state, "axis")
	expect.call(results.is_empty(), "01 开局特殊补员为 0，读出来是空表而不是崩")
	expect.call((ReplacementBank.available(state, "axis").eq as Array).is_empty(),
		"开局 Eq 也是空表")
