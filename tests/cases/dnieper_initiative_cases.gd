extends RefCounted

## OCS 2.3 先手 2d6 / TTW 5.0 终局（63 回合、VP 阈值、突然死亡、4 月三连 Mud）。

const Rng := preload("res://scripts/core/rng.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignInitiative := preload("res://works/third-winter/rules/campaign_initiative.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const CampaignCombat := preload("res://works/third-winter/rules/campaign_combat.gd")
const Round := preload("res://works/third-winter/rules/round.gd")
const DnieperRiver := preload("res://works/third-winter/rules/dnieper_river.gd")
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const LocalSession := preload("res://scripts/session/local_session.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_check_initiative(expect)
	_check_replayed_initiative(expect)
	_check_victory(expect)
	_check_endgame(expect)
	_check_dnepr_penalty(expect)


static func _check_initiative(expect: Callable) -> void:
	var fixed := CampaignInitiative.roll(_initiative_state(1), "soviet")
	expect.call(not fixed.ok and fixed.errorCode == "initiative_fixed",
		"2.3：第 1 回合先手由剧本固定")
	var state := _initiative_state(2)
	var rolled := CampaignInitiative.roll(state, "soviet")
	expect.call(rolled.ok, rolled.get("errorMessage", "先手可掷 2d6"))
	if not rolled.ok:
		return
	var pending: Dictionary = rolled.value.initiativePending
	expect.call(str(pending.get("source", "")) == "roll"
		and int(pending.scores.soviet) != int(pending.scores.axis),
		"2.3：双方各 2d6，平局重掷后分出高低")
	var again := CampaignInitiative.roll(rolled.value, "soviet")
	expect.call(not again.ok and again.errorCode == "initiative_pending",
		"2.3：掷过之后等胜者选择")
	var loser := "axis" if str(pending.winner) == "soviet" else "soviet"
	var wrong := CampaignInitiative.elect(rolled.value, loser, {"choice": "first"})
	expect.call(not wrong.ok and wrong.errorCode == "initiative_wrong_side",
		"2.3：只有胜者可选先后")
	var elected := CampaignInitiative.elect(rolled.value, str(pending.winner), {"choice": "second"})
	expect.call(elected.ok, elected.get("errorMessage", "胜者可选择后手"))
	if elected.ok:
		expect.call(str(elected.value.cursor.first) == loser \
			and str(elected.value.cursor.phase) == "aircraft-refit",
			"2.3：胜者选后手则由对方先行动")
		expect.call(str(elected.value.initiative.lastFirst) == "soviet",
			"先手记录保留上回合先手")
	var auto := _initiative_state(2)
	auto["initiativeAuto"] = "axis"
	var before := int(auto.rng.drawCount)
	var auto_rolled := CampaignInitiative.roll(auto, "soviet")
	expect.call(auto_rolled.ok and str(auto_rolled.value.initiativePending.winner) == "axis" \
		and str(auto_rolled.value.initiativePending.source) == "event" \
		and int(auto_rolled.value.rng.drawCount) == before,
		"C-16/C-21：自动先手不掷骰")


static func _check_replayed_initiative(expect: Callable) -> void:
	# 种子 9：首轮 5、1 对 1、5 平局，次轮 4、6 对 1、2。
	var scorpion := {"kind": "playing", "rng": Rng.create_rng_state(9.0),
		"turn": {"number": 2, "step": {"kind": "roll", "retention": "soviet"}}}
	var tied := Round.answer(scorpion, "axis", {"type": "roll-initiative"}, {})
	expect.call(tied.ok and tied.value.turn.step.kind == "roll" and tied.value.rng.drawCount == 4,
		"08 平局后停在重掷步骤")
	var rolled := Round.answer(scorpion, "axis", {"type": "roll-initiative"}, {})
	expect.call(rolled.ok and rolled.value.turn.step.responder == "axis"
		and rolled.value.turn.step.retention == "axis" and rolled.value.rng.drawCount == 8,
		"08 轴心先掷，第二次命令分胜负并保留主动权闸口")
	var chosen := Round.answer(scorpion, "axis", {"type": "choose-first", "first": "soviet"}, {})
	expect.call(chosen.ok and chosen.value.cursor ==
		{"turn": 2, "phase": "aircraft-refit", "first": "soviet", "phasing": "soviet", "retention": "axis"},
		"08 胜者选对方先行，开始整备并保留回合号和主动权记录")

	var loaded := ScorpionData.read_for("works/third-winter/data/packs/01-opening-data.json", "01-dnepr-battles")
	expect.call(loaded.ok, "战役先手续档使用 01 数据包")
	if not loaded.ok:
		return
	var data: Dictionary = loaded.value
	var record: Dictionary = Campaign.create_record(data.opening, 9.0, data).value
	record.state.turn = 2
	record.state.cursor = {"phase": "pre-turn", "segment": "initiative", "first": "soviet", "phasing": "soviet"}
	var outcome := Campaign.submit(record, "soviet", {"id": "initiative-roll", "expectedRevision": 0,
		"action": {"type": "roll-campaign-initiative"}}, data)
	expect.call(outcome.ok, outcome.get("errorMessage", "战役在一条命令内重掷"))
	if not outcome.ok:
		return
	var state: Dictionary = outcome.value.record.state
	var rolls: Array = state.preTurnRolls
	expect.call(state.initiativePending == {"winner": "soviet", "source": "roll", "scores": {"soviet": 10, "axis": 3}}
		and state.rng == scorpion.rng, "战役苏方先掷，两条线消费同一骰流")
	var trace := []
	for entry: Dictionary in rolls:
		trace.append([entry.check, entry.dice.faces, entry.before, entry.after])
	expect.call(trace == [["initiative-soviet", [5, 1], 0, 2], ["initiative-axis", [1, 5], 2, 4],
		["initiative-soviet", [4, 6], 4, 6], ["initiative-axis", [1, 2], 6, 8]],
		"战役回执保留平局和重掷的骰值、顺序与计数")
	var session: RefCounted = LocalSession.resume(data, outcome.value.record).value
	var path := "user://campaign-initiative-test-%d.json" % OS.get_process_id()
	var fingerprint := str(data.fingerprint)
	var written: Dictionary = session.save_to(path, fingerprint)
	expect.call(written.ok, "战役先手胜者待选窗口可存档")
	if not written.ok:
		return
	var saved := NativeStore.read(path)
	DirAccess.remove_absolute(path)
	var restored := NativeStore.restore(saved.get("value"), fingerprint, data)
	expect.call(restored.ok, restored.get("errorMessage", "战役先手续档可读"))
	if not restored.ok:
		return
	var restored_state: Dictionary = restored.value.state
	expect.call(restored_state.initiativePending == state.initiativePending and restored_state.rng == state.rng,
		"战役续档保留待决胜者、分数和骰序")
	var decision := Campaign.submit(restored.value, "soviet", {"id": "initiative-election",
		"expectedRevision": restored.value.revision,
		"action": {"type": "elect-campaign-initiative", "choice": "second"}}, data)
	expect.call(decision.ok and decision.value.record.state.cursor ==
		{"phase": "aircraft-refit", "first": "axis", "phasing": "axis"}, "续档后胜者仍可选后手")


static func _check_victory(expect: Callable) -> void:
	expect.call(CampaignVictory.result_for(12) == "soviet", "5.0：VP 12 苏军胜")
	expect.call(CampaignVictory.result_for(6) == "axis", "5.0：VP 6 轴心胜")
	expect.call(CampaignVictory.result_for(7) == "draw", "5.0：VP 7–11 平局")
	expect.call(CampaignVictory.sudden_death(16) == "soviet", "5.0b：VP 16 苏军立即胜")
	expect.call(CampaignVictory.sudden_death(-2) == "axis", "5.0b：VP −2 轴心立即胜")
	expect.call(CampaignVictory.sudden_death(15) == "", "5.0b：VP 15 不触发突然死亡")


static func _check_endgame(expect: Callable) -> void:
	var last := _cleanup_state(63, 12)
	var ended := CampaignCombat.apply(last, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(ended.ok and str(ended.value.cursor.phase) == "ended" \
		and str(ended.value.victory.reason) == "turn-63" \
		and str(ended.value.victory.winner) == "soviet",
		"5.0：第 63 回合结束按 VP 判苏军胜")
	var axis := _cleanup_state(63, 6)
	var axis_end := CampaignCombat.apply(axis, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(axis_end.ok and str(axis_end.value.victory.winner) == "axis",
		"5.0：VP 6 轴心胜")
	var draw := _cleanup_state(63, 9)
	var draw_end := CampaignCombat.apply(draw, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(draw_end.ok and str(draw_end.value.victory.winner) == "draw",
		"5.0：7–11 为平局")
	var sudden := _cleanup_state(20, 16)
	var sudden_end := CampaignCombat.apply(sudden, "axis", {"type": "complete-campaign-cleanup"}, {})
	expect.call(sudden_end.ok and str(sudden_end.value.cursor.phase) == "ended" \
		and str(sudden_end.value.victory.reason) == "sudden-death",
		"5.0b：任意时点 VP 达 16 结束")
	var first := _cleanup_state(63, 12)
	first.cursor = {"first": "soviet", "phasing": "soviet", "phase": "cleanup"}
	var midway := CampaignCombat.apply(first, "soviet", {"type": "complete-campaign-cleanup"}, {})
	expect.call(midway.ok and str(midway.value.cursor.phase) == "aircraft-refit",
		"第一玩家清理后仍要交给第二玩家，不能提前终局")
	# 4 月三连 Mud：找出能让地骰落在 Mud（3–6）的种子。
	var seed := 1.0
	for index in range(1, 200):
		var probe := Rng.roll_die(Rng.create_rng_state(float(index)))
		if int(probe.value.value) >= 3:
			seed = float(index)
			break
	var april := {"kind": "campaign", "turn": 58, "totalTurns": 63, "vp": 12,
		"when": {"date": "1944-04-08"},
		"opening": {"first": "soviet", "units": {}, "pieces": [], "dumps": {},
			"weather": {"ground": "dry", "flight": "normal"}},
		"cursor": {"phase": "pre-turn", "segment": "weather", "first": "soviet"},
		"rng": Rng.create_rng_state(seed), "preTurnRolls": [],
		"weatherHistory": {"freezeRun": 0, "thawRun": 0, "aprilMudRun": 2,
			"ice": false, "iceNextTurn": false}}
	var mud := Campaign.apply(april, "soviet", {"type": "determine-campaign-weather"}, {})
	expect.call(mud.ok and str(mud.value.cursor.phase) == "ended" \
		and str(mud.value.victory.reason) == "april-mud" \
		and str(mud.value.victory.winner) == "soviet",
		"1.8：4 月第三个连续 Mud 立即终局并按 5.0 判胜")


## Scenario Book p.53（Korsun）：自 1 Feb 回合（第 3 回合）起，每有一支贴着第聂伯河的德国战斗
## **步数**，苏军 -1 VP，上限 4 VP，Thaw 回合不计、可每回合重复。原文只给"step"，故按 4.6 的步数
## 判定：½/¼ RE 的营连算 1 步，不按 RE 小数缩放。
static func _check_dnepr_penalty(expect: Callable) -> void:
	var loaded := ScorpionData.read_for("works/third-winter/data/packs/08-opening-data.json", "08-korsun-pocket")
	expect.call(loaded.ok, "08 第聂伯河罚分用例可读数据包")
	if not loaded.ok:
		return
	var data: Dictionary = loaded.value
	var reach: Dictionary = DnieperRiver.hexes(data)
	expect.call(reach.has("s15.17") and reach.has("s16.15") and reach.has("s21.11") and not reach.has("s1.01"),
		"08 第聂伯河范围取自大河连通段（s15.17 起），不含 other major 段")
	var state := {"units": {
		"d": {"side": "axis", "combat": true, "hex": "s16.15", "printedRe": 4, "stepsLost": 1},
		"b": {"side": "axis", "combat": true, "hex": "s17.14", "printedRe": 0.5, "stepsLost": 0},
		"c": {"side": "axis", "combat": true, "hex": "s17.15", "printedRe": 0.25, "stepsLost": 0},
		"x": {"side": "axis", "combat": true, "hex": "s1.01", "printedRe": 3, "stepsLost": 0},
		"t": {"side": "axis", "combat": false, "hex": "s16.16", "printedRe": 0, "stepsLost": 0},
		"s": {"side": "soviet", "combat": true, "hex": "s18.13", "printedRe": 5, "stepsLost": 0},
	}}
	expect.call(Round._axis_dnepr_steps(state, data) == 5,
		"08 第聂伯河罚分按德国战斗步数计：4 RE 损 1 步=3、½ 营=1、¼ 连=1，运输/苏军/离河不计")
	var freeze := {"ground": "freeze", "flight": "normal", "thawSeen": false, "endGame": false}
	var thaw := {"ground": "thaw", "flight": "none", "thawSeen": true, "endGame": false}
	expect.call(int(Round._open_turn(3, freeze, 10, "closed", 6, "").vp) == 6,
		"08 第 3 回合（1 Feb）起扣 VP，单回合上限 4")
	expect.call(int(Round._open_turn(3, thaw, 10, "closed", 6, "").vp) == 10,
		"08 Thaw 回合不扣第聂伯河 VP")
	expect.call(int(Round._open_turn(2, freeze, 10, "closed", 6, "").vp) == 10,
		"08 第 2 回合（29 Jan）尚未开始罚分")


static func _initiative_state(turn: int) -> Dictionary:
	return {"kind": "campaign", "turn": turn, "totalTurns": 63, "vp": 0,
		"opening": {"first": "soviet", "units": {}, "pieces": []},
		"cursor": {"phase": "pre-turn", "segment": "initiative", "first": "soviet"},
		"rng": Rng.create_rng_state(17.0), "preTurnRolls": [],
		"weather": {"ground": "dry", "flight": "normal"}}


static func _cleanup_state(turn: int, vp: int) -> Dictionary:
	return {"kind": "campaign", "turn": turn, "totalTurns": 63, "vp": vp,
		"when": {"date": "1944-04-26"},
		"opening": {"first": "soviet", "units": {}, "pieces": [], "hexControl": {}},
		"cursor": {"first": "soviet", "phasing": "axis", "phase": "cleanup"},
		"weather": {"ground": "dry", "flight": "normal"}, "rng": {}}
