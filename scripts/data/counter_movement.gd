extends RefCounted

## 将两个算子母库共用的印刷字段转成通规盘面字段。
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const MOBILITY := {"white": "leg", "black": "truck", "red": "track", "yellow": "track"}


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
	var values := {"combat": combat, "attackCapable": combat and not strength.begins_with("(") \
			and strength.is_valid_float() and float(strength) > 0.0,
		"mode": "move" if move else "combat", "moveMode": move,
		"mobility": str(MOBILITY.get(face.get("ma_color", ""), "")),
		"allowance": float(allowance) if allowance.is_valid_float() else 0.0,
		"printedRe": float(re) if re.is_valid_float() else UnitModel.re_by_class(size),
		"stepsLost": int(piece.get("steps_lost", piece.get("stepsLost", 0)))}
	return piece.merged(values, true)
