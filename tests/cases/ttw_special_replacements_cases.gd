extends RefCounted

## 第三冬特殊补员：1.7b 环形工事 / Alert 放置、2.4b Alert 被毁回池、07 每回合 1 Alert。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignRebuild := preload("res://works/third-winter/rules/campaign_rebuild.gd")
const ReplacementBank := preload("res://works/third-winter/rules/campaign_replacement_bank.gd")
const CampaignCombatLosses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const CampaignReplacementPhase := preload("res://works/third-winter/rules/campaign_replacement_phase.gd")
const RebuildView := preload("res://scripts/view/dnieper_rebuild_view.gd")

const BUNDLE_01 := "works/third-winter/data/packs/01-opening-data.json"
const BUNDLE_03 := "works/third-winter/data/packs/03-opening-data.json"
const BUNDLE_07 := "works/third-winter/data/packs/07-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var b01 := ScorpionData.read_for(BUNDLE_01, "01-dnepr-battles")
	expect.call(b01.ok, b01.get("errorMessage", "01 数据包可读"))
	if not b01.ok:
		return
	var data01: Dictionary = b01.value
	_check_01_specials(expect, data01)
	var b03 := ScorpionData.read_for(BUNDLE_03, "03-red-thunder")
	expect.call(b03.ok, b03.get("errorMessage", "03 数据包可读"))
	if b03.ok:
		_check_03_alert_nationality(expect, b03.value)
	var b07 := ScorpionData.read_for(BUNDLE_07, "07-hubes-pocket")
	expect.call(b07.ok, b07.get("errorMessage", "07 数据包可读"))
	if b07.ok:
		_check_07_alert(expect, b07.value)


static func _axis_rebuild_record(data: Dictionary) -> Dictionary:
	var created := Campaign.create_record(data.opening, 7.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "rebuild-consolidate",
			"replacementAward": null, "specialReplacements": [], "rolls": []}}
	return record


static func _check_01_specials(expect: Callable, data: Dictionary) -> void:
	var record := _axis_rebuild_record(data)
	var state: Dictionary = record.state
	ReplacementBank.credit_special(state, "axis", ["hedgehog", "alert"])
	var options: Variant = CampaignRebuild.options(state, "axis", data)
	expect.call(options is Dictionary, "01 轴心重建窗口可打开")
	if not (options is Dictionary):
		return
	var results: Array = options.special.results
	expect.call(results.size() == 2 and results[0].category == "hedgehog" and results[1].category == "alert",
		"1.7b 轴心特殊补员池保留 hedgehog + alert 顺序")
	expect.call(bool(results[0].supported) and bool(results[0].requiresHex)
		and bool(results[1].supported) and bool(results[1].requiresHex),
		"hedgehog 与 alert 均受支持且走选格入口")

	var hq_hex := _axis_hq_hex(state)
	expect.call(hq_hex != "" and CampaignRebuild.can_place_hedgehog(state, "axis", hq_hex, data),
		"补给线内的轴心 HQ 格可放环形工事")
	var hex_rows: Array = RebuildView.hex_actions(options, state, data, "axis", 0, hq_hex)
	var hedgehog_row: Variant = _row_for_category(hex_rows, "hedgehog")
	expect.call(hedgehog_row is Dictionary, "目标格菜单出现环形工事特殊补员")
	var bad_hex: Dictionary = CampaignRebuild.apply(state, "axis",
		{"type": "apply-campaign-special-replacement", "index": 0, "category": "hedgehog",
			"hex": "Z99.99"}, data)
	expect.call(not bad_hex.ok and bad_hex.errorCode == "campaign_special_hedgehog_not_in_trace",
		"补给线外的格拒绝放环形工事")
	var placed_hh: Dictionary = CampaignRebuild.apply(state, "axis",
		{"type": "apply-campaign-special-replacement", "index": 0, "category": "hedgehog",
			"hex": hq_hex}, data)
	expect.call(placed_hh.ok, placed_hh.get("errorMessage", "环形工事可放到补给线内格"))
	if placed_hh.ok:
		var next: Dictionary = placed_hh.value
		var found := false
		for entry: Variant in next.opening.hedgehogs:
			if entry is Dictionary and str(entry.get("hex", "")) == hq_hex \
					and int(entry.get("level", 0)) == 1:
				found = true
		expect.call(found, "环形工事以 Level-1 写入 opening.hedgehogs")
		expect.call(ReplacementBank.special_results(next, "axis") == ["alert"],
			"环形工事消耗对应特殊补员结果")
		state = next

	ReplacementBank.credit_special(state, "axis", ["hedgehog"])
	var duplicate_hh: Dictionary = CampaignRebuild.apply(state, "axis",
		{"type": "apply-campaign-special-replacement", "index": 1, "category": "hedgehog",
			"hex": hq_hex}, data)
	expect.call(not duplicate_hh.ok and duplicate_hh.errorCode == "campaign_special_hedgehog_exists",
		"1.7b 已有环形工事的格不能再放")

	# Alert 放置到合适的轴心 HQ；再被消灭后回到离图池（2.4b）。
	var destinations: Array = CampaignRebuild.alert_destinations(state, "axis", data)
	expect.call(not destinations.is_empty(), "01 Alert 有合法 HQ 落点")
	var alert_dest := str(destinations[0]) if not destinations.is_empty() else ""
	var pool_before: int = (state.opening.availableAlerts as Array).size()
	var alert_row: Variant = _row_for_category(hex_rows if alert_dest == hq_hex else
		RebuildView.hex_actions(options, state, data, "axis", 0, alert_dest), "alert")
	expect.call(alert_row is Dictionary, "目标格菜单出现 Alert 特殊补员")
	if alert_dest != "":
		var placed_alert: Dictionary = CampaignRebuild.apply(state, "axis",
			{"type": "apply-campaign-special-replacement", "index": 0, "category": "alert",
				"hex": alert_dest}, data)
		expect.call(placed_alert.ok, placed_alert.get("errorMessage", "Alert 可从池抽取并放到合适 HQ"))
		if placed_alert.ok:
			var after: Dictionary = placed_alert.value
			var unit_id := str(after.lastSpecialRebuild.get("counterId", ""))
			var unit: Dictionary = after.opening.units.get(unit_id, {})
			expect.call(unit.get("hex", "") == alert_dest and unit.get("side", "") == "axis"
				and not unit.get("deadPile", false), "抽出的 Alert 落在目标 HQ 格")
			expect.call(str(unit.get("nation", "")) == "Ge" and bool(unit.get("isAlert", false)),
				"抽出的 Alert 带德军国籍与 Alert 标记")
			expect.call((after.opening.availableAlerts as Array).size() == pool_before - 1,
				"抽走一枚 Alert 后离图池减少 1")
			expect.call(ReplacementBank.special_results(after, "axis") == ["hedgehog"],
				"Alert 消耗对应特殊补员结果")
			var killed: Dictionary = CampaignCombatLosses.apply(after, {unit_id: 1}, data)
			expect.call(killed.ok, killed.get("errorMessage", "Alert 整枚损失入账"))
			if killed.ok:
				var dead_state: Dictionary = killed.value
				expect.call(bool(dead_state.opening.units[unit_id].get("deadPile", false)),
					"被消灭的 Alert 进死亡堆记录")
				var returned := false
				for entry: Variant in dead_state.opening.availableAlerts:
					if entry is Dictionary and str(entry.get("id", "")) == unit_id:
						returned = true
				expect.call(returned and (dead_state.opening.availableAlerts as Array).size() == pool_before,
					"TTW 2.4b：被消灭的 Alert 回到离图 Alert 池")


