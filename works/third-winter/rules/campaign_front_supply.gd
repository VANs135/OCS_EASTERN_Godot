extends RefCounted

## TTW 3.3b-E：Assigned Army HQ 不得跨方面军边界拖取/投送具象补给。
##
## 只约束“具象 SP 的 draw / throw”：HQ 作为 trace 节点（“抽象补给源”）不受影响；
## 12.6 的 Trace 本身也明确可以跨方面军边界（3.3b-E 末句）。
##
## 边界与编属都是玩家在苏军增援阶段输入的运行时状态；没有边界/编属时全部放行。

static func assigned_front(state: Dictionary, hq_id: String) -> int:
	if hq_id == "":
		return 0
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	return int(assignments.get(hq_id, 0))


## 3.3b-B 允许 HQ 不在所属方面军边界内；3.3b-E 只禁止“跨其方面军边界”。
## 因此以 assignedFront 的边界为准：HQ 当前在界内，则 draw/throw 的两端都须在界内；
## HQ 当前在界外，则两端都须在界外。不能把 HQ 当前所在格的相邻方面军误当成它的边界。
static func allows(hq: Dictionary, hex: String) -> bool:
	var front := int(hq.get("assignedFront", 0))
	if front <= 0:
		return true
	var ownership: Dictionary = hq.get("frontOwnership", {})
	if ownership.is_empty():
		return true
	var hq_side := int(ownership.get(str(hq.get("hex", "")), 0))
	var target_side := int(ownership.get(hex, 0))
	if hq_side <= 0 or target_side <= 0:
		return true
	var hq_inside := hq_side == front
	var target_inside := target_side == front
	return hq_inside == target_inside


static func decorate(headquarters: Array, state: Dictionary) -> Array:
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	if assignments.is_empty():
		return headquarters
	var ownership: Dictionary = state.get("campaign", {}).get("frontBoundaries", {}).get("ownership", {})
	if ownership.is_empty():
		return headquarters
	for hq: Dictionary in headquarters:
		var front := int(assignments.get(str(hq.get("id", "")), 0))
		if front <= 0:
			continue
		hq["assignedFront"] = front
		# SupplyNetwork 是一次性快照；边界重划不能反向改写已建好的网络。
		hq["frontOwnership"] = ownership.duplicate()
	return headquarters
