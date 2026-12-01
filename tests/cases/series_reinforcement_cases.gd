extends RefCounted

## 条款：§13.6、§13.6a–§13.6c — 增援入场判定的通规用例。
## 只喂最小事实字典，不读作品盘面；等距并列与入场回合是本批新加的两处口径。

const Reinforcement := preload("res://scripts/rules/series/reinforcement.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_nearest_edge(expect)
	_test_arrival_turn(expect)
	_test_arrival_facts(expect)
	_test_dump_ids(expect)


static func _test_nearest_edge(expect: Callable) -> void:
	var distances := {"A": 3, "B": 1, "C": 1, "D": 2, "E": 9}
	var open := ["A", "B", "C", "D"]
	expect.call(Reinforcement.nearest_open_edges(open, distances) == ["B", "C"], "并列最近的两格全部给出")
	expect.call(Reinforcement.nearest_open_edge(open, distances) == "B", "单格入口取并列首个")
	expect.call(Reinforcement.nearest_open_edges(["E"], distances) == ["E"], "唯一候选即使是远格也返回")
	expect.call(Reinforcement.nearest_open_edge([], distances) == "", "无候选时给空串")
	expect.call(Reinforcement.nearest_open_edges([], distances).is_empty(), "空候选给空数组")
	## 未列入距离表的格按无穷远处理，不会挤掉有距离的格。
	expect.call(Reinforcement.nearest_open_edges(["Y", "D"], distances) == ["D"], "缺距离的格视为无穷远")


static func _test_arrival_turn(expect: Callable) -> void:
	expect.call(Reinforcement.arrival_turn_ok(3, 3, false), "日程增援在印刷回合可入场")
	expect.call(not Reinforcement.arrival_turn_ok(3, 4, false), "日程增援过了印刷回合就不再来")
	expect.call(not Reinforcement.arrival_turn_ok(3, 2, false), "日程增援不能提前入场")
	expect.call(Reinforcement.arrival_turn_ok(3, 4, true), "可选力量在印刷回合之后仍可入场")
	expect.call(not Reinforcement.arrival_turn_ok(3, 2, true), "可选力量也不能提前")


static func _test_arrival_facts(expect: Callable) -> void:
	expect.call(not Reinforcement.may_delay_arrival(), "玩家不能延迟增援")
	expect.call(Reinforcement.ground_may_overstack(), "地面增援放置时可超堆叠")
	expect.call(Reinforcement.ezoc_entry_ok(false), "地面增援可入敌方 ZOC 格")
	expect.call(not Reinforcement.ezoc_entry_ok(true), "港口入场不豁免敌方 ZOC")
	expect.call(Reinforcement.arrival_mode_ok("reserve"), "预备是主动模式")
	expect.call(not Reinforcement.arrival_mode_ok("dg"), "DG 不是主动模式")
	expect.call(not Reinforcement.arrival_mode_ok(""), "空模式被拒")
	expect.call(Reinforcement.rail_arrival_ok({"rail": true, "controlled": true}), "己方控制铁路格可免登车厢")
	expect.call(not Reinforcement.rail_arrival_ok({"rail": true, "controlled": false}), "未控制的铁路格不行")
	expect.call(Reinforcement.transport_arrival_loaded(true, false), "编内卡车抵达即装载")
	expect.call(not Reinforcement.transport_arrival_loaded(false, false), "非编内且同格无 SP 时不装载")


static func _test_dump_ids(expect: Callable) -> void:
	var ground := Board.dump_id("axis", "A.1")
	expect.call(ground == "axis:hex:A.1", "地面补给点 id 形状")
	var parts := Board.dump_parts(ground)
	expect.call(str(parts.get("location", "")) == "hex", "地面补给点解析为 hex 落点")
	expect.call(str(parts.get("hex", "")) == "A.1", "地面补给点解析出格号")
	var off := Board.dump_id_off_map("soviet", "air-box")
	expect.call(off == "soviet:off-map:air-box", "地图外补给点 id 形状")
	expect.call(str(Board.dump_parts(off).get("location", "")) == "off-map", "地图外补给点解析为 off-map")
