extends RefCounted

## 斯摩棱斯克空军任务宣布薄封装：通用任务规则在 L1 `air_mission_actions.gd`。
const AirMissionActions := preload("res://scripts/rules/series/actions/air_mission_actions.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const SovietRules := preload("res://works/smolensk/rules/soviet_rules.gd")


static func _context(game: RefCounted) -> Dictionary:
	return {
		"state": game.state,
		"actor": game.actor(),
		"compiled": game.compiled,
		"errorNamespace": "smolensk",
		"aircraftDefinitions": game.catalog.aircraft,
		"board": {
			"area": game.board.area,
			"cells": game.board.cells,
			"neighbors": game.board.neighbors,
			"edgeOf": Callable(game.board, "edge_of"),
			"distance": Callable(game.board, "distance"),
		},
		"missionRefusal": func(details: Dictionary) -> Variant: return SovietRules.air_mission_refusal(details),
		"airBoxDistance": func(unit: Dictionary, target: String) -> int:
			var policy := MapRules.air_box_policy(game.rule_data().map, str(unit.get("side", "")))
			var config: Dictionary = game.catalog.documents.mapConfig.bounds
			var col := int(config.colStart if policy.edge == "west" else config.colEnd)
			var row := int(game.board.cells[target].row)
			return int(policy.rangeCost) + game.board.distance("%02d.%02d" % [col, row], target),
	}


static func plan(game: RefCounted, kind: String, plane_ids: Array, target: String) -> Dictionary:
	return AirMissionActions.plan(_context(game), kind, plane_ids, target)