extends RefCounted

## 条款：§13.3h — 控制权。通规原文的口径是"初始控制基于前线位置（请使用常识），
## 敌方战斗单位进入某格或某格落在前线敌方一侧时换手"。
## 本模块只做这条通行判定：显式控制优先；缺显式控制的格按"离哪一方的地面单位更近"
## 归该方（即开局战线后方默认该方占领）；两侧等距的格不硬判（不控制）。
## 战役盘面的"当前控制"= 开局默认 + 当前占领（敌方单位进格即换手）。
##
## 作品/剧本只给数据（显式控制格与单位位置），判定留在通规。

## 开局默认控制。hexes = 需要结论的格（其余格不落账，避免整图字典压进状态）。
## 显式控制无论是否在 hexes 里都原样带出。
static func seed(graph: Dictionary, units: Dictionary, hexes: Array, explicit: Dictionary) -> Dictionary:
	var neighbors: Dictionary = graph.get("neighbors", {})
	var wanted := {}
	for raw: Variant in hexes:
		wanted[str(raw)] = true
	var result := {}
	for hex: String in explicit:
		var declared := str(explicit[hex])
		if declared == "axis" or declared == "soviet":
			result[hex] = declared
			wanted.erase(hex)
	var best := {}
	var owner := {}
	var queue: Array = []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("kind", "")) == "aircraft":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not neighbors.has(hex):
			continue
		var side := str(unit.get("side", ""))
		if side != "axis" and side != "soviet":
			continue
		if owner.has(hex):
			if str(owner[hex]) != side:
				owner[hex] = ""
			continue
		owner[hex] = side
		best[hex] = 0
		queue.append([hex, side, 0])
	var head := 0
	while head < queue.size():
		var item: Array = queue[head]
		head += 1
		var hex := str(item[0])
		var side := str(item[1])
		var step_base := int(item[2])
		if side == "" or step_base != int(best.get(hex, -1)):
			continue
		for raw: Variant in neighbors.get(hex, []):
			var to := str(raw)
			var step := step_base + 1
			if best.has(to):
				var known := int(best[to])
				if step < known:
					best[to] = step
					owner[to] = side
					queue.append([to, side, step])
				elif step == known and str(owner.get(to, "")) != side:
					owner[to] = ""
			else:
				best[to] = step
				owner[to] = side
				queue.append([to, side, step])
	for hex: String in wanted:
		var side := str(owner.get(hex, ""))
		if side == "axis" or side == "soviet":
			result[hex] = side
	return result


## 当前控制：占领优先于开局默认；其余格沿用开局结论。
static func overlay(control: Dictionary, units: Dictionary) -> Dictionary:
	var result := control.duplicate(true)
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("kind", "")) == "aircraft":
			continue
		var hex := str(unit.get("hex", ""))
		var side := str(unit.get("side", ""))
		if hex == "" or side == "":
			continue
		result[hex] = side
	return result
