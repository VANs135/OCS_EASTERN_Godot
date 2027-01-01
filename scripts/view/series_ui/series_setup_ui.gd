extends RefCounted

## 通规集初设窗口模型：分段、数量、按牌面分组、飞机四态排序、合法落点、容量与二次确认。
## 作品只提供分组字段、标签、面图、放置候选与特有决定；本文件不写作品名或专规规则，
## 也不改权威状态：所有函数都是“输入只读投影，输出界面模型/命令建议”。

const Airbase := preload("res://scripts/rules/series/airbase.gd")

const AIRCRAFT_GROUPS := [
	{"id": "active-ready", "label": "激活 · 完好", "active": true, "reduced": false},
	{"id": "active-reduced", "label": "激活 · 减损", "active": true, "reduced": true},
	{"id": "inactive-ready", "label": "未激活 · 完好", "active": false, "reduced": false},
	{"id": "inactive-reduced", "label": "未激活 · 减损", "active": false, "reduced": true},
]
const DEFAULT_SECTIONS := [
	{"id": "units", "label": "战斗单位"},
	{"id": "sp", "label": "SP 与运输点"},
	{"id": "air", "label": "飞机"},
]


## 分段标签与数量：空段在非当前时压暗，但切换段不丢其他段数据。
static func section_tabs(sections: Array, active: String, counts: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in sections:
		var section: Dictionary = raw if raw is Dictionary else {}
		var id := str(section.get("id", ""))
		out.append({"id": id, "label": str(section.get("label", id)),
			"count": int(counts.get(id, 0)), "active": id == active,
			"empty": int(counts.get(id, 0)) == 0, "dimmed": int(counts.get(id, 0)) == 0 and id != active})
	return out


static func section_counts(pieces: Array) -> Dictionary:
	var counts := {"units": 0, "sp": 0, "air": 0}
	for raw: Variant in pieces:
		var piece: Dictionary = raw if raw is Dictionary else {}
		var kind := str(piece.get("kind", ""))
		if kind == "aircraft":
			counts["air"] += 1
		elif kind == "transport" or int(piece.get("transportPoints", 0)) > 0 or piece.has("tokens"):
			counts["sp"] += 1
		else:
			counts["units"] += 1
	return counts


static func aircraft_state(unit: Dictionary) -> String:
	var active := bool(unit.get("active", false))
	var reduced := bool(unit.get("reduced", false)) or int(unit.get("stepsLost", 0)) > 0 \
		or int(unit.get("steps", 1)) < int(unit.get("printedSteps", unit.get("steps", 1)))
	if active:
		return "active-reduced" if reduced else "active-ready"
	return "inactive-reduced" if reduced else "inactive-ready"


static func aircraft_order(unit: Dictionary) -> int:
	var state := aircraft_state(unit)
	for index: int in AIRCRAFT_GROUPS.size():
		if str(AIRCRAFT_GROUPS[index].id) == state:
			return index
	return AIRCRAFT_GROUPS.size()


## 飞机四态分组：固定顺序，空组隐藏；组内按牌面（definitionId / face）再按 id 排序。
static func group_aircraft(units: Array) -> Array:
	var buckets := {}
	for raw: Variant in units:
		var unit: Dictionary = raw if raw is Dictionary else {}
		var state := aircraft_state(unit)
		if not buckets.has(state):
			buckets[state] = []
		(buckets[state] as Array).append(unit)
	var groups: Array = []
	for spec: Dictionary in AIRCRAFT_GROUPS:
		var id := str(spec.id)
		var rows: Array = buckets.get(id, [])
		if rows.is_empty():
			continue
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var face_a := "%s:%s" % [str(a.get("definitionId", "")), str(a.get("face", ""))]
			var face_b := "%s:%s" % [str(b.get("definitionId", "")), str(b.get("face", ""))]
			if face_a != face_b:
				return face_a < face_b
			return str(a.get("id", "")) < str(b.get("id", "")))
		groups.append({"id": id, "label": str(spec.label), "count": rows.size(), "units": rows.duplicate()})
	return groups


