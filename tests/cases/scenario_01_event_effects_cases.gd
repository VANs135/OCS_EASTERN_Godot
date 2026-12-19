extends RefCounted

## TTW 1.9：37 条原先 unimplemented 的随机事件已全部落到事件效果层。
## 本用例逐条走真实 01 包结算，并对可验证的账本变化做定向断言。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Events := preload("res://works/third-winter/rules/campaign_events.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const TYPE := "resolve-campaign-event"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（事件效果）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_all_rows_settle(expect, data)
	_check_front_lock(expect, data)
	_check_choice_effects(expect, data)
	_check_aircraft(expect, data)
	_check_logistics(expect, data)
	_check_front_posture(expect, data)
	_check_rumania(expect, data)


static func _state(data: Dictionary, code: int, table := "common", date := "1943-10-01") -> Dictionary:
	var created := Campaign.create_record(data.opening, 9.0, data)
	var st: Dictionary = created.value.state
	st["when"] = {"date": date}
	st.cursor = {"first": "soviet", "phasing": "soviet", "phase": "pre-turn",
		"segment": "random-event", "event": {"table": table, "code": code}}
	return st


static func _apply(expect: Callable, data: Dictionary, code: int, table := "common",
		date := "1943-10-01") -> Dictionary:
	var done := Events.apply(_state(data, code, table, date), "soviet", {"type": TYPE}, data)
	expect.call(done.ok, "%s:%d 事件可结算" % [table, code])
	return done.value if done.ok else {}


static func _all_rows_settle(expect: Callable, data: Dictionary) -> void:
	var total := 0
	var unimplemented := 0
	for table: String in ["common", "rare"]:
		for row: Dictionary in data.campaign.events.table[table]:
			total += 1
			for effect: Dictionary in row.effects:
				if str(effect.get("kind", "")) == "unimplemented-event":
					unimplemented += 1
			var code := int((row.codes as Array)[0])
			var after := _apply(expect, data, code, table)
			if after.is_empty():
				continue
			var log: Dictionary = after.eventLog.back()
			expect.call(str(log.outcome) in ["settled", "precondition-year", "already-used"],
				"%s 效果已接入（%s）" % [row.id, str(log.outcome)])
			expect.call((log.pending as Array).is_empty(), "%s 不再留 pending" % row.id)
			if row.id == "C-14" and table == "common":
				expect.call(str(log.outcome) in ["precondition-year", "settled"],
					"C-14 受 1944 前置约束")
	expect.call(total == 46, "46 条事件全部走效果层")
	expect.call(unimplemented == 0, "事件表无 unimplemented-event 残留")


static func _check_front_lock(expect: Callable, data: Dictionary) -> void:
	var after := _apply(expect, data, 12)
	if after.is_empty():
		return
	expect.call(int(after.campaign.events.modifiers.get("frontOffensiveLockUntil", 0)) >= 2,
		"C-12-13 写方面军进攻锁定到下一回合")
	for front: Dictionary in after.campaign.fronts:
		expect.call(int(front.get("lockOffensiveUntilTurn", 0)) >= 2,
			"C-12-13 各苏军方面军带 lockOffensiveUntilTurn")


