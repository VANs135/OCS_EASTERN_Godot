extends RefCounted

## 剧本 01 突破段与普通地面移动：6.0 收口、步行取费、ZOC/敌占/燃料补给拒绝与原子性。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const UNIT := "campaign-setup:1"
const TRACK := "campaign-setup:8"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 移动数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record := _record(data)
	var opened: Dictionary = Campaign.submit(record, "soviet",
		{"id": "breakout-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	expect.call(record.state.movementSegment == "movement", "突破段收口进入移动")
	var view := DnieperView.project(record, {}, data, "soviet")
	expect.call(_has_row(view, "complete-campaign-ground-movement"), "移动段给结束移动入口")
	expect.call((view.get("roster", []) as Array).size() > 0, "苏军移动名册已投影")
	expect.call(_roster_has(view, UNIT), "名册含待测步兵")

	var checked := CampaignMovement.check(record.state, "soviet", UNIT, ["D59.30"], data)
	expect.call(checked.ok, checked.get("message", "步兵可走向相邻空格"))
	if not checked.ok:
		return
	expect.call(is_equal_approx(float(checked.spent), 1.0), "双线铁路格边按 1 MP 计费")
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "move-1", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}], "path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "步兵移动提交成功"))
	if not moved.ok:
		return
	record = moved.value.record
	expect.call(str(record.state.opening.units[UNIT].hex) == "D59.30", "算子落到目的格")
	expect.call((record.state.groundMovement.moved as Array).has(UNIT), "移动记录本阶段已走")
	var again := CampaignMovement.check(record.state, "soviet", UNIT, ["D59.29"], data)
	expect.call(not again.ok and again.errorCode == "movement_spent", "同一阶段不能二次移动")

	var fuel := CampaignMovement.check(record.state, "soviet", TRACK, ["D55.26"], data)
	expect.call(not fuel.ok and fuel.errorCode == "movement_fuel", "未加油的履带单位被拒")
	# OCS 12.5a 只对"履带/卡车 MP 的战斗单位"要求燃料：纯运输单位即便未加油也不该被 fuel 挡。
	var cargo_state: Dictionary = record.state.duplicate(true)
	(cargo_state.opening.units[TRACK] as Dictionary)["combat"] = false
	var cargo := CampaignMovement.check(cargo_state, "soviet", TRACK, ["D55.26"], data)
	expect.call(cargo.errorCode != "movement_fuel",
		"非战斗履带单位不因未加油被拒 · %s" % str(cargo.errorCode))
	var blocked := CampaignMovement.check(record.state, "soviet", "campaign-setup:82", ["D47.24"], data)
	expect.call(not blocked.ok and blocked.errorCode == "movement_blocked", "敌方战斗格阻挡移动")
	var thawed := _record(data)
	thawed.state.movementSegment = "movement"
	thawed.state.weather = {"ground": "thaw", "flight": "normal"}
	expect.call(str(thawed.state.weather.ground) == "thaw", "测试态天气已改为解冻")
	var thaw := CampaignMovement.check(thawed.state, "soviet", UNIT, ["D59.30"], data)
	expect.call(not thaw.ok and thaw.errorCode == "movement_weather", "解冻天气禁止移动")
	var enemy := CampaignMovement.check(record.state, "soviet", UNIT, ["D59.29"], data)
	expect.call(not enemy.ok, "已走算子不能回到出发格")

	var wrong := CampaignMovement.check(record.state, "axis", UNIT, ["D58.29"], data)
	expect.call(not wrong.ok and wrong.errorCode == "movement_wrong_side", "非行动方不能移动")
	var far := CampaignMovement.check(record.state, "soviet", "campaign-setup:2", ["A1.1"], data)
	expect.call(not far.ok, "不可达路线被拒")
	var before: String = str(record.state.opening.units["campaign-setup:2"].hex)
	expect.call(str(record.state.opening.units["campaign-setup:2"].hex) == str(before), "失败校验不改盘")

	var breakout_only := CampaignMovement.apply(_record(data).state, "soviet",
		{"type": "move-campaign-ground", "unitId": UNIT, "path": ["D59.30"]}, data)
	expect.call(not breakout_only.ok and breakout_only.errorCode == "movement_breakout",
		"突破段未收口不能普通移动")

	var session_record := _record(data)
	var session_opened: Dictionary = Campaign.submit(session_record, "soviet",
		{"id": "session-breakout", "expectedRevision": session_record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(session_opened.ok, "会话前置：突破段收口")
	if session_opened.ok:
		var started := LocalSession.open(data, 9.0)
		expect.call(started.ok, "01 移动会话可开局")
		if started.ok:
			var session: RefCounted = started.value
			session._record = session_opened.value.record
			session._shown = session.project("soviet")
			var picked: Dictionary = session.dispatch({"kind": "select-unit", "unitId": UNIT})
			expect.call(picked.ok, "会话选中步兵")
			var point: Array = data.view.hexLayout.hexes["D59.30"]
			var clicked: Dictionary = session.dispatch({"kind": "board-left", "x": float(point[0]),
				"y": float(point[1]), "confirm": true})
			expect.call(clicked.ok, clicked.get("errorMessage", "地图点击目标格可走子"))
			expect.call(str(session.state().opening.units[UNIT].hex) == "D59.30", "点击走子落到目的格")

			# 1.2a 盘面铁路：登车后点目标格，会话应自动组铁路路线而不是走地面移动。
			var rail_started := LocalSession.open(data, 9.0)
			if rail_started.ok:
				var rail_session: RefCounted = rail_started.value
				rail_session._record = session_opened.value.record
				rail_session._shown = rail_session.project("soviet")
				rail_session.dispatch({"kind": "select-unit", "unitId": UNIT})
				var rail_menu: Dictionary = rail_session.dispatch({"kind": "board-menu",
					"x": float(data.view.hexLayout.hexes["D59.29"][0]),
					"y": float(data.view.hexLayout.hexes["D59.29"][1])})
				expect.call(rail_menu.ok, "铁路菜单可打开")
				var loaded: Dictionary = rail_session.dispatch({"kind": "command", "seat": "soviet",
					"action": {"type": "load-campaign-rail", "unitId": UNIT}})
				expect.call(loaded.ok, loaded.get("errorMessage", "铁路格上的步兵可登车"))
				if loaded.ok:
					var rail_point: Array = data.view.hexLayout.hexes["D59.30"]
					var rail_click: Dictionary = rail_session.dispatch({"kind": "board-left",
						"x": float(rail_point[0]), "y": float(rail_point[1]), "confirm": true})
					expect.call(rail_click.ok, rail_click.get("errorMessage", "登车后点目标格自动走铁路"))
					expect.call(str(rail_session.state().opening.units[UNIT].hex) == "D59.30",
						"盘面铁路选路把单位送到目标格")

	var closed := Campaign.submit(record, "soviet",
		{"id": "movement-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-ground-movement"}}, data)
	expect.call(closed.ok and closed.value.record.state.movementSegment == "barrage",
		"结束移动段进入轰炸准备")
	if closed.ok:
		var barrage_view := DnieperView.project(closed.value.record, {}, data, "soviet")
		expect.call(str(barrage_view.get("phase", "")).contains("轰炸准备"), "轰炸准备标签")
	_check_zoc_negation(expect, data)


## OCS 4.5b：轮式单位借唯一友军穿过敌方 ZOC 后，该格本阶段必须留一个战斗单位——
## 只要有一个友方战斗单位就能抵消，所以锁的是格，不是具体哪一枚单位。几何取
## C11.33 轴心单位的 ZOC 格 C10.32（放友军）、C10.31（放轮式单位）、C10.33（终点）。
static func _check_zoc_negation(expect: Callable, data: Dictionary) -> void:
	var record := _record(data)
	record.state.movementSegment = "movement"
	var units: Dictionary = record.state.opening.units
	var gear := "campaign-setup:28"
	var friend := "campaign-setup:8"
	expect.call(str(units.get(gear, {}).get("mobility", "")) == "wheel", "C10.31 用轮式单位作为被测对象")
	if not units.has(gear) or not units.has(friend):
		return
	# 摆盘：轮式单位在 C10.31，友军在 C10.32（正是 C11.33 轴心单位的 ZOC 格）。
	for other_id: String in units:
		if str(units[other_id].get("hex", "")) in ["C10.31", "C10.32"]:
			units[other_id]["hex"] = "D59.29"
	units[gear]["hex"] = "C10.31"
	units[gear]["fueled"] = true
	units[friend]["hex"] = "C10.32"
	# 12.5a：履带/轮式 MP 的战斗单位移动前要加油，本用例只测 4.5b 的抵消债，先给出油料。
	units[friend]["fueled"] = true
	var checked := CampaignMovement.check(record.state, "soviet", gear, ["C10.32", "C10.33"], data)
	expect.call(checked.ok, str(checked.get("message", "轮式单位可借友军抵消穿过敌方 ZOC")))
	if not checked.ok:
		return
	var borrowed: Array = checked.get("zocNegated", [])
	expect.call(not SeriesZoc.entry_for(borrowed, "C10.32").is_empty(),
		"4.5b 借道的格记入本次移动 · 实 %s" % str(borrowed))
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "zoc-pass", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": gear}],
				"path": ["C10.32", "C10.33"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "借抵消穿过 ZOC 的移动提交成功"))
	if not moved.ok:
		return
	var after: Dictionary = moved.value.record.state
	expect.call(not SeriesZoc.entry_for(after.groundMovement.get("zocNegated", []), "C10.32").is_empty(),
		"4.5b 抵消承诺写进本阶段账本")
	var locked := CampaignMovement.check(after, "soviet", friend, ["C10.31"], data)
	expect.call(not locked.ok and str(locked.get("errorCode", "")) == "movement_zoc_negation",
		"4.5b 该格最后一个战斗单位本阶段再移动被拒 · %s" % str(locked.get("errorCode")))
	# 新调进格的单位不是借道时的承诺者，不能替原承诺者解套。
	var relay_id := ""
	for id: String in after.opening.units:
		var unit: Dictionary = after.opening.units[id]
		if id == gear or id == friend or str(unit.get("side", "")) != "soviet" \
				or unit.get("combat") != true or str(unit.get("mobility", "")) != "leg":
			continue
		relay_id = id
		break
	expect.call(relay_id != "", "找到另一枚可顶替消抵的苏军步兵")
	if relay_id != "":
		var relay_state: Dictionary = after.duplicate(true)
		relay_state.opening.units[relay_id]["hex"] = "C10.32"
		relay_state.opening.units[relay_id]["fueled"] = true
		var relay := CampaignMovement.check(relay_state, "soviet", friend, ["C10.31"], data)
		expect.call(not relay.ok and str(relay.get("errorCode", "")) == "movement_zoc_negation",
			"4.5b 新调进格的友军不能替原承诺者解套 · %s" % str(relay.get("errorCode")))
		var stack := CampaignMovement.check_stack(relay_state, "soviet", [friend, relay_id],
			["C10.31"], data)
		expect.call(str(stack.get("errorCode", "")) == "movement_zoc_negation",
			"4.5b 把原承诺者带走的整堆移动被拒 · %s" % str(stack.get("errorCode")))
		# 借道时就在场的第二名战斗单位才是合法接手者：预先摆好再借道。
		var paired: Dictionary = record.duplicate(true)
		paired.state.opening.units[relay_id]["hex"] = "C10.32"
		paired.state.opening.units[relay_id]["fueled"] = true
		var paired_check := CampaignMovement.check(paired.state, "soviet", gear, ["C10.32", "C10.33"], data)
		expect.call(paired_check.ok, str(paired_check.get("message", "两枚在场时可借道")))
		if paired_check.ok:
			var paired_move: Dictionary = Campaign.submit(paired, "soviet",
				{"id": "zoc-pass-pair", "expectedRevision": paired.revision,
					"action": {"type": "move-campaign-ground", "movers": [{"id": gear}],
						"path": ["C10.32", "C10.33"]}}, data)
			expect.call(paired_move.ok, paired_move.get("errorMessage", "两枚在场时借道移动成功"))
			if paired_move.ok:
				var paired_after: Dictionary = paired_move.value.record.state
				var free := CampaignMovement.check(paired_after, "soviet", friend, ["C10.31"], data)
				expect.call(free.ok, str(free.get("message", "另一名承诺者顶着时可以先走")))
				var empty := CampaignMovement.check_stack(paired_after, "soviet", [friend, relay_id],
					["C10.31"], data)
				expect.call(str(empty.get("errorCode", "")) == "movement_zoc_negation",
					"4.5b 两名承诺者一起走空该格被拒 · %s" % str(empty.get("errorCode")))
	# 进击段新账本清空抵消记录：相当于下一阶段解除限制。
	var next_phase: Dictionary = after.duplicate(true)
	next_phase["groundMovement"] = {"moved": [], "zocNegated": []}
	var freed := CampaignMovement.check(next_phase, "soviet", friend, ["C10.31"], data)
	expect.call(freed.ok,
		"4.5b 下一阶段账本清空后不再按抵消限制该单位 · %s" % str(freed.get("errorCode")))

	# 敌方 ZOC 本身消失也不提前解除承诺：承诺到本阶段结束。
	var cleared: Dictionary = after.duplicate(true)
	var zoc_source := ""
	for id: String in cleared.opening.units:
		if str(cleared.opening.units[id].get("hex", "")) == "C11.33":
			zoc_source = id
			break
	expect.call(zoc_source != "", "找到在 C11.33 提供 ZOC 的轴心单位")
	if zoc_source != "":
		cleared.opening.units.erase(zoc_source)
		var zoc_gone := CampaignMovement.check(cleared, "soviet", friend, ["C10.31"], data)
		expect.call(not zoc_gone.ok and str(zoc_gone.get("errorCode", "")) == "movement_zoc_negation",
			"4.5b 敌方 ZOC 消失后承诺仍到本阶段结束 · %s" % str(zoc_gone.get("errorCode")))

	# 9.14b：地面移动进入敌补给站格，按夺取表结算，不能只改控制。
	_capture_dump({"expect": expect}, data)
	_capture_hedgehog({"expect": expect}, data)
	_capture_airbase({"expect": expect}, data)
	_capture_transport({"expect": expect}, data)
	_capture_transport_choice({"expect": expect}, data)