## 按牌面分组（不限飞机）：供分段内“同类牌面叠一块”的展示。
static func group_by_face(units: Array, face_field := "definitionId") -> Array:
	var order: Array = []
	var buckets := {}
	for raw: Variant in units:
		var unit: Dictionary = raw if raw is Dictionary else {}
		var face := str(unit.get(face_field, ""))
		if face == "":
			face = str(unit.get("id", ""))
		if not buckets.has(face):
			order.append(face)
			buckets[face] = []
		(buckets[face] as Array).append(unit)
	var groups: Array = []
	for face: String in order:
		var rows: Array = buckets[face]
		groups.append({"face": face, "count": rows.size(), "units": rows.duplicate(),
			"label": str((rows[0] as Dictionary).get("name", face))})
	return groups


## 合法落点：作品给候选格与占用上限；这里只做并集、判合法与高亮集合，不替作品发明规则。
static func legal_hexes(unit: Dictionary, candidates: Array, occupancy: Dictionary = {},
		limit := 1) -> Array:
	var out: Array = []
	var active := bool(unit.get("active", false)) and str(unit.get("kind", "")) == "aircraft"
	for raw: Variant in candidates:
		var hex := str(raw)
		if hex == "" or out.has(hex):
			continue
		var used := int(occupancy.get(hex, 0))
		if active and used >= limit:
			continue
		out.append(hex)
	return out


## 图外落点：只有作品声明存在图外盒且该格无盒占用限制时才出现；不存在则不画空按钮。
static func offmap_points(boxes: Array) -> Array:
	var out: Array = []
	for raw: Variant in boxes:
		var box: Dictionary = raw if raw is Dictionary else {}
		var id := str(box.get("id", ""))
		if id == "":
			continue
		out.append({"id": id, "label": str(box.get("label", id)),
			"count": int(box.get("count", 0)), "unlimited": bool(box.get("unlimited", false)),
			"enabled": bool(box.get("enabled", true))})
	return out


## 数个（或数格）激活飞机：非激活不占激活机位，供容量核对。
static func sole_active_count(units: Array, hex: String = "") -> int:
	var count := 0
	for raw: Variant in units:
		var unit: Dictionary = raw if raw is Dictionary else {}
		if str(unit.get("kind", "")) != "aircraft" or not bool(unit.get("active", false)):
			continue
		if hex != "" and str(unit.get("hex", "")) != hex:
			continue
		count += 1
	return count


## 容量判定：激活飞机才占基地机位，非激活不占，图外盒不限。
## 三级机场（普通）激活上限 4+3=7，已 7 架时第 8 架拒绝；批量超容量整批拒绝，不做部分落位。
static func activation_capacity(base: Dictionary, active_count: int, request_count: int) -> Dictionary:
	if str(base.get("kind", "hex")) == "offmap" or bool(base.get("unlimited", false)):
		return {"ok": true, "remaining": 9999, "requested": request_count, "reason": ""}
	var level := maxi(1, int(base.get("level", 1)))
	var airstrip := bool(base.get("airstrip", false))
	var stack_limit := Airbase.active_stack_limit(level, airstrip)
	var refit_limit := Airbase.refit_capacity(level, airstrip)
	var stack_remaining := maxi(0, stack_limit - active_count)
	var remaining := mini(stack_remaining, refit_limit)
	if active_count >= stack_limit:
		return {"ok": false, "remaining": 0, "requested": request_count,
			"reason": "ui_setup_air_stack", "message": "激活堆叠已达基地上限（%d）" % stack_limit}
	if request_count <= 0:
		return {"ok": true, "remaining": remaining, "requested": request_count, "reason": ""}
	if request_count > remaining:
		return {"ok": false, "remaining": remaining, "requested": request_count,
			"reason": "ui_setup_air_capacity", "message": "超出基地激活容量（剩 %d）" % remaining}
	return {"ok": true, "remaining": remaining - request_count, "requested": request_count, "reason": ""}


