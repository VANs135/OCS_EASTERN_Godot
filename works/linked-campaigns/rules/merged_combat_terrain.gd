extends RefCounted

## L3（联动层）：合并盘面的**地面战斗地形表**（TEC 的 Attack/Defense 列与 CRT 地形线）归一。
##
## 三作的印面表都不住在这一层：
##   第三冬 —— `works/third-winter/rules/combat_terrain.gd::TERRAIN_COMBAT`（数值，`attack` 三档
##             `[armor, mech, other]`，`defense` 缺省即「按印面无括号、守方 ×1」）。
##   克里米亚 —— `works/crimea/data/map/tec_crimea.json` 的 `rows[].combat`（印面字符串
##             `(x2)` / `x1/2` / `x1/3*` / `ot` / `P`，括号＝仅攻方；CRT 线记在 `note` 的中英文里）。
##   TFB —— 仓库内没有战斗列数据（`works/tfb/data/movement-tec.json` 只印移动列），本层**不猜**：
##             该作地盘上的地形按同名列的第三冬/克里米亚值取用，并记 `unverifiedWorks`。
##
## 作品之间不得互相 preload（`tools/check-scenarios.ps1` R8），三份表由会话层（X）读出来随
## `prepare` 注入 `mergedCombatTerrain`，本层只做：
##   1. 三份方言 → 通规 `combat_actions.gd` 认的 `features` 形状
##      （`{combatLine, attack: {class: {kind:"multiplier", mult:[num, den], attackerOnly}}, defense: 同}`）；
##   2. 把各作的表行名归到合并封版库的地形名（封版库用 TFB 的 Light/Heavy Woods 命名）；
##   3. 同名地形在两作之间值不一致时记 `issues`，不静默取一个。
## 本层不写任何倍率数字：所有数值都来自注入包本身。

## 各作表里的行名 → 合并封版库的地形名（只改「同一地形在两作里叫法不同」的那些）。
## 第三冬印 Woods/Forest，封版库与克里米亚用 Light Woods/Heavy Woods，两处三列值相同
## （`merged_tec.gd::PROFILES` 同一份 rename 依据）。
const ALIASES := {
	"third-winter": {"Woods": "Light Woods", "Forest": "Heavy Woods"},
	"crimea": {},
	"tfb": {},
}

## 逐作的取表顺序：第三冬的数值列最完整且与印面列序一一对应，先取；克里米亚补它没有的
## （Blocked/湖、Dry Lake、Sivash、Spit、Kerch Strait、河流格边、要塞）。
const TABLE_ORDER := ["third-winter", "crimea", "tfb"]

## 通规 `combat_actions.gd::COMBAT_LINE_ORDER` 的四档名。
const LINES := ["Open", "Close", "Very Close", "Extr Close"]

## 印面常见倍率（供 `_ratio` 把浮点折回印刷分数，避免 0.333333 出现在表里）。
const RATIOS := [[1, 1], [1, 2], [1, 3], [1, 4], [2, 3], [3, 4], [2, 1], [3, 2], [4, 1], [1, 6]]

## 印面「不改变战斗值」的写法：`ot`（other terrain 行）与 `P`（刻赤海峡战斗列印 P）。
const NEUTRAL_MARKS := ["ot", "p"]


## 注入包 → `{features, issues, sources, unverifiedWorks}`。
## 注入包与 `merged_tec.gd::charts` 同一口径：键是作名，值是**该作自己的表**
## （第三冬 `{行名: {crt, attack, defense}}` 字典、克里米亚印面行数组），`#source` 之类的
## 说明键忽略；某作没有表就不放这个键（本层据此记 `unverifiedWorks`，不补空表）。
static func build(injected: Dictionary) -> Dictionary:
	var features := {}
	var issues: Array = []
	var sources := {}
	if injected.is_empty():
		return {"features": features, "issues": [{"kind": "combat-terrain-missing",
			"message": "注入包为空，合并盘面无法定位战斗地形列"}], "sources": sources,
			"unverifiedWorks": []}
	for work: String in TABLE_ORDER:
		var raw: Variant = injected.get(work, null)
		if raw == null:
			issues.append({"kind": "combat-terrain-table-missing", "work": work})
			continue
		var rows: Variant = raw
		if raw is Dictionary and (raw as Dictionary).has("rows"):
			rows = (raw as Dictionary).rows
		var parsed := _parse_work(work, rows)
		issues.append_array(parsed.get("issues", []))
		var table: Dictionary = parsed.get("rows", {})
		if table.is_empty():
			issues.append({"kind": "combat-terrain-table-empty", "work": work})
			continue
		for raw_name: Variant in table.keys():
			var name := str(raw_name)
			var row_value: Dictionary = table[raw_name]
			var normalized := _row_value(row_value)
			if not features.has(name):
				features[name] = normalized
				sources[name] = work
				continue
			var kept: Dictionary = features[name]
			# 先到的行没印 CRT 线、后到的印了：补线不算冲突（克里米亚只在 note 里记类别）。
			if str(kept.get("combatLine", "")) == "" and str(normalized.get("combatLine", "")) != "":
				kept["combatLine"] = str(normalized.combatLine)
			if _differs(kept, _row_value(row_value)):
				issues.append({"kind": "combat-terrain-conflict", "terrain": name,
					"kept": str(sources[name]), "ignored": work})
	# 通规 `_river_multiplier` 认 `Lake/Blocked` 这一键；克里米亚把 Sea/Lake/Estuary 印成一行
	# `Blocked`（`tec_crimea.json` 该行 note 明写三档共用），这里补一条同名行，不改印面值。
	if features.has("Blocked") and not features.has("Lake/Blocked"):
		features["Lake/Blocked"] = (features["Blocked"] as Dictionary).duplicate(true)
		sources["Lake/Blocked"] = str(sources.get("Blocked", "crimea"))
	var unverified: Array = []
	for work: String in TABLE_ORDER:
		if not injected.has(work) or injected[work] == null:
			unverified.append(work)
	return {"features": features, "issues": issues, "sources": sources,
		"unverifiedWorks": unverified}


