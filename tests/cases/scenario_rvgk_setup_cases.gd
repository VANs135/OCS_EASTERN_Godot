extends RefCounted

## TTW 3.5 的 RVGK 盒在剧本初设里的落位与盒内容（对照 Scenario Book 原文）：
## 01 p.1–6：RVGK-1 标记 D60.19、RVGK-2 标记 B43.20；四张表共 86 枚；
## 02 p.11：RVGK-1 标记 D60.19、RVGK-2 标记 B17.29，盒内容 49 / 26 枚；
## 03 p.22–23：RVGK-1 标记 C58.35（接缝重复行，实体格 A58.1）、RVGK-2 标记 A45.20，25 / 32 枚；
## 05 p.37/p.40：只印 RVGK-2 标记 A45.20，盒内容 14 + 22 = 36 枚，且明示豁免 3.5b 最低保有量；
## 06 p.43：只印 RVGK-1 标记 C58.35，盒内容 2 + 27 = 29 枚，同样豁免 3.5b；
## 04 p.33「Do not use the RVGK box in this scenario」，因此不查 3.5b 最低保有量。
##
## 建库缺陷（本用例锁住的回归）：02/03 的盒内容曾被整堆放在标记格上（等于开局就在盘面上）；
## 01/05/06 的盒内容一度整批缺失，盒空则 3.5b/3.5c/3.5d 全部空转。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Rvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")

const PACKS := {
	"01": {"path": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles"},
	"02": {"path": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung"},
	"03": {"path": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder"},
	"04": {"path": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade"},
	"05": {"path": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike"},
	"06": {"path": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish"},
}

## 原文逐条点数的盒内容（Ready + Rebuilding 合起来）。
const BOX_COUNTS := {
	"01": {"RVGK-1": 29, "RVGK-2": 57},
	"02": {"RVGK-1": 49, "RVGK-2": 26},
	"03": {"RVGK-1": 25, "RVGK-2": 32},
	"05": {"RVGK-2": 36},
	"06": {"RVGK-1": 29},
}

const MARKERS := {
	"01": {"RVGK-1": "D60.19", "RVGK-2": "B43.20"},
	"02": {"RVGK-1": "D60.19", "RVGK-2": "B17.29"},
	"03": {"RVGK-1": "A58.1", "RVGK-2": "A45.20"},
	"05": {"RVGK-2": "A45.20"},
	"06": {"RVGK-1": "C58.35"},
}

## 原文明示豁免或明示不用盒的剧本，不查 3.5b 最低保有量。
const NO_MINIMUMS := ["04", "05", "06"]

## 剧本本身印出来的 RVGK 盒装不满 3.5b 五档时，需求按初设可入盒的数量封顶（用户口径：
## 场上绝对数量不足就不是硬性要求）。03 印的盒里没有坦克集团军 HQ、炮兵师只给 1 个。
const CAPS := {
	"03": {"artillery-divisions": 1, "tank-army-hq": 0},
}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for number: String in ["01", "02", "03", "05", "06"]:
		_test_pack(number, expect)
	_test_no_rvgk(expect)


static func _load(number: String, expect: Callable) -> Dictionary:
	var spec: Dictionary = PACKS[number]
	var bundle := ScorpionData.read_for(str(spec.path), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读" % number)
	if not bundle.ok:
		return {}
	var data: Dictionary = bundle.value
	var made := Campaign.create_record(data.opening, 5.0, data)
	expect.call(made.ok, "%s 可建盘" % number)
	if not made.ok:
		return {}
	return {"data": data, "state": made.value.state}


static func _test_pack(number: String, expect: Callable) -> void:
	var loaded := _load(number, expect)
	if loaded.is_empty():
		return
	var data: Dictionary = loaded.data
	var state: Dictionary = loaded.state
	var markers: Dictionary = MARKERS[number]
	for box_id: String in markers:
		expect.call(Rvgk.marker_hex(state, data, box_id) == str(markers[box_id]),
			"%s %s 标记在 %s" % [number, box_id, markers[box_id]])
	# 原文没印的那一盒：没有标记格，3.5c/3.5d 自然不可用。
	if markers.size() == 1:
		var other := "RVGK-2" if markers.has("RVGK-1") else "RVGK-1"
		expect.call(Rvgk.marker_hex(state, data, other) == "",
			"%s 没有印 %s 标记" % [number, other])
	var counts: Dictionary = BOX_COUNTS[number]
	for box_id: String in counts:
		var ids: Array = Rvgk.box_units(state, box_id)
		expect.call(ids.size() == int(counts[box_id]),
			"%s %s 盒内 %d 枚（原文 %d）" % [number, box_id, ids.size(), int(counts[box_id])])
		var leaked := 0
		var unnamed := 0
		var definitions: Dictionary = data.view.catalog.definitions
		for id: String in ids:
			var unit: Dictionary = state.opening.units[id]
			if str(unit.get("hex", "")) != "":
				leaked += 1
			if str(unit.get("rvgkBox", "")) != box_id:
				leaked += 1
			var definition: Variant = definitions.get(str(unit.get("definition", "")))
			if not definition is Dictionary or str(definition.get("name", "")) == "":
				unnamed += 1
		expect.call(leaked == 0, "%s %s 盒内部队没有留在盘面格、也没串盒" % [number, box_id])
		expect.call(unnamed == 0, "%s %s 盒内每枚都能查到目录定义" % [number, box_id])
	if not NO_MINIMUMS.has(number):
		# 盒内容要能被 3.5b 计成编队；各档需求按剧本初设能入盒的数量封顶，开局就该达标。
		var report: Dictionary = Rvgk.minimums(state, data)
		for key: String in report:
			expect.call(int(report[key]["gap"]) == 0,
				"%s %s 开局达标（%d/%d）" % [number, key,
					int(report[key]["have"]), int(report[key]["need"])])
		expect.call(int(report["tank-mech-corps"]["need"]) == 6, "%s 装甲军需求仍是 6" % number)
		if CAPS.has(number):
			var caps: Dictionary = CAPS[number]
			for key: String in caps:
				expect.call(int(report[key]["need"]) == int(caps[key]),
					"%s %s 需求按初设封顶为 %d" % [number, key, int(caps[key])])


static func _test_no_rvgk(expect: Callable) -> void:
	var loaded := _load("04", expect)
	if loaded.is_empty():
		return
	var data: Dictionary = loaded.data
	var report: Dictionary = Rvgk.minimums(loaded.state, data)
	var need := 0
	for key: String in report:
		need += int(report[key].need)
	expect.call(need == 0, "04 不查 3.5b 最低保有量（合计需求 %d）" % need)