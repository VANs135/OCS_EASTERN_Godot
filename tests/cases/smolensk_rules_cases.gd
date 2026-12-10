extends RefCounted

const Rules := preload("res://works/smolensk/rules/ruleset.gd")
const MapRules := preload("res://works/smolensk/rules/map_rules.gd")
const Soviet := preload("res://works/smolensk/rules/soviet_rules.gd")
const Axis := preload("res://works/smolensk/rules/axis_rules.gd")
const Reinforcements := preload("res://works/smolensk/rules/reinforcements.gd")
const Options := preload("res://works/smolensk/rules/options.gd")
const Victory := preload("res://works/smolensk/rules/victory.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")

const JUL_15 := "1941-07-15"
const JUL_19 := "1941-07-19"
const JUL_22 := "1941-07-22"
const AUG_01 := "1941-08-01"
const AUG_15 := "1941-08-15"
const AUG_19 := "1941-08-19"


static func run(ctx: Dictionary) -> void:
	var compiled := Rules.compile()
	var expect: Callable = ctx.expect
	expect.call(compiled.ok, "斯摩棱斯克 · 装配 OCS 4.3 作品覆盖层")
	if not compiled.ok:
		return
	var cmp: Callable = ctx.compare
	var work: Dictionary = compiled.value
	var data: Dictionary = work.provides["smolensk.ruleData"].value
	cmp.call(work.workId, "smolensk", "斯摩棱斯克 · 作品 ID")
	cmp.call(work.version, "4.3", "斯摩棱斯克 · 通规版本")
	expect.call(data.is_read_only() and data.map.is_read_only(), "斯摩棱斯克 · 装配后规则数据冻结")
	cmp.call(Compiled.constant(work, "smolensk.supplyCacheInitialPerSide").value.value, 2,
		"斯摩棱斯克 §1.7 · 双方各有两枚补给缓存")
	cmp.call(Compiled.constant(work, "smolensk.breakdownPools").value.value,
		{"axis": [{"ar": 4, "count": 28}, {"ar": 5, "count": 2}],
			"soviet": [{"ar": 2, "count": 6}, {"ar": 3, "count": 2}]},
		"斯摩棱斯克 §1.8a · 按行动值登记拆分池")
	cmp.call(Compiled.constant(work, "smolensk.alarmPool").value.value, {"tank": 3, "militia": 5, "anti_tank": 7},
		"斯摩棱斯克 §2.3a · 警戒单位库存")
	_map(cmp, data, work)
	_soviet(cmp, data, work)
	_axis(cmp, data, work)
	_reinforcements(cmp, data)
	_options(cmp)
	_victory(cmp, data.victory)


