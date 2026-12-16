extends RefCounted

## 第三冬 方面军炮兵弹幕标记（TTW 3.4，08「Korsun Pocket」原生对局方言）。
##
## 3.4a 原文：「An Artillery Barrage Marker may be spent in the Air/Naval Barrage Segment if the
## Front HQ is in Offensive Posture and the Marker is Ready.」流程与限制：
##   • 「Place the Marker in a target hex, which must be adjacent to a Soviet combat unit and within
##     the Throw range of an HQ which is Assigned to and within the Command Radius of the
##     corresponding Front.」
##   • 「During the Air/Naval Barrage Segment, Soviet artillery units which are a) in Combat Mode,
##     and b) in the same or contiguous hexes, may barrage the target hex and any two adjacent
##     hexes. There is no supply cost for this Barrage. Each artillery or Katy unit may only barrage
##     one hex (though per 1.6d artillery divisions may fire RE independently).」
##   • 「The units involved can Barrage again in the Combat Phase, paying normal supply costs.」
## 3.4b：免费齐射结束后翻面并前推 9 回合，在该回合苏军增援阶段转回 Ready。
##
## 剧本册 08 p.53：「Front HQ are not used. Consider all Soviet units to belong to Fronts which are
## in Offensive Posture throughout this scenario (1st and 2nd Ukrainian Fronts)」——因此「方面军
## 在进攻姿态」「HQ 隶属该方面军并在其指挥半径内」两条件在 08 内恒真，落库口径收缩为：
## 目标格邻接苏军战斗单位 + 在某支在图苏军司令部的投送距离内。标记数两枚（每方面军一枚）且
## 「may only be used on Turn 1」。
## 08 没有方面军 HQ 可画边界，p.53 只给了空军集团军的列号分界（2 空军军＝第 1 乌克兰方面军
## ≤ s8.xx；5 空军军＝第 2 乌克兰方面军 ≥ s9.xx），3.4a「对应方面军」的贴格边界沿用这条分界：
## 方面军弹幕标记与它的免费齐射都只能落在该方面军空军集团军的列号分区内。
## 8 回合的剧本内 9 回合轮转不可能转回，故只登记 `readyTurn`，不设回收钩子。

