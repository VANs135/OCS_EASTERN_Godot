extends RefCounted

## 专规 1.2a / 2.5b：离图区的规则层虚拟框。
## 用户 2026-12-03 定：不做地图数据，做成规则层虚拟方框，接在"可以出图的格子"外侧。
## 可出图格 = 几何边缘格（六角邻格少于 6）且有一条铁路边（1.2a 只允许"该方能正常铁路移动"的格）。
## 虚拟框 id 固定为 `off:<hex>`，1.2a 的出图/回图与 2.5b 的 C13.x–C19.x 离图共用同一对象。
## 注意：pack 里边的 `rail` 是字符串（"single" 等），不是布尔，判"有铁路"要看非空串。

const CampaignRail := preload("res://works/third-winter/rules/campaign_rail.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")
const SIDE_GAUGE := {"axis": "standard", "soviet": "wide"}

## 专规点名格（地图包 `specialRailHexes`）：印刷图上该格贴着图边的格边有单轨，
## 但图上该格没有任何铁路邻边，数据里表达不出来。剧本 01 只有 B2.35（B 图最北缘，北侧格边单轨）。
## 这些格按 1.2a 可作为离图铁路出入口，也可当铁路格装卸货（13.3e）。


## 地图几何边缘：邻格少于 6 的格（合版矩形里边缘格只有 2–5 个邻格）。
static func edge_hexes(data: Dictionary) -> Array:
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var out: Array = []
	for hex: Variant in neighbors:
		if (neighbors[hex] as Array).size() < 6:
			out.append(str(hex))
	out.sort()
	return out


## 某方的可出图格清单：[{hex, box, gauge, side}]。
## 只按"边缘 + 有铁路边"筛；轨距随格带出（未标定时空串），是否可用由铁路层按 1.2a / 13.3 的段归属再判。
static func zones(data: Dictionary, side: String, gauge_override := {}) -> Array:
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var edges: Dictionary = graph.get("edges", {})
	var gauges: Dictionary = CampaignRail.ledger(graph, gauge_override)
	var by_hex := _edges_by_hex(edges)
	var specials := WorkRules.special_gauge_hexes(data)
	var out: Array = []
	for hex: Variant in edge_hexes(data):
		var hx := str(hex)
		if specials.has(hx):
			# 点名格带固定轨距：只对轨距相同的一方出现，另一方的运输层本来就判不过。
			var gauge := str(specials[hx])
			if str(SIDE_GAUGE.get(side, "")) != gauge:
				continue
			out.append({"hex": hx, "box": "off:" + hx,
				"gauge": gauge, "side": side})
			continue
		var rows: Array = by_hex.get(hx, [])
		for row: Array in rows:
			var key := str(row[0])
			var edge: Dictionary = edges.get(key, {})
			if _rail_of(edge) == "":
				continue
			out.append({"hex": hx, "box": "off:" + hx,
				"gauge": str(gauges.get(key, "")), "side": side})
			break
	return out


## 该格是否是可出图格（单格查询，给移动层/铁路层用）。
static func is_exit(hex: String, data: Dictionary, side: String, gauge_override := {}) -> bool:
	for zone: Dictionary in zones(data, side, gauge_override):
		if str(zone.get("hex")) == hex:
			return true
	return false


## 点名单轨格的轨距；不是点名格时返回空串。
static func special_gauge(hex: String, data: Dictionary) -> String:
	return WorkRules.special_gauge(hex, data)


static func _rail_of(edge: Dictionary) -> String:
	return str(edge.get("rail", ""))


static func _edges_by_hex(edges: Dictionary) -> Dictionary:
	var by_hex := {}
	for key: Variant in edges:
		var parts: PackedStringArray = str(key).split("|")
		if parts.size() != 2:
			continue
		var a := parts[0]
		var b := parts[1]
		_push(by_hex, a, str(key))
		_push(by_hex, b, str(key))
	return by_hex


static func _push(by_hex: Dictionary, hex: String, key: String) -> void:
	var bucket: Array = by_hex.get(hex, [])
	bucket.append([key])
	by_hex[hex] = bucket