static func _map(cmp: Callable, data: Dictionary, work: Dictionary) -> void:
	cmp.call(MapRules.is_swamp(true, false), false, "斯摩棱斯克 §1.1c · 单有符号不算沼泽")
	cmp.call(MapRules.is_swamp(true, true), true, "斯摩棱斯克 §1.1c · 符号加底色为沼泽")
	cmp.call(MapRules.rail_policy(data.map, "axis", JUL_15),
		{"capacity": 0, "usableGauge": "standard", "printedGauge": "broad"}, "斯摩棱斯克 §1.2 · 早期轴军")
	cmp.call(MapRules.rail_policy(data.map, "axis", JUL_19).capacity, 1, "斯摩棱斯克 §1.2 · 轴军增容")
	cmp.call(MapRules.rail_policy(data.map, "soviet", JUL_19),
		{"capacity": 3, "usableGauge": "broad", "printedGauge": "broad"}, "斯摩棱斯克 §1.2 · 苏军增容")
	var entry_l := {"hex": "20.35", "column": 20, "southEdge": false}
	cmp.call(MapRules.source_open(data.map, "soviet", JUL_15, entry_l), true, "斯摩棱斯克 §2.1a · L 开放")
	cmp.call(MapRules.source_open(data.map, "soviet", JUL_19, entry_l), false, "斯摩棱斯克 §2.1a · L 关闭")
	for source: Dictionary in [
		{"hex": "43.01", "column": 43, "southEdge": true},
		{"hex": "44.00", "column": 44, "southEdge": true},
		{"hex": "29.01", "column": 29, "southEdge": true},
		{"hex": "45.01", "column": 45, "southEdge": true},
		{"hex": "20.01", "column": 20, "southEdge": false},
	]:
		var remains: bool = source.column > 44 or not source.southEdge
		cmp.call(MapRules.source_open(data.map, "soviet", AUG_15, source), true,
			"斯摩棱斯克 §2.1a · 关闭前 " + source.hex)
		cmp.call(MapRules.source_open(data.map, "soviet", AUG_19, source), remains,
			"斯摩棱斯克 §2.1a · 关闭时 " + source.hex)
	cmp.call(MapRules.source_open(data.map, "axis", AUG_19, entry_l), true, "斯摩棱斯克 §2.1a · 轴军不关闭")
	var edge := {"sourceSide": "soviet", "side": "axis", "openEdgeSource": true, "operation": "overrun"}
	cmp.call(_veto_code(work, "supplySourceEntry", edge), "smolensk:safe-edge", "斯摩棱斯克 §1.1b · 禁止超越")
	edge.operation = "combat"
	cmp.call(_veto_code(work, "supplySourceEntry", edge), "", "斯摩棱斯克 §1.1b · 允许普通战斗")
	cmp.call(_veto_code(work, "hedgehogReduce", {"printedPermanent": true}), "smolensk:permanent-hedgehog",
		"斯摩棱斯克 §1.3a · 永久环形工事")
	cmp.call(_veto_code(work, "hedgehogBuild", {"side": "axis", "date": JUL_15, "targetLevel": 2}),
		"smolensk:hedgehog-level", "斯摩棱斯克 §1.3b · 环形工事一级封顶")
	cmp.call(_veto_code(work, "offMapAttack", {"offMapBox": true}), "smolensk:off-map-combat",
		"斯摩棱斯克 §1.4 · 地图外盒禁止战斗与轰炸")
	cmp.call(MapRules.air_box_policy(data.map, "axis").rangeCost, 30, "斯摩棱斯克 §1.4a · 轴军离图距离")
	cmp.call(MapRules.air_box_policy(data.map, "soviet").rangeCost, 20, "斯摩棱斯克 §1.4a · 苏军离图距离")
	var box := {"side": "soviet", "groundUnit": true, "ownPhase": true, "phase": "movement",
		"box": "southeast", "openSovietSource": true, "edges": ["south"], "direction": "enter", "useRail": false}
	cmp.call(MapRules.edge_box_move(data.map, box).value, {"mp": 1, "useRailCapacity": false, "stop": true,
		"freeFuelTokens": 0, "traceForUnitsInBox": true, "supplyForUnitsOnMap": false},
		"斯摩棱斯克 §1.4b · 进盒停步")
	box.direction = "exit"
	box.useRail = true
	cmp.call(MapRules.edge_box_move(data.map, box).value, {"mp": 0, "useRailCapacity": true, "stop": false,
		"freeFuelTokens": 1, "traceForUnitsInBox": true, "supplyForUnitsOnMap": false},
		"斯摩棱斯克 §1.4b · 可铁路出盒并免费供油")
	box.phase = "reaction"
	cmp.call(MapRules.edge_box_move(data.map, box).ok, false, "斯摩棱斯克 §1.4b · 反应阶段不得出盒")
	box.phase = "movement"
	box.box = "northeast"
	cmp.call(MapRules.edge_box_move(data.map, box).ok, false, "斯摩棱斯克 §1.4b · 东北盒不连南缘")
	box.edges = ["east"]
	cmp.call(MapRules.edge_box_move(data.map, box).ok, true, "斯摩棱斯克 §1.4b · 东北盒也连东缘")
	box.openSovietSource = false
	cmp.call(MapRules.edge_box_move(data.map, box).ok, false, "斯摩棱斯克 §1.4b · 关闭补给源不能进出盒")
	cmp.call(MapRules.weather(data.map, true, "normal", 1).value,
		{"ground": "good", "air": "normal", "rollUsed": false}, "斯摩棱斯克 §1.5 · 首回合指定天气")
	for die in range(1, 7):
		cmp.call(MapRules.weather(data.map, false, "", die).value.air, "limited" if die == 1 else "normal",
			"斯摩棱斯克 §1.5 · 飞行天气骰 %d" % die)


