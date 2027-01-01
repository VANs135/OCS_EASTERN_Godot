extends RefCounted

## 斯摩棱斯克会话适配器：同一套 dispatch/view/revision 形状驱动第二作的首批共同动作。

const MatchSession := preload("res://scripts/session/match_session.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	var opened := MatchSession.open(1977, "00-vitebsk")
	expect.call(opened.ok, "会话适配 · 第二作按目录键开局 %s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var view: Dictionary = session.view()
	compare.call(int(view.revision), 0, "会话适配 · 开局修订为零")
	compare.call(str(view.session), "smolensk", "会话适配 · 投影带作品键")
	compare.call(str(view.phase), Phase.AIRCRAFT_REFIT, "会话适配 · 首段来自通规阶段表")
	expect.call((view.commands as Array).has("advance"), "会话适配 · 首批命令含推进")
	expect.call((view.commands as Array).has("hedgehog-work"), "会话适配 · 首批命令含环形工事施工")
	expect.call((view.commands as Array).has("airbase-work"), "会话适配 · 首批命令含空军基地施工")
	expect.call((view.commands as Array).has("dump-blow"), "会话适配 · 首批命令含销毁补给站")
	expect.call((view.commands as Array).has("supply-recover"), "会话适配 · 命令清单含补给恢复结算")
	expect.call((view.commands as Array).has("supply-eat"), "会话适配 · 命令清单含逐单位吃地图")
	expect.call((view.commands as Array).has("extender-collapse"), "会话适配 · 命令清单含延补队崩溃")
	expect.call((view.commands as Array).has("consolidate"), "会话适配 · 首批命令含整编")
	expect.call((view.commands as Array).has("reserve-release"), "会话适配 · 首批命令含释放预备")
	expect.call(session.dispatch({"kind": "nope"}).ok == false, "会话适配 · 未知请求被拒绝")
	expect.call(not session.dispatch({"kind": "command", "revision": 9,
		"action": {"type": "advance"}}).ok, "会话适配 · 过期修订被拒绝")
	var malformed: Dictionary = session.dispatch({"kind": "command", "action": {"type": "combat-roll",
		"attackers": [123], "hex": "19.28"}})
	expect.call(malformed.get("errorCode") == "invalid_command_action", "会话适配 · 拒绝格式错误的参战名单")
	expect.call(session.dispatch({"kind": "command", "action": {"type": "supply-eat",
		"unitIds": [123], "source": "d1"}}).get("errorCode") == "invalid_command_action",
		"会话适配 · 拒绝格式错误的吃地图单位名单")
	expect.call(session.dispatch({"kind": "command", "action": {"type": "extender-collapse",
		"unitId": "e1", "target": 5}}).get("errorCode") == "invalid_command_action",
		"会话适配 · 延补队崩溃落点格式错误被拒绝")
	compare.call(session.revision(), 0, "会话适配 · 拒绝不改修订")

	var advanced: Dictionary = session.dispatch({"kind": "command", "action": {"type": "advance"}})
	expect.call(advanced.ok and str(advanced.value.phase) == Phase.MOVEMENT, "会话适配 · 经同一命令推进阶段")
	compare.call(session.revision(), 1, "会话适配 · 成功命令递增修订")

	var actor := str(advanced.value.actor)
	var dump_id := "%s:hex:05.27" % actor
	session._game.state.dumps[dump_id] = {"side": actor, "location": "hex", "hex": "05.27", "tokens": 8}
	var blew: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "dump-blow", "dumpId": dump_id, "die": 6}})
	expect.call(blew.ok and int(blew.value.dumps[dump_id].tokens) == 0,
		"会话适配 · 经命令销毁补给站并落盘 %s" % blew.get("errorMessage", ""))

	var motor := {}
	for unit: Dictionary in advanced.value.units:
		if str(unit.definitionId) == "ax-motorized-ge-20-mtr-76-mot-inf":
			motor = unit
			break
	expect.call(not motor.is_empty(), "会话适配 · 投影列出可操作单位")
	if motor.is_empty():
		return
	var unit_id := str(motor.id)
	expect.call(session.dispatch({"kind": "command",
		"action": {"type": "flip", "unitId": unit_id}}).ok, "会话适配 · 开拔前翻面")
	var sources: Array = session.payment_sources(unit_id, 1)
	expect.call(not sources.is_empty(), "会话适配 · 供油来源由通规补给网给出")
	if not sources.is_empty():
		expect.call(session.dispatch({"kind": "command",
			"action": {"type": "fuel", "unitId": unit_id,
				"source": str((sources[0] as Dictionary).id)}}).ok, "会话适配 · 经命令付款供油")
	var plan: Dictionary = session.plan(unit_id)
	expect.call(plan.ok and not plan.value.paths.is_empty(), "会话适配 · 预览仍由通规查价")
	var moved: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "move", "unitId": unit_id,
			"target": str(plan.value.paths.keys()[0])}})
	expect.call(moved.ok, "会话适配 · 经命令实际移动 %s" % moved.get("errorMessage", ""))
	if moved.ok:
		var landed := ""
		for unit: Dictionary in moved.value.units:
			if str(unit.id) == unit_id:
				landed = str(unit.hex)
		compare.call(landed, str(plan.value.paths.keys()[0]), "会话适配 · 投影与实盘落位一致")
		compare.call(int(moved.value.revision), session.revision(), "会话适配 · 投影修订与会话一致")
		if not moved.value.moving.is_empty():
			expect.call(session.dispatch({"kind": "command", "action": {"type": "finish-move"}}).ok,
				"会话适配 · 主动结束移动后可执行其他指令")

	session._game.state.phase = Phase.REACTION
	session._game.state.stopped = {}
	session._game.state.phasing = "soviet"
	session._game.state.pending = {}
	session._game.state.outcome = ""
	var reserve_unit: Dictionary = session._game.state.units[unit_id]
	reserve_unit["reserve"] = true
	reserve_unit["released"] = false
	reserve_unit["disorganized"] = false
	reserve_unit["exploit"] = false
	var released: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "reserve-release", "unitId": unit_id}})
	expect.call(released.ok, "会话适配 · 经命令释放预备 %s" % released.get("errorMessage", ""))
	if released.ok:
		var released_unit := {}
		for unit: Dictionary in released.value.units:
			if str(unit.id) == unit_id:
				released_unit = unit
				break
		compare.call(bool(released_unit.get("reserve", true)), false, "会话适配 · 释放预备后投影移除预备")
		compare.call(bool(released_unit.get("released", false)), true, "会话适配 · 释放预备后投影置已释放")

	var game: Object = session._game
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "soviet"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.deadPile = []
	var definitions: Dictionary = game.catalog.groundUnits
	var keep_id := "session-consolidate-keep"
	var remove_id := "session-consolidate-remove"
	for pair: Array in [[keep_id, "su-armor_tk-ru-13-tk-div", 2], [remove_id, "su-armor_tk-ru-14-tk-div", 1]]:
		var definition: Dictionary = definitions[pair[1]]
		var printed := int(definition.get("steps", {}).get("total", 1))
		var raw: Dictionary = definition.get("factors", {}).get("combat", {})
		game.state.units[pair[0]] = {"id": pair[0], "definitionId": pair[1],
			"name": str(definition.get("vassalName", pair[0])), "side": "soviet", "hex": "19.27",
			"kind": "ground", "combat": true, "attackCapable": definition.get("attackCapable", false),
			"bracketed": definition.get("attackValueBracketed", false), "mode": "combat", "moveMode": false,
			"reserve": false, "fueled": false, "formation": "", "ability": definition.get("specialized", []),
			"abilities": definition.get("specialAbilities", []), "printedRe": float(definition.get("reSize", 0)),
			"printedSteps": printed, "steps": int(pair[2]), "stepsLost": printed - int(pair[2]),
			"allowance": float(raw.get("ma", 0)),
			"mobility": definition.get("mobilityByFace", {}).get("combat", "leg"),
			"transportPoints": int(definition.get("noncombatDetails", {}).get("transport", 0)), "cargo": 0}
	var listed: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "consolidate", "unitId": keep_id, "removeId": remove_id}})
	expect.call(listed.ok, "会话适配 · 经命令整编合并 %s" % listed.get("errorMessage", ""))
	if listed.ok:
		expect.call(not game.state.units.has(remove_id), "会话适配 · 整编并入方移除")
		compare.call(int(game.state.units[keep_id].get("steps", 0)), 3, "会话适配 · 整编后步数为三步")
		var projected_steps := -1
		for unit: Dictionary in listed.value.units:
			if str(unit.id) == keep_id:
				projected_steps = int(unit.get("steps", -1))
		compare.call(projected_steps, 3, "会话适配 · 整编结果经投影透出")
		game.state.units.erase(keep_id)
	_series_command_chain(expect, compare)


static func _series_command_chain(expect: Callable, compare: Callable) -> void:
	var opened := MatchSession.open(1977, "01-smolensk-campaign")
	expect.call(opened.ok, "会话适配 · 剧本1可经会话开局")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var game: Object = session._game
	var view: Dictionary = session.view()
	expect.call((view.commands as Array).has("breakout-return"), "会话适配 · 命令表含突围返场落位")
	expect.call((view.commands as Array).has("airdrop-plan"), "会话适配 · 命令表含空投计划")
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state.control.clear()
	game.state["panzerDgResolved"] = {}
	game.state["airDropPlans"] = {}
	game.state["airInterceptions"] = {}
	game.state["breakoutDue"] = []
	game.state["breakoutReturns"] = []
	game.board.date = "1941-07-15"
	game.state.date = "1941-07-15"
	var hex := str(game.board.area.keys()[0])
	var hex_other := hex
	for raw_hex: Variant in game.board.neighbors_of(hex):
		hex_other = str(raw_hex)
		break
	# 专规 3.4a 会话命令
	var panzer_id := ""
	var hoth_id := ""
	for raw_id: Variant in game.catalog.groundUnits.keys():
		var def: Dictionary = game.catalog.groundUnits[raw_id]
		var group := str(def.get("panzerGroup", ""))
		if group == "guderian" and panzer_id == "" and str(def.get("side", "axis")) == "axis":
			panzer_id = str(raw_id)
		elif group == "hoth" and hoth_id == "" and str(def.get("side", "axis")) == "axis":
			hoth_id = str(raw_id)
	expect.call(panzer_id != "" and hoth_id != "", "会话适配 · 数据中找到古德里安与霍特装甲集群单位")
	if panzer_id != "" and hoth_id != "":
		game.state.units["sess-panzer"] = {"id": "sess-panzer", "definitionId": panzer_id,
			"name": "Panzer", "kind": "ground", "side": "axis", "hex": hex, "combat": true,
			"attackCapable": true, "mode": "combat", "moveMode": false, "disorganized": false,
			"steps": 2, "printedSteps": 2, "panzerGroup": "guderian"}
		game.state.units["sess-hoth"] = {"id": "sess-hoth", "definitionId": hoth_id,
			"name": "Hoth Panzer", "kind": "ground", "side": "axis", "hex": hex_other, "combat": true,
			"attackCapable": true, "mode": "combat", "moveMode": false, "disorganized": false,
			"steps": 2, "printedSteps": 2, "panzerGroup": "hoth"}
		var before: int = int(session.revision())
		var dg: Dictionary = session.dispatch({"kind": "command",
			"action": {"type": "panzer-dg", "unitId": "sess-panzer"}})
		expect.call(dg.ok, "会话适配 · 经命令施加装甲集群 DG %s" % dg.get("errorMessage", ""))
		if dg.ok:
			compare.call(session.revision(), before + 1, "会话适配 · panzer-dg 成功后修订递增")
			compare.call(bool(game.state.units["sess-panzer"].get("disorganized", false)), true,
				"会话适配 · panzer-dg 落盘到单位")
	# 通规 14.10b 空投计划（整备阶段登记，绑定具体单位）
	var prior_phase := str(game.state.get("phase", ""))
	game.state["phase"] = "aircraft-refit"
	game.state.units["sess-drop"] = {"id": "sess-drop", "definitionId": "probe", "name": "Drop Unit",
		"kind": "ground", "side": "axis", "hex": hex, "combat": true, "attackCapable": true,
		"mode": "combat", "steps": 2, "printedSteps": 2, "printedRe": 1.0}
	var drop: Dictionary = session.dispatch({"kind": "command",
		"action": {"type": "airdrop-plan", "hex": hex, "unitId": "sess-drop"}})
	expect.call(drop.ok, "会话适配 · 经命令登记空投计划 %s" % drop.get("errorMessage", ""))
	if drop.ok:
		var plan_row: Dictionary = {}
		var raw_rows: Variant = game.state["airDropPlans"].get("axis", [])
		if raw_rows is Array:
			for raw_entry: Variant in raw_rows:
				if raw_entry is Dictionary and str((raw_entry as Dictionary).get("target", "")) == hex:
					plan_row = raw_entry
					break
		compare.call(int(plan_row.get("readyTurn", 0)), int(game.state.get("turn", 1)) + 2,
			"会话适配 · 空投计划登记两回合后可执行")
		compare.call(game.airdrop_ready(hex, "sess-drop"), false, "会话适配 · 刚登记的空投尚未就绪")
	game.state["phase"] = prior_phase
	# 通规 14.5 拦截
	var fighter_id := ""
	var other_id := ""
	for raw_id: Variant in game.catalog.aircraft.keys():
		var def: Dictionary = game.catalog.aircraft[raw_id]
		if str(def.get("aircraftType", "")) == "F" and int(def.get("airCombatRating", 0)) > 0 and fighter_id == "":
			fighter_id = str(raw_id)
		if int(def.get("airCombatRating", 0)) > 0 and other_id == "":
			other_id = str(raw_id)
	expect.call(fighter_id != "" and other_id != "", "会话适配 · 数据含可拦截战斗机与可应战任务机")
	if fighter_id != "" and other_id != "":
		game.state.airBases = [{"hex": hex, "side": "soviet", "level": 1, "kind": "hex"}]
		game.state.units["sess-int"] = {"id": "sess-int", "definitionId": fighter_id,
			"name": "Interceptor", "kind": "aircraft", "side": "soviet", "hex": hex,
			"steps": 2, "reduced": false, "active": true}
		game.state.units["sess-task"] = {"id": "sess-task", "definitionId": other_id,
			"name": "Task Plane", "kind": "aircraft", "side": "axis", "hex": hex,
			"steps": 2, "reduced": false, "active": true}
		var intercepted: Dictionary = session.dispatch({"kind": "command",
			"action": {"type": "air-interception", "interceptorId": "sess-int",
				"defenderId": "sess-task", "missionSide": "axis", "kind": "barrage",
				"planeIds": ["sess-task"], "target": hex}})
		expect.call(intercepted.ok, "会话适配 · 经命令执行空军拦截 %s" % intercepted.get("errorMessage", ""))
		if intercepted.ok:
			compare.call((game.state["airInterceptions"] as Dictionary).size(), 1,
				"会话适配 · 拦截记录写入军盘面")
	# 通规 12.8e 突围返场会话命令
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state["breakoutDue"] = [{"id": "sess-bo", "side": "axis", "name": "Breakout",
		"steps": 3, "printedSteps": 4, "stepsLost": 1, "definitionId": "", "kind": "ground"}]
	var ret_candidates: Array = game.breakout_return_candidates("axis")
	expect.call(not ret_candidates.is_empty(), "会话适配 · 增援阶段有突围返场候选格")
	if not ret_candidates.is_empty():
		var returned: Dictionary = session.dispatch({"kind": "command",
			"action": {"type": "breakout-return", "unitId": "sess-bo", "hex": str(ret_candidates[0])}})
		expect.call(returned.ok, "会话适配 · 经命令完成突围返场落位 %s" % returned.get("errorMessage", ""))
		if returned.ok:
			compare.call(game.state.units.has("sess-bo"), true, "会话适配 · 突围返场单位落盘")
			compare.call((game.state["breakoutDue"] as Array).size(), 0, "会话适配 · 会话派发后清空待返场池")
