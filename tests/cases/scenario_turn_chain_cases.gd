extends RefCounted

## 整回合链短烟测（02 第一回合前半段）：用真实数据包从初设走到移动，确认开局那批撤编令
## 能被整单结算掉。这是常驻回归里唯一一条走会话层的用例，只验“玩家点得动”这条通路。
##
## 走会话层而不是直调规则层：验证的是"玩家在界面上能不能把这一步走完"，
## 所以每个动作都取自视图当前给出的那一行。
##
## 为什么只跑 40 步：每步都要重新投影整份数据包，全程跑一本要几千步、分钟级，
## 放进常驻回归不可接受。整本剧本到终局的验证交给 `tools/turn-chain-walker.gd` 单独跑，
## 结果记在该批 commit message 与 docs/东线方案.md 附录 A，不进回归。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")

const SCENARIO := "02-gotterdammerung"
const BUNDLE := "works/third-winter/data/packs/02-opening-data.json"
const SEED := 20261201.0
const MAX_STEPS := 40

## OCS 序列实况：初设 → 预回合 → 整备 → 增援 → 移动 → 补给。
const ORDER := ["setup", "pre-turn", "aircraft-refit", "reinforcement"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE, SCENARIO)
	expect.call(bundle.ok, "02 数据包可读：%s" % bundle.get("errorMessage", ""))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	var opened := LocalSession.open(data, SEED)
	expect.call(opened.ok, "02 可开会话：%s" % opened.get("errorMessage", ""))
	if not opened.ok:
		return
	var session: RefCounted = opened.value
	var seen := []
	var withdrawals := 0
	var steps := 0
	while steps < MAX_STEPS:
		var state: Dictionary = session.state()
		var phase := str(state.get("cursor", {}).get("phase", ""))
		if seen.is_empty() or seen.back() != phase:
			seen.append(phase)
		var action := _first_from(session.view())
		if action.is_empty():
			break
		if str(action.get("type", "")) == "begin-reinforcement-placement":
			action = _placement(state, data, str(state.get("cursor", {}).get("phasing", "")),
				str(action.get("orderId", "")))
		if str(action.get("type", "")) == "complete-scheduled-reinforcements":
			_assign_all_army_hqs(state, data)
		var outcome: Dictionary = session.dispatch({"kind": "command", "action": action})
		expect.call(outcome.ok, "02 第 %d 步（%s）%s 可执行：%s" % [steps, phase,
			str(action.get("type", "")), outcome.get("errorMessage", "")])
		if not outcome.ok:
			return
		if str(action.get("type", "")) == "execute-scheduled-reinforcement" and not action.has("placements"):
			withdrawals += 1
		steps += 1
		if phase == "movement":
			break
	var index := 0
	for name: String in ORDER:
		var at := seen.find(name, index)
		expect.call(at >= 0, "02 整回合经过 %s" % name)
		if at < 0:
			return
		index = at + 1
	# 02 开局那 11 条同日撤编令必须能被结算掉，否则“完成增援日程”永远不会出现。
	expect.call(withdrawals >= 4, "02 撤编令可以整单结算（实际 %d 单）" % withdrawals)
	expect.call(str(session.state().get("cursor", {}).get("phase", "")) == "movement",
		"02 增援阶段能整段收口并进入移动")


## 3.3b-B 的测试夹具：玩家在增援阶段会逐枚编属；这里在结束日程前把在图 Army HQ 都编到第 1 方面军。
static func _assign_all_army_hqs(state: Dictionary, data: Dictionary) -> void:
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	for unit_id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[unit_id]
		if FrontBarrage.is_army_hq_for(data, unit):
			assignments[unit_id] = 1
	state["campaign"]["frontAssignments"] = assignments


## 界面上的“放置增援”只是开启选择；真正落地要么给到达格，要么是撤编令直接结算。
static func _placement(state: Dictionary, data: Dictionary, side: String, order_id: String) -> Dictionary:
	for entry: Dictionary in CampaignReinforcement.progress(state, data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		var candidates: Dictionary = entry.get("candidates", {})
		if candidates.is_empty():
			return {}
		var hex := str((candidates.keys() as Array)[0])
		if entry.has("supply"):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "hex": hex}
		var placements := []
		for counter_id: String in (entry.get("counterIds", []) as Array):
			placements.append({"counterId": counter_id, "hex": hex})
		return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "placements": placements}
	return {}


## 视图的行有两种形状：直接带 type，或一个按钮里裹 actions。
static func _first_from(frame: Dictionary) -> Dictionary:
	for act: Variant in (frame.get("actions", []) as Array):
		if not act is Dictionary:
			continue
		var picked := act as Dictionary
		var action_type := str(picked.get("type", ""))
		if action_type == "place-campaign-aircraft":
			continue
		if action_type != "":
			return picked
		for inner: Variant in (picked.get("actions", []) as Array):
			if not inner is Dictionary:
				continue
			var typed := inner as Dictionary
			# 初设飞机落位已由 setupInfo 卡片流接管，不再作为通用动作行交给玩家；
			# 本条烟测只走回合链，跳过这个子流程直接进入完成初设。
			if str(typed.get("type", "")) == "place-campaign-aircraft":
				continue
			if str(typed.get("type", "")) != "":
				return typed
	return {}