static func _soviet(cmp: Callable, data: Dictionary, work: Dictionary) -> void:
	var mission := {"side": "soviet", "kind": "hip_shoot", "phase": "movement", "airWeather": "normal"}
	cmp.call(_veto_code(work, "airMission", mission), "smolensk:soviet-hip-shoot", "斯摩棱斯克 §2.2a · 苏军低空突袭")
	mission.kind = "air_drop"
	mission["requiresPlan"] = true
	cmp.call(_veto_code(work, "airMission", mission), "smolensk:soviet-airborne", "斯摩棱斯克 §2.2b · 苏军计划空降")
	mission.requiresPlan = false
	cmp.call(_veto_code(work, "airMission", mission), "", "斯摩棱斯克 §2.2b · 苏军补给空投")
	mission.phase = "exploitation"
	cmp.call(_veto_code(work, "airMission", mission), "smolensk:soviet-air-phase", "斯摩棱斯克 §2.2d · 苏军进击出击")
	mission.side = "axis"
	mission.airWeather = "limited"
	cmp.call(_veto_code(work, "airMission", mission), "smolensk:limited-flight", "斯摩棱斯克 §1.5 · 飞行受限")
	mission.phase = "movement"
	mission.kind = "hip_shoot"
	cmp.call(_veto_code(work, "airMission", mission), "smolensk:limited-flight", "斯摩棱斯克 §3.2a · 轴军天气限制")
	mission.airWeather = "normal"
	cmp.call(_veto_code(work, "airMission", mission), "", "斯摩棱斯克 §3.2a · 轴军晴天可低空突袭")
	cmp.call(Soviet.aircraft_steps("soviet", ["early_sturmovik_one_step"], 2), 1, "斯摩棱斯克 §2.2c · IL.2 上限")
	var stack := [{"id": "inf"}, {"id": "border", "abilities": ["nkvd_border_forced_roll"]}]
	cmp.call(_veto_code(work, "defenderArChoice", {"defenders": stack, "chosenId": "inf"}),
		"smolensk:nkvd-ar", "斯摩棱斯克 §2.3b · 选择边防团")
	cmp.call(Soviet.nkvd_option_override(stack, "border", 2),
		{"losses": 2, "retreat": 0, "ignoreBecauseAttackerRetreated": false}, "斯摩棱斯克 §2.3b · 原始选项点")
	cmp.call(Soviet.nkvd_option_override(stack, "inf", 2), null, "斯摩棱斯克 §2.3b · 仅所选边防团覆盖结果")
	cmp.call(Soviet.frontal_reserve(data.soviet, JUL_22).convertTo, "16-2-5 Mtr Div (107)",
		"斯摩棱斯克 §2.3c · 首批前线预备队转化")
	cmp.call(Soviet.frontal_reserve(data.soviet, AUG_01).sp, 2, "斯摩棱斯克 §2.3c · 第二批前线预备队补给")
	cmp.call(Soviet.frontal_reserve(data.soviet, "1941-09-01").convertFrom, "12-1-4 Mtr Div (103)",
		"斯摩棱斯克 §2.3c · 第三批前线预备队转化")
	cmp.call(Soviet.frontal_reserve(data.soviet, JUL_19), {}, "斯摩棱斯克 §2.3c · 批次不累积")
	cmp.call(_veto_code(work, "barrageStack", {"side": "soviet", "artilleryHexes": ["20.35", "21.34"]}),
		"smolensk:artillery-stack", "斯摩棱斯克 §2.3d · 合并轰炸须同格")
	cmp.call(_veto_code(work, "stratMode", {"side": "soviet", "date": JUL_22}),
		"smolensk:soviet-strat-date", "斯摩棱斯克 §2.3e · 7 月禁战略模式")
	cmp.call(_veto_code(work, "stratMode", {"side": "soviet", "date": AUG_01}), "",
		"斯摩棱斯克 §2.3e · 8 月开放战略模式")
	cmp.call(_veto_code(work, "hedgehogBuild", {"side": "soviet", "date": JUL_22, "targetLevel": 1}),
		"smolensk:soviet-hedgehog-date", "斯摩棱斯克 §2.3e · 7 月禁造环形工事")
	cmp.call(Soviet.mobilization_quota(data.soviet, JUL_15, "30th", 1), 2, "斯摩棱斯克 §2.4 · 名额扣除本日已用")
	cmp.call(Soviet.mobilization_quota(data.soviet, JUL_19, "28th", 0), 5, "斯摩棱斯克 §2.4 · 日期与集团军")
	cmp.call(Soviet.mobilization_plan(data.soviet, JUL_22, "24th", 0, ["d1", "d2"], ["d1"]).value,
		{"releaseIds": ["d1"], "remainingRequired": 1}, "斯摩棱斯克 §2.4 · 名额受剩余师数限制")
	cmp.call(Soviet.mobilization_plan(data.soviet, JUL_22, "24th", 0, ["d1", "d2"], ["d1", "d1"]).ok,
		false, "斯摩棱斯克 §2.4 · 不重复解锁同一师")
	cmp.call(_veto_code(work, "lockedDivision", {"locked": true, "operation": "breakdown"}),
		"smolensk:mobilization-locked", "斯摩棱斯克 §2.4 · 锁定的师不能拆分")


static func _axis(cmp: Callable, data: Dictionary, work: Dictionary) -> void:
	var cities := [
		{"hex": "01.01", "control": "axis", "attackCapable": false, "axisZoc": false, "hasSecurityMarker": false},
		{"hex": "02.01", "control": "axis", "attackCapable": false, "axisZoc": true, "hasSecurityMarker": true},
		{"hex": "03.01", "control": "soviet", "attackCapable": false, "axisZoc": false, "hasSecurityMarker": true}]
	cmp.call(Axis.security_changes(cities, "combat"), {"placeAt": ["01.01"], "removeAt": []},
		"斯摩棱斯克 §3.3b · 战斗阶段只铺治安标记")
	cmp.call(Axis.security_changes(cities, "cleanup"), {"placeAt": ["01.01"], "removeAt": ["02.01", "03.01"]},
		"斯摩棱斯克 §3.3b · 清理时移除合格标记")
	cmp.call(_veto_code(work, "formationConsolidation", {"side": "axis", "multiUnitFormation": true}),
		"smolensk:axis-formation-consolidation", "斯摩棱斯克 §3.3d · 轴军多单位编队不得整编")
	var units := [
		{"id": "g1", "group": "guderian", "multiUnitFormation": true, "hex": "20.22", "eastOfOrsha": true, "boundarySide": "north"},
		{"id": "g2", "group": "guderian", "multiUnitFormation": true, "hex": "30.24", "eastOfOrsha": true, "boundarySide": "north"},
		{"id": "h1", "group": "hoth", "multiUnitFormation": true, "hex": "20.22", "eastOfOrsha": true, "boundarySide": "north"},
		{"id": "g3", "group": "guderian", "multiUnitFormation": true, "hex": "15.24", "eastOfOrsha": false, "boundarySide": "north"},
		{"id": "i1", "group": "guderian", "multiUnitFormation": false, "hex": "20.22"}]
	var adjacent := func(_a: String, _b: String): return false
	cmp.call(Axis.panzer_disorganization(data.axis, AUG_15, true, units, adjacent), ["g1", "g2", "h1"],
		"斯摩棱斯克 §3.4a · 同堆叠与越线同时计算且每个单位一次")
	cmp.call(Axis.panzer_disorganization(data.axis, AUG_19, true, units, adjacent), [],
		"斯摩棱斯克 §3.4a · 19 日起无限制")
	cmp.call(Axis.panzer_supply_split(data.axis, AUG_15, true, 7), {"hoth": 3, "guderian": 4},
		"斯摩棱斯克 §3.4b · 奇数补给归古德里安")
	var payment := {"date": AUG_15, "purpose": "fuel", "supplyGroup": "hoth", "formationGroups": ["guderian"]}
	cmp.call(_veto_code(work, "panzerSupply", payment), "", "斯摩棱斯克 §3.4b · 默认不启用")
	var with_supply: Dictionary = Rules.compile({"panzerSupply": true}).value
	cmp.call(_veto_code(with_supply, "panzerSupply", payment), "smolensk:panzer-supply-group",
		"斯摩棱斯克 §3.4b · 启用后核对受益编队")
	payment.purpose = "other"
	cmp.call(_veto_code(with_supply, "panzerSupply", payment), "", "斯摩棱斯克 §3.4b · 其它用途豁免")
	var build := {"side": "axis", "phase": "movement", "beforeMovement": true, "available": true,
		"axisCombatUnit": true, "kind": "bridge"}
	cmp.call(Axis.construction_plan(build).value, {"facility": "bridge", "costSp": 0,
		"consumeMarker": true, "mobile": false}, "斯摩棱斯克 §3.5 · 免费一次性桥梁")
	build.beforeMovement = false
	cmp.call(Axis.construction_plan(build).ok, false, "斯摩棱斯克 §3.5 · 移动后不能放置")
	cmp.call(Axis.construction_destroyed("soviet", true), true, "斯摩棱斯克 §3.5 · 苏军战斗单位进格摧毁")
	cmp.call(Axis.construction_destroyed("soviet", false), false, "斯摩棱斯克 §3.5 · 非战斗单位不摧毁")


static func _reinforcements(cmp: Callable, data: Dictionary) -> void:
	var early := Reinforcements.variable_arrivals(data.reinforcement, "axis", AUG_15, 8, 10)
	var late := Reinforcements.variable_arrivals(data.reinforcement, "axis", AUG_19, 8, 10)
	cmp.call(early.value, {"sp": 7, "replacements": {"ftr": 1, "tac": 1, "pax": 2, "eq": 1},
		"effectiveReplacementRoll": 10}, "斯摩棱斯克 §1.6b · 前期轴军到货")
	cmp.call(late.value, {"sp": 3, "replacements": {"ftr": 1, "tac": 0, "pax": 1, "eq": 0},
		"effectiveReplacementRoll": 9}, "斯摩棱斯克 §1.6b · Late 列与补员减一")
	for side: String in ["axis", "soviet"]:
		for roll in range(2, 13):
			for date: String in [AUG_15, AUG_19]:
				cmp.call(Reinforcements.variable_arrivals(data.reinforcement, side, date, roll, roll).ok, true,
					"斯摩棱斯克 §1.6b · %s %s 表覆盖骰面 %d" % [side, date, roll])
	cmp.call(Reinforcements.aircraft_replacement("ftr", "F", 0, 2).value,
		{"stepsAfter": 1, "activateOnArrival": true, "canSave": false}, "斯摩棱斯克 §1.6b · 战斗机只恢复一步")
	cmp.call(Reinforcements.aircraft_replacement("eq", "T", 0, 2).ok, false, "斯摩棱斯克 §1.6b · Eq 不补飞机")
	cmp.call(Reinforcements.retained_replacements({"ftr": 1, "tac": 2, "pax": 3, "eq": 4}), {"pax": 3, "eq": 4},
		"斯摩棱斯克 §1.6b · 仅 Pax 和 Eq 可留")
	cmp.call(Reinforcements.arrival_placement(data.map, "axis", "extra-supply", {"byAirTransport": false}),
		false, "斯摩棱斯克 §1.6b · 额外 SP 不能铁路入场")
	var supply_hex := {"openEdgeSource": false, "city": true, "canDetrain": true, "validRailRoute": true,
		"railGauge": "broad", "spAtCityAfter": 1}
	cmp.call(Reinforcements.arrival_placement(data.map, "soviet", "supply", supply_hex), true,
		"斯摩棱斯克 §2.1 · 苏军每个可卸货城市最多 1 SP")
	cmp.call(Reinforcements.arrival_placement(data.map, "axis", "supply", supply_hex), false,
		"斯摩棱斯克 §3.1 · 轴军城市到货须用标准轨")
	cmp.call(Reinforcements.special_replacement(data.reinforcement, "soviet", AUG_15, 3).value,
		{"kind": "division_alarm", "canSave": false, "divisionStepsLostOnReturn": 1}, "斯摩棱斯克 §1.6c · 苏方独立掷表")
	cmp.call(Reinforcements.special_replacement(data.reinforcement, "axis", AUG_15, 5).value.kind, "aufk_krd",
		"斯摩棱斯克 §1.6c · 轴方可补侦察营或摩托车营")
	cmp.call(Reinforcements.special_replacement(data.reinforcement, "axis", AUG_19, 0).value, null,
		"斯摩棱斯克 §1.6c · 19 日停止掷表")
	var dead := [{"id": "good", "side": "soviet", "division": true, "attack": 12, "ar": 2, "ma": 2},
		{"id": "bad", "side": "soviet", "division": true, "attack": 13, "ar": 3, "ma": 3}]
	cmp.call(Reinforcements.special_division_candidates(data.reinforcement, dead), ["good"],
		"斯摩棱斯克 §1.6c · 仅印值符合的师可免费抽取")
	cmp.call(Reinforcements.rebuild_row(data.reinforcement, "axis", "Aufk (Arm Recon) Bn").kind, "special",
		"斯摩棱斯克 §3.3a · 侦察营走专用补员")
	cmp.call(Reinforcements.variable_exit(data.axis, "axis", AUG_19, false, 1).value.formation, "SS-R",
		"斯摩棱斯克 §3.3c · 1 撤走 SS Reich")
	cmp.call(Reinforcements.variable_exit(data.axis, "axis", AUG_19, false, 6).value.formation, "14MTR",
		"斯摩棱斯克 §3.3c · 6 撤走 14 Mtr")
	cmp.call(Reinforcements.variable_exit(data.axis, "axis", AUG_19, false, 4).value.resolved, false,
		"斯摩棱斯克 §3.3c · 后续回合重掷")
	cmp.call(Reinforcements.variable_exit(data.axis, "axis", AUG_19, true, 0).value, null,
		"斯摩棱斯克 §3.3c · 已处理不再掷")
	cmp.call(Reinforcements.random_event(data.axis, "axis", JUL_19, false, 2).value.aircraft, "Bf.110",
		"斯摩棱斯克 §3.6 · 窗口首日飞行事件")
	cmp.call(Reinforcements.random_event(data.axis, "axis", AUG_15, false, 9).value.sp, 2,
		"斯摩棱斯克 §3.6 · 窗口末日补给列车")
	cmp.call(Reinforcements.random_event(data.axis, "axis", AUG_19, false, 5).value, null,
		"斯摩棱斯克 §3.6 · 窗口结束")
	for date: String in ["1941-07-08", "1941-07-12", JUL_15]:
		cmp.call(Reinforcements.random_event(data.axis, "axis", date, true, 0).value.automatic,
			true, "斯摩棱斯克 §4.1b · 自动补给列车 " + date)


