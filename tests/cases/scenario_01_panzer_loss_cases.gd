extends RefCounted

## TTW §2.4c：第聂伯河东岸分界（B9.35 西北格边 → D12.1 西北入海口）与轴心装甲损失检定。
## 几何口径由用户 2026-12-07 定稿；规则原文见专规第 8 页 2.4c。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignPanzerLoss := preload("res://works/third-winter/rules/campaign_panzer_loss.gd")
const DnieperBank := preload("res://works/third-winter/rules/campaign_east_bank.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_boundary(expect, data)
	_check_sides(expect, data)
	_check_loss(expect, data)


static func _check_boundary(expect: Callable, data: Dictionary) -> void:
	var raw := WorkRules.east_bank_boundary(data)
	expect.call(not raw.is_empty(), "2.4c 地图规则载入东岸分界")
	expect.call(str(raw.get("from", "")) == "B9.35", "2.4c 起点是 B9.35")
	expect.call(str(raw.get("to", "")) == "D12.1", "2.4c 终点是 D12.1")
	expect.call((raw.get("edges", []) as Array).size() == 251, "2.4c 河流边序 251 段")
	expect.call(str((raw.get("edges", []) as Array)[0]) == "B8.35|B9.35",
		"2.4c 首段是 B9.35 西北格边")
	expect.call(str((raw.get("edges", []) as Array)[250]) == "D11.2|D12.1",
		"2.4c 末段是 D12.1 西北入海口")
	var valid := DnieperBank.check_boundary(data)
	expect.call(valid.ok, valid.get("errorMessage", "2.4c 边序全部在图谱上"))


static func _check_sides(expect: Callable, data: Dictionary) -> void:
	var east := {
		"B9.35": true, "B10.35": true, "B5.24": true, "B30.0": true,
		"B41.6": true, "B42.6": true, "D45.24": true, "D44.15": true,
		"D45.15": true, "D45.16": true, "D12.1": true,
	}
	for hex: String in east:
		expect.call(DnieperBank.is_east(hex, data), "2.4c %s 判为东岸" % hex)
	var west := {
		"B8.35": true, "B3.24": true, "B4.23": true, "B4.24": true,
		"B17.7": true, "B17.8": true, "B18.7": true, "D14.3": true,
		"B29.0": true, "D44.24": true, "D11.2": true,
	}
	for hex: String in west:
		expect.call(not DnieperBank.is_east(hex, data), "2.4c %s 判为西岸" % hex)
	expect.call(DnieperBank.is_east("B5.24", data) and not DnieperBank.is_east("B4.24", data),
		"2.4c 基辅跨两岸按逐格判")
	var all := DnieperBank.east_hexes(data)
	expect.call(all.size() == 2776, "2.4c 全图东岸 2776 格（实 %d）" % all.size())


static func _check_loss(expect: Callable, data: Dictionary) -> void:
	var turn_one := _record(data, 4.0)
	var view := DnieperView.project(turn_one, {}, data, "axis")
	expect.call(_has_action(view.actions, "panzer-loss-roll"), "2.4c 增援日程给出装甲损失掷骰入口")
	var blocked: Dictionary = Campaign.submit(turn_one, "axis",
		{"id": "arrive-before-loss", "expectedRevision": turn_one.revision,
			"action": {"type": "execute-scheduled-reinforcement",
				"orderId": "campaign-reinforcement:1:1", "placements": []}}, data)
	expect.call(not blocked.ok
		and str(blocked.get("errorCode", "")) != "campaign_panzer_loss_required",
		"2.4c 不在阶段内提前封锁增援令（只要求在关闭日程前完成检定）")
	var close_blocked: Dictionary = Campaign.submit(turn_one, "axis",
		{"id": "close-before-loss", "expectedRevision": turn_one.revision,
			"action": {"type": "complete-scheduled-reinforcements"}}, data)
	expect.call(not close_blocked.ok
		and str(close_blocked.get("errorCode", "")) == "campaign_panzer_loss_required",
		"2.4c 未检定前不能关闭日程")

	var no_loss := {}
	var loss := {}
	for seed in range(1, 30):
		var record := _record(data, float(seed))
		var rolled: Dictionary = Campaign.submit(record, "axis",
			{"id": "roll:%d" % seed, "expectedRevision": record.revision,
				"action": {"type": CampaignPanzerLoss.TYPE_ROLL}}, data)
		if not rolled.ok:
			continue
		var state: Dictionary = rolled.value.record.state
		var row := CampaignPanzerLoss.ledger(state)
		if bool(row.get("loss", false)):
			if loss.is_empty():
				loss = rolled.value.record
		elif no_loss.is_empty():
			no_loss = rolled.value.record
		if not no_loss.is_empty() and not loss.is_empty():
			break

	expect.call(not no_loss.is_empty(), "2.4c 找到 2-6 无损失样本")
	if not no_loss.is_empty():
		var row := CampaignPanzerLoss.ledger(no_loss.state)
		expect.call(int(row.total) >= 2 and int(row.total) <= 6, "2.4c 无损失骰点 %d" % int(row.total))
		expect.call(CampaignPanzerLoss.completed(no_loss.state), "2.4c 无损失即完成本回合检定")
		var again: Dictionary = Campaign.submit(no_loss, "axis",
			{"id": "roll-again", "expectedRevision": no_loss.revision,
				"action": {"type": CampaignPanzerLoss.TYPE_ROLL}}, data)
		expect.call(not again.ok, "2.4c 同回合不能重复掷骰")

	expect.call(not loss.is_empty(), "2.4c 找到 7-12 损失样本")
	if loss.is_empty():
		return
	var row := CampaignPanzerLoss.ledger(loss.state)
	expect.call(int(row.total) >= 7 and int(row.total) <= 12, "2.4c 损失骰点 %d" % int(row.total))
	expect.call(CampaignPanzerLoss.pending(loss.state), "2.4c 损失后进入选单位状态")
	var pool := CampaignPanzerLoss.candidates(loss.state, data)
	expect.call((pool.east as Array).size() == 9, "2.4c 开局东岸黄色装甲 9 枚")
	expect.call((pool.west as Array).size() == 11, "2.4c 开局西岸黄色装甲 11 枚")
	expect.call((pool.choices as Array).size() == (pool.east as Array).size(),
		"2.4c 东岸有候选时只能从东岸选")
	for item: Variant in row.choices:
		expect.call(bool((item as Dictionary).get("east", false)), "2.4c 候选全部在东岸")
	var west_id := str(((pool.west as Array)[0] as Dictionary).id) if not (pool.west as Array).is_empty() else ""
	if west_id != "":
		var bad: Dictionary = Campaign.submit(loss, "axis",
			{"id": "choose-west", "expectedRevision": loss.revision,
				"action": {"type": CampaignPanzerLoss.TYPE_CHOOSE, "unitId": west_id}}, data)
		expect.call(not bad.ok
			and str(bad.get("errorCode", "")) == "campaign_panzer_loss_target",
			"2.4c 东岸有候选时拒绝选西岸单位")
	var chosen_id := str(((row.choices as Array)[0] as Dictionary).id)
	var chosen_hex := str(((row.choices as Array)[0] as Dictionary).hex)
	var picked: Dictionary = Campaign.submit(loss, "axis",
		{"id": "choose", "expectedRevision": loss.revision,
			"action": {"type": CampaignPanzerLoss.TYPE_CHOOSE, "unitId": chosen_id}}, data)
	expect.call(picked.ok, picked.get("errorMessage", "2.4c 可以选定损失单位"))
	if not picked.ok:
		return
	var next: Dictionary = picked.value.record.state
	var unit: Dictionary = next.opening.units[chosen_id]
	expect.call(unit.get("deadPile", false) == true and str(unit.get("hex", "")) == "",
		"2.4c 损失单位进死人堆并离图（%s @ %s）" % [chosen_id, chosen_hex])
	expect.call(int(unit.get("stepsLost", 0)) == int(unit.get("printedSteps", 1)),
		"2.4c 损失一步即整枚消灭")
	var destroyed := false
	for entry: Variant in next.get("destroyedUnits", []):
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == chosen_id:
			destroyed = true
	expect.call(destroyed, "2.4c 损失记入 destroyedUnits")
	expect.call(CampaignPanzerLoss.completed(next), "2.4c 选定后本回合检定完成")
	expect.call(str(CampaignPanzerLoss.ledger(next).get("chosen", "")) == chosen_id,
		"2.4c 账本记录被选单位")

	var turn_four := _record(data, 4.0)
	turn_four.state.turn = 4
	expect.call(not CampaignPanzerLoss.due(turn_four.state, data, "axis"), "2.4c 第 4 回合起不再检定")
	var turn_four_view := DnieperView.project(turn_four, {}, data, "axis")
	expect.call(not _has_action(turn_four_view.actions, "panzer-loss"),
		"2.4c 第 4 回合后视图不再给出装甲损失检定入口")
	var no_flag := {"view": {"scenario": {"panzerLoss": false}}}
	expect.call(not CampaignPanzerLoss.flag(no_flag), "2.4c 未启用的剧本不检定")


static func _record(data: Dictionary, seed: float) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, seed, data).value
	record.state.cursor = {"first": "axis", "phasing": "axis", "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": "scheduled", "rolls": []}}
	return record


static func _has_action(actions: Array, needle: String) -> bool:
	for entry: Variant in actions:
		if entry is Dictionary and needle in str((entry as Dictionary).get("key", "")):
			return true
	return false
