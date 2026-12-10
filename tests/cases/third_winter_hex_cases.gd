extends RefCounted

## TTW 印刷格号（A–D 图、行自 0 起、列与行不补零）的解析与轴向格距。
## 系列 hex_grid 原只认小写 s 前缀且行自 1 起，TTW 真实盘面走它会把所有
## 距离判成 999（轰炸射程、Kessel 两格、环形工事、RVGK、航空航程、撤退终点全废）。
## 本用例既锁新口径，也用真实邻接表复核算法。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(HexGrid.hex_id("C1.5") == "C1.5" and HexGrid.hex_id("c1.5") == "C1.5",
		"TTW 格号原样保留：大写前缀、列与行不补零")
	expect.call(HexGrid.hex_id("C1.0") == "C1.0", "A–D 图行 0 合法")
	expect.call(HexGrid.hex_id(" C1.5 ") == "C1.5", "首尾空白可容忍")
	expect.call(HexGrid.hex_id("C1.5x") == "" and HexGrid.hex_id("CC1.5") == "",
		"非法格号拒绝（尾随字符 / 双前缀）")
	expect.call(HexGrid.distance("C1.5", "C1.6") == 1 and HexGrid.distance("C1.5", "C3.5") == 2
		and HexGrid.distance("C5.3", "C5.2") == 1, "TTW 格距 = 轴向立方距")
	expect.call(HexGrid.distance("C1.5", "D1.5") == 999, "跨图无印刷格距")
	expect.call(HexGrid.column("C5.3") == 5 and HexGrid.row("C5.3") == 3
		and HexGrid.axial("C5.3") == [5, 1], "列/行/轴向坐标与 TTW 口径一致")
	expect.call(HexGrid.hex_id("s14.3") == "s14.03" and HexGrid.distance("s14.3", "s14.4") == 1
		and HexGrid.hex_id("s14.0") == "", "s 图旧口径不变：补零、行自 1 起")

	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（格号）"))
	if not bundle.ok:
		return
	var graph: Dictionary = (bundle.value as Dictionary)["view"]["mapGraph"]
	var neighbors: Dictionary = graph.get("neighbors", {})
	var pairs := 0
	var bad := 0
	for hex: String in neighbors:
		for raw: Variant in neighbors[hex]:
			var to := str(raw)
			if HexGrid.hex_id(hex) == "" or HexGrid.hex_id(to) == "":
				continue
			if hex.substr(0, 1) != to.substr(0, 1):
				continue
			pairs += 1
			if HexGrid.distance(hex, to) != 1:
				bad += 1
	expect.call(pairs > 50000 and bad == 0,
		"真实邻接表 %d 条同图格边全部距离 1（违例 %d）" % [pairs, bad])
