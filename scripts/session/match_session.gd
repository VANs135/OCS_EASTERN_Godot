extends RefCounted

## 斯摩棱斯克会话适配器：把 Match 的开局、预览和命令收进与第三冬 LocalSession 相同的形状。
## 盘面提交的现有动作统一在这里校验修订并刷新投影。

const Match := preload("res://works/smolensk/runtime/match.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const StackMovement := preload("res://works/smolensk/runtime/stack_movement.gd")
const RollFeedback := preload("res://works/smolensk/runtime/roll_feedback.gd")
const Result := preload("res://scripts/core/result.gd")
const CommandLog := preload("res://scripts/core/command_log.gd")
const MatchSave := preload("res://scripts/session/match_save.gd")
const Rng := preload("res://scripts/core/rng.gd")
const DEFAULT_SAVE_PATH := "user://smolensk-save.json"
const PHASE_LABELS := {"aircraft-refit": "飞机整备", "reinforcement": "增援", "supply": "补给",
	"movement": "移动", "reaction": "反应", "combat": "战斗", "exploitation": "进击",
	"cleanup": "清理", "setup": "初设"}
const FORM_LABELS := {"setup": "初设中（尚未建立会话）", "advancing": "可推进",
	"awaiting": "待结算", "terminated": "已终止"}
const COMMANDS := ["advance", "setup-move", "setup-air-batch", "setup-flip", "setup-reserve", "flip", "reserve-release", "fuel", "move", "finish-move", "stop", "supply-choose", "supply-forage", "supply-recover", "supply-eat",
	"supply-assign-losses", "combat-roll", "combat-terrain", "combat-settle", "combat-retreat", "combat-retreat-paths", "combat-advance", "overrun-roll", "breakout", "breakout-return", "refit-base", "refit-air-box", "air-mission", "air-mission-begin", "air-mission-continue", "air-mission-settle", "air-mission-return", "air-segment", "side-next", "air-interception", "airdrop-plan", "airdrop-cancel", "airdrop-delay", "artillery-barrage", "barrage-allocate", "arrival-place", "arrival-remove", "variable-repl", "variable-supply", "special-repl", "special-pick", "special-return", "rebuild", "security-place", "security-remove", "panzer-dg", "dump-panzer", "mobilization-unlock", "mobilization-batch", "mobilization-submit", "transport-load", "transport-unload", "transport-merge", "transport-split", "extender-convert", "extender-split", "extender-collapse", "rail-transport", "rail-convert", "airbase-work", "hedgehog-work", "dump-blow", "consolidate", "breakdown-create", "breakdown-absorb", "construction-marker", "frontal-reserve"]

var _game: RefCounted
var _record: Dictionary
var _shown: Dictionary = {}
var _undo_states: Array = []
var _last_move: Dictionary = {}
var _save_path := ""
var _last_autosave_at := 0
var _autosave_key := ""
var _last_save_error: Dictionary = {}


static func open(seed: int, scenario_id := "", options := {}, save_path := "") -> Dictionary:
	var opened := Match.start(seed, scenario_id, options)
	if not opened.ok:
		return opened
	return Result.success(from_match(opened.value, save_path))


## 盘面和地图可从同一个 Match 读取详情和预览。修改只从 dispatch 进入。
## save_path 为空表示宿主未提供存储能力（不落盘，也不显示空入口）。
static func from_match(game: RefCounted, save_path := "") -> RefCounted:
	var session: RefCounted = (load("res://scripts/session/match_session.gd") as GDScript).new()
	session._game = game
	session._record = CommandLog.create_record(game.state)
	session._game.state = session._record.state
	session._shown = session.project()
	session._save_path = save_path
	session._autosave_key = session._boundary_key()
	return session


func revision() -> int:
	return _record.revision


func state() -> Dictionary:
	return _game.state.duplicate(true)


func record() -> Dictionary:
	return _record.duplicate(true)


func view() -> Dictionary:
	return _shown.duplicate(true)


func plan(unit_id: String) -> Dictionary:
	return _game.move_plan(unit_id)


func payment_sources(unit_id: String, amount: int) -> Array:
	return _game.payment_sources(_game.state.units.get(unit_id, {}), amount)

func game() -> RefCounted:
	return _game


## ── 单槽本地存读档（会话层）──

static func phase_label(phase: String) -> String:
	return str(PHASE_LABELS.get(phase, phase))


func form() -> String:
	if _game == null:
		return ""
	if _game.is_setup_open():
		return "setup"
	if str(_game.state.get("outcome", "")) != "":
		return "terminated"
	if not (_game.state.get("pending", {}) as Dictionary).is_empty():
		return "awaiting"
	return "advancing"


func form_label() -> String:
	return str(FORM_LABELS.get(form(), form()))


## 存储能力由宿主注入；空路径＝无存储能力（不落盘、不显示空入口）。
func set_save_path(path: String) -> void:
	_save_path = path
	_last_autosave_at = 0
	_last_save_error = {}
	_autosave_key = _boundary_key()


func configure_save_storage(path := DEFAULT_SAVE_PATH) -> void:
	set_save_path(path)


func has_save_storage() -> bool:
	return _save_path != ""


func save_path() -> String:
	return _save_path


func last_autosave_at() -> int:
	return _last_autosave_at


func last_save_error() -> Dictionary:
	return _last_save_error.duplicate(true)


## 保存阻塞：初设未确认或结算未完成时不允许保存（也不写坏旧档）。
func save_block_reason() -> String:
	if _game == null:
		return "noSession"
	if _game.is_setup_open():
		return "setup"
	if not (_game.state.get("pending", {}) as Dictionary).is_empty():
		return "settlement"
	return ""


func save_block_message(reason := "") -> String:
	var code := reason if reason != "" else save_block_reason()
	match code:
		"setup":
			return "初设未确认 · 暂不能存档"
		"settlement":
			return "结算未完成 · 暂不能存档"
		"noSession":
			return "没有可保存的对局"
		"storageUnavailable":
			return "无存储介质（不落盘）"
	return ""


func save_status() -> Dictionary:
	if not has_save_storage():
		return {"storage": false, "canSave": false, "reason": "storageUnavailable",
			"message": save_block_message("storageUnavailable")}
	var reason := save_block_reason()
	return {"storage": true, "canSave": reason == "", "reason": reason,
		"message": save_block_message(reason)}


func save_version_rows() -> Array:
	var fingerprint := ""
	if _game != null:
		fingerprint = str(_game.catalog.source.get("fingerprint", ""))
	return [
		{"label": "存档格式", "value": "v%d" % MatchSave.VERSION},
		{"label": "数据指纹", "value": fingerprint.substr(0, 18) if fingerprint != "" else "—"},
		{"label": "会话容器", "value": "v1"},
		{"label": "掷骰算法", "value": str(Rng.ALGORITHM)},
	]


func _scenario_id() -> String:
	if _game == null:
		return ""
	var manifest: Dictionary = _game.scenario.get("manifest", {}) if _game.scenario.get("manifest", {}) is Dictionary else {}
	if str(manifest.get("scenarioId", "")) != "":
		return str(manifest.scenarioId)
	if str(_game.scenario.get("scenarioId", "")) != "":
		return str(_game.scenario.scenarioId)
	return str(_game.state.get("scenarioId", ""))


func _scenario_name() -> String:
	if _game == null:
		return ""
	var manifest: Dictionary = _game.scenario.get("manifest", {}) if _game.scenario.get("manifest", {}) is Dictionary else {}
	return str(manifest.get("title", manifest.get("name", _scenario_id())))


func _boundary_key() -> String:
	if _game == null:
		return ""
	var state: Dictionary = _game.state
	return "%d|%s|%s|%s" % [int(state.get("turn", 1)), str(state.get("phase", "")),
		str(state.get("phasing", "")), "0" if _game.is_setup_open() else "1"]


func _save_meta() -> Dictionary:
	var state: Dictionary = _game.state
	var rng: Dictionary = state.get("rng", {}) if state.get("rng", {}) is Dictionary else {}
	var history: Array = state.get("history", []) if state.get("history", []) is Array else []
	var options: Dictionary = state.get("options", {}) if state.get("options", {}) is Dictionary else {}
	return {
		"scenarioId": _scenario_id(),
		"scenarioName": _scenario_name(),
		"dataFingerprint": str(_game.catalog.source.get("fingerprint", "")),
		"seed": int(rng.get("seed", 0)),
		"turn": int(state.get("turn", 1)),
		"phase": str(state.get("phase", "")),
		"phasing": str(state.get("phasing", "")),
		"form": form(),
		"date": str(_game.board.date),
		"outcome": str(state.get("outcome", "")),
		"drawCount": int(rng.get("drawCount", 0)),
		"logEntries": history.size(),
		"options": options.duplicate(true),
	}


func _write_slot() -> Dictionary:
	if _game == null:
		return Result.failure("noSessionToSave", "没有可保存的对局")
	var envelope := MatchSave.build_envelope(_save_meta(), _record)
	return MatchSave.write_slot(_save_path, envelope)


func _record_save_error(result: Dictionary) -> Dictionary:
	_last_save_error = save_error_info(result)
	return result


## 手动保存：显式覆盖同槽（旧档若损坏/不兼容也可由玩家显式重存覆盖）。
func save_slot() -> Dictionary:
	if _game == null:
		return _record_save_error(Result.failure("noSessionToSave", "没有可保存的对局"))
	if not has_save_storage():
		return _record_save_error(Result.failure("storageUnavailable", "无存储介质（不落盘）"))
	var reason := save_block_reason()
	if reason != "":
		var blocked := Result.failure("save_blocked", save_block_message(reason))
		blocked["reason"] = reason
		return _record_save_error(blocked)
	var saved := _write_slot()
	if not saved.ok:
		return _record_save_error(saved)
	_last_save_error = {}
	return Result.success({"path": _save_path, "savedAt": int(saved.value.get("savedAt", 0)),
		"slot": slot_summary()})


func save_now() -> Dictionary:
	return save_slot()


## 自动存档：只在阶段/回合边界由界面或 dispatch 调用；阻塞时静默跳过。
## 槽内若是无法兼容的旧档（损坏/版本不符），自动存档跳过以保留原档。
func auto_save() -> Dictionary:
	if _game == null:
		return Result.failure("noSessionToSave", "没有可保存的对局")
	if not has_save_storage():
		return Result.failure("storageUnavailable", "无存储介质（不落盘）")
	var reason := save_block_reason()
	if reason != "":
		var blocked := Result.failure("save_blocked", save_block_message(reason))
		blocked["reason"] = reason
		return blocked
	if _slot_unusable_present():
		return Result.failure("save_protected", "槽内旧档无法兼容，自动存档已跳过以保留原档")
	var saved := _write_slot()
	if saved.ok:
		_last_autosave_at = int(saved.value.get("savedAt", int(Time.get_unix_time_from_system())))
	return saved


## 阶段/回合边界检测：key 变化才尝试自动保存；阻塞或旧档保护时跳过且不覆盖原档。
func autosave_if_boundary() -> Dictionary:
	if _game == null:
		return {"ok": true, "saved": false, "skipped": "no-session"}
	var key := _boundary_key()
	if key == _autosave_key:
		return {"ok": true, "saved": false, "skipped": "same"}
	_autosave_key = key
	if not has_save_storage():
		return {"ok": false, "saved": false, "skipped": "storage", "errorCode": "storageUnavailable"}
	var reason := save_block_reason()
	if reason != "":
		return {"ok": false, "saved": false, "skipped": "blocked", "errorCode": "save_blocked",
			"message": save_block_message(reason)}
	if _slot_unusable_present():
		return {"ok": false, "saved": false, "skipped": "protected", "errorCode": "save_protected",
			"message": "槽内旧档无法兼容，自动存档已跳过以保留原档"}
	var saved := _write_slot()
	if not saved.ok:
		return {"ok": false, "saved": false, "skipped": "error",
			"errorCode": str(saved.get("errorCode", "save_io")),
			"message": str(saved.get("errorMessage", ""))}
	_last_autosave_at = int(saved.value.get("savedAt", int(Time.get_unix_time_from_system())))
	return {"ok": true, "saved": true, "skipped": "", "at": _last_autosave_at}


func load_slot() -> Dictionary:
	if not has_save_storage():
		return _record_save_error(Result.failure("storageUnavailable", "无存储介质（不落盘）"))
	var read := MatchSave.read_slot(_save_path)
	if not read.ok:
		return _record_save_error(read)
	if read.value == null:
		return _record_save_error(Result.failure("emptySlot", "存档槽为空"))
	var checked := _inspect_document(read.value)
	if not checked.ok:
		return _record_save_error(checked)
	var value: Dictionary = checked.value
	var meta: Dictionary = value.meta
	var record: Dictionary = value.record
	var restored := Match.restore_saved(meta, record.state)
	if not restored.ok:
		return _record_save_error(restored)
	var new_game: RefCounted = restored.value
	_game = new_game
	_record = {"state": _game.state, "revision": int(record.get("revision", 0)),
		"receipts": (record.get("receipts", []) as Array).duplicate(true)}
	_shown = project()
	_undo_states = []
	_last_move = {}
	_last_autosave_at = 0
	_last_save_error = {}
	_autosave_key = _boundary_key()
	return Result.success({"slot": slot_summary(), "scenarioId": _scenario_id(),
		"revision": revision()})


func load_now() -> Dictionary:
	return load_slot()


## 清空槽：只删存档文件，不改变当前盘面与会话。
func clear_slot() -> Dictionary:
	if not has_save_storage():
		return _record_save_error(Result.failure("storageUnavailable", "无存储介质（不落盘）"))
	if FileAccess.file_exists(_save_path):
		var error := DirAccess.remove_absolute(_save_path)
		if error != OK:
			return _record_save_error(Result.failure("save_io", "无法删除存档：%s" % _save_path))
	_last_autosave_at = 0
	_last_save_error = {}
	return Result.success({"cleared": true, "slot": slot_summary()})


func clear_slot_now() -> Dictionary:
	return clear_slot()


## 槽摘要：只读；损坏/版本不符时给出分类错误；不抛错、不改当前会话。
func slot_summary() -> Dictionary:
	if not has_save_storage():
		return {"exists": false, "usable": false, "path": "",
			"error": save_error_info("storageUnavailable"), "errorCode": "storageUnavailable"}
	if not FileAccess.file_exists(_save_path):
		return {"exists": false, "usable": false, "path": _save_path, "error": {}}
	var read := MatchSave.read_slot(_save_path)
	if not read.ok:
		return {"exists": true, "usable": false, "path": _save_path,
			"error": save_error_info(read), "errorCode": str(read.get("errorCode", "")),
			"errorMessage": str(read.get("errorMessage", ""))}
	if read.value == null:
		return {"exists": false, "usable": false, "path": _save_path, "error": {}}
	var checked := _inspect_document(read.value)
	if not checked.ok:
		return {"exists": true, "usable": false, "path": _save_path,
			"error": save_error_info(checked), "errorCode": str(checked.get("errorCode", "")),
			"errorMessage": str(checked.get("errorMessage", ""))}
	var value: Dictionary = checked.value
	var meta: Dictionary = value.meta
	var record: Dictionary = value.record
	var phase := str(meta.get("phase", ""))
	var form_code := str(meta.get("form", ""))
	return {
		"exists": true,
		"usable": true,
		"path": _save_path,
		"scenarioId": str(meta.get("scenarioId", "")),
		"scenarioName": str(meta.get("scenarioName", "")),
		"savedAt": int(value.get("savedAt", 0)),
		"savedAtText": Time.get_datetime_string_from_unix_time(int(value.get("savedAt", 0))).replace("T", " "),
		"turn": int(meta.get("turn", 0)),
		"phase": phase,
		"phaseLabel": phase_label(phase),
		"phasing": str(meta.get("phasing", "")),
		"form": form_code,
		"formLabel": str(FORM_LABELS.get(form_code, form_code)),
		"seed": int(meta.get("seed", 0)),
		"drawCount": int(meta.get("drawCount", 0)),
		"logEntries": int(meta.get("logEntries", 0)),
		"revision": int(record.get("revision", 0)),
		"termination": str(meta.get("outcome", "")),
		"date": str(meta.get("date", "")),
		"error": {},
	}


func save_error_info(error: Variant, message := "") -> Dictionary:
	var code := ""
	var detail := message
	var extra: Dictionary = {}
	if error is Dictionary:
		var row: Dictionary = error
		code = str(row.get("errorCode", ""))
		detail = str(row.get("errorMessage", message))
		extra = row
	else:
		code = str(error)
	var info := {"kind": "other", "label": "存档错误", "detail": detail,
		"hint": "可清空槽后重新保存。", "reason": code}
	match code:
		"save_version":
			info.kind = "versionMismatch"
			info.label = "版本不匹配"
			info.layer = str(extra.get("layer", "存档格式"))
			info.expected = extra.get("expected", MatchSave.VERSION)
			info.actual = extra.get("actual", "")
			info.hint = "请清空槽后以当前版本重新保存；原存档不会被自动覆盖。"
		"save_fingerprint":
			info.kind = "versionMismatch"
			info.label = "版本不匹配"
			info.layer = str(extra.get("layer", "数据契约"))
			info.expected = extra.get("expected", "")
			info.actual = extra.get("actual", "")
			info.hint = "请使用与存档一致的数据版本，或清空槽后重新保存。"
		"save_parse":
			info.kind = "notJson"
			info.label = "文件不是 JSON"
			info.hint = "可清空槽后重新保存。"
		"save_scenario":
			info.kind = "scenarioUnknown"
			info.label = "剧本不在库内"
			info.hint = "请清空槽，或使用包含该剧本的客户端读取。"
		"save_rng":
			info.kind = "rngNotReplayable"
			info.label = "掷骰不可复算"
			info.hint = "该档无法可靠恢复骰序，请清空槽后重新保存。"
		"save_corrupt", "save_state", "save_board", "save_record", "save_work":
			info.kind = "corrupt"
			info.label = "存档损坏"
			info.hint = "可清空槽后重新保存。"
		"storageUnavailable":
			info.kind = "storageUnavailable"
			info.label = "存储不可用"
			info.detail = detail if detail != "" else "当前宿主未提供存档存储。"
			info.hint = "当前对局仍可继续；如需存档请使用带本地存储的宿主。"
		"emptySlot":
			info.kind = "emptySlot"
			info.label = "槽为空"
			info.detail = detail if detail != "" else "存档槽里没有可读取的存档。"
			info.hint = "请先保存到槽。"
		"noSessionToSave":
			info.kind = "noSessionToSave"
			info.label = "无可保存的会话"
		"save_blocked":
			info.kind = "other"
			info.label = "暂不可保存"
			info.hint = "完成当前初设或结算后再保存。"
		"save_protected":
			info.kind = "other"
			info.label = "旧档保护"
			info.hint = "清空槽后可重新启用自动存档。"
		"save_io":
			info.kind = "other"
			info.label = "写盘失败"
			info.hint = "请检查存档目录权限后重试。"
	info["reason"] = code
	return info


func _slot_unusable_present() -> bool:
	if not has_save_storage() or not FileAccess.file_exists(_save_path):
		return false
	var read := MatchSave.read_slot(_save_path)
	if not read.ok:
		return true
	if read.value == null:
		return false
	return not _inspect_document(read.value).ok


## 校验存档文档（信封 + 本作状态 + 剧本/指纹 + 骰序）；只读，不触碰当前会话。
func _inspect_document(document: Variant) -> Dictionary:
	var envelope := MatchSave.validate_envelope(document)
	if not envelope.ok:
		return envelope
	var value: Dictionary = envelope.value
	var doc: Dictionary = value.document
	var meta: Dictionary = value.meta
	var record: Dictionary = value.record
	if _game == null:
		return Result.failure("save_state", "当前没有可对照的对局数据")
	var manifests: Dictionary = _game.catalog.get("manifests", {}) if _game.catalog.get("manifests", {}) is Dictionary else {}
	if not manifests.has(str(doc.get("scenarioId", ""))):
		return Result.failure("save_scenario", "存档的剧本不在本机库内：%s" % str(doc.get("scenarioId", "")))
	var current_fp := str(_game.catalog.source.get("fingerprint", ""))
	var saved_fp := str(doc.get("dataFingerprint", ""))
	if saved_fp != current_fp:
		var mismatch := Result.failure("save_fingerprint",
			"存档的数据版本与当前客户端不同（期望 %s，实际 %s）" % [current_fp, saved_fp])
		mismatch["layer"] = "数据契约"
		mismatch["expected"] = current_fp
		mismatch["actual"] = saved_fp
		return mismatch
	var state: Variant = record.get("state", null)
	var state_check := _validate_saved_state(meta, state)
	if not state_check.ok:
		return state_check
	return Result.success({"document": doc, "meta": meta, "record": record,
		"state": state, "savedAt": value.savedAt})


func _validate_saved_state(meta: Dictionary, state: Variant) -> Dictionary:
	if not state is Dictionary:
		return Result.failure("save_corrupt", "存档缺少盘面状态")
	var board_state: Dictionary = state
	if not board_state.get("units") is Dictionary or not board_state.get("dumps") is Dictionary \
			or not board_state.get("airBases") is Array or not board_state.get("rng") is Dictionary \
			or not board_state.get("pending") is Dictionary or not board_state.get("options") is Dictionary \
			or not board_state.get("history") is Array:
		return Result.failure("save_corrupt", "存档的盘面状态不完整")
	if not board_state.get("phase") is String or str(board_state.get("phase", "")) == "":
		return Result.failure("save_corrupt", "存档缺少阶段状态")
	if not str(board_state.get("phasing", "")) in ["axis", "soviet"]:
		return Result.failure("save_corrupt", "存档的行动方无效")
	if not _is_counter(board_state.get("turn")) or int(board_state.get("turn", 0)) < 1:
		return Result.failure("save_corrupt", "存档的回合数无效")
	var rng: Dictionary = board_state.rng
	if not Rng.verify_rng_state(rng):
		return Result.failure("save_rng", "存档中的骰序无法复算")
	if not bool(board_state.get("setupFinished", false)):
		return Result.failure("save_state", "存档处于初设未确认阶段，无法恢复")
	if int(meta.get("seed", -1)) != int(rng.get("seed", -2)):
		return Result.failure("save_state", "存档种子与骰序不一致")
	if int(meta.get("turn", 0)) != int(board_state.get("turn", 0)):
		return Result.failure("save_state", "存档回合与盘面不一致")
	if str(meta.get("phase", "")) != str(board_state.get("phase", "")):
		return Result.failure("save_state", "存档阶段与盘面不一致")
	if str(meta.get("phasing", "")) != str(board_state.get("phasing", "")):
		return Result.failure("save_state", "存档行动方与盘面不一致")
	if int(meta.get("drawCount", -1)) != int(rng.get("drawCount", -2)):
		return Result.failure("save_state", "存档掷骰游标与骰序不一致")
	if int(meta.get("logEntries", -1)) != (board_state.get("history", []) as Array).size():
		return Result.failure("save_state", "存档日志条数与盘面不一致")
	if not _same_value(meta.get("options", {}), board_state.get("options", {})):
		return Result.failure("save_state", "存档选项与盘面对不上")
	var date := str(meta.get("date", ""))
	if date == "" or (board_state.has("date") and str(board_state.get("date", "")) != date):
		return Result.failure("save_state", "存档日期与盘面不一致")
	var expected_form := "advancing"
	if str(board_state.get("outcome", "")) != "":
		expected_form = "terminated"
	elif not (board_state.get("pending", {}) as Dictionary).is_empty():
		expected_form = "awaiting"
	if str(meta.get("form", "")) != expected_form:
		return Result.failure("save_state", "存档形态与盘面不一致")
	if str(meta.get("outcome", "")) != str(board_state.get("outcome", "")):
		return Result.failure("save_state", "存档结局与盘面不一致")
	var cells: Dictionary = _game.catalog.map.cells
	for raw_id: Variant in (board_state.units as Dictionary):
		var unit: Variant = (board_state.units as Dictionary)[raw_id]
		if not unit is Dictionary:
			return Result.failure("save_board", "存档中的算子记录无效")
		var row: Dictionary = unit
		var id := str(raw_id)
		if str(row.get("id", "")) != id:
			return Result.failure("save_board", "存档中的算子标识不一致")
		if not str(row.get("side", "")) in ["axis", "soviet"]:
			return Result.failure("save_board", "存档中的算子阵营无效")
		var hex := str(row.get("hex", ""))
		if hex != "" and not cells.has(hex):
			return Result.failure("save_board", "存档中的算子格号不在本机地图内：%s" % hex)
	for raw_dump_id: Variant in (board_state.dumps as Dictionary):
		var dump: Variant = (board_state.dumps as Dictionary)[raw_dump_id]
		if not dump is Dictionary:
			return Result.failure("save_board", "存档中的补给站记录无效")
		var dump_hex := str((dump as Dictionary).get("hex", ""))
		if dump_hex != "" and not cells.has(dump_hex):
			return Result.failure("save_board", "存档中的补给站格号不在本机地图内：%s" % dump_hex)
	for raw_base: Variant in (board_state.airBases as Array):
		if not raw_base is Dictionary:
			return Result.failure("save_board", "存档中的空军基地记录无效")
		var base: Dictionary = raw_base
		var base_side := str(base.get("side", ""))
		if not base_side in ["axis", "soviet"]:
			return Result.failure("save_board", "存档中的空军基地阵营无效")
		var base_hex := str(base.get("hex", ""))
		if str(base.get("kind", "hex")) == "hex" and not cells.has(base_hex):
			return Result.failure("save_board", "存档中的空军基地格号不在本机地图内：%s" % base_hex)
	return Result.success(true)


static func _is_counter(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= 0 \
		and value <= MatchSave.MAX_SAFE_INTEGER and value == floor(value)


static func _same_value(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key: Variant in (a as Dictionary):
			if not (b as Dictionary).has(key) or not _same_value((a as Dictionary)[key], (b as Dictionary)[key]):
				return false
		return true
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for index: int in range((a as Array).size()):
			if not _same_value((a as Array)[index], (b as Array)[index]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return a == b


## 与 LocalSession 同形：view/ready 返回投影，command 执行一条动作后回新投影。
func dispatch(request: Dictionary) -> Dictionary:
	var kind := str(request.get("kind", ""))
	if kind == "ready":
		kind = "view"
	if kind == "view":
		return Result.success(view())
	if kind != "command":
		return Result.failure("invalid_request", "无法识别此操作")
	var action: Variant = request.get("action")
	if not action is Dictionary or not action.get("type") is String:
		return Result.failure("invalid_command_action", "无法识别此操作")
	var command := {"id": request.get("id", "local:%d" % revision()),
		"expectedRevision": request.get("revision", revision()), "action": action}
	var before: Dictionary = _game.state.duplicate(true)
	var feedback := {}
	var move_path: Array = []
	var move_ids: Array = []
	if str(action.get("type", "")) == "move":
		if action.get("unitIds") is Array:
			for raw_id: Variant in action.unitIds:
				move_ids.append(str(raw_id))
		elif action.get("unitId", "") is String and str(action.get("unitId", "")) != "":
			move_ids = [str(action.get("unitId", ""))]
		var target := str(action.get("target", ""))
		var planned: Dictionary = StackMovement.plan(_game, move_ids) if not move_ids.is_empty() \
			else {"ok": false}
		if planned.ok and planned.value.paths.has(target):
			move_path = (planned.value.paths[target] as Array).duplicate()
	var accepted := CommandLog.accept_command(_record, "local", command,
		func(next: Dictionary, _seat: String, order: Dictionary) -> Dictionary:
			_game.state = next
			next.rng["_dice"] = []
			var result := _run(order)
			var groups: Array = _game.state.rng.get("_dice", [])
			_game.state.rng.erase("_dice")
			if not result.ok:
				return result
			var report: Dictionary = result.value if result.get("value") is Dictionary else {}
			if order.type in ["air-mission", "air-mission-begin", "air-mission-continue",
					"air-mission-settle", "air-mission-return", "air-segment",
					"artillery-barrage", "air-interception", "rebuild"]:
				feedback["report"] = report.duplicate(true)
			if not groups.is_empty():
				var rolls := RollFeedback.describe(order, report, groups)
				feedback["rolls"] = rolls
				_game.state.history.append(RollFeedback.history_line(rolls))
			return Result.success(_game.state))
	if not accepted.ok:
		_game.state = _record.state
		return accepted
	var duplicate: bool = bool(accepted.value.get("duplicate", false))
	_record = accepted.value.record
	_game.state = _record.state
	if not duplicate:
		_undo_states.append(before)
		if _undo_states.size() > 30:
			_undo_states.pop_front()
		if str(action.get("type", "")) == "move" and not move_path.is_empty():
			_last_move = {"before": before, "unitId": str(move_ids[0]) if not move_ids.is_empty() else "",
				"unitIds": move_ids, "path": move_path, "phase": str(_game.state.get("phase", ""))}
		else:
			_last_move = {}
	_shown = project()
	# 阶段/回合切换（含初设完成）后按 Web 习惯尝试自动存档；阻塞/旧档保护时由会话跳过。
	if not duplicate:
		autosave_if_boundary()
	# 单次回执不进入静态投影，刷新、撤回或重发命令不会重复弹出旧骰组。
	var response := view()
	response.merge(feedback)
	return Result.success(response)


func can_undo() -> bool:
	return not _undo_states.is_empty()


## 本地热座撤回上一条命令：恢复命令前局面并重建命令日志。
func undo() -> bool:
	if _undo_states.is_empty():
		return false
	_last_move = {}
	_game.state = _undo_states.pop_back()
	if _game.has_method("clear_caches"):
		_game.clear_caches()
	_record = CommandLog.create_record(_game.state.duplicate(true))
	_shown = project()
	autosave_if_boundary()
	return true


## 逐步撤销：仅当最近一条命令是移动且尚未掷骰/结算/推进时可用。
## 有路径记录时退回路径上一格（在移动前局面上重放前缀，保持骰序一致）；回到起点后可取消改选。
func can_undo_step() -> bool:
	if _last_move.is_empty() or str(_last_move.get("phase", "")) != str(_game.state.get("phase", "")):
		return false
	var pending: Variant = _game.state.get("pending", {})
	return pending is Dictionary and (pending as Dictionary).is_empty()


func undo_step() -> Dictionary:
	if not can_undo_step():
		return Result.failure("move-undo-sealed", "已封账或没有可撤回的移动")
	var before: Dictionary = (_last_move.get("before", {}) as Dictionary).duplicate(true)
	var path: Array = (_last_move.get("path", []) as Array).duplicate()
	var unit_id := str(_last_move.get("unitId", ""))
	var move_ids: Array = _last_move.get("unitIds", [unit_id])
	if move_ids.is_empty():
		move_ids = [unit_id]
	var origin := str(path[0]) if not path.is_empty() else ""
	if path.size() <= 2:
		_game.state = before
		if _game.has_method("clear_caches"):
			_game.clear_caches()
		_record = CommandLog.create_record(_game.state.duplicate(true))
		_shown = project()
		_last_move = {}
		return Result.success({"hex": origin, "atOrigin": true, "unitId": unit_id})
	var target := str(path[path.size() - 2])
	_game.state = before
	if _game.has_method("clear_caches"):
		_game.clear_caches()
	var replayed: Dictionary = StackMovement.move(_game, move_ids, target) if move_ids.size() > 1 \
		else _game.move_unit(unit_id, target)
	if not replayed.ok:
		_game.state = (_record.state as Dictionary).duplicate(true) if _record.has("state") else before
		return Result.failure(str(replayed.get("errorCode", "move-undo-replay")),
			str(replayed.get("errorMessage", "无法退回上一格")))
	_last_move["path"] = path.slice(0, path.size() - 1)
	_last_move["phase"] = str(_game.state.get("phase", ""))
	_record = CommandLog.create_record(_game.state.duplicate(true))
	_shown = project()
	autosave_if_boundary()
	return Result.success({"hex": target, "atOrigin": false, "unitId": unit_id})


func _run(action: Dictionary) -> Dictionary:
	var unit_id := str(action.get("unitId", ""))
	if not StackMovement.active(_game).is_empty():
		var allowed := ["move", "finish-move", "stop", "overrun-roll"] if _game.state.pending.is_empty() else ["combat-settle", "combat-retreat", "combat-retreat-paths"]
		if not allowed.has(action.type):
			return StackMovement.blocked()
	if action.has("unitIds") and action.type in ["flip", "setup-flip", "fuel"]:
		return _counter_batch(action)
	match str(action.type):
		"advance":
			return _game.advance()
		"side-next":
			return _game.switch_actor()
		"setup-move":
			if action.has("unitIds"):
				if not _is_string_list(action.unitIds):
					return Result.failure("setup:ids", "初设名单有误")
				return _game.setup_move_group(action.unitIds, str(action.get("target", "")))
			return _game.setup_move_unit(unit_id, str(action.get("target", "")))
		"setup-air-batch":
			if action.get("unitIds", []) is Array and action.get("hex", "") is String:
				return _game.setup_move_units(action.unitIds, str(action.get("hex", "")))
		"setup-flip":
			return _game.setup_flip_unit(unit_id)
		"setup-reserve":
			return _game.setup_toggle_reserve(unit_id)
		"flip":
			return _game.flip_unit(unit_id)
		"reserve-release":
			return _game.release_reserve(unit_id)
		"fuel":
			return _game.fuel_unit(unit_id, str(action.get("source", "")), str(action.get("method", "single")))
		"move":
			if action.has("unitIds"):
				if not _is_string_list(action.unitIds):
					return Result.failure("move:ids", "移动名单有误")
				return StackMovement.move(_game, action.unitIds, str(action.get("target", "")))
			return _game.move_unit(unit_id, str(action.get("target", "")))
		"finish-move":
			return StackMovement.finish(_game)
		"stop":
			if action.get("unitId", "") is String:
				return _game.stop_unit(str(action.get("unitId", "")))
		"supply-choose":
			return Supply.choose(_game, str(action.get("hex", "")), str(action.get("source", "")))
		"supply-forage":
			return Supply.forage(_game, unit_id)
		"supply-recover":
			return Supply.recover(_game)
		"supply-eat":
			if _is_string_list(action.get("unitIds", [])) and action.get("source", "") is String:
				return Supply.eat(_game, action.get("unitIds", []), str(action.get("source", "")))
		"supply-assign-losses":
			var losses: Variant = action.get("losses")
			if losses is Dictionary and _is_string_list(losses.keys()) and losses.values().all(_is_step_count):
				return Supply.assign(_game, losses)
		"combat-roll":
			if _is_string_list(action.get("attackers")):
				var lists: Array = []
				for key: String in ["attackPayments", "attackInternal", "defensePayments", "defenseInternal"]:
					var value: Variant = action.get(key, [])
					lists.append(value if value is Array else [])
				var terrains: Variant = action.get("attackerTerrains", {})
				return LandCombat.roll(_game, action.attackers, str(action.get("hex", "")),
					str(action.get("attackSource", "")), str(action.get("defenseSource", "")),
					str(action.get("attackerLead", "")), str(action.get("defenderLead", "")),
					lists[0], lists[1], lists[2], lists[3],
					str(action.get("defenderTerrain", "")), terrains if terrains is Dictionary else {})
		"combat-terrain":
			if _is_string_list(action.get("attackers")) and action.get("defenderTerrain", "") is String:
				var terrains: Variant = action.get("attackerTerrains", {})
				return LandCombat.choose_terrain(_game, action.attackers, str(action.get("hex", "")),
					bool(action.get("defenseSupplied", true)), str(action.get("defenderTerrain", "")),
					terrains if terrains is Dictionary else {})
		"overrun-roll":
			if _is_string_list(action.get("attackers")):
				var overrun_lists: Array = []
				for key: String in ["attackPayments", "attackInternal", "defensePayments", "defenseInternal"]:
					var value: Variant = action.get(key, [])
					overrun_lists.append(value if value is Array else [])
				return LandCombat.overrun_roll(_game, action.attackers, str(action.get("hex", "")),
					str(action.get("attackSource", "")), str(action.get("defenseSource", "")),
					str(action.get("attackerLead", "")), str(action.get("defenderLead", "")),
					overrun_lists[0], overrun_lists[1], overrun_lists[2], overrun_lists[3],
					str(action.get("defenderTerrain", "")),
					action.get("attackerTerrains", {}) if action.get("attackerTerrains", {}) is Dictionary else {})
		"breakout":
			if action.get("unitId", "") is String:
				return LandCombat.breakout(_game, str(action.get("unitId", "")))
		"breakout-return":
			if action.get("unitId", "") is String and action.get("hex", "") is String:
				return _game.place_breakout_return(str(action.get("unitId", "")), str(action.get("hex", "")))
		"combat-settle":
			if _is_step_count(action.get("attackingLosses")) and _is_step_count(action.get("defendingLosses")):
				return LandCombat.settle(_game, int(action.attackingLosses), int(action.defendingLosses), true)
		"combat-retreat":
			if _is_string_list(action.get("path")):
				return LandCombat.choose_retreat_path(_game, action.path)
		"combat-retreat-paths":
			if action.get("paths", {}) is Dictionary:
				var tagalongs: Variant = action.get("tagalongs", [])
				var takers: Variant = action.get("extraLossTakers", {})
				if tagalongs is Array and takers is Dictionary:
					return LandCombat.retreat_paths(_game, action.paths, tagalongs, takers)
		"combat-advance":
			if _is_string_list(action.get("units")):
				return LandCombat.advance_after_combat(_game, action.units)
		"refit-base":
			if _is_string_list(action.get("aircraftIds", [])):
				return _game.refit_base(str(action.get("hex", "")), action.get("aircraftIds", []), str(action.get("source", "")))
		"refit-air-box":
			if _is_string_list(action.get("aircraftIds", [])):
				return _game.refit_air_box(action.get("aircraftIds", []))
		"air-mission":
			if _is_string_list(action.get("planeIds", [])):
				var air_options: Dictionary = action.get("options", {}) if action.get("options", {}) is Dictionary else {}
				return _game.execute_air_mission(str(action.get("kind", "barrage")), action.get("planeIds", []), str(action.get("target", "")), air_options)
		"air-mission-begin":
			if _is_string_list(action.get("planeIds", [])):
				var begin_options: Dictionary = action.get("options", {}) if action.get("options", {}) is Dictionary else {}
				return _game.air_mission_begin(str(action.get("kind", "")), action.get("planeIds", []),
					str(action.get("target", "")), begin_options)
		"air-mission-continue":
			var continue_payload: Dictionary = {}
			if action.has("declared"):
				continue_payload["declared"] = bool(action.get("declared", false))
			if action.get("interceptorId", "") is String:
				continue_payload["interceptorId"] = str(action.get("interceptorId", ""))
			if action.get("defenderId", "") is String:
				continue_payload["defenderId"] = str(action.get("defenderId", ""))
			return _game.air_mission_continue(continue_payload)
		"air-mission-settle":
			return _game.air_mission_settle()
		"air-mission-return":
			if action.get("returns", []) is Array:
				return _game.air_mission_return(action.get("returns", []))
		"air-segment":
			if action.get("segment", "") is String:
				return _game.set_air_segment(str(action.get("segment", "")))
		"air-interception":
			if _is_string_list(action.get("planeIds", [])):
				return _game.execute_air_interception(str(action.get("interceptorId", "")), str(action.get("defenderId", "")),
					str(action.get("missionSide", "")), str(action.get("kind", "barrage")), action.get("planeIds", []),
					str(action.get("target", "")))
		"airdrop-plan":
			if action.get("hex", "") is String:
				var plan_unit := str(action.get("unitId", ""))
				if plan_unit == "" and action.get("unitIds", []) is Array \
						and (action.get("unitIds", []) as Array).size() == 1:
					plan_unit = str((action.get("unitIds", []) as Array)[0])
				if plan_unit != "":
					return _game.plan_airdrop(str(action.get("hex", "")), plan_unit)
		"airdrop-cancel":
			if action.get("unitId", "") is String:
				return _game.cancel_airdrop(str(action.get("unitId", "")))
		"airdrop-delay":
			if action.get("unitId", "") is String:
				return _game.delay_airdrop(str(action.get("unitId", "")))
		"artillery-barrage":
			if _is_string_list(action.get("units", [])):
				var barrage_options: Dictionary = action.get("options", {}) if action.get("options", {}) is Dictionary else {}
				return _game.artillery_barrage(action.get("units", []), str(action.get("target", "")),
					str(action.get("source", "")), barrage_options)
		"barrage-allocate":
			if _is_loss_list(action.get("losses", [])):
				return _game.barrage_allocate_losses(action.get("losses", []), str(action.get("side", "")))
		"arrival-place":
			if _is_step_count(action.get("index", -1)) and int(action.get("index", -1)) >= 0 and action.get("hex", "") is String and action.get("recordId", "") is String:
				return _game.arrival_place(int(action.index), str(action.get("hex", "")), str(action.get("recordId", "")), bool(action.get("airBox", false)))
		"arrival-remove":
			if _is_step_count(action.get("index", -1)) and int(action.get("index", -1)) >= 0:
				return _game.arrival_remove(int(action.index))
		"variable-repl":
			return _game.roll_variable_reinforcement()
		"variable-supply":
			if action.get("hex", "") is String:
				return _game.place_variable_supply(str(action.get("hex", "")))
		"special-repl":
			return _game.roll_special_replacement(int(action.get("die", 0)) if _is_step_count(action.get("die", 0)) else 0)
		"special-pick":
			if action.get("unitId", "") is String:
				return _game.confirm_special_replacement(str(action.get("unitId", "")))
		"special-return":
			if action.get("unitId", "") is String and action.get("hex", "") is String:
				return _game.place_special_return(str(action.get("unitId", "")), str(action.get("hex", "")))
		"rebuild":
			if action.get("key", "") is String and action.get("hex", "") is String:
				var steps := int(action.get("steps", 0)) if _is_step_count(action.get("steps", 0)) else 0
				return _game.rebuild_unit(str(action.get("key", "")), str(action.get("hex", "")),
					steps, str(action.get("rebuildType", "")), str(action.get("mode", "combat")))
		"security-place":
			if action.get("hex", "") is String:
				return _game.place_security_marker(str(action.get("hex", "")))
		"security-remove":
			if action.get("hex", "") is String:
				return _game.remove_security_marker(str(action.get("hex", "")))
		"panzer-dg":
			if action.get("unitId", "") is String:
				return _game.apply_panzer_dg(str(action.get("unitId", "")))
		"dump-panzer":
			if action.get("dumpId", "") is String and action.get("group", "") is String:
				return _game.assign_dump_panzer_group(str(action.get("dumpId", "")), str(action.get("group", "")))
		"mobilization-unlock":
			if action.get("unitId", "") is String:
				return _game.unlock_mobilization_unit(str(action.get("unitId", "")))
		"mobilization-batch":
			if action.get("army", "") is String and action.get("ids", []) is Array:
				return _game.unlock_mobilization_batch(str(action.get("army", "")), action.get("ids", []))
		"mobilization-submit":
			if action.get("groups", {}) is Dictionary:
				return _game.mobilization_submit(action.groups)
		"transport-load":
			if action.get("unitId", "") is String:
				return _game.transport_load(str(action.get("unitId", "")))
		"transport-unload":
			if action.get("unitId", "") is String:
				return _game.transport_unload(str(action.get("unitId", "")))
		"transport-merge":
			if action.get("unitId", "") is String:
				return _game.transport_merge(str(action.get("unitId", "")))
		"transport-split":
			if action.get("unitId", "") is String:
				return _game.transport_split(str(action.get("unitId", "")))
		"extender-convert":
			if action.get("ids", []) is Array:
				return _game.convert_extenders(action.get("ids", []))
		"extender-split":
			if action.get("unitId", "") is String:
				return _game.split_extender(str(action.get("unitId", "")))
		"extender-collapse":
			if action.get("unitId", "") is String and action.get("target", "") is String:
				return _game.collapse_extender(str(action.get("unitId", "")), str(action.get("target", "")))
		"rail-transport":
			if action.get("unitId", "") is String and action.get("hex", "") is String:
				return _game.rail_transport(str(action.get("unitId", "")), str(action.get("hex", "")))
		"rail-convert":
			if action.get("unitId", "") is String and action.get("hex", "") is String:
				var rail_unit: Dictionary = _game.state.units.get(str(action.get("unitId", "")), {})
				if rail_unit.is_empty():
					return Result.failure("invalid_command_action", "单位不存在")
				return _game.rail_repair_auto_convert(rail_unit, str(action.get("hex", "")))
		"airbase-work":
			if action.get("hex", "") is String and action.get("operation", "") is String:
				return _game.airbase_work(str(action.get("hex", "")), str(action.get("operation", "")))
		"hedgehog-work":
			if action.get("hex", "") is String and action.get("operation", "") is String:
				return _game.hedgehog_work(str(action.get("hex", "")), str(action.get("operation", "")))
		"consolidate":
			if action.get("unitId", "") is String:
				var remove_id := str(action.get("removeId", "")) if action.get("removeId", "") is String else ""
				var dead_index := -1
				if action.has("deadIndex") and _is_step_count(action.get("deadIndex")):
					dead_index = int(action.get("deadIndex"))
				return _game.consolidate(str(action.get("unitId", "")), remove_id, dead_index)
		"dump-blow":
			if action.get("dumpId", "") is String:
				var requested := -1
				if action.has("requestedTokens") and _is_step_count(action.get("requestedTokens")):
					requested = int(action.get("requestedTokens"))
				var fixed_die := 0
				if action.has("die") and _is_step_count(action.get("die")):
					fixed_die = int(action.get("die"))
				return _game.dump_blow(str(action.get("dumpId", "")), requested, fixed_die)
		"breakdown-create":
			if action.get("unitId", "") is String:
				var timing := str(action.get("timing", "startMove")) if action.get("timing", "") is String else "startMove"
				return _game.breakdown_create(str(action.get("unitId", "")), timing)
		"breakdown-absorb":
			if action.get("unitId", "") is String and action.get("removeId", "") is String:
				var absorb_timing := str(action.get("timing", "segmentEnd")) if action.get("timing", "") is String else "segmentEnd"
				return _game.breakdown_absorb(str(action.get("unitId", "")), str(action.get("removeId", "")), absorb_timing)
		"construction-marker":
			if action.get("hex", "") is String and action.get("kind", "") is String:
				return _game.place_construction_marker(str(action.get("hex", "")), str(action.get("kind", "")))
		"frontal-reserve":
			if action.get("hex", "") is String:
				var rebuild_hex := str(action.get("rebuildHex", "")) if action.get("rebuildHex", "") is String else ""
				var rebuild_kind := str(action.get("rebuildChoice", "")) if action.get("rebuildChoice", "") is String else ""
				return _game.claim_frontal_reserve(str(action.get("hex", "")), rebuild_kind, rebuild_hex)
	return Result.failure("invalid_command_action", "无法识别此操作或缺少必要参数")


## 同一条命令在 CommandLog 的局面副本上逐枚裁决。任一失败时整组丢弃，成功只记一次撤回。
func _counter_batch(action: Dictionary) -> Dictionary:
	if not _is_string_list(action.unitIds) or action.unitIds.is_empty() or action.has("unitId"):
		return Result.failure("counter:ids", "请选择有效的算子")
	if _game.is_setup_open() != (action.type == "setup-flip") or not _game.state.pending.is_empty() \
			or _game.state.outcome != "":
		return Result.failure("counter:window", "当前不能批量操作")
	if action.type == "fuel" and action.get("method", "single") != "single":
		return Result.failure("counter:fuel", "批量逐枚供油不能同时使用编队或指挥部供油")
	var seen := {}
	for id: String in action.unitIds:
		var unit: Dictionary = _game.state.units.get(id, {})
		if seen.has(id) or unit.get("side") != _game.actor() or not unit.get("combat", false):
			return Result.failure("counter:ids", "所选算子重复或不属于本方战斗单位")
		seen[id] = true
	for id: String in action.unitIds:
		var result: Dictionary
		match action.type:
			"setup-flip": result = _game.setup_flip_unit(id)
			"flip": result = _game.flip_unit(id)
			"fuel": result = _game.fuel_unit(id, str(action.get("source", "")))
		if not result.ok:
			_game.clear_caches()
			return Result.failure(result.errorCode, "%s · %s" % [_game.state.units[id].name, result.errorMessage])
	return Result.success(true)


static func _is_string_list(value: Variant) -> bool:
	return value is Array and value.all(func(item: Variant) -> bool: return item is String)


static func _is_step_count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 9007199254740991 \
		and value == floor(value)


static func _is_loss_list(value: Variant) -> bool:
	if not (value is Array):
		return false
	return (value as Array).all(func(item: Variant) -> bool:
		return item is Dictionary and item.get("unitId", "") is String \
			and _is_step_count(item.get("steps", 0)) and int(item.get("steps", 0)) > 0)


func project() -> Dictionary:
	var state: Dictionary = _game.state
	var units: Array = []
	# 隐藏信息在投影阶段过滤：界面只拿得到观察方可见的算子（4.9a），不再事后裁剪绘制层。
	var fog: Dictionary = _game.fog_projection(_game.actor())
	for unit: Dictionary in fog.get("units", []):
		var id := str(unit.get("id", ""))
		units.append({"id": id, "name": str(unit.get("name", "")), "side": str(unit.get("side", "")),
			"definitionId": str(unit.get("definitionId", "")),
			"hex": str(unit.get("hex", "")), "kind": str(unit.get("kind", "")),
			"mode": str(unit.get("mode", "combat")), "steps": int(unit.get("steps", 0)),
			"allowance": float(unit.get("allowance", 0)), "spent": float(state.spent.get(id, 0)),
			"disorganized": bool(unit.get("disorganized", false)),
			"reserve": bool(unit.get("reserve", false)), "released": bool(unit.get("released", false)),
			"exploit": bool(unit.get("exploit", false))})
	return {
		"session": "smolensk", "scenarioId": _scenario_id(),
		"moving": state.get("moving", []).duplicate(), "stopped": state.get("stopped", {}).duplicate(),
		"revision": revision(), "phase": str(state.phase), "phasing": str(state.phasing),
		"actor": _game.actor(), "turn": int(state.get("turn", 1)), "date": str(_game.board.date),
		"outcome": str(state.outcome), "pending": state.pending.duplicate(true),
		"units": units, "dumps": state.dumps.duplicate(true),
		"fog": {"viewer": str(fog.get("viewer", "")),
			"visibleIds": (fog.get("visibleIds", []) as Array).duplicate(),
			"stackSizeHidden": (fog.get("stackSizeHidden", {}) as Dictionary).duplicate(true)},
		"supplyCaches": state.get("supplyCaches", {}).duplicate(true),
		"history": state.history.slice(maxi(0, state.history.size() - 20)),
		"commands": COMMANDS.duplicate(),
	}
