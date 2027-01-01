extends RefCounted

## #240 联动盘面地面战斗链（§9 九步 / §8.1 突袭）的用例。
##
## 断言只锁「合并层组装是否与 L1 判据对得上」，不复刻 L1 的九步算法（那些在 L1 用例里）：
## ① 三作战斗地形注入包与定义表真的到了运行层、并且不进存档；
## ② 印面两方言（第三冬扁平 / TFB 与克里米亚 `front.A`）都能算出战力，炮兵与 HQ 不作攻方；
## ③ 宣布→预览→选地形→掷骰→结算整链在真实接线上跑通，且 `attacked`/`lastAttack`/`pending`
##    这些「阶段窗口」状态真的落到合并盘面上；
## ④ 同格同阶段不能打第二次，换阶段窗口重开；
## ⑤ 存档只存小状态（战斗地形表随开局重注入）。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const Combat := preload("res://works/linked-campaigns/runtime/merged_combat.gd")
const Campaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")
const Save := preload("res://works/linked-campaigns/runtime/merged_save.gd")
const MergedPhase := preload("res://works/linked-campaigns/rules/merged_phase.gd")
const MergedBarrage := preload("res://works/linked-campaigns/runtime/merged_barrage.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")

const MAP_ID := "tfb-ttw"
const OPENING_ID := "september"
const SEED := 4321


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Setup.open_merged(MAP_ID, OPENING_ID, SEED)
	expect.call(opened.ok, "合并初设可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value

	_check_injection(expect, game)
	_check_printed_faces(expect, game)
	var engagement := _find_engagement(game)
	expect.call(not engagement.is_empty(), "9/26 开局能找到一条真实接线的交战")
	if engagement.is_empty():
		return
	_check_targets(expect, game, engagement)
	_check_full_chain(expect, game, engagement)
	_check_window(expect, game, engagement)
	_check_losses(expect, game)
	_check_resolve(expect, game)
	_check_dialogs(expect, game)
	_check_internal_stocks(expect, game)
	_check_barrage(expect, game)
	_check_save(expect, game)


## 把残留的撤退/推进待办按合法动作收尾：L1 在有未完成战果流程时拒绝再宣布新战斗，
## 用例连着打两场就必须先把上一场收干净。撤退路线取 `pending.routes` 首条、推进按空名单结束。
static func _drain(game: Dictionary, side: String) -> void:
	for _guard in range(8):
		var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
		if pending.is_empty():
			return
		var routes: Array = pending.get("routes", []) if pending.get("routes") is Array else []
		if not routes.is_empty():
			Combat.choose_retreat_path(game, side, {"path": routes[0]})
			continue
		if pending.has("advance"):
			Combat.advance(game, side, {"unitIds": []})
			continue
		return

## 战果选项两段（#243）：`roll_only` 只掷骰、把 §9.9 的 o# 清单交出来，`finish` 只结算。
## 这是面板「掷骰后逐项选战果」的地基：玩家先看结果码，再决定双方各吃几步选项损失。
static func _check_losses(expect: Callable, game: Dictionary) -> void:
	var side := Campaign.phase_actor(game)
	if side == "":
		expect.call(false, "选项损失检查前应有合法行动方")
		return
	var rows := Combat.targets(game, side)
	if rows.is_empty():
		expect.call(false, "选项损失检查前应有可打目标格")
		return
	var target := str((rows[0] as Dictionary).get("hex", ""))
	var rolled := Combat.roll_only(game, side, target)
	expect.call(rolled.ok, "掷骰段单独跑通（%s）" % str(rolled.get("errorMessage", "")))
	if not rolled.ok:
		return
	var value: Dictionary = rolled.value if rolled.value is Dictionary else {}
	var options: Dictionary = value.get("options", {}) if value.get("options") is Dictionary else {}
	var atk: Dictionary = options.get("attacker", {}) if options.get("attacker") is Dictionary else {}
	var dfn: Dictionary = options.get("defender", {}) if options.get("defender") is Dictionary else {}
	expect.call(str(value.get("code", "")) != "", "掷骰段返回战果码（%s）" % str(value.get("code", "")))
	expect.call(atk.has("max") and dfn.has("max"), "掷骰段返回双方选项上限（§9.9）")
	expect.call(int(atk.get("max", -1)) <= int(atk.get("option", 0)),
		"攻方选项上限不超过印面 o#（o%d / max %d）" % [int(atk.get("option", 0)), int(atk.get("max", -1))])
	expect.call(int(dfn.get("max", -1)) <= int(dfn.get("option", 0)),
		"守方选项上限不超过印面 o#（o%d / max %d）" % [int(dfn.get("option", 0)), int(dfn.get("max", -1))])
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	expect.call(pending.has("attacker") and pending.has("defender") and not pending.has("routes"),
		"掷骰段只留战果、不排撤退队列")
	var over := Combat.finish(game, side, target, {"attackingLosses": int(atk.get("option", 0)) + 5})
	expect.call(not over.ok, "选项损失超上限被拒（%s）" % str(over.get("errorCode", "")))
	var zero := Combat.finish(game, side, target, {})
	expect.call(zero.ok, "结算段对已掷出的战果收口（%s）" % str(zero.get("errorMessage", "")))
	if not zero.ok:
		return
	var after: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	expect.call(not after.has("attacker"), "结算后战果从 pending 摘除")
	var empty := Combat.finish(game, side, target, {})
	expect.call(not empty.ok, "无战果时结算段被拒，不静默成功")
	_drain(game, side)

## 「解算」按钮那条整链（#242）：宣告 → 选地形 → 掷骰 → 结算一步走完，落盘且 §9.1 生效。
static func _check_resolve(expect: Callable, game: Dictionary) -> void:
	var side := Campaign.phase_actor(game)
	if side == "":
		expect.call(false, "解算前应有合法行动方")
		return
	var rows := Combat.targets(game, side)
	if rows.is_empty():
		expect.call(false, "解算前应有可打目标格")
		return
	var target := str((rows[0] as Dictionary).get("hex", ""))
	var before_units := (game.get("units", {}) as Dictionary).size()
	var resolved := Combat.resolve(game, side, target)
	expect.call(resolved.ok, "一键解算跑通整链（%s）" % str(resolved.get("errorMessage", "")))
	if not resolved.ok:
		return
	var value: Dictionary = resolved.value if resolved.value is Dictionary else {}
	expect.call(str(value.get("code", "")) != "" and int(value.get("column", -1)) >= 0,
		"解算返回战果码与 CRT 列（%s）" % str(value.get("code", "")))
	expect.call(str(value.get("terrain", "")) != "", "解算记下守方选的格内地形")
	var attacked: Dictionary = game.get("attacked", {}) if game.get("attacked") is Dictionary else {}
	expect.call(attacked.has(Phase.COMBAT + ":" + target), "解算后该格记入 attacked（§9.1）")
	var left: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	expect.call(left.is_empty() or left.has("routes") or left.has("advance"),
		"解算后 pending 只剩撤退/推进待办（现有键：%s）" % str(left.keys()))
	expect.call((game.get("units", {}) as Dictionary).size() <= before_units,
		"解算只会摘除全灭件，不会凭空增加单位")
	var again := Combat.resolve(game, side, target)
	expect.call(not again.ok, "同格同阶段重复解算被拒（§9.1 一格一阶段一次）")
	_drain(game, side)


## §9.5 / §9.11 / §9.13a 三处战斗交互窗依赖的只读接口与待办形状（面板只按这些形状出行）：
## ① `attack_sources` 列攻方战斗补给源（同格注入 16T 补给站后能列出，按源掷骰真从该站扣 T）；
## ② `pending_task` 把 `pending` 归成 retreat / advance 两种待办，撤退路线沿 `choose_retreat_path` 落位；
## ③ 战后推进按勾选件落格并清空待办。
static func _check_dialogs(expect: Callable, game: Dictionary) -> void:
	var side := "soviet"
	Campaign._set_cursor(game, side, Phase.COMBAT)
	_drain(game, side)
	var rows := Combat.targets(game, side)
	if rows.is_empty():
		expect.call(false, "交互窗检查前应有可打目标格")
		return
	var target := str((rows[0] as Dictionary).get("hex", ""))
	var ids := Combat.candidates(game, side, target)
	expect.call(not ids.is_empty(), "交互窗检查目标有可参战攻方件")
	if ids.is_empty():
		return

	# ① §9.5：清单形状先立住；同格注入一座 16T 补给站，它必须进清单且按它掷骰会真扣 T。
	var plain := Combat.attack_sources(game, side, target, ids)
	expect.call(plain.ok, "攻击补给源清单可算（%s）" % str(plain.get("errorMessage", "")))
	expect.call(plain.ok and plain.value.get("attackSources") is Array, "清单带 attackSources 数组")
	var origin := str((game.units[str(ids[0])] as Dictionary).get("hex", ""))
	var dumps: Dictionary = game.get("dumps", {}) if game.get("dumps") is Dictionary else {}
	dumps["soviet:test:dialog"] = {"side": "soviet", "hex": origin, "tokens": 16}
	game["dumps"] = dumps
	var listed := Combat.attack_sources(game, side, target, ids)
	var sources: Array = listed.value.get("attackSources", []) if listed.ok and listed.value is Dictionary else []
	var probe_src := {}
	for raw: Variant in sources:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == "soviet:test:dialog":
			probe_src = raw
	expect.call(not probe_src.is_empty(), "同格 16T 补给站进入攻方补给源清单")
	for key: String in ["id", "hex", "tokens"]:
		expect.call(probe_src.has(key), "补给源行带 %s" % key)
	var cost := int((listed.value as Dictionary).get("attackCost", 0)) if listed.ok and listed.value is Dictionary else 0
	expect.call(cost > 0, "攻方补给点数 > 0（%d）" % cost)
	var rolled := Combat.roll_only(game, side, target, {"attackSource": "soviet:test:dialog"})
	expect.call(rolled.ok, "按指定补给源掷骰可解（%s）" % str(rolled.get("errorMessage", "")))
	if rolled.ok:
		var left := int((game.dumps["soviet:test:dialog"] as Dictionary).get("tokens", -1))
		expect.call(left == 16 - cost, "指定补给源真的扣 T（16 → %d，应为 %d）" % [left, 16 - cost])
		var fin := Combat.finish(game, side, target, {"chooseRetreat": true})
		expect.call(fin.ok, "按源掷骰后的结算可落（%s）" % str(fin.get("errorMessage", "")))

	# ② ③ 多打几场，两种待办都要真的摊得出来并按待办落位；只认 `chooseRetreat: true`（面板口径）。
	var saw_retreat := false
	var saw_advance := false
	var saw_decline := false
	for _attempt in range(25):
		_drain(game, side)
		var list := Combat.targets(game, side)
		if list.is_empty():
			break
		var hex := str((list[0] as Dictionary).get("hex", ""))
		var rolled2 := Combat.roll_only(game, side, hex)
		if not rolled2.ok:
			continue
		var settled := Combat.finish(game, side, hex, {"chooseRetreat": true})
		if not settled.ok:
			continue
		var guard := 0
		while guard < 12:
			guard += 1
			var task := Combat.pending_task(game)
			if task.is_empty():
				break
			if str(task.get("kind", "")) == "retreat":
				if not saw_retreat:
					saw_retreat = true
					expect.call(str(task.get("unitId", "")) != "" and task.get("routes") is Array
						and not (task.get("routes") as Array).is_empty(), "撤退待办带 unitId / routes")
					expect.call(int(task.get("remaining", 0)) >= 1, "撤退待办带 remaining（队列件数）")
					var first: Array = (task.get("routes") as Array)[0]
					expect.call(first.size() >= 2 and str(first[0]) == str(task.get("hex", "")),
						"撤退路线含起点且至少走一格（%s）" % str(first))
					var unit_before := str(task.get("unitId", ""))
					var dest := str(first[first.size() - 1])
					var chosen := Combat.choose_retreat_path(game, side, {"path": first})
					expect.call(chosen.ok, "点选撤退路线可落（%s）" % str(chosen.get("errorMessage", "")))
					if chosen.ok:
						var piece: Dictionary = game.units.get(unit_before, {}) if game.units.has(unit_before) else {}
						expect.call(str(piece.get("hex", "")) == dest, "撤退件落到所选路线终点 %s" % dest)
					continue
				var route: Array = (task.get("routes") as Array)[0]
				Combat.choose_retreat_path(game, side, {"path": route})
				continue
			if str(task.get("kind", "")) == "advance":
				var adv_ids: Array = task.get("unitIds", []) if task.get("unitIds") is Array else []
				var adv_hex := str(task.get("hex", ""))
				if saw_advance and not saw_decline:
					# 第二条推进待办走「不推进」：空名单要能清掉待办。
					saw_decline = true
					var skipped := Combat.advance(game, side, {"unitIds": []})
					expect.call(skipped.ok, "不推进（空名单）可清掉推进待办（%s）" % str(skipped.get("errorMessage", "")))
					expect.call(Combat.pending_task(game).is_empty(), "不推进后待办清空")
					continue
				if saw_advance:
					Combat.advance(game, side, {"unitIds": [str(adv_ids[0])]})
					continue
				saw_advance = true
				expect.call(not adv_ids.is_empty() and adv_hex != "", "推进待办带 hex / unitIds")
				var adv_unit := str(adv_ids[0])
				var moved := Combat.advance(game, side, {"unitIds": [adv_unit]})
				expect.call(moved.ok, "按勾选件推进可落（%s）" % str(moved.get("errorMessage", "")))
				if moved.ok:
					var piece2: Dictionary = game.units.get(adv_unit, {}) if game.units.has(adv_unit) else {}
					expect.call(str(piece2.get("hex", "")) == adv_hex, "推进件进入目标格 %s" % adv_hex)
					expect.call(Combat.pending_task(game).is_empty(), "推进落完后待办清空")
				continue
			break
		if saw_retreat and saw_advance and saw_decline:
			break
	_drain(game, side)
	expect.call(saw_retreat, "真实战斗里摊得出 §9.11 撤退待办")
	expect.call(saw_advance, "真实战斗里摊得出 §9.13a 战后推进待办")


## #233 §12.10 内部储备收口：合并战斗以内部库存支付时，L1 把攻方副本置 low→exhausted，
## 合并盘面必须随 unitUpserts 写回（否则可无限吃 + 存档丢级）；耗尽后以内部库存支付的掷骰被拒。
static func _check_internal_stocks(expect: Callable, game: Dictionary) -> void:
	var side := Campaign.phase_actor(game)
	expect.call(side != "", "内部储备检查前应有合法行动方")
	if side == "":
		return
	Campaign._set_cursor(game, side, Phase.COMBAT)
	_drain(game, side)
	var rows := Combat.targets(game, side)
	expect.call(not rows.is_empty(), "内部储备检查前应有可打目标格")
	if rows.is_empty():
		return
	var target := str((rows[0] as Dictionary).get("hex", ""))
	var ids := Combat.candidates(game, side, target)
	expect.call(not ids.is_empty(), "内部储备检查目标有可参战攻方件")
	if ids.is_empty():
		return
	# 内部库存只在「盘上取不到足够战斗补给」时才可动（§12.10）：暂清盘上补给堆，逼出内部库存路径。
	var dumps_backup: Variant = game.get("dumps", {})
	game["dumps"] = {}
	var first := Combat.roll_only(game, side, target, {"unitIds": ids})
	expect.call(first.ok, "首次以内部库存支付的战斗掷骰可解（%s）" % str(first.get("errorMessage", "")))
	if not first.ok:
		game["dumps"] = dumps_backup
		return
	var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	var attackers: Array = pending.get("attackers", []) if pending.get("attackers") is Array else []
	var low := 0
	var watched: Array = []
	for raw: Variant in attackers:
		var id := str(raw)
		var unit: Variant = units.get(id)
		if unit is Dictionary:
			watched.append(id)
			if str((unit as Dictionary).get("internalStocks", "")) == "low":
				low += 1
	expect.call(watched.size() == attackers.size() and low > 0 and low == attackers.size(),
		"§12.10 内部储备：首次支付后合并盘面全部攻方 internalStocks 落为 low（%d/%d 件）" % [low, attackers.size()])
	# 清掉本次待办与已攻格，模拟同一窗口再打一次（同两件攻方，此时印面已是 low）。
	game["pending"] = {}
	game["attacked"] = {}
	var second := Combat.roll_only(game, side, target, {"unitIds": ids})
	expect.call(second.ok, "内部储备为 low 时第二次战斗仍可掷骰（%s）" % str(second.get("errorMessage", "")))
	if not second.ok:
		game["dumps"] = dumps_backup
		return
	var exhausted := 0
	for id: Variant in watched:
		var unit: Variant = units.get(str(id))
		if unit is Dictionary and str((unit as Dictionary).get("internalStocks", "")) == "exhausted":
			exhausted += 1
	expect.call(watched.size() > 0 and exhausted == watched.size(),
		"§12.10 内部储备：第二次支付后合并盘面攻方 internalStocks 落为 exhausted（%d/%d 件）" % [exhausted, watched.size()])
	var saved := Save.capture(game)
	var saved_units: Dictionary = saved.get("state", {}).get("units", {}) if saved.get("state") is Dictionary else {}
	var saved_exhausted := 0
	for id: Variant in watched:
		var unit: Variant = saved_units.get(str(id))
		if unit is Dictionary and str((unit as Dictionary).get("internalStocks", "")) == "exhausted":
			saved_exhausted += 1
	expect.call(watched.size() > 0 and saved_exhausted == watched.size(),
		"§12.10 内部储备：存档快照保留攻方 internalStocks=exhausted（%d/%d 件）" % [saved_exhausted, watched.size()])
	game["pending"] = {}
	game["attacked"] = {}
	var third := Combat.roll_only(game, side, target, {"unitIds": ids})
	expect.call(not third.ok and str(third.get("errorCode", "")) == "internal_stocks_exhausted",
		"§12.10 内部储备：exhausted 后第三次以内部库存支付的掷骰被拒（%s）" % str(third.get("errorCode", "")))
	game["dumps"] = dumps_backup


## #246 炮击交互地基（§10.0 炮兵清单 / §10.1a 目标格 / §10.0a 目标方选损窗）：
## 只锁「合并层只读入口与 L1 预览/开火、选损对得上真实接线」，炮击判据本身在 L1 与 linked_campaign_cases。
static func _check_barrage(expect: Callable, game: Dictionary) -> void:
	var side := "soviet"
	Campaign._set_cursor(game, side, Phase.COMBAT)
	_drain(game, side)
	game["pending"] = {}
	var view := MergedMovement.state_view(game, side)
	# ① §10.0 炮兵清单：只列本方在盘、印面有轰炸值的炮兵；每行带能否开火与原因。
	var listed := MergedBarrage.batteries(game, view, side)
	expect.call(listed.ok, "炮击清单：可算（%s）" % str(listed.get("errorMessage", "")))
	if not listed.ok:
		return
	var rows: Array = listed.value.get("batteries", []) if listed.value.get("batteries") is Array else []
	expect.call(rows.size() > 20, "炮击清单：本方带轰炸值的炮兵全员在列（%d 门）" % rows.size())
	var shape_ok := true
	var screen_ok := true
	var ready_count := 0
	for raw: Variant in rows:
		if not raw is Dictionary:
			shape_ok = false
			continue
		var row: Dictionary = raw
		for key: String in ["id", "hex", "barrage", "range", "ready", "reason"]:
			if not row.has(key):
				shape_ok = false
		if str(row.get("hex", "")) == "" or float(row.get("barrage", 0.0)) <= 0.0:
			screen_ok = false
		if bool(row.get("ready", false)):
			ready_count += 1
	expect.call(shape_ok and screen_ok, "炮击清单：每行带 id/hex/barrage/range/ready/reason，只列在盘且轰炸值 > 0 的本方炮兵")
	expect.call(ready_count > 0, "炮击清单：有可炮击的炮兵（%d 门）" % ready_count)
	var wrong_side := MergedBarrage.batteries(game, view, "axis")
	expect.call(not wrong_side.ok and str(wrong_side.get("errorCode", "")) == "link:action-actor",
		"炮击清单：非本阶段行动方被拒（%s）" % str(wrong_side.get("errorCode", "ok")))
	var no_gun := MergedBarrage.targets(game, view, side, [])
	expect.call(not no_gun.ok and str(no_gun.get("errorCode", "")) == "link:barrage-battery",
		"炮击目标：未选炮兵被拒（%s）" % str(no_gun.get("errorCode", "ok")))
	var junk := MergedBarrage.targets(game, view, side, ["no-such-gun"])
	expect.call(not junk.ok and str(junk.get("errorCode", "")) == "link:barrage-battery",
		"炮击目标：未知炮兵被拒（%s）" % str(junk.get("errorCode", "ok")))
	# ② §10.1a 目标格：逐门试到第一门有真目标的（每门一次预筛，最多试 15 门免得整跑变慢）。
	var picked := {}
	var targets: Array = []
	var tried := 0
	for raw: Variant in rows:
		if not raw is Dictionary or not bool((raw as Dictionary).get("ready", false)):
			continue
		if tried >= 15:
			break
		tried += 1
		var bay := MergedBarrage.targets(game, view, side, [str((raw as Dictionary).get("id", ""))])
		if bay.ok and bay.value.get("targets") is Array and not (bay.value.get("targets") as Array).is_empty():
			picked = raw
			targets = bay.value.get("targets")
			break
	expect.call(not picked.is_empty() and not targets.is_empty(),
		"炮击目标：试 %d 门可炮击炮兵后找到射程内、拿得到轰炸费用补给的目标格" % tried)
	if picked.is_empty():
		return
	var gun := str(picked.get("id", ""))
	var t0: Dictionary = targets[0] if targets[0] is Dictionary else {}
	var tshape := true
	for key: String in ["hex", "kind", "strength", "initialColumn", "column", "cost", "sources"]:
		if not t0.has(key):
			tshape = false
	expect.call(tshape and int(t0.get("sources", 0)) >= 1 and float(t0.get("strength", 0.0)) >= 1.0
		and int(t0.get("cost", 0)) > 0,
		"炮击目标：行带 hex/kind/strength/列/费/来源，来源 ≥1、轰炸值 ≥1、费用 > 0（%s）" % str(t0.get("hex", "")))
	var hex := str(t0.get("hex", ""))
	var kind := str(t0.get("kind", "combat-units"))
	# ③ 预判与目标行一致 → 开火按点名来源扣款 → 清单/目标入口立刻反映本阶段已行动。
	var previewed := MergedBarrage.preview(game, view, side, {"unitIds": [gun], "target": hex, "targetKind": kind})
	expect.call(previewed.ok and previewed.value is Dictionary
		and int((previewed.value as Dictionary).get("cost", -1)) == int(t0.get("cost", 0))
		and int((previewed.value as Dictionary).get("column", -1)) == int(t0.get("column", 0)),
		"炮击预判：费用/终列与目标行一致（%s）" % str(previewed.get("errorMessage", "ok")))
	if not previewed.ok:
		return
	var sources: Array = (previewed.value as Dictionary).get("sources", []) \
		if (previewed.value as Dictionary).get("sources") is Array else []
	var src_id := str((sources[0] as Dictionary).get("id", "")) if not sources.is_empty() else ""
	var cost := int((previewed.value as Dictionary).get("cost", 0))
	var before := -1
	if (game.get("dumps", {}) as Dictionary).has(src_id):
		before = int(((game.get("dumps", {}) as Dictionary)[src_id] as Dictionary).get("tokens", -1))
	elif (game.get("units", {}) as Dictionary).has(src_id):
		before = int(((game.get("units", {}) as Dictionary)[src_id] as Dictionary).get("cargo", -1))
	var fired := MergedBarrage.fire(game, view, side,
		{"unitIds": [gun], "target": hex, "targetKind": kind, "source": src_id})
	expect.call(fired.ok, "炮击开火：按目标行可开火（%s）" % str(fired.get("errorMessage", "ok")))
	if not fired.ok:
		return
	var report: Dictionary = fired.value.get("report", {}) if fired.value.get("report") is Dictionary else {}
	var after := -1
	if (game.get("dumps", {}) as Dictionary).has(src_id):
		after = int(((game.get("dumps", {}) as Dictionary)[src_id] as Dictionary).get("tokens", -1))
	elif (game.get("units", {}) as Dictionary).has(src_id):
		after = int(((game.get("units", {}) as Dictionary)[src_id] as Dictionary).get("cargo", -1))
	expect.call(src_id != "" and before > 0 and after == before - cost
		and str(report.get("source", "")) == src_id and int(report.get("cost", -1)) == cost,
		"炮击开火：费用从点名来源扣除（%s %d→%d，费 %d）" % [src_id, before, after, cost])
	var again := MergedBarrage.targets(game, view, side, [gun])
	expect.call(not again.ok and str(again.get("errorCode", "")) == "link:barrage-spent",
		"炮击目标：已行动的炮兵再列目标被拒（%s）" % str(again.get("errorCode", "ok")))
	var listed_after := MergedBarrage.batteries(game, view, side)
	var spent_flag := false
	if listed_after.ok and listed_after.value.get("batteries") is Array:
		for raw: Variant in listed_after.value.get("batteries"):
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == gun:
				spent_flag = str((raw as Dictionary).get("reason", "")) == "link:barrage-spent" \
					and not bool((raw as Dictionary).get("ready", true))
	expect.call(spent_flag, "炮击清单：开火后该门标成「本阶段已行动」且 ready=false")
	# ④ §10.0a 目标方选损窗：注入同形挂起，走 losses_preview / losses_resolve（仅目标方可提交）。
	var enemy_id := ""
	var enemy_hex := ""
	for raw_id: Variant in (game.get("units", {}) as Dictionary).keys():
		var u: Variant = (game.get("units") as Dictionary)[raw_id]
		if u is Dictionary and str((u as Dictionary).get("side", "")) == "axis" \
				and bool((u as Dictionary).get("combat", false)) and str((u as Dictionary).get("hex", "")) != "":
			enemy_id = str(raw_id)
			enemy_hex = str((u as Dictionary).get("hex", ""))
			break
	expect.call(enemy_id != "", "炮击选损：盘上有可承损的德方战斗单位（%s @ %s）" % [enemy_id, enemy_hex])
	if enemy_id == "":
		return
	game["pending"] = {"kind": "barrage-losses", "side": "axis", "target": enemy_hex, "enemy": "axis",
		"required": 1, "code": "1*", "dg": false}
	var lp := MergedBarrage.losses_preview(game, MergedMovement.state_view(game, "axis"), "axis")
	expect.call(lp.ok and lp.value is Dictionary and int((lp.value as Dictionary).get("required", 0)) == 1
		and ((lp.value as Dictionary).get("candidates", []) as Array).size() >= 1,
		"炮击选损：挂起后预览给出所需步数 1 与承损候选（%s）" % str(lp.get("errorMessage", "ok")))
	var wrong_res := MergedBarrage.losses_resolve(game, MergedMovement.state_view(game, "soviet"), "soviet",
		[{"unitId": enemy_id, "steps": 1}])
	expect.call(not wrong_res.ok, "炮击选损：非目标方提交被拒（%s）" % str(wrong_res.get("errorCode", "ok")))
	var blocked := MergedBarrage.batteries(game, MergedMovement.state_view(game, side), side)
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "link:barrage-pending",
		"炮击清单：挂起结算期间不得再列炮击（%s）" % str(blocked.get("errorCode", "ok")))
	var cand: Dictionary = (lp.value.get("candidates", []) as Array)[0] if lp.ok else {}
	var resolved := MergedBarrage.losses_resolve(game, MergedMovement.state_view(game, "axis"), "axis",
		[{"unitId": str(cand.get("id", enemy_id)), "steps": 1}])
	expect.call(resolved.ok and (game.get("pending", {}) as Dictionary).is_empty(),
		"炮击选损：目标方提交后 pending 清空（%s）" % str(resolved.get("errorMessage", "ok")))
	game["pending"] = {}


