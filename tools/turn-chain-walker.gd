extends SceneTree

## 通用回合链 walker：给一本剧本的初设数据包，从初设一路推进到 `ended`（或卡住时报告断点）。
## 用途是端到端验收——规则两层 + 数据包架构下，任何一本剧本都应该只靠数据就能走完全程。
## 动作策略刻意保守：每个阶段优先挑“完成/结束”类动作，避免逐单位走位把耗时拉长；
## 增援段仍按真实候选格落位（含掷骰到达、撤编、进盒、进死人堆）。
##
## 用法：
##   & Godot --headless --path . --script res://tools/turn-chain-walker.gd -- \
##       works/third-winter/data/packs/01-opening-data.json 01-dnepr-battles [停回合] [步数上限]
##
## 注意：增援落点判定借用作品层的 campaign_reinforcement.progress（视图只下 orderId，
## 候选格要由规则层算），因此本工具目前绑定 third-winter 作品层；换作品时替换该模块。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")

const DEFAULT_BUNDLE := "works/third-winter/data/packs/01-opening-data.json"
const DEFAULT_SCENARIO := "01-dnepr-battles"
const DEFAULT_MAX_STEPS := 6000
const SEED := 20261201.0
const END_PHASE := "ended"
const END_WORDS := ["完成", "结束", "跳过", "关闭", "确认"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var bundle_path: String = str(args[0]) if args.size() > 0 else DEFAULT_BUNDLE
	var scenario: String = str(args[1]) if args.size() > 1 else DEFAULT_SCENARIO
	var stop_turn: int = int(str(args[2])) if args.size() > 2 else 0
	var max_steps: int = int(str(args[3])) if args.size() > 3 else DEFAULT_MAX_STEPS

	var bundle := ScorpionData.read_for(bundle_path, scenario)
	if not bundle.ok:
		print("RESULT status=bundle-fail bundle=", bundle_path, " err=", bundle.get("errorMessage", ""))
		quit(1)
		return
	var data: Dictionary = bundle.value
	var opened := LocalSession.open(data, SEED)
	if not opened.ok:
		print("RESULT status=open-fail bundle=", bundle_path, " err=", opened.get("errorMessage", ""))
		quit(1)
		return
	var session: RefCounted = opened.value
	var steps := 0
	var placements := 0
	var withdrawals := 0
	var status := "max-steps"
	while steps < max_steps:
		var state: Dictionary = session.state()
		var turn := int(state.get("turn", 1))
		var phase := str(state.get("cursor", {}).get("phase", ""))
		if stop_turn > 0 and turn >= stop_turn:
			status = "stop-turn"
			break
		if phase == END_PHASE:
			status = "ended"
			break
		var action := _next_action(session.view())
		if action.is_empty():
			status = "stuck"
			var phasing := str(state.get("cursor", {}).get("phasing", ""))
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " phasing=", phasing)
			_dump_progress(state, data, phasing)
			break
		if str(action.get("type", "")) == "begin-reinforcement-placement":
			action = _placement(state, data, str(state.get("cursor", {}).get("phasing", "")),
				str(action.get("orderId", "")))
			if action.is_empty():
				status = "no-placement"
				print("RESULT status=no-placement bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " orderId=", str(action.get("orderId", "")))
				break
			placements += 1
		if str(action.get("type", "")) == "execute-scheduled-reinforcement" \
				and not action.has("placements"):
			withdrawals += 1
		var outcome: Dictionary = session.dispatch({"kind": "command", "action": action})
		if not outcome.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " type=", str(action.get("type", "")),
				" err=", outcome.get("errorMessage", ""))
			break
		steps += 1
	var final_state: Dictionary = session.state()
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", int(final_state.get("turn", 1)),
		" date=", str((final_state.get("when", {}) as Dictionary).get("date", "")),
		" phase=", str((final_state.get("cursor", {}) as Dictionary).get("phase", "")),
		" placements=", placements, " withdrawals=", withdrawals)
	quit(0 if status == "ended" else 1)


## 卡住时把当侧增援日程逐条打出来：没有动作多半是某条订单停在 no-destination/counter-unavailable，
## 而那一条恰恰是视图不给按钮、也不许关闭的原因。
static func _dump_progress(state: Dictionary, data: Dictionary, side: String) -> void:
	if side != "axis" and side != "soviet":
		return
	for entry: Variant in CampaignReinforcement.progress(state, data, side):
		if not entry is Dictionary:
			continue
		var item: Dictionary = entry
		if str(item.get("status", "")) == "settled":
			continue
		print("  ORDER ", str(item.get("id", "")), " status=", str(item.get("status", "")),
			" ref=", str(item.get("ref", "")), " candidates=", (item.get("candidates", {}) as Dictionary).size())


## 增援段：视图只给 orderId，落点由规则层算；没有候选格就报告，而不是瞎猜一格。
static func _placement(state: Dictionary, data: Dictionary, side: String, order_id: String) -> Dictionary:
	for entry: Dictionary in CampaignReinforcement.progress(state, data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		if entry.get("marker", false) or entry.get("withdraw", false):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id}
		var off_map := str(entry.get("offMap", ""))
		if off_map != "":
			var off := {"type": "execute-scheduled-reinforcement", "orderId": order_id}
			if off_map == "rvgk":
				off["box"] = "1"
			return off
		var candidates: Dictionary = entry.get("candidates", {})
		if candidates.is_empty():
			return {}
		var hex := str((candidates.keys() as Array)[0])
		if entry.has("supply"):
			return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "hex": hex}
		var rows: Array = []
		for counter_id: String in (entry.get("counterIds", []) as Array):
			rows.append({"counterId": counter_id, "hex": hex})
		return {"type": "execute-scheduled-reinforcement", "orderId": order_id, "placements": rows}
	return {}


## 只验证链路：优先“完成/结束”类动作，其次第一个动作。
static func _next_action(frame: Dictionary) -> Dictionary:
	var all: Array = []
	for act: Variant in (frame.get("actions", []) as Array):
		if not act is Dictionary:
			continue
		if str((act as Dictionary).get("type", "")) != "":
			all.append(act)
			continue
		for inner: Variant in ((act as Dictionary).get("actions", []) as Array):
			if inner is Dictionary and str((inner as Dictionary).get("type", "")) != "":
				all.append(inner)
	for act2: Variant in all:
		var label := str((act2 as Dictionary).get("label", ""))
		for word: String in END_WORDS:
			if label.find(word) >= 0:
				return act2
	return all[0] if not all.is_empty() else {}
