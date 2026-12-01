extends RefCounted

## 条款：§2.2、§7.0 — 段名词汇表唯一出处的通规用例。
## 钉三件事：八阶段名字与顺序只此一份、各家常量都从这里转出、用常量的判定行为不变。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const ExploitationPhase := preload("res://scripts/rules/series/exploitation_phase.gd")
const FireTiming := preload("res://scripts/rules/series/fire_timing.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_vocabulary(expect)
	_test_reexport(expect)
	_test_window_tables(expect)
	_test_behaviour(expect)


static func _test_vocabulary(expect: Callable) -> void:
	var all := PhaseNames.all()
	expect.call(all.size() == 8, "段名共八个")
	expect.call(all[0] == "aircraft-refit" and all[1] == "reinforcement", "整备、增援在最前")
	expect.call(all[2] == "movement" and all[3] == "supply", "移动之后是补给")
	expect.call(all[4] == "reaction" and all[5] == "combat", "反应在战斗之前")
	expect.call(all[6] == "exploitation" and all[7] == "cleanup", "进击之后是清理")
	expect.call(PhaseNames.is_phase_name("reaction"), "反应是段名")
	expect.call(not PhaseNames.is_phase_name("reserve"), "预备是模式不是段名")
	expect.call(not PhaseNames.is_phase_name(""), "空串不是段名")
	var copy := PhaseNames.all()
	copy.append("bogus")
	expect.call(PhaseNames.all().size() == 8, "取到的是副本，改它不动全表")


static func _test_reexport(expect: Callable) -> void:
	expect.call(PhaseOrder.phases() == PhaseNames.all(), "phase_order 的顺序表就是这份词汇表")
	expect.call(PhaseOrder.MOVEMENT == PhaseNames.MOVEMENT, "移动段名同源")
	expect.call(PhaseOrder.REACTION == PhaseNames.REACTION, "反应段名同源")
	expect.call(PhaseOrder.EXPLOITATION == PhaseNames.EXPLOITATION, "进击段名同源")
	expect.call(PhaseOrder.CLEANUP == PhaseNames.CLEANUP, "清理段名同源")
	expect.call(ReactionPhase.PHASE == PhaseNames.REACTION, "反应段模块的 PHASE 取自词汇表")
	expect.call(ExploitationPhase.PHASE == PhaseNames.EXPLOITATION, "进击段模块的 PHASE 取自词汇表")


static func _test_window_tables(expect: Callable) -> void:
	expect.call(FireTiming.sources_for(PhaseNames.COMBAT) == ["artillery"], "战斗段只有地面火炮")
	expect.call(FireTiming.sources_for(PhaseNames.MOVEMENT).has("naval"), "移动段有海军轰炸")
	expect.call(FireTiming.sources_for(PhaseNames.SUPPLY).is_empty(), "补给段没有轰炸来源")
	expect.call(FireTiming.sources_for(PhaseNames.AIRCRAFT_REFIT).is_empty(), "整备段没有轰炸来源")


static func _test_behaviour(expect: Callable) -> void:
	var unit := {"id": "u1", "combat": true, "side": "axis"}
	expect.call(GroundActivity.can_move(unit, PhaseNames.MOVEMENT), "移动段战斗单位可动")
	expect.call(not GroundActivity.can_move(unit, PhaseNames.SUPPLY), "补给段不可动")
	var released := {"id": "u2", "combat": true, "side": "soviet", "released": true}
	expect.call(GroundActivity.can_move(released, PhaseNames.REACTION), "反应段已释放的预备可动")
	expect.call(not GroundActivity.can_move(unit, PhaseNames.EXPLOITATION), "进击段未参战单位不可动")
