extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")
const OverrunActions := preload("res://scripts/rules/series/actions/overrun_actions.gd")
const StackMovement := preload("res://works/smolensk/runtime/stack_movement.gd")
const BreakoutActions := preload("res://scripts/rules/series/actions/breakout_actions.gd")


static func declare(game: RefCounted, ids: Array, hex: String) -> Dictionary:
	return CombatActions.declare(game._action_context(), ids, hex)


static func choose_terrain(game: RefCounted, ids: Array, hex: String, defense_supplied: bool,
		defender_terrain: String, attacker_terrains: Dictionary = {}) -> Dictionary:
	return CombatActions.choose_terrain(game._action_context(), ids, hex, defense_supplied,
		defender_terrain, attacker_terrains)


static func overrun_options(game: RefCounted, target: String) -> Dictionary:
	return OverrunActions.options(game._action_context(), target)


static func overrun_declare(game: RefCounted, ids: Array, target: String) -> Dictionary:
	return OverrunActions.declare(game._action_context(), ids, target)


static func overrun_roll(game: RefCounted, ids: Array, target: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = [],
		defender_terrain: String = "", attacker_terrains: Dictionary = {}) -> Dictionary:
	var planned := OverrunActions.roll(game._action_context(), ids, target, attack_sp, defense_sp,
		attacker_lead, defender_lead, attack_payments, attack_internal, defense_payments, defense_internal,
		defender_terrain, attacker_terrains)
	if not planned.ok:
		return planned
	var origin: String = game.state.units[ids[0]].hex
	for id: String in StackMovement.active(game):
		if not ids.has(id) and not game.is_transport_point(game.state.units[id]):
			game.state.stopped[id] = true
	game.state["overrunOrigin"] = origin
	game.state["moving"] = ids.duplicate()
	game._apply_action_patch(planned.value.patch)
	if game.state.phase == "movement" and game.actor() == "axis":
		game.state["axisUnitMoved"] = true
	game._sync_breakdown_window()
	return Result.success(game.state.pending)


static func breakout_eligibility(game: RefCounted, unit_id: String) -> Dictionary:
	return BreakoutActions.eligibility(game._action_context(), unit_id)


static func breakout(game: RefCounted, unit_id: String) -> Dictionary:
	var planned := BreakoutActions.plan(game._action_context(), unit_id)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success({"success": planned.value.success, "roll": planned.value.roll,
		"returnTurn": planned.value.returnTurn})


static func candidate(game: RefCounted, id: String, target: String) -> bool:
	return CombatActions.candidate(game._action_context(), id, target)


## 战斗面板宣布步的只读预览：不消耗补给、不掷骰，仅按当前参战与守方补给选择给出地形列和战力。
static func preview(game: RefCounted, ids: Array, hex: String, defense_supplied: bool) -> Dictionary:
	return CombatActions.preview(game._action_context(), ids, hex, defense_supplied)


static func roll(game: RefCounted, ids: Array, hex: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = [],
		defender_terrain := "", attacker_terrains: Dictionary = {}) -> Dictionary:
	var planned := CombatActions.roll(game._action_context(), ids, hex, attack_sp, defense_sp,
		attacker_lead, defender_lead, attack_payments, attack_internal, defense_payments, defense_internal,
		false, defender_terrain, attacker_terrains)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	game._sync_breakdown_window()
	return Result.success(game.state.pending)


## 结果窗提供吃损或按余下选项撤退。连队的第一步由行动值单位承担。
static func settle(game: RefCounted, attacking_losses: int, defending_losses: int,
		choose_retreat := false) -> Dictionary:
	var before_hexes := {}
	for id: String in game.state.units:
		var unit: Dictionary = game.state.units[id]
		before_hexes[id] = str(unit.get("hex", ""))
	var planned := CombatActions.settle(game._action_context(), attacking_losses, defending_losses,
		choose_retreat)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	_destroy_construction_entries(game, planned.value)
	_destroy_construction_changed(game, before_hexes)
	game._sync_breakdown_window()
	return _resume_overrun(game)


## 9.12 整方撤退预演（只读）：当前待撤方每个单位的起点、合法落点与逐落点后果。
static func retreat_plan(game: RefCounted) -> Dictionary:
	return CombatActions.retreat_plan(game._action_context())


## 9.12e 额外损失预演：按当前暂选路径给出触发堆叠与可承受的撤退中 DG 单位（只读）。
static func retreat_extra_loss(game: RefCounted, paths: Dictionary, tagalongs: Array = []) -> Dictionary:
	return CombatActions.retreat_extra_loss(game._action_context(), paths, tagalongs)


## 9.12 按方提交撤退：整方（含 9.12d 跟随者与 9.12e 承受者选择）先一次校验再落盘；
## 任一未选齐、候选失效或触发堆叠未选承受者整方不生效。
static func retreat_paths(game: RefCounted, paths: Dictionary, tagalongs: Array = [],
		extra_loss_takers: Dictionary = {}) -> Dictionary:
	var planned := CombatActions.retreat_commit(game._action_context(), paths, tagalongs, extra_loss_takers)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	_destroy_construction_entries(game, planned.value)
	game._sync_breakdown_window()
	return _resume_overrun(game)


static func choose_retreat_path(game: RefCounted, path: Array) -> Dictionary:
	var planned := CombatActions.choose_retreat_path(game._action_context(), path)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	_destroy_construction_entries(game, planned.value)
	game._sync_breakdown_window()
	return _resume_overrun(game)


## 8.0 / 8.1f：撤退结束移动，守方让出目标后参突者全部免费推进。
static func _resume_overrun(game: RefCounted) -> Dictionary:
	if not game.state.has("overrunOrigin") or game.state.pending.has("routes"):
		return Result.success(true)
	var origin: String = game.state.overrunOrigin
	var survivors: Array = []
	for id: String in StackMovement.active(game):
		var unit: Dictionary = game.state.units.get(id, {})
		if unit.is_empty():
			continue
		if unit.hex != origin:
			game.state.stopped[id] = true
		else:
			survivors.append(id)
	if game.state.pending.has("advance"):
		var advanced := advance_after_combat(game, game.state.pending.advance.duplicate())
		if not advanced.ok:
			return advanced
	game.state.erase("overrunOrigin")
	StackMovement.update(game, survivors)
	return Result.success(true)


static func _destroy_construction_entries(game: RefCounted, planned: Dictionary) -> void:
	var events: Variant = planned.get("entryEvents", [])
	if not events is Array:
		return
	for raw_event: Variant in events:
		if not raw_event is Dictionary:
			continue
		var event: Dictionary = raw_event
		var hex := str(event.get("hex", ""))
		if hex == "":
			continue
		game.destroy_construction_on_entry(event, hex)


static func _destroy_construction_changed(game: RefCounted, before_hexes: Dictionary) -> void:
	for id: String in game.state.units:
		var unit: Dictionary = game.state.units[id]
		var now := str(unit.get("hex", ""))
		if now != "" and now != str(before_hexes.get(id, "")):
			game.destroy_construction_on_entry(unit, now)


static func advance_after_combat(game: RefCounted, ids: Array) -> Dictionary:
	var planned := CombatActions.advance_after_combat(game._action_context(), ids)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	for id: String in ids:
		var unit: Dictionary = game.state.units.get(id, {})
		if not unit.is_empty():
			game.destroy_construction_on_entry(unit, str(unit.get("hex", "")))
	game._sync_breakdown_window()
	return Result.success(true)