## 单作方言 → `{行名: {crt, attack: [a,b,c], attackOnly, defense: [a,b,c], defenseOnly}}`。
static func _parse_work(work: String, rows: Variant) -> Dictionary:
	var out := {}
	var issues: Array = []
	var aliases: Dictionary = ALIASES.get(work, {})
	if rows is Dictionary:
		for raw_name: Variant in (rows as Dictionary).keys():
			var name := str(raw_name)
			var row: Variant = (rows as Dictionary)[raw_name]
			if not (row is Dictionary):
				continue
			var crt := str((row as Dictionary).get("crt", ""))
			var attack: Variant = (row as Dictionary).get("attack", null)
			var defense: Variant = (row as Dictionary).get("defense", null)
			if not (attack is Array) or (attack as Array).size() < 3:
				issues.append({"kind": "combat-terrain-row", "work": work, "terrain": name})
				continue
			out[_alias(aliases, name)] = {
				"crt": crt,
				"attack": (attack as Array).slice(0, 3),
				# 第三冬表是「Attack 列 + 可选 Defense 列」的数值方言（`Series.strength` 里
				# 攻方向来只吃 attack 列、守方吃 defense 列，缺 defense 即守方 ×1），
				# 与印面的括号写法同义，故 attack 三列一律记仅攻方。
				"attackOnly": [true, true, true],
				"defense": (defense as Array).slice(0, 3) if defense is Array and (defense as Array).size() >= 3 else [],
				"defenseOnly": [false, false, false],
			}
	elif rows is Array:
		for raw_row: Variant in (rows as Array):
			if not (raw_row is Dictionary):
				continue
			var name := str((raw_row as Dictionary).get("key", ""))
			var combat: Variant = (raw_row as Dictionary).get("combat", {})
			if name == "" or not (combat is Dictionary):
				continue
			var parsed := _parse_printed(name, combat, str((raw_row as Dictionary).get("note", "")))
			if parsed.get("error", "") != "":
				issues.append({"kind": "combat-terrain-cell", "work": work, "terrain": name,
					"message": str(parsed.error)})
				continue
			out[_alias(aliases, name)] = parsed
	return {"rows": out, "issues": issues}


## 印面字符串三列（armor/mech/other）→ 逐列倍率 + 逐列括号（仅攻方）。
## 印面允许**逐格**加括号（克里米亚 Mountain 行 `x1/3*` / `(x1/2)*` / `1` 就是这样印的），
## 所以括号按列记，不能按整行记。`x1/3*`、`x1/2°` 的 `*`/`°` 是脚注标记，不影响倍率本身。
static func _parse_printed(name: String, combat: Dictionary, note: String) -> Dictionary:
	var values: Array = []
	var only: Array = []
	for cls: String in ["armor", "mech", "other"]:
		var raw := str(combat.get(cls, "")).strip_edges()
		if raw == "":
			return {"error": "印面缺 %s 列" % cls}
		var cell := raw
		var cell_only := false
		# 脚注标记 `*`/`°` 印在括号**外面**（克里米亚 `(x1/4)*`），先剥标记再判括号。
		cell = cell.replace("*", "").replace("°", "").strip_edges()
		if cell.begins_with("(") and cell.ends_with(")"):
			cell_only = true
			cell = cell.substr(1, cell.length() - 2).strip_edges()
		var value: Variant = _printed_value(cell)
		if value == null:
			return {"error": "%s 列无法解析印面值 %s" % [cls, raw]}
		values.append(float(value))
		only.append(cell_only)
	return {"crt": _line_from_note(note), "attack": values, "attackOnly": only,
		"defense": [], "defenseOnly": []}


