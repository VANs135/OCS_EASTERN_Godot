extends RefCounted

## 专规 1.4：第聂伯河的权威范围（B8.35 起向南到伏尔加级段）。
## 数据事实：01 包 major 边有 8 个互不相连的分量（最大 184 格是 A 图另一条大河），
## 所以"任意 major 边即第聂伯河"会把别的大河算进来。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const DnieperRiver := preload("res://works/third-winter/rules/dnieper_river.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 地图数据可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var reach := DnieperRiver.hexes(data)
	expect.call(reach.size() >= 280 and reach.size() <= 300,
		"1.4 第聂伯河格集合 %d 格（B8.35 分量 145 + 伏尔加级段 143，接壤 1 格）" % reach.size())
	expect.call(bool(reach.get("B8.35", false)), "1.4 上游起点 B8.35 在河上")
	expect.call(bool(reach.get("D11.2", false)), "1.4 伏尔加级段 D11.2 在河上")
	expect.call(bool(reach.get("D31.33", false)), "1.4 伏尔加级与上游的接壤格 D31.33 在河上")
	expect.call(not bool(reach.get("A10.10", false)),
		"1.4 A 图另一条 major 大河（184 格分量）不算第聂伯河")
	expect.call(DnieperRiver.is_on("B8.35", data), "1.4 is_on 与集合一致")
