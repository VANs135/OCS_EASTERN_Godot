extends RefCounted

## 07/09「没有补员」闸：由包 `view.scenario.noReplacements` 驱动，双方都挡。
## 原文：07 p.49/p.54 "There are no replacements at all."；
## 09 p63「不进行补员掷骰」（苏军）+ p62「没有轴心国补员」（轴心）。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Flags := preload("res://works/third-winter/rules/campaign_scenario_flags.gd")
const Reinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")

const PACKS := [["07", "07-hubes-pocket"], ["09", "09-kirovograd-armor-defense"],
	["02", "02-gotterdammerung"]]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var packs := {}
	for entry: Array in PACKS:
		var bundle := ScorpionData.read_for(
			"works/third-winter/data/packs/%s-opening-data.json" % entry[0], str(entry[1]))
		expect.call(bundle.ok, bundle.get("errorMessage", "%s 数据包可读" % entry[0]))
		if not bundle.ok:
			return
		packs[str(entry[0])] = bundle.value
	expect.call(not Flags.has_replacements(packs["07"]) and not Flags.has_replacements(packs["09"]),
		"07/09 声明没有补员表")
	expect.call(Flags.has_replacements(packs["02"]), "02 有补员表")
	# 原文 p.49/p.54：没有补员、不用 RVGK，所以包里不该留固定 Pax 或日程补员。
	for side: String in ["soviet", "axis"]:
		var rule: Dictionary = Reinforcement.rules(packs["07"], side)
		expect.call(int(rule.get("fixedPax", 0)) == 0 and (rule.get("scheduledReplacements", []) as Array).is_empty(),
			"07 %s 不含固定 Pax 与日程补员" % side)
	_check_roll_refused(expect, packs)
	_check_supply_skip_segment(expect, packs)
	_check_legacy_skip(expect, packs)


## 掷表入口：两边都拒绝，且不改状态、不掷骰。
static func _check_roll_refused(expect: Callable, packs: Dictionary) -> void:
	for key: String in ["07", "09"]:
		var data: Dictionary = packs[key]
		for side: String in ["soviet", "axis"]:
			var record := _record(data, side, "variable-replacements")
			record.state.turn = 3
			var before := int(record.state.rng.drawCount)
			var rolled: Dictionary = Campaign.submit(record, side,
				{"id": "no-replacement-roll", "expectedRevision": record.revision,
					"action": {"type": "roll-campaign-replacements"}}, data)
			expect.call(not rolled.ok and rolled.get("errorCode", "") == "campaign_replacements_none",
				"%s %s 不能掷补员表" % [key, side])
			expect.call(int(record.state.rng.drawCount) == before, "%s %s 拒绝时不耗骰" % [key, side])


## 首回合跳补给后该进哪一段：07 没有补员表，直接进重建合并；02 照常进补员段。
static func _check_supply_skip_segment(expect: Callable, packs: Dictionary) -> void:
	var seven: Dictionary = packs["07"]
	var record := _record(seven, "soviet", "supply")
	var skipped: Dictionary = Campaign.submit(record, "soviet",
		{"id": "skip-supply", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_SUPPLY}}, seven)
	expect.call(skipped.ok, skipped.get("errorMessage", "07 首回合可跳补给表"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "rebuild-consolidate",
			"07 跳补给后直接进重建合并")
	var two: Dictionary = packs["02"]
	record = _record(two, "soviet", "supply")
	skipped = Campaign.submit(record, "soviet",
		{"id": "skip-supply", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_SUPPLY}}, two)
	expect.call(skipped.ok, skipped.get("errorMessage", "02 首回合可跳补给表"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "variable-replacements",
			"02 跳补给后照常进补员段")


## 旧存档停在补员段：没有补员表时允许直接放行进重建合并，不必等首回合跳表登记。
static func _check_legacy_skip(expect: Callable, packs: Dictionary) -> void:
	var data: Dictionary = packs["07"]
	var record := _record(data, "soviet", "variable-replacements")
	record.state.turn = 5
	var skipped: Dictionary = Campaign.submit(record, "soviet",
		{"id": "skip-replacements", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_REPLACEMENTS}}, data)
	expect.call(skipped.ok, skipped.get("errorMessage", "07 第 5 回合可放行补员段"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "rebuild-consolidate",
			"07 无补员表放行后进重建合并")


static func _record(data: Dictionary, side: String, segment: String) -> Dictionary:
	var created := Campaign.create_record(data.opening, 4.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": segment,
			"replacementAward": null, "specialReplacements": [], "rolls": []}}
	return record