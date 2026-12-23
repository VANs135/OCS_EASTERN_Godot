extends RefCounted

## TFB §2.4h — 后方区域单位（Reserve / Training / Security / Police / Replacement /
## Koruck / Ersatz / Border，以及匈牙利、立陶宛单位）：不得主动移动至苏军可攻击战斗单位相邻格；
## 若已在相邻格不要求离开；可正常攻击、战后推进或撤退，但不得参与突袭。

const Modes := preload("res://scripts/rules/series/modes.gd")

const REAR_AREA_MARKERS := ["reserve", "training", "security", "police", "replacement", "koruck",
	"ersatz", "border", "sec div", "pol div"]
const REAR_AREA_NATIONS := ["hun", "lith"]


static func _profile_text(unit: Dictionary, profile: Dictionary) -> String:
	var parts: Array = []
	for source: Dictionary in [unit, profile]:
		for key: String in ["name", "type", "identity", "number"]:
			var value := str(source.get(key, "")).strip_edges()
			if value != "":
				parts.append(value)
	return " ".join(parts).to_lower()


## 有“Reserve Corps”字样的军部不是后方区域单位。
static func is_rear_area(unit: Dictionary, profile: Dictionary = {}) -> bool:
	if str(unit.get("side", "")) != "axis":
		return false
	var nation := str(profile.get("nation", unit.get("nation", ""))).to_lower()
	if REAR_AREA_NATIONS.has(nation):
		return true
	var text := _profile_text(unit, profile).replace("reserve corps", " ")
	for marker: String in REAR_AREA_MARKERS:
		if text.contains(marker):
			return true
	return false


## 可攻击战斗单位：在场、战斗单位且战斗面攻击值 > 0，并受当前模式效果许可。
static func attack_capable(unit: Dictionary, profile: Dictionary) -> bool:
	if str(unit.get("hex", "")) == "" or not bool(unit.get("combat", false)):
		return false
	if not bool(unit.get("attackCapable", false)):
		return false
	var face: Dictionary = (profile.get("factors", {}) as Dictionary).get(str(unit.get("mode", "combat")), {})
	if float(face.get("attack", 0.0)) <= 0.0:
		return false
	var effect := Modes.ground_mode_effect({
		"face": str(unit.get("mode", "combat")),
		"moveMode": bool(unit.get("moveMode", false)),
		"strategic": bool(unit.get("strategic", false)),
		"stratMode": bool(unit.get("stratMode", false)),
	})
	return bool(effect.get("canAttack", true))


## 返回苏军可攻击战斗单位所在格集合。
static func hostile_attack_hexes(state: Dictionary, profile_of: Callable) -> Dictionary:
	var result := {}
	var units: Dictionary = state.get("units", {}) if state.get("units", {}) is Dictionary else {}
	for raw_id: Variant in units:
		var unit: Variant = units[raw_id]
		if not unit is Dictionary:
			continue
		var row: Dictionary = unit
		if str(row.get("side", "")) != "soviet":
			continue
		var profile: Dictionary = profile_of.call(row) if profile_of.is_valid() else {}
		if attack_capable(row, profile):
			result[str(row.get("hex", ""))] = true
	return result


## §2.4h：axis 后方区域单位进入 hex 会主动移至苏军可攻击战斗单位相邻格时拒绝。
static func entry_refusal(unit: Dictionary, hex: String, neighbors: Dictionary,
		hostile_hexes: Dictionary, profile: Dictionary) -> bool:
	if not is_rear_area(unit, profile):
		return false
	for neighbor: Variant in neighbors.get(hex, []):
		if hostile_hexes.has(str(neighbor)):
			return true
	return false


## §2.4h：后方区域单位不得参与突袭（正常攻击与战后推进不受限）。
static func overrun_refusal(unit: Dictionary, profile: Dictionary) -> bool:
	return is_rear_area(unit, profile)