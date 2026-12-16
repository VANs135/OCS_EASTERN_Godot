extends RefCounted

## TTW 2.3a(B) — Kessel HQ 免费行军：编译/校验规则层覆盖。
## 原文：战斗/移动模式的 Leg MA 单位进入 Kessel HQ 两格内格免 MP；
## 最多 4 格、不得与普通移动/突袭合用、All 成本须停、未抵消 EZOC 须停、
## 未架桥/Normal Volga 级河不可过、一单位一回合只受一个 Kessel HQ、终点不得更东。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"
const KESSEL_ID := "campaign-setup:654"
const MOVER := "campaign-setup:459"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 数据包可读（Kessel 免费行军）"))
	if not bundle.ok:
		return
	var source: Dictionary = (bundle.value as Dictionary).duplicate(true)
	var data: Dictionary = source
	var state := _state(source, "B42.6")

	# 1) 两格向西免费移动（都在 HQ 两格内）。
	var free := CampaignMovement.apply(state.duplicate(true), "axis", {
		"type": CampaignMovement.TYPE_MOVE, "unitId": MOVER,
		"path": ["B41.6", "B40.6"], "kesselFreeMove": true}, data)
	expect.call(free.ok, "Kessel 免费行军两格成功：" + str(free.get("errorMessage", "")))
	if free.ok:
		expect.call(str(free.value.opening.units[MOVER].get("hex", "")) == "B40.6",
			"Kessel 免费行军落点在 B40.6")
		var used: Dictionary = free.value.get("kesselFreeUse", {})
		expect.call(str((used.get(MOVER, {}) as Dictionary).get("hq", "")) == KESSEL_ID,
			"Kessel 免费行军记下所用 Kessel HQ")

	# 2) 最多 4 格：4 格成功。
	var four := _state(source, "B41.5")
	var four_move := CampaignMovement.apply(four, "axis", {
		"type": CampaignMovement.TYPE_MOVE, "unitId": MOVER,
		"path": ["B40.5", "B40.6", "B40.7", "B41.7"], "kesselFreeMove": true}, data)
	expect.call(four_move.ok, "Kessel 免费行军 4 格内可走：" + str(four_move.get("errorMessage", "")))

	# 3) 5 格被拒。
	var five := CampaignMovement.check(_state(source, "B41.5"), "axis", MOVER,
		["B40.5", "B40.6", "B40.7", "B41.7", "B41.6"], data, false, true)
	expect.call(not five.ok and str(five.get("errorCode", "")) == "movement_kessel_path",
		"Kessel 免费行军超过 4 格被拒")

	# 4) 终点不得比起始格更东。
	var east := CampaignMovement.check(state, "axis", MOVER, ["B43.6"], data, false, true)
	expect.call(not east.ok and str(east.get("errorCode", "")) == "movement_kessel_east",
		"Kessel 免费行军不得向东")
	var same_col := CampaignMovement.check(_state(source, "B41.5"), "axis", MOVER,
		["B40.5"], data, false, true)
	expect.call(same_col.ok, "Kessel 免费行军的终点可以等于起始列（不更东）")

	# 5) 进入格须在 Kessel HQ 两格内。
	var far := CampaignMovement.check(state, "axis", MOVER,
		["B41.6", "B40.6", "B39.6"], data, false, true)
	expect.call(not far.ok and str(far.get("errorCode", "")) == "movement_kessel_distance",
		"Kessel 免费行军不得进入 HQ 两格外的格")

	# 6) 只有 Leg MA 且战斗/移动模式可用；履带单位/战略模式拒绝。
	var track_state := _state(source, "B42.6")
	var track_unit: Dictionary = source.opening.units["campaign-setup:441"].duplicate(true)
	track_unit.hex = "B42.6"
	track_unit["fueled"] = true
	track_state.opening.units[MOVER] = track_unit
	var track_check := CampaignMovement.check(track_state, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(not track_check.ok and str(track_check.get("errorCode", "")) == "movement_kessel_unit",
		"Kessel 免费行军拒绝非 Leg MA 单位")
	var strat_state := _state(source, "B42.6")
	strat_state.opening.units[MOVER].mode = "strat"
	var strat_check := CampaignMovement.check(strat_state, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(not strat_check.ok and str(strat_check.get("errorCode", "")) == "movement_kessel_unit",
		"Kessel 免费行军拒绝战略模式")
	var move_face := _state(source, "B42.6")
	move_face.opening.units[MOVER].mode = "move"
	var move_check := CampaignMovement.check(move_face, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(move_check.ok, "Kessel 免费行军允许移动模式")

	# 7) 已移动单位不能再免费行军（不可与常规移动合用）。
	var spent := _state(source, "B42.6")
	spent.groundMovement.moved = [MOVER]
	var spent_check := CampaignMovement.check(spent, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(not spent_check.ok and str(spent_check.get("errorCode", "")) == "movement_spent",
		"已在本阶段常规移动过的单位不能再免费行军")

	# 8) 未抵消敌 ZOC 须停：中间格在敌 ZOC 时不能继续走。
	var zoc_state := _state(source, "B42.6")
	zoc_state.opening.units["enemy"] = {"side": "soviet", "kind": "land", "combat": true,
		"attackCapable": true, "hex": "B41.5", "definition": "land:id:4094", "allowance": 3, "mobility": "leg"}
	var zoc_through := CampaignMovement.check(zoc_state, "axis", MOVER,
		["B41.6", "B40.6"], data, false, true)
	expect.call(not zoc_through.ok and str(zoc_through.get("errorCode", "")) == "movement_kessel_zoc",
		"Kessel 免费行军进入未抵消敌 ZOC 须停")
	var zoc_stop := CampaignMovement.check(zoc_state, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(zoc_stop.ok and bool(zoc_stop.get("stopped", false)),
		"Kessel 免费行军进入敌 ZOC 可停在进入格")

	# 9) 一单位一回合只能受一个 Kessel HQ 加成（无 daisy chaining）。
	var chain := _state(source, "B42.6")
	chain["kesselFreeUse"] = {MOVER: {"turn": 1, "hq": "other-kessel"}}
	var chain_check := CampaignMovement.check(chain, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(not chain_check.ok and str(chain_check.get("errorCode", "")) == "kessel_free_daisy",
		"同一单位一回合不能换用另一个 Kessel HQ")

	# 10) 运输算子/延补队不能免费行军。
	var transport_state := _state(source, "B42.6")
	var transport_unit: Dictionary = source.opening.units["01-optional:setup:transport:2:1"].duplicate(true)
	transport_unit.hex = "B42.6"
	transport_state.opening.units["truck"] = transport_unit
	var transport_check := CampaignMovement.check(transport_state, "axis", "truck", ["B41.6"], data, false, true)
	expect.call(not transport_check.ok and str(transport_check.get("errorCode", "")) == "movement_kessel_unit",
		"Kessel 免费行军不适用于运输算子")

	# 11) 没有在盘 Kessel HQ 时拒绝。
	var no_hq := _state(source, "B42.6")
	no_hq.opening.units[KESSEL_ID].hex = ""
	var no_hq_check := CampaignMovement.check(no_hq, "axis", MOVER, ["B41.6"], data, false, true)
	expect.call(not no_hq_check.ok and str(no_hq_check.get("errorCode", "")) == "movement_kessel_distance",
		"无在盘 Kessel HQ 时不能免费行军")

	# 12) 视图层为选中的步行单位给出 Kessel 免费行军动作行。
	var rows: Array = DnieperView._kessel_free_rows(state, data, {"unitId": MOVER}, 1)
	expect.call(not rows.is_empty(), "2.3a(B)：视图层给出 Kessel 免费行军动作行")
	if not rows.is_empty():
		var actions: Array = rows[0].get("actions", [])
		expect.call(not actions.is_empty() and bool(actions[0].get("kesselFreeMove", false)),
			"Kessel 免费行军动作行带 kesselFreeMove 标记")


static func _state(source: Dictionary, mover_hex: String) -> Dictionary:
	var units := {}
	var kessel: Dictionary = source.opening.units[KESSEL_ID].duplicate(true)
	units[KESSEL_ID] = kessel
	var mover: Dictionary = source.opening.units[MOVER].duplicate(true)
	mover.hex = mover_hex
	units[MOVER] = mover
	return {
		"turn": 1,
		"cursor": {"first": "axis", "phasing": "axis", "phase": "movement"},
		"movementSegment": "movement",
		"weather": {"ground": "dry"},
		"opening": {"units": units, "hexControl": {}, "airBases": [], "railheads": []},
		"groundMovement": {"moved": [], "zocNegated": []},
	}