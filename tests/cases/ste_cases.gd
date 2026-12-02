extends RefCounted

## TTW 3.6 — 苏军特殊卡车延补队（STE）：只有两枚、不得按 12.7 常规转换运输点数，
## 唯一移动方式是经 Holding Box（取回 → Moving → 清理阶段转 Ready → 移动阶段重新部署），
## 轴心战斗单位进格即刻放回 Moving 区。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Extender := preload("res://works/third-winter/rules/extender.gd")
const TransportPoints := preload("res://scripts/rules/series/transport_points.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const Capture := preload("res://works/third-winter/rules/capture.gd")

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
	expect.call(links.size() == 1 and links[0].get("range") == 20.0 and links[0].get("mobility") == "truck",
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
	var ste_facts := {"side": "soviet", "hex": DEPLOY_HEX, "mobility": "truck", "allowance": 20,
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
	# 12.7d 要求生成时该格能与补给源相连；把该运输点数放到轴心源格上验证通道本身。
	var source_hex := str((bundle.view.supplySources.axis as Array)[0])
	state.units[unit_id]["hex"] = source_hex
	var before := int((state.units[unit_id] as Dictionary).get("allowance", 0))
	var formed: Dictionary = Extender.form(state, "axis", unit_id, bundle)
	expect.call(formed.ok, "12.7d 轴心运输点数可生成延补队 · " + str(formed.get("errorCode", "")))
	if not formed.ok:
		return
	var formed_unit: Dictionary = formed.value.units[unit_id]
	expect.call(formed_unit.get("extender") is Dictionary, "生成后带延补队事实")
	expect.call(int(formed_unit.get("allowance", 0)) == before - Extender.EXTENDER_POINTS,
		"生成扣 5 点运输点数")
	expect.call((formed.value.get("moved", []) as Array).has(unit_id), "生成消耗一半 MA（本阶段已行动）")
	expect.call(Extender.form(formed.value, "axis", unit_id, bundle).get("errorCode") == "extender_moved",
		"同一回合不能重复生成")
	var back_state: Dictionary = _state(bundle, "movement", "axis")
	var back_unit: Dictionary = (back_state.units[unit_id] as Dictionary)
	back_unit["allowance"] = before - Extender.EXTENDER_POINTS
	back_unit["extender"] = {"range": 5, "kind": "truck"}
	var back: Dictionary = Extender.dismantle(back_state, "axis", unit_id, bundle)
	expect.call(back.ok, "12.7f 延补队可翻回运输点数 · " + str(back.get("errorCode", "")))
	if back.ok:
		expect.call(back.value.units[unit_id].get("extender") == null, "翻回后不再带延补队事实")
		expect.call(int(back.value.units[unit_id].get("allowance", 0)) == before, "翻回恢复 5 点")
	var soviet_form: Dictionary = Extender.form(_state(bundle, "movement", "soviet"), "soviet", unit_id, bundle)
	expect.call(soviet_form.get("errorCode") == "extender_forbidden", "3.6 苏军不得生成普通延补队")
	var ste_state := _state(bundle, "movement", "soviet")
	var deployed: Dictionary = Extender.ste_deploy(ste_state, "soviet", STE_ONE, DEPLOY_HEX, bundle)
	if deployed.ok:
		expect.call(Extender.dismantle(deployed.value, "soviet", STE_ONE, bundle).get("errorCode") == "extender_ste",
			"3.6 STE 不能转换为运输点数")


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