## 视图入口那条只读链：可打目标格列表 → 点格预判 → 已攻格从列表消失（§9.1）。
## 面板只调这三处，判据都在 `merged_combat.gd`，所以这里锁的是「列表与预判对得上真实接线」。
static func _check_targets(expect: Callable, game: Dictionary, engagement: Dictionary) -> void:
	var rows := Combat.targets(game, "soviet")
	expect.call(rows is Array and not (rows as Array).is_empty(),
		"视图入口能列出本阶段可打目标格（%d 格）" % ((rows as Array).size() if rows is Array else 0))
	if not rows is Array or (rows as Array).is_empty():
		return
	var target := str(engagement.get("hex", ""))
	var listed := false
	for raw: Variant in rows:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target:
			listed = true
	expect.call(listed, "真实交战格在目标格列表里（%s）" % target)
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		expect.call(str(row.get("hex", "")) != "" and int(row.get("defenders", 0)) > 0
			and int(row.get("candidates", 0)) > 0,
			"目标格行带格号、守方件数与可参战件数（%s）" % str(row.get("hex", "")))
		break
	var ids: Array = Combat.candidates(game, "soviet", target)
	var previewed := Combat.preview(game, "soviet", {"unitIds": ids, "hex": target})
	var shown := 0.0
	if previewed.ok and previewed.value is Dictionary:
		shown = float((previewed.value as Dictionary).get("attack", 0.0))
	expect.call(previewed.ok and shown > 0.0, "点格预判给得出战力比（攻 %s）" % str(shown))
	# 已攻格置灰：不动真盘面，拿一份深拷贝注入 `attacked` 再看列表。
	var probe: Dictionary = game.duplicate(true)
	probe["attacked"] = {Phase.COMBAT + ":" + target: true}
	var after := Combat.targets(probe, "soviet")
	var still := false
	for raw: Variant in after:
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == target:
			still = true
	expect.call(not still, "本阶段已攻过的格不再进目标格列表（§9.1 一格一阶段一次）")


