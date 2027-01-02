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
const COMMANDS := ["advance", "setup-move", "setup-air-batch", "setup-flip", "setup-reserve", "flip", "reserve-release", "fuel", "move", "finish-move", "stop", "supply-choose", "supply-forage", "supply-recover", "supply-eat",
	"supply-assign-losses", "combat-roll", "combat-terrain", "combat-settle", "combat-retreat", "combat-retreat-paths", "combat-advance", "overrun-roll", "breakout", "breakout-return", "refit-base", "refit-air-box", "air-mission", "air-interception", "airdrop-plan", "airdrop-cancel", "airdrop-delay", "artillery-barrage", "barrage-allocate", "arrival-place", "arrival-remove", "variable-repl", "variable-supply", "special-repl", "special-pick", "special-return", "rebuild", "security-place", "security-remove", "panzer-dg", "dump-panzer", "mobilization-unlock", "mobilization-batch", "mobilization-submit", "transport-load", "transport-unload", "transport-merge", "transport-split", "extender-convert", "extender-split", "extender-collapse", "rail-transport", "rail-convert", "airbase-work", "hedgehog-work", "dump-blow", "consolidate", "breakdown-create", "breakdown-absorb", "construction-marker", "frontal-reserve"]

var _game: RefCounted
var _record: Dictionary
var _shown: Dictionary = {}
var _undo_states: Array = []
var _last_move: Dictionary = {}


static func open(seed: int, scenario_id := "", options := {}) -> Dictionary:
	var opened := Match.start(seed, scenario_id, options)
	if not opened.ok:
		return opened
	return Result.success(from_match(opened.value))


## 盘面和地图可从同一个 Match 读取详情和预览。修改只从 dispatch 进入。
static func from_match(game: RefCounted) -> RefCounted:
	var session: RefCounted = (load("res://scripts/session/match_session.gd") as GDScript).new()
	session._game = game
	session._record = CommandLog.create_record(game.state)
	session._game.state = session._record.state
	session._shown = session.project()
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
			if order.type in ["air-mission", "artillery-barrage", "air-interception", "rebuild"]:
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
	for id: String in state.units:
		var unit: Dictionary = state.units[id]
		units.append({"id": id, "name": str(unit.get("name", "")), "side": str(unit.get("side", "")),
			"definitionId": str(unit.get("definitionId", "")),
			"hex": str(unit.get("hex", "")), "kind": str(unit.get("kind", "")),
			"mode": str(unit.get("mode", "combat")), "steps": int(unit.get("steps", 0)),
			"allowance": float(unit.get("allowance", 0)), "spent": float(state.spent.get(id, 0)),
			"disorganized": bool(unit.get("disorganized", false)),
			"reserve": bool(unit.get("reserve", false)), "released": bool(unit.get("released", false)),
			"exploit": bool(unit.get("exploit", false))})
	return {
		"session": "smolensk", "scenarioId": str(_game.scenario.get("scenarioId", "")),
		"moving": state.get("moving", []).duplicate(), "stopped": state.get("stopped", {}).duplicate(),
		"revision": revision(), "phase": str(state.phase), "phasing": str(state.phasing),
		"actor": _game.actor(), "turn": int(state.get("turn", 1)), "date": str(_game.board.date),
		"outcome": str(state.outcome), "pending": state.pending.duplicate(true),
		"units": units, "dumps": state.dumps.duplicate(true),
		"supplyCaches": state.get("supplyCaches", {}).duplicate(true),
		"history": state.history.slice(maxi(0, state.history.size() - 20)),
		"commands": COMMANDS.duplicate(),
	}
