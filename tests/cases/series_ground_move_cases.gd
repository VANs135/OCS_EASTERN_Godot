extends RefCounted

## OCS v4.3 §4.5b／§5.8a／§12.6e 在公共地面移动入口上的执行：
## 抵消 ZOC 的友方战斗单位本阶段不能再花 MP；战略模式按原始敌方 ZOC 判进入，
## 且必须在有追溯补给的格结束移动。用自建盘面，几何与费用都可控。

const GroundMovement := preload("res://scripts/rules/series/ground_movement.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const Zoc := preload("res://scripts/rules/series/zoc.gd")

const A := "s1.01"
const B := "s1.02"
const C := "s1.03"
const D := "s1.04"
const E := "s1.00"
const ENEMY_HEX := "s2.02"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_bearers(expect)
	_test_wheel_negation_lock(expect)
	_test_stop_in_zoc_needs_no_negation(expect)
	_test_unnegated_zoc_stops_wheel(expect)
	_test_strategic_zoc(expect)
	_test_strategic_trace(expect)


## §4.5b：起点格与终点格不算承担抵消，中间穿过已抵消的敌方 ZOC 格才算，且该格内每个
## 友方战斗单位都承担。
static func _test_bearers(expect: Callable) -> void:
	var units := {
		"m": _unit_unit("m", "soviet", A, "wheel", "combat"),
		"f": _unit_unit("f", "soviet", B, "leg", "combat"),
		"g": _unit_unit("g", "soviet", B, "leg", "combat"),
		"n": _unit_unit("n", "soviet", C, "leg", "combat"),
	}
	var raw := [B, C]
	expect.call(Zoc.negation_bearers([A, B, C, D], [B], units, "soviet", "m") == ["f", "g"],
		"4.5b 只有中途穿过的 ZOC 格里的友军承担抵消")
	expect.call(Zoc.negation_bearers([A, B, C], raw, units, "soviet", "m") == ["f", "g"],
		"4.5b 停在 ZOC 格本身不算承担抵消")
	expect.call(Zoc.negation_bearers([B, C, D], [B, C], units, "soviet", "m") == ["n"],
		"4.5b 起点所在的 ZOC 格不计承担者")
	expect.call(Zoc.negation_bearers([A, B, C, D], [], units, "soviet", "m").is_empty(),
		"4.5b 没有敌方 ZOC 时无人承担抵消")


## 轮式单位穿过已抵消的 ZOC 格后，抵消者本阶段不能再消耗 MP；换阶段自动解除。
static func _test_wheel_negation_lock(expect: Callable) -> void:
	var state := _state()
	var board := _board()
	var moved := GroundMovement.move(state, "soviet", "m", C, board)
	expect.call(moved.ok, moved.get("errorMessage", "4.5b 轮式单位可借友军抵消穿过 ZOC"))
	if not moved.ok:
		return
	var negated := [GroundActivity.blocked_by_zoc_negation(state, "f"),
		GroundActivity.blocked_by_zoc_negation(state, "g")]
	expect.call(negated[0] and negated[1], "4.5b 该格两个友方战斗单位都记入抵消账 · 实 %s" % str(negated))
	expect.call(not GroundMovement.available(state, "soviet", state.units["f"]),
		"4.5b 承担抵消的单位本阶段不能再移动")
	var blocked := GroundMovement.plan(state, "soviet", "f", board)
	expect.call(not blocked.ok, "4.5b 承担抵消的单位再移动被拒")
	expect.call(str(blocked.get("errorCode", "")) == "move:unit", "4.5b 拒绝原因是该算子当前无法移动")
	state.cursor = {"turn": 2, "first": "soviet", "phasing": "soviet", "phase": "movement"}
	expect.call(GroundMovement.available(state, "soviet", state.units["f"]),
		"4.5b 换到下一阶段后抵消限制解除")


## 只是停在被抵消的 ZOC 格里不需要谁承担抵消。
static func _test_stop_in_zoc_needs_no_negation(expect: Callable) -> void:
	var state := _state()
	var board := _board()
	var moved := GroundMovement.move(state, "soviet", "m", B, board)
	expect.call(moved.ok, moved.get("errorMessage", "4.5b 停在被抵消的 ZOC 格合法"))
	if not moved.ok:
		return
	expect.call(not GroundActivity.blocked_by_zoc_negation(state, "f"),
		"4.5b 停在 ZOC 格不产生抵消账")
	expect.call(GroundMovement.available(state, "soviet", state.units["f"]),
		"4.5b 未被征用的友军仍可移动")


## 未经抵消的敌方 ZOC：轮式单位进入后必须停下。
static func _test_unnegated_zoc_stops_wheel(expect: Callable) -> void:
	var state := _state(false)
	var board := _board()
	var plan := GroundMovement.plan(state, "soviet", "m", board)
	expect.call(plan.ok and not (plan.value.paths as Dictionary).has(C),
		"4.5a 轮式单位不能穿过未经抵消的敌方 ZOC")
	expect.call(plan.ok and (plan.value.paths as Dictionary).has(B),
		"4.5a 轮式单位可以进入该 ZOC 格并停下")
	var refused := GroundMovement.move(state, "soviet", "m", C, board)
	expect.call(not refused.ok, "4.5a 穿过未抵消 ZOC 的移动被拒")


## §5.8a：战略模式不得进入敌方 ZOC，友方抵消也不解除。
static func _test_strategic_zoc(expect: Callable) -> void:
	var state := _state()
	state.units["m"]["mode"] = "strat"
	var board := _board()
	var plan := GroundMovement.plan(state, "soviet", "m", board)
	expect.call(plan.ok and not (plan.value.paths as Dictionary).has(C),
		"5.8a 战略模式不能穿过敌方 ZOC")
	expect.call(plan.ok and not (plan.value.paths as Dictionary).has(B),
		"5.8a 战略模式连进入已抵消的敌方 ZOC 格也不行")
	var refused := GroundMovement.move(state, "soviet", "m", B, board)
	expect.call(not refused.ok, "5.8a 战略模式进入敌方 ZOC 的移动被拒")


## §12.6e：战略模式必须在有追溯补给的格结束移动。
static func _test_strategic_trace(expect: Callable) -> void:
	var state := _state()
	state.units["m"]["mode"] = "strat"
	var dry := GroundMovement.move(state, "soviet", "m", E, _board({}))
	expect.call(not dry.ok and str(dry.get("errorCode", "")) == "move:stratTrace",
		"12.6e 战略模式不能在无追溯补给的格结束移动")
	var fresh := _state()
	fresh.units["m"]["mode"] = "strat"
	var fed := GroundMovement.move(fresh, "soviet", "m", E, _board({E: true}))
	expect.call(fed.ok, fed.get("errorMessage", "12.6e 战略模式可在有追溯补给的格结束移动"))


static func _unit_unit(id: String, side: String, hex: String, mobility: String, mode: String) -> Dictionary:
	return {"id": id, "side": side, "hex": hex, "combat": true, "attackCapable": true,
		"mobility": mobility, "allowance": 8, "mode": mode, "movementSupported": true}


## 盘面：A—B—C—D 一条线，A 另接 E；敌方战斗单位在 ENEMY_HEX 只把 ZOC 投到 B。
static func _state(with_friends := true) -> Dictionary:
	var units := {
		"m": _unit_unit("m", "soviet", A, "wheel", "combat"),
		"x": _unit_unit("x", "axis", ENEMY_HEX, "leg", "combat"),
	}
	if with_friends:
		units["f"] = _unit_unit("f", "soviet", B, "leg", "combat")
		units["g"] = _unit_unit("g", "soviet", B, "leg", "combat")
	return {"kind": "playing", "turn": 1, "units": units, "movementFreeFuel": true,
		"dumps": {}, "openingAirbases": {},
		"cursor": {"turn": 1, "first": "soviet", "phasing": "soviet", "phase": "movement"}}


static func _board(trace_hexes := {}) -> Dictionary:
	var neighbors := {A: [B, E], B: [A, C], C: [B, D], D: [C], E: [A], ENEMY_HEX: [B]}
	var in_play := func(_hex: String) -> bool: return true
	var settlement := func(_hex: String) -> bool: return false
	var cost := func(_state: Dictionary, _unit: Dictionary, _from: String, _to: String) -> Variant: return 1.0
	var trace := func(hex: String, _unit: Dictionary) -> bool: return trace_hexes.has(hex)
	return {"neighbors": neighbors, "inPlay": in_play, "settlement": settlement,
		"cost": cost, "traceSupply": trace}