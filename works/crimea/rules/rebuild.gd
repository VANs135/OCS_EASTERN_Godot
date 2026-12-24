extends RefCounted

## 条款：克里米亚专规 1.10a；OCS v4.3 §13.5、§13.5a–§13.5c 与专规第 12 页 Common Rebuild Table。
## 只判定死亡堆单位是否可按表重建、每一步（或整单位）所需 Pax/Eq/Special 与最大步数；
## 落点、补员池扣减和死亡堆移除由运行层处理。

const INFANTRY_TOKENS := ["inf", "infantry", "rifle", "pio", "sec", "construction", "constr", "kor",
	"mountain", "mtn", "cavalry", "cav", "engineer", "engr", "ld", "landesschutzen", "jg", "jager",
	"fallschirmjager", "police", "polizei", "naval", "marine", "panzergrenadier", "pg", "ur"]
const ARTILLERY_TOKENS := ["artillery", "arty", "mortar", "mort", "rocket", "werfer", "flak", "aa"]
const EQUIPMENT_TOKENS := ["artillery", "arty", "mortar", "mort", "rocket", "werfer", "flak", "aa", "armor",
	"armoured", "armored", "recon", "motorcycle", "motor", "assault", "stug", "su", "tank", "pj"]
const BATTALION_MARKS := [" bn", "bat"]
const REGIMENT_MARKS := [" rgt", "regiment", " bde", "brigade", " kg", "kampfgruppe"]
const DIVISION_MARKS := [" div", "division"]


static func printed_steps(profile: Dictionary) -> int:
	var raw := str(profile.get("RE", ""))
	if raw.is_valid_float() and float(raw) > 1.0:
		return maxi(1, int(ceili(float(raw))))
	return 1


## 苏军刚性重建落点：只有方面军 HQ 才算；普通集团军 HQ 不算。
static func is_front_hq(profile: Dictionary) -> bool:
	var type := str(profile.get("type", ""))
	if not type.begins_with("HQ"):
		return false
	return type.contains("Front") or str(profile.get("name", "")).contains("Front")


## 返回 {ok, pax, eq, special, maxSteps, perStep, reason}。
## 04 的步兵师每一步 2 Pax；步兵旅/海军步兵旅整单位 2 Pax。
static func cost(profile: Dictionary) -> Dictionary:
	var out := {"ok": false, "pax": 0, "eq": 0, "special": 0,
		"maxSteps": 1, "perStep": false, "reason": ""}
	if profile.is_empty():
		out.reason = "缺少单位定义"
		return out
	if _is_no_rebuild(profile):
		out.reason = "该单位带黄圈，不可重建"
		return out
	var raw_type := str(profile.get("type", ""))
	var lower := (" " + raw_type.to_lower() + " ").replace("-", " ")
	var name_lower := (" " + str(profile.get("name", "")).to_lower() + " ").replace("-", " ")
	if lower.contains(" marker "):
		out.reason = "标记不参与重建"
		return out
	if name_lower.contains(" partisan ") or lower.contains(" partisan "):
		out.reason = "游击队按事件返回池，不走重建表"
		return out
	var category := str(profile.get("combat_category", "")).to_lower()
	if category == "air" or lower.contains(" air "):
		out.reason = "空军单位不走地面重建表"
		return out
	var steps := printed_steps(profile)
	out.maxSteps = steps
	if lower.contains(" hq "):
		var face: Dictionary = profile.get("front", {}) if profile.get("front") is Dictionary else {}
		if str(face.get("ma_color", "")).to_lower() == "black":
			out.eq = 1
			out.pax = 1
		else:
			out.pax = 2
		out.ok = true
		out.perStep = false
		out.maxSteps = 1
		return out
	if lower.contains(" pontoon "):
		out.pax = 1
		out.ok = true
		return out
	if category == "transport":
		if name_lower.contains(" wagon "):
			out.pax = 1
			out.ok = true
			return out
		if name_lower.contains(" truck "):
			out.eq = 1
			out.ok = true
			return out
		out.reason = "该运输单位不在重建表"
		return out
	if lower.contains(" rr rgt ") or (lower.contains(" rail ") and lower.contains(" rgt ")):
		out.pax = 1
		out.ok = true
		return out
	if _is_infantry(lower) or category == "inf":
		if lower.contains(" pg ") or lower.contains(" panzergrenadier "):
			out.eq = 1
			out.pax = 1
			out.perStep = steps > 1
			out.ok = true
			return out
		if _is_battalion(lower) and steps == 1:
			out.pax = 1
			out.ok = true
			return out
		if steps > 1 or _is_division(lower):
			out.pax = 2
			out.perStep = steps > 1
			out.maxSteps = steps
			out.ok = true
			return out
		if _is_regiment(lower):
			out.pax = 2
			out.ok = true
			return out
		out.reason = "该步兵单位不在通用重建表"
		return out
	if _is_equipment(lower) or category in ["arty", "armor", "recon"]:
		if _is_artillery(lower) or category == "arty":
			if _is_battalion(lower) and steps == 1:
				out.eq = 1
				out.ok = true
				return out
			if steps > 1 or _is_regiment(lower):
				out.special = 1
				out.perStep = steps > 1
				out.maxSteps = steps
				out.ok = true
				return out
			out.reason = "该炮兵单位不在通用重建表"
			return out
		if _is_battalion(lower) and steps == 1:
			out.eq = 1
			out.ok = true
			return out
		if steps == 1 and _is_regiment(lower):
			out.eq = 1
			out.ok = true
			return out
		out.reason = "该装备单位不在通用重建表"
		return out
	out.reason = "该单位不在通用重建表"
	return out