static func _check_injection(expect: Callable, game: Dictionary) -> void:
	var injected: Variant = game.get("mergedCombatTerrain", null)
	expect.call(injected is Dictionary and not (injected as Dictionary).is_empty(),
		"运行层带三作战斗地形注入包（#240 起 `merged_campaign` 会铺这个键）")
	expect.call((Save.SKIP_KEYS as Array).has("mergedCombatTerrain"),
		"战斗地形注入包与 `mergedTec` 同口径不进存档")
	var features := Combat.features_of(game)
	expect.call(features.size() >= 15, "战斗地形表归一后成表（%d 行）" % features.size())
	expect.call(features.has("Open") and features.has("Major River"),
		"表里同时有格内地形行与格边河行")
	var definitions := Combat.definitions_of(game)
	expect.call(definitions.size() > 1000, "定义表补到全部在册算子（%d 条）" % definitions.size())
	var sample := {}
	for raw_id: Variant in definitions.keys():
		var def: Dictionary = definitions[raw_id]
		if def.get("factors") is Dictionary and def.get("classes") is Dictionary:
			sample = def
			break
	expect.call(sample.get("classes", {}).get("combatClass", "") != "",
		"定义带 `classes.combatClass`（§9.4 选列要它）")
	var combat_face: Dictionary = (sample.get("factors", {}) as Dictionary).get("combat", {}) \
		if (sample.get("factors", {}) as Dictionary).get("combat") is Dictionary else {}
	expect.call(combat_face.has("attack") and combat_face.has("ar"),
		"定义带 `factors.combat.attack/ar`（§9.3 印面战力）")


