extends RefCounted

## L3（东线联动层）：§12.6 追溯补给的「源集」装配。
##
## 分两层，不与 L1 抢判据：
##   1. 本文件只回答「哪些格是这一方的补给源」——把 #222 按 §12.6a① 类落下的
##      地图边缘铁路格与专规点名格（`merged_supply_sources.gd`）取出来，并按 §12.6b
##      剔除「源格内有未抵消敌 ZOC」的那些；② 火车卸货格（§13.3c）与 ③ 延补队（§12.7）
##      不在这里判——②已由 L1 `supply_network.gd::connect_sources` 沿铁路派生，
##      ③尚未接。
##   2. 路径与 5 MP 出网一律交 L1：`SupplyNetwork.connect_sources` 从源沿 road/rail
##      无限扩（§12.6a），单位在 5 MP 内接到线网即算在补给；本文件不复制该算法。
##
## 分层：本文件只出格集与剔除结果，不写状态、不碰 L1。

const MergedSources := preload("res://works/linked-campaigns/rules/merged_supply_sources.gd")

## 该方在某日期的边缘/点名源（世界格，已排序）。未知方返回空。
static func edge_sources(game: Dictionary, side: String, date: String) -> Array:
	var key := _side_key(side)
	if key == "":
		return []
	var table := MergedSources.sources(game, date)
	var rows: Variant = table.get(key, [])
	return (rows as Array).duplicate() if rows is Array else []


## §12.6b：源格内若有未抵消的敌方 ZOC，该源当回合不能用（可由己方单位抵消，抵消后的集合
## 由调用方传入 `zoc`，字典或格数组都收）。返回 `{kept, blocked, declared}`，blocked 保持输入顺序供核对。
static func usable(hexes: Array, zoc: Variant) -> Dictionary:
	var blocked_set := {}
	if zoc is Dictionary:
		blocked_set = zoc
	elif zoc is Array:
		for raw: Variant in (zoc as Array):
			blocked_set[str(raw)] = true
	var kept: Array = []
	var blocked: Array = []
	for raw: Variant in hexes:
		var hex := str(raw)
		if hex == "":
			continue
		if blocked_set.has(hex):
			blocked.append(hex)
			continue
		kept.append(hex)
	return {"kept": kept, "blocked": blocked, "declared": hexes.size()}


## 把边缘源并进既有源集（印面符号源 + 港口源），去重且不改调用方数组。
static func merge_sources(base: Array, extra: Array) -> Array:
	var out: Array = base.duplicate()
	for raw: Variant in extra:
		var hex := str(raw)
		if hex == "" or out.has(hex):
			continue
		out.append(hex)
	return out


static func _side_key(side: String) -> String:
	var text := side.strip_edges().to_lower()
	if text == "axis" or text == "soviet":
		return text
	return ""
