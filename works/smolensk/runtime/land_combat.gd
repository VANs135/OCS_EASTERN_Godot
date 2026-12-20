extends RefCounted

const Result := preload("res://scripts/core/result.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")


static func declare(game: RefCounted, ids: Array, hex: String) -> Dictionary:
	return CombatActions.declare(game._action_context(), ids, hex)


static func candidate(game: RefCounted, id: String, target: String) -> bool:
	return CombatActions.candidate(game._action_context(), id, target)


## 战斗面板宣布步的只读预览：不消耗补给、不掷骰，仅按当前参战与守方补给选择给出地形列和战力。
static func preview(game: RefCounted, ids: Array, hex: String, defense_supplied: bool) -> Dictionary:
	return CombatActions.preview(game._action_context(), ids, hex, defense_supplied)


static func roll(game: RefCounted, ids: Array, hex: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = []) -> Dictionary:
	var planned := CombatActions.roll(game._action_context(), ids, hex, attack_sp, defense_sp,
		attacker_lead, defender_lead, attack_payments, attack_internal, defense_payments, defense_internal)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success(game.state.pending)


## 结果窗提供吃损或按余下选项撤退。连队的第一步由行动值单位承担。
static func settle(game: RefCounted, attacking_losses: int, defending_losses: int,
		choose_retreat := false) -> Dictionary:
	var planned := CombatActions.settle(game._action_context(), attacking_losses, defending_losses,
		choose_retreat)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success(true)


static func choose_retreat_path(game: RefCounted, path: Array) -> Dictionary:
	var planned := CombatActions.choose_retreat_path(game._action_context(), path)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success(true)


static func advance_after_combat(game: RefCounted, ids: Array) -> Dictionary:
	var planned := CombatActions.advance_after_combat(game._action_context(), ids)
	if not planned.ok:
		return planned
	game._apply_action_patch(planned.value.patch)
	return Result.success(true)
