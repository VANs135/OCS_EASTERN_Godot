extends RefCounted

## TTW 3.3b：方面军边界的一次性提交、无歧义格与 HQ 归属。

const CampaignFrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var state := _state()
	var data := _data()
	var bad := CampaignFrontBoundary.apply(state, "soviet", {"boundaries": {
		"1": ["A1", "A2"], "2": ["A2", "B2"], "3": ["C1"], "4": ["D1"]}}, data)
	expect.call(not bad.ok and bad.errorCode == "front_boundary_overlap", "同一格不能同时归两个方面军")
	bad = CampaignFrontBoundary.apply(state, "soviet", {"boundaries": {
		"1": ["A1", "A2"], "2": ["B1"], "3": ["C1"]}}, data)
	expect.call(not bad.ok and bad.errorCode == "front_boundary_shape", "必须提交四个方面军的完整边界")
	bad = CampaignFrontBoundary.apply(state, "soviet", {"boundaries": {
		"1": ["A2"], "2": ["B1"], "3": ["C1"], "4": ["D1"]}}, data)
	expect.call(not bad.ok and bad.errorCode == "front_boundary_hq", "方面军 HQ 必须在自己的边界内")
	var good := CampaignFrontBoundary.apply(state, "soviet", {"boundaries": {
		"1": ["A1", "A2"], "2": ["B1", "B2"], "3": ["C1", "C2"], "4": ["D1", "D2"]}}, data)
	expect.call(good.ok, "完整且无歧义的边界可提交")
	expect.call(CampaignFrontBoundary.configured(good.value), "提交后边界生效")
	expect.call(CampaignFrontBoundary.front_of_hex(good.value, "B2") == 2, "格归属按提交表读取")
	expect.call(CampaignFrontBoundary.front_of_hex(good.value, "A2") == 1, "第一方面军格归属正确")
	var wrong_side := CampaignFrontBoundary.apply(state, "axis", {}, data)
	expect.call(not wrong_side.ok and wrong_side.errorCode == "front_boundary_side", "轴心不能划苏军边界")
	expect.call(CampaignFrontBoundary.validate_minimum(state, data).ok, "未划边界时最低编成校验不启用")


static func _state() -> Dictionary:
	return {
		"turn": 1,
		"cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"opening": {"units": {
			"hq1": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "A1"},
			"hq2": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "B1"},
			"hq3": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "C1"},
			"hq4": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "D1"},
		}},
		"campaign": {"fronts": [
			{"front": 1, "hqId": "hq1", "posture": "offensive"},
			{"front": 2, "hqId": "hq2", "posture": "offensive"},
			{"front": 3, "hqId": "hq3", "posture": "regrouping"},
			{"front": 4, "hqId": "hq4", "posture": "regrouping"},
		]},
	}


static func _data() -> Dictionary:
	var hexes := ["A1", "A2", "B1", "B2", "C1", "C2", "D1", "D2"]
	var neighbors := {}
	for hex: String in hexes:
		neighbors[hex] = []
	return {"view": {"mapGraph": {"neighbors": neighbors}}}
