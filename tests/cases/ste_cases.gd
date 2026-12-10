extends RefCounted

## TTW 3.6 — 苏军特殊卡车延补队（STE）：只有两枚、不得按 12.7 常规转换运输点数，
## 唯一移动方式是经 Holding Box（取回 → Moving → 清理阶段转 Ready → 移动阶段重新部署），
## 轴心战斗单位进格即刻放回 Moving 区。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Extender := preload("res://works/third-winter/rules/extender.gd")
const TransportPoints := preload("res://scripts/rules/series/transport_points.gd")
const PrintedTransport := preload("res://works/third-winter/rules/transport_points.gd")
const GroundActivity := preload("res://scripts/rules/series/ground_activity.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const Session := preload("res://scripts/session/local_session.gd")
const OpeningData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")

const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const STE_ONE := "ste:soviet:1"
const STE_TWO := "ste:soviet:2"
const DEPLOY_HEX := "A1.0"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle: Dictionary = _read_json(BUNDLE_REL)
	if bundle.is_empty():
		expect.call(false, "01 初设数据包可读")
		return
	_check_limit(expect, bundle)
	_check_deploy(expect, bundle)
	_check_recall_and_promote(expect, bundle)
	_check_axis_entry(expect, bundle)
	_check_no_conversion(expect, bundle)
	_check_capture(expect, bundle)
	_check_form_and_dismantle(expect, bundle)
	_check_campaign_group(expect, bundle)
	_check_campaign_special(expect)


static func _check_campaign_special(expect: Callable) -> void:
	var bundle := OpeningData.read_for(BUNDLE_REL, "01-dnepr-battles")
	expect.call(bundle.ok, "战役特殊卡车延补队初设可读")
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var state: Dictionary = Campaign.create_record(data.opening, 7, data).value.state
	expect.call(state.opening.units[STE_ONE].hex == "B18.15" and state.steHolding == {STE_TWO: "ready"},
		"印刷格落一枚特殊卡车延补队，另一枚在 Ready")
	state.cursor = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
	state.movementSegment = "movement"
	state.weather = {"ground": "dry"}
	var network := CampaignSupply.network_for(state, data, "soviet")
	network.connect_sources()
	expect.call("B18.15" in network.draw_sources("B18.15", "wheel"), "已接通的特殊延补队在通规补给网成为补给源并结束搜索")
	var projection := DnieperView.project({"state": state, "revision": 0}, {}, data, "soviet")
	var menu := DnieperMenu.build(state, {}, data, "soviet", "B18.15", STE_ONE, 0)
	expect.call(projection.roster.any(func(row: Dictionary) -> bool: return row.id == STE_ONE)
		and menu.any(func(row: Dictionary) -> bool: return row.actions[0].type == CampaignExtenders.RECALL_STE),
		"战役名册可选特殊延补队，右键可取回")
	var recall := Campaign.apply(state, "soviet", {"type": CampaignExtenders.RECALL_STE, "unitId": STE_ONE}, data)
	expect.call(recall.ok and recall.value.steHolding[STE_ONE] == "moving", "战役移动段可取回特殊延补队")
	if not recall.ok:
		return
	var deploy := {"type": CampaignExtenders.DEPLOY_STE, "unitId": STE_ONE, "hex": "B18.15"}
	expect.call(Campaign.apply(recall.value, "soviet", deploy, data).get("errorCode") == "ste_not_ready",
		"同一移动段不能重新部署 Moving 区的特殊延补队")
	state = recall.value
	state.cursor.phase = "cleanup"
	var cleanup := Campaign.apply(state, "soviet", {"type": CampaignCombat.TYPE_CLEANUP_END}, data)
	expect.call(cleanup.ok and cleanup.value.steHolding[STE_ONE] == "ready", "苏军清理把 Moving 转为 Ready")
	if not cleanup.ok:
		return
	state = cleanup.value
	state.cursor = {"phase": "movement", "phasing": "soviet", "first": "soviet"}
	state.movementSegment = "movement"
	var placed := Campaign.apply(state, "soviet", deploy, data)
	expect.call(placed.ok and placed.value.opening.units[STE_ONE].hex == "B18.15", "下一次苏军移动可部署")
	if placed.ok:
		CampaignExtenders.axis_entry(placed.value, "axis", ["B18.15"])
		expect.call(not placed.value.opening.units.has(STE_ONE) and placed.value.steHolding[STE_ONE] == "moving",
			"轴心战斗单位入格后，特殊延补队无复制地回到 Moving")


## 3.6：两枚，且池子里只有未在地图上的那部分。
static func _check_limit(expect: Callable, bundle: Dictionary) -> void:
	expect.call(Extender.ste_limit(bundle) == 2, "3.6 苏军特殊卡车延补队两枚")
	var pool: Dictionary = Extender.ste_pool(_state(bundle, "movement", "soviet"), bundle)
	expect.call(pool.size() == 2 and pool.get(STE_ONE) == "ready" and pool.get(STE_TWO) == "ready",
		"未部署时两枚都在 Holding Box 的 Ready 区")
	expect.call(Extender.ste_may_convert_to_transport("soviet") == false, "3.6 苏军 STE 不能转换为运输点数")
	expect.call(Extender.ste_may_convert_to_transport("axis") == true, "轴心延补队仍按通规 12.7 转换")


## 3.6：Ready 区 → 本方移动阶段可部署到盘上任意格。
static func _check_deploy(expect: Callable, bundle: Dictionary) -> void:
	var state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	expect.call(deployed.ok, "3.6 Ready 区的 STE 可部署 · " + str(deployed.get("errorCode", "")))
	if not deployed.ok:
		return
	var unit: Dictionary = deployed.value.units[STE_ONE]
	expect.call(str(unit.get("hex", "")) == DEPLOY_HEX, "部署后落在指定格")
	expect.call(unit.get("ste") == true and unit.get("extender") is Dictionary, "在地图上的 STE 带延补队事实")
	expect.call(int(unit.get("extender", {}).get("range", 0)) == 20, "3.6 按卡车延补队 20MP 计")
	expect.call(str(deployed.value.steHolding.get(STE_TWO, "")) == "ready", "另一枚仍在 Ready 区")
	expect.call(Extender.ste_deploy(state, "soviet", STE_ONE, "Z99.99", bundle).get("errorCode") == "ste_hex",
		"落点必须是盘上的格")
	var wrong_phase := _state(bundle, "combat", "soviet")
	expect.call(Extender.ste_deploy(wrong_phase, "soviet", STE_ONE, DEPLOY_HEX, bundle).get("errorCode") == "ste_window",
		"非移动阶段不能部署")
	expect.call(Extender.ste_deploy(state, "axis", STE_ONE, DEPLOY_HEX, bundle).get("errorCode") == "ste_window",
		"敌方不能部署本方 STE")

## 12.7 / 13.3c：地图上的 STE 作为卡车延补队进入补给事实。
static func _check_supply(expect: Callable, bundle: Dictionary, units: Dictionary) -> void:
	var links: Array = Extender.ste_links(units, "soviet")
	expect.call(links.size() == 1 and links[0].get("range") == 20.0 and links[0].get("mobility") == "wheel",
		"地图上的 STE 按 20MP 卡车延补队参与 trace")
	var position: Dictionary = SupplyPosition.position(units, {}, "soviet", bundle)
	var found := false
	for link: Dictionary in position.get("extenders", []):
		if str(link.get("hex", "")) == DEPLOY_HEX:
			found = true
	expect.call(found, "补给事实把 STE 收进延补队列表")


## 3.6：取回 Moving 区，清理阶段转 Ready，之后才能重新部署。
static func _check_recall_and_promote(expect: Callable, bundle: Dictionary) -> void:
	var state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	if not deployed.ok:
		expect.call(false, "取回用例需要先部署成功")
		return
	_check_supply(expect, bundle, deployed.value.units)
	var recalled: Dictionary = Extender.ste_recall(deployed.value, "soviet", STE_ONE, bundle)
	expect.call(recalled.ok, "3.6 移动阶段可把 STE 取回 Holding Box · " + str(recalled.get("errorCode", "")))
	if not recalled.ok:
		return
	expect.call(not recalled.value.units.has(STE_ONE), "取回后离开地图")
	expect.call(str(recalled.value.steHolding.get(STE_ONE, "")) == "moving", "取回后进 Moving 区")
	expect.call(Extender.ste_deploy(recalled.value, "soviet", STE_ONE, DEPLOY_HEX, bundle).get("errorCode") == "ste_not_ready",
		"Moving 区的 STE 当回合不能重新部署")
	var promote_state: Dictionary = recalled.value.duplicate(true)
	promote_state["cursor"] = (promote_state.cursor as Dictionary).duplicate()
	promote_state.cursor["phase"] = "cleanup"
	var promoted: Dictionary = Extender.ste_promote(promote_state, "soviet", bundle)
	expect.call(promoted.ok, "3.6 清理阶段把 Moving 区转入 Ready · " + str(promoted.get("errorCode", "")))
	if not promoted.ok:
		return
	expect.call(str(promoted.value.steHolding.get(STE_ONE, "")) == "ready", "清理后回到 Ready 区")
	expect.call(Extender.ste_promote(_state(bundle, "movement", "soviet"), "soviet", bundle).get("errorCode") == "ste_window",
		"非清理阶段不能转 Ready")
	var redeploy_state: Dictionary = promoted.value.duplicate(true)
	redeploy_state["cursor"] = (redeploy_state.cursor as Dictionary).duplicate()
	redeploy_state.cursor["phase"] = "movement"
	var redeployed: Dictionary = Extender.ste_deploy(redeploy_state, "soviet", STE_ONE, "A2.16", bundle)
	expect.call(redeployed.ok, "下一阶段可重新部署到别的格 · " + str(redeployed.get("errorCode", "")))


## 3.6：轴心战斗单位进格即刻放回 Moving 区，不分阶段。
static func _check_axis_entry(expect: Callable, bundle: Dictionary) -> void:
	var state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	if not deployed.ok:
		expect.call(false, "轴心进格用例需要先部署成功")
		return
	var entered: Dictionary = Extender.ste_axis_entry(deployed.value, "soviet", DEPLOY_HEX, bundle)
	expect.call(entered.ok, "3.6 轴心进格把 STE 放回 Moving 区 · " + str(entered.get("errorCode", "")))
	if not entered.ok:
		return
	expect.call(not entered.value.units.has(STE_ONE), "进格后 STE 离开地图")
	expect.call(str(entered.value.steHolding.get(STE_ONE, "")) == "moving", "进格后进 Moving 区")
	expect.call(Extender.ste_axis_entry(deployed.value, "soviet", "A2.16", bundle).get("errorCode") == "ste_none",
		"空格没有 STE 时拒绝")


## 12.7a / 3.6：STE 不能当运输点数合并，苏军没有转换通道。
static func _check_no_conversion(expect: Callable, bundle: Dictionary) -> void:
	var ste_facts := {"side": "soviet", "hex": DEPLOY_HEX, "mobility": "wheel", "allowance": 20,
		"isOrganicTruck": false, "isExtender": true, "combat": false}
	expect.call(TransportPoints.mergeable(ste_facts, ste_facts) == false, "3.6 STE 不能与运输点数合并")


## 3.6：进格夺取不把 STE 当运输队夺取，而是回箱。
static func _check_capture(expect: Callable, bundle: Dictionary) -> void:
	var state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	if not deployed.ok:
		expect.call(false, "夺取用例需要先部署成功")
		return
	var attacker := ""
	for id: String in deployed.value.units:
		var unit: Dictionary = deployed.value.units[id]
		if str(unit.get("side", "")) == "axis" and unit.get("attackCapable") == true \
				and unit.get("reserve") == null:
			attacker = id
			break
	if attacker == "":
		expect.call(false, "01 包里有可进攻的轴心单位")
		return
	var moved_state: Dictionary = deployed.value.duplicate(true)
	moved_state.units[attacker] = (moved_state.units[attacker] as Dictionary).duplicate(true)
	moved_state.units[attacker]["hex"] = DEPLOY_HEX
	var captured: Dictionary = Capture.resolve_entry(moved_state, "axis", DEPLOY_HEX, [attacker], bundle)
	expect.call(captured.ok, "轴心战斗单位进入含 STE 的格可结算 · " + str(captured.get("errorCode", "")))
	if not captured.ok:
		return
	expect.call(not captured.value.units.has(STE_ONE), "3.6 被进格的 STE 离开地图")
	expect.call(str(captured.value.steHolding.get(STE_ONE, "")) == "moving", "被进格的 STE 进 Moving 区")
	expect.call(captured.value.get("capture") == null, "STE 不进夺取窗口、不掷夺取骰")


## 12.7d–f：轴心运输点数可生成延补队，翻回后点数复原；苏军与 STE 走 3.6 的例外。
static func _check_form_and_dismantle(expect: Callable, bundle: Dictionary) -> void:
	var unit_id := "01-fixed-transport:13"
	var state := _state(bundle, "movement", "axis")
	var source_hex := str((bundle.view.supplySources.axis as Array)[0])
	state.units[unit_id]["hex"] = source_hex
	expect.call(PrintedTransport.points(state.units[unit_id], bundle) == 1 and state.units[unit_id].allowance == 10,
		"01 实库 1 点马车的点数与印刷 MA 分开读取")
	var before := state.duplicate(true)
	var short := Extender.form(state, "axis", unit_id, bundle)
	expect.call(short.get("errorCode") == "extender_points" and state == before,
		"12.7d 一点马车即使有 10 MA 也不能单独翻面")
	_check_printed_flip(expect, bundle, state, unit_id, "tp_004", 10, 10)
	_check_printed_flip(expect, bundle, state, unit_id, "tp_007", 45, 20)
	var soviet_form: Dictionary = Extender.form(_state(bundle, "movement", "soviet"), "soviet", unit_id, bundle)
	expect.call(soviet_form.get("errorCode") == "extender_forbidden", "3.6 苏军不得生成普通延补队")
	var ste_state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(ste_state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	if deployed.ok:
		expect.call(Extender.dismantle(deployed.value, "soviet", STE_ONE, bundle).get("errorCode") == "extender_ste",
			"3.6 STE 不能转换为运输点数")


static func _check_printed_flip(expect: Callable, bundle: Dictionary, state: Dictionary, unit_id: String,
		counter: String, ma: int, reach: int) -> void:
	var sample := state.duplicate(true)
	var key := "transport:id:" + counter
	var definition: Dictionary = bundle.view.catalog.definitions[key]
	var face: String = definition.extenderProfile.face
	var image_root := str(bundle.view.model.imageDirectory)
	var profile: Dictionary = definition.moveProfile
	var unit: Dictionary = sample.units[unit_id]
	unit.merge({"definition": key, "mobility": profile.mobility, "allowance": profile.allowance}, true)
	expect.call(FileAccess.file_exists(image_root.path_join(definition.faces.combat))
		and FileAccess.file_exists(image_root.path_join(face)), counter + " 算子正反面齐全")
	var loaded := sample.duplicate(true)
	loaded.units[unit_id].transportCargoTokens = 1
	expect.call(Extender.form(loaded, "axis", unit_id, bundle).get("errorCode") == "extender_cargo",
		counter + " 载货时拒绝翻面")
	var spent := sample.duplicate(true)
	spent["groundActivity"] = GroundActivity.activity_snapshot(spent)
	spent.groundActivity.spent[unit_id] = float(ma) / 2.0 + 1.0
	expect.call(Extender.form(spent, "axis", unit_id, bundle).get("errorCode") == "extender_mp",
		counter + " 剩余 MP 不足一半时拒绝翻面")
	var before := sample.duplicate(true)
	var formed := Extender.form(sample, "axis", unit_id, bundle)
	expect.call(formed.ok and sample == before, counter + " 可翻为延补队，输入盘面无变化")
	if not formed.ok:
		return
	var converted: Dictionary = formed.value.units[unit_id]
	expect.call(converted.extender.range == reach and converted.extender.kind == profile.mobility,
		counter + " 延补队投递距离和类型读取实印反面")
	expect.call(converted.allowance == ma and PrintedTransport.points(converted, bundle) == 5
		and formed.value.groundActivity.spent[unit_id] == float(ma) / 2.0
		and not GroundActivity.can_move(converted, "movement"), counter + " 记录半数 MP，保留 5 点印值与 MA")
	expect.call(Extender.form(formed.value, "axis", unit_id, bundle).get("errorCode") == "extender_already_formed",
		counter + " 已翻面的算子不能再组成延补队")
	var fresh_phase: Dictionary = formed.value.duplicate(true)
	fresh_phase.cursor.turn += 1
	var back := Extender.dismantle(fresh_phase, "axis", unit_id, bundle)
	expect.call(back.ok, counter + " 后续移动阶段可翻回运输面")
	if back.ok:
		var transport: Dictionary = back.value.units[unit_id]
		expect.call(transport.get("extender") == null and transport.allowance == ma
			and PrintedTransport.points(transport, bundle) == 5 and GroundActivity.can_move(transport, "movement")
			and back.value.groundActivity.spent[unit_id] == float(ma) / 2.0,
			counter + " 翻回仍为 5 点运输算子，可用剩余半数 MP")


static func _check_campaign_group(expect: Callable, bundle: Dictionary) -> void:
	var created := Campaign.create_record(bundle.opening.duplicate(true), 2.0, bundle)
	expect.call(created.ok, "战役能建立含印刷延补队定义的权威记录")
	if not created.ok:
		return
	var record: Dictionary = created.value
	var state: Dictionary = record.state
	state.cursor = {"phase": "movement", "phasing": "axis", "first": "axis"}
	state.movementSegment = "movement"
	state.groundMovement = {"moved": [], "zocNegated": [], "origins": {}}
	state.weather = {"ground": "dry"}
	var home := str((bundle.view.supplySources.axis as Array)[0])
	var units: Dictionary = state.opening.units
	var wagon: Dictionary = units["01-fixed-transport:13"]
	var ids := []
	for n in 5:
		var id := "ext-test:%d" % n
		ids.append(id)
		units[id] = wagon.duplicate(true)
		units[id].hex = home
	var occupied_stock := state.duplicate(true)
	var spare: Dictionary = wagon.duplicate(true)
	spare.merge({"definition": "transport:id:tp_004", "hex": home}, true)
	occupied_stock.opening.units["ext-test:stock"] = spare
	var permitted := CampaignExtenders.apply(occupied_stock, "axis", {"type": CampaignExtenders.FORM,
		"unitIds": ids}, bundle)
	expect.call(permitted.ok and permitted.value.opening.units.has("ext-test:stock")
		and permitted.value.opening.units[ids[0]].get("extender") is Dictionary,
		"已有一枚同面值算子时仍可用另五个已给点数组成延补队")
	var mixed := state.duplicate(true)
	mixed.opening.units[ids[4]].merge({"definition": "transport:id:tp_003", "mobility": "wheel", "allowance": 45}, true)
	var rejected_mixed := CampaignExtenders.apply(mixed, "axis", {"type": CampaignExtenders.FORM, "unitIds": ids}, bundle)
	expect.call(rejected_mixed.get("errorCode") == "extender_group", "同格凑够 5 点但混有不同类型时仍拒绝")
	var movers := bundle.view.mapGraph.neighbors.get(home, []) as Array
	var start := ""
	for near: String in movers:
		units[ids[0]].hex = near
		var checked := CampaignMovement.check(state, "axis", ids[0], [home], bundle)
		if checked.ok and not checked.stopped and checked.spent <= 5.0:
			start = near
			break
	expect.call(not start.is_empty(), "真实图拓扑存在可在半数 MA 内移动到供给源的会合路线")
	if start.is_empty():
		return
	var opened := Session.resume(bundle, record)
	expect.call(opened.ok, "本地会话能载入战役移动窗口")
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var rejected: Dictionary = session.dispatch({"kind": "command", "revision": 0, "action": {
		"type": CampaignExtenders.FORM, "unitIds": ids}})
	expect.call(not rejected.ok and rejected.get("errorCode") == "extender_group" and session.revision() == 0,
		"不同格未完成会合时拒绝，修订号未变")
	var arrival: Dictionary = session.dispatch({"kind": "command", "revision": 0, "action": {
		"type": CampaignMovement.TYPE_MOVE, "unitId": ids[0], "path": [home]}})
	expect.call(arrival.ok, "战役会话从相邻格移动运输算子到会合格")
	if not arrival.ok:
		return
	var travel: float = float(session.state().groundMovement.transportSpent[ids[0]])
	expect.call(travel > 0.0 and travel <= 5.0, "会合消耗写入逐枚运输移动账本")
	var selected: Dictionary = session.dispatch({"kind": "select-unit", "unitId": ids[0]})
	var action := _find_campaign_action(selected, CampaignExtenders.FORM)
	expect.call(not action.is_empty(), "运输算子选择后，移动菜单提供 5 点合组")
	if action.is_empty():
		return
	var formed: Dictionary = session.dispatch({"kind": "apply", "key": action.key, "revision": session.revision()})
	expect.call(formed.ok, "从正式菜单提交合组")
	if not formed.ok:
		return
	var host: Dictionary = session.state().opening.units[ids[0]]
	expect.call(host.extender.range == 10 and host.extender.members.size() == 5
		and not session.state().opening.units.has(ids[1])
		and session.state().groundMovement.transportSpent[ids[0]] == travel + 5.0,
		"合组使用一个实印延补队面，保留原算子明细与已付 MP")
	var early: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(), "action": {
		"type": CampaignExtenders.DISMANTLE, "unitId": ids[0]}})
	expect.call(not early.ok and early.get("errorCode") == "extender_mp", "本阶段剩余不足时不能立刻翻回")
	var next: Dictionary = session.record().duplicate(true)
	next.state.turn += 1
	next.state.groundMovement = {"moved": [], "zocNegated": [], "origins": {}}
	var continued := Session.resume(bundle, next)
	expect.call(continued.ok, "含合组明细的权威记录可以载入下一移动阶段")
	if not continued.ok:
		return
	session = continued.value
	selected = session.dispatch({"kind": "select-unit", "unitId": ids[0]})
	action = _find_campaign_action(selected, CampaignExtenders.DISMANTLE)
	expect.call(not action.is_empty(), "延补队被选中后显示翻回运输面")
	if action.is_empty():
		return
	var back: Dictionary = session.dispatch({"kind": "apply", "key": action.key, "revision": session.revision()})
	expect.call(back.ok and session.state().opening.units[ids[1]].hex == home
		and session.state().groundMovement.transportSpent[ids[1]] == 5.0,
		"从正式菜单翻回，恢复原运输算子并各扣半数 MA")
	if not back.ok:
		return
	for id: String in [ids[0], ids[1]]:
		var moved: Dictionary = session.dispatch({"kind": "command", "revision": session.revision(), "action": {
			"type": CampaignMovement.TYPE_MOVE, "unitId": id, "path": [start]}})
		expect.call(moved.ok and session.state().opening.units[id].hex == start,
			"原运输算子可各用剩余 MP 移动 · " + id)


static func _find_campaign_action(view: Dictionary, kind: String) -> Dictionary:
	if view.ok:
		for row: Dictionary in view.value.get("actions", []):
			for action: Dictionary in row.get("actions", []):
				if action.get("type") == kind:
					return row
	return {}


static func _state(bundle: Dictionary, phase: String, phasing: String) -> Dictionary:
	return {
		"kind": "playing",
		"turn": {"number": 1, "weather": {"ground": "freeze"},
			"step": {"kind": "player-turn", "first": "soviet", "retention": "soviet"}},
		"cursor": {"turn": 1, "first": "soviet", "phasing": phasing, "phase": phase,
			"retention": "soviet"},
		"units": bundle.get("opening", {}).get("units", {}).duplicate(true),
		"dumps": bundle.get("opening", {}).get("dumps", {}).duplicate(true),
		"pieces": bundle.get("opening", {}).get("pieces", []).duplicate(true),
		"railControl": bundle.get("opening", {}).get("railControl", {}).duplicate(true),
		"moved": [], "combat": null, "combatTargets": [], "barrage": null,
		"captureHistory": [],
	}


static func _read_json(relative: String) -> Dictionary:
	var read: Dictionary = JsonFile.read(relative)
	return read.value.document if read.ok else {}