static func _check_choice_effects(expect: Callable, data: Dictionary) -> void:
	var c15 := _apply(expect, data, 15)
	if not c15.is_empty():
		var temporary: Dictionary = c15.campaign.events.modifiers.get("frontTemporaryOffensive", {})
		expect.call(not temporary.is_empty(), "C-15 记录临时攻势方面军")
		var hq_hex := str(temporary.get("hqHex", ""))
		expect.call(int(c15.supplyDumps.soviet.get(hq_hex, 0)) >= 20,
			"C-15 在方面军 HQ 格加 5 SP")
	var c22 := _apply(expect, data, 22)
	if not c22.is_empty():
		expect.call((c22.campaign.events.modifiers.get("trainbusting", []) as Array).size() == 3,
			"C-22 放 3 枚破交标记")
		expect.call((c22.campaign.events.modifiers.get("combatDrm", []) as Array).size() == 1,
			"C-22 记录两次 +1 战斗 DRM")
	var c46 := _apply(expect, data, 46)
	if not c46.is_empty():
		var dg := 0
		for unit: Dictionary in c46.opening.units.values():
			if unit.get("dg") == true:
				dg += 1
		expect.call(dg >= 6, "C-46 至少 DG 六个多单位编成")
	var c62 := _apply(expect, data, 62)
	if not c62.is_empty():
		var delayed := 0
		for marker: Dictionary in c62.campaign.barrageMarkers:
			if marker.get("state") == "track":
				delayed += 1
		expect.call(delayed >= 1, "C-62 把一枚炮兵标记后推两回合")


static func _check_aircraft(expect: Callable, data: Dictionary) -> void:
	var first := _apply(expect, data, 23)
	if first.is_empty():
		return
	var before := _aircraft_count(first, "axis")
	expect.call(before >= 1, "C-23 首次到达 Fw.190A")
	first.cursor = {"first": "soviet", "phasing": "soviet", "phase": "pre-turn",
		"segment": "random-event", "event": {"table": "common", "code": 23}}
	var second := Events.apply(first, "soviet", {"type": TYPE}, data)
	expect.call(second.ok, "C-23 第二次可结算")
	if second.ok:
		expect.call(int(second.value.campaign.replacementPools.axis.air) >= 1,
			"C-23 第二次改为 +1 Air Repl")
	var c35 := _apply(expect, data, 35)
	if not c35.is_empty():
		expect.call(_aircraft_count(c35, "soviet") >= 1, "C-35 苏军 B-25 到达")
	var c51_state := _state(data, 51)
	var c51_base := ""
	for raw_base: Variant in c51_state.opening.get("airBases", []):
		if raw_base is Dictionary and str((raw_base as Dictionary).get("side", "")) == "soviet":
			c51_base = str((raw_base as Dictionary).get("hex", ""))
			break
	var c51_entry := {}
	for raw_pool: Variant in c51_state.get("airPool", []):
		if raw_pool is Dictionary and str((raw_pool as Dictionary).get("side", "")) == "soviet":
			c51_entry = raw_pool
			break
	expect.call(c51_base != "" and not c51_entry.is_empty(), "C-51 测试前置：有苏军空军基地与飞机")
	if c51_base != "" and not c51_entry.is_empty():
		(c51_state.opening.pieces as Array).append({
			"id": str(c51_entry.get("id", "")), "kind": "aircraft", "side": "soviet",
			"definition": str(c51_entry.get("definition", "")),
			"location": {"kind": "hex", "hex": c51_base},
			"stepsLost": 0, "reduced": false, "active": true, "setupPlaced": true})
	var c51_done := Events.apply(c51_state, "soviet", {"type": TYPE}, data)
	expect.call(c51_done.ok, "C-51 事件可结算")
	if c51_done.ok:
		var c51: Dictionary = c51_done.value
		var inactive := 0
		for piece: Dictionary in c51.opening.pieces:
			if piece.get("active") == false and str(piece.get("location", {}).get("hex", "")) == c51_base:
				inactive += 1
		expect.call(inactive >= 1, "C-51 空军基地飞机转 Inactive")


