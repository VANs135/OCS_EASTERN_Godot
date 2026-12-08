extends RefCounted

## TTW 2.2b：航空队 HQ 的合法落点、10 格苏军距离、每局一次补给投放。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Luftflotte := preload("res://works/third-winter/rules/campaign_luftflotte.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const HQ_ID := "campaign-setup:744"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（2.2b）"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	var state: Dictionary = record.state
	var hq: Dictionary = state.opening.units[HQ_ID]
	expect.call(str(hq.get("kind", "")) == Luftflotte.KIND and str(hq.get("hex", "")) == "A58.1",
		"01 的 4 航空队 HQ 在 A58.1")
	expect.call(Luftflotte.hq_units(state).size() == 1, "01 只有一枚航空队 HQ")
	expect.call(Luftflotte.position_error(state, data, "axis", "A58.1") == "",
		"开局 A58.1 是城市/基地且距苏军足够远")
	expect.call(Luftflotte.position_error(state, data, "axis", "A58.2") == "luftflotte_terrain",
		"非村庄/城市/基地格不能放航空队 HQ")
	expect.call(Luftflotte.position_error(state, data, "axis", "A1.30") == "",
		"A1.30 是轴心基地且可作为合法落点")

	# 用一个人造威胁格检查 10 格门槛与位移搜索；不依赖当前补给网。
	var threats := ["A58.2"]
	expect.call(Luftflotte._position_error_with_threats(state, data, "axis", "A58.1", threats)
		== "luftflotte_soviet_10", "距有补给苏军战斗单位不足 10 格时拒绝")
	var target := Luftflotte._relocation_hex(state, data, "A58.1", threats)
	expect.call(target != "" and target != "A58.1", "受威胁时能找到位移目标")
	expect.call(target != "" and Luftflotte._position_error_with_threats(
		state, data, "axis", target, threats) == "", "位移目标满足地形与 10 格距离")

	# 任一无补给苏军战斗单位进入 10 格也要触发“必须移走”。
	var threatened: Dictionary = state.duplicate(true)
	var soviet_id := ""
	for raw_id: Variant in threatened.opening.units:
		var unit: Dictionary = threatened.opening.units[raw_id]
		if str(unit.get("side", "")) == "soviet" and unit.get("combat") == true:
			soviet_id = str(raw_id)
			break
	if soviet_id != "":
		threatened.opening.units[soviet_id]["hex"] = "A58.2"
		Luftflotte.enforce(threatened, data)
		expect.call(str(threatened.opening.units[HQ_ID].get("hex", "")) != "A58.1",
			"无补给苏军战斗单位进入 10 格内也触发位移")

	state.cursor = {"phase": "movement", "phasing": "axis"}
	state.groundMovement = {"moved": []}
	var moved := Luftflotte.check_move(state, "axis", HQ_ID, ["A1.30"], data)
	expect.call(moved.ok, "轴心移动阶段可拾取放置航空队 HQ")
	var applied: Dictionary = Luftflotte.apply_move(state, "axis", HQ_ID, "A1.30", data).value
	expect.call(str(applied.opening.units[HQ_ID].get("hex", "")) == "A1.30",
		"航空队 HQ 落到 A1.30")
	expect.call((applied.groundMovement.get("moved", []) as Array).has(HQ_ID),
		"移动后记入本阶段已移动")
	expect.call(not Luftflotte.check_move(applied, "axis", HQ_ID, ["A58.1"], data).ok,
		"同阶段不能再次移动同一 HQ")

	var before := int((state.supplyDumps.get("axis", {}) as Dictionary).get("A58.1", 0))
	var dropped: Dictionary = Luftflotte.place_supply(state, "axis", {"unitId": HQ_ID, "hex": "A58.1"}, data)
	expect.call(dropped.ok, "每局一次补给投放可用")
	expect.call(int((dropped.value.supplyDumps.get("axis", {}) as Dictionary).get("A58.1", 0))
		== before + 8, "基地投放 2 SP（8 token）")
	expect.call(not Luftflotte.place_supply(dropped.value, "axis", {"unitId": HQ_ID, "hex": "A58.1"}, data).ok,
		"同一航空队 HQ 不能重复投放")
	var non_base_before := int((state.supplyDumps.get("axis", {}) as Dictionary).get("A58.2", 0))
	var dropped_hex: Dictionary = Luftflotte.place_supply(state, "axis", {"unitId": HQ_ID, "hex": "A58.2"}, data)
	expect.call(dropped_hex.ok, "非基地友方格也可投放 1 SP")
	expect.call(int((dropped_hex.value.supplyDumps.get("axis", {}) as Dictionary).get("A58.2", 0))
		== non_base_before + 4, "非基地投放 1 SP（4 token）")
