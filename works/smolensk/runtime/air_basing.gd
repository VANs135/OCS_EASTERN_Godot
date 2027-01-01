extends RefCounted

## 专规 1.4a：指令显式指定图外盒。盘面沿用 hex=""、box="air"，不能把缺失的目标当作入盒。
const BOX := "air_box"
const Airbase := preload("res://scripts/rules/series/airbase.gd")
const Result := preload("res://scripts/core/result.gd")


static func limit(base: Dictionary) -> int:
	return Airbase.active_stack_limit(int(base.get("level", 1)), bool(base.get("airstrip", false)))


static func active_at(units: Dictionary, hex: String) -> int:
	var count := 0
	for plane: Dictionary in units.values():
		if plane.get("kind") == "aircraft" and plane.get("hex") == hex and plane.get("active", false):
			count += 1
	return count


## 14.2a：只计算本次新增的激活飞机。非激活飞机也必须驻扎在友方机场。
static func check(game: RefCounted, side: String, hex: String, incoming: int) -> Dictionary:
	if hex == "" or not game.board.area.has(hex):
		return Result.failure("setup:air-area", "请选择图内的本方机场或本方图外机场")
	for base: Dictionary in game.state.airBases:
		if base.get("kind", "hex") != "hex" or base.get("hex") != hex or base.get("side") != side:
			continue
		var active := active_at(game.state.units, hex)
		var capacity := limit(base)
		if active + incoming > capacity:
			return Result.failure("14.2a", "%s 激活飞机 %d/%d，再放 %d 架将超限（14.2a）" % [
				hex, active, capacity, incoming])
		return Result.success(true)
	return Result.failure("setup:airbase", "%s 没有本方机场，请改选友方机场或图外机场" % hex)


static func setup_move(game: RefCounted, plane: Dictionary, target: String) -> Dictionary:
	if not game.is_setup_open() or plane.get("side") != game.actor() or plane.get("kind") != "aircraft":
		return Result.failure("setup:aircraft", "初设时只能调整本方飞机")
	var in_box := target == BOX
	if not in_box:
		var incoming := 1 if plane.get("active", false) and plane.hex != target else 0
		var valid := check(game, game.actor(), target, incoming)
		if not valid.ok:
			return valid
	var moved := plane.duplicate(true)
	moved.hex = "" if in_box else target
	moved["box"] = "air" if in_box else ""
	var label := "图外机场" if in_box else target
	return Result.success({"patch": {"unitUpserts": {plane.id: moved},
		"logs": ["%s 初设部署至 %s" % [plane.name, label]]}})


static func validate_setup(game: RefCounted, side: String) -> Dictionary:
	var checked := {}
	for plane: Dictionary in game.state.units.values():
		if plane.get("side") != side or plane.get("kind") != "aircraft":
			continue
		var hex := str(plane.get("hex", ""))
		if hex == "" and str(plane.get("box", "")) != "":
			continue
		if not checked.has(hex):
			var valid := check(game, side, hex, 0)
			if not valid.ok:
				return valid
			checked[hex] = true
	return Result.success(true)