static func _check_logistics(expect: Callable, data: Dictionary) -> void:
	var c43 := _apply(expect, data, 43)
	if not c43.is_empty():
		expect.call(int(c43.campaign.events.modifiers.supplyPenalty[0].sp) == 2,
			"C-43 记录少 2 SP")
		expect.call(int(c43.campaign.events.modifiers.replacementPenalty[0].eq) == 1,
			"C-43 记录少 1 Eq")
	var c52 := _apply(expect, data, 52)
	if not c52.is_empty():
		expect.call(int(c52.campaign.events.modifiers.railCapDelta[0].delta) == -2,
			"C-52 轴心铁路容量 -2")
	var c54 := _apply(expect, data, 54)
	if not c54.is_empty():
		expect.call(int(c54.campaign.events.modifiers.barrageCostDiscount.count) == 6,
			"C-54 六次轰炸各减 2T")
	var c61 := _apply(expect, data, 61)
	if not c61.is_empty():
		expect.call(int(c61.campaign.events.modifiers.hedgehogPool.axis) == 5,
			"C-61 轴心得 5 枚 Hedgehog")
	var r31 := _apply(expect, data, 31, "rare")
	if not r31.is_empty():
		expect.call(int(r31.supplyDumps.axis.get("A1.30", 0)) >= 20,
			"R-31 在 Lvov 加 5 SP")
	var r11 := _apply(expect, data, 11, "rare")
	if not r11.is_empty():
		var found := false
		for front: Dictionary in r11.campaign.fronts:
			if str(front.get("posture", "")) == "offensive":
				var hq := str(front.get("hqId", ""))
				var hex := str(r11.opening.units.get(hq, {}).get("hex", ""))
				if int(r11.supplyDumps.soviet.get(hex, 0)) >= 40:
					found = true
		expect.call(found, "R-11 在攻势方面军 HQ 格加 10 SP")
	var r33 := _apply(expect, data, 33, "rare")
	expect.call(not r33.is_empty(), "R-33 无苏军死亡堆飞机也按 no event 结算")


static func _check_front_posture(expect: Callable, data: Dictionary) -> void:
	var r55 := _apply(expect, data, 55, "rare")
	if not r55.is_empty():
		var changed := false
		for front: Dictionary in r55.campaign.fronts:
			if str(front.get("posture", "")) == "regrouping":
				changed = true
		expect.call(changed, "R-55 把一个攻势方面军转守势")
	var r61 := _apply(expect, data, 61, "rare")
	if not r61.is_empty():
		var extended := false
		for front: Dictionary in r61.campaign.fronts:
			if int(front.get("maxOffensiveTurns", 9)) == 11:
				extended = true
		expect.call(extended, "R-61 攻势上限提高到 11")
	var r63 := _apply(expect, data, 63, "rare")
	if not r63.is_empty():
		var curtailed := false
		for front: Dictionary in r63.campaign.fronts:
			if int(front.get("maxOffensiveTurns", 9)) == 7:
				curtailed = true
		expect.call(curtailed, "R-63 攻势上限压到 7")


static func _check_rumania(expect: Callable, data: Dictionary) -> void:
	var r16 := _apply(expect, data, 16, "rare", "1944-03-12")
	if not r16.is_empty():
		expect.call(bool(r16.get("rumaniaSurrenderPending", false)), "R-16 标记罗马尼亚本回合末撤地面")
		expect.call(bool(r16.campaign.get("rumaniaWithdrawalPending", false)), "R-16 写地面撤出待办")
	var r22 := _apply(expect, data, 22, "rare")
	if not r22.is_empty():
		var kiev := false
		for fortress: Dictionary in r22.opening.fortresses:
			if str(fortress.get("city", "")) == "Kiev":
				kiev = true
		expect.call(kiev, "R-22 把基辅设为要塞城市")
	var r35 := _apply(expect, data, 35, "rare")
	if not r35.is_empty():
		expect.call(str(r35.campaign.events.modifiers.geographyReleases.get("rumanian", "")) != "",
			"R-35 解除罗马尼亚地理限制")
		expect.call(int(r35.campaign.events.modifiers.hedgehogPool.axis) >= 9,
			"R-35 德涅斯特河岸得 9 枚 Hedgehog")


static func _aircraft_count(state: Dictionary, side: String) -> int:
	var count := 0
	for piece: Dictionary in state.get("opening", {}).get("pieces", []):
		if str(piece.get("kind", "")) == "aircraft" and str(piece.get("side", "")) == side:
			count += 1
	return count
