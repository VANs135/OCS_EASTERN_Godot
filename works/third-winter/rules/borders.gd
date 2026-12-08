extends RefCounted

## 剧本边界的通用载体：`campaign.borders[name] = {"edge": [边界格...], "inside": [境内参考格...]}`。
## 国境线在地图数据里不存在（edges 只有 bridge/rail/river/riverName/road，terrains 无 Border），
## 所以边界只能由剧本显式给格清单；"境内"由参考格做不跨边界格的洪泛得出。
## 用途：1.3 罗马尼亚空军盒的“只在罗马尼亚境内”、2.5a 罗军地理限制、罗军要塞境内判定。

const DEFAULT_EDGE := "edge"
const DEFAULT_INSIDE := "inside"


static func spec(name: String, data: Dictionary) -> Dictionary:
	var borders: Variant = data.get("campaign", {}).get("borders")
	if borders is Dictionary:
		var entry: Variant = (borders as Dictionary).get(name)
		if entry is Dictionary:
			return entry
	return {}


## 边界格集合：`edge`（显式格清单）+ `line`（含河流与海岸段在内的整条线）+ `seaBlock`（海口封口格）。
## `line` 参与阻断，是因为苏罗边界的河段/海岸段只存在 `line` 里，光靠 `edge` 洪泛会绕过河与海。
## `seaBlock` 是线旁不画进 `line` 的封口格：海口段沿 C50.4/C50.3/C50.2 东侧轮廓下行再折到 C51.2、
## C51.1（共 10 段，`line` 展开 14 点），若不给东侧邻格加封，洪泛会从 C51.1 经 C52.0 绕到整片
## 东岸（实测 8561 格）。01 包按这条线境内为 1615 格。
## 注：`edges` 字段代码不读，只有测试断言用它（现为 `line` 相邻对去重后的段数）。
static func edge(name: String, data: Dictionary) -> Dictionary:
	var out := {}
	var s := spec(name, data)
	var keep_inside: Array = s.get("insideHexes", [])
	for hex: Variant in s.get(DEFAULT_EDGE, []):
		out[str(hex)] = true
	for hex: Variant in s.get("line", []):
		out[str(hex)] = true
	for hex: Variant in s.get("seaBlock", []):
		out[str(hex)] = true
	# insideHexes：边界线上但归属境内的格（如海口处 C51.1），不进阻断集合。
	for hex: Variant in keep_inside:
		out.erase(str(hex))
	return out


## 从参考格出发、不穿越边界格的洪泛；返回格集合（参考格之外的格不含边界格本身）。
static func inside(name: String, data: Dictionary) -> Dictionary:
	var edge_hexes := edge(name, data)
	var seeds: Array = spec(name, data).get(DEFAULT_INSIDE, [])
	var reach := {}
	var queue: Array = []
	for seed: Variant in seeds:
		var hex := str(seed)
		if hex == "" or edge_hexes.has(hex) or reach.has(hex):
			continue
		reach[hex] = true
		queue.append(hex)
	if queue.is_empty() or edge_hexes.is_empty():
		return reach if not queue.is_empty() else {}
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var head := 0
	while head < queue.size():
		var cur := str(queue[head])
		head += 1
		for near: Variant in neighbors.get(cur, []):
			var next := str(near)
			if edge_hexes.has(next) or reach.has(next):
				continue
			reach[next] = true
			queue.append(next)
	return reach


static func is_inside(name: String, hex: String, data: Dictionary) -> bool:
	return bool(inside(name, data).get(hex, false))
