extends RefCounted

## 剧本边界载体：边界格清单 + 从参考格不跨界的洪泛（供 1.3 的罗马尼亚境内判定）。
## 用 A 图 col 5 整列当假边界：西侧 A1–A4 被隔断，东侧 A6 起可达。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Borders := preload("res://works/third-winter/rules/borders.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（边界）"))
	if not bundle.ok:
		return
	var data: Dictionary = (bundle.value as Dictionary).duplicate(true)
	expect.call(Borders.inside("nosuch", data).is_empty(), "未配置的边界为空")
	var spec: Dictionary = data["campaign"]["borders"]["rumania"]
	var real: Array = spec.get("edge", [])
	expect.call(real.size() == 20 and real.has("A11.10") and real.has("A1.5"),
		"01 包已存 20 格苏罗边界段（A11.10→A1.5）")
	var line: Array = spec.get("line", [])
	expect.call(line.size() == 111 and line[0] == "C50.0" and line[3] == "C50.3" and line[4] == "C50.4"
		and line[91] == "A11.10" and line[110] == "A1.5",
		"边界线 = 海岸 4 格 + 德涅茨河 88 格 + 陆上 19 格，共 111 点")
	expect.call((spec.get("edges", []) as Array).size() == 241, "边界格边 241 段（河 189 + 海岸 4 + 陆上连续 48）")
	expect.call(str(spec.get("edgeOwner", "")) == "soviet", "口径：边界格归苏联侧")
	expect.call(Borders.edge("rumania", data).size() >= 111, "阻断集合含整条 line")
	var rum := Borders.inside("rumania", data)
	expect.call(rum.has("A1.4") and not rum.has("A12.10") and rum.size() > 1000 and rum.size() < 3000,
		"罗马尼亚境内已闭合：A1.4 在内、A12.10 不在，境内约 1612 格")
	expect.call(not Borders.is_inside("rumania", "A11.10", data)
		and not Borders.is_inside("rumania", "A1.5", data), "边界格本身不入罗马尼亚境内")
	var edge: Array = []
	for row in range(0, 36):
		var hex := "A5.%d" % row
		if data.view.mapGraph.neighbors.has(hex):
			edge.append(hex)
	data.campaign["borders"] = {"test": {"edge": edge, "inside": ["A7.5"]}}
	var inside := Borders.inside("test", data)
	expect.call(inside.has("A7.5"), "参考格落在境内")
	expect.call(not inside.has("A5.5"), "边界格本身不算境内")
	expect.call(inside.has("A6.5"), "边界东侧的邻格在境内")
	expect.call(inside.size() > 10, "境内洪泛到可达区域")
	expect.call(Borders.is_inside("test", "A7.5", data)
		and not Borders.is_inside("test", "A5.5", data), "单格查询与集合一致")
	expect.call(Borders.edge("test", data).size() == edge.size(), "边界格清单按配置返回")
