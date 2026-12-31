extends RefCounted

## 合并盘面**战斗地形表**（`works/linked-campaigns/rules/merged_combat_terrain.gd`）的用例。
## 锁五件事：① 三作方言都能归一成通规 `features` 形状；② 第三冬的 Attack/Defense 双列与
## 克里米亚的**逐列括号**都不丢；③ 封版库用到的每个地形名都有 CRT 地形线；④ 同名地形两作
## 值不一致时如实记 issue，不静默取一个；⑤ 会话层注入包真的能读到两张表。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const Terrain := preload("res://works/linked-campaigns/rules/merged_combat_terrain.gd")
const BoardData := preload("res://works/linked-campaigns/data/board.gd")

## 合并封版库（`data/tfb-ttw-map.json` 与 `data/ttw-crimea-map.json`）里出现过的全部格内地形名。
const MAP_TERRAINS := ["Open", "Light Woods", "Heavy Woods", "Hills", "Rough", "Mountain",
	"Swamp", "Village", "Minor City", "Major City", "Blocked", "Dry Lake", "Sivash", "Spit",
	"Kerch Strait"]

## 印面不给 CRT 地形线的三类特殊格：海/湖（无地面战斗）、锡瓦什、沙咀（专规 1.5a/1.1e 单独定），
## 它们必须有行，但不要求有 `combatLine`。
const SPECIAL_ROWS := ["Blocked", "Sivash", "Spit"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var injected := Setup.merged_combat_terrain_data()
	expect.call(not injected.is_empty(), "会话层能读到三作战斗地形表")
	if injected.is_empty():
		return
	expect.call(injected.has("third-winter"), "注入包含第三冬表")
	expect.call(injected.has("crimea"), "注入包含克里米亚表")
	# TFB 印面战斗列仓库内没有：不造假表，注入包里就没有这个键。
	expect.call(not injected.has("tfb"), "TFB 战斗列未录入时不伪造空表")

	var built := Terrain.build(injected)
	var features: Dictionary = built.get("features", {})
	var sources: Dictionary = built.get("sources", {})
	expect.call(features.size() >= 18, "归一后的地形行数（%d）" % features.size())
	expect.call(not features.is_empty(), "features 非空")

	# ① 封版库用到的每个可战斗格内地形名都要有 CRT 地形线，否则宣布战斗时 CRT 取不到列。
	var no_line: Array = []
	for name: String in MAP_TERRAINS:
		if SPECIAL_ROWS.has(name):
			if not features.has(name):
				no_line.append(name)
			continue
		if not features.has(name) or Terrain.line_of(features, name) == "":
			no_line.append(name)
	expect.call(no_line.is_empty(), "封版地形名都有 CRT 地形线（缺 %s）" % str(no_line))

	# ② 第三冬 Open：印面 ×2 只对攻方（表里 attack 列 + 无 defense 列）。
	var open_row: Dictionary = features.get("Open", {})
	var open_attack: Dictionary = open_row.get("attack", {})
	var open_armor: Dictionary = open_attack.get("armor", {})
	expect.call(str(open_armor.get("kind", "")) == "multiplier", "Open 装甲读作倍率")
	expect.call(open_armor.get("mult", []) == [2, 1], "Open 装甲 ×2（%s）" % str(open_armor.get("mult", [])))
	expect.call(bool(open_armor.get("attackerOnly", false)), "Open 装甲的 ×2 仅攻方")
	expect.call(open_attack.get("other", {}).get("mult", []) == [1, 1], "Open 其它兵种 ×1")
	expect.call(not open_row.has("defense"), "Open 无 Defense 列（守方 ×1，§9.4d）")
	expect.call(str(open_row.get("combatLine", "")) == "Open", "Open 的 CRT 线是 Open")

	# ③ 第三冬 Mountain：Attack 列「armor 1/3、mech 1/2」，Defense 列「armor 1/3、mech 1」——
	#    两列分开记，守方走 defense 列（§9.4d），不能被攻方列顶掉。
	var mountain: Dictionary = features.get("Mountain", {})
	var m_attack: Dictionary = mountain.get("attack", {})
	var m_defense: Dictionary = mountain.get("defense", {})
	expect.call(m_attack.get("armor", {}).get("mult", []) == [1, 3], "Mountain 攻方装甲 ×1/3")
	expect.call(m_attack.get("mech", {}).get("mult", []) == [1, 2], "Mountain 攻方机步 ×1/2")
	expect.call(m_defense.get("armor", {}).get("mult", []) == [1, 3], "Mountain 守方装甲 ×1/3")
	expect.call(m_defense.get("mech", {}).get("mult", []) == [1, 1], "Mountain 守方机步 ×1")
	expect.call(str(mountain.get("combatLine", "")) == "Extr Close", "Mountain 的 CRT 线是 Extr Close")

	# ④ 克里米亚的印面印法是**逐格括号**：Mountain 行 armor `x1/3*`（不括号）、mech `(x1/2)*`（括号）。
	#    第三冬先入库，所以重点看只有克里米亚才有的行：Light Woods 与河流格边。
	var light: Dictionary = features.get("Light Woods", {})
	var l_armor: Dictionary = light.get("attack", {}).get("armor", {})
	expect.call(l_armor.get("mult", []) == [1, 1], "Light Woods 装甲 ×1（%s）" % str(l_armor.get("mult", [])))
	expect.call(str(light.get("combatLine", "")) == "Close", "Light Woods 的 CRT 线是 Close")
	var minor: Dictionary = features.get("Minor River", {})
	var r_armor: Dictionary = minor.get("attack", {}).get("armor", {})
	expect.call(r_armor.get("mult", []) == [1, 2], "小河格边装甲 ×1/2")
	expect.call(bool(r_armor.get("attackerOnly", false)), "小河格边的括号 → 仅攻方")
	var major: Dictionary = features.get("Major River", {})
	expect.call(major.get("attack", {}).get("armor", {}).get("mult", []) == [1, 4], "大河格边装甲 ×1/4")
	expect.call(major.get("attack", {}).get("mech", {}).get("mult", []) == [1, 2], "大河格边机步 ×1/2")
	# 通规 `_river_multiplier` 只认这三键：Lake/Blocked 由克里米亚的 Blocked 行补出来。
	var rivers := Terrain.river_rows(features)
	expect.call(rivers.size() == 3, "河/湖三键齐全（%d）" % rivers.size())
	expect.call(features.has("Lake/Blocked"), "Blocked 行已补 Lake/Blocked 键")
	# 海/湖行印面不给 CRT 线（blocked 格不发生地面战斗），但倍率必须与印面 `(x1/4)` 一致。
	var lake_armor: Dictionary = features.get("Lake/Blocked", {}).get("attack", {}).get("armor", {})
	expect.call(lake_armor.get("mult", []) == [1, 4], "Lake/Blocked 装甲 ×1/4")

	# ⑤ 取到的每一行都必须能被通规 `_multiplier` 读成数值倍率（不是空字典）。
	var bad_rows: Array = []
	for name: Variant in features.keys():
		for key: String in ["attack", "defense"]:
			var table: Dictionary = features[name].get(key, {}) if features[name].get(key) is Dictionary else {}
			for cls: Variant in table.keys():
				var row: Dictionary = table[cls]
				if str(row.get("kind", "")) != "multiplier" or not (row.get("mult") is Array) \
						or (row.get("mult") as Array).size() != 2:
					bad_rows.append("%s.%s.%s" % [str(name), key, str(cls)])
	expect.call(bad_rows.is_empty(), "每格倍率行都是 [num, den]（坏行 %s）" % str(bad_rows))

	# ⑥ 第三冬改名（Woods→Light Woods、Forest→Heavy Woods）后封版名不重复出现在 sources 里。
	expect.call(str(sources.get("Heavy Woods", "")) == "third-winter", "Heavy Woods 归自第三冬的 Forest")
	expect.call(not features.has("Woods"), "第三冬的 Woods 已改名成 Light Woods")
	expect.call(not features.has("Forest"), "第三冬的 Forest 已改名成 Heavy Woods")

	# ⑦ 版本识别：TFB 缺表要如实报在 unverifiedWorks 里，供面板提示「该作印面战斗列未录入」。
	var unverified: Array = built.get("unverifiedWorks", [])
	expect.call(unverified.has("tfb"), "TFB 列为未录入（%s）" % str(unverified))

	# ⑧ 冲突不静默：同值同线两作并存时不得报冲突（Open 在两作都印 ×2/×1）。
	var conflicts: Array = []
	for issue: Variant in built.get("issues", []):
		if issue is Dictionary and str((issue as Dictionary).get("kind", "")) == "combat-terrain-conflict":
			conflicts.append(str((issue as Dictionary).get("terrain", "")))
	expect.call(not conflicts.has("Open"), "Open 两作同值不记冲突（冲突 %s）" % str(conflicts))

	# ⑨ 空注入包不崩、给显式 issue。
	var empty := Terrain.build({})
	expect.call((empty.get("features", {}) as Dictionary).is_empty(), "空注入包得到空表")
	expect.call(not (empty.get("issues", []) as Array).is_empty(), "空注入包给出 issue")

	# ⑩ 盘面用到的地形名与表对得上：两套合并图逐格检查有没有落不进表的地形。
	for map_id: String in ["tfb-ttw", "ttw-crimea"]:
		var loaded := BoardData.load_map(map_id)
		expect.call(loaded.get("ok", false), "地图可读：%s" % map_id)
		if not loaded.get("ok", false):
			continue
		var hexes: Variant = loaded.value.get("hexes", {})
		var missing := {}
		var rows: Array = (hexes as Dictionary).values() if hexes is Dictionary else (hexes as Array)
		for raw: Variant in rows:
			if not (raw is Dictionary) or (raw as Dictionary).get("on_map", false) != true:
				continue
			var present: Variant = (raw as Dictionary).get("terrains_present", [])
			if not (present is Array):
				continue
			for raw_name: Variant in (present as Array):
				var name := str(raw_name)
				if name != "" and not features.has(name):
					missing[name] = true
		expect.call(missing.is_empty(), "%s 的格内地形都在表里（缺 %s）" % [map_id, str(missing.keys())])