const Result := preload("res://scripts/core/result.gd")
const Barrage := preload("res://works/third-winter/rules/barrage.gd")
const ScenarioJudges := preload("res://works/third-winter/rules/scenario_judges.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const SpPayment := preload("res://works/third-winter/rules/sp_payment.gd")
const SeriesArtillery := preload("res://scripts/rules/series/artillery.gd")

const PLACE_ACTION := "declare-front-barrage"
const VOLLEY_ACTION := "front-barrage-volley"
const CLOSE_ACTION := "close-front-barrage"
## 3.4b：翻面后前推 9 回合。
const RECOVERY_TURNS := 9
## 3.4a：目标格 + 至多两个相邻格。
const RUN_TARGET_LIMIT := 3
const SEGMENT := "barrage"


## 3.4a/b — 两枚标记（第 1、第 2 乌克兰方面军），08 p.53 限定仅第 1 回合可用。
static func markers(state: Dictionary) -> Array:
	var rows: Variant = state.get("frontBarrageMarkers")
	if rows is Array and not (rows as Array).is_empty():
		return rows
	var defaults: Array = []
	for front: int in [1, 2]:
		defaults.append({"front": front, "state": "ready", "readyTurn": 0})
	return defaults


## 当前处于空军/海军轰炸环节（移动阶段收尾），且由苏军在行动。
static func window_open(state: Dictionary, actor: String) -> bool:
	if state.get("kind") != "playing" or actor != "soviet":
		return false
	var cursor: Dictionary = state.get("cursor", {})
	return str(cursor.get("phase")) == "movement" \
		and str(cursor.get("phasing")) == actor \
		and str(state.get("movementSegment", "")) == SEGMENT


## 本环节已花用、正在进行中的那枚标记（无则空字典）。
static func active(state: Dictionary) -> Dictionary:
	var run: Variant = state.get("frontBarrage")
	if run is Dictionary and not (run as Dictionary).is_empty():
		return run
	return {}


static func marker(state: Dictionary, front: int) -> Dictionary:
	for row: Dictionary in markers(state):
		if int(row.get("front", 0)) == front:
			return row
	return {}


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	match str(action.get("type", "")):
		PLACE_ACTION:
			return place(state, actor, action, data)
		VOLLEY_ACTION:
			return volley(state, actor, action, data)
		CLOSE_ACTION:
			return close(state, actor)
	return Result.failure("front_barrage_action", "未知的方面军弹幕动作")


## 3.4a 第一段：把标记放进目标格。
static func place(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not window_open(state, actor):
		return Result.failure("front_barrage_window", "方面军弹幕标记只能在空军/海军轰炸环节花用")
	if state.get("barrage") != null:
		return Result.failure("front_barrage_pending", "先结算当前轰炸")
	if not active(state).is_empty():
		return Result.failure("front_barrage_open", "先结束本周的方面军弹幕再花第二枚标记")
	var front := int(action.get("front", 0))
	var cursor: Dictionary = state.get("cursor", {})
	var refusal: Variant = ScenarioJudges.scorpion_barrage_marker_refusal(int(cursor.get("turn", 0)))
	if refusal is Dictionary:
		return Result.failure("front_barrage_turn", str(refusal.get("message", "本回合没有可用的方面军弹幕标记")))
	var row := marker(state, front)
	if row.is_empty():
		return Result.failure("front_barrage_front", "选择方面军炮兵弹幕标记")
	if str(row.get("state", "")) != "ready":
		return Result.failure("front_barrage_not_ready", "该方面军的弹幕标记尚未就绪")
	var center := _hex_id(str(action.get("target", "")))
	if not Barrage.map_has_hex(data, center):
		return Result.failure("front_barrage_target", "弹幕标记须放在图上已有的格")
	var placement := placement(state, actor, data, center, front)
	if not placement.ok:
		return placement
	var next := state.duplicate(true)
	next.frontBarrageMarkers = markers(state)
	next.frontBarrage = {"front": front, "center": center, "hqId": str(placement.value)}
	return Result.success(next)


## 3.4a 放置限制：在该方面军空军集团军的列号分区内（08 无方面军 HQ，分界沿用空军集团军），
## 邻接苏军战斗单位，且在在图苏军司令部的投送距离内。
## 返回 Result.success(hqId)；不满足时给出失败原因。
static func placement(state: Dictionary, actor: String, data: Dictionary, center: String,
		front: int = 0) -> Dictionary:
	if CampaignScenarioRules.front_column_refusal(data, front, center) != "":
		return Result.failure("front_barrage_column", "该方面军的弹幕标记只可用在其空军集团军的列号分区内")
	var graph: Dictionary = data.view.get("mapGraph", {})
	var neighbors: Array = graph.get("neighbors", {}).get(center, [])
	if neighbors.is_empty():
		return Result.failure("front_barrage_target", "弹幕标记须放在图上已有的格")
	var adjacent := false
	for unit_id: String in state.get("units", {}):
		var unit: Dictionary = state.units[unit_id]
		if str(unit.get("side")) != actor or unit.get("combat") != true:
			continue
		if neighbors.has(str(unit.get("hex", ""))):
			adjacent = true
			break
	if not adjacent:
		return Result.failure("front_barrage_target", "目标格须与苏军战斗单位相邻")
	var ledger := SpPayment.new(state, actor, data)
	for hq_id: String in state.get("units", {}):
		var hq: Dictionary = state.units[hq_id]
		if str(hq.get("side")) != actor:
			continue
		var flag: Variant = hq.get("headquarters")
		if not (flag is Dictionary or (flag is bool and flag == true)):
			continue
		if ledger.in_throw_range(hq_id, center):
			return Result.success(hq_id)
	return Result.failure("front_barrage_range", "目标格不在任何苏军司令部的投送距离内")


## 3.4a 第二段：该格（或标记格的两个相邻格）的免费齐射。
static func volley(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	if not window_open(state, actor):
		return Result.failure("front_barrage_window", "方面军弹幕标记只能在空军/海军轰炸环节开火")
	var run := active(state)
	if run.is_empty():
		return Result.failure("front_barrage_scope", "先放置方面军弹幕标记")
	if state.get("barrage") != null:
		return Result.failure("front_barrage_pending", "先结算当前轰炸")
	var target := _hex_id(str(action.get("target", "")))
	var center := str(run.get("center", ""))
	var front := int(run.get("front", 0))
	var graph: Dictionary = data.view.get("mapGraph", {})
	var scope: Array = [center] + (graph.get("neighbors", {}).get(center, []) as Array)
	if not scope.has(target):
		return Result.failure("front_barrage_scope", "只能轰炸标记格及其相邻格")
	# 分界两侧相邻格（s8.xx ↔ s9.xx）：靶格也须留在该方面军空军集团军的列号分区内。
	if CampaignScenarioRules.front_column_refusal(data, front, target) != "":
		return Result.failure("front_barrage_column", "该方面军的弹幕标记只可用在其空军集团军的列号分区内")
	var used: Array = Barrage.front_targets(state)
	if used.has(target):
		return Result.failure("front_barrage_scope", "该格本轮已经轰炸过")
	if used.size() >= RUN_TARGET_LIMIT:
		return Result.failure("front_barrage_scope", "本轮最多轰炸标记格与两个相邻格")
	var batteries: Array = action.get("batteries", [])
	var cluster := _battery_cluster(state, actor, batteries, data)
	if not cluster.ok:
		return cluster
	return Barrage.declare_free_volley(state, actor, action, data, {"front": int(run.get("front", 0))})


## 3.4a「Combat Mode」「same or contiguous hexes」的只读校验，供菜单预先筛选。
static func cluster_ok(state: Dictionary, actor: String, batteries: Array, data: Dictionary) -> bool:
	return _battery_cluster(state, actor, batteries, data).ok


## 3.4a「Combat Mode」「same or contiguous hexes」：全体炮组须为战斗面炮兵，炮位格互相连通。
static func _battery_cluster(state: Dictionary, actor: String, batteries: Array, data: Dictionary) -> Dictionary:
	if batteries.is_empty():
		return Result.failure("front_barrage_battery", "选择一枚或多枚不同的炮兵算子")
	var graph: Dictionary = data.view.get("mapGraph", {})
	var hexes: Array = []
	for battery: Dictionary in batteries:
		var unit: Dictionary = state.get("units", {}).get(str(battery.get("unitId", "")), {})
		if unit.is_empty() or str(unit.get("side")) != actor:
			return Result.failure("front_barrage_battery", "只能使用本方的炮兵算子")
		var face: Variant = SeriesArtillery.barrage_face(unit)
		if not face is Dictionary or int(face.get("strength", 0)) <= 0:
			return Result.failure("front_barrage_battery", "方面军弹幕只能由炮兵算子开火")
		if unit.get("moveMode") == true or unit.get("disorganized") == true:
			return Result.failure("front_barrage_battery", "炮组须处于战斗面且未混乱")
		var hex := str(unit.get("hex", ""))
		if not hexes.has(hex):
			hexes.append(hex)
	if hexes.size() == 1:
		return Result.success(true)
	var neighbors: Dictionary = graph.get("neighbors", {})
	var seen := {str(hexes[0]): true}
	var queue: Array = [str(hexes[0])]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		for near: Variant in (neighbors.get(at, []) as Array):
			var next := str(near)
			if seen.has(next) or not hexes.has(next):
				continue
			seen[next] = true
			queue.append(next)
	for hex: Variant in hexes:
		if not seen.has(str(hex)):
			return Result.failure("front_barrage_battery", "炮组须位于同格或相连格")
	return Result.success(true)


## 3.4b：免费齐射结束后翻面并前推 9 回合；未开火则标记留在 Ready。
static func close(state: Dictionary, actor: String) -> Dictionary:
	if not window_open(state, actor):
		return Result.failure("front_barrage_window", "当前不在空军/海军轰炸环节")
	var run := active(state)
	if run.is_empty():
		return Result.failure("front_barrage_scope", "当前没有待结束的方面军弹幕")
	if state.get("barrage") != null:
		return Result.failure("front_barrage_pending", "先结算当前轰炸")
	var next := state.duplicate(true)
	if not Barrage.front_targets(state).is_empty():
		var rows: Array = []
		for row: Dictionary in markers(state):
			var copy: Dictionary = row.duplicate(true)
			if int(copy.get("front", 0)) == int(run.get("front", 0)):
				copy["state"] = "track"
				copy["readyTurn"] = int(state.get("cursor", {}).get("turn", 0)) + RECOVERY_TURNS
			rows.append(copy)
		next.frontBarrageMarkers = rows
	next.frontBarrage = null
	return Result.success(next)


## 3.4b：到点（该回合苏军增援阶段）把前推的标记转回 Ready。08 只 8 回合，正常对局走不到。
static func recover(state: Dictionary, actor: String) -> void:
	if actor != "soviet":
		return
	var turn := int(state.get("cursor", {}).get("turn", 0))
	var rows: Array = []
	var changed := false
	for row: Dictionary in markers(state):
		var copy: Dictionary = row.duplicate(true)
		if str(copy.get("state", "")) == "track" and int(copy.get("readyTurn", 0)) <= turn:
			copy["state"] = "ready"
			changed = true
		rows.append(copy)
	if changed:
		state.frontBarrageMarkers = rows


static func _hex_id(hex: String) -> String:
	return str(hex).strip_edges().to_lower()