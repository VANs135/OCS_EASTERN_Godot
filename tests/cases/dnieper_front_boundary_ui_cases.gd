extends RefCounted

## Q07：方面军边界在 UI 上由“点两个格心”驱动；本用例只验证
## 进入拉线态、首点/次点与草稿投影，不提交具体三条线。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const FrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 边界 UI 数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var created := Campaign.create_record(data.opening, 9.0, data)
	expect.call(created.ok, created.get("errorMessage", "01 开局可创建"))
	if not created.ok:
		return
	var record: Dictionary = created.value
	record.state.cursor = {"first": "soviet", "phasing": "soviet", "phase": "reinforcement"}
	record.state.reinforcement = {"stage": "opening"}
	var started := LocalSession.resume(data, record)
	expect.call(started.ok, started.get("errorMessage", "会话可载入增援开局"))
	if not started.ok:
		return
	var session: RefCounted = started.value
	var view: Dictionary = session.view()
	var control: Variant = view.get("frontBoundaryControl")
	expect.call(control is Dictionary and not (control as Dictionary).is_empty(),
		"苏军增援阶段给出划定方面军边界入口")
	if not control is Dictionary:
		return
	var begun: Dictionary = session.dispatch({"kind": "apply",
		"key": str((control as Dictionary).get("key", ""))})
	expect.call(begun.ok, begun.get("errorMessage", "可进入拉线态"))
	var draft: Variant = begun.value.get("frame", {}).get("frontBoundaryDraft")
	expect.call(draft is Dictionary and int((draft as Dictionary).get("index", -1)) == 0,
		"拉线态从第一条 1|2 开始")

	var picked := _two_centers(data)
	expect.call(picked.size() == 2, "地图上找得到两个格心")
	if picked.size() != 2:
		return
	var first: Dictionary = session.dispatch({"kind": "board-left", "x": picked[0].x, "y": picked[0].y,
		"revision": int(session.revision())})
	expect.call(first.ok, first.get("errorMessage", "第一次点格心可记录起点"))
	draft = first.value.get("frame", {}).get("frontBoundaryDraft")
	expect.call(draft is Dictionary and (draft as Dictionary).has("start"),
		"第一次点格心后显示起点")
	var second: Dictionary = session.dispatch({"kind": "board-left", "x": picked[1].x, "y": picked[1].y,
		"revision": int(session.revision())})
	expect.call(second.ok, second.get("errorMessage", "第二次点格心可完成第一条线"))
	draft = second.value.get("frame", {}).get("frontBoundaryDraft")
	expect.call(draft is Dictionary and (draft as Dictionary).get("lines", []).size() == 1,
		"第二次点格心后草稿里有一条边界线")
	expect.call(draft is Dictionary and int((draft as Dictionary).get("index", 1)) == 1,
		"完成后推进到下一条 2|3")
	expect.call(not FrontBoundary.configured(session.state()),
		"三条线未画完前不提前落盘")


static func _two_centers(data: Dictionary) -> Array:
	var centers: Dictionary = data.view.get("hexLayout", {}).get("hexes", {})
	var graph: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
	var picked := []
	for hex: String in graph:
		if not centers.has(hex):
			continue
		var point: Array = centers[hex]
		picked.append(Vector2(float(point[0]), float(point[1])))
		if picked.size() == 2:
			break
	return picked