## 印面单值：`x2` / `1` / `x1/2` / `ot` / `P`；`ot`、`P` 按「不改变」记 1。
static func _printed_value(cell: String) -> Variant:
	var text := cell.to_lower().replace("*", "").replace("°", "").strip_edges()
	if text == "":
		return null
	if NEUTRAL_MARKS.has(text):
		return 1.0
	if text.begins_with("x"):
		text = text.substr(1)
	if text.is_valid_float():
		return float(text)
	var parts := text.split("/")
	if parts.size() == 2 and parts[0].is_valid_float() and parts[1].is_valid_float() \
			and float(parts[1]) != 0.0:
		return float(parts[0]) / float(parts[1])
	return null


## CRT 地形线：从印面 `note`（中文注释里的英文类别词）取；取不到记空串由调用方拒绝。
static func _line_from_note(note: String) -> String:
	var text := note
	if text.find("Extremely Close") >= 0 or text.find("Extr Close") >= 0:
		return "Extr Close"
	if text.find("Very Close") >= 0:
		return "Very Close"
	if text.find("Close") >= 0:
		return "Close"
	if text.find("Open") >= 0:
		return "Open"
	return ""


## 归一后的行 → 通规 features 行（`attack`／`defense` 各按 combatClass 落 mult）。
static func _row_value(row: Dictionary) -> Dictionary:
	var attack := _class_row(row.get("attack", []), row.get("attackOnly", []))
	var defense := _class_row(row.get("defense", []), row.get("defenseOnly", []))
	var out := {"combatLine": str(row.get("crt", "")), "attack": attack}
	if not defense.is_empty():
		out["defense"] = defense
	return out


## 逐列倍率 + 逐列括号标记 → `{class: {kind, mult, attackerOnly}}`。
static func _class_row(values: Variant, only: Variant) -> Dictionary:
	var out := {}
	if not (values is Array):
		return out
	var flags: Array = only if only is Array else []
	var classes := ["armor", "mech", "other"]
	for index in classes.size():
		if index >= (values as Array).size():
			break
		var ratio := _ratio(float((values as Array)[index]))
		var flag := bool(flags[index]) if index < flags.size() else false
		out[classes[index]] = {"kind": "multiplier", "mult": ratio, "attackerOnly": flag}
	return out


## 浮点 → 印刷分数 `[num, den]`（0.5 → [1,2]、1/3 → [1,3]、2 → [2,1]）；表外值按千分位折。
static func _ratio(value: float) -> Array:
	if value <= 0.0:
		return [1, 1]
	for pair: Array in RATIOS:
		var ratio := float(pair[0]) / float(pair[1])
		if absf(ratio - value) < 0.0005:
			return [int(pair[0]), int(pair[1])]
	return [int(round(value * 1000.0)), 1000]


## 两行的实际战斗效果是否不同。做法是把「第三冬的 attack+defense 双列」与「克里米亚的单列+括号」
## 都折成同一张「攻方倍率 / 守方倍率」表再比（§9.4d：守方读 Defense 列，没有 defense 列就是 ×1），
## 于是印面写法不同而效果相同的两行不会被误报成冲突。
static func _differs(a: Dictionary, b: Dictionary) -> bool:
	var left := _effective(a)
	var right := _effective(b)
	for key: String in ["attack", "defense"]:
		var table_l: Dictionary = left.get(key, {})
		var table_r: Dictionary = right.get(key, {})
		for cls: String in ["armor", "mech", "other"]:
			if table_l.get(cls, [1, 1]) != table_r.get(cls, [1, 1]):
				return true
	return false


## 折成 `{attack: {class: ratio}, defense: {class: ratio}}`。
static func _effective(row: Dictionary) -> Dictionary:
	var attack := _class_row(row.get("attack", []), row.get("attackOnly", []))
	var defense := _class_row(row.get("defense", []), row.get("defenseOnly", []))
	var out := {"attack": {}, "defense": {}}
	for cls: String in ["armor", "mech", "other"]:
		var attack_mult: Array = [1, 1]
		if attack.has(cls):
			attack_mult = attack[cls].get("mult", [1, 1])
		(out["attack"] as Dictionary)[cls] = attack_mult
		var defense_mult: Array = [1, 1]
		if defense.has(cls):
			defense_mult = defense[cls].get("mult", [1, 1])
		elif attack.has(cls) and not bool(attack[cls].get("attackerOnly", false)):
			defense_mult = attack_mult
		(out["defense"] as Dictionary)[cls] = defense_mult
	return out


static func _alias(aliases: Dictionary, name: String) -> String:
	return str(aliases.get(name, name))


## 该地形在表里能否给出 CRT 地形线；供 L3 在宣布战斗前显式拒绝，而不是让 CRT 取列失败。
static func line_of(features: Dictionary, terrain: String) -> String:
	var row: Variant = features.get(terrain, {})
	if not (row is Dictionary):
		return ""
	return str((row as Dictionary).get("combatLine", ""))


## `features` 里所有可用的格边河流行：通规 `_river_multiplier` 只认 `Minor River`/`Major River`/`Lake/Blocked`。
static func river_rows(features: Dictionary) -> Dictionary:
	var out := {}
	for name: String in ["Minor River", "Major River", "Lake/Blocked"]:
		if features.has(name):
			out[name] = features[name]
	return out
