extends RefCounted

## 斯摩棱斯克本地单槽存读档回归：阻塞、保存/读取/清空、自动保存、损坏/版本拒绝与真实界面接入。
## 存储路径全部落在系统临时目录，不触碰 user:// 下的真实存档。

const Match := preload("res://works/smolensk/runtime/match.gd")
const MatchSession := preload("res://scripts/session/match_session.gd")
const MatchSave := preload("res://scripts/session/match_save.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const SaveUI := preload("res://scripts/view/series_ui/series_save_ui.gd")
const Table := preload("res://works/smolensk/view/table.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_blocked(expect)
	_save_restore(expect, compare)
	_autosave(expect, compare)
	_rejections(expect, compare)
	_table_integration(expect, compare)
	_source_guards(expect)


static func _temp_slot(tag: String) -> String:
	var dir := OS.get_temp_dir().path_join("ocs-smolensk-save-%s-%d" % [tag, Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(dir)
	return dir.path_join("slot.json")


static func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func _read_doc(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _json(value: Variant) -> String:
	return JSON.stringify(value, "", false)


static func _table(game: RefCounted, session: RefCounted) -> Dictionary:
	var table := Table.new()
	table._game = game
	table._session = session
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._hud.build(Control.new(), {})
	table._briefing = false
	table._build_save_layer()
	return {"table": table}


static func _blocked(expect: Callable) -> void:
	# 初设未确认：有存储但不能保存，也不写文件。
	var path := _temp_slot("setup")
	var opened := MatchSession.open(1977, "01-smolensk-campaign", {}, path)
	expect.call(opened.ok, "存读档阻塞 · 战役剧本可开局")
	if opened.ok:
		var session: RefCounted = opened.value
		expect.call(session._game.is_setup_open(), "存读档阻塞 · 开局处于初设阶段")
		var status: Dictionary = session.save_status()
		expect.call(bool(status.storage) and not bool(status.canSave)
			and str(status.reason) == "setup" and str(status.message).contains("初设未确认"),
			"存读档阻塞 · 初设未确认不提供保存")
		var saved: Dictionary = session.save_slot()
		expect.call(not saved.ok and str(saved.get("errorCode", "")) == "save_blocked"
			and str(saved.get("errorMessage", "")).contains("初设未确认"),
			"存读档阻塞 · 初设未确认保存被拒")
		expect.call(not FileAccess.file_exists(path), "存读档阻塞 · 被拒保存不落盘")
		expect.call(str(session.last_save_error().get("label", "")) == "暂不可保存",
			"存读档阻塞 · 保存错误可分类反馈")
		var auto: Dictionary = session.auto_save()
		expect.call(not auto.ok and str(auto.get("errorCode", "")) == "save_blocked"
			and not FileAccess.file_exists(path), "存读档阻塞 · 初设未确认自动保存也跳过")
	# 结算未完：已有对局但 pending 非空时不提供保存，原槽保持不变。
	var path2 := _temp_slot("settle")
	var opened2 := MatchSession.open(1977, "00-vitebsk", {}, path2)
	if opened2.ok:
		var session2: RefCounted = opened2.value
		expect.call(session2.save_slot().ok, "存读档阻塞 · 正常时先写一份旧档")
		var old_text := FileAccess.get_file_as_string(path2)
		session2._game.state.pending = {"advance": ["land-39"], "hex": "19.28",
			"advanceRequired": true}
		var status2: Dictionary = session2.save_status()
		expect.call(not bool(status2.canSave) and str(status2.reason) == "settlement"
			and str(status2.message).contains("结算未完成"),
			"存读档阻塞 · 结算未完不提供保存")
		var blocked: Dictionary = session2.save_slot()
		expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "save_blocked",
			"存读档阻塞 · 结算未完保存被拒")
		expect.call(FileAccess.get_file_as_string(path2) == old_text,
			"存读档阻塞 · 被拒保存不覆盖旧档")
		session2._game.state.pending = {}
		expect.call(session2.save_status().canSave, "存读档阻塞 · 清算完成后恢复可保存")


static func _save_restore(expect: Callable, compare: Callable) -> void:
	var path := _temp_slot("restore")
	var game_a: RefCounted = Match.start(1977, "02-short-campaign",
		{"optionalRules": ["4.1b-more-axis-supply", "4.2c-minimal-fuel"]}).value
	game_a.state.setupFinished = true
	game_a.state.setupSide = ""
	game_a.state.setupConfirmed = ["axis", "soviet"]
	game_a.state.phase = Phase.AIRCRAFT_REFIT
	game_a.state.phasing = "axis"
	game_a.state.pending = {}
	game_a.state.outcome = ""
	game_a.clear_caches()
	var session_a: RefCounted = MatchSession.from_match(game_a, path)
	expect.call(session_a != null and session_a.has_save_storage(), "存读档恢复 · 会话 A 可用")
	var advanced: Dictionary = session_a.dispatch({"kind": "command", "action": {"type": "advance"}})
	var rolled: Dictionary = session_a.dispatch({"kind": "command", "action": {"type": "variable-repl"}})
	expect.call(advanced.ok and rolled.ok
		and str(session_a.view().get("phase", "")) == Phase.REINFORCEMENT
		and int(session_a.state().rng.drawCount) > 0,
		"存读档恢复 · A 推进到增援并产生骰序")
	var state_before: Dictionary = session_a.state()
	var view_before: Dictionary = session_a.view()
	var options_before: Dictionary = (state_before.get("options", {}) as Dictionary).duplicate(true)
	expect.call(bool(options_before.get("moreAxisSupply", false))
		and bool(options_before.get("minimalFuel", false)),
		"存读档恢复 · 存档局带非默认选项以便对照恢复")
	var rng_before: Dictionary = (state_before.get("rng", {}) as Dictionary).duplicate(true)
	var saved: Dictionary = session_a.save_slot()
	expect.call(saved.ok, "存读档恢复 · A 保存成功 %s" % str(saved.get("errorMessage", "")))
	if not saved.ok:
		return
	var summary: Dictionary = session_a.slot_summary()
	expect.call(bool(summary.usable) and bool(summary.exists)
		and str(summary.scenarioId) == "02-short-campaign"
		and str(summary.scenarioName) == "短战役"
		and int(summary.turn) == 1 and str(summary.phase) == Phase.REINFORCEMENT
		and str(summary.phaseLabel) == "增援" and str(summary.form) == "advancing"
		and int(summary.seed) == 1977 and int(summary.revision) == session_a.revision()
		and int(summary.savedAt) > 0 and str(summary.savedAtText) != ""
		and int(summary.drawCount) == int(rng_before.get("drawCount", 0)),
		"存读档恢复 · 槽摘要含剧本/阶段/种子/游标/修订/时间")
	expect.call(session_a.save_version_rows().size() == 4,
		"存读档恢复 · 提供四层版本信息")
	# 另一个剧本、种子与选项完全不同的会话读档：应恢复成存档里的剧本/选项/盘面。
	var opened_b := MatchSession.open(1234, "01-smolensk-campaign",
		{"optionalRules": []}, path)
	expect.call(opened_b.ok, "存读档恢复 · 开局 B 可用")
	if not opened_b.ok:
		return
	var session_b: RefCounted = opened_b.value
	expect.call(str(session_b.view().get("phase", "")) != Phase.MOVEMENT, "存读档恢复 · B 读档前局面不同")
	var loaded: Dictionary = session_b.load_slot()
	expect.call(loaded.ok, "存读档恢复 · B 从槽恢复成功 %s" % str(loaded.get("errorMessage", "")))
	if not loaded.ok:
		return
	compare.call(str(session_b.view().get("scenarioId", "")), "02-short-campaign", "存读档恢复 · 恢复剧本")
	compare.call(str(session_b.state().get("phase", "")), Phase.REINFORCEMENT, "存读档恢复 · 恢复阶段")
	compare.call(session_b.state().get("options", {}), options_before, "存读档恢复 · 恢复选项")
	expect.call(bool(session_b.state().get("options", {}).get("moreAxisSupply", false))
		and bool(session_b.state().get("options", {}).get("minimalFuel", false)),
		"存读档恢复 · 非默认选项随档恢复而非沿用当前开局")
	compare.call(session_b.state().get("rng", {}), rng_before, "存读档恢复 · 恢复骰序")
	expect.call(_json(session_b.state()) == _json(state_before),
		"存读档恢复 · 恢复盘面与未中断会话逐字段一致")
	expect.call(_json(session_b.view()) == _json(view_before),
		"存读档恢复 · 恢复投影与未中断会话一致")
	compare.call(session_b.revision(), session_a.revision(), "存读档恢复 · 恢复修订号")
	# 继续一步：读档会话与未中断会话结果逐字段一致。
	var candidates: Array = session_a._game.variable_supply_candidates()
	expect.call(not candidates.is_empty(), "存读档恢复 · 增援阶段有可放的 SP 落点")
	var target_hex := str(candidates[0]) if not candidates.is_empty() else "01.03"
	var step_a: Dictionary = session_a.dispatch({"kind": "command",
		"action": {"type": "variable-supply", "hex": target_hex}})
	var step_b: Dictionary = session_b.dispatch({"kind": "command",
		"action": {"type": "variable-supply", "hex": target_hex}})
	expect.call(step_a.ok and step_b.ok,
		"存读档恢复 · 读档后继续一步双方接受 %s / %s" % [
			str(step_a.get("errorMessage", "")), str(step_b.get("errorMessage", ""))])
	expect.call(_json(session_b.state()) == _json(session_a.state()),
		"存读档恢复 · 继续一步后盘面与未中断会话一致")
	expect.call(_json(session_b.view()) == _json(session_a.view()),
		"存读档恢复 · 继续一步后投影与未中断会话一致")
	compare.call(session_b.revision(), session_a.revision(), "存读档恢复 · 继续一步后修订一致")
	expect.call(_json(session_b.state().get("rng", {})) == _json(session_a.state().get("rng", {})),
		"存读档恢复 · 继续一步后骰序一致")
	# 清空槽不改变当前盘面。
	var board_before_clear := _json(session_b.state())
	var cleared: Dictionary = session_b.clear_slot()
	expect.call(cleared.ok and bool(cleared.value.get("cleared", false)),
		"存读档恢复 · 清空槽成功")
	expect.call(not FileAccess.file_exists(path), "存读档恢复 · 清空槽删除文件")
	expect.call(_json(session_b.state()) == board_before_clear,
		"存读档恢复 · 清空槽不改变当前盘面")
	var empty: Dictionary = session_b.slot_summary()
	expect.call(not bool(empty.exists) and not bool(empty.usable)
		and (empty.error as Dictionary).is_empty(), "存读档恢复 · 清空后槽摘要为空")
	var no_load: Dictionary = session_b.load_slot()
	expect.call(not no_load.ok and str(no_load.get("errorCode", "")) == "emptySlot",
		"存读档恢复 · 空槽读档被拒")


static func _autosave(expect: Callable, compare: Callable) -> void:
	var path := _temp_slot("auto")
	var opened := MatchSession.open(1977, "00-vitebsk", {}, path)
	expect.call(opened.ok, "自动存档 · 开局可用")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	expect.call(not FileAccess.file_exists(path), "自动存档 · 开局不写盘")
	var same: Dictionary = session.autosave_if_boundary()
	expect.call(bool(same.ok) and not bool(same.saved) and str(same.skipped) == "same"
		and not FileAccess.file_exists(path), "自动存档 · 同一回合/阶段边界不重复写盘")
	var advanced: Dictionary = session.dispatch({"kind": "command", "action": {"type": "advance"}})
	expect.call(advanced.ok, "自动存档 · 阶段推进成功")
	expect.call(FileAccess.file_exists(path), "自动存档 · 阶段切换自动写入槽")
	var summary: Dictionary = session.slot_summary()
	expect.call(bool(summary.usable) and int(summary.revision) == session.revision()
		and str(summary.phase) == Phase.MOVEMENT, "自动存档 · 自动写入的档可读且对应当前局面")
	expect.call(session.last_autosave_at() > 0, "自动存档 · 记录最近自动存档时间")
	# 阻塞时跳过：不改写旧档。
	var before_text := FileAccess.get_file_as_string(path)
	session._game.state.pending = {"advance": ["land-39"], "hex": "19.28",
		"advanceRequired": true}
	var blocked: Dictionary = session.auto_save()
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "save_blocked"
		and FileAccess.get_file_as_string(path) == before_text,
		"自动存档 · 阻塞时跳过且旧档不变")
	session._game.state.phase = Phase.REACTION
	var boundary_blocked: Dictionary = session.autosave_if_boundary()
	expect.call(not bool(boundary_blocked.ok) and str(boundary_blocked.skipped) == "blocked"
		and FileAccess.get_file_as_string(path) == before_text,
		"自动存档 · 阻塞边界切换跳过且旧档不变")
	session._game.state.pending = {}
	# 旧档不可兼容时，后续自动保存不覆盖旧档（手动显式保存才可覆盖）。
	var doc := _read_doc(path)
	doc["version"] = 99
	_write_text(path, JSON.stringify(doc))
	var old_text := FileAccess.get_file_as_string(path)
	var stale: Dictionary = session.auto_save()
	expect.call(not stale.ok and str(stale.get("errorCode", "")) == "save_protected"
		and FileAccess.get_file_as_string(path) == old_text,
		"自动存档 · 旧档不可兼容时自动保存跳过不覆盖")
	var repair_session: RefCounted = MatchSession.open(1977, "00-vitebsk", {}, path).value
	var dispatch_step: Dictionary = repair_session.dispatch({"kind": "command",
		"action": {"type": "advance"}})
	expect.call(dispatch_step.ok, "自动存档 · 旧档保护不阻塞对局推进")
	expect.call(FileAccess.get_file_as_string(path) == old_text,
		"自动存档 · 边界切换后的自动保存也不覆盖旧档")
	var manual: Dictionary = repair_session.save_slot()
	expect.call(manual.ok and FileAccess.get_file_as_string(path) != old_text,
		"自动存档 · 玩家显式保存可覆盖旧档")

	# 阻塞边界切换的存档对照：事件顺序不变（使用全新同种子会话成对推进）。
	var pair_a: RefCounted = MatchSession.open(1977, "00-vitebsk", {}, _temp_slot("pair-a")).value
	var pair_b: RefCounted = MatchSession.open(1977, "00-vitebsk", {}, _temp_slot("pair-b")).value
	var one: Dictionary = pair_a.dispatch({"kind": "command", "action": {"type": "advance"}})
	var two: Dictionary = pair_b.dispatch({"kind": "command", "action": {"type": "advance"}})
	expect.call(one.ok and two.ok and _json(pair_a.state()) == _json(pair_b.state()),
		"自动存档 · 跳过一次自动保存不影响后续命令与盘面")


static func _rejections(expect: Callable, compare: Callable) -> void:
	var path := _temp_slot("reject")
	var opened := MatchSession.open(1977, "00-vitebsk", {}, path)
	if not opened.ok:
		expect.call(false, "存读档拒绝 · 开局可用")
		return
	var session: RefCounted = opened.value
	expect.call(session.dispatch({"kind": "command", "action": {"type": "advance"}}).ok,
		"存读档拒绝 · 先推进一阶段以便产生回执")
	expect.call(session.save_slot().ok, "存读档拒绝 · 先存一份合法档")
	var original := FileAccess.get_file_as_string(path)
	var original_state := _json(session.state())
	var original_doc := _read_doc(path)

	# 1) 损坏 JSON
	_write_text(path, "{ not json")
	var corrupt: Dictionary = session.slot_summary()
	expect.call(not bool(corrupt.usable) and bool(corrupt.exists)
		and str(corrupt.error.kind) == "notJson"
		and str(corrupt.errorCode) == "save_parse"
		and str(corrupt.error.label) == "文件不是 JSON",
		"存读档拒绝 · 损坏 JSON 识别为不可读槽")
	var bad_load: Dictionary = session.load_slot()
	expect.call(not bad_load.ok and str(bad_load.get("errorCode", "")) == "save_parse"
		and str(session.last_save_error().get("kind", "")) == "notJson",
		"存读档拒绝 · 损坏 JSON 拒绝恢复并留痕")
	expect.call(_json(session.state()) == original_state
		and FileAccess.get_file_as_string(path) == "{ not json",
		"存读档拒绝 · 损坏档拒读不动当前盘面与原文件")

	# 2) 空文件
	_write_text(path, "")
	var empty_load: Dictionary = session.load_slot()
	expect.call(not empty_load.ok and str(empty_load.get("errorCode", "")) == "save_parse",
		"存读档拒绝 · 空文件拒绝恢复")
	expect.call(_json(session.state()) == original_state, "存读档拒绝 · 空文件拒读不动盘面")

	# 3) 版本不符（存档格式层）
	var bad_version := original_doc.duplicate(true)
	bad_version["version"] = MatchSave.VERSION + 1
	_write_text(path, JSON.stringify(bad_version))
	var version_summary: Dictionary = session.slot_summary()
	expect.call(not bool(version_summary.usable)
		and str(version_summary.error.kind) == "versionMismatch"
		and str(version_summary.error.layer) == "存档格式"
		and int(version_summary.error.expected) == MatchSave.VERSION
		and int(version_summary.error.actual) == MatchSave.VERSION + 1
		and str(version_summary.errorCode) == "save_version",
		"存读档拒绝 · 版本不符归类到存档格式层并带期望/实际")
	var version_text := FileAccess.get_file_as_string(path)
	var refused_version: Dictionary = session.load_slot()
	expect.call(not refused_version.ok and str(refused_version.get("errorCode", "")) == "save_version"
		and str(session.last_save_error().get("label", "")) == "版本不匹配"
		and _json(session.state()) == original_state
		and FileAccess.get_file_as_string(path) == version_text,
		"存读档拒绝 · 版本不符拒绝恢复且保留原档")

	# 4) 数据指纹不符（数据契约层）
	var bad_fp := original_doc.duplicate(true)
	bad_fp["dataFingerprint"] = "sha256:0000000000000000000000000000000000000000000000000000000000000000"
	_write_text(path, JSON.stringify(bad_fp))
	var fp_summary: Dictionary = session.slot_summary()
	expect.call(not bool(fp_summary.usable)
		and str(fp_summary.error.kind) == "versionMismatch"
		and str(fp_summary.error.layer) == "数据契约"
		and str(fp_summary.errorCode) == "save_fingerprint",
		"存读档拒绝 · 数据指纹不符归类到数据契约层")
	var refused_fp: Dictionary = session.load_slot()
	expect.call(not refused_fp.ok and str(refused_fp.get("errorCode", "")) == "save_fingerprint"
		and _json(session.state()) == original_state,
		"存读档拒绝 · 数据指纹不符拒绝恢复")

	# 5) 剧本不在库内
	var bad_scenario := original_doc.duplicate(true)
	bad_scenario["scenarioId"] = "99-absent-scenario"
	bad_scenario["meta"]["scenarioId"] = "99-absent-scenario"
	_write_text(path, JSON.stringify(bad_scenario))
	var scenario_summary: Dictionary = session.slot_summary()
	expect.call(not bool(scenario_summary.usable)
		and str(scenario_summary.error.kind) == "scenarioUnknown"
		and str(scenario_summary.errorCode) == "save_scenario",
		"存读档拒绝 · 未知剧本归类为剧本不在库内")
	var refused_scenario: Dictionary = session.load_slot()
	expect.call(not refused_scenario.ok
		and str(refused_scenario.get("errorCode", "")) == "save_scenario"
		and _json(session.state()) == original_state,
		"存读档拒绝 · 未知剧本拒绝恢复")

	# 6) 骰序不可复算
	var bad_rng := original_doc.duplicate(true)
	bad_rng["record"]["state"]["rng"]["state"] = int(bad_rng["record"]["state"]["rng"]["state"]) + 7
	_write_text(path, JSON.stringify(bad_rng))
	var rng_summary: Dictionary = session.slot_summary()
	expect.call(not bool(rng_summary.usable)
		and str(rng_summary.error.kind) == "rngNotReplayable"
		and str(rng_summary.errorCode) == "save_rng",
		"存读档拒绝 · 坏骰序归类为掷骰不可复算")
	var refused_rng: Dictionary = session.load_slot()
	expect.call(not refused_rng.ok and str(refused_rng.get("errorCode", "")) == "save_rng"
		and _json(session.state()) == original_state,
		"存读档拒绝 · 坏骰序拒绝恢复")

	# 7) 算子格号不在本机地图
	var bad_hex := original_doc.duplicate(true)
	var first_unit := str((bad_hex["record"]["state"]["units"] as Dictionary).keys()[0])
	bad_hex["record"]["state"]["units"][first_unit]["hex"] = "zz99.99"
	_write_text(path, JSON.stringify(bad_hex))
	var hex_load: Dictionary = session.load_slot()
	expect.call(not hex_load.ok and str(hex_load.get("errorCode", "")) == "save_board"
		and str(session.last_save_error().get("kind", "")) == "corrupt"
		and _json(session.state()) == original_state,
		"存读档拒绝 · 图外算子格号拒绝恢复")

	# 8) 回执缺条与元数据不一致
	var bad_record := original_doc.duplicate(true)
	(bad_record["record"]["receipts"] as Array).pop_back()
	_write_text(path, JSON.stringify(bad_record))
	var record_load: Dictionary = session.load_slot()
	expect.call(not record_load.ok and str(record_load.get("errorCode", "")) == "save_corrupt",
		"存读档拒绝 · 回执与修订不符视为损坏")
	var bad_meta := original_doc.duplicate(true)
	bad_meta["meta"]["turn"] = int(bad_meta["meta"]["turn"]) + 1
	_write_text(path, JSON.stringify(bad_meta))
	var meta_load: Dictionary = session.load_slot()
	expect.call(not meta_load.ok and str(meta_load.get("errorCode", "")) == "save_state"
		and _json(session.state()) == original_state,
		"存读档拒绝 · 元数据与盘面不一致拒绝恢复")

	# 拒绝后仍可显式清空并重新保存。
	var cleared: Dictionary = session.clear_slot()
	expect.call(cleared.ok and not FileAccess.file_exists(path)
		and _json(session.state()) == original_state,
		"存读档拒绝 · 清空损坏槽不改盘面")
	_write_text(path, original)
	expect.call(session.load_slot().ok, "存读档拒绝 · 恢复合法档成功")
	compare.call(_json(session.state()), original_state, "存读档拒绝 · 合法档恢复后盘面一致")

	# 无存储能力的宿主：所有入口拒且无槽。
	var offline := MatchSession.open(1977, "00-vitebsk", {})
	expect.call(offline.ok and not offline.value.has_save_storage(),
		"存读档拒绝 · 空路径宿主无存储能力")
	if offline.ok:
		var no_store: RefCounted = offline.value
		expect.call(not no_store.save_status().canSave
			and str(no_store.save_status().reason) == "storageUnavailable",
			"存读档拒绝 · 无存储能力标注不可保存")
		expect.call(str(no_store.save_slot().get("errorCode", "")) == "storageUnavailable"
			and str(no_store.load_slot().get("errorCode", "")) == "storageUnavailable"
			and str(no_store.clear_slot().get("errorCode", "")) == "storageUnavailable",
			"存读档拒绝 · 无存储能力保存/读档/清空均拒")
		var offline_slot: Dictionary = no_store.slot_summary()
		expect.call(not bool(offline_slot.exists) and not bool(offline_slot.usable)
			and str(offline_slot.error.kind) == "storageUnavailable",
			"存读档拒绝 · 无存储能力槽摘要给出不可用原因")


static func _table_integration(expect: Callable, compare: Callable) -> void:
	var path := _temp_slot("table")
	var game: RefCounted = Match.start(1977, "00-vitebsk").value
	game.clear_caches()
	var session: RefCounted = MatchSession.from_match(game, path)
	var bind := _table(game, session)
	var table: Control = bind.table
	var gear: Array = table._gear_items()
	var gear_actions: Array = gear.map(func(item: Dictionary) -> String: return str(item.action))
	expect.call(gear_actions == ["view-settings", "tables", "save-load", "exit"]
		or (gear_actions.has("save-load") and gear_actions.has("exit")
			and gear_actions.find("save-load") < gear_actions.find("exit")),
		"存读档接入 · 有存储时齿轮菜单提供存读档入口")
	var gear_labels: Array = gear.map(func(item: Dictionary) -> String: return str(item.label))
	expect.call(gear_labels.has("存读档"), "存读档接入 · 菜单文案为存读档")
	var offline_table := Table.new()
	offline_table._session = MatchSession.from_match(game)
	var offline_actions: Array = offline_table._gear_items().map(
		func(item: Dictionary) -> String: return str(item.action))
	expect.call(not offline_actions.has("save-load"),
		"存读档接入 · 无存储能力主机不显示空入口")
	offline_table.free()
	table._open_save_window()
	expect.call(table._save_window_open() and not table._save_state.is_empty(),
		"存读档接入 · 齿轮入口打开共享存读档窗")
	var opened_info: Dictionary = SaveUI.summary(table._save_state)
	expect.call(bool(opened_info.canSave) and not bool(opened_info.slotExists)
		and (opened_info.actions as Array).size() == 1
		and str(opened_info.actions[0].id) == "save",
		"存读档接入 · 空槽时可保存、无读档/清空动作")
	expect.call(table._save_window.get_children().size() > 0,
		"存读档接入 · 共享窗已渲染内容")
	table._save_action("save")
	expect.call(FileAccess.file_exists(path)
		and str(table._save_state.feedback.message) == "已保存到槽"
		and str(table._save_state.feedback.kind) == "success",
		"存读档接入 · 保存意图落盘并给出成功反馈")
	var saved_info: Dictionary = SaveUI.summary(table._save_state)
	expect.call(bool(saved_info.slotUsable) and bool(saved_info.canLoad)
		and bool(saved_info.canClear) and (saved_info.actions as Array).size() == 3,
		"存读档接入 · 保存后槽可用并展示保存/读档/清空")
	var saved_board := _json(table._game.state)
	var saved_phase := str(table._game.state.phase)
	# 结算未完成时界面不提供保存；旧档保持。
	table._game.state.pending = {"advance": ["land-39"], "hex": "19.28",
		"advanceRequired": true}
	var file_before_block := FileAccess.get_file_as_string(path)
	table._save_action("save")
	expect.call(str(table._save_state.feedback.kind) == "error"
		and str(table._save_state.feedback.message).contains("结算未完成")
		and FileAccess.get_file_as_string(path) == file_before_block,
		"存读档接入 · 结算未完保存被共享窗守卫拒绝且不改旧档")
	expect.call(not bool(SaveUI.summary(table._save_state).canSave)
		and not (SaveUI.summary(table._save_state).actions as Array).any(
			func(row: Dictionary) -> bool: return str(row.id) == "save"),
		"存读档接入 · 结算未完不显示保存按钮")
	table._game.state.pending = {}
	# 清空槽：文件删除、当前盘面不变。
	var board_before_clear := _json(table._game.state)
	table._save_action("clear")
	expect.call(not FileAccess.file_exists(path)
		and str(table._save_state.feedback.message).contains("当前对局未受影响")
		and _json(table._game.state) == board_before_clear,
		"存读档接入 · 清空槽删除文件且不改变盘面")
	# 重新保存，再扰动当前盘面，从槽读档恢复。
	table._save_action("save")
	expect.call(FileAccess.file_exists(path), "存读档接入 · 清空后可重新保存")
	table._game.state.phase = Phase.COMBAT
	table._game.state.turn = 9
	table._save_action("load")
	expect.call(not table._save_window_open(), "存读档接入 · 读档成功后关闭存读档窗")
	expect.call(table._game == table._session.game(), "存读档接入 · 读档后表格换成会话当前对局")
	compare.call(str(table._game.state.phase), saved_phase, "存读档接入 · 读档恢复阶段")
	expect.call(_json(table._game.state) == saved_board, "存读档接入 · 读档恢复盘面")
	expect.call(str(table._notice) == "已读档", "存读档接入 · 读档后给出反馈")
	# 读档后继续一步与未中断会话一致。
	var twin_game: RefCounted = Match.start(1977, "00-vitebsk").value
	twin_game.clear_caches()
	var twin_session: RefCounted = MatchSession.from_match(twin_game, path)
	twin_session.dispatch({"kind": "command", "action": {"type": "advance"}})
	var advanced_loaded: Dictionary = table._session.dispatch({"kind": "command",
		"action": {"type": "advance"}})
	expect.call(advanced_loaded.ok and _json(table._game.state) == _json(twin_game.state),
		"存读档接入 · 读档后继续一步与未中断会话一致")
	# 初设未确认：菜单入口存在但窗内不提供保存。
	var setup_game: RefCounted = Match.start(1977, "01-smolensk-campaign").value
	var setup_session: RefCounted = MatchSession.from_match(setup_game, _temp_slot("table-setup"))
	var setup_bind := _table(setup_game, setup_session)
	var setup_table: Control = setup_bind.table
	setup_table._open_save_window()
	var setup_info: Dictionary = SaveUI.summary(setup_table._save_state)
	expect.call(not bool(setup_info.canSave) and not bool(setup_info.sessionPresent)
		and (setup_info.actions as Array).is_empty()
		and str(setup_info.hint).contains("初设未确认"),
		"存读档接入 · 初设未确认不提供非法保存")
	setup_table._save_action("save")
	expect.call(str(setup_table._save_state.feedback.kind) == "error"
		and not FileAccess.file_exists(setup_session.save_path()),
		"存读档接入 · 初设未确认保存意图被拒且不落盘")
	setup_table._close_save_window()
	expect.call(not setup_table._save_window_open(), "存读档接入 · 关闭存读档窗")
	setup_table.free()
	# 损坏槽：界面展示原因、隐藏读档、仍可清空；读档被拒不切盘面。
	_write_text(path, "{ broken")
	table._open_save_window()
	var broken_info: Dictionary = SaveUI.summary(table._save_state)
	expect.call(not bool(broken_info.slotUsable) and str(broken_info.error.kind) == "notJson"
		and not bool(broken_info.canLoad) and bool(broken_info.canClear),
		"存读档接入 · 损坏槽展示原因并隐藏读档")
	var board_before_broken := _json(table._game.state)
	table._save_action("load")
	expect.call(str(table._save_state.feedback.kind) == "error"
		and table._save_window_open()
		and _json(table._game.state) == board_before_broken,
		"存读档接入 · 损坏槽读档被拒不改变当前盘面")
	table._save_action("clear")
	expect.call(not FileAccess.file_exists(path)
		and _json(table._game.state) == board_before_broken,
		"存读档接入 · 损坏槽可清空且不改盘面")
	table._close_save_window()
	table.free()


static func _source_guards(expect: Callable) -> void:
	var table := FileAccess.get_file_as_string("res://works/smolensk/view/table.gd")
	var session_src := FileAccess.get_file_as_string("res://scripts/session/match_session.gd")
	var store := FileAccess.get_file_as_string("res://scripts/session/match_save.gd")
	var shared := FileAccess.get_file_as_string("res://scripts/view/series_ui/series_save_ui.gd")
	expect.call(table.contains("SaveUI.create") and table.contains("SaveUI.render_window")
		and table.contains("SaveUI.request") and table.contains("_open_save_window")
		and table.contains("_apply_loaded_session"),
		"接入守卫 · 斯摩棱斯克接入共享存读档窗与加载恢复")
	expect.call(table.contains("func _gear_items") and table.contains('"action": "save-load"')
		and table.contains("has_save_storage"),
		"接入守卫 · 齿轮菜单按存储能力显示存读档入口")
	expect.call(table.contains("DEFAULT_SAVE_PATH") and table.contains("_build_save_layer"),
		"接入守卫 · 对局启用本地单槽并挂载存读档层")
	expect.call(session_src.contains("func save_slot") and session_src.contains("func load_slot")
		and session_src.contains("func clear_slot") and session_src.contains("func auto_save")
		and session_src.contains("func autosave_if_boundary") and session_src.contains("func slot_summary"),
		"接入守卫 · 会话层提供单槽保存/读取/清空/自动保存/摘要")
	expect.call(session_src.contains("func save_block_reason") and session_src.contains("初设未确认")
		and session_src.contains("结算未完成"),
		"接入守卫 · 初设未确认与结算未完阻塞保存")
	expect.call(store.contains("func write_slot") and store.contains("func read_slot")
		and store.contains("func validate_envelope") and store.contains("func _apply_state_floats"),
		"接入守卫 · 会话层校验信封/版本/原子写盘并保留数值类型")
	expect.call(session_src.contains("func _validate_saved_state")
		and session_src.contains("Rng.verify_rng_state"),
		"接入守卫 · 恢复前校验盘面/骰序/格号")
	expect.call(shared.contains("static func request") and shared.contains("static func render_window")
		and shared.contains("static func summary"),
		"接入守卫 · 共享窗只读摘要并经宿主回调发保存/读取/清空意图")
	expect.call(not shared.contains("res://works/") and not shared.contains("scripts/session")
		and not shared.contains("FileAccess") and not shared.contains("DirAccess"),
		"接入守卫 · 共享窗不引用作品/会话、不直接读写文件")