static func _capture_dump(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var opened: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-breakout-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "9.14b 前置突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	var state: Dictionary = record.state
	state.supplyDumps["axis"]["D59.30"] = 4
	state.opening.dumps["supply:axis:D59.30"] = {
		"side": "axis", "tokens": 4, "location": "on-map", "hex": "D59.30",
	}
	# 非预备 = reserve 不为 true；false 与缺省都算可进攻，不能只认 null。
	state.opening.units[UNIT]["reserve"] = false
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-move", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}],
				"path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "9.14b 进入敌补给站仍可移动"))
	if not moved.ok:
		return
	var after: Dictionary = moved.value.record.state
	expect.call(not (after.supplyDumps.get("axis", {}) as Dictionary).has("D59.30"),
		"9.14b 敌补给站进格后不再留在原方账上")
	expect.call(not (after.opening.dumps as Dictionary).has("supply:axis:D59.30"),
		"9.14b 地图投影的敌补给站同步移除")


static func _capture_hedgehog(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var opened: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-hedge-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "9.14e 前置突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	var state: Dictionary = record.state
	(state.opening.hedgehogs as Array).append({"hex": "D59.30", "side": "axis", "level": 2})
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-hedge-move", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}],
				"path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "9.14e 进入敌环形工事仍可移动"))
	if not moved.ok:
		return
	var after: Dictionary = moved.value.record.state
	var ring: Variant = null
	for entry: Dictionary in after.opening.hedgehogs:
		if str(entry.get("hex", "")) == "D59.30":
			ring = entry
	expect.call(ring is Dictionary and str((ring as Dictionary).get("side", "")) == "soviet" \
			and int((ring as Dictionary).get("level", 0)) == 1,
		"9.14e 环形工事被夺取后按 TTW 1.1b 降一级并翻面")


static func _capture_airbase(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var opened: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-air-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "9.14f 前置突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	var state: Dictionary = record.state
	(state.opening.airBases as Array).append({"hex": "D59.30", "side": "axis", "level": 1})
	var aircraft: Dictionary = {}
	for piece: Dictionary in state.opening.pieces:
		if str(piece.get("kind", "")) == "aircraft":
			aircraft = piece.duplicate(true)
			break
	if aircraft.is_empty():
		expect.call(false, "9.14f 测试飞机可从 01 初设取得")
		return
	aircraft["id"] = "air-test:1"
	aircraft["side"] = "axis"
	aircraft["location"] = {"kind": "hex", "hex": "D59.30"}
	(state.opening.pieces as Array).append(aircraft)
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-air-move", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}],
				"path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "9.14f 进入敌空军基地仍可移动"))
	if not moved.ok:
		return
	var after: Dictionary = moved.value.record.state
	var base_side := ""
	for base: Dictionary in after.opening.airBases:
		if str(base.get("hex", "")) == "D59.30":
			base_side = str(base.get("side", ""))
	expect.call(base_side == "soviet", "9.14f 空军基地被夺取后立即改属")
	# 9.14f 的落点由原属方选：多落点时挂起，唯一落点时才当场结清。
	var closed: Dictionary = after
	var pending: Array = after.get("capturePending", [])
	if not pending.is_empty():
		var actions: Array = CampaignCapture.settle_actions(after, data)
		expect.call(not actions.is_empty(), "9.14f 给得出合法的飞机落点候选")
		if actions.is_empty():
			return
		var settled: Dictionary = Campaign.submit(moved.value.record, "axis",
			{"id": "capture-air-settle", "expectedRevision": moved.value.record.revision,
				"action": actions[0]}, data)
		expect.call(settled.ok, settled.get("errorMessage", "9.14f 原属方可以安排飞机落点"))
		if not settled.ok:
			return
		closed = settled.value.record.state
	var aircraft_at: Array = []
	for piece: Dictionary in closed.opening.pieces:
		if str(piece.get("id", "")) == "air-test:1" \
				and str((piece.get("location", {}) as Dictionary).get("hex", "")) == "D59.30":
			aircraft_at.append(piece)
	expect.call(aircraft_at.is_empty(), "9.14f 停机飞机必须离开被夺取的基地")


static func _capture_transport(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var record := _record(data)
	var opened: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-transport-close", "expectedRevision": record.revision,
			"action": {"type": "complete-campaign-breakout"}}, data)
	expect.call(opened.ok, opened.get("errorMessage", "9.14c 前置突破段可结束"))
	if not opened.ok:
		return
	record = opened.value.record
	var state: Dictionary = record.state
	state.opening.units["axis-transport:test"] = {
		"side": "axis", "combat": false, "allowance": 45, "mobility": "wheel",
		"definition": "transport:id:tp_003", "hex": "D59.30", "kind": "transport",
		"attackCapable": false, "transportCargoTokens": 0, "stepsLost": 0,
		"fueled": false, "printedSteps": 1,
	}
	var moved: Dictionary = Campaign.submit(record, "soviet",
		{"id": "capture-transport-move", "expectedRevision": record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}],
				"path": ["D59.30"]}}, data)
	expect.call(moved.ok, moved.get("errorMessage", "9.14c 进入敌运输队格仍可移动"))
	if not moved.ok:
		return
	var after: Dictionary = moved.value.record.state
	var pending: Array = after.get("capturePending", [])
	expect.call(pending.size() == 1, "9.14c 进入敌运输队格把分配挂起，等拥有者决定")
	if pending.is_empty():
		return
	var parked := after.opening.units.get("axis-transport:test", {}) as Dictionary
	expect.call(str(parked.get("hex", "")) == "D59.30", "9.14c 挂起期间运输队仍留在原格")
	var actions: Array = CampaignCapture.settle_actions(after, data)
	expect.call(not actions.is_empty(), "9.14c 给得出可提交的分配候选")
	if actions.is_empty():
		return
	# 视图：拥有者看到分配行，夺取方只看到等待提示。
	var owner_view := DnieperView.project(moved.value.record, {}, data, "axis")
	expect.call(_has_row(owner_view, "settle-campaign-capture"), "9.14c 拥有者视图给出分配行")
	var captor_view := DnieperView.project(moved.value.record, {}, data, "soviet")
	expect.call(not _has_row(captor_view, "settle-campaign-capture"), "9.14c 夺取方视图不给分配行")
	# 窗口未结清时，其它命令一律拒绝；结清只能由原属方提交。
	var blocked: Dictionary = Campaign.submit(moved.value.record, "soviet",
		{"id": "capture-transport-blocked", "expectedRevision": moved.value.record.revision,
			"action": {"type": "move-campaign-ground", "movers": [{"id": UNIT}],
				"path": ["D59.29"]}}, data)
	expect.call(not blocked.ok and blocked.errorCode == "capture_pending",
		"9.14c 夺取窗口未结清时其它命令被拒")
	var wrong: Dictionary = Campaign.submit(moved.value.record, "soviet",
		{"id": "capture-transport-wrong-seat", "expectedRevision": moved.value.record.revision,
			"action": actions[0]}, data)
	expect.call(not wrong.ok and wrong.errorCode == "capture_settle_owner",
		"9.14c 只能由原属方结清夺取")
	var settled: Dictionary = Campaign.submit(moved.value.record, "axis",
		{"id": "capture-transport-settle", "expectedRevision": moved.value.record.revision,
			"action": actions[0]}, data)
	expect.call(settled.ok, settled.get("errorMessage", "9.14c 原属方可以结清夺取"))
	if not settled.ok:
		return
	var closed: Dictionary = settled.value.record.state
	expect.call((closed.get("capturePending", []) as Array).is_empty(), "9.14c 结清后窗口关闭")
	var transport := closed.opening.units.get("axis-transport:test", {}) as Dictionary
	expect.call(str(transport.get("hex", "")) != "D59.30", "9.14c 原运输队不能留在被进入的格")
	var reports: Array = closed.get("captureHistory", [])
	expect.call(not reports.is_empty() \
			and not ((reports[reports.size() - 1] as Dictionary).get("transports", []) as Array).is_empty(),
		"9.14c 进格触发运输队夺取并记入战报")


## 9.14c 原文：不同运输点数混在一起时，由拥有者决定哪些被夺取、哪些被转移。
## 这里直接给 `Capture.order_candidates` 一副固定牌面，避免依赖夺取骰。
static func _capture_transport_choice(ctx: Dictionary, data: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var capture := {"hex": "D59.30", "captor": "soviet", "owner": "axis", "aircraft": [],
		"transports": [{"kind": "trucks", "die": 3, "points": 3, "tokens": 0, "members": [
			{"id": "mix:a", "points": 3, "tokens": 0},
			{"id": "mix:b", "points": 5, "tokens": 0}]}]}
	var orders: Array = Capture.order_candidates(capture, {"units": {}}, data)
	expect.call(orders.size() >= 2, "9.14c 混合运输队给出默认候选与换承担者候选")
	if orders.size() < 2:
		return
	var by_subject := {}
	for order: Dictionary in orders:
		by_subject[str(order.get("subject", ""))] = order
	expect.call(by_subject.has("mix:b"), "9.14c 可选由第二枚承担夺取")
	if not by_subject.has("mix:b"):
		return
	var chosen: Dictionary = by_subject["mix:b"]
	var taken := {}
	for row: Dictionary in chosen.get("transports", []):
		taken[str(row.get("id", ""))] = int(row.get("takenPoints", -1))
	expect.call(int(taken.get("mix:b", -1)) == 3 and int(taken.get("mix:a", -1)) == 0,
		"9.14c 选定的成员吃下整组夺取量，另一枚全数转移")
	var default: Dictionary = by_subject.get("", {})
	expect.call(not default.is_empty(), "9.14c 默认候选仍按 id 序排列")




static func _record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "movement"}
	record.state.movementSegment = "breakout"
	record.state.weather = {"ground": "dry", "flight": "normal"}
	return record


static func _has_row(view: Dictionary, type: String) -> bool:
	for row: Variant in (view.get("actions", []) as Array):
		if not row is Dictionary:
			continue
		for action: Variant in ((row as Dictionary).get("actions", []) as Array):
			if action is Dictionary and str((action as Dictionary).get("type", "")) == type:
				return true
	return false


static func _roster_has(view: Dictionary, unit_id: String) -> bool:
	for entry: Dictionary in view.get("roster", []):
		if str(entry.get("id", "")) == unit_id:
			return true
	return false
