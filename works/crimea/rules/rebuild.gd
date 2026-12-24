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


## HQ 单位定义资格：HQ 类型或带投送距离（与运行时落点判定同口径）。
static func is_hq(profile: Dictionary) -> bool:
	if str(profile.get("type", "")) in ["HQ", "Army", "Corps", "Front", "Pz Corps", "Reserve Corps",
			"Corps HQ", "Pz Army", "Army Group HQ"]:
		return true
	var radius: Variant = profile.get("command_radius", null)
	return (radius is int or radius is float) and int(radius) > 0


## 苏军刚性重建落点：只有方面军 HQ 才算；普通集团军 HQ 不算。
static func is_front_hq(profile: Dictionary) -> bool:
	var type := str(profile.get("type", ""))
	if not type.begins_with("HQ"):
		return false
	return type.contains("Front") or str(profile.get("name", "")).contains("Front")


## 单位印面 AR（含括号时取数字）；缺失时按 0 处理，任意 Eq 结果均可支付。
static func ar(profile: Dictionary) -> int:
	for face_key: String in ["front", "back"]:
		var face: Variant = profile.get(face_key, {})
		if not face is Dictionary:
			continue
		var raw := str((face as Dictionary).get("AR", ""))
		var digits := ""
		for ch: String in raw:
			if ch >= "0" and ch <= "9":
				digits += ch
		if not digits.is_empty():
			return int(digits)
	return 0


## 评估一次重建能否用当前补员资源支付；资源形如 {pax, eq:[Eq 的 AR 值...], special}。
## 返回 {ok, resource, reason, pax, eq, eqValues, ar, special, steps, maxSteps}。
## Eq 按 1.10a：每份 Eq 带 AR 值，只可重建 AR <= 该值的单位；优先消耗最小可用 Eq。
static func payment(profile: Dictionary, steps: int, resources: Dictionary) -> Dictionary:
	var cost := total_cost(profile, steps)
	if cost.get("ok", false) != true:
		return {"ok": false, "resource": "steps", "reason": str(cost.get("reason", "该单位不能重建")),
			"pax": 0, "eq": 0, "eqValues": [], "ar": 0, "special": 0,
			"steps": steps, "maxSteps": int(cost.get("maxSteps", 1))}
	var pax := int(cost.get("pax", 0))
	var eq_need := int(cost.get("eq", 0))
	var special := int(cost.get("special", 0))
	var available_pax := int(resources.get("pax", 0))
	if available_pax < pax:
		return {"ok": false, "resource": "pax",
			"reason": "Pax 不足，需要 %d，现有 %d" % [pax, available_pax],
			"pax": pax, "eq": eq_need, "eqValues": [], "ar": ar(profile), "special": special,
			"steps": steps, "maxSteps": int(cost.get("maxSteps", 1))}
	var raw_eq: Variant = resources.get("eq", [])
	var eq_pool: Array = []
	if raw_eq is Array:
		for raw_value: Variant in (raw_eq as Array):
			if raw_value is int or raw_value is float:
				eq_pool.append(int(raw_value))
	elif raw_eq is int or raw_eq is float:
		eq_pool.append(int(raw_eq))
	var ar_value := ar(profile)
	var eq_values: Array = []
	if eq_need > 0:
		var eligible: Array = []
		for pool_value: Variant in eq_pool:
			if int(pool_value) >= ar_value:
				eligible.append(int(pool_value))
		eligible.sort()
		if eligible.size() < eq_need:
			var available_text := "无" if eq_pool.is_empty() else ",".join(
				eq_pool.map(func(value: Variant) -> String: return str(int(value))))
			return {"ok": false, "resource": "eq",
				"reason": "Eq 不足：需要 %d 个 AR≥%d 的 Eq，现有 Eq(%s)" % [
					ar_value, eq_need, available_text],
				"pax": pax, "eq": eq_need, "eqValues": [], "ar": ar_value, "special": special,
				"steps": steps, "maxSteps": int(cost.get("maxSteps", 1))}
		eq_values = eligible.slice(0, eq_need)
	var available_special := int(resources.get("special", 0))
	if available_special < special:
		return {"ok": false, "resource": "special",
			"reason": "特殊重建结果不足，需要 %d，现有 %d" % [special, available_special],
			"pax": pax, "eq": eq_need, "eqValues": eq_values, "ar": ar_value, "special": special,
			"steps": steps, "maxSteps": int(cost.get("maxSteps", 1))}
	return {"ok": true, "resource": "", "reason": "", "pax": pax, "eq": eq_need,
		"eqValues": eq_values, "ar": ar_value, "special": special,
		"steps": steps, "maxSteps": int(cost.get("maxSteps", 1))}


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