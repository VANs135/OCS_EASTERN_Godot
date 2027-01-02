extends RefCounted

## 通规集存读档共享窗：只读宿主传入的槽位摘要、可用性、阻塞原因与操作反馈；
## 通过宿主回调发保存 / 读取 / 清空意图。本文件不触碰文件、不引用作品或会话，不写权威状态。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const SeriesWindow := preload("res://scripts/view/series_ui/series_window.gd")

const ACTIONS := ["save", "load", "clear"]
const ACTION_LABELS := {"save": "保存到槽", "load": "从槽读档", "clear": "清空槽"}
const ERROR_KIND_LABELS := {
	"emptySlot": "槽为空",
	"storageUnavailable": "存储不可用",
	"noSessionToSave": "无可保存的会话",
	"notJson": "文件不是 JSON",
	"scenarioUnknown": "剧本不在库内",
	"innerScenarioMismatch": "剧本不一致",
	"rngNotReplayable": "掷骰不可复算",
	"versionMismatch": "版本不匹配",
	"corrupt": "存档损坏",
	"other": "存档错误",
}
const BLOCKED_FALLBACK := {
	"setup": "初设未确认 · 暂不能存档",
	"settlement": "结算未完成 · 暂不能存档",
	"storageUnavailable": "无存储介质（不落盘）",
	"noSession": "没有可保存的对局",
}


static func create(context: Dictionary = {}) -> Dictionary:
	var state := {
		"storage": false,
		"canSave": false,
		"blocked": "",
		"blockedText": "",
		"sessionPresent": false,
		"sessionLabel": "",
		"slot": {},
		"lastAutosaveAt": 0,
		"versionRows": [],
		"feedback": {},
		"lastAction": "",
	}
	_apply(state, context, true)
	return state


## 用宿主最新投影刷新（默认保留当前反馈条，不冲掉刚发生的保存/读档提示）。
static func sync(state: Dictionary, context: Dictionary) -> Dictionary:
	_apply(state, context, false)
	return summary(state)


static func _apply(state: Dictionary, context: Dictionary, reset_feedback: bool) -> void:
	if context.has("storage"):
		state["storage"] = bool(context.get("storage", false))
	if context.has("canSave"):
		state["canSave"] = bool(context.get("canSave", false))
	if context.has("blocked"):
		state["blocked"] = str(context.get("blocked", ""))
	if context.has("blockedText"):
		state["blockedText"] = str(context.get("blockedText", ""))
	if context.has("sessionPresent"):
		state["sessionPresent"] = bool(context.get("sessionPresent", false))
	if context.has("sessionLabel"):
		state["sessionLabel"] = str(context.get("sessionLabel", ""))
	if context.has("slot"):
		var raw_slot: Variant = context.get("slot", {})
		state["slot"] = (raw_slot as Dictionary).duplicate(true) if raw_slot is Dictionary else {}
	if context.has("lastAutosaveAt"):
		state["lastAutosaveAt"] = int(context.get("lastAutosaveAt", 0))
	if context.has("versionRows"):
		var rows: Variant = context.get("versionRows", [])
		state["versionRows"] = (rows as Array).duplicate(true) if rows is Array else []
	if context.has("feedback"):
		var raw_feedback: Variant = context.get("feedback", {})
		state["feedback"] = (raw_feedback as Dictionary).duplicate(true) if raw_feedback is Dictionary else {}
	elif reset_feedback:
		state["feedback"] = {}


