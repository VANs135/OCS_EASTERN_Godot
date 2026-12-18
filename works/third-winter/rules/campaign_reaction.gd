extends RefCounted

## 剧本 01 的反应阶段（OCS 7.0）：非阶段方按 `actingSide` 放行地面移动、预备释放与轰炸，
## 复用 `campaign_movement` 的 check/apply（reaction 口径）；收口推进到战斗。
##
## 轰炸（§7.0a 已释放预备中的火炮、§7.0c 激活的飞机；01 无舰船）由 `campaign_combat`
## 照常结算，本文件只做过桥：射击段的门在轰炸模块里（`barrage_segment`），
## 预备与反应资格审查也在那里（`barrage_reserve` / `barrage_reaction`）。

const Result := preload("res://scripts/core/result.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignBreakdown := preload("res://works/third-winter/rules/campaign_breakdown.gd")
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")

const TYPE_MOVE := "move-campaign-ground"
const TYPE_RELEASE := "release-campaign-reserve"
const TYPE_END := "complete-campaign-reaction"
const TYPE_SEGMENT := "complete-campaign-late-segment"
const TYPE_BARRAGE := "declare-campaign-barrage"
const TYPE_BARRAGE_TERRAIN := "choose-campaign-barrage-terrain"
const TYPE_BARRAGE_LOSS := "assign-campaign-barrage-loss"
const TYPE_AIR_FLAK := "choose-campaign-air-flak-loss"


static func acting_side(state: Dictionary) -> String:
	return CampaignMovement.acting_side(state.get("cursor", {}))


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary = {}) -> Dictionary:
	var kind := str(action.get("type", ""))
	if kind == TYPE_MOVE:
		return CampaignMovement.apply(state, actor, action, data, true)
	if kind == TYPE_RELEASE:
		return _release(state, actor, action)
	if kind == TYPE_END:
		return _complete(state, actor)
	if kind == TYPE_SEGMENT:
		return CampaignCombat.apply(state, actor, action, data)
	if kind in [TYPE_BARRAGE, TYPE_BARRAGE_TERRAIN, TYPE_BARRAGE_LOSS, TYPE_AIR_FLAK]:
		# OCS 7.0b：反应阶段的轰炸与突袭"照常结算"。射击段的门在轰炸模块里
		# （barrage_segment），不在分派层——分派层自己拦会把"还没到射击段"报成"没实现"。
		return CampaignCombat.apply(state, actor, action, data)
	return Result.failure("campaign_action_unavailable", "这项反应阶段操作尚未迁移")


## OCS 5.7b：释放预备＝移除预备标记并置 released，本阶段按半 MA 移动。
static func _release(state: Dictionary, actor: String, action: Dictionary) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("campaign_release_phase", "当前不是反应阶段")
	if acting_side(state) != actor:
		return Result.failure("campaign_release_wrong_side", "反应阶段只有非行动方可以释放预备")
	if str(state.get("lateTurnSegment", "")) != "movement":
		return Result.failure("campaign_release_segment", "反应移动段已经结束")
	var unit_id := str(action.get("unitId", ""))
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != actor:
		return Result.failure("campaign_release_unit", "请选择本方的预备算子")
	if not unit.has("reserve"):
		return Result.failure("campaign_release_reserve", "该算子不处于预备")
	if unit.get("disorganized", false) == true:
		return Result.failure("campaign_release_dg", "混乱算子不能释放预备")
	var next: Dictionary = state.duplicate(true)
	next.opening.units[unit_id].erase("reserve")
	next.opening.units[unit_id]["released"] = true
	return Result.success(next)


## 收口反应阶段：cursor 推进到 combat，lateTurnSegment 置 shooting（对照 campaign-late-turn.ts）。
static func _complete(state: Dictionary, actor: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reaction":
		return Result.failure("campaign_reaction_closed", "当前不是反应阶段")
	if acting_side(state) != actor:
		return Result.failure("campaign_reaction_wrong_side", "只有非行动方可以结束反应阶段")
	if str(state.get("lateTurnSegment", "")) != "shooting":
		return Result.failure("campaign_reaction_segment_closed", "先结束反应移动段并处理射击段")
	var next: Dictionary = state.duplicate(true)
	# OCS 20.0d：反应阶段末（非行动方收口）有同格可吸收的拆分单位时挂起吸收窗口。
	if CampaignBreakdown.open_window(next, actor):
		return Result.success(next)
	next.erase("groundMovement")
	for id: String in next.get("opening", {}).get("units", {}):
		next.opening.units[id].erase("released")
	next.lateTurnSegment = "shooting"
	next.cursor = PhaseOrder.advance_cursor(cursor, actor)
	return Result.success(next)
