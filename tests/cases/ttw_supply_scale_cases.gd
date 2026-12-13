extends RefCounted

## 开局补给口径：账本以 T 计（通规 12.x「1 SP = 4T」，卡车整载 4T），剧本原文的 "N SP" 必须 ×4 落库。
## 这些数值逐条对应剧本原文，改动 dumps 前先回原文确认：
##   01（TTW_Scenarios p.11/p.4/p.8）：「Army Group South HQ … 2 SP」+ 该格 Level-3 基地 1T = 9T；
##      B43.20「RVGK-2 Marker … 2 SP」= 8T；D60.19「RVGK-1 Marker … 2 SP」= 8T。
##   02（p.18）：「A31.21 … 1 SP」= 4T；「B1.14 … 9 SP」= 36T；「D35.13 … 1 SP」= 4T。
##   03（p.23/p.24/p.28）：「A6.20 … 4 SP」= 16T；「A8.19 … 3 SP」= 12T；
##      「A1.30 … 2T」+ 该格 Level-3 基地 1T = 3T。
##   04（p.33）：「A45.20 … 3 SP」= 12T；「A60.26 … 5 SP」= 20T。
##   05（p.37）：「A6.20 … 4 SP」= 16T；「A1.30 … 2T」+ 基地 1T = 3T。
##   06（p.43）：「C16.15 … 2 SP」= 8T；「C57.11 … 4 SP」= 16T；「C21.35 … 2 SP」= 8T；
##      「C58.35 … Place 1T at this base」= 1T。
##   07（p.49）：「A22.21 … 10 SP」= 40T；「A44.3 … 3 SP」= 12T。
## 另断言 opening.supplyTons（原文的 "1T/2T" 计数器）都已并进 dumps，不再是有数据无消费者的死字段。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")

const CASES := [
	{"rel": "works/third-winter/data/packs/01-opening-data.json", "scenario": "01-dnepr-battles",
		"hexes": {"axis A42.11": 9, "soviet B43.20": 8, "soviet D60.19": 8}},
	{"rel": "works/third-winter/data/packs/02-opening-data.json", "scenario": "02-gotterdammerung",
		"hexes": {"axis A31.21": 4, "soviet B1.14": 36, "axis D35.13": 4, "soviet B19.0": 4}},
	{"rel": "works/third-winter/data/packs/03-opening-data.json", "scenario": "03-red-thunder",
		"hexes": {"axis A6.20": 16, "axis A8.19": 12, "axis A1.30": 3}},
	{"rel": "works/third-winter/data/packs/04-opening-data.json", "scenario": "04-mansteins-fire-brigade",
		"hexes": {"axis A45.20": 12, "soviet A60.26": 20}},
	{"rel": "works/third-winter/data/packs/05-opening-data.json", "scenario": "05-ii-ss-pz-corps-strike",
		"hexes": {"axis A6.20": 16, "axis A1.30": 3}},
	{"rel": "works/third-winter/data/packs/06-opening-data.json", "scenario": "06-rumanian-finish",
		"hexes": {"axis C16.15": 8, "soviet C57.11": 16, "soviet C21.35": 8, "soviet C58.35": 1}},
	{"rel": "works/third-winter/data/packs/07-opening-data.json", "scenario": "07-hubes-pocket",
		"hexes": {"soviet A22.21": 40, "soviet A44.3": 12}},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for spec: Dictionary in CASES:
		_check(expect, spec)


static func _check(expect: Callable, spec: Dictionary) -> void:
	var label := str(spec.scenario).substr(0, 2)
	var bundle := ScorpionData.read_for(str(spec.rel), str(spec.scenario))
	expect.call(bundle.ok, "%s 数据包可读" % label)
	if not bundle.ok:
		return
	var opening: Dictionary = bundle.value.get("opening", {})
	var by_hex := {}
	for row: Variant in (opening.get("dumps", {}) as Dictionary).values():
		var dump: Dictionary = row
		var key := "%s %s" % [str(dump.get("side", "")), str(dump.get("hex", ""))]
		by_hex[key] = int(by_hex.get(key, 0)) + int(dump.get("tokens", 0))
	for key: String in (spec.hexes as Dictionary):
		expect.call(int(by_hex.get(key, -1)) == int(spec.hexes[key]),
			"%s 开局补给 %s 应为 %dT（原文 SP ×4）" % [label, key, int(spec.hexes[key])])
	# supplyTons 的 T 计数必须已在 dumps 里
	for row: Variant in (opening.get("supplyTons", []) as Array):
		var ton: Dictionary = row
		var key := "%s %s" % [str(ton.get("side", "")), str(ton.get("hex", ""))]
		var want := int(ton.get("tons", 0)) * int(ton.get("count", 1))
		expect.call(int(by_hex.get(key, 0)) >= want,
			"%s 的 supplyTons %s 应已并入 dumps" % [label, key])