## 印面两方言：第三冬扁平 `stats.attack`、TFB/克里米亚 `stats.front.A`；括号值只防不攻。
static func _check_printed_faces(expect: Callable, game: Dictionary) -> void:
	Campaign._set_cursor(game, "soviet", Phase.COMBAT)
	var context := Combat.context(game, "soviet")
	var units: Dictionary = context.get("state", {}).get("units", {})
	var flat := 0
	var front := 0
	var artillery := 0
	var hq := 0
	var hq_attack_capable := 0
	var artillery_attack_capable := 0
	var printed_attack := 0
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		var stats: Dictionary = unit.get("stats", {}) if unit.get("stats") is Dictionary else {}
		var printed := Combat.printed_values(unit)
		var face: Dictionary = printed.get("combatFace", {})
		if stats.get("front") is Dictionary:
			front += 1
		else:
			flat += 1
		if float(face.get("barrage", 0)) > 0.0:
			artillery += 1
			if unit.get("attackCapable") == true:
				artillery_attack_capable += 1
		if Combat._is_hq(unit):
			hq += 1
			if unit.get("attackCapable") == true:
				hq_attack_capable += 1
		if float(face.get("ar", 0)) > 0.0:
			printed_attack += 1
	expect.call(flat > 0 and front > 0, "盘上同时有扁平方言与印面方言件（%d / %d）" % [flat, front])
	expect.call(printed_attack > 300, "能读出战斗面 A 值的件在上百量级（%d）" % printed_attack)
	expect.call(artillery > 0, "盘上有炮兵件（%d）" % artillery)
	expect.call(artillery_attack_capable == 0, "炮兵不作攻方参战（§9.1）")
	expect.call(hq > 0, "盘上有 HQ 件（%d）" % hq)
	expect.call(hq_attack_capable == 0, "HQ 不计入攻方战力（§9.2）")
	var gold := ""
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		var face: Dictionary = Combat.printed_values(unit).get("combatFace", {})
		if float(face.get("ar", 0)) > 0.0 and _printed_bracketed(unit) == false:
			gold = str(raw_id)
			break
	if gold != "":
		var stats := Combat.unit_stats_of(units[gold])
		expect.call(int(stats.get("ar", 0)) > 0, "印面件的 AR 归一进 `unitStats`（%s → %d）"
			% [gold, int(stats.get("ar", 0))])
		expect.call(bool(stats.get("canAttack", false)), "有 A 值的印面件可攻击")