## 指定重建步数的实际消耗；无步骤时返回失败原因。
static func total_cost(profile: Dictionary, steps: int) -> Dictionary:
	var base := cost(profile)
	if base.get("ok", false) != true:
		return base
	var max_steps := int(base.get("maxSteps", 1))
	if steps < 1 or steps > max_steps:
		return {"ok": false, "reason": "重建步数超出该单位范围"}
	var multiplier := steps if bool(base.get("perStep", false)) else 1
	if not bool(base.get("perStep", false)) and steps != 1:
		return {"ok": false, "reason": "该单位只能整单位重建"}
	return {"ok": true, "pax": int(base.get("pax", 0)) * multiplier,
		"eq": int(base.get("eq", 0)) * multiplier,
		"special": int(base.get("special", 0)) * multiplier,
		"steps": steps, "maxSteps": max_steps, "reason": ""}


static func _is_no_rebuild(profile: Dictionary) -> bool:
	if profile.get("no_rebuild", false) == true or profile.get("noRebuild", false) == true \
			or profile.get("yellow_dot", false) == true:
		return true
	var raw := (" %s %s " % [str(profile.get("type", "")), str(profile.get("name", ""))]).to_lower().replace("-", " ")
	var raw_category: Variant = profile.get("indep_category", {})
	var code := ""
	if raw_category is Dictionary:
		code = str((raw_category as Dictionary).get("code", ""))
	if code == "ski_inf" or raw.contains(" ski "):
		return true
	if raw.contains(" siege "):
		return true
	if raw.contains(" rr arty ") or (raw.contains(" rail ") and raw.contains(" arty ")):
		return true
	if code == "assault":
		return true
	if raw.contains(" assault ") and (raw.contains(" engineer ") or raw.contains(" engr ")
			or raw.contains(" pioneer ")):
		return true
	if raw.contains(" flmpz ") or raw.contains(" funklenk ") or raw.contains(" flammpanzer ") \
			or raw.contains(" fkl ") or raw.contains(" french "):
		return true
	return false


static func _is_infantry(lower: String) -> bool:
	for token: String in INFANTRY_TOKENS:
		if lower.contains(" " + token + " ") or lower.contains(" " + token):
			return true
	return false


static func _is_artillery(lower: String) -> bool:
	for token: String in ARTILLERY_TOKENS:
		if lower.contains(" " + token + " ") or lower.contains(" " + token):
			return true
	return false


static func _is_equipment(lower: String) -> bool:
	for token: String in EQUIPMENT_TOKENS:
		if lower.contains(" " + token + " ") or lower.contains(" " + token):
			return true
	return false


static func _is_battalion(lower: String) -> bool:
	for mark: String in BATTALION_MARKS:
		if lower.contains(mark):
			return true
	return false


static func _is_regiment(lower: String) -> bool:
	for mark: String in REGIMENT_MARKS:
		if lower.contains(mark):
			return true
	return false


static func _is_division(lower: String) -> bool:
	for mark: String in DIVISION_MARKS:
		if lower.contains(mark):
			return true
	return false