extends SceneTree

## 通用回合链 walker：给一本剧本的初设数据包，从初设一路推进到 `ended`（或卡住时报告断点）。
## 用途是端到端实盘验收——规则两层 + 数据包架构下，任何一本剧本都应该只靠数据就能走完全程。
## 动作策略：每个阶段优先挑“完成/结束”类动作；移动阶段真实打一步 `move-campaign-ground`，
## 战斗阶段真实宣告并打完一场战斗，中途存读档一次再继续；增援段仍按真实候选格落位。
##
## 用法：
##   & Godot --headless --path . --script res://tools/turn-chain-walker.gd -- \
##       works/third-winter/data/packs/01-opening-data.json 01-dnepr-battles [停回合] [步数上限] [存档路径]
##
## 注意：增援落点判定借用作品层的 campaign_reinforcement.progress（视图只下 orderId，
## 候选格要由规则层算），因此本工具目前绑定 third-winter 作品层；换作品时替换该模块。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const CampaignCombatLosses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const CampaignFormationBounds := preload("res://works/third-winter/rules/campaign_formation_bounds.gd")
const Combat := preload("res://works/third-winter/rules/combat.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const FrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const GroundMove := preload("res://works/third-winter/rules/ground_move.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")

const DEFAULT_BUNDLE := "works/third-winter/data/packs/01-opening-data.json"
const DEFAULT_SCENARIO := "01-dnepr-battles"
const DEFAULT_MAX_STEPS := 6000
const SEED := 20261201.0
const END_PHASE := "ended"
const END_WORDS := ["完成", "结束", "跳过", "关闭", "确认"]
const INTERCEPT_TYPES := ["begin-reinforcement-placement", "execute-scheduled-reinforcement", "place-arrival"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var bundle_path: String = str(args[0]) if args.size() > 0 else DEFAULT_BUNDLE
	var scenario: String = str(args[1]) if args.size() > 1 else DEFAULT_SCENARIO
	var stop_turn: int = int(str(args[2])) if args.size() > 2 else 0
	var max_steps: int = int(str(args[3])) if args.size() > 3 else DEFAULT_MAX_STEPS
	var save_path: String = str(args[4]) if args.size() > 4 else "user://ttw_walker_%s.json" % scenario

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
	var flags := {"move": false, "combat": false, "event": false, "save": false, "resume": false}
	var status := "max-steps"
	while steps < max_steps:
		var state: Dictionary = session.state()
		var turn := _turn_number(state)
		var phase := str(state.get("cursor", {}).get("phase", ""))
		if stop_turn > 0 and turn >= stop_turn:
			status = "stop-turn"
			break
		if phase == END_PHASE:
			status = "ended"
			break
		if _turn_step_kind(state) == "ended":
			status = "ended"
			break
		# 09 的脚本初设：按 state.setup.steps 逐条落位/抽签/确认。
		var scripted := _scripted_setup_action(state)
		if not scripted.is_empty():
			var setup_outcome: Dictionary = session.dispatch({"kind": "command", "action": scripted})
			if not setup_outcome.ok:
				status = "fail"
				print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
					" phase=", phase, " type=", str(scripted.get("type", "")),
					" err=", setup_outcome.get("errorMessage", ""))
				break
			steps += 1
			continue
		# 08 初设：按标准部署顺序落飞机 → 警戒营 → 二选一步损 → 确认本方部署。
		# 不走视图的包装 action 索引，避免投影默认选中已部署飞机后反复改派同一架。
		if _is_08(data) and str(state.get("kind", "")) == "setup":
			var setup_action := _08_setup_action(state, data)
			var scorpion_setup: Dictionary = session.dispatch({"kind": "command", "action": setup_action})
			if not scorpion_setup.ok:
				status = "setup-fail"
				print("RESULT status=setup-fail bundle=", bundle_path, " steps=", steps,
					" type=", str(setup_action.get("type", "")),
					" err=", scorpion_setup.get("errorMessage", ""))
				break
			steps += 1
			continue
		# 08 重掷窗口：先由当前持有方答“保留/重掷”，否则增援/战斗投影动作会是空的。
		if _is_08(data) and state.get("reroll") is Dictionary:
			var reroll_holder := str(state.get("rerollHolder", ""))
			var reroll_outcome := {}
			if reroll_holder != "":
				for raw_row: Variant in ScorpionView.menu_entries(state, reroll_holder, {}, data):
					if not raw_row is Dictionary:
						continue
					for raw_action: Variant in (raw_row as Dictionary).get("actions", []):
						if not raw_action is Dictionary \
								or str((raw_action as Dictionary).get("type", "")) != "resolve-reroll":
							continue
						reroll_outcome = session.dispatch({"kind": "command", "seat": reroll_holder,
							"action": (raw_action as Dictionary).duplicate(true)})
						if reroll_outcome.ok:
							break
					if reroll_outcome.get("ok", false) == true:
						break
			if reroll_outcome.get("ok", false) != true:
				status = "reroll-fail"
				print("RESULT status=reroll-fail bundle=", bundle_path, " steps=", steps,
					" err=", str(reroll_outcome.get("errorMessage", "没有重掷选项")))
				break
			steps += 1
			continue
		# 08 非 player-turn 步骤（主动权应答/选先手）：直接按回合步骤的应答方推进。
		if _is_08(data) and str(state.get("kind", "")) == "playing" \
				and _turn_step_kind(state) != "player-turn":
			var initiative := _08_initiative_action(state)
			if initiative.is_empty():
				status = "initiative-stuck"
				print("RESULT status=initiative-stuck bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " stepKind=", _turn_step_kind(state))
				break
			var initiative_request := {"kind": "command", "action": initiative.action}
			if str(initiative.get("seat", "")) != "":
				initiative_request["seat"] = str(initiative.seat)
			var initiative_outcome: Dictionary = session.dispatch(initiative_request)
			if not initiative_outcome.ok:
				status = "initiative-fail"
				print("RESULT status=initiative-fail bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " stepKind=", _turn_step_kind(state),
					" err=", initiative_outcome.get("errorMessage", ""))
				break
			steps += 1
			continue
		# 08 飞机整备阶段没有通用投影动作：先整备可选飞机，整备完发出收口命令。
		if _is_08(data) and phase == "aircraft-refit":
			var refit_action := _08_refit_action(session, data, state)
			if refit_action.is_empty():
				refit_action = {"type": "complete-refit"}
			var refit_outcome: Dictionary = session.dispatch({"kind": "command", "action": refit_action})
			if not refit_outcome.ok:
				status = "refit-fail"
				print("RESULT status=refit-fail bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " type=", str(refit_action.get("type", "")),
					" err=", refit_outcome.get("errorMessage", ""))
				break
			steps += 1
			continue
		# 强制方面军边界的剧本（07）首回合先由玩家拉一条边界线，后续回合默认沿用。
		if phase == "reinforcement" and str(state.get("cursor", {}).get("phasing", "")) == "soviet" \
				and CampaignFormationBounds.boundary_required(state, data) != "" \
				and not FrontBoundary.configured(state):
			var boundary := _draw_required_boundary(session, data)
			if not boundary.ok:
				status = "boundary-fail"
				print("RESULT status=boundary-fail bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " err=", str(boundary.get("error", "")))
				break
			steps += 3
			continue
		# 苏军增援阶段：地图上每个集团军 HQ 都要编入一个方面军，缺的先补上再收口增援。
		if not _is_08(data) and phase == "reinforcement" and str(state.get("cursor", {}).get("phasing", "")) == "soviet":
			var assign := _assignment_action(state, data)
			if not assign.is_empty():
				var assign_outcome: Dictionary = session.dispatch({"kind": "command", "action": assign})
				if not assign_outcome.ok:
					status = "assign-fail"
					print("RESULT status=assign-fail bundle=", bundle_path, " steps=", steps,
						" err=", assign_outcome.get("errorMessage", ""))
					break
				steps += 1
				continue
		# TTW 3.3e：Offensive 满 9 回合的方面军，在苏军增援阶段结束时必须切回 Regrouping，
		# 否则关闭增援会被规则层拒绝。
		if not _is_08(data) and phase == "reinforcement" \
				and str(state.get("cursor", {}).get("phasing", "")) == "soviet" \
				and not CampaignPosture.required(state).is_empty():
			var posture_action := _required_posture_action(session)
			if not posture_action.is_empty():
				var posture_outcome: Dictionary = session.dispatch({"kind": "command", "action": posture_action})
				if not posture_outcome.ok:
					status = "posture-fail"
					print("RESULT status=posture-fail bundle=", bundle_path, " steps=", steps,
						" turn=", turn, " err=", posture_outcome.get("errorMessage", ""))
					break
				steps += 1
				continue
		# 强制方面军边界的剧本（07）：苏军移动阶段优先做一步让泥地最低编成仍成立的移动，
		# 不受全局单步 flags.move 限制，也不让轴心先手移动把这次机会耗掉。
		if state.get("combat") == null and phase == "movement" \
				and CampaignFormationBounds.boundary_required(state, data) != "" \
				and str(state.get("cursor", {}).get("phasing", "")) == "soviet":
			var safe_key := "%d:movement:soviet" % turn
			if str(flags.get("safeKey", "")) != safe_key \
					and _try_boundary_safe_move(session, data, state, "soviet"):
				flags["safeKey"] = safe_key
				flags.move = true
				steps += 1
				continue
		# 真实移动一步（只走一格合法路线）。
		if not flags.move and state.get("combat") == null and phase == "movement":
			if _try_move(session, data, state, str(state.get("cursor", {}).get("phasing", ""))):
				flags.move = true
				steps += 1
				continue
		# 移动阶段收口前若超堆叠，由拥有者自行选摧毁哪枚；walker 优先保 HQ，避免把后续
		# 增援通道依赖的集团军/方面军 HQ 先消灭掉。
		if state.get("combat") == null and phase == "movement" and not _is_08(data):
			var overstack_unit := _overstack_discard_target(state,
				str(state.get("cursor", {}).get("phasing", "")))
			if overstack_unit != "":
				var overstack_outcome: Dictionary = session.dispatch({"kind": "command", "action": {
					"type": CampaignMovement.TYPE_DISCARD_OVERSTACK, "unitId": overstack_unit}})
				if overstack_outcome.ok:
					steps += 1
					continue
				status = "overstack-fail"
				print("RESULT status=overstack-fail bundle=", bundle_path, " steps=", steps,
					" turn=", turn, " err=", overstack_outcome.get("errorMessage", ""))
				break
		# 中途存读档一次
		# 中途存读档一次：把当前会话写入磁盘，再从磁盘恢复并继续同一局。
		if flags.move and not flags.save and state.get("combat") == null:
			flags.save = true
			var saved: Dictionary = session.save_to(save_path, "ttw-walker-%s" % scenario)
			if not saved.ok:
				status = "save-fail"
				print("RESULT status=save-fail bundle=", bundle_path, " steps=", steps,
					" err=", saved.get("errorMessage", ""))
				break
			var read: Dictionary = NativeStore.read(save_path)
			if not read.ok:
				status = "read-fail"
				print("RESULT status=read-fail bundle=", bundle_path, " steps=", steps,
					" err=", read.get("errorMessage", ""))
				break
			var restored: Dictionary = NativeStore.restore(read.value, "ttw-walker-%s" % scenario, data)
			if not restored.ok:
				status = "restore-fail"
				print("RESULT status=restore-fail bundle=", bundle_path, " steps=", steps,
					" err=", restored.get("errorMessage", ""))
				break
			var resumed: Dictionary = LocalSession.resume(data, restored.value, read.value)
			if not resumed.ok:
				status = "resume-fail"
				print("RESULT status=resume-fail bundle=", bundle_path, " steps=", steps,
					" err=", resumed.get("errorMessage", ""))
				break
			session = resumed.value
			flags.resume = true
			continue
		# 战斗：宣告一场可打的战斗，然后按攻方→守方→进击把窗口打完。
		if state.get("combat") is Dictionary:
			if _is_08(data):
				var scorpion_combat: Dictionary = _08_combat_menu_action(session, data, state)
				if scorpion_combat.ok:
					steps += 1
					continue
				status = "combat-fail"
				print("RESULT status=combat-fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
					" step=", str((state.combat as Dictionary).get("step", "")),
					" err=", str(scorpion_combat.get("errorMessage", "")))
				break
			var step_kind := str((state.combat as Dictionary).get("step", ""))
			var combat_outcome: Dictionary = _combat_action(session, data, state, step_kind)
			if combat_outcome.ok:
				steps += 1
				continue
			status = "combat-fail"
			print("RESULT status=combat-fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" step=", step_kind, " err=", combat_outcome.get("errorMessage", ""))
			break
		if not flags.combat and phase in ["combat", "exploitation"]:
			if _is_08(data):
				if _try_declare_08_combat(session, data, state,
						str(state.get("cursor", {}).get("phasing", ""))):
					flags.combat = true
					steps += 1
					continue
			else:
				var combat_key := "%d:%s:%s" % [turn, phase, str(state.get("cursor", {}).get("phasing", ""))]
				if str(flags.get("combatKey", "")) != combat_key \
						and str(state.get("lateTurnSegment", "")) == "ground-combat":
					flags["combatKey"] = combat_key
					if _try_declare_combat(session, data, state, str(state.get("cursor", {}).get("phasing", ""))):
						flags.combat = true
						steps += 1
						continue
		var action := _next_action(session.view(), state)
		if action.is_empty():
			status = "stuck"
			var phasing := str(state.get("cursor", {}).get("phasing", ""))
			print("RESULT status=stuck bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " phasing=", phasing)
			_dump_progress(state, data, phasing)
			break
		var action_label := str(action.get("_label", ""))
		if action_label.find("事件") >= 0:
			flags.event = true
		action.erase("_label")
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
		var outcome: Dictionary
		if action.has("__apply"):
			outcome = session.dispatch({"kind": "apply", "key": str(action.get("__apply", ""))})
		else:
			outcome = session.dispatch({"kind": "command", "action": action})
		if not outcome.ok:
			status = "fail"
			print("RESULT status=fail bundle=", bundle_path, " steps=", steps, " turn=", turn,
				" phase=", phase, " type=", str(action.get("type", "__apply")),
				" err=", outcome.get("errorMessage", ""))
			break
		steps += 1
	var final_state: Dictionary = session.state()
	print("RESULT status=", status, " bundle=", bundle_path, " steps=", steps,
		" turn=", _turn_number(final_state),
		" date=", str((final_state.get("when", {}) as Dictionary).get("date", "")),
		" phase=", str((final_state.get("cursor", {}) as Dictionary).get("phase", "")),
		" placements=", placements, " withdrawals=", withdrawals,
		" move=", flags.move, " combat=", flags.combat, " event=", flags.event,
		" save=", flags.save, " resume=", flags.resume)
	quit(0 if status == "ended" else 1)


static func _is_08(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == "08-korsun-pocket"


static func _turn_number(state: Dictionary) -> int:
	var turn: Variant = state.get("turn", 1)
	if turn is Dictionary:
		return int((turn as Dictionary).get("number", 1))
	return int(turn)


static func _turn_step_kind(state: Dictionary) -> String:
	var turn: Variant = state.get("turn")
	if not turn is Dictionary:
		return ""
	var step: Variant = (turn as Dictionary).get("step")
	return str((step as Dictionary).get("kind", "")) if step is Dictionary else ""


## 08 初设：部署方先把待部署飞机全部放进地图外空军盒，再落警戒营、选步损，最后确认。
static func _08_setup_action(state: Dictionary, data: Dictionary) -> Dictionary:
	var opening: Dictionary = state.get("opening", {})
	var actor := str(opening.get("seat", ""))
	if actor != "axis" and actor != "soviet":
		return {"type": "confirm-setup"}
	var units: Dictionary = opening.get("units", {})
	var pieces: Array = opening.get("pieces", [])
	for raw_piece: Variant in pieces:
		if not raw_piece is Dictionary:
			continue
		var piece: Dictionary = raw_piece
		var location: Variant = piece.get("location", {})
		if str(piece.get("side", "")) == actor and str(piece.get("kind", "")) == "aircraft" \
				and location is Dictionary and str((location as Dictionary).get("kind", "")) == "air-setup":
			return {"type": "base-aircraft", "id": str(piece.get("id", "")),
				"base": {"kind": "off-map-air"}}
	if actor == "axis":
		for raw_counter: Variant in opening.get("drawnAlerts", []):
			if not raw_counter is Dictionary:
				continue
			var counter: Dictionary = raw_counter
			if units.has(str(counter.get("id", ""))):
				continue
			var destinations: Array = []
			for uid: Variant in units:
				if not units[uid] is Dictionary:
					continue
				var unit: Dictionary = units[uid]
				var hex := str(unit.get("hex", ""))
				if str(unit.get("side", "")) == actor and str(uid).begins_with("setup:") \
						and hex != "" and not destinations.has(hex):
					destinations.append(hex)
			var definition: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {}).get(
				str(counter.get("definition", "")), {})
			var re := float(definition.get("re", 0.0))
			for raw_hex: Variant in destinations:
				var total := re
				for uid2: Variant in units:
					if str(uid2) == str(counter.id) or not units[uid2] is Dictionary:
						continue
					var other: Dictionary = units[uid2]
					if str(other.get("hex", "")) == str(raw_hex):
						total += float(other.get("printedRe", 0.0)) - float(other.get("stepsLost", 0.0))
				if total <= 10.0:
					return {"type": "place-setup-alert", "id": str(counter.get("id", "")),
						"hex": str(raw_hex)}
	if actor == "soviet":
		for raw_choice: Variant in opening.get("lossChoices", []):
			if not raw_choice is Dictionary:
				continue
			var choice: Dictionary = raw_choice
			var selected: Variant = choice.get("selected")
			if selected is String and str(selected) != "":
				continue
			var candidates: Array = choice.get("candidates", [])
			if not candidates.is_empty():
				return {"type": "choose-setup-loss", "id": str(candidates[0])}
	return {"type": "confirm-setup"}


## 08 回合间主动权应答：retention 选择不付补给直接掷骰；平局时规则层保持 roll 步骤，下次调用重掷。
static func _08_initiative_action(state: Dictionary) -> Dictionary:
	var turn: Variant = state.get("turn")
	if not turn is Dictionary:
		return {}
	var step: Variant = (turn as Dictionary).get("step")
	if not step is Dictionary:
		return {}
	var kind := str((step as Dictionary).get("kind", ""))
	var responder := str((step as Dictionary).get("responder", ""))
	match kind:
		"retention":
			return {"seat": responder, "action": {"type": "roll-initiative"}}
		"roll":
			return {"action": {"type": "roll-initiative"}}
		"choose-order":
			return {"seat": responder, "action": {"type": "choose-first", "first": responder}}
	return {}


## 08 整备阶段：从视图菜单挑第一条合法整备动作；没有可整备飞机时由调用方发 complete-refit。
static func _08_refit_action(session: RefCounted, data: Dictionary, state: Dictionary) -> Dictionary:
	var view: Dictionary = session.view()
	var actor := str(view.get("actor", ""))
	if actor == "":
		actor = str(state.get("cursor", {}).get("phasing", ""))
	for raw_row: Variant in ScorpionView.menu_entries(state, actor, {}, data):
		if not raw_row is Dictionary:
			continue
		for raw_action: Variant in (raw_row as Dictionary).get("actions", []):
			if raw_action is Dictionary \
					and str((raw_action as Dictionary).get("type", "")) == "refit-aircraft":
				return (raw_action as Dictionary).duplicate(true)
	return {}


## 07 苏军增援首次划界：沿实测可用的 A28.1—A43.35 拉一条 1|2 边界线。
## 后续回合规则按 inheritUntilRedrawn 默认沿用上回合边界，不再重画。
static func _draw_required_boundary(session: RefCounted, data: Dictionary) -> Dictionary:
	var view: Dictionary = session.view()
	var control: Variant = view.get("frontBoundaryControl")
	if not control is Dictionary or (control as Dictionary).is_empty():
		return {"ok": false, "error": "视图没有方面军边界入口"}
	var begun: Dictionary = session.dispatch({"kind": "apply",
		"key": str((control as Dictionary).get("key", ""))})
	if not begun.ok:
		return {"ok": false, "error": "进入拉线态失败：" + str(begun.get("errorMessage", ""))}
	var centers: Dictionary = data.get("view", {}).get("hexLayout", {}).get("hexes", {})
	for raw_hex: Variant in ["A28.1", "A43.35"]:
		var hex := str(raw_hex)
		var point: Variant = centers.get(hex)
		if not point is Array:
			return {"ok": false, "error": "缺少边界端点格：" + hex}
		var clicked: Dictionary = session.dispatch({"kind": "board-left",
			"x": float(point[0]), "y": float(point[1]), "revision": int(session.revision())})
		if not clicked.ok:
			return {"ok": false, "error": "拉线点击 %s 失败：%s" % [hex, str(clicked.get("errorMessage", ""))]}
	return {"ok": true}


## 08 当前战斗窗口：菜单已经按步骤/应答方过滤好合法动作，逐条试到第一条成功的。
static func _08_combat_menu_action(session: RefCounted, data: Dictionary, state: Dictionary) -> Dictionary:
	var combat: Variant = state.get("combat")
	if not combat is Dictionary:
		return {"ok": false, "errorMessage": "08 没有待决战斗"}
	var decision: Dictionary = Combat.decision(combat as Dictionary)
	var seat := str(decision.get("actor", ""))
	if state.get("reroll") is Dictionary:
		seat = str(state.get("rerollHolder", ""))
	if seat == "":
		return {"ok": false, "errorMessage": "08 战斗窗口没有决策方"}
	var last_error := {}
	var rows: Array = ScorpionView.menu_entries(state, seat, {}, data)
	for raw_row: Variant in rows:
		if not raw_row is Dictionary:
			continue
		for raw_action: Variant in (raw_row as Dictionary).get("actions", []):
			if not raw_action is Dictionary:
				continue
			var action: Dictionary = (raw_action as Dictionary).duplicate(true)
			if str(action.get("type", "")) == "":
				continue
			var outcome: Dictionary = session.dispatch({"kind": "command", "seat": seat, "action": action})
			if outcome.ok:
				return outcome
			last_error = outcome
	return last_error if not last_error.is_empty() else {"ok": false, "errorMessage": "08 战斗窗口没有可用菜单动作"}


## 08 宣告一场仗：从选中攻方算子出发，用视图菜单生成合法的 declare-combat 行（含补给支付）。
static func _try_declare_08_combat(session: RefCounted, data: Dictionary, state: Dictionary,
		actor: String) -> bool:
	if actor != "axis" and actor != "soviet":
		return false
	var enemy := "soviet" if actor == "axis" else "axis"
	var units: Dictionary = state.get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var enemy_hexes := {}
	for id: Variant in units:
		if not units[id] is Dictionary:
			continue
		var other: Dictionary = units[id]
		if str(other.get("side", "")) == enemy and other.get("combat") == true \
				and str(other.get("hex", "")) != "":
			enemy_hexes[str(other.hex)] = true
	var done: Array = state.get("combatAttackers", []) if state.get("combatAttackers") is Array else []
	for id: Variant in units:
		if not units[id] is Dictionary:
			continue
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != actor or unit.get("attackCapable") != true:
			continue
		if done.has(str(id)):
			continue
		var from := str(unit.get("hex", ""))
		if from == "":
			continue
		for target: Variant in neighbors.get(from, []):
			if not enemy_hexes.has(str(target)):
				continue
			var menu: Array = ScorpionView.menu_entries(state, actor,
				{"unitId": str(id), "hex": str(target)}, data)
			for row: Variant in menu:
				if not row is Dictionary:
					continue
				for raw_action: Variant in (row as Dictionary).get("actions", []):
					if not raw_action is Dictionary \
							or str((raw_action as Dictionary).get("type", "")) != "declare-combat":
						continue
					var outcome: Dictionary = session.dispatch({"kind": "command",
						"action": (raw_action as Dictionary).duplicate(true)})
					if outcome.ok:
						return true
	return false


## 08 真实移动一步：只找 GroundMove.check 通过的邻格，不替规则层猜动态补给。
static func _try_08_move(session: RefCounted, data: Dictionary, state: Dictionary, actor: String) -> bool:
	var units: Dictionary = state.get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	for unit_id: Variant in units:
		if not units[unit_id] is Dictionary:
			continue
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) != actor or unit.get("deadPile") == true:
			continue
		if str(unit.get("hex", "")) == "" or unit.get("extender") != null:
			continue
		var origin := str(unit.hex)
		for raw_neighbor: Variant in neighbors.get(origin, []):
			var path := [str(raw_neighbor)]
			var checked := GroundMove.check(state, actor, str(unit_id), path, data)
			if not checked.ok:
				continue
			var outcome: Dictionary = session.dispatch({"kind": "command",
				"action": {"type": "ground-move", "unitId": str(unit_id), "path": path}})
			if outcome.ok:
				return true
	return false


## 09 的脚本初设按 state.setup.steps 逐条推进。
static func _scripted_setup_action(state: Dictionary) -> Dictionary:
	if not state.get("setup") is Dictionary:
		return {}
	var setup: Dictionary = state.setup
	var entries: Array = setup.get("steps", [])
	var index := int(setup.get("stepIndex", 0))
	if index < 0 or index >= entries.size():
		return {}
	var step: Variant = entries[index]
	if not step is Dictionary:
		return {}
	var kind := str((step as Dictionary).get("kind", ""))
	match kind:
		"place":
			var destinations: Array = (step as Dictionary).get("destinations", [])
			if destinations.is_empty():
				return {}
			return {"type": "setup-place", "stepId": str(step.id), "hex": str(destinations[0])}
		"draw":
			return {"type": "setup-draw", "stepId": str(step.id)}
		"confirm":
			return {"type": "setup-confirm", "stepId": str(step.id)}
	return {}


## 苏军增援阶段：找一枚尚未编入有效方面军的在図集团军 HQ，编到当前 HQ 最少的方面军。
static func _assignment_action(state: Dictionary, data: Dictionary) -> Dictionary:
	if not FrontBarrage.assignment_window(state, "soviet"):
		return {}
	var fronts: Array = state.get("campaign", {}).get("fronts", data.get("campaign", {}).get("fronts", []))
	var numbers: Array = []
	for front: Variant in fronts:
		if front is Dictionary and int((front as Dictionary).get("front", 0)) > 0:
			numbers.append(int((front as Dictionary).front))
	if numbers.is_empty():
		return {}
	var assignments: Dictionary = state.get("campaign", {}).get("frontAssignments", {})
	var counts := {}
	for number: int in numbers:
		counts[number] = 0
	for id: Variant in assignments:
		var assigned := int(assignments[id])
		if counts.has(assigned):
			counts[assigned] = int(counts[assigned]) + 1
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary or not FrontBarrage.is_army_hq_for(data, unit):
			continue
		if bool((unit as Dictionary).get("deadPile", false)) \
				or str((unit as Dictionary).get("hex", "")) == "":
			continue
		var current := int(assignments.get(str(unit_id), 0))
		if numbers.has(current):
			continue
		var best: int = int(numbers[0])
		for number2: int in numbers:
			if int(counts.get(number2, 0)) < int(counts.get(best, 0)):
				best = number2
		return {"type": FrontBarrage.ASSIGN, "armyId": str(unit_id), "front": best}
	return {}


## 07 等强制方面军边界的剧本：移动一步时优先选一枚炮兵/HQ，使下一回合泥地
## 投送距离下仍能通过 3.3b-C 最低编成，避免普通随机移动把增援收口卡死。
static func _try_boundary_safe_move(session: RefCounted, data: Dictionary, state: Dictionary,
		actor: String) -> bool:
	if actor != "soviet":
		return false
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var ordered: Array = []
	var hq_units: Array = []
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary or str((unit as Dictionary).get("side", "")) != actor \
				or (unit as Dictionary).get("combat") != true \
				or bool((unit as Dictionary).get("deadPile", false)) \
				or str((unit as Dictionary).get("hex", "")) == "":
			continue
		var definition: Variant = definitions.get(str((unit as Dictionary).get("definition", "")), {})
		var name := str((definition as Dictionary).get("name", "")) if definition is Dictionary else ""
		if name.contains("Arty") or name.contains("Katy"):
			ordered.append(str(unit_id))
		elif (unit as Dictionary).get("headquarters") is Dictionary:
			hq_units.append(str(unit_id))
	ordered.append_array(hq_units)
	if ordered.is_empty():
		return false
	var probe: Dictionary = state.duplicate(true)
	probe["weather"] = {"ground": "mud", "flight": "normal"}
	if bool(FrontBoundary.validate_minimum(probe, data).get("ok", false)):
		return false
	for unit_id2: Variant in ordered:
		var uid := str(unit_id2)
		var origin := str(units[uid].get("hex", ""))
		for neighbor: Variant in neighbors.get(origin, []):
			var near := str(neighbor)
			if not CampaignMovement.check(state, actor, uid, [near], data).get("ok", false):
				continue
			probe.opening.units[uid].hex = near
			var valid: bool = bool(FrontBoundary.validate_minimum(probe, data).get("ok", false))
			probe.opening.units[uid].hex = origin
			if not valid:
				continue
			var outcome: Dictionary = session.dispatch({"kind": "command", "action": {
				"type": CampaignMovement.TYPE_MOVE, "unitId": uid, "path": [near]}})
			if outcome.ok:
				return true
	return false


static func _overstack_discard_target(state: Dictionary, actor: String) -> String:
	if actor != "axis" and actor != "soviet":
		return ""
	var over := CampaignMovement.overstacked(state, actor)
	if over.is_empty():
		return ""
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var best_id := ""
	var best_score := INF
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary or str((unit as Dictionary).get("side", "")) != actor \
				or (unit as Dictionary).get("combat") != true \
				or bool((unit as Dictionary).get("deadPile", false)):
			continue
		var hex := str((unit as Dictionary).get("hex", ""))
		if not over.has(hex):
			continue
		var score := float((unit as Dictionary).get("currentRe", 1.0))
		if str((unit as Dictionary).get("kind", "")) == "hq" \
				or (unit as Dictionary).get("headquarters") is Dictionary:
			score += 100.0
		if score < best_score:
			best_score = score
			best_id = str(unit_id)
	return best_id


## 真实移动一步：找一枚本方可战且仍有 MP 的单位，向相邻格走一格。
static func _try_move(session: RefCounted, data: Dictionary, state: Dictionary, actor: String) -> bool:
	if actor != "axis" and actor != "soviet":
		return false
	if _is_08(data):
		return _try_08_move(session, data, state, actor)
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var nine := data.has("setup")
	# 02 开局有近千枚算子：每枚候选都做一次完整 check 会把实盘拖到十几分钟。
	# walker 只需真实走一步，因此按算子顺序最多试 64 枚候选，不走全量枚举。
	var considered := 0
	for unit_id: Variant in units:
		var unit: Variant = units[unit_id]
		if not unit is Dictionary:
			continue
		var unit_dict: Dictionary = unit
		if str(unit_dict.get("side", "")) != actor or unit_dict.get("combat") != true:
			continue
		if bool(unit_dict.get("deadPile", false)) or str(unit_dict.get("hex", "")) == "":
			continue
		# 战略模式单位的 check 要重建全图补给网络（一次约 2 秒）；walker 只为实盘走一步，
		# 优先普通移动面单位，避免在 02 这种近千枚算子的开局里连扫几十枚战略单位。
		if str(CampaignMovement.movement_profile(unit_dict, data).get("mode", "")) == "strat":
			continue
		considered += 1
		if considered > 64:
			break
		var origin := str(unit_dict.hex)
		for neighbor: Variant in neighbors.get(origin, []):
			var path := [str(neighbor)]
			var checked: Dictionary = CampaignMovement.check(state, actor, str(unit_id), path, data)
			if not checked.ok:
				continue
			var action_type: String = "ground-move" if nine else CampaignMovement.TYPE_MOVE
			var outcome: Dictionary = session.dispatch({"kind": "command", "action": {
				"type": action_type, "unitId": str(unit_id), "path": path}})
			if outcome.ok:
				return true
	return false


## 宣告一场仗：目标格有敌方可战单位、相邻格有本方攻击手且战斗补给可追溯。
static func _try_declare_combat(session: RefCounted, data: Dictionary, state: Dictionary, actor: String) -> bool:
	if actor != "axis" and actor != "soviet":
		return false
	var enemy := "soviet" if actor == "axis" else "axis"
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var neighbors: Dictionary = data.get("view", {}).get("mapGraph", {}).get("neighbors", {})
	var by_hex := {}
	for id: Variant in units:
		if not units[id] is Dictionary:
			continue
		var hex := str(units[id].get("hex", ""))
		if hex == "":
			continue
		if not by_hex.has(hex):
			by_hex[hex] = []
		(by_hex[hex] as Array).append(str(id))
	var attackers_done: Array = state.get("combatAttackers", []) if state.get("combatAttackers") is Array else []
	var network: Variant = CampaignSupply.network_for(state, data, actor)
	for target: Variant in by_hex:
		var defenders: Array = []
		for id: String in by_hex[target]:
			var du: Dictionary = units[id]
			if str(du.get("side", "")) == enemy and du.get("combat") == true:
				defenders.append(id)
		if defenders.is_empty():
			continue
		var attackers: Array = []
		for near: Variant in neighbors.get(str(target), []):
			for id: String in by_hex.get(str(near), []):
				var au: Dictionary = units[id]
				if str(au.get("side", "")) == actor and au.get("attackCapable") == true \
						and not attackers_done.has(id):
					attackers.append(id)
		if attackers.is_empty():
			continue
		var supply := _combat_supply(state, actor, attackers, network)
		if supply.is_empty():
			continue
		var outcome: Dictionary = session.dispatch({"kind": "command", "action": {
			"type": CampaignCombat.TYPE_DECLARE, "target": str(target),
			"attackers": attackers, "supply": supply}})
		if outcome.ok:
			return true
	return false


static func _combat_supply(state: Dictionary, actor: String, attackers: Array, network: Variant) -> Dictionary:
	var cost := 0
	for id: String in attackers:
		cost += CampaignCombatLosses.remaining(state.opening.units[id])
	for hex: Variant in state.get("supplyDumps", {}).get(actor, {}):
		if int(state.supplyDumps[actor][hex]) < cost:
			continue
		var traceable := true
		for id: String in attackers:
			var unit: Dictionary = state.opening.units[id]
			if not network.can_use_dump(str(unit.get("hex", "")), str(hex), str(unit.get("mobility", "leg"))):
				traceable = false
				break
		if traceable:
			return {"source": {"kind": "dump", "hex": str(hex)}}
	return {}


## 战斗窗口内按当前步骤提交一条真实结算命令。
static func _combat_action(session: RefCounted, data: Dictionary, state: Dictionary, step_kind: String) -> Dictionary:
	var combat: Dictionary = state.combat
	match step_kind:
		"attacker-result":
			var ob := _obligations(state, combat, "attackers", "attacker", "attackerLeader")
			return session.dispatch({"kind": "command", "action": {
				"type": CampaignCombat.TYPE_RESOLVE, "lossOrder": ob.order, "optionLosses": ob.option}})
		"defender-result":
			var ob2 := _obligations(state, combat, "defenders", "defender", "defenderLeader")
			return session.dispatch({"kind": "command", "action": {
				"type": CampaignCombat.TYPE_DEFENDER_OPTION, "lossOrder": ob2.order, "optionLosses": ob2.option}})
		"advance":
			return session.dispatch({"kind": "command", "action": {"type": CampaignCombat.TYPE_ADVANCE}})
	return {"ok": false, "errorMessage": "未知战斗步骤 %s" % step_kind}


static func _obligations(state: Dictionary, combat: Dictionary, ids_key: String, roll_key: String,
		leader_key: String) -> Dictionary:
	var units: Dictionary = state.opening.units
	var remaining := {}
	var available := 0
	var ids: Array = combat.get(ids_key, [])
	for id: String in ids:
		var left := CampaignCombatLosses.remaining(units.get(id, {}))
		remaining[id] = left
		available += left
	var roll: Dictionary = (combat.get("roll", {}) as Dictionary).get(roll_key, {})
	var mandatory := mini(available, int(roll.get("loss", 0)))
	var option_limit := mini(int(roll.get("option", 0)), available - mandatory)
	var total := mandatory + option_limit
	return {"total": total, "option": option_limit,
		"order": CampaignCombat._default_loss_order(remaining, str(combat.get(leader_key, "")), total, ids)}


## 卡住时把当侧增援日程逐条打出来：没有动作多半是某条订单停在 no-destination/counter-unavailable，
## 而那一条恰恰是视图不给按钮、也不许关闭的原因。
static func _dump_progress(state: Dictionary, data: Dictionary, side: String) -> void:
	if side != "axis" and side != "soviet":
		return
	if _is_08(data):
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


## 苏军增援阶段结束时视图会给出合法的「切回 Regrouping」动作；只取规则层允许的那几条。
static func _required_posture_action(session: RefCounted) -> Dictionary:
	var view: Dictionary = session.view()
	for raw_row: Variant in (view.get("actions", []) as Array):
		if not raw_row is Dictionary:
			continue
		var row: Dictionary = raw_row
		var candidates: Array = []
		if str(row.get("type", "")) != "":
			candidates.append(row)
		elif row.get("actions") is Array:
			candidates = row.actions
		for raw_action: Variant in candidates:
			if not raw_action is Dictionary:
				continue
			var action: Dictionary = raw_action
			if str(action.get("type", "")) == CampaignPosture.TYPE_CHANGE \
					and str(action.get("posture", "")) == "regrouping":
				return action.duplicate(true)
	return {}


## 优先“完成/结束”类动作，其次第一个动作。
## 08 的初设动作是 `kind=command` 的包装行（只有 key + actionTypes，没有 type），用 `__apply` 交回会话执行整组。
static func _next_action(frame: Dictionary, state: Dictionary = {}) -> Dictionary:
	var phase := str((state.get("cursor", {}) as Dictionary).get("phase", ""))
	var in_setup := str(state.get("kind", "")) == "setup" or phase == "setup"
	var all: Array = []
	for act: Variant in (frame.get("actions", []) as Array):
		if not act is Dictionary:
			continue
		var row: Dictionary = act
		if str(row.get("type", "")) != "":
			var direct: Dictionary = row.duplicate(true)
			direct["_label"] = str((row as Dictionary).get("label", ""))
			all.append(direct)
			continue
		var inner_actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if not inner_actions.is_empty():
			var intercept := false
			for inner: Variant in inner_actions:
				if inner is Dictionary and str((inner as Dictionary).get("type", "")) in INTERCEPT_TYPES:
					intercept = true
					break
			if intercept or str(row.get("key", "")) == "" or not in_setup:
				for inner2: Variant in inner_actions:
					if inner2 is Dictionary and str((inner2 as Dictionary).get("type", "")) != "":
						var inner_action: Dictionary = (inner2 as Dictionary).duplicate(true)
						inner_action["_label"] = str(row.get("label", ""))
						all.append(inner_action)
			else:
				all.append({"__apply": str(row.key), "_label": str(row.get("label", ""))})
			continue
		if str(row.get("key", "")) != "" and row.get("actionTypes") is Array:
			all.append({"__apply": str(row.key), "_label": str(row.get("label", ""))})
	for act2: Variant in all:
		var label := str((act2 as Dictionary).get("_label", (act2 as Dictionary).get("label", "")))
		for word: String in END_WORDS:
			if label.find(word) >= 0:
				return act2
	return all[0] if not all.is_empty() else {}
