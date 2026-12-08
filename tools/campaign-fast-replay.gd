extends SceneTree

## 长剧本专用快速回放：复用阶段审计的动作策略，但每次启动生成唯一命令 ID，
## 并按固定步数落检查点；进程被外部终止后可从同一 slot 继续。
##
## Godot --headless --path . --script res://tools/campaign-fast-replay.gd -- \
##   <bundle> <scenario> <步数上限> <停在第几回合> <slot> [回合快照目录] [检查点间隔]
##
## 与 `campaign-flow-audit.gd` 的差别只在提交层：
## - 命令 ID 带本次运行的 tag，避免续跑时与旧回执重号而被当成重复命令；
## - 默认每 25 步写一次 slot，长跑被 120 秒工具上限截断时损失很小；
## - 可选按回合落 `turn_NNN.bin` 快照，供按回合抽样复核。
##
## 注意：动作策略仍由 `campaign-flow-audit.gd` 提供；该策略当前按 01–06 的
## Army HQ 口径编属，07 的坦克/近卫集团军扩展口径尚未接进审计，07 长跑前需先补。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignFrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const Audit := preload("res://tools/campaign-flow-audit.gd")
const SEED := 20261201.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 5:
		print("RESULT status=args")
		quit(2)
		return
	var bundle_path := str(args[0])
	var scenario := str(args[1])
	var max_steps := int(str(args[2]))
	var stop_turn := int(str(args[3]))
	var slot_path := str(args[4])
	var snapshot_dir := str(args[5]) if args.size() > 5 else ""
	var checkpoint_every := int(str(args[6])) if args.size() > 6 else 25
	if checkpoint_every < 1:
		checkpoint_every = 1
	var bundle := ScorpionData.read_for(bundle_path, scenario)
	if not bundle.ok:
		print("RESULT status=bundle-fail err=", bundle.get("errorMessage", ""))
		quit(1)
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = {}
	if slot_path != "" and slot_path != "--" and FileAccess.file_exists(slot_path):
		record = bytes_to_var(FileAccess.get_file_as_bytes(slot_path))
		if not record is Dictionary or not (record as Dictionary).has("state"):
			print("RESULT status=slot-fail path=", slot_path)
			quit(1)
			return
		print("RESUME from ", slot_path, " turn=", int((record.state as Dictionary).get("turn", 1)),
			" phase=", str(((record.state as Dictionary).get("cursor", {}) as Dictionary).get("phase", "")))
	else:
		var created := Campaign.create_record(Audit._facts(data), SEED, data)
		if not created.ok:
			print("RESULT status=create-fail err=", created.get("errorMessage", ""))
			quit(1)
			return
		record = created.value
	if snapshot_dir != "":
		DirAccess.make_dir_recursive_absolute(snapshot_dir)
	var run_tag := "%d-%d" % [int(Time.get_unix_time_from_system()), Time.get_ticks_usec()]
	var steps := 0
	var status := "max-steps"
	var last_turn := int(record.state.get("turn", 1))
	var clock := Time.get_ticks_msec()
	var trace := OS.has_environment("TTW_FLOW_TRACE")
	while steps < max_steps:
		var state: Dictionary = record.state
		var cursor: Dictionary = state.get("cursor", {})
		var phase := str(cursor.get("phase", ""))
		if phase == "ended":
			status = "ended"
			break
		if stop_turn > 0 and int(state.get("turn", 1)) > stop_turn:
			status = "turn-limit"
			break
		var actor := Audit._actor(state, data)
		if trace:
			print("BEFORE step=", steps, " turn=", int(state.get("turn", 1)),
				" phase=", phase, " phasing=", str(cursor.get("phasing", "")),
				" actor=", actor, " rev=", int(record.revision))
		var action := {}
		# 07 的 3.3b 边界必须由玩家在苏军增援阶段先划；快速回放用 07 用例的
		# A28.1–A43.35 测试线，保证 4/8 个 Army HQ 且不切开 16 个多单位编成。
		if scenario == "07-hubes-pocket" and phase == "reinforcement" \
				and str(cursor.get("phasing", "")) == "soviet" \
				and not CampaignFrontBoundary.configured(state):
			action = {"type": "set-campaign-front-boundaries",
				"boundaries": [{"fronts": [1, 2], "a": "A28.1", "b": "A43.35"}]}
		else:
			action = Audit._action(state, data, actor)
		if trace:
			print("ACTION step=", steps, " type=", str(action.get("type", "")))
		if action.is_empty():
			status = "stuck"
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps,
				" turn=", int(state.get("turn", 1)), " phase=", phase,
				" phasing=", str(cursor.get("phasing", "")), " actor=", actor)
			break
		var settled := Campaign.submit(record, actor, {
			"id": "fast:%s:%d" % [run_tag, steps],
			"expectedRevision": int(record.revision), "action": action}, data)
		if trace:
			print("AFTER step=", steps, " ok=", bool(settled.ok),
				" rev=", int((settled.value.record as Dictionary).get("revision", -1)) if settled.ok else -1)
		if not settled.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps,
				" turn=", int(state.get("turn", 1)), " phase=", phase, " actor=", actor,
				" type=", str(action.get("type", "")), " err=", settled.get("errorMessage", ""),
				" code=", str(settled.get("errorCode", "")))
			break
		record = settled.value.record
		steps += 1
		var turn := int(record.state.get("turn", 1))
		if turn != last_turn:
			last_turn = turn
			if snapshot_dir != "":
				var sample_path := snapshot_dir.path_join("turn_%03d.bin" % turn)
				_write_slot(record, sample_path)
				print("SAMPLE turn=", turn,
					" date=", str((record.state.get("when", {}) as Dictionary).get("date", "")),
					" phase=", str((record.state.get("cursor", {}) as Dictionary).get("phase", "")),
					" steps=", steps, " path=", sample_path)
		if steps % checkpoint_every == 0:
			_write_slot(record, slot_path)
		if steps % 50 == 0:
			print("PROGRESS steps=", steps, " turn=", turn,
				" phase=", str((record.state.get("cursor", {}) as Dictionary).get("phase", "")),
				" sec=", "%.1f" % (float(Time.get_ticks_msec() - clock) / 1000.0))
	var final_state: Dictionary = record.state
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", int(final_state.get("turn", 1)),
		" date=", str((final_state.get("when", {}) as Dictionary).get("date", "")),
		" phase=", str((final_state.get("cursor", {}) as Dictionary).get("phase", "")))
	if slot_path != "" and slot_path != "--":
		_write_slot(record, slot_path)
		print("SLOT saved=", slot_path, " turn=", int(final_state.get("turn", 1)),
			" revision=", int(record.get("revision", 0)))
	quit(0 if status == "ended" or status == "turn-limit" else 1)


static func _write_slot(record: Dictionary, path: String) -> void:
	var handle := FileAccess.open(path, FileAccess.WRITE)
	if handle == null:
		print("SLOT fail path=", path)
		return
	handle.store_buffer(var_to_bytes(record))
	handle.close()