static func _printed_bracketed(unit: Dictionary) -> bool:
	return bool(Combat.printed_values(unit).get("defensiveOnly", false))


## 找一条真实接线：苏军可攻单位 + 其邻格有轴心战斗单位，且 `candidates` 判得出来。
static func _find_engagement(game: Dictionary) -> Dictionary:
	Campaign._set_cursor(game, "soviet", Phase.COMBAT)
	var context := Combat.context(game, "soviet")
	var state: Dictionary = context.get("state", {})
	var units: Dictionary = state.get("units", {})
	var tried := 0
	for raw_id: Variant in units.keys():
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != "soviet" or unit.get("attackCapable") != true:
			continue
		tried += 1
		if tried > 500:
			break
		for raw_nb: Variant in Support.neighbors_of(context, str(unit.get("hex", ""))):
			var target := str(raw_nb)
			var hostile := false
			for occupant: Variant in Support.units_at(state, target):
				var occ: Dictionary = occupant
				if str(occ.get("side", "")) != "soviet" and occ.get("combat", false):
					hostile = true
			if not hostile:
				continue
			var ids := Combat.candidates_with(context, target)
			if ids.size() > 0:
				return {"hex": target, "ids": ids}
	return {}


static func _check_full_chain(expect: Callable, game: Dictionary, engagement: Dictionary) -> void:
	var hex := str(engagement.get("hex", ""))
	var ids: Array = engagement.get("ids", [])
	var declared := Combat.declare(game, "soviet", {"unitIds": ids, "hex": hex})
	expect.call(declared.get("ok", false), "宣布地面战斗（%d 支攻方 → %s）" % [ids.size(), hex])
	if not declared.get("ok", false):
		return
	var setup: Dictionary = declared.get("value", {})
	expect.call((setup.get("defenders", []) as Array).size() > 0, "守方名单非空")
	expect.call(int(setup.get("attackCost", 0)) >= 0 and int(setup.get("defenseCost", 0)) >= 0,
		"攻守补给成本按 §9.5 给出（%d / %d）" % [int(setup.get("attackCost", 0)),
			int(setup.get("defenseCost", 0))])
	expect.call((setup.get("defenseOptions", []) as Array).size() > 0, "守方有 §9.9 选项可挑")
	expect.call(str((setup.get("flow", {}) as Dictionary).get("rule", "")) != "",
		"宣布步带出九步流程节点")

	var preview := Combat.preview(game, "soviet", {"unitIds": ids, "hex": hex})
	expect.call(preview.get("ok", false), "预览可算")
	var shown: Dictionary = preview.get("value", {}) if preview.get("ok", false) else {}
	expect.call(float(shown.get("attack", 0.0)) > 0.0, "攻方战力非 0（%s）" % str(shown.get("attack", 0)))
	expect.call(float(shown.get("defense", 0.0)) > 0.0, "守方战力非 0（%s）" % str(shown.get("defense", 0)))
	expect.call(str(shown.get("category", "")) != "", "预览给出 §9.4 战斗地形类别（%s）"
		% str(shown.get("category", "")))

	# §9.4b：不给守方地形必被拒，且给出 combat-terrain 拒绝码。
	var empty_terrain := Combat.choose_terrain(game, "soviet", {"unitIds": ids, "hex": hex})
	expect.call(not empty_terrain.get("ok", true), "不选地形时拒绝宣布战斗（§9.4b）")
	expect.call(str(empty_terrain.get("errorCode", "")).ends_with("combat-terrain"),
		"拒绝码是 combat-terrain（%s）" % str(empty_terrain.get("errorCode", "")))

	var context := Combat.context(game, "soviet")
	var cells: Dictionary = (context.get("board", {}) as Dictionary).get("cells", {})
	var cell: Dictionary = cells.get(hex, {}) if cells.get(hex) is Dictionary else {}
	var present: Array = cell.get("terrainsPresent", []) if cell.get("terrainsPresent") is Array else []
	var pick := str(present[0]) if present.size() > 0 else "Open"
	var state_units: Dictionary = (context.get("state", {}) as Dictionary).get("units", {})
	var origins := {}
	for raw_id: Variant in ids:
		var unit: Dictionary = state_units[str(raw_id)] if state_units.get(str(raw_id)) is Dictionary else {}
		origins[str(unit.get("hex", ""))] = pick
	var chosen := Combat.choose_terrain(game, "soviet", {"unitIds": ids, "hex": hex,
		"defenderTerrain": pick, "attackerTerrains": origins})
	expect.call(chosen.get("ok", false), "按格内 %s 选地形后可算战力" % pick)
	if not chosen.get("ok", false):
		return
	var chosen_value: Dictionary = chosen.get("value", {})
	expect.call(float(chosen_value.get("attack", 0.0)) > 0.0, "选地形后的攻方战力非 0")

	var defenders: Array = setup.get("defenders", [])
	var roll_action := {"unitIds": ids, "hex": hex,
		"attackerLead": str(ids[0]),
		"defenderLead": str((defenders[0] as Dictionary).get("id", "")) if defenders.size() > 0 else "",
		"defenderTerrain": pick, "attackerTerrains": origins,
		"attackInternal": ids}
	var rolled := Combat.roll(game, "soviet", roll_action)
	expect.call(rolled.get("ok", false), "掷骰与战斗补给付款可解")
	if not rolled.get("ok", false):
		return
	var pending: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	expect.call(not pending.is_empty(), "掷骰后 `game.pending` 挂上待结算战果")
	for key: String in ["column", "attacker", "defender", "attackers", "defenders"]:
		expect.call(pending.has(key), "待结算战果带 `%s`" % key)
	expect.call(int((pending.get("attacker", {}) as Dictionary).get("loss", -1)) >= 0,
		"待结算战果带攻方损失档")
	expect.call((game.get("attacked", {}) as Dictionary).has("%s:%s" % [Phase.COMBAT, hex]),
		"§9.1：本阶段该格记入已攻名单")

	var attacker_ids: Array = (pending.get("attackers", []) as Array).duplicate()
	var steps_before := {}
	for raw_id: Variant in attacker_ids:
		var before: Dictionary = (game.get("units", {}) as Dictionary).get(str(raw_id), {})
		steps_before[str(raw_id)] = {"steps": int(before.get("stepsLost", 0)),
			"stepsLeft": int(before.get("steps", -1))}

	var settle_action := {"unitIds": ids, "hex": hex, "attackingLosses": 0, "defendingLosses": 0,
		"chooseRetreat": int((pending.get("defender", {}) as Dictionary).get("loss", 0)) > 0}
	var settled := Combat.settle(game, "soviet", settle_action)
	expect.call(settled.get("ok", false), "战果结算可落（吃损/撤退/推进）")
	if not settled.get("ok", false):
		return
	var left: Dictionary = game.get("pending", {}) if game.get("pending") is Dictionary else {}
	expect.call(left.is_empty() or left.has("routes") or left.has("advance"),
		"结算后 `pending` 只剩撤退/推进待办")

	# §9.10：强制损失落到存活件的 `stepsLost`；`lastAttack` 在结算步才写（不是掷骰步）。
	var marked := 0
	var gone := 0
	var lost := 0
	for raw_id: Variant in attacker_ids:
		var id := str(raw_id)
		if not (game.get("units", {}) as Dictionary).has(id):
			gone += 1
			continue
		var row: Dictionary = (game.get("units") as Dictionary)[id]
		if str(row.get("lastAttack", "")) == Phase.COMBAT:
			marked += 1
		var before: Dictionary = steps_before.get(id, {})
		if int(row.get("stepsLost", 0)) > int(before.get("steps", 0)) \
				or (int(row.get("steps", -1)) >= 0 and int(before.get("stepsLeft", -1)) > int(row.get("steps", -1))):
			lost += 1
	expect.call(marked + gone == attacker_ids.size() and marked > 0,
		"结算后存活攻方记 `lastAttack=combat`（%d 记 / %d 摘除）" % [marked, gone])
	expect.call(lost + gone > 0, "§9.10：强制损失扣到存活件的步数（%d 件掉步 / %d 件消灭）" % [lost, gone])
	var log: Array = game.get("historyLog", [])
	var combat_logs := 0
	for raw: Variant in log:
		if raw is Dictionary and str((raw as Dictionary).get("kind", "")) == "combat":
			combat_logs += 1
	expect.call(combat_logs > 0, "战报写进 `historyLog`（%d 条战斗记录）" % combat_logs)


