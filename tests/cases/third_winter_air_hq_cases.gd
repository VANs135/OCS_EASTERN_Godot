extends RefCounted

## TTW 3.2b：Air Army HQ 落点须在所属方面军边界内，且距“有正常抽象补给的轴心战斗单位”≥5 格。

const AirMission := preload("res://works/third-winter/rules/campaign_air_mission.gd")
const AirHq := "air-army-hq:test"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _data()
	var state := _state()
	var specs := [
		["h2", "", "边界内、5 格外可放"],
		["h3", "air_hq_front_boundary", "方面军边界外拒绝"],
	]
	for spec: Array in specs:
		var target := str(spec[0])
		var result := AirMission.check_move(state, "soviet", "hq", [target], data)
		if str(spec[1]) == "":
			expect.call(result.ok, str(spec[2]))
		else:
			expect.call(not result.ok and str(result.get("errorCode", "")) == str(spec[1]),
				str(spec[2]))

	var out := _state()
	out.opening.units["ax"]["hex"] = "f1"
	out.opening.units["ax"]["outOfSupply"] = true
	expect.call(AirMission.check_move(out, "soviet", "hq", ["h2"], data).ok,
		"无补给的轴心战斗单位不挡落点")

	var kessel := _state()
	kessel.opening.units["ax"]["hex"] = "f1"
	kessel.opening.units["ax"]["kesselSupplied"] = true
	expect.call(AirMission.check_move(kessel, "soviet", "hq", ["h2"], data).ok,
		"仅 Kessel 供给的轴心战斗单位不挡落点")

	var supplied := _state()
	supplied.opening.units["ax"]["hex"] = "f1"
	expect.call(not AirMission.check_move(supplied, "soviet", "hq", ["h2"], data).ok,
		"有正常抽象补给的轴心战斗单位仍挡落点")

	var fed := _state()
	fed.opening.units["ax"]["hex"] = "f1"
	fed.opening.units["ax"]["supplySource"] = "fed"
	expect.call(not AirMission.check_move(fed, "soviet", "hq", ["h2"], data).ok,
		"补给堆喂食的轴心战斗单位仍挡落点")

	var displacement := _state()
	displacement.opening.units["ax"]["hex"] = "h2"
	var moved := AirMission.displace_after_axis_entry(displacement, data)
	expect.call(str(moved.opening.units["hq"].get("hex", "")) != "h2",
		"轴心战斗单位进入 HQ 格时立即位移")
	if str(moved.opening.units["hq"].get("hex", "")) != "h2":
		expect.call(AirMission._front_allows_hq(moved, data, moved.opening.units["hq"],
			str(moved.opening.units["hq"].hex)), "位移落点仍在方面军边界内")


## 目标格 h2 距轴心单位 f5 正好 5 格；h3 属第 3 方面军。
static func _state() -> Dictionary:
	return {
		"cursor": {"phase": "movement", "phasing": "soviet"},
		"campaign": {
			"fronts": [{"front": 2}],
			"frontBoundaries": {"ownership": {
				"h1": 2, "h2": 2, "h3": 3, "h4": 2, "f1": 2, "f2": 2,
				"f3": 2, "f4": 2, "f5": 2, "f6": 2,
				"g1": 2, "g2": 2, "g3": 2, "g4": 2, "g5": 2,
			}},
		},
		"opening": {"units": {
			"hq": {"side": "soviet", "kind": "air-army-hq", "definition": AirHq, "hex": "h1"},
			"ax": {"side": "axis", "kind": "land", "combat": true, "definition": "land:test",
				"hex": "f5", "supplySource": "abstract"},
		}},
	}


static func _data() -> Dictionary:
	return {
		"view": {
			"catalog": {"definitions": {
				AirHq: {"name": "Sov 2 Ukr Front - 5th Air Army", "kind": "air-army-hq"},
				"land:test": {"name": "Ge Test", "kind": "land"},
			}},
			"mapGraph": {
				"neighbors": {
					"h1": ["h2", "h3", "g1"], "h2": ["h1", "h3", "f1"],
					"h3": ["h1", "h2", "h4"], "h4": ["h3"],
					"f1": ["h2", "f2"], "f2": ["f1", "f3"], "f3": ["f2", "f4"],
					"f4": ["f3", "f5"], "f5": ["f4", "f6"], "f6": ["f5"],
					"g1": ["h1", "g2"], "g2": ["g1", "g3"], "g3": ["g2", "g4"],
					"g4": ["g3", "g5"], "g5": ["g4"],
				},
			},
		},
	}
