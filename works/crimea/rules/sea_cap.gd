extends RefCounted

## Crimea v1.1 §1.1d + Playbook 07：海上运力上限（SP）。
## 05：苏军 1943 年 2 SP、1944 年 3 SP，轴心 2 SP；07：苏军 3 SP，轴心 2 SP 受三项苏军条件逐项减半。

const SIDES := ["axis", "soviet"]


## §1.1d：年代基础值。meta 可直接给 soviet / axis，或给 soviet_1943 / soviet_1944。
## 剧本只给一个苏军总值时用标量 sea_cap_values（03/04）或 sea_cap_sp（01），均记作苏军 Sea Cap。
static func base_values(meta: Dictionary, date: String) -> Dictionary:
	var base := {"axis": 0.0, "soviet": 0.0}
	var raw: Variant = meta.get("sea_cap_values", null)
	if raw is int or raw is float:
		base["soviet"] = float(raw)
		return base
	if not raw is Dictionary:
		var scalar: Variant = meta.get("sea_cap_sp", null)
		if scalar is int or scalar is float:
			base["soviet"] = float(scalar)
		return base
	var table: Dictionary = raw
	var year := int(date.substr(0, 4)) if date.length() >= 4 and date.substr(0, 4).is_valid_int() else 0
	var year_key := str(year)
	if year > 0 and table.has(year_key):
		base["soviet"] = float(table.get(year_key, 0.0))
	elif table.has("soviet"):
		base["soviet"] = float(table.get("soviet", 0.0))
	elif year >= 1944 and table.has("soviet_1944"):
		base["soviet"] = float(table.get("soviet_1944", 0.0))
	elif table.has("soviet_1943"):
		base["soviet"] = float(table.get("soviet_1943", 0.0))
	if table.has("axis"):
		base["axis"] = float(table.get("axis", 0.0))
	return base


## Playbook 07：三项条件各使轴心 Sea Cap 减半（可叠加）：
## 1) 苏军炮兵（非迫击炮/喀秋莎）战斗面射程覆盖 F10.04；
## 2) 苏军 56 集团军 HQ 位于 F10.04 七格内海岸格；
## 3) 苏军 Interdiction 标记位于 F9.06。
static func axis_halvings(facts: Dictionary) -> int:
	var count := 0
	for key: String in ["artilleryInRange", "hqCoastal", "interdiction"]:
		if facts.get(key, false) == true:
			count += 1
	return count


## §1.9h：轴心鱼雷机封锁 F47.01 海军释放点期间，苏军 Sea Cap 减半（halve_soviet）。
static func values(meta: Dictionary, date: String, halving_facts: Dictionary = {},
		halve_axis: bool = false, halve_soviet: bool = false) -> Dictionary:
	var out := base_values(meta, date)
	if halve_axis:
		var count := axis_halvings(halving_facts)
		if count > 0:
			out["axis"] = float(out.get("axis", 0.0)) / pow(2.0, float(count))
	if halve_soviet:
		out["soviet"] = float(out.get("soviet", 0.0)) / 2.0
	return out