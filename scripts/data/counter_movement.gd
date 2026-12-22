extends RefCounted

## 将两个算子母库共用的印刷字段转成通规盘面字段。
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const MOBILITY := {"white": "leg", "black": "wheel", "red": "track", "yellow": "track"}


static func ground(piece: Dictionary, profile: Dictionary) -> Dictionary:
	var move: bool = piece.get("setupMode") == "move" or piece.get("mode") == "move" or piece.get("face") == "move"
	var front: Dictionary = profile.get("front") if profile.get("front") is Dictionary else {}
	var back: Dictionary = profile.get("back") if profile.get("back") is Dictionary else {}
	var face := back if move or piece.get("reduced", false) else front
	var kind := str(profile.get("type", ""))
	var strength := str(front.get("A", ""))
	var allowance := str(face.get("MA", ""))
	var combat := strength.trim_prefix("(").trim_suffix(")").is_valid_float() or kind in ["HQ", "Army", "Corps", "Front"]
	var size := "other"
	if kind.ends_with(" Bn") or kind == "Bn":
		size = "battalion"
	elif kind.ends_with(" Co") or kind == "Co":
		size = "company"
	var re := str(profile.get("RE", ""))
	var mobility := str(MOBILITY.get(face.get("ma_color", ""), ""))
	var values := {"combat": combat, "attackCapable": combat and not strength.begins_with("(") \
			and strength.is_valid_float() and float(strength) > 0.0,
		"mode": "move" if move else "combat", "moveMode": move,
		"mobility": mobility,
		"allowance": float(allowance) if allowance.is_valid_float() else 0.0,
		"printedRe": float(re) if re.is_valid_float() else UnitModel.re_by_class(size),
		"stepsLost": int(piece.get("steps_lost", piece.get("stepsLost", 0)))}
	## 地面运输点数算子（Truck/Wagon Point）：把印值点数与运输类型落入通规 §13.2 字段。
	var transport_kind := _transport_kind(profile, kind)
	var transport_points := _transport_points(profile, face)
	if transport_kind != "" and transport_points > 0 and allowance.is_valid_float() and allowance != "":
		values["kind"] = "transport"
		values["combat"] = false
		values["attackCapable"] = false
		values["transportPoints"] = transport_points
		values["transportKind"] = transport_kind
		values["noncombatKind"] = "transport_point"
		values["cargo"] = int(piece.get("cargo", 0))
		if mobility == "":
			values["mobility"] = "wheel" if transport_kind == "truck" else "leg"
	return piece.merged(values, true)


static func _transport_kind(profile: Dictionary, raw_type: String) -> String:
	var hint := (raw_type + " " + str(profile.get("name", ""))).to_lower()
	if str(profile.get("combat_category", "")).to_lower() == "air":
		return ""
	if hint.contains("wagon"):
		return "wagon"
	if hint.contains("truck"):
		return "truck"
	return ""


static func _transport_points(profile: Dictionary, face: Dictionary) -> int:
	for raw: Variant in [face.get("transport", null), profile.get("capacity", null),
			profile.get("transportPoints", null)]:
		if raw == null:
			continue
		var text := str(raw).strip_edges().to_upper().trim_suffix("T")
		if text.is_valid_int() and int(text) > 0:
			return int(text)
	return 0
