extends RefCounted

## TTW 4.8a：超堆叠格拥有者自选消灭单位至 10 RE；08 的移动/战斗收口前可调用。

const WorkStacking := preload("res://works/third-winter/rules/stacking.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var base := _state()
	expect.call(WorkStacking.overstacked_hexes(base, "soviet").size() == 1,
		"4.8a · 23 RE 落在 s16.02 被识别为超堆叠")
	var still := WorkStacking.reduce_overstack(base, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10"]})
	expect.call(not still.ok and str(still.get("errorCode")) == "stacking_limit",
		"4.8a · 只消灭 10 RE 仍为 13 RE，拒绝")
	var settled := WorkStacking.reduce_overstack(base, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10", "u5"]})
	expect.call(settled.ok, settled.get("errorMessage", "4.8a · 消灭 15 RE 后降到 8 RE"))
	if settled.ok:
		var next: Dictionary = settled.value
		expect.call(WorkStacking.overstacked_hexes(next, "soviet").is_empty(),
			"4.8a · 消灭后该格不再超堆叠")
		expect.call(next.units.u10.get("deadPile") == true and str(next.units.u10.get("hex", "x")) == "",
			"4.8a · 被消灭单位进入死人堆并离开盘面")
		expect.call(next.units.u5.get("deadPile") == true, "4.8a · 第二个被选单位同样进入死人堆")
		expect.call(next.units.u8.get("deadPile", false) == false, "4.8a · 未被选单位保留")
		expect.call((next.get("destroyedUnits", []) as Array).size() == 2,
			"4.8a · 消灭记录写入 destroyedUnits")
	# 08 的 action 分发必须能接管该命令，而不是落到 unsupported_action。
	var routed := ScorpionMatch._dispatch(base, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10", "u5"]}, {})
	expect.call(routed.ok, routed.get("errorMessage", "4.8a · 08 分发可执行超堆叠消灭"))

	var reinforcement := base.duplicate(true)
	reinforcement.cursor.phase = "reinforcement"
	var during := WorkStacking.reduce_overstack(reinforcement, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10"]})
	expect.call(not during.ok and str(during.get("errorCode")) == "reinforcement_stacking",
		"4.8a/13.6 · 增援阶段没有超堆叠限制，不能借机消灭")
	var wrong_hex := WorkStacking.reduce_overstack(base, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.03", "unitIds": ["u10"]})
	expect.call(not wrong_hex.ok and str(wrong_hex.get("errorCode")) == "overstack_target",
		"4.8a · 非超堆叠格拒绝")
	var foreign := WorkStacking.reduce_overstack(base, "axis", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10"]})
	expect.call(not foreign.ok, "4.8a · 非该格拥有方不能执行消灭")

	var civilian := _state()
	civilian.units.u5.combat = false
	var civilian_target := WorkStacking.reduce_overstack(civilian, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u5"]})
	expect.call(not civilian_target.ok and str(civilian_target.get("errorCode")) == "overstack_units",
		"4.8a · 非战斗单位不计入堆叠，不能作为消灭对象")

	var zero := _state()
	zero.units.u8.printedRe = 0
	var zero_target := WorkStacking.reduce_overstack(zero, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u8"]})
	expect.call(not zero_target.ok and str(zero_target.get("errorCode")) == "overstack_units",
		"4.8a · 零 RE 单位不能用于降低堆叠")

	# 战役状态把盘面放在 opening.units；消灭必须写回同一份单位表。
	var campaign := {"kind": "campaign", "cursor": {"phase": "movement"},
		"opening": {"units": _units()}}
	var campaign_result := WorkStacking.reduce_overstack(campaign, "soviet", {
		"type": WorkStacking.TYPE_REDUCE, "hex": "s16.02", "unitIds": ["u10", "u5"]})
	expect.call(campaign_result.ok, campaign_result.get("errorMessage", "战役 opening.units 可执行 4.8a"))
	if campaign_result.ok:
		var campaign_next: Dictionary = campaign_result.value
		expect.call(campaign_next.opening.units.u10.get("deadPile") == true,
			"4.8a · 战役单位表写回死人堆")

	# 死人堆单位不在任何盘面格，不能把死人堆算成盘面超堆叠。
	var dead := {"kind": "playing", "cursor": {"phase": "movement"}, "units": {
		"live": _unit("s16.02", 10), "dead10": _unit("", 10)}}
	dead.units.dead10.deadPile = true
	expect.call(WorkStacking.overstacked_hexes(dead, "soviet").is_empty(),
		"4.8a · 死人堆不计入盘面超堆叠")


static func _state() -> Dictionary:
	return {"kind": "playing", "cursor": {"phase": "movement", "turn": 4},
		"units": _units()}


static func _units() -> Dictionary:
	return {
		"u10": _unit("s16.02", 10),
		"u8": _unit("s16.02", 8),
		"u5": _unit("s16.02", 5),
	}


static func _unit(hex: String, printed_re: float, combat := true) -> Dictionary:
	return {"side": "soviet", "hex": hex, "combat": combat, "printedRe": printed_re,
		"stepsLost": 0, "printedSteps": 4, "definition": "test", "kind": "infantry"}