static func _check_window(expect: Callable, game: Dictionary, engagement: Dictionary) -> void:
	var hex := str(engagement.get("hex", ""))
	var ids: Array = engagement.get("ids", [])
	var again := Combat.declare(game, "soviet", {"unitIds": ids, "hex": hex})
	expect.call(not again.get("ok", true), "§9.1：同阶段同一格不能打第二次")
	expect.call(str(again.get("errorCode", "")).ends_with("combat-target"),
		"拒绝码是 combat-target（%s）" % str(again.get("errorCode", "")))

	game["attacked"] = {"combat:B1.01": true}
	MergedPhase.begin_combat_window(game)
	expect.call((game.get("attacked", {}) as Dictionary).is_empty(),
		"换阶段时清空已攻名单（`begin_combat_window`）")
	var origins: Dictionary = game.get("phaseStartOrigins", {})
	expect.call(origins.size() > 1000, "换阶段时重记各单位起点格（%d 条）" % origins.size())
	var on_map := 0
	for raw_id: Variant in (game.get("units", {}) as Dictionary).keys():
		var unit: Dictionary = game.get("units")[raw_id]
		if str(unit.get("hex", "")) != "":
			on_map += 1
	expect.call(origins.size() == on_map, "起点格覆盖全部在盘件（%d / %d）" % [origins.size(), on_map])

	# 换阶段后同一格可以再宣布（窗口已重开）。
	Campaign._set_cursor(game, "soviet", Phase.COMBAT)
	var reopened := Combat.declare(game, "soviet", {"unitIds": ids, "hex": hex})
	expect.call(reopened.get("ok", false) or str(reopened.get("errorCode", "")).ends_with("combat-attacker"),
		"窗口重开后该格不再因 `attacked` 被拒")


static func _check_save(expect: Callable, game: Dictionary) -> void:
	var snapshot := Save.capture(game)
	var state: Dictionary = snapshot.get("state", {})
	expect.call(state.has("attacked"), "存档带已攻名单")
	expect.call(state.has("phaseStartOrigins"), "存档带阶段起点格")
	expect.call(not state.has("mergedCombatTerrain"),
		"存档不带战斗地形注入包（载入时由 `prepare` 重注入）")
	var text := Save.to_text(game)
	expect.call(text.length() > 1000, "存档可序列化成文本（%d 字符）" % text.length())
	var peeked := Save.peek(text)
	expect.call(peeked.get("ok", false), "存档可只读识别")
	var rebuilt := Setup.open_merged(MAP_ID, OPENING_ID, SEED)
	if rebuilt.ok:
		var restored := Save.from_text(text, rebuilt.value)
		expect.call(restored.get("ok", false), "存档可贴回同一开局重建的状态")
		if restored.get("ok", false):
			var base: Dictionary = restored.get("value", {})
			expect.call(base.get("attacked") is Dictionary and base.get("phaseStartOrigins") is Dictionary,
				"载入后两个战斗窗口键齐备")