## 批量激活：先整批判容量，整批通过才产出命令；任一超限则整批不落位。
static func batch_activate_command(base: Dictionary, active_count: int, unit_ids: Array,
		hex := "") -> Dictionary:
	var check := activation_capacity(base, active_count, unit_ids.size())
	if not bool(check.ok):
		return {"ok": false, "command": {}, "placed": [], "check": check}
	return {"ok": true, "placed": unit_ids.duplicate(),
		"command": {"type": "setup-air-batch", "hex": hex, "unitIds": unit_ids.duplicate()},
		"check": check}


## 切方清选择：换阵营或换执行方时清掉选中单位/高亮格；盘面剩余数沿用宿主计数。
static func side_changed(state: Dictionary, new_side: String) -> Dictionary:
	var changed := str(state.get("side", "")) != new_side
	return {"changed": changed, "side": new_side,
		"selected": "" if changed else str(state.get("selected", "")),
		"selectedHex": "" if changed else str(state.get("selectedHex", "")),
		"highlight": [] if changed else (state.get("highlight", []) as Array).duplicate()}


## 底部主操作：唯一合法操作自动成为主键；多项时取作品给出顺序首个；无可用操作不渲染空按钮。
static func primary_action(actions: Array, auto_unique := true) -> Dictionary:
	var enabled: Array = []
	for raw: Variant in actions:
		var action: Dictionary = raw if raw is Dictionary else {}
		if bool(action.get("enabled", true)) and not bool(action.get("hidden", false)):
			enabled.append(action)
	if enabled.is_empty():
		return {"visible": false, "action": {}}
	if auto_unique and enabled.size() == 1:
		return {"visible": true, "action": (enabled[0] as Dictionary).duplicate(true), "auto": true}
	return {"visible": true, "action": (enabled[0] as Dictionary).duplicate(true), "auto": false}


## 自动放置：仅当唯一候选且未锁定且不丢信息时直接选它；否则交给玩家点选。
static func auto_place(candidates: Array, locked := false) -> Dictionary:
	if locked:
		return {"auto": false, "hex": "", "reason": "ui_setup_locked"}
	if candidates.size() == 1:
		return {"auto": true, "hex": str(candidates[0]), "reason": ""}
	return {"auto": false, "hex": "", "reason": "" if candidates.is_empty() else "ui_setup_choice"}


## 放弃/跳过类决定是否需要二次确认：固定与锁定项不可动；可放弃项二次确认后放行。
static func abandon_gate(item: Dictionary, armed := false) -> Dictionary:
	if bool(item.get("locked", false)) or bool(item.get("fixed", false)):
		return {"ok": false, "needConfirm": false, "errorCode": "ui_setup_fixed",
			"message": "固定初设不可改动"}
	if not bool(item.get("abandonable", false)):
		return {"ok": true, "needConfirm": false, "confirmed": false}
	if not armed:
		return {"ok": false, "needConfirm": true, "errorCode": "ui_setup_confirm",
			"message": "再次确认后放弃该项目"}
	return {"ok": true, "needConfirm": false, "confirmed": true}


## 剩余数与盘面相符：按阵营汇总模型中的各单位，供窗口标题/底注核对。
static func side_counts(units: Array, side: String) -> Dictionary:
	var out := {"total": 0, "units": 0, "sp": 0, "air": 0, "offmap": 0}
	for raw: Variant in units:
		var unit: Dictionary = raw if raw is Dictionary else {}
		if str(unit.get("side", "")) != side:
			continue
		out["total"] += 1
		var kind := str(unit.get("kind", ""))
		if kind == "aircraft":
			out["air"] += 1
		elif kind == "transport" or int(unit.get("transportPoints", 0)) > 0:
			out["sp"] += 1
		else:
			out["units"] += 1
		if str(unit.get("hex", "")) == "":
			out["offmap"] += 1
	return out
