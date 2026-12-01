extends RefCounted

## 条款：§9.12–§9.12g — 撤退与战后推进的通规用例。
## 钉住"完整撤退距离/终点距离/第二步 DG/ZOC DG/不可穿越战斗开始时敌方格/战后推进门槛"这几条口径。

const Retreat := preload("res://scripts/rules/series/retreat.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_distance(expect)
	_test_dg(expect)
	_test_immobile(expect)
	_test_follow(expect)
	_test_truck(expect)
	_test_entry(expect)
	_test_advance(expect)


static func _test_distance(expect: Callable) -> void:
	expect.call(Retreat.full_retreat_distance(2) == 2, "o2 就是撤两格")
	expect.call(Retreat.full_retreat_distance(0) == 0, "没有选项就没有撤退距离")
	expect.call(Retreat.full_retreat_distance(-1) == 0, "负值夹到 0")
	expect.call(Retreat.end_distance_ok("s10.01", "s10.03", 2), "终点直线距离等于格数合法")
	expect.call(not Retreat.end_distance_ok("s10.01", "s10.03", 1), "绕路缩短距离不合法")
	expect.call(not Retreat.end_distance_ok("s10.01", "s10.03", 3), "距离超出也不合法")
	expect.call(not Retreat.end_distance_ok("s10.01", "s10.01", 0), "零距离不算完整撤退")
	expect.call(Retreat.path_ends_at_distance("s10.01", ["s10.02", "s10.03"], 2), "之字形路径只看终点")
	expect.call(not Retreat.path_ends_at_distance("s10.01", [], 2), "空路径不成立")


static func _test_dg(expect: Callable) -> void:
	expect.call(Retreat.dg_on_step(1, true), "战斗单位进第二个格即 DG")
	expect.call(not Retreat.dg_on_step(0, true), "第一个格不 DG")
	expect.call(not Retreat.dg_on_step(1, false), "非战斗单位第二步不 DG")
	expect.call(Retreat.hex_takes_dg(true, 0, true), "进敌方 ZOC 整格 DG")
	expect.call(Retreat.hex_takes_dg(false, 1, true), "第二步战斗单位 DG")
	expect.call(not Retreat.hex_takes_dg(false, 1, false), "第二步只有非战斗单位时整格不失序")
	expect.call(not Retreat.hex_takes_dg(false, 0, true), "首格且非 ZOC 不失序")
	expect.call(Retreat.ezoc_takes_dg(true, true), "ZOC 内的战斗单位 DG")
	expect.call(Retreat.ezoc_stack_loses_step(true, true), "堆进 ZOC 前已有 DG 单位则损一步")
	expect.call(not Retreat.ezoc_stack_loses_step(true, false), "堆内本来没有 DG 单位则不损")
	expect.call(not Retreat.ezoc_stack_loses_step(false, true), "没进 ZOC 就不损")


static func _test_immobile(expect: Callable) -> void:
	expect.call(Retreat.may_switch_to_move_before_retreat(0), "MA 为 0 可以先切移动面")
	expect.call(not Retreat.may_switch_to_move_before_retreat(3), "MA 大于 0 不需要特批")
	expect.call(Retreat.destroyed_if_immobile(false), "任何模式都动不了的单位被摧毁")
	expect.call(not Retreat.destroyed_if_immobile(true), "能动的不摧毁")
	expect.call(Retreat.may_split_retreat(), "可按堆也可分散撤退")


static func _test_follow(expect: Callable) -> void:
	expect.call(Retreat.may_follow({"combat": true}), "未参战战斗单位可跟随")
	expect.call(Retreat.may_follow({"isOrganicTruck": true}), "编内卡车可跟随")
	expect.call(not Retreat.may_follow({"combat": true, "participated": true}), "参战单位不走跟随而是撤离")
	expect.call(not Retreat.may_follow({"combat": false}), "补给站/运输点等非战斗单位必须留格")
	expect.call(not Retreat.may_follow({"ship": true}), "舰船不可跟随")


static func _test_entry(expect: Callable) -> void:
	expect.call(Retreat.entry_blocked(true), "战斗开始时含敌方战斗单位的格不可穿越")
	expect.call(not Retreat.entry_blocked(false), "空出来的格不受限")
	expect.call(Retreat.crossing_destroys(true, false), "穿敌方占据格消灭守敌")
	expect.call(Retreat.crossing_destroys(false, true), "穿禁入地形同样消灭")


static func _test_advance(expect: Callable) -> void:
	expect.call(Retreat.may_advance({"spentCombatSupply": true}), "花过战斗补给才能推进")
	expect.call(not Retreat.may_advance({"spentCombatSupply": false}), "没花补给不可推进")
	expect.call(not Retreat.may_advance({"spentCombatSupply": true, "attackerChoseRetreat": true}),
		"攻击方选了撤退就不能推进")
	expect.call(Retreat.advance_required(true), "突袭成功后必须推进")
	expect.call(not Retreat.advance_required(false), "常规战斗后推进可自选")
	expect.call(not Retreat.advance_required(false), "常规战斗后推进可自选")


static func _test_truck(expect: Callable) -> void:
	expect.call(Retreat.truck_alone_illegal(true, false), "编内卡车不能单独撤退")
	expect.call(not Retreat.truck_alone_illegal(true, true), "编内卡车随战斗单位可撤退")
	expect.call(not Retreat.truck_alone_illegal(false, false), "无卡车时不适用")
	expect.call(not Retreat.truck_alone_illegal(false, true), "只有战斗单位时不受限")