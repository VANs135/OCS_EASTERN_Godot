extends RefCounted

## L1 通规动作：§8.0/§8.1 突袭（Overrun）。只读 context 返回 patch。
## 资格全部走 `series/overrun.gd`；战斗结算复用 `combat_actions.gd` 的 overrun 模式：
## 移动阶段宣布、从同一出发格邻接目标、进格成本 ≤3 MP、攻方每枚支付 3 MP、
## 使用奇袭表 overrun 行，战后强制推进进目标格。

const Result := preload("res://scripts/core/result.gd")
const CombatActions := preload("res://scripts/rules/series/actions/combat_actions.gd")
const Overrun := preload("res://scripts/rules/series/overrun.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")


static func _code(context: Dictionary, key: String) -> String:
	var cb: Variant = context.get("actionErrorCode", null)
	if cb is Callable and (cb as Callable).is_valid():
		return str((cb as Callable).call(key))
	return "series:" + key


## 只读资格查询：目标格中的敌方战斗单位与可发起突袭的同格攻方堆叠。
static func options(context: Dictionary, target: String) -> Dictionary:
	var state := Support.state_of(context)
	var actor := ""
	var raw_actor: Variant = context.get("actor", null)
	if raw_actor is Callable and (raw_actor as Callable).is_valid():
		actor = str((raw_actor as Callable).call())
	elif raw_actor != null:
		actor = str(raw_actor)
	if actor == "":
		actor = str(state.get("actor", state.get("phasing", "")))
	var phase := str(state.get("phase", ""))
	if actor == "":
		actor = str(state.get("phasing", ""))
	if phase not in [PhaseOrder.MOVEMENT, PhaseOrder.REACTION, PhaseOrder.EXPLOITATION]:
		return Result.failure(_code(context, "overrun-phase"), "突袭只在移动、反应或进击阶段进行")
	var weather: Dictionary = state.get("weather", {}) if state.get("weather", {}) is Dictionary else {}
	if Overrun.weather_refusal(str(weather.get("ground", ""))) != "":
		return Result.failure(_code(context, "overrun-weather"), "解冻天气禁止突袭")
	var origins_raw: Variant = context.get("phaseStartOrigins", state.get("phaseStartOrigins", {}))
	var origins: Dictionary = origins_raw if origins_raw is Dictionary else {}
	var defenders: Array = []
	for unit: Dictionary in Support.units_at(state, target):
		if str(unit.get("side", "")) != actor and unit.get("combat", false):
			defenders.append(unit)
	if defenders.is_empty():
		return Result.failure(_code(context, "overrun-target"), "目标格须有敌方战斗单位")
	var groups := {}
	var stack_starts := {}
	var units: Dictionary = state.get("units", {})
	var raw_forbid: Variant = context.get("overrunRefusal", null)
	var forbid_cb: Callable = raw_forbid if raw_forbid is Callable else Callable()
	for raw_id: Variant in units:
		var unit: Variant = units[raw_id]
		if not (unit is Dictionary):
			continue
		var row: Dictionary = unit
		var id := str(row.get("id", raw_id))
		var origin := str(row.get("hex", ""))
		if str(row.get("side", "")) != actor or origin == "" \
				or not Support.neighbors_of(context, target).has(origin):
			continue
		if Overrun.attacker_refusal(row, actor) != "" or Overrun.disorganized_refusal(row) != "" \
				or Overrun.mode_refusal(row) != "" or Overrun.reserve_refusal(row) != "" \
				or Overrun.fuel_refusal(row) != "":
			continue
		if forbid_cb.is_valid() and bool(forbid_cb.call(row, target)):
			continue
		if phase == PhaseOrder.REACTION and Overrun.reaction_refusal(row) != "":
			continue
		if phase == PhaseOrder.EXPLOITATION and Overrun.exploitation_refusal(row) != "":
			continue
		if Overrun.origins_missing(origins, id):
			continue
		var start_origin := str(origins.get(id, ""))
		if start_origin != origin and not context.get("mobileOverrun", false):
			continue
		if stack_starts.has(origin) and str(stack_starts[origin]) != start_origin:
			continue
		var step: Variant = Support.move_cost(context, origin, target, str(row.get("mobility", "")))
		if Overrun.entry_refusal(step) != "":
			continue
		if Overrun.remaining_refusal(Support.remaining_mp(state, row), Overrun.cost_mp()):
			continue
		if not groups.has(origin):
			groups[origin] = []
			stack_starts[origin] = start_origin
		var group_rows: Array = groups[origin]
		if not group_rows.is_empty():
			var first_id := str((group_rows[0] as Dictionary).get("id", ""))
			if Overrun.stack_start_refusal(origins, id, first_id) != "":
				continue
		group_rows.append(row)
	return Result.success({"target": target, "defenders": defenders, "byOrigin": groups,
		"costMp": Overrun.cost_mp()})


static func declare(context: Dictionary, ids: Array, target: String) -> Dictionary:
	return CombatActions.declare(context, ids, target, true)


static func roll(context: Dictionary, ids: Array, target: String, attack_sp: String, defense_sp: String,
		attacker_lead: String, defender_lead: String,
		attack_payments: Array = [], attack_internal: Array = [],
		defense_payments: Array = [], defense_internal: Array = [],
		defender_terrain: String = "", attacker_terrains: Dictionary = {}) -> Dictionary:
	return CombatActions.roll(context, ids, target, attack_sp, defense_sp, attacker_lead, defender_lead,
		attack_payments, attack_internal, defense_payments, defense_internal, true,
		defender_terrain, attacker_terrains)