## 03–06 的 rebuild 目录未收录离图 Alert 模板：仍须按 2.4b（德军后方部队）限定德军 HQ，
## 并允许 Kessel HQ，不能因目录缺项放宽到匈/罗 HQ 或漏掉 Kessel。
static func _check_03_alert_nationality(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 7.0, data)
	var state: Dictionary = created.value.state
	var destinations: Array = CampaignRebuild.alert_destinations(state, "axis", data)
	expect.call(not destinations.is_empty(), "03 Alert 有合法德军 HQ 落点")
	var kessel_hex := ""
	var foreign_hex := ""
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) != "axis" or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		var profile: Dictionary = data.view.catalog.rebuild.get(str(unit.get("definition", "")), {})
		if str(unit.get("hqKind", "")) == "kessel":
			kessel_hex = hex
		elif str(profile.get("nation", "")) != "Ge" and foreign_hex == "":
			foreign_hex = hex
	expect.call(kessel_hex != "" and destinations.has(kessel_hex),
		"03 Alert 可按 2.4b 放到 Kessel HQ")
	expect.call(foreign_hex != "" and not destinations.has(foreign_hex)
		and not CampaignRebuild.can_place_alert(state, "axis", foreign_hex, data),
		"03 Alert 不会误放到匈/罗等非德军 HQ")


static func _check_07_alert(expect: Callable, data: Dictionary) -> void:
	var created := Campaign.create_record(data.opening, 7.0, data)
	var state: Dictionary = created.value.state
	state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "variable-replacements",
			"replacementAward": null, "specialReplacements": [], "rolls": []}}
	var pool_before: int = (state.opening.availableAlerts as Array).size()
	var rolled: Dictionary = CampaignReplacementPhase.apply(state, "axis",
		{"type": "roll-campaign-replacements"}, data)
	expect.call(rolled.ok, rolled.get("errorMessage", "07 轴心领取固定 Pax/Alert"))
	if not rolled.ok:
		return
	var next: Dictionary = rolled.value
	var window: Dictionary = next.reinforcement.window
	expect.call(int(next.campaign.replacementPools.axis.pax) == 1,
		"07 轴心每回合 1 Pax 仍入账")
	expect.call(window.segment == "rebuild-consolidate"
		and window.specialReplacements == ["alert"],
		"07 p.51 每回合 1 Alert 并入特殊补员窗口")
	expect.call(ReplacementBank.special_results(next, "axis") == ["alert"],
		"07 的 Alert 进入可执行特殊补员结果")
	expect.call((next.opening.availableAlerts as Array).size() == pool_before,
		"领取本身不预先扣减 Alert 池，抽取发生在落位时")


static func _row_for_category(rows: Array, category: String) -> Variant:
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		for action: Variant in (row as Dictionary).get("actions", []):
			if action is Dictionary and str((action as Dictionary).get("category", "")) == category:
				return row
	return null


static func _axis_hq_hex(state: Dictionary) -> String:
	for raw_id: Variant in state.opening.units:
		var unit: Dictionary = state.opening.units[raw_id]
		if str(unit.get("side", "")) == "axis" and str(unit.get("kind", "")) == "hq" \
				and str(unit.get("hex", "")) != "" and not str(unit.get("hqKind", "")) == "kessel":
			return str(unit.hex)
	return ""