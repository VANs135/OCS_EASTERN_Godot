extends RefCounted

## 07/09 的补员闸：由包 `view.scenario.noReplacementSides` 按阵营驱动。
## 原文：07 p.49 苏军 "There are no Replacements at all."；p.51 轴心「9 SP per turn and 1 Pax
## and 1 Alert unit per turn」＋p.52 的 5 Apr 起掷骰到 AR5 Eq；09 p63「不进行补员掷骰」
## 与 p62「没有轴心国补员」，双方都挡。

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
	expect.call(Flags.no_replacement_sides(packs["07"]) == ["soviet"],
		"07 只有苏军没有补员")
	expect.call(Flags.no_replacement_sides(packs["09"]) == ["axis", "soviet"],
		"09 双方都没有补员")
	expect.call(Flags.has_replacements(packs["02"]), "02 双方都有补员表")
	# 07 p.51/p.52：轴心 1 Pax per turn，且 5 Apr 起单骰到 AR5 Eq。
	var axis: Dictionary = Reinforcement.rules(packs["07"], "axis")
	expect.call(int(axis.get("fixedPax", 0)) == 1, "07 轴心每回合固定 1 Pax")
	var schedule: Array = axis.get("scheduledReplacements", [])
	expect.call(schedule.size() == 1 and int((schedule[0] as Dictionary).turn) == 5
		and int((schedule[0] as Dictionary).rating) == 5
		and ((schedule[0] as Dictionary).quantities as Array) == [1, 1, 2, 2, 3, 3],
		"07 轴心 5 Apr 起按 1-2/3-4/5-6 领 1/2/3 个 AR5 Eq")
	var soviet: Dictionary = Reinforcement.rules(packs["07"], "soviet")
	expect.call(int(soviet.get("fixedPax", 0)) == 0
		and (soviet.get("scheduledReplacements", []) as Array).is_empty(),
		"07 苏军没有固定 Pax 与日程补员")
	_check_roll(expect, packs)
	_check_supply_skip_segment(expect, packs)
	_check_legacy_skip(expect, packs)


## 07 苏军、09 双方：掷表入口直接拒绝，不改状态、不掷骰。07 轴心：不掷主表，直接到账 1 Pax。
static func _check_roll(expect: Callable, packs: Dictionary) -> void:
	for key: String in ["07", "09"]:
		var data: Dictionary = packs[key]
		for side: String in ["soviet", "axis"]:
			var record := _record(data, side, "variable-replacements")
			record.state.turn = 3
			var before := int(record.state.rng.drawCount)
			var rolled: Dictionary = Campaign.submit(record, side,
				{"id": "no-replacement-roll", "expectedRevision": record.revision,
					"action": {"type": "roll-campaign-replacements"}}, data)
			if key == "07" and side == "axis":
				expect.call(rolled.ok and int(rolled.value.record.state.rng.drawCount) == before
					and int(rolled.value.record.state.campaign.replacementPools.axis.pax) == 1,
					"07 axis 不掷主表，直接到账 1 Pax")
				continue
			expect.call(not rolled.ok and rolled.get("errorCode", "") == "campaign_replacements_none",
				"%s %s 不能掷补员表" % [key, side])
			expect.call(int(record.state.rng.drawCount) == before, "%s %s 拒绝时不耗骰" % [key, side])


## 首回合跳补给后该进哪一段：07 苏军直接进重建合并、07 轴心进补员段；02 照常进补员段。
static func _check_supply_skip_segment(expect: Callable, packs: Dictionary) -> void:
	var seven: Dictionary = packs["07"]
	var record := _record(seven, "soviet", "supply")
	var skipped: Dictionary = Campaign.submit(record, "soviet",
		{"id": "skip-supply", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_SUPPLY}}, seven)
	expect.call(skipped.ok, skipped.get("errorMessage", "07 苏军首回合可跳补给表"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "rebuild-consolidate",
			"07 苏军跳补给后直接进重建合并")
	record = _record(seven, "axis", "supply")
	skipped = Campaign.submit(record, "axis",
		{"id": "skip-supply", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_SUPPLY}}, seven)
	expect.call(skipped.ok, skipped.get("errorMessage", "07 轴心首回合可跳补给表"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "variable-replacements",
			"07 轴心跳补给后进补员段领 1 Pax")
	var two: Dictionary = packs["02"]
	record = _record(two, "soviet", "supply")
	skipped = Campaign.submit(record, "soviet",
		{"id": "skip-supply", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_SUPPLY}}, two)
	expect.call(skipped.ok, skipped.get("errorMessage", "02 首回合可跳补给表"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "variable-replacements",
			"02 跳补给后照常进补员段")


## 旧存档停在补员段：没有补员的阵营允许直接放行进重建合并，不必等首回合跳表登记。
static func _check_legacy_skip(expect: Callable, packs: Dictionary) -> void:
	var data: Dictionary = packs["07"]
	var record := _record(data, "soviet", "variable-replacements")
	record.state.turn = 5
	var skipped: Dictionary = Campaign.submit(record, "soviet",
		{"id": "skip-replacements", "expectedRevision": record.revision,
			"action": {"type": Campaign.SKIP_REPLACEMENTS}}, data)
	expect.call(skipped.ok, skipped.get("errorMessage", "07 苏军第 5 回合可放行补员段"))
	if skipped.ok:
		expect.call(str(skipped.value.record.state.reinforcement.window.segment) == "rebuild-consolidate",
			"07 苏军无补员表放行后进重建合并")


static func _record(data: Dictionary, side: String, segment: String) -> Dictionary:
	var created := Campaign.create_record(data.opening, 4.0, data)
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": side, "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "ordinary",
		"window": {"settledOrders": [], "segment": segment,
			"replacementAward": null, "specialReplacements": [], "rolls": []}}
	return record