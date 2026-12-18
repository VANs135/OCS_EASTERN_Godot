extends RefCounted

## TTW 3.3c–e：方面军姿态切换窗口、上限、计时、Front HQ 移动与铁路终点。

const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_switch_windows(expect)
	_check_offensive_limit(expect)
	_check_minimum_and_lock(expect)
	_check_advance_and_required(expect)
	_check_front_hq_movement(expect)
	_check_rail_destination(expect)
	_check_supply_boundary(expect)


static func _state() -> Dictionary:
	return {
		"turn": 1,
		"when": {"date": "1943-09-26"},
		"cursor": {"phase": "reinforcement", "phasing": "soviet"},
		"reinforcement": {"stage": "ordinary", "window": {
			"segment": "scheduled", "settledOrders": []}},
		"opening": {"units": {
			"campaign-setup:709": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "D50.10"},
			"campaign-setup:705": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "D20.10"},
			"campaign-setup:698": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "C20.10"},
			"campaign-setup:699": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "C30.10"},
			"axis:1": {"side": "axis", "kind": "land", "combat": true, "hex": "D52.12"},
		}},
		"campaign": {"fronts": [
			{"front": 1, "hqId": "campaign-setup:709", "posture": "offensive",
				"turnsInPosture": 3, "minTurnsInPosture": 3, "maxOffensiveTurns": 9},
			{"front": 2, "hqId": "campaign-setup:705", "posture": "offensive",
				"turnsInPosture": 3, "minTurnsInPosture": 3, "maxOffensiveTurns": 9},
			{"front": 3, "hqId": "campaign-setup:698", "posture": "regrouping",
				"turnsInPosture": 4, "minTurnsInPosture": 3, "maxOffensiveTurns": 9},
			{"front": 4, "hqId": "campaign-setup:699", "posture": "regrouping",
				"turnsInPosture": 2, "minTurnsInPosture": 3, "maxOffensiveTurns": 9},
		]},
	}


static func _end_window(state: Dictionary) -> void:
	state.reinforcement.window = {"segment": "rebuild-consolidate", "settledOrders": []}


static func _check_switch_windows(expect: Callable) -> void:
	var start := _state()
	var rejected := CampaignPosture.apply(start, "soviet", {"front": 3, "posture": "offensive"}, {})
	expect.call(not rejected.ok, "开局已有两个方面军 Offensive，第三方面军不能在开始时切攻势")
	expect.call(rejected.errorCode == "campaign_posture_limit", "超出上限报 campaign_posture_limit")
	var end := _state()
	_end_window(end)
	var switched := CampaignPosture.apply(end, "soviet", {"front": 1, "posture": "regrouping"}, {})
	expect.call(switched.ok, "方面军可在苏军增援阶段结束时切 Regrouping")
	expect.call(str(switched.value.campaign.fronts[0].posture) == "regrouping", "front1 已转守势")
	expect.call(int(switched.value.campaign.fronts[0].turnsInPosture) == 1, "切换当回合计第 1 回合")
	var wrong_window := CampaignPosture.apply(end, "soviet", {"front": 3, "posture": "offensive"}, {})
	expect.call(not wrong_window.ok, "Offensive 不能在增援阶段结束时切换")
	expect.call(wrong_window.errorCode == "campaign_posture_window", "窗口错误报 campaign_posture_window")


static func _check_offensive_limit(expect: Callable) -> void:
	var state := _state()
	_end_window(state)
	state = CampaignPosture.apply(state, "soviet", {"front": 1, "posture": "regrouping"}, {}).value
	state.reinforcement.window = {"segment": "scheduled", "settledOrders": []}
	state.turn = 2
	var switched := CampaignPosture.apply(state, "soviet", {"front": 3, "posture": "offensive"}, {})
	expect.call(switched.ok, "腾出一个攻势名额后，另一 Front 可在下一回合开始时转攻势")
	expect.call(CampaignPosture.offensive_count(switched.value) == 2, "Offensive 始终不超过 2 个")


static func _check_minimum_and_lock(expect: Callable) -> void:
	var state := _state()
	state.campaign.fronts[0].posture = "regrouping"
	state.campaign.fronts[0].turnsInPosture = 3
	state.campaign.fronts[3].turnsInPosture = 2
	var too_soon := CampaignPosture.apply(state, "soviet", {"front": 4, "posture": "offensive"}, {})
	expect.call(not too_soon.ok and too_soon.errorCode == "campaign_posture_minimum",
		"不足 3 回合不能离开当前姿态")
	# 3.3e Play Example：1 Oct 切 Regrouping 计第 1 回合，5 Oct 第 2、8 Oct 第 3（卡面第 3 格），
	# 12 Oct 才进 Ready，所以 regroup turns=3 在 3.3c 的开窗仍不够，要到 4。
	var third := CampaignPosture.apply(state, "soviet", {"front": 1, "posture": "offensive"}, {})
	expect.call(not third.ok and third.errorCode == "campaign_posture_minimum",
		"守势计时第 3 回合（卡面 3 号格）尚不能按 3.3c 转攻势")
	var example := _state()
	example.campaign.fronts[0].posture = "regrouping"
	example.campaign.fronts[0].turnsInPosture = 1
	example.turn = 2
	CampaignPosture.advance_posture(example)
	example.turn = 3
	CampaignPosture.advance_posture(example)
	expect.call(int(example.campaign.fronts[0].turnsInPosture) == 3,
		"1 Oct 起算：5 Oct 第 2 回合、8 Oct 第 3 回合")
	expect.call(not CampaignPosture.apply(example, "soviet", {"front": 1, "posture": "offensive"}, {}).ok,
		"8 Oct（第 3 回合）仍不可回 Offensive")
	example.turn = 4
	CampaignPosture.advance_posture(example)
	var back := CampaignPosture.apply(example, "soviet", {"front": 1, "posture": "offensive"}, {})
	expect.call(back.ok, "12 Oct（第 4 个苏军增援阶段，卡面 Ready）可回 Offensive")
	var locked := _state()
	locked.campaign.fronts[0].posture = "regrouping"
	locked.campaign.fronts[0].turnsInPosture = 4
	locked.campaign.fronts[0].lockOffensiveUntilTurn = 5
	locked.turn = 3
	var denied := CampaignPosture.apply(locked, "soviet", {"front": 1, "posture": "offensive"}, {})
	expect.call(not denied.ok and denied.errorCode == "campaign_posture_locked",
		"随机事件的进攻锁定期内不能转攻势")


static func _check_advance_and_required(expect: Callable) -> void:
	var state := _state()
	state.turn = 2
	CampaignPosture.advance_posture(state)
	expect.call(int(state.campaign.fronts[0].turnsInPosture) == 4, "第 2 回合开始攻势计时 +1")
	state.campaign.fronts[0].turnsInPosture = 9
	expect.call(CampaignPosture.required(state).is_empty(), "攻势第 9 回合仍在卡面 9 号格，不触发强制切换")
	state.campaign.fronts[0].turnsInPosture = 10
	expect.call(CampaignPosture.required(state) == [1], "走到第 10 格 Regroup Required 才必须切回 Regrouping")
	state.campaign.fronts[0]["alwaysOffensive"] = true
	state.campaign.fronts[0].turnsInPosture = 20
	expect.call(CampaignPosture.required(state).is_empty(), "剧本锁定全程进攻的方面军不触发强制切换")
	state.turn = 1
	var first := _state()
	CampaignPosture.advance_posture(first)
	expect.call(int(first.campaign.fronts[0].turnsInPosture) == 3, "第 1 回合不额外推进计时")


static func _check_front_hq_movement(expect: Callable) -> void:
	var state := _state()
	var hq: Dictionary = state.opening.units["campaign-setup:709"]
	expect.call(CampaignPosture.ground_move_blocked(state, hq, "campaign-setup:709") == "campaign_posture_front_immobile",
		"Offensive Front HQ 不能地面移动")
	hq = state.opening.units["campaign-setup:698"]
	expect.call(CampaignPosture.ground_move_blocked(state, hq, "campaign-setup:698") == "campaign_posture_front_rail_only",
		"Regrouping Front HQ 只能铁路移动")
	expect.call(CampaignPosture.rail_cost(state.campaign.fronts[2]) == 5.0, "Regrouping Front HQ 铁路费用 5 RE")


static func _check_rail_destination(expect: Callable) -> void:
	var state := _state()
	var front: Dictionary = state.campaign.fronts[0]
	expect.call(CampaignPosture.rail_destination_error(state, {}, front, "C60.25") == "",
		"1 乌克兰可停在 C 图 xx.25（含，行号朝上）")
	expect.call(CampaignPosture.rail_destination_error(state, {}, front, "C60.24") == "campaign_posture_front_latitude",
		"1 乌克兰不得南于 C 图 xx.25")
	front = state.campaign.fronts[2]
	expect.call(CampaignPosture.rail_destination_error(state, {}, front, "A10.4") == "",
		"3 乌克兰可停在 A 图 xx.04（南于北界）")
	expect.call(CampaignPosture.rail_destination_error(state, {}, front, "A10.5") == "",
		"3 乌克兰可停在 A 图 xx.05（含）")
	expect.call(CampaignPosture.rail_destination_error(state, {}, front, "A10.6") == "campaign_posture_front_latitude",
		"3 乌克兰不得北于 A 图 xx.05")
	var april := _state()
	april.when.date = "1944-04-02"
	var front2: Dictionary = april.campaign.fronts[1]
	expect.call(CampaignPosture.rail_destination_error(april, {}, front2, "C60.19")
		== "campaign_posture_front_latitude", "4 月 1 日后 2 乌克兰仍不得南于 xx.20")
	expect.call(CampaignPosture.rail_destination_error(april, {}, front2, "C60.20")
		!= "campaign_posture_front_latitude", "4 月 1 日后 2 乌克兰可到 xx.20（含）")
	expect.call(CampaignPosture.rail_destination_error(state, {}, state.campaign.fronts[0], "D30.25")
		== "campaign_posture_front_hq_distance", "不得停在另一 Front HQ 20 格内")
	var axis_state := _state()
	axis_state.opening.units["axis:1"].hex = "D52.30"
	expect.call(CampaignPosture.rail_destination_error(axis_state, {}, axis_state.campaign.fronts[0], "D51.30")
		== "campaign_posture_front_axis_distance", "不得停在有补给的轴心战斗单位 5 格内")


static func _check_supply_boundary(expect: Callable) -> void:
	var graph := {
		"neighbors": {
			"A1.0": ["A1.1"], "A1.1": ["A1.0", "A1.2"], "A1.2": ["A1.1"],
		},
		"terrains": {"A1.0": ["Open"], "A1.1": ["Open"], "A1.2": ["Open"]},
		"edges": {"A1.0|A1.1": {}, "A1.1|A1.2": {}},
	}
	var data := {"view": {"mapGraph": graph}}
	var state := {
		"turn": 1,
		"opening": {"units": {
			"hq1": {"side": "soviet", "kind": "hq", "hqKind": "front", "hex": "A1.0"},
		}},
		"campaign": {
			"fronts": [{"front": 1, "hqId": "hq1", "posture": "regrouping"}],
			"frontBoundaries": {"turn": 1, "ownership": {"A1.0": 1, "A1.1": 1, "A1.2": 2}},
		},
	}
	expect.call(CampaignPosture.supply_transport_error(state, data, "A1.1", "A1.2")
		== "campaign_posture_supply_boundary", "Front HQ 指挥半径内补给不得运出边界")
	expect.call(CampaignPosture.supply_transport_error(state, data, "A1.1", "A1.0") == "",
		"边界内铁路转运不受限制")
	expect.call(CampaignPosture.supply_transport_error(state, data, "A1.9", "A1.2") == "",
		"不在 Front HQ 指挥半径内的补给不启用边界限制")
	expect.call(CampaignPosture.supply_transport_path_error(state, data, "A1.1", ["A1.0", "A1.1"]) == "",
		"边界内路径逐格检查通过")
	expect.call(CampaignPosture.supply_transport_path_error(state, data, "A1.1", ["A1.0", "A1.1", "A1.2"])
		== "campaign_posture_supply_boundary", "路径中途越界也被拒绝")
	expect.call(CampaignPosture.supply_transport_path_error(state, data, "A1.9", ["A1.1", "A1.2"])
		== "campaign_posture_supply_boundary", "半径外装车、驶入后再驶出也被拒绝")
