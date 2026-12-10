extends RefCounted

## TTW 2.3c D：AGS HQ 携带 1 SP、战斗模式每回合一次在投递距离内卸下 1 SP。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Ags := preload("res://works/third-winter/rules/campaign_ags.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const HQ_ID := "campaign-setup:745"
const HQ_HEX := "A42.11"
const TARGET_HEX := "A42.12"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（2.3c D）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var state: Dictionary = _state(data)
	expect.call(str(state.opening.units[HQ_ID].get("hqKind", "")) == "ags",
		"01 的 AGS HQ 是 campaign-setup:745")
	expect.call(int((state.opening.units[HQ_ID].get("headquarters", {}) as Dictionary)
		.get("throwRange", 0)) == 9, "AGS HQ 投递距离为 9")

	# 移动阶段开始时 4 token = 1 SP，才可装车；装车后 HQ 携带，原堆归零。
	state.supplyDumps["axis"][HQ_HEX] = 4
	Ags.begin_movement(state)
	expect.call(int(state.campaign.agsSupplyStart.get(HQ_ID, 0)) == 4,
		"移动阶段开始时记录 AGS 格内的 1 SP")
	var loaded: Dictionary = Ags.apply_supply(state, "axis", {
		"type": Ags.TYPE_LOAD_SUPPLY, "unitId": HQ_ID}, data)
	expect.call(loaded.ok, loaded.get("message", "AGS 可以装车 1 SP"))
	if not loaded.ok:
		return
	var after_load: Dictionary = loaded.value
	expect.call(int(after_load.opening.units[HQ_ID].get("carriedSpTokens", 0)) == 4,
		"装车后 HQ 携带 1 SP")
	expect.call(int((after_load.supplyDumps.get("axis", {}) as Dictionary).get(HQ_HEX, 0)) == 0,
		"装车从 HQ 格扣除 1 SP")

	# 战斗模式每回合一次，在投递距离内卸下 1 SP；不扣运输点。
	var placed: Dictionary = Ags.apply_supply(after_load, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data)
	expect.call(placed.ok, placed.get("message", "AGS 可在投递距离内卸下 1 SP"))
	if not placed.ok:
		return
	var after_place: Dictionary = placed.value
	expect.call(int((after_place.supplyDumps.get("axis", {}) as Dictionary)
		.get(TARGET_HEX, 0)) == 4, "卸货格获得 1 SP")
	expect.call(not after_place.opening.units[HQ_ID].has("carriedSpTokens"),
		"卸下后 HQ 不再携带 SP")
	expect.call(int(after_place.campaign.get("agsSupplyTurn", -1)) == int(after_place.turn),
		"记录本回合已卸货")
	expect.call(not Ags.apply_supply(after_place, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data).ok,
		"同一回合不能再次卸货")

	# 未装车也可直接消耗移动阶段开始时与 HQ 同格的 1 SP。
	var direct: Dictionary = _state(data)
	direct.supplyDumps["axis"][HQ_HEX] = 4
	Ags.begin_movement(direct)
	var direct_placed: Dictionary = Ags.apply_supply(direct, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data)
	expect.call(direct_placed.ok, direct_placed.get("message", "AGS 可直接卸下开局同格 1 SP"))
	if direct_placed.ok:
		expect.call(int((direct_placed.value.supplyDumps.get("axis", {}) as Dictionary)
			.get(HQ_HEX, 0)) == 0, "直接卸货从 HQ 格扣除 1 SP")

	# 移动模式不能创建 special dump。
	var move_state: Dictionary = _state(data)
	move_state.cursor = {"phase": "movement", "phasing": "axis"}
	move_state.opening.units[HQ_ID]["mode"] = "move"
	move_state.opening.units[HQ_ID]["carriedSpTokens"] = 4
	move_state.campaign["agsSupplyStart"] = {HQ_ID: 4}
	expect.call(not Ags.apply_supply(move_state, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data).ok,
		"移动模式的 AGS 不能卸下 1 SP")

	# 投递距离外拒绝。
	var far_state: Dictionary = _state(data)
	far_state.opening.units[HQ_ID]["carriedSpTokens"] = 4
	far_state.campaign["agsSupplyStart"] = {HQ_ID: 4}
	expect.call(not Ags.apply_supply(far_state, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": "A1.30"}, data).ok,
		"投递距离外不能卸货")

	# 目标格敌占时不能卸货（2.3c-D + OCS 12.3d：路径不得穿过敌方战斗单位）。
	var enemy_state: Dictionary = _state(data)
	enemy_state.opening.units[HQ_ID]["carriedSpTokens"] = 4
	enemy_state.campaign["agsSupplyStart"] = {HQ_ID: 4}
	enemy_state.opening.units["enemy-on-target"] = {
		"side": "soviet", "combat": true, "kind": "land", "hex": TARGET_HEX,
		"currentRe": 1, "stepsLost": 0}
	var enemy_place: Dictionary = Ags.apply_supply(enemy_state, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data)
	expect.call(not enemy_place.ok and enemy_place.errorCode == "campaign_ags_supply_enemy",
		"AGS 不能在敌方战斗单位占据的格卸货")

	# 12.3d 只禁敌方战斗单位；敌方非战斗单位不阻断投送。
	var enemy_noncombat: Dictionary = _state(data)
	enemy_noncombat.opening.units[HQ_ID]["carriedSpTokens"] = 4
	enemy_noncombat.campaign["agsSupplyStart"] = {HQ_ID: 4}
	enemy_noncombat.opening.units["enemy-noncombat"] = {
		"side": "soviet", "combat": false, "kind": "land", "hex": TARGET_HEX,
		"currentRe": 1, "stepsLost": 0}
	expect.call(Ags.apply_supply(enemy_noncombat, "axis", {
		"type": Ags.TYPE_PLACE_SUPPLY, "unitId": HQ_ID, "hex": TARGET_HEX}, data).ok,
		"敌方非战斗单位占据的格仍可卸货")

	# 移动阶段开始时没有整 SP，不能临时装车。
	var no_start: Dictionary = _state(data)
	no_start.supplyDumps["axis"][HQ_HEX] = 4
	no_start.campaign["agsSupplyStart"] = {HQ_ID: 0}
	expect.call(not Ags.apply_supply(no_start, "axis", {
		"type": Ags.TYPE_LOAD_SUPPLY, "unitId": HQ_ID}, data).ok,
		"移动阶段开始时没有整 SP 时不能装车")

	# HQ 已移动后不能补装。
	var moved: Dictionary = _state(data)
	moved.supplyDumps["axis"][HQ_HEX] = 4
	moved.campaign["agsSupplyStart"] = {HQ_ID: 4}
	moved.groundMovement = {"moved": [HQ_ID]}
	expect.call(not Ags.apply_supply(moved, "axis", {
		"type": Ags.TYPE_LOAD_SUPPLY, "unitId": HQ_ID}, data).ok,
		"HQ 本阶段已移动后不能再装车")


static func _state(data: Dictionary) -> Dictionary:
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	state.cursor = {"phase": "movement", "phasing": "axis"}
	state.turn = 3
	state.groundMovement = {"moved": [], "zocNegated": []}
	return state