static func summary(state: Dictionary) -> Dictionary:
	var slot: Dictionary = state.get("slot", {}) if state.get("slot", {}) is Dictionary else {}
	var storage := bool(state.get("storage", false))
	var exists := not slot.is_empty() and bool(slot.get("exists", true))
	var usable := storage and exists and bool(slot.get("usable", false))
	var blocked := str(state.get("blocked", ""))
	var blocked_text := str(state.get("blockedText", ""))
	if blocked_text == "":
		blocked_text = str(BLOCKED_FALLBACK.get(blocked, ""))
	var can_save := storage and bool(state.get("canSave", false))
	var can_load := usable
	var can_clear := storage and exists
	var error_info: Dictionary = slot.get("error", {}) if slot.get("error", {}) is Dictionary else {}
	var feedback: Dictionary = state.get("feedback", {}) if state.get("feedback", {}) is Dictionary else {}
	var session_present := bool(state.get("sessionPresent", false))
	var session_label := str(state.get("sessionLabel", ""))
	if session_label == "" and not session_present:
		session_label = "初设中（尚未建立会话）"
	var hint := ""
	if not session_present:
		hint = "初设未确认 · 暂不能存档"
	elif not can_save:
		hint = "暂不可保存：" + (blocked_text if blocked_text != "" else "本地存储不可用")
	return {
		"storage": storage,
		"showEntry": storage,
		"sessionPresent": session_present,
		"sessionLabel": session_label,
		"canSave": can_save,
		"canLoad": can_load,
		"canClear": can_clear,
		"blocked": blocked,
		"blockedText": blocked_text,
		"hint": hint,
		"slotExists": exists,
		"slotUsable": usable,
		"slot": slot.duplicate(true),
		"error": error_info.duplicate(true),
		"errorKind": str(error_info.get("kind", "")),
		"errorLabel": error_label(error_info),
		"feedback": feedback.duplicate(true),
		"feedbackKind": str(feedback.get("kind", "")),
		"feedbackText": str(feedback.get("message", "")),
		"lastAutosaveAt": int(state.get("lastAutosaveAt", 0)),
		"lastAutosaveText": format_time(int(state.get("lastAutosaveAt", 0))),
		"versionRows": _array_copy(state.get("versionRows", [])),
		"actions": _action_rows(can_save, can_load, can_clear),
	}


static func _action_rows(can_save: bool, can_load: bool, can_clear: bool) -> Array:
	var rows: Array = []
	if can_save:
		rows.append({"id": "save", "label": ACTION_LABELS.save, "primary": true})
	if can_load:
		rows.append({"id": "load", "label": ACTION_LABELS.load, "primary": true})
	if can_clear:
		rows.append({"id": "clear", "label": ACTION_LABELS.clear, "primary": false})
	return rows


static func error_label(error: Dictionary) -> String:
	var label := str(error.get("label", ""))
	if label != "":
		return label
	return str(ERROR_KIND_LABELS.get(str(error.get("kind", "")), "存档错误"))


## 宿主意图：save / load / clear。先按当前摘要守卫（阻塞/空槽不调用宿主），
## 再把意图交给宿主回调，记录操作反馈并按宿主返回刷新摘要。
## host 可提供 callable: save/load/clear（无参，返回 bool 或 {ok,message,errorCode,slot}）；
## 可选可调用 refresh（无参，返回下一份上下文）用于操作后同步摘要。
static func request(state: Dictionary, action: String, host: Dictionary = {}) -> Dictionary:
	var act := str(action)
	if not ACTIONS.has(act):
		return _reject(state, act, "ui_save_action", "无法识别的存档操作")
	var info := summary(state)
	var allowed := false
	var refusal := ""
	var refusal_message := ""
	match act:
		"save":
			allowed = bool(info.canSave)
			if not allowed:
				refusal = "storageUnavailable" if not bool(info.storage) else "save_blocked"
				refusal_message = "本地存储不可用" if not bool(info.storage) \
					else (str(info.blockedText) if str(info.blockedText) != "" else "当前不可保存")
		"load":
			allowed = bool(info.canLoad)
			if not allowed:
				refusal = "load_unavailable"
				if not bool(info.storage):
					refusal = "storageUnavailable"
					refusal_message = "本地存储不可用"
				elif not bool(info.slotExists):
					refusal_message = "存档槽为空"
				else:
					var err: Dictionary = info.error
					refusal_message = str(err.get("detail", "存档不可读"))
					if refusal_message == "":
						refusal_message = "存档不可读，拒绝恢复"
		"clear":
			allowed = bool(info.canClear)
			if not allowed:
				refusal = "storageUnavailable" if not bool(info.storage) else "clear_empty"
				refusal_message = "本地存储不可用" if not bool(info.storage) else "存档槽为空"
	if not allowed:
		return _reject(state, act, refusal, refusal_message)
	var handler := _handler(host, act)
	if not handler.is_valid():
		return _reject(state, act, "ui_save_host", "宿主未提供该存档操作")
	var outcome: Variant = handler.call()
	var ok := false
	var message := ""
	var raw: Dictionary = {}
	if outcome is Dictionary:
		raw = outcome
		ok = bool(raw.get("ok", false))
		message = str(raw.get("message", raw.get("errorMessage", "")))
	else:
		ok = bool(outcome)
	if ok and message == "":
		message = _default_success(act)
	if not ok and message == "":
		message = "操作失败"
	state["lastAction"] = act
	state["feedback"] = {"kind": "success" if ok else "error", "message": message}
	if raw.has("slot") and raw.get("slot") is Dictionary:
		state["slot"] = (raw.slot as Dictionary).duplicate(true)
	var refresh := _handler(host, "refresh")
	if refresh.is_valid():
		var context: Variant = refresh.call()
		if context is Dictionary:
			_apply(state, context, false)
	return {
		"ok": ok,
		"action": act,
		"errorCode": "" if ok else str(raw.get("errorCode", "save_failed")),
		"message": message,
		"feedback": (state.get("feedback", {}) as Dictionary).duplicate(true),
	}


