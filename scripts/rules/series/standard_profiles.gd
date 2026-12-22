extends RefCounted

## 条款：§3.2/§9.3–§9.4（单位类别与战斗地形）、§2.2（标准 TEC 地形战斗列）。
## L1 通规：把各作品算子档案归一成战斗/翻面/移动动作层所需定义；不引用作品层文件。


static func combat_class(profile: Dictionary, fallback_category: String = "") -> String:
	var raw := str(profile.get("combat_category", fallback_category)).to_lower()
	if raw in ["armor", "tank", "panzer"]:
		return "armor"
	if raw in ["mech", "mechanized", "motorized"]:
		return "mech"
	return "other"


static func _number(value: Variant) -> float:
	if value is int or value is float:
		return float(value)
	var text := str(value).strip_edges()
	if text.is_valid_float():
		return float(text)
	return 0.0


static func _face(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {"attack": 0.0, "ar": 0.0, "ma": 0.0}
	var data: Dictionary = raw
	return {
		"attack": _number(data.get("A", 0)),
		"ar": _number(data.get("AR", 0)),
		"ma": _number(data.get("MA", 0)),
		"barrage": _number(data.get("barrage", 0)),
		"range": _number(data.get("range", 0)),
	}


## 档案 -> 动作层定义。extra 可带 mobility、category、antiTank。
static func definition(profile: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var category := str(extra.get("category", profile.get("combat_category", "")))
	var anti_tank: Variant = profile.get("antiTank", profile.get("anti_tank", 0))
	var anti_tank_level := 0
	if anti_tank is String:
		anti_tank_level = int({"none": 0, "light": 1, "heavy": 2}.get(str(anti_tank), 0))
	elif anti_tank is int or anti_tank is float:
		anti_tank_level = int(anti_tank)
	var mobility := str(extra.get("mobility", "leg"))
	var result: Dictionary = profile.duplicate(true)
	result["id"] = str(extra.get("id", profile.get("id", "")))
	result["name"] = str(profile.get("name", result.get("id", "")))
	result["factors"] = {
		"combat": _face(profile.get("front", null)),
		"move": _face(profile.get("back", null)),
	}
	result["classes"] = {"combatClass": combat_class(profile, category)}
	result["antiTank"] = anti_tank_level
	result["bracketed"] = bool(profile.get("bracketed", false))
	result["mobilityByFace"] = {"combat": mobility, "move": mobility}
	var ability: Array = []
	for raw: Variant in profile.get("abilities", []):
		if not ability.has(str(raw)):
			ability.append(str(raw))
	var idx: Variant = profile.get("indep_category", {})
	var idx_code := str((idx as Dictionary).get("code", "")) if idx is Dictionary else ""
	for code: String in [str(profile.get("combat_category", "")), idx_code, str(extra.get("category", ""))]:
		if code in ["eng", "engineer", "pioneer"] and not ability.has("engineer"):
			ability.append("engineer")
	if ability.has("engineer") and not ability.has("engineering"):
		ability.append("engineering")
	result["abilities"] = ability
	result["ability"] = ability.duplicate()
	return result


## 单位行补齐动作层字段（不改作品私有字段）。
static func unit(piece: Dictionary, def: Dictionary) -> Dictionary:
	var unit: Dictionary = piece.duplicate(true)
	unit["definitionId"] = str(unit.get("definitionId", unit.get("ref", def.get("id", ""))))
	unit["name"] = str(unit.get("name", def.get("name", unit.definitionId)))
	var mode := str(unit.get("mode", "combat"))
	var face: Dictionary = (def.get("factors", {}) as Dictionary).get(mode, {})
	var printed_re := float(unit.get("printedRe", 0.0))
	if printed_re <= 0.0:
		printed_re = _number(def.get("RE", 1.0))
	if printed_re <= 0.0:
		printed_re = 1.0
	var printed_steps := maxi(1, int(ceili(printed_re)))
	unit["printedRe"] = printed_re
	unit["printedSteps"] = printed_steps
	unit["steps"] = maxi(0, printed_steps - int(unit.get("stepsLost", 0)))
	unit["bracketed"] = bool(def.get("bracketed", false))
	unit["combat"] = bool(unit.get("combat", false))
	unit["kind"] = str(unit.get("kind", "ground"))
	var abilities: Array = []
	for source: Variant in [def.get("ability", []), def.get("abilities", []),
			unit.get("ability", []), unit.get("abilities", [])]:
		if source is Array:
			for raw: Variant in (source as Array):
				if not abilities.has(str(raw)):
					abilities.append(str(raw))
	unit["ability"] = abilities.duplicate()
	unit["abilities"] = abilities.duplicate()
	unit["attackCapable"] = bool(unit.get("attackCapable", unit.combat))
	unit["mode"] = mode
	unit["moveMode"] = mode == "move"
	if unit.get("allowance") == null:
		unit["allowance"] = float(face.get("ma", 0.0))
	return unit


## 标准 OCS v4.3 地形战斗列（作品专用表未覆盖的通用名沿用同一 TEC 口径）。
static func _mult(num: int, den: int, attacker_only: bool) -> Dictionary:
	return {"kind": "multiplier", "mult": [num, den], "attackerOnly": attacker_only}


static func _flat() -> Dictionary:
	return {"armor": _mult(1, 1, false), "mech": _mult(1, 1, false), "other": _mult(1, 1, false)}


static func features() -> Dictionary:
	var open := {"combatLine": "Open", "attack": {
		"armor": _mult(2, 1, true), "mech": _mult(2, 1, true), "other": _mult(1, 1, false)}}
	var close := {"combatLine": "Close", "attack": _flat()}
	var very_close := {"combatLine": "Very Close", "attack": {
		"armor": _mult(1, 2, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var ext_close := {"combatLine": "Extr Close", "attack": {
		"armor": _mult(1, 3, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var rough := {"combatLine": "Very Close", "attack": {
		"armor": _mult(1, 2, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var swamp := {"combatLine": "Very Close", "attack": {
		"armor": _mult(1, 2, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var village := {"combatLine": "Close", "attack": {
		"armor": _mult(1, 1, false), "mech": _mult(1, 1, false), "other": _mult(1, 1, false)}}
	var minor_city := {"combatLine": "Very Close", "attack": {
		"armor": _mult(1, 2, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var major_city := {"combatLine": "Extr Close", "attack": {
		"armor": _mult(1, 3, false), "mech": _mult(1, 2, false), "other": _mult(1, 1, false)}}
	var minor_river := {"combatLine": "ot", "attack": {
		"armor": _mult(1, 2, true), "mech": _mult(1, 2, true), "other": _mult(1, 2, true)}}
	var major_river := {"combatLine": "ot", "attack": {
		"armor": _mult(1, 4, true), "mech": _mult(1, 2, true), "other": _mult(1, 2, true)}}
	var blocked := {"combatLine": "ot", "attack": {
		"armor": _mult(1, 4, true), "mech": _mult(1, 4, true), "other": _mult(1, 4, true)}}
	return {
		"Open": open, "Light Woods": close, "Woods": close, "Heavy Woods": very_close,
		"Forest": very_close, "Hills": close, "Rough": rough, "Mountain": ext_close,
		"Dry Lake": very_close, "Swamp": swamp, "Village": village,
		"Spit": close, "Minor City": minor_city, "Major City": major_city,
		"Minor River": minor_river, "Major River": major_river,
		"Lake/Blocked": blocked, "Blocked": blocked, "Kerch Strait": blocked, "Sivash": blocked,
	}