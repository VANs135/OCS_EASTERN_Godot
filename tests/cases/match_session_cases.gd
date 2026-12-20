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
	expect.call((view.commands as Array).has("reserve-release"), "会话适配 · 首批命令含释放预备")
	expect.call(session.dispatch({"kind": "nope"}).ok == false, "会话适配 · 未知请求被拒绝")
	expect.call(not session.dispatch({"kind": "command", "revision": 9,
		"action": {"type": "advance"}}).ok, "会话适配 · 过期修订被拒绝")
	var malformed: Dictionary = session.dispatch({"kind": "command", "action": {"type": "combat-roll",
		"attackers": [123], "hex": "19.28"}})
	expect.call(malformed.get("errorCode") == "invalid_command_action", "会话适配 · 拒绝格式错误的参战名单")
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

	session._game.state.phase = Phase.REACTION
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
