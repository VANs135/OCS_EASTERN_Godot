extends RefCounted

## 条款：§14.2a–f 飞机堆叠与任务流程、§14.3a–e 空战资格、§14.4a–g 防空。
## 用例只校验通规判定；盘面（哪格有基地、哪架激活、掷骰流）由作品层注入。

const SeriesAir := preload("res://scripts/rules/series/air.gd")
const SeriesAirMission := preload("res://scripts/rules/series/air_mission.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const AirMissionFlow := preload("res://scripts/rules/series/actions/air_mission_flow.gd")

const AIR_PATH := "res://scripts/rules/series/air.gd"
const AIR_MISSION_PATH := "res://scripts/rules/series/air_mission.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_stacking(expect)
	_test_segments(expect)
	_test_flak_scope(expect)
	_test_patrol_zone_and_roll(expect)
	_test_combat_eligibility(expect)
	_test_cargo_capacity(expect)
	_test_bombing_rules(expect)
	_test_flow_primitives(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("air.mission"), "air.mission 已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["air.mission"].get("source", "")).contains("§14.2"),
		"air.mission 指向 §14.2")
	expect.call(str(SeriesRules.RULES["air.mission"].get("source", "")).contains("§14.4"),
		"air.mission 指向 §14.4")
	expect.call(FileAccess.get_file_as_string(AIR_MISSION_PATH).contains("§14.4e"),
		"防空模块注明 §14.4e 掷骰条文")
	expect.call(FileAccess.get_file_as_string(AIR_MISSION_PATH).contains("§14.4g"),
		"防空模块注明 §14.4g 货物损失条文")
	expect.call(FileAccess.get_file_as_string(AIR_PATH).contains("§14.3a"),
		"空战模块注明 §14.3a 带括号条文")


static func _test_stacking(expect: Callable) -> void:
	expect.call(SeriesAirMission.mission_aircraft_limit() == 4, "一次任务最多四架")
	expect.call(SeriesAirMission.active_base_capacity(3) == 7, "三级基地可激活七架")
	expect.call(SeriesAirMission.active_base_capacity(1) == 5, "一级基地可激活五架")
	expect.call(SeriesAirMission.base_active_ok(2, 5), "二级基地五架激活仍可加")
	expect.call(not SeriesAirMission.base_active_ok(2, 6), "二级基地六架激活已满")


static func _test_segments(expect: Callable) -> void:
	expect.call(SeriesAirMission.mission_segment("barrage") == "barrage", "轰炸在轰炸环节")
	expect.call(SeriesAirMission.mission_segment("trainbusting") == "barrage", "运输破坏在轰炸环节")
	expect.call(SeriesAirMission.mission_segment("interdiction") == "barrage", "封锁在轰炸环节")
	expect.call(SeriesAirMission.mission_segment("strafing") == "movement", "低空扫射在移动环节（14.7d）")
	expect.call(SeriesAirMission.mission_segment("transport") == "movement", "空运在移动环节")
	expect.call(SeriesAirMission.mission_segment("air-drop") == "movement", "空投在移动环节")
	expect.call(SeriesAirMission.mission_segment("base-transfer") == "movement", "基地转移在移动环节")
	expect.call(SeriesAirMission.mission_segment("fighter-sweep") == "movement", "战机扫荡在移动环节")
	expect.call(SeriesAirMission.mission_segment("nonsense") == "", "未知任务没有结算环节")
	expect.call(SeriesAirMission.mission_once_per_phase(0), "本阶段还没执行过任务可以起飞")
	expect.call(not SeriesAirMission.mission_once_per_phase(1), "同类任务每阶段只执行一次")


static func _test_flak_scope(expect: Callable) -> void:
	expect.call(SeriesAirMission.flak_affects("barrage", false), "轰炸永远受防空")
	expect.call(SeriesAirMission.flak_affects("hip-shoot", false), "低空扫射永远受防空")
	expect.call(SeriesAirMission.flak_affects("trainbusting", false), "运输破坏永远受防空")
	expect.call(SeriesAirMission.flak_affects("interdiction", false), "封锁永远受防空")
	expect.call(not SeriesAirMission.flak_affects("fighter-sweep", true), "战机扫荡永不受防空")
	expect.call(not SeriesAirMission.flak_affects("interception", true), "拦截永不受防空")
	expect.call(not SeriesAirMission.flak_affects("transport", false), "巡逻区外的空运不受防空")
	expect.call(SeriesAirMission.flak_affects("transport", true), "巡逻区内的空运受防空")
	expect.call(SeriesAirMission.flak_affects("air-drop", true), "巡逻区内的空投受防空")
	expect.call(not SeriesAirMission.flak_affects("base-transfer", false), "巡逻区外的转场不受防空")


static func _test_patrol_zone_and_roll(expect: Callable) -> void:
	expect.call(SeriesAirMission.in_patrol_zone(0, true), "基地所在格在巡逻区内")
	expect.call(SeriesAirMission.in_patrol_zone(10, true), "巡逻区半径十格含边界")
	expect.call(not SeriesAirMission.in_patrol_zone(11, true), "十一格已出巡逻区")
	expect.call(not SeriesAirMission.in_patrol_zone(5, false), "无激活战斗机的基地不建巡逻区")
	expect.call(not SeriesAirMission.flak_hits([5, 5]), "两骰十点防空无效")
	expect.call(SeriesAirMission.flak_hits([6, 5]), "两骰十一点防空命中")
	expect.call(SeriesAirMission.flak_hits([5, 5], 1), "一点防空修正把十点推到命中")
	expect.call(not SeriesAirMission.flak_hits([1, 2]), "两骰三点防空无效")
	expect.call(SeriesAirMission.flak_loss_is_destroyed(true), "已减损的飞机再吃损失即被摧毁")


static func _test_combat_eligibility(expect: Callable) -> void:
	expect.call(SeriesAir.air_combat_result([3, 4], 3, 2, 4).total == 5, "空战修正值 3+4+2-4=5")
	expect.call(SeriesAir.air_combat_result([3, 4], 3, 2, 4).attackerAborts, "五点攻方返航")
	expect.call(SeriesAir.air_combat_result([6, 6], 6, 4, 1).defenderAborts, "十七点守方返航")
	expect.call(SeriesAir.air_combat_result([6, 6], 5, 4, 1).stepLoss, "损失骰五点追加一步损失")
	expect.call(not SeriesAir.air_combat_result([6, 6], 4, 4, 1).stepLoss, "损失骰四点不追加损失")
	expect.call(SeriesAir.bracketed_value(2, true), "带括号值判定")
	expect.call(not SeriesAir.bracketed_value(2, false), "非括号值可发起空战")
	expect.call(not SeriesAir.combat_possible(0, 0), "双方全是括号值时没有空战")
	expect.call(SeriesAir.combat_possible(1, 0), "攻方有非括号值就有空战")
	expect.call(SeriesAir.combat_possible(0, 1), "守方有非括号值就有空战")
	expect.call(SeriesAir.roles_swap(0), "攻方全是括号值时角色互换")
	expect.call(not SeriesAir.roles_swap(1), "攻方有非括号值时角色不变")
	expect.call(SeriesAir.combat_modifier(false) == 0, "空战默认无修正")
	expect.call(SeriesAir.combat_modifier(true) == 0, "远距离可选规则也不改空战值")


static func _test_cargo_capacity(expect: Callable) -> void:
	expect.call(SeriesAirMission.cargo_capacity_after_loss(2, false) == 2, "未吃损失容量不变")
	expect.call(SeriesAirMission.cargo_capacity_after_loss(1, true) == 1, "1T 降到 1/2T 仍按 1T 保留货物")
	expect.call(SeriesAirMission.cargo_capacity_after_loss(2, true) == 1, "2T 吃一步损失降到 1T")
	expect.call(SeriesAirMission.cargo_capacity_after_loss(3, true) == 2, "3T 吃一步损失降到 2T")
	expect.call(SeriesAirMission.cargo_capacity_after_loss(4, true) == 2, "4T 吃一步损失降到 2T")
static func _test_bombing_rules(expect: Callable) -> void:
	expect.call(not SeriesAirMission.strategic_bomber_has_observer(), "战略轰炸机的轰炸没有观察员")
	expect.call(not SeriesAirMission.strategic_bomber_can_strafe(), "战略轰炸机不能低空扫射或反舰轰炸")
	expect.call(not SeriesAirMission.strategic_bomber_gets_close_range(), "战略轰炸机永远没有近距离横移")
	expect.call(SeriesAirMission.can_strafe(false, 1, true), "具备国籍能力的单机可以低空扫射")
	expect.call(not SeriesAirMission.can_strafe(false, 2, true), "两架飞机不能一起低空扫射")
	expect.call(not SeriesAirMission.can_strafe(false, 1, false), "专规未授予国籍能力时不能低空扫射")
	expect.call(not SeriesAirMission.can_strafe(true, 1, true), "战略轰炸机不能低空扫射")
	expect.call(SeriesAirMission.close_range_bonus_ok(10, false), "全部飞机在十格内才有近距离横移")
	expect.call(not SeriesAirMission.close_range_bonus_ok(11, false), "十一格没有近距离横移")
	expect.call(not SeriesAirMission.close_range_bonus_ok(5, true), "战略轰炸机不享受近距离横移")
	expect.call(not SeriesAirMission.combines_with_guns(), "空军轰炸不能与火炮或舰船合并")
	expect.call(SeriesAirMission.bombing_supply_cost() == 0, "空军轰炸不消耗补给")
	expect.call(SeriesAirMission.bombing_hex_limit_per_phase("barrage") == 1, "常规轰炸每阶段每格一次")
	expect.call(SeriesAirMission.bombing_hex_limit_per_phase("hip-shoot") == -1, "低空扫射不限次数")
	expect.call(SeriesAirMission.air_barrage_deactivates_after(), "轰炸后飞机立即非激活")
	expect.call(SeriesAirMission.air_barrage_preceded_by_interception_and_flak(), "轰炸前先吃拦截与防空")


static func _test_flow_primitives(expect: Callable) -> void:
	expect.call(AirMissionFlow.kinds_for_segment("movement") ==
		["hip-shoot", "transport", "air-drop", "fighter-sweep"], "14.2e 移动环节任务种类")
	expect.call(AirMissionFlow.kinds_for_segment("barrage") == ["barrage", "trainbusting"],
		"14.2e 轰炸环节任务种类")
	expect.call(AirMissionFlow.kind_allowed("barrage", "barrage")
		and not AirMissionFlow.kind_allowed("hip-shoot", "barrage")
		and AirMissionFlow.kind_allowed("hip-shoot", "movement")
		and not AirMissionFlow.kind_allowed("barrage", "movement"),
		"14.2e 环节互斥：移动不出轰炸、轰炸不出低空扫射")
	expect.call(not AirMissionFlow.kind_allowed("base-transfer", "movement")
		and not AirMissionFlow.kind_allowed("interception", "movement"),
		"14.2e 转场/拦截走专用入口，不进入任务类型菜单")
	expect.call(AirMissionFlow.plane_limit("barrage") == 4
		and AirMissionFlow.plane_limit("hip-shoot") == 1
		and AirMissionFlow.plane_limit("fighter-sweep") == 1,
		"14.2a / 14.7d 任务机数上限")
	var state := {"phase": "movement", "airSegment": "movement"}
	expect.call(AirMissionFlow.segment_of(state) == "movement", "14.2e 缺省位于移动环节")
	state["airSegment"] = "barrage"
	expect.call(AirMissionFlow.segment_of(state) == "barrage", "14.2e 当前环节记在 airSegment")
	state["phase"] = "combat"
	expect.call(AirMissionFlow.segment_of(state) == "", "14.2e 战斗阶段不开放空军任务环节")
	state["phase"] = "movement"
	state["airSegment"] = "movement"
	var context := {
		"state": {
			"phase": "movement", "phasing": "axis",
			"airBases": [{"side": "soviet", "hex": "H2", "level": 1}],
			"units": {
				"p1": {"id": "p1", "side": "axis", "kind": "aircraft", "hex": "H1",
					"definitionId": "f", "active": true, "steps": 2},
				"e1": {"id": "e1", "side": "soviet", "kind": "aircraft", "hex": "H2",
					"definitionId": "f", "active": true, "steps": 2},
			},
		},
		"aircraftDefinitions": {"f": {"aircraftType": "F", "airCombatRating": 4,
			"airCombatRatingBack": 2}},
	}
	var preview := AirMissionFlow.combat_preview(context, "axis", ["p1"], "H2")
	expect.call(bool(preview.occurs) and str(preview.attackerSide) == "axis"
		and str(preview.defenderSide) == "soviet", "14.3 敌方基地与双方激活机同格才发生空战")
	context.state.units.e1.active = false
	var no_combat := AirMissionFlow.combat_preview(context, "axis", ["p1"], "H2")
	expect.call(not bool(no_combat.occurs) and not bool(no_combat.enemyCanInitiate),
		"14.3 无敌方激活机不发生空战")
