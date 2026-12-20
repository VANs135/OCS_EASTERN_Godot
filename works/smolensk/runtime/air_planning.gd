extends RefCounted

## Smolensk §§1.4a、1.5、2.2、3.2a。预览使用真实飞机算子和空军基地。
const Result := preload("res://scripts/core/result.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Aircraft := preload("res://scripts/rules/series/aircraft.gd")
const Missions := preload("res://scripts/rules/series/air_mission.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")

const CAPABILITY := {"barrage": "canBarrage", "hip-shoot": "canHipShoot", "fighter-sweep": "canInitiateAirCombat",
	"trainbusting": "canBarrage", "air-drop": "canAirDrop"}


static func plan(game: RefCounted, kind: String, plane_ids: Array, target: String) -> Dictionary:
	var segment := Missions.mission_segment(kind)
	var side: String = game.actor()
	var phase: String = game.state.phase
	if not Aircraft.mission_phase_ok(phase) or segment.is_empty() or kind in ["interception", "strafing"] \
			or not game.state.pending.is_empty():
		return Result.failure("smolensk:air-window", "当前不可宣布该类空军任务")
	if plane_ids.is_empty() or plane_ids.size() > Missions.mission_aircraft_limit() \
			or (kind in ["fighter-sweep", "hip-shoot"] and plane_ids.size() != 1):
		return Result.failure("smolensk:air-roster", "请选择符合任务数量限制的飞机")
	var details := {"side": side, "phase": phase, "kind": kind.replace("-", "_"),
		"airWeather": game.state.weather.get("air", "")}
	var veto := Compiled.veto(game.compiled, "airMission", details)
	if not veto.ok:
		return veto
	if veto.value != null:
		return Result.failure(veto.value.code, veto.value.message)
	# 专规 1.5 / 2.2 / 3.2a：苏军阶段与任务限制、受限飞行天气限制。
	var side_refusal: Variant = SovietRules.air_mission_refusal(details)
	if side_refusal != null:
		return Result.failure(side_refusal.code, side_refusal.message)
	if details.airWeather == "none" or not _target_allowed(game, side, kind, target):
		return Result.failure("smolensk:air-target", "当前飞行天气或任务对象不允许本次行动")
	var legs := {}
	for id: String in plane_ids:
		var unit: Dictionary = game.state.units.get(id, {})
		if unit.get("kind") != "aircraft" or unit.get("side") != side or unit.get("active") != true \
				or int(unit.get("steps", 0)) < 1 or legs.has(id):
			return Result.failure("smolensk:air-roster", "仅可选择不同的本方激活飞机")
		var definition: Dictionary = game.catalog.aircraft[unit.definitionId]
		var capability: String = CAPABILITY.get(kind, "")
		var heavy_cargo := kind in ["air-drop", "transport"]
		var capacity: Variant = definition.get("transportCapacity")
		if (not capability.is_empty() and definition.airAbilities.get(capability) != true) \
				or (heavy_cargo and (capacity == null or float(capacity) <= 0)) \
				or (kind == "fighter-sweep" and phase != Phase.MOVEMENT):
			return Result.failure("smolensk:air-capability", "所选机型或阶段不支持本任务")
		var normal := int(definition.rangeHexes)
		var used := _distance(game, unit, target)
		var maximum := Aircraft.transfer_range(normal) if kind == "base-transfer" else normal
		if used < 0 or used > maximum:
			return Result.failure("smolensk:air-range", "%s 超出航程（%d / %d）" % [unit.name, used, maximum])
		legs[id] = {"distance": used, "maximum": maximum}
	return Result.success({"aircraft": legs, "target": target, "kind": kind, "segment": segment})


static func _distance(game: RefCounted, unit: Dictionary, target: String) -> int:
	if not unit.hex.is_empty():
		return game.board.distance(unit.hex, target)
	if str(unit.get("box", "")).is_empty():
		return -1
	var policy := MapRules.air_box_policy(game.rule_data().map, unit.side)
	var config: Dictionary = game.catalog.documents.mapConfig.bounds
	var col := int(config.colStart if policy.edge == "west" else config.colEnd)
	var row := int(game.board.cells[target].row)
	return int(policy.rangeCost) + game.board.distance("%02d.%02d" % [col, row], target)


static func _target_allowed(game: RefCounted, side: String, kind: String, target: String) -> bool:
	if not game.board.area.has(target):
		return false
	var friendly_base := false
	var enemy_base := false
	for base: Dictionary in game.state.airBases:
		if base.get("hex") == target:
			friendly_base = friendly_base or base.side == side
			enemy_base = enemy_base or base.side != side
	var enemy_ground := false
	var enemy_active_plane := false
	for unit: Dictionary in game.units_at(target):
		if unit.side == side:
			continue
		enemy_ground = enemy_ground or unit.get("combat", false)
		enemy_active_plane = enemy_active_plane or (unit.kind == "aircraft" and unit.get("active", false))
	match kind:
		"transport", "base-transfer": return friendly_base
		"barrage": return enemy_ground or enemy_base
		"hip-shoot": return enemy_ground
		"air-drop": return not enemy_ground
		"fighter-sweep": return enemy_base and enemy_active_plane
		"trainbusting":
			for neighbor: String in game.board.neighbors_of(target):
				if game.board.edge_of(target, neighbor).get("rail") == true:
					return true
	return false
