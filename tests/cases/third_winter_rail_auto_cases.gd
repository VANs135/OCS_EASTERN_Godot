extends RefCounted

## TTW 1.2 苏军清理阶段自动换轨：距最近轴心战斗单位 >20 格、且连通苏军铁路网的铁路格
## 整格转宽轨。用例用合成直线图（r0–r40 + 支线 t1–t2），不依赖 01 数据包的大盘面。

const CampaignRailAuto := preload("res://works/third-winter/rules/campaign_rail_auto.gd")
const TerrainCost := preload("res://works/third-winter/rules/terrain_cost.gd")

const CHAIN := 41
## 前 BROAD_TO 条链边印 broad（r0–r1 … r9–r10），其余印 standard。
const BROAD_TO := 10


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var harness := _fixture()
	var data: Dictionary = harness["data"]
	var state: Dictionary = harness["state"]
	var graph: Dictionary = data["view"]["mapGraph"]
	expect.call((graph["neighbors"].get("r0", []) as Array).has("r1"), "合成图 r0–r1 相邻")

	# 1) 轴心战斗单位在 r21：r0 距 21 格 >20，但它是苏军网起点格，只有支线 r0–t1 待转。
	var changed := CampaignRailAuto.settle(state, data)
	expect.call(changed.has("r0"), "r0 距轴心 21 格，整格转宽轨")
	expect.call(_gauge(state, "r0", "t1") == "broad", "r0 的支线边转宽轨")
	expect.call(_gauge(state, "t1", "t2") == "broad", "新连通的 t1 继续转（转到不动点）")
	expect.call(_gauge(state, "r10", "r11") == "", "r10 距轴心 11 格，不转")
	expect.call(str(graph["railGauge"].get(TerrainCost.edge_key("r0", "t1"), "standard")) == "standard",
		"settle 不改数据包的印刷轨距")

	# 2) 幂等：同一状态再跑一次不再产生改写。
	var again := CampaignRailAuto.settle(state, data)
	expect.call(again.is_empty(), "再次清理不重复记账")

	# 3) 非战斗轴心单位（combat=false、无 fortification）不是距离基准：所有格都变远。
	var quiet := _fixture()
	quiet["data"]["opening"]["units"]["a1"]["combat"] = false
	var all := CampaignRailAuto.settle(quiet["state"], quiet["data"])
	expect.call(all.has("r10"), "非战斗轴心单位不作锚点，r10 也转")
	expect.call(_gauge(quiet["state"], "r10", "r11") == "broad", "无锚点时整条链按十格之外处理")

	# 4) 完全没有轴心单位：苏军网内已宽轨的边不改写。
	var empty := _fixture()
	empty["data"]["opening"]["units"] = {}
	empty["state"]["opening"]["units"] = {}
	var cleared := CampaignRailAuto.settle(empty["state"], empty["data"])
	expect.call(cleared.size() > 0 and _gauge(empty["state"], "r0", "r1") == "",
		"无轴心单位时全链转宽轨，已宽轨的边不进账")


## 合成直线图：r0–r1–…–r40，前 BROAD_TO 条边印 broad，其余 standard；支线 r0–t1–t2 全 standard。
## 轴心战斗单位 a1 在 r21，苏军 railhead 在 r0。
static func _fixture() -> Dictionary:
	var neighbors := {}
	var edges := {}
	var gauge := {}
	for index in CHAIN:
		var hex := "r%d" % index
		var links := []
		if index > 0:
			links.append("r%d" % (index - 1))
		if index < CHAIN - 1:
			links.append("r%d" % (index + 1))
		neighbors[hex] = links
	for index in CHAIN - 1:
		var key := TerrainCost.edge_key("r%d" % index, "r%d" % (index + 1))
		edges[key] = {"rail": "single"}
		gauge[key] = "broad" if index + 1 <= BROAD_TO else "standard"
	for a: String in ["r0", "t1"]:
		var b := "t1" if a == "r0" else "t2"
		neighbors[a] = (neighbors.get(a, []) as Array) + [b]
		neighbors[b] = [a]
		var link_key := TerrainCost.edge_key(a, b)
		edges[link_key] = {"rail": "single"}
		gauge[link_key] = "standard"
	var units := {"a1": {"side": "axis", "combat": true, "hex": "r21", "attackCapable": true}}
	var heads := [{"hex": "r0", "side": "soviet"}]
	var data := {
		"view": {"mapGraph": {"neighbors": neighbors, "edges": edges, "railGauge": gauge}},
		"opening": {"units": units, "railheads": heads},
	}
	# state 与 data 共用同一 units 字典：测试 3 改 combat=false 必须两边同时可见。
	var state := {"opening": {"units": units, "railheads": heads}}
	return {"data": data, "state": state}


static func _gauge(state: Dictionary, from: String, to: String) -> String:
	return str((state.get("railGauge", {}) as Dictionary).get(TerrainCost.edge_key(from, to), ""))
