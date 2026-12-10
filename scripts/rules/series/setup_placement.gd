extends RefCounted

## OCS §14.2a、§15.0bD。作品提供印刷基地和已落位飞机，通规核验空军基地归属与活跃容量。
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Result := preload("res://scripts/core/result.gd")


static func base_aircraft(side: String, plane: Dictionary, bases: Dictionary,
		aircraft: Dictionary, target: String) -> Dictionary:
	if plane.is_empty() or plane.get("side") != side:
		return Result.failure("setup:aircraft", "请选择本方待部署的飞机")
	var base: Dictionary = bases.get(target, {})
	if base.get("side") != side:
		return Result.failure("setup:airbase", "飞机须部署到本方空军基地")
	var count := 0
	for piece: Dictionary in aircraft.values():
		if piece.get("hex") == target and piece.get("side") == side and piece.get("active", true):
			count += 1
	if count >= Airbase.active_stack_limit(int(base.level), base.get("airstrip", false)):
		return Result.failure("setup:air-stack", "该空军基地的活跃飞机已达到容量上限")
	return Result.success(plane.merged({"hex": target, "active": true,
		"location": {"kind": "hex", "hex": target}}, true))
