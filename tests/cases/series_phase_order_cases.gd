extends RefCounted

## 条款：§2.2 — 玩家回合八阶段顺序与反应阶段归属的通规用例。
## 另外把作品层 `reinforcement.advance` 的两处换手点（反应段、清理段）钉在这里。

const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const ReactionPhase := preload("res://scripts/rules/series/reaction_phase.gd")
const ExploitationPhase := preload("res://scripts/rules/series/exploitation_phase.gd")
const Reinforcement := preload("res://works/third-winter/rules/reinforcement.gd")
const Barrage := preload("res://scripts/rules/series/barrage.gd")
const Simulcast := preload("res://scripts/rules/series/simulcast.gd")
const Aircraft := preload("res://scripts/rules/series/aircraft.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_sequence(expect)
	_test_conducted_by(expect)
	_test_vocabulary(expect)
	_test_advance(expect)
	_test_stage_tables(expect)


static func _test_sequence(expect: Callable) -> void:
	var phases := PhaseOrder.phases()
	expect.call(phases.size() == 8, "玩家回合是八阶段")
	expect.call(phases[0] == "aircraft-refit" and phases[1] == "reinforcement", "整备先于增援")
	expect.call(phases[4] == "reaction" and phases[5] == "combat", "反应在战斗之前")
	expect.call(phases[6] == "exploitation" and phases[7] == "cleanup", "进击之后是清理")
	expect.call(PhaseOrder.next_phase("aircraft-refit") == "reinforcement", "整备之后进增援")
	expect.call(PhaseOrder.next_phase("reaction") == "combat", "反应之后进战斗")
	expect.call(PhaseOrder.next_phase("cleanup") == "", "清理之后本玩家回合结束")
	expect.call(PhaseOrder.next_phase("bogus") == "", "未知阶段当作回合末")


static func _test_conducted_by(expect: Callable) -> void:
	expect.call(PhaseOrder.conducted_by("movement", "axis") == "axis", "移动由阶段玩家执行")
	expect.call(PhaseOrder.conducted_by("reaction", "axis") == "soviet", "反应由非阶段玩家执行")
	expect.call(PhaseOrder.conducted_by("reaction", "soviet") == "axis", "反应归属随阶段玩家翻转")
	expect.call(PhaseOrder.conducted_by_actor("reaction", "axis", "soviet"), "轴心阶段时苏方执行反应")
	expect.call(not PhaseOrder.conducted_by_actor("reaction", "axis", "axis"), "轴心不能自己执行反应")
	expect.call(PhaseOrder.other_side("axis") == "soviet" and PhaseOrder.other_side("soviet") == "axis", "对方互换")
	expect.call(PhaseOrder.other_side("") == "", "空方给空串")
	expect.call(PhaseOrder.turn_ends_after("cleanup"), "清理是回合末")
	expect.call(not PhaseOrder.turn_ends_after("reaction"), "反应不是回合末")


static func _test_vocabulary(expect: Callable) -> void:
	expect.call(PhaseOrder.is_phase("reaction"), "反应在词汇表里")
	expect.call(not PhaseOrder.is_phase("dg"), "DG 不是阶段")
	expect.call(PhaseOrder.index_of("supply") == 3, "补给的序号")
	expect.call(PhaseOrder.index_of("nope") == -1, "未知阶段序号为 -1")
	## 与各阶段模块自己的 PHASE 常量对齐，避免词汇表两处漂移。
	expect.call(PhaseOrder.PHASES[4] == ReactionPhase.PHASE, "反应段名与反应模块一致")
	expect.call(PhaseOrder.PHASES[6] == ExploitationPhase.PHASE, "进击段名与进击模块一致")


static func _test_advance(expect: Callable) -> void:
	var cursor := {"turn": 2, "phasing": "axis", "first": "axis", "phase": "aircraft-refit"}
	expect.call(PhaseOrder.player_turn_start("axis") ==
		{"phase": "aircraft-refit", "phasing": "axis", "first": "axis"}, "玩家从整备开始")
	var recorded := cursor.duplicate(true)
	recorded["retention"] = {"owner": "axis"}
	var advanced := PhaseOrder.advance_cursor(recorded, "axis")
	expect.call(advanced.get("retention") == recorded.retention and advanced.turn == 2,
		"共用阶段推进保留作品字段")
	advanced.retention.owner = "soviet"
	expect.call(recorded.retention.owner == "axis" and recorded.phase == "aircraft-refit",
		"推进不改写原阶段快照及附加字段")
	var pre_turn := {"phase": "pre-turn", "first": "axis", "phasing": "axis"}
	expect.call(PhaseOrder.advance_cursor(pre_turn, "axis").is_empty(),
		"作品预回合不能按标准清理交接")
	expect.call(str(Reinforcement.advance(cursor, "axis").get("phase", "")) == "reinforcement",
		"阶段玩家推进到增援")
	expect.call(Reinforcement.advance(cursor, "soviet").is_empty(), "非阶段玩家不能推进整备")
	var reaction := {"turn": 2, "phasing": "axis", "first": "axis", "phase": "reaction"}
	expect.call(Reinforcement.advance(reaction, "soviet").get("phase", "") == "combat",
		"非阶段玩家执行反应后推进到战斗")
	expect.call(Reinforcement.advance(reaction, "axis").is_empty(), "阶段玩家不能推进反应段")
	var first_cleanup := {"turn": 2, "phasing": "axis", "first": "axis", "phase": "cleanup"}
	var flipped := Reinforcement.advance(first_cleanup, "axis")
	expect.call(str(flipped.get("phasing", "")) == "soviet" and str(flipped.get("phase", "")) == "aircraft-refit",
		"先手清理后交给后手从整备开始")
	var second_cleanup := {"turn": 2, "phasing": "soviet", "first": "axis", "phase": "cleanup"}
	expect.call(Reinforcement.advance(second_cleanup, "soviet").is_empty(),
		"后手清理后本回合不再推进")


## 阶段名统一后，三张散在通规各处的阶段表要与 phase.order 口径一致（行为等价守卫）。
static func _test_stage_tables(expect: Callable) -> void:
	expect.call(Barrage.phase_allows("artillery", PhaseOrder.COMBAT), "炮兵可在战斗阶段轰炸")
	expect.call(not Barrage.phase_allows("artillery", PhaseOrder.MOVEMENT), "炮兵不在移动阶段轰炸")
	expect.call(Barrage.phase_allows("air", PhaseOrder.MOVEMENT), "空中轰炸可在移动阶段")
	expect.call(Barrage.phase_allows("naval", PhaseOrder.REACTION), "舰炮可在反应阶段")
	expect.call(Simulcast.phase_skippable(PhaseOrder.REACTION), "同步操作回合跳过反应")
	expect.call(Simulcast.phase_skippable(PhaseOrder.COMBAT), "同步操作回合跳过战斗")
	expect.call(not Simulcast.phase_skippable(PhaseOrder.MOVEMENT), "同步操作回合不跳过移动")
	expect.call(Aircraft.mission_phase_ok(PhaseOrder.EXPLOITATION), "飞机可在进击阶段执行任务")
	expect.call(not Aircraft.mission_phase_ok(PhaseOrder.CLEANUP), "清理阶段不派任务")
	expect.call(Aircraft.mission_phases() == [PhaseOrder.MOVEMENT, PhaseOrder.EXPLOITATION, PhaseOrder.REACTION],
		"任务阶段表与 phase.order 同序")
