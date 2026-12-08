extends RefCounted

## 01–07 默认警戒池：池上限、随机抽取位、开局落子和剩余池。
## 08/09 保留各自初设器，不写 alertDraws，避免同一本剧本抽两次。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")

const CASES := [
	{"n": 1, "folder": "01-dnepr-battles", "pack": 12, "draw": 9, "remain": 3, "mot": 2},
	{"n": 2, "folder": "02-gotterdammerung", "pack": 11, "draw": 11, "remain": 0, "mot": 1},
	{"n": 3, "folder": "03-red-thunder", "pack": 12, "draw": 11, "remain": 1, "mot": 2},
	{"n": 4, "folder": "04-mansteins-fire-brigade", "pack": 12, "draw": 5, "remain": 7, "mot": 2},
	{"n": 5, "folder": "05-ii-ss-pz-corps-strike", "pack": 12, "draw": 4, "remain": 8, "mot": 2},
	{"n": 6, "folder": "06-rumanian-finish", "pack": 12, "draw": 7, "remain": 5, "mot": 2},
	{"n": 7, "folder": "07-hubes-pocket", "pack": 11, "draw": 9, "remain": 2, "mot": 1},
]

const FIXED_MOT := {"2": "campaign-setup:740", "7": "campaign-setup:214"}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for row: Dictionary in CASES:
		_check(expect, row)
	_check_special(expect)


static func _check(expect: Callable, row: Dictionary) -> void:
	var number := int(row.n)
	var path := "works/third-winter/data/packs/%02d-opening-data.json" % number
	var bundle := ScorpionData.read_for(path, str(row.folder))
	expect.call(bundle.ok, bundle.get("errorMessage", "%02d 数据包可读（警戒池）" % number))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var opening: Dictionary = data.opening
	var pool: Array = opening.get("alertPool", [])
	var draws: Array = opening.get("alertDraws", [])
	expect.call(pool.size() == int(row.pack), "%02d 警戒池 %d 枚 · 实 %d" % [number, int(row.pack), pool.size()])
	expect.call(draws.size() > 0, "%02d 有随机警戒抽取位" % number)
	var total := 0
	for site: Dictionary in draws:
		total += int(site.get("count", 1))
	expect.call(total == int(row.draw), "%02d 随机警戒 %d 枚 · 实 %d" % [number, int(row.draw), total])
	expect.call(pool.size() - total == int(row.remain),
		"%02d 抽后余池 %d 枚 · 实 %d" % [number, int(row.remain), pool.size() - total])

	var mot := 0
	for entry: Dictionary in pool:
		if str(entry.get("definition", "")) == "land:id:4012":
			mot += 1
	expect.call(mot == int(row.mot), "%02d 池内 Mot 警戒营 %d 枚 · 实 %d" % [number, int(row.mot), mot])

	var record := Campaign.create_record(opening, 2.0, data)
	expect.call(record.ok, record.get("errorMessage", "%02d 开局可建" % number))
	if not record.ok:
		return
	var state: Dictionary = record.value.state
	var units: Dictionary = state.opening.units
	var drawn: Array = state.opening.drawnAlerts
	var remaining: Array = state.opening.availableAlerts
	expect.call(int(state.rng.drawCount) == 0, "%02d 初设抽取不推进玩家骰序" % number)
	expect.call(drawn.size() == total, "%02d 开局落警戒营 %d 枚 · 实 %d" % [number, total, drawn.size()])
	expect.call(remaining.size() == int(row.remain),
		"%02d 开局余池 %d 枚 · 实 %d" % [number, int(row.remain), remaining.size()])
	var seen := {}
	for entry: Dictionary in drawn:
		var id := str(entry.get("id", ""))
		expect.call(not seen.has(id), "%02d 抽取编号不重复：%s" % [number, id])
		seen[id] = true
		expect.call(units.has(id), "%02d 抽取算子已写入初设：%s" % [number, id])
		if units.has(id):
			var unit: Dictionary = units[id]
			expect.call(str(unit.get("hex", "")) == str(entry.get("hex", "")),
				"%02d 抽取算子按位落格：%s" % [number, id])
			expect.call((data.hexIds as Array).has(str(unit.get("hex", ""))),
				"%02d 抽取算子格号有效：%s" % [number, id])

	if FIXED_MOT.has(str(number)):
		var fixed_id := str(FIXED_MOT[str(number)])
		expect.call(units.has(fixed_id), "%02d 固定 Mot 仍在图上：%s" % [number, fixed_id])
		expect.call(not seen.has(fixed_id), "%02d 固定 Mot 不重复抽取" % number)
	if number == 1:
		expect.call(not units.has("01-alert:1"), "01 静态警戒营已移除，改由池抽取")


static func _check_special(expect: Callable) -> void:
	var scorpion := ScorpionData.read_for("works/third-winter/data/packs/08-opening-data.json", "08-korsun-pocket")
	expect.call(scorpion.ok, "08 数据包可读（警戒池）")
	if scorpion.ok:
		var scorpion_pool: Array = scorpion.value.opening.get("alertPool", scorpion.value.opening.get("pool", []))
		expect.call(scorpion_pool.size() == 4, "08 警戒池仍为 4 枚")
		expect.call(not scorpion.value.opening.has("alertDraws"), "08 保留自己的 opening 抽取")
	var kirovograd := ScorpionData.read_for("works/third-winter/data/packs/09-opening-data.json",
		"09-kirovograd-armor-defense")
	expect.call(kirovograd.ok, "09 数据包可读（警戒池）")
	if kirovograd.ok:
		expect.call((kirovograd.value.opening.get("alertPool", []) as Array).size() == 11,
			"09 警戒池仍为 11 枚")
		expect.call(not kirovograd.value.opening.has("alertDraws"), "09 保留自己的 deployment 抽取")
