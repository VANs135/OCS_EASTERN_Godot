extends RefCounted

## 条款：§13.2a–i 运输点数、§13.5a–c 补员重建、§13.6a–c 增援入场。
## 三个模块都在 `scripts/rules/series`，作品层的运输重打包/补员阶段/增援状态机
## 只注入盘面事实，不再自带第二份判定。

const SeriesTransport := preload("res://scripts/rules/series/transport_points.gd")
const SeriesReplacement := preload("res://scripts/rules/series/replacement.gd")
const SeriesReinforcement := preload("res://scripts/rules/series/reinforcement.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")

const TRANSPORT_PATH := "res://scripts/rules/series/transport_points.gd"
const REPLACEMENT_PATH := "res://scripts/rules/series/replacement.gd"
const REINFORCEMENT_PATH := "res://scripts/rules/series/reinforcement.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_transport_modes_and_cost(expect)
	_test_transport_merge(expect)
	_test_transport_divisions(expect)
	_test_transport_loading(expect)
	_test_phase_transport_limits(expect)
	_test_replacement(expect)
	_test_reinforcement(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("transport.points"), "运输点数已是 L1 能力点")
	expect.call(SeriesRules.RULES.has("replacement"), "补员重建已是 L1 能力点")
	expect.call(SeriesRules.RULES.has("reinforcement"), "增援入场已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["transport.points"].get("source", "")).contains("§13.2"),
		"transport.points 指向 §13.2")
	expect.call(str(SeriesRules.RULES["replacement"].get("source", "")).contains("§13.5"),
		"replacement 指向 §13.5")
	expect.call(str(SeriesRules.RULES["reinforcement"].get("source", "")).contains("§13.6"),
		"reinforcement 指向 §13.6")
	expect.call(FileAccess.get_file_as_string(TRANSPORT_PATH).contains("§13.2f"),
		"运输模块注明 §13.2f 装载条文")
	expect.call(FileAccess.get_file_as_string(REPLACEMENT_PATH).contains("§13.5a"),
		"补员模块注明 §13.5a 重建条文")
	expect.call(FileAccess.get_file_as_string(REINFORCEMENT_PATH).contains("§13.6a"),
		"增援模块注明 §13.6a 港口条文")


static func _test_transport_modes_and_cost(expect: Callable) -> void:
	expect.call(SeriesTransport.allowed_modes(false) == ["movement"], "普通运输点数只有移动模式")
	expect.call(SeriesTransport.allowed_modes(true) == ["movement", "reserve"], "编内卡车可进预备模式")
	expect.call(SeriesTransport.can_enter_mode("reserve", true), "编内卡车进预备合法")
	expect.call(not SeriesTransport.can_enter_mode("reserve", false), "普通运输点数不能进预备")
	expect.call(not SeriesTransport.can_enter_mode("combat", true), "运输点数永远不能进战斗模式")
	expect.call(SeriesTransport.load_unload_mp_cost(45) == 5, "45MA 装载/卸载付 5MP（§13.2f 取整）")
	expect.call(SeriesTransport.load_unload_mp_cost(30) == 3, "30MA 付 3MP")
	expect.call(SeriesTransport.load_unload_mp_cost(0) == 0, "无印值 MA 不收费")
	expect.call(SeriesTransport.merge_mp_cost() == 0, "合并/拆分不消耗 MP（§13.2c）")
	expect.call(SeriesTransport.transport_cost(3) == 3, "铁路/海运费用等于点数规模（§13.2e）")
	expect.call(SeriesTransport.transport_cost(0) == 0, "零点数不收费")
	expect.call(not SeriesTransport.airliftable(false), "普通运输点数不能空运（§13.2e）")
	expect.call(SeriesTransport.airliftable(true), "骡子例外可空运")
	expect.call(SeriesTransport.must_finish_before_others(false), "其他单位未动时必须先走完（§13.2a）")
	expect.call(not SeriesTransport.must_finish_before_others(true), "其他单位已动则不再要求")
	expect.call(not SeriesTransport.may_prepay_combat_supply(), "不能预付战斗/轰炸补给（§13.2a）")
	expect.call(SeriesTransport.captured_may_move_now("movement"), "移动阶段被夺取可立即移动（§13.2i）")
	expect.call(not SeriesTransport.captured_may_move_now("combat"), "战斗阶段夺取要等下一移动阶段")


static func _test_transport_merge(expect: Callable) -> void:
	var left := _transport()
	var right := _transport()
	expect.call(SeriesTransport.mergeable(left, right), "同格同型运输点数可合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"hex": "s12.05"})), "不同格不能合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"allowance": 30})), "不同印值 MA 不能合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"mobility": "track"})), "不同移动类型不能合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"side": "axis"})), "不同方不能合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"isOrganicTruck": true})),
		"编内卡车不能与常规卡车合并（§13.2c）")
	expect.call(not SeriesTransport.mergeable(left, _transport({"isExtender": true})), "延补队不参与合并")
	expect.call(not SeriesTransport.mergeable(left, _transport({"combat": true})), "战斗单位不是运输点数")
	expect.call(SeriesTransport.window_ok("movement", "soviet", "soviet"), "本方移动阶段可重打包")
	expect.call(not SeriesTransport.window_ok("reaction", "soviet", "soviet"), "反应阶段不可重打包")
	expect.call(not SeriesTransport.window_ok("movement", "axis", "soviet"), "非行动方不可重打包")


static func _test_transport_divisions(expect: Callable) -> void:
	var rows := [{"points": 2, "tokens": 3}]
	var keep := [{"points": 1, "tokens": 1}, {"points": 1, "tokens": 2}]
	expect.call(SeriesTransport.divisions_ok(rows, keep), "点数与货载守恒即可拆分")
	expect.call(not SeriesTransport.divisions_ok(rows, [{"points": 1, "tokens": 1}]),
		"拆分后必须保留全部点数与货载")
	expect.call(not SeriesTransport.divisions_ok(rows, [{"points": 2, "tokens": 9}]),
		"货载不得超过点数乘每点容量")
	expect.call(not SeriesTransport.divisions_ok(rows, [{"points": 0, "tokens": 3}]),
		"每一份点数必须为正")
	expect.call(SeriesTransport.divisions_ok(rows, keep, 8), "每点容量可由作品表放宽")


static func _test_transport_loading(expect: Callable) -> void:
	expect.call(SeriesTransport.can_load_here(true), "与补给站同格才可装载（§13.2f）")
	expect.call(not SeriesTransport.can_load_here(false), "无补给站不能装载")
	expect.call(SeriesTransport.can_unload_here({"friendlyCombatUnit": true}), "有友方战斗单位可卸载")
	expect.call(SeriesTransport.can_unload_here({"port": true}), "港口格可卸载")
	expect.call(SeriesTransport.can_unload_here({"airbase": true}), "空军基地格可卸载")
	expect.call(SeriesTransport.can_unload_here({"unloadedDump": true}), "已卸载补给站格可卸载")
	expect.call(not SeriesTransport.can_unload_here({}), "空地支域不能卸载")


static func _test_replacement(expect: Callable) -> void:
	expect.call(SeriesReplacement.stack_re() > 0.24 and SeriesReplacement.stack_re() < 0.26,
		"补员堆叠计 1/4 RE（§13.5）")
	expect.call(is_equal_approx(SeriesReplacement.stack_re(2), 0.5), "两枚补员计 1/2 RE")
	expect.call(not ("combat" in SeriesReplacement.allowed_modes()), "补员永远不能进战斗模式")
	expect.call("movement" in SeriesReplacement.allowed_modes(), "补员可进移动模式")
	expect.call(SeriesReplacement.repl_in_movement_mode("movement"), "补损失要求补员在移动模式")
	expect.call(not SeriesReplacement.repl_in_movement_mode("reserve"), "预备模式补员不能补损失")
	expect.call(SeriesReplacement.is_independent_combat_unit(), "补员是独立战斗单位")
	expect.call(SeriesReplacement.rebuildable({}), "普通单位可重建")
	expect.call(not SeriesReplacement.rebuildable({"noRebuild": true}), "AR 带黄点的单位不可重建（§13.5c）")
	expect.call(not SeriesReplacement.rebuildable({"generic": true}), "通用单位不可重建（§13.5b）")
	expect.call(not SeriesReplacement.rebuildable({"breakdown": true}), "拆分单位不可重建")
	expect.call(SeriesReplacement.rebuild_hex_ok({"replInHex": true, "headquartersMode": "combat",
		"headquartersDistance": 2}), "补员同格、HQ 战斗模式且 2 格内可重建")
	expect.call(not SeriesReplacement.rebuild_hex_ok({"replInHex": true, "headquartersMode": "combat",
		"headquartersDistance": 3}), "指挥部超过 2 格不可重建（§13.5a）")
	expect.call(not SeriesReplacement.rebuild_hex_ok({"replInHex": true, "headquartersMode": "combat",
		"headquartersDistance": 1, "enemyZoc": true}), "敌方 ZOC 格不可重建")
	expect.call(not SeriesReplacement.rebuild_hex_ok({"headquartersMode": "combat",
		"headquartersDistance": 1}), "补员不在同格不可重建")
	expect.call(SeriesReplacement.rebuild_hex_ok({"replInHex": true, "headquartersMode": "dg",
		"headquartersOperational": true, "headquartersDistance": 0}),
		"DG 朝战斗面的指挥部等同具备资格（§5.10e）")
	expect.call(SeriesReplacement.lost_steps_rebuild_needs_stack({"targetInHex": true}),
		"重建有步损的单位须与补员同格（§13.5a-2）")
	expect.call(SeriesReplacement.rebuildable_steps(3, 2) == 2, "重建步数受补员数量限制")
	expect.call(SeriesReplacement.rebuildable_steps(3, 5) == 3, "重建步数不超过缺失步数")
	expect.call(SeriesReplacement.rebuildable_steps(-1, 5) == 0, "无缺失则步数为零")
	expect.call(SeriesReplacement.rebuild_mp_cost() == 0, "重建不消耗 MP（§13.5b）")
	expect.call("combat" in SeriesReplacement.rebuild_modes(), "重建后可选战斗模式")


static func _test_reinforcement(expect: Callable) -> void:
	expect.call(SeriesReinforcement.arrival_mode_ok("combat"), "增援可以以战斗模式进入（§5.3 主动模式）")
	expect.call(SeriesReinforcement.arrival_mode_ok("reserve"), "增援可以以预备模式进入")
	expect.call(not SeriesReinforcement.arrival_mode_ok("dg"), "DG 不是可选模式")
	expect.call(not SeriesReinforcement.arrival_mode_ok("exploitation"), "进击是被动模式")
	var arrival := SeriesReinforcement.aircraft_arrival("s14.03")
	expect.call(str(arrival.get("hex", "")) == "s14.03" and arrival.get("active") == true,
		"飞机在任意友方空军基地以激活状态到达（§13.6）")
	expect.call(SeriesReinforcement.port_placement_ok({"portCapacity": 3, "arrivingCount": 3}),
		"港口容量内可入场")
	expect.call(not SeriesReinforcement.port_placement_ok({"portCapacity": 2, "arrivingCount": 3}),
		"超过港口当前容量不可入场（§13.6a）")
	expect.call(not SeriesReinforcement.port_placement_ok({"portCapacity": 3, "arrivingCount": 1,
		"enemyZoc": true}), "港口格有敌方 ZOC 不可入场")
	expect.call(SeriesReinforcement.ground_may_overstack(), "地面增援放置时可超堆叠")
	expect.call(SeriesReinforcement.aircraft_stack_ok({"airbaseCapacity": 2, "aircraftInHex": 1}),
		"飞机抵达按正常堆叠（§14.2a）")
	expect.call(not SeriesReinforcement.aircraft_stack_ok({"airbaseCapacity": 2, "aircraftInHex": 2}),
		"空军基地已满时飞机不能抵达")
	expect.call(SeriesReinforcement.ezoc_entry_ok(false), "非港口入场可放在敌方 ZOC 内（§13.6b）")
	expect.call(not SeriesReinforcement.ezoc_entry_ok(true), "港口入场仍受 ZOC 限制")
	expect.call(SeriesReinforcement.rail_arrival_ok({"rail": true, "controlled": true}),
		"己方控制铁路格可铁路抵达且免登车厢（§13.3e/§13.6b）")
	expect.call(not SeriesReinforcement.rail_arrival_ok({"rail": true, "controlled": false}),
		"未控制铁路格不可铁路抵达")
	var edges := ["s10.01", "s10.02", "s10.03"]
	var distances := {"s10.01": 4, "s10.02": 2, "s10.03": 6}
	expect.call(SeriesReinforcement.nearest_open_edge(edges, distances) == "s10.02",
		"被阻挡的边缘入场格退到最近的未阻挡格（§13.6b）")
	expect.call(SeriesReinforcement.nearest_open_edge([], distances) == "", "无可用边缘格返回空")
	expect.call(SeriesReinforcement.transport_arrival_loaded(true, false),
		"编内卡车抵达时是装载的（§13.6c）")
	expect.call(not SeriesReinforcement.transport_arrival_loaded(false, false),
		"普通运输点数无同地 SP 时为空载")
	expect.call(SeriesReinforcement.transport_arrival_loaded(false, true),
		"普通运输点数与同回合 SP 同地时可装载抵达")
	expect.call(not SeriesReinforcement.may_delay_arrival(), "增援不能延迟入场（§13.6）")


static func _transport(overrides := {}) -> Dictionary:
	var unit := {"side": "soviet", "hex": "s12.03", "mobility": "wheel", "allowance": 45,
		"transportPoints": 2, "combat": false, "kind": "transport"}
	for key: String in overrides:
		unit[key] = overrides[key]
	return unit
static func _test_phase_transport_limits(expect: Callable) -> void:
	expect.call(SeriesTransport.single_transport_type_ok([], "rail"), "本阶段还没用过运输时铁路合法")
	expect.call(SeriesTransport.single_transport_type_ok(["rail"], "airlift") == false,
		"铁路之后不能在同一阶段接力空运（§4.7d）")
	expect.call(SeriesTransport.single_transport_type_ok(["rail"], "rail"), "同一种运输类型可继续")
	expect.call(SeriesTransport.single_transport_type_ok([], "") == false, "空运输类型不合法")
	expect.call(SeriesTransport.transported_mp_fraction("rail") == 0.5, "铁路运输前可花一半 MA")
	expect.call(SeriesTransport.transported_mp_fraction("airlift") == 0.5, "空运前后可花一半 MA")
	expect.call(SeriesTransport.transported_mp_fraction("alt-landing") == 0.5, "需掷骰的 ALT 登陆后可花一半 MA")
	expect.call(SeriesTransport.transported_mp_fraction("airdrop") == 0.0, "空投阶段不消耗 MP")
	expect.call(SeriesTransport.transported_mp_fraction("sealift") == 0.0, "海运阶段不消耗 MP")
	expect.call(SeriesTransport.transported_mp_fraction("beach-assault") == 0.0, "滩头突击阶段不消耗 MP")