static func _default_success(action: String) -> String:
	match action:
		"save": return "已保存到槽"
		"load": return "已从槽读档"
		"clear": return "存档槽已清空（当前对局未受影响）"
	return "完成"


static func _reject(state: Dictionary, action: String, code: String, message: String) -> Dictionary:
	state["lastAction"] = action
	state["feedback"] = {"kind": "error", "message": message}
	return {"ok": false, "action": action, "errorCode": code, "message": message,
		"feedback": (state.get("feedback", {}) as Dictionary).duplicate(true)}


static func _handler(host: Dictionary, key: String) -> Callable:
	var value: Variant = host.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value as Callable
	return Callable()


static func new_window() -> PanelContainer:
	return SeriesWindow.new()


## 渲染共享存读档窗。hooks 可提供 save/load/clear/close 无参回调；窗口只显示与转发意图。
static func render_window(window: PanelContainer, state: Dictionary, hooks: Dictionary = {}) -> void:
	if window == null or not window.has_method("configure"):
		return
	var info := summary(state)
	window.configure("存档 / 读档", "", "", true)
	_add_label(window, "当前会话：" + str(info.sessionLabel),
		Style32.TEXT if bool(info.sessionPresent) else Style32.MUTED, 12)
	_add_label(window, "存储：" + ("本地存储可用" if bool(info.storage) else "无存储介质（不落盘）"),
		Style32.ACCENT if bool(info.storage) else Style32.ALERT, 12)
	var slot_line := "槽为空或不可读"
	if bool(info.slotUsable):
		slot_line = "槽里有档"
	elif bool(info.slotExists):
		slot_line = "槽里有档（不可读）"
	_add_label(window, "存档槽：" + slot_line,
		Style32.ACCENT if bool(info.slotUsable) else Style32.MUTED, 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	window.content.add_child(row)
	for raw_entry: Variant in (info.actions as Array):
		var entry: Dictionary = raw_entry
		var action := str(entry.get("id", ""))
		var button := Style32.button(str(entry.get("label", action)),
			_hook(hooks, action), bool(entry.get("primary", false)))
		button.name = _button_name(action)
		button.custom_minimum_size.x = 96
		button.disabled = not _hook(hooks, action).is_valid()
		row.add_child(button)
	var hint := str(info.hint)
	if hint != "":
		_add_label(window, hint, Style32.MUTED, 11)
	var auto_line := "自动存档：每次回合/阶段切换写入本槽"
	if int(info.lastAutosaveAt) > 0:
		auto_line += "（最近 %s）" % str(info.lastAutosaveText)
	_add_label(window, auto_line, Style32.DIM, 11)
	var feedback_text := str(info.feedbackText)
	if feedback_text != "":
		var feedback_color := Style32.ALERT
		if str(info.feedbackKind) == "success":
			feedback_color = Style32.ACCENT
		elif str(info.feedbackKind) == "info":
			feedback_color = Style32.GOLD
		var feedback_label := _add_label(window, feedback_text, feedback_color, 12)
		feedback_label.name = "SaveFeedback"
	window.content.add_child(Style32.divider())
	if bool(info.slotUsable):
		var slot: Dictionary = info.slot
		_add_label(window, "%s · %s" % [str(slot.get("scenarioId", "")),
			str(slot.get("scenarioName", ""))], Style32.TITLE, 13)
		_add_label(window, "写盘时间：%s" % str(slot.get("savedAtText", "")), Style32.MUTED, 11)
		_add_kv(window, "形态", str(slot.get("formLabel", slot.get("form", ""))))
		_add_kv(window, "回合 / 阶段", "第 %d 回合 · %s" % [int(slot.get("turn", 0)),
			str(slot.get("phaseLabel", slot.get("phase", "")))])
		_add_kv(window, "种子", str(slot.get("seed", "")))
		_add_kv(window, "掷骰游标", "已掷 %d 次" % int(slot.get("drawCount", 0)))
		_add_kv(window, "日志条数", str(slot.get("logEntries", 0)))
		_add_kv(window, "终止原因", str(slot.get("termination", "")) if str(slot.get("termination", "")) != "" else "—")
	elif bool(info.slotExists) and not (info.error as Dictionary).is_empty():
		var error: Dictionary = info.error
		var label_text := error_label(error)
		if str(error.get("kind", "")) == "versionMismatch":
			_add_label(window, "版本不匹配", Style32.ALERT, 13)
			var layer := str(error.get("layer", ""))
			if layer != "":
				_add_label(window, "涉及层：%s" % layer, Style32.TEXT, 12)
			var expected := str(error.get("expected", ""))
			var actual := str(error.get("actual", ""))
			if expected != "" or actual != "":
				_add_label(window, "期望 %s / 实际 %s" % [expected if expected != "" else "—",
					actual if actual != "" else "—"], Style32.TEXT, 12)
		else:
			_add_label(window, label_text, Style32.ALERT, 13)
		var detail := str(error.get("detail", ""))
		if detail != "":
			_add_label(window, detail, Style32.TEXT, 12)
		var error_hint := str(error.get("hint", ""))
		if error_hint != "":
			_add_label(window, "怎么办：" + error_hint, Style32.MUTED, 11)
	var version_rows: Array = info.versionRows
	if not version_rows.is_empty():
		window.content.add_child(Style32.divider())
		_add_label(window, "版本", Style32.DIM, 11)
		for raw_row: Variant in version_rows:
			var version_row: Dictionary = raw_row if raw_row is Dictionary else {}
			_add_label(window, "%s  %s" % [str(version_row.get("label", "")),
				str(version_row.get("value", ""))], Style32.MUTED, 10)
	var close_button := Style32.button("关闭", _hook(hooks, "close"))
	close_button.name = "CloseAction"
	close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	window.actions.add_child(close_button)
	window.finish()


static func _add_label(window: PanelContainer, text: String, color: Color, size: int) -> Label:
	var label := Style32.label(text, color, size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	window.content.add_child(label)
	return label


static func _add_kv(window: PanelContainer, key: String, value: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	window.content.add_child(line)
	var key_label := Style32.label(key, Style32.MUTED, 11)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(key_label)
	line.add_child(Style32.label(value, Style32.TEXT, 11))


static func _hook(hooks: Dictionary, key: String) -> Callable:
	var value: Variant = hooks.get(key, null)
	if value is Callable and (value as Callable).is_valid():
		return value as Callable
	return Callable()


static func _button_name(action: String) -> String:
	match action:
		"save": return "SaveAction"
		"load": return "LoadAction"
		"clear": return "ClearAction"
	return "SaveAction"


static func format_time(unix: int) -> String:
	if unix <= 0:
		return ""
	return Time.get_datetime_string_from_unix_time(unix).replace("T", " ")


static func _array_copy(value: Variant) -> Array:
	return (value as Array).duplicate(true) if value is Array else []