static func _options(cmp: Callable) -> void:
	var relief: Dictionary = Rules.compile({"ignoreSovietOperationalLimits": true, "earlyRailRepairRoutes": true}).value
	cmp.call(_veto_code(relief, "stratMode", {"side": "soviet", "date": JUL_15}), "",
		"斯摩棱斯克 §4.1a · 解除苏军作战限制")
	cmp.call(Options.early_repair_assignment("H"), "Mogilev", "斯摩棱斯克 §4.1c · H 到莫吉廖夫")
	cmp.call(Options.early_repair_assignment("J"), "Orsha", "斯摩棱斯克 §4.1c · J 到奥尔沙")
	cmp.call(_veto_code(relief, "railRepairRoute", {"side": "axis", "onAssignedRoute": false, "assignmentComplete": false}),
		"smolensk:early-rail-repair-route", "斯摩棱斯克 §4.1c · 开局离开指定路线")
	cmp.call(Options.initiative_tie_winner(true, 7, 7, "soviet"), "soviet", "斯摩棱斯克 §4.2a · 平手沿用先手")
	cmp.call(Options.initiative_tie_winner(true, 8, 7, "soviet"), "", "斯摩棱斯克 §4.2a · 非平手走通规")
	var inf := {"side": "axis", "branch": "infantry", "division": true, "printedSteps": 4, "steps": 1}
	cmp.call(Options.last_step_strength(true, inf, true), 0.25, "斯摩棱斯克 §4.2b · 末步攻击")
	cmp.call(Options.last_step_strength(true, inf, false), 0.5, "斯摩棱斯克 §4.2b · 末步防御")
	cmp.call(Options.last_step_strength(false, inf, false), null, "斯摩棱斯克 §4.2b · 未启用走通规")
	cmp.call(Options.minimal_fuel_plan(true, "hq").value, {"costTokens": 2, "maMultiplier": 0.25, "expires": "phase-end"},
		"斯摩棱斯克 §4.2c · 2T 与相位末到期")
	var setup := {"used": 5, "parentAlreadyUsed": false, "distance": 2, "counterAvailable": true,
		"parent": {"side": "soviet", "branch": "infantry", "division": true, "printedSteps": 2, "steps": 2}}
	cmp.call(Options.setup_breakdown_plan(true, true, setup).value.parentStepLoss, 1,
		"斯摩棱斯克 §4.3A · 满员二步师也可拆团")
	setup.used = 6
	cmp.call(Options.setup_breakdown_plan(true, true, setup).ok, false, "斯摩棱斯克 §4.3A · 最多六个师")
	cmp.call(Options.setup_motorized_radius(true, true, true), {"anchor": "18.17", "radius": 1},
		"斯摩棱斯克 §4.3B · 1.Mot 初设半径")
	cmp.call(Options.opening_ma_multiplier(true, true, "soviet", true), 0.5, "斯摩棱斯克 · 苏军特定剧本首回合半 MA")
	cmp.call(Rules.compile({"panzerSupply": "yes"}).ok, false, "斯摩棱斯克 · 选项必须以布尔值保存")


