extends SceneTree

const Catalog := preload("res://works/gb2+cb/data/catalog.gd")
const MapData := preload("res://works/gb2+cb/data/map_data.gd")
const FAMILIES := {"unit": "groundUnits", "aircraft": "aircraft", "marker": "markers", "ship": "ships"}
const SIZES := {"layout-2": [26753, 79180], "layout-1": [7334, 21408], "cb-nw": [4021, 11746],
	"cb-ne": [4876, 14323], "cb-se": [5546, 16332]}


func _initialize() -> void:
	var result := Catalog.load_catalog()
	if not result.ok:
		push_error(result.errorMessage)
		quit(1)
		return
	var problem := verify(result.value)
	if not problem.is_empty():
		push_error(problem)
		quit(1)
		return
	print("GB2+CB OK   3118 slots   5 layouts   36 setups   67935 instances")
	quit(0)


func verify(c: Dictionary) -> String:
	if c.slots.size() != 3118 or c.registry.size() != 36 or c.formations.size() != 113:
		return "目录数量不符"
	if c.groundUnits.size() != 2814 or c.aircraft.size() != 84 or c.ships.size() != 3 or c.markers.size() != 290:
		return "算子数量不符"
	for row: Dictionary in c.formations.values():
		if not c.markers.has(row.markerId):
			return row.formationId
		for id: String in row.unitIds:
			if not c.groundUnits.has(id) or c.groundUnits[id].formation != row.formationId:
				return id
	var layouts := {"layout-2": c.map}
	var count := 0
	var missing := 0
	var quantity_checked := false
	for item: Dictionary in c.registry:
		var sid: String = item.scenarioId
		var layout: String = c.scenarios[sid].layout
		if not layouts.has(layout):
			var data := Catalog.scenario_data(c, sid)
			if not data.ok:
				return data.errorMessage
			layouts[layout] = data.value.map
		var board: Dictionary = layouts[layout]
		if [board.cells.size(), board.edges.size()] != SIZES[layout]:
			return "地图规模错误 " + sid
		var seen := {}
		for row: Dictionary in c.setupEntries[sid]:
			var id: String = row.instanceId
			if seen.has(id) or not c.slots.has(row.slot):
				return "重复实例或未知槽位 " + id
			seen[id] = true
			var units: Dictionary = c[FAMILIES[row.unitIdKind]]
			if not units.has(row.unitId) or units[row.unitId].slot != row.slot:
				return "实例与算子不匹配 " + id
			if row.slot == "1231" and row.state.quantity[0] == 2:
				if units[row.unitId].noncombatDetails.transport != 2:
					return "马车数量映射错误"
				quantity_checked = true
			if row.locationKind == "unresolved_hex":
				if row.slot != "5145" or not row.locationHexes.is_empty():
					return "未解析的非边界标记 " + id
				missing += 1
			elif row.locationKind == "hex":
				if board.byPrintedHex.get(row.printedHex) != row.locationHexes[0]:
					return "格号映射错误 " + sid + " " + row.printedHex
		if seen.size() != c.scenarios[sid].pieces:
			return "初设实例数量不符 " + sid
		count += seen.size()
	if count != 67935 or missing != 3 or layouts.size() != 5 or not quantity_checked:
		return "未覆盖全部初设、布局或马车"
	var a: String = c.map.byPrintedHex["GB A1.01"]
	var b: String = c.map.byPrintedHex["GB A1.02"]
	if MapData.movement_cost(c.map, a, b, "wheel") != 1 or MapData.movement_cost(c.map, b, a, "wheel") != 4:
		return "双向移动费用错误"
	a = c.map.byPrintedHex["CB F19.28"]
	b = c.map.byPrintedHex["CB F19.27"]
	if MapData.movement_cost(layouts["layout-1"], a, b, "leg") != null or MapData.movement_cost(c.map, a, b, "leg") != 1:
		return "双板接缝费用错误"
	for printed: String in c.documents.mapConfig.isolatedHexes:
		if not c.map.neighbors[c.map.byPrintedHex[printed]].is_empty():
			return "孤格新增了连边 " + printed
	for file: String in c.source.files:
		if FileAccess.get_sha256(Catalog.ROOT + "data/source/" + file) != c.source.files[file]:
			return "文件校验失败 " + file
	for file: String in c.source.additionalFiles:
		if FileAccess.get_sha256(Catalog.ROOT + file) != c.source.additionalFiles[file]:
			return "文件校验失败 " + file
	return ""
