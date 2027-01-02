extends RefCounted

## 通规集顶栏盒组投影模型（共享层）：只读作品投影（决策方、阵营与盒列表、容量轨、菜单动作），
## 翻成顶栏可建的条目声明。不写死阵营数量或每方盒数量；不引用作品或会话，不写权威状态。

const DEFAULT_ACTIONS := {
	"status": "status", "log": "log", "undo": "undo", "settings": "settings",
}

const BOX_DEFAULT_LABELS := {
	"dead": "死人堆",
	"air": "地图外空军盒",
	"offmap": "地图外盒",
}


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## 盒按钮文案：盒名 + 分隔符 + 方短名（如「死人堆 · 轴」）。
static func box_caption(box: Dictionary, side: Dictionary) -> String:
	var label := str(box.get("label", box.get("name", "")))
	if label == "":
		label = str(BOX_DEFAULT_LABELS.get(str(box.get("kind", "")), box.get("kind", "")))
	var suffix := str(box.get("suffix", ""))
	if suffix == "":
		suffix = str(side.get("short", side.get("label", "")))
	var separator := str(box.get("separator", " · "))
	if suffix != "" and bool(box.get("showSide", true)):
		return label + separator + suffix
	return label


## 单方盒按钮：只按该方投影的 boxes 列表生成（数量、动作、显隐都由投影决定）。
static func box_buttons(side: Dictionary) -> Array:
	var rows: Array = []
	var side_id := str(side.get("id", ""))
	var raw_boxes: Variant = side.get("boxes", [])
	if not raw_boxes is Array:
		return rows
	for raw: Variant in raw_boxes:
		if not raw is Dictionary:
			continue
		var box: Dictionary = raw
		if bool(box.get("hidden", false)):
			continue
		var kind := str(box.get("kind", ""))
		var action := str(box.get("action", "%s-%s" % [kind, side_id]))
		var caption := box_caption(box, side)
		rows.append({
			"glyph": str(box.get("glyph", box.get("icon", kind))),
			"label": caption,
			"caption": caption,
			"kind": kind,
			"side": side_id,
			"action": action,
			"tooltip": str(box.get("tooltip", caption)),
		})
	return rows


## 顶栏可见的阵营：联机/本地跟投影给的 viewer；未给 viewer（或要裁判全显）时列全部。
## 隐藏的阵营（hidden）永远不列。
static func visible_sides(projection: Dictionary) -> Array:
	var sides: Array = []
	var raw_sides: Variant = projection.get("sides", [])
	if not raw_sides is Array:
		return sides
	var viewer := str(projection.get("viewer", ""))
	var show_all := bool(projection.get("showAllSides", viewer == ""))
	for raw: Variant in raw_sides:
		if not raw is Dictionary:
			continue
		var side: Dictionary = raw
		if bool(side.get("hidden", false)):
			continue
		if show_all or str(side.get("id", "")) == viewer:
			sides.append(side)
	return sides


## 把投影翻成整条顶栏条目（供共享壳 build / rebuild_rail 使用）。
## 条目顺序：推进 / 返回 / 可见方盒组 / 容量轨 / 战况 / 战报 / 撤回 / 弹性空白 / 设置。
static func band_entries(projection: Dictionary) -> Array:
	var entries: Array = []
	var base: Dictionary = DEFAULT_ACTIONS.duplicate(true)
	for key: Variant in _dict(projection.get("actions", {})).keys():
		base[key] = _dict(projection.get("actions", {}))[key]
	if bool(projection.get("showAdvance", true)):
		entries.append({"kind": "advance", "label": str(projection.get("advanceLabel", "推进"))})
	if bool(projection.get("showBack", true)):
		entries.append({"kind": "back", "label": str(projection.get("backLabel", "开始台")),
			"action": str(projection.get("backAction", "menu"))})
	entries.append({"kind": "divider"})
	for raw_side: Variant in visible_sides(projection):
		var side: Dictionary = raw_side
		var entry := {"kind": "side", "id": str(side.get("id", "")), "buttons": box_buttons(side)}
		if side.has("color"):
			entry["color"] = side["color"]
		entries.append(entry)
		entries.append({"kind": "divider"})
	var capacity := _dict(projection.get("capacity", {}))
	if not capacity.is_empty():
		entries.append({"kind": "icon", "glyph": str(capacity.get("glyph", "track")),
			"label": str(capacity.get("label", "容量轨")),
			"action": str(capacity.get("action", "track"))})
		entries.append({"kind": "divider"})
	var status_action := str(base.get("status", ""))
	if status_action != "":
		entries.append({"kind": "icon", "glyph": "status",
			"label": str(base.get("statusLabel", "战况")), "action": status_action})
	var log_action := str(base.get("log", ""))
	if log_action != "":
		entries.append({"kind": "icon", "glyph": "log",
			"label": str(base.get("logLabel", "战报")), "action": log_action})
	entries.append({"kind": "divider"})
	var undo_action := str(base.get("undo", ""))
	if undo_action != "":
		entries.append({"kind": "undo", "label": str(base.get("undoLabel", "撤回")),
			"action": undo_action})
	entries.append({"kind": "spacer"})
	var settings_action := str(base.get("settings", ""))
	if settings_action != "":
		entries.append({"kind": "settings", "label": str(base.get("settingsLabel", "设置与菜单")),
			"action": settings_action})
	return entries


## 只读摘要：供测试与外部核对顶栏投影（不触碰控件树）。
static func summary(projection: Dictionary) -> Dictionary:
	var sides := visible_sides(projection)
	var boxes: Array = []
	var side_ids: Array = []
	for raw_side: Variant in sides:
		var side: Dictionary = raw_side
		side_ids.append(str(side.get("id", "")))
		for raw_box: Variant in box_buttons(side):
			boxes.append(raw_box)
	return {
		"viewer": str(projection.get("viewer", "")),
		"sideIds": side_ids,
		"boxes": boxes,
		"boxCount": boxes.size(),
		"entries": band_entries(projection),
	}