static func _victory(cmp: Callable, data: Dictionary) -> void:
	cmp.call(Victory.control_of("", "axis"), "axis", "斯摩棱斯克 §5.0c · 记住最后控制")
	cmp.call(Victory.control_of("soviet", "axis"), "soviet", "斯摩棱斯克 §5.0c · 可攻击单位改变控制")
	var control := {}
	for hexes: Array in data.cities.axis.values():
		for hex: String in hexes:
			control[hex] = "axis"
	for hex: String in data.listedHexes.slice(0, 8):
		control[hex] = "axis"
	cmp.call(Victory.assess(data, "standard", "turn-start", AUG_15, true, control).value.outcome,
		"ongoing", "斯摩棱斯克 §5.0b · 未到提前决胜日")
	cmp.call(Victory.assess(data, "standard", "turn-start", AUG_19, false, control).value.outcome,
		"axis", "斯摩棱斯克 §5.0b · 8 个计分格与城市全控")
	cmp.call(Victory.assess(data, "short", "turn-start", AUG_19, false, control).value.outcome,
		"ongoing", "斯摩棱斯克 §5.0b · 短剧本没有提前决胜")
	cmp.call(Victory.assess(data, "standard", "turn-end", AUG_15, false, control).value.outcome,
		"ongoing", "斯摩棱斯克 §5.0a · 非最终回合")
	control.erase("34.18")
	cmp.call(Victory.assess(data, "standard", "turn-end", AUG_19, true, control).value.outcome,
		"draw", "斯摩棱斯克 §5.0a · 双格城市须全控")
	cmp.call(Victory.assess(data, "intro", "turn-end", JUL_15, true, control).value.grade,
		"major", "斯摩棱斯克 · 入门剧本占双格优先判大胜")
	control.erase("19.28")
	var no_trace := func(_hex: String, _side: String): return false
	cmp.call(Victory.assess(data, "intro", "turn-end", JUL_15, true, control, no_trace).value.grade,
		"minor", "斯摩棱斯克 · 入门剧本断双格抽象补给判小胜")
	var one_trace := func(hex: String, _side: String): return hex == "19.28"
	cmp.call(Victory.assess(data, "intro", "turn-end", JUL_15, true, control, one_trace).value.outcome,
		"soviet", "斯摩棱斯克 · 单格仍可追溯则苏胜")
	control = {}
	for hexes: Array in data.cities.soviet.values():
		for hex: String in hexes:
			control[hex] = "soviet"
	for hex: String in data.shortListedHexes.slice(0, 6):
		control[hex] = "soviet"
	cmp.call(Victory.assess(data, "short", "turn-end", AUG_01, true, control).value.outcome, "soviet",
		"斯摩棱斯克 · 短剧本计分格替换且苏军阈值为 6")
	cmp.call(Victory.assess(data, "standard", "turn-end", AUG_01, true, control).value.outcome, "draw",
		"斯摩棱斯克 · 常规剧本不计入短剧本特有格")


static func _veto_code(work: Dictionary, hook: String, facts: Dictionary) -> String:
	var result := Compiled.veto(work, hook, facts)
	if not result.ok:
		return result.errorCode
	if result.value == null:
		return ""
	return result.value.code
