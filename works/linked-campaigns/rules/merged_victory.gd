extends RefCounted

## L3（联动层）：正式合并初设的终局结算与第三冬 5.0/5.0b 突然死亡。
## TFB §4.1「两作分别结算胜负」与 Crimea v1.1 §4.1「胜负沿用第三冬并加塞港两格 +2 VP」
## 都要求按作品分别出结论，所以 `outcome` 按 `components` 分栏。
## 已接第三冬 5.0a 台账与 5.0b 突然死亡（复用 `rules/january_victory.gd` 与
## `rules/sword_of_damocles.gd`），TFB 5.0 战役计分（`rules/merged_tfb_victory.gd` 在合并盘面上
## 折算城控并按 §5.0 加总定档；11 城表仍只有 `works/tfb/data/rules.json` 一份，由会话层随 `prepare`
## 注入 `tfbScoring` 转交——作品之间不互相 preload，见 check-scenarios R8），
## 以及 CRM 05「铁十字」独立胜负（`rules/merged_crimea_victory.gd`：#218 起接控制档，
## #224 起「追溯补给」档接到 §12.6 网（终局由 `crimea_trace` 装一次网、结果以纯数据回传），
## 未注入时如实标 `pending-trace`，不冒充已结算）。

const JanuaryVictory := preload("res://works/linked-campaigns/rules/january_victory.gd")
const SwordOfDamocles := preload("res://works/linked-campaigns/rules/sword_of_damocles.gd")
const MergedTFBVictory := preload("res://works/linked-campaigns/rules/merged_tfb_victory.gd")
const MergedCrimeaVictory := preload("res://works/linked-campaigns/rules/merged_crimea_victory.gd")
const MergedUnitView := preload("res://works/linked-campaigns/rules/merged_unit_view.gd")
## #224：CRM 05 ②档的追溯网由 runtime 侧一次装好（与燃料判据同一张网），本层只消费纯数据。
const MergedFuel := preload("res://works/linked-campaigns/runtime/merged_fuel.gd")


## 合并初设的 `objectives.thirdWinter` → `january_victory` 认的扁平形状（`vp.start` / `vpSources`）。
static func ttw_objectives(objectives: Dictionary) -> Dictionary:
	var raw: Variant = objectives.get("thirdWinter", null)
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return {}
	var row: Dictionary = raw
	var terminal: Variant = row.get("terminal", {})
	var terminal_row: Dictionary = terminal if terminal is Dictionary else {}
	var bands_v: Variant = row.get("bands", [])
	var sources_v: Variant = row.get("sources", [])
	return {"vp": {"start": int(row.get("start", 0))},
		"vpSources": (sources_v as Array).duplicate(true) if sources_v is Array else [],
		"terminal": {"turn": int(terminal_row.get("turn", 0)),
			"bands": (bands_v as Array).duplicate(true) if bands_v is Array else [],
			"autoVictory": terminal_row.get("autoVictory", null)}}


## 装配期：注入第三冬 5.0a 台账。缺 `ttwScoring` 时不写账本，终局如实留在 `pending-scoring`。
static func setup(game: Dictionary) -> void:
	var scoring: Variant = game.get("ttwScoring", {})
	if not scoring is Dictionary or (scoring as Dictionary).is_empty():
		return
	var objectives: Variant = game.get("objectives", {})
	if not objectives is Dictionary:
		return
	var flat := ttw_objectives(objectives)
	if flat.is_empty():
		return
	game["ttwObjectives"] = flat
	var ledger := JanuaryVictory.initial(flat, scoring)
	game["vpLedger"] = ledger
	var start_vp := int(ledger.get("score", 0))
	game["victoryInputs"] = {"thirdWinterVp": start_vp, "sevastopolHexes": 0}
	game["victory"] = {"vp": start_vp, "sevastopolVP": 0, "winner": "", "reason": "pending"}


## 苏军清整阶段末的 5.0a 时点条件（波尔塔瓦等点名格、第聂伯河线段、尼科波尔、地图边缘军级 RE）。
## 按日期与 once key 幂等，重复调用不多记。
static func settle_cleanup(game: Dictionary) -> Dictionary:
	if not game.get("ttwObjectives") is Dictionary or bool(game.get("over", false)):
		return {"settled": false}
	JanuaryVictory.settle_cleanup(game)
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	return {"settled": true, "score": int(ledger.get("score", 0))}


static func crimea_bonus(game: Dictionary) -> Dictionary:
	var objectives: Variant = game.get("objectives", {})
	if not objectives is Dictionary:
		return {}
	var bonus: Variant = (objectives as Dictionary).get("crimeaBonus", {})
	return bonus if bonus is Dictionary else {}


## CRM 05 塞港两城格（世界格）：与到达闸门同一派生口径（`rules/merged_crimea_victory.gd`，
## 按盘面 `city_name=Sevastopol`，缺该地名时才回退 `crimeaBonus` 印刷格投影）。
static func sevastopol_world(game: Dictionary) -> Array:
	return MergedCrimeaVictory.sevastopol_world(game)


## 第三冬 5.0 / 5.0b 突然死亡（VP ≥16 苏军、≤−2 轴心；阈值可由 `terminal.autoVictory` 覆盖，
## 缺省值留在 `rules/sword_of_damocles.gd`）。与 06 层同口径：只看当时分数，
## 终局城市分与塞港 +2 不参与中途判定。
static func sudden_verdict(game: Dictionary) -> Dictionary:
	var ledger_v: Variant = game.get("vpLedger", {})
	if not ledger_v is Dictionary or (ledger_v as Dictionary).is_empty():
		return {}
	var inputs: Dictionary = game.get("victoryInputs", {}) if game.get("victoryInputs") is Dictionary else {}
	if bool(inputs.get("manual", false)):
		return {}
	var flat: Dictionary = game.get("ttwObjectives", {}) if game.get("ttwObjectives") is Dictionary else {}
	var terminal: Dictionary = flat.get("terminal", {}) if flat.get("terminal") is Dictionary else {}
	return SwordOfDamocles.victory_outcome(int((ledger_v as Dictionary).get("score", 0)), 0,
		terminal, int(game.get("turn", 1)), true)


## 判定并落账：命中时写 `thirdWinterAuto`、`victory` 与 `outcome`，由调用方置 `over`。
## 返回空字典表示未触发；重复调用返回已落账的判定，不重复改写。
static func screen_sudden(game: Dictionary, trace: Dictionary = {}) -> Dictionary:
	var stamped: Variant = game.get("thirdWinterAuto", null)
	if stamped is Dictionary and not (stamped as Dictionary).is_empty():
		return stamped
	if bool(game.get("over", false)):
		return {}
	var verdict := sudden_verdict(game)
	if str(verdict.get("winner", "")) == "":
		return {}
	game["thirdWinterAuto"] = verdict
	game["victory"] = _ttw_component(game)
	# 中途突然死亡同样是终局：调用方随即置 `over`，之后一律 `link:campaign-over`，
	# 不会再进 `settle_end`。这条出口若沿用未注入的 trace，②档就会停在中局口径（`not-wired`），
	# 与 `settle_end` 出口给出两套结论——所以命中时在这里补装一次网（未命中上面已早退，不建网）。
	if trace.is_empty():
		trace = crimea_trace(game)
	game["outcome"] = outcome(game, trace)
	return verdict


## 终局收口：第三冬 5.0a 台账结算（含 CRM 追加的塞港 +2），返回按作品分栏的结果。
## 必须在置 `over` 之前调用（台账自身对终局有闸门）。终局先按当时分数判突然死亡，
## 命中则不再结算城市分（与第三冬 `complete-campaign-cleanup` 同序）。
static func settle_end(game: Dictionary) -> Dictionary:
	# §12.6 网只装一次：②档的追溯补给与燃料判据共用同一张网，终局前装配、结果以纯数据往下传。
	var trace := crimea_trace(game)
	if game.get("thirdWinterAuto") is Dictionary:
		var stamped := outcome(game, trace)
		game["outcome"] = stamped
		return stamped
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	if ledger.is_empty() or bool(ledger.get("endSettled", false)):
		var existing := outcome(game, trace)
		game["outcome"] = existing
		return existing
	if not screen_sudden(game, trace).is_empty():
		return game.get("outcome", {}) if game.get("outcome") is Dictionary else outcome(game, trace)
	var sevastopol: Array = [] if crimea_bonus(game).is_empty() else sevastopol_world(game)
	JanuaryVictory.settle_end(game, sevastopol)
	var settled := outcome(game, trace)
	game["outcome"] = settled
	return settled


## CRM 05 ②档的追溯补给（§12.6）：按终局盘面装一次网，把「塞港 10 格内 Attack-Capable 苏军单位
## 各自有无追溯补给」算成纯数据（见 `merged_crimea_victory.gd::evaluate_trace`）。
## 缺 CRM 05 表或锚点投影不出来时返回空字典（组件如实标 `not-wired`）。
static func crimea_trace(game: Dictionary) -> Dictionary:
	var objectives_v: Variant = game.get("objectives", {})
	if not objectives_v is Dictionary or not (objectives_v as Dictionary).has("crimeaStandalone"):
		return {}
	var units := MergedUnitView.units_of(game)
	var env := MergedFuel.environment(game, {"units": units}, "soviet")
	var net: Variant = env.get("network", null)
	return MergedCrimeaVictory.evaluate_trace(game, net, units)


static func outcome(game: Dictionary, trace: Dictionary = {}) -> Dictionary:
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	var components := {}
	var ledger_v: Variant = game.get("vpLedger", {})
	if ledger_v is Dictionary and not (ledger_v as Dictionary).is_empty():
		components["thirdWinter"] = _ttw_component(game)
	else:
		components["thirdWinter"] = {"status": "not-wired",
			"note": "缺第三冬 5.0a 计分配置（ttwScoring）"}
	var tfb: Variant = objectives.get("tfb", null)
	if tfb is Dictionary and not (tfb as Dictionary).is_empty():
		components["tfb"] = MergedTFBVictory.component(game)
	var crimea: Variant = objectives.get("crimeaStandalone", null)
	if crimea is Dictionary and not (crimea as Dictionary).is_empty():
		components["crimea"] = MergedCrimeaVictory.component(game, trace)
	var ttw_status := str((components.get("thirdWinter", {}) as Dictionary).get("status", ""))
	return {"status": "scored" if ttw_status == "scored" else "pending-scoring",
		"turn": int(game.get("turn", 1)), "date": str(game.get("date", "")),
		"result": str(objectives.get("result", "")), "components": components}


## 第三冬 5.0a 净分（含塞港 +2）按初设自带 band 定档；已触发突然死亡时直接出 `reason="auto"`。
static func _ttw_component(game: Dictionary) -> Dictionary:
	var auto_v: Variant = game.get("thirdWinterAuto", null)
	if auto_v is Dictionary and str((auto_v as Dictionary).get("winner", "")) != "":
		var auto: Dictionary = auto_v
		return {"status": "scored", "vp": int(auto.get("vp", 0)), "baseVp": int(auto.get("vp", 0)),
			"sevastopolVP": int(auto.get("sevastopolVP", 0)), "sevastopolHexes": 0,
			"winner": str(auto.get("winner", "")), "level": auto.get("level", null),
			"label": str(auto.get("label", "")), "reason": "auto", "early": true}
	var objectives: Dictionary = game.get("objectives", {}) if game.get("objectives") is Dictionary else {}
	var ledger: Dictionary = game.get("vpLedger", {}) if game.get("vpLedger") is Dictionary else {}
	var ttw: Variant = objectives.get("thirdWinter", {})
	var row: Dictionary = ttw if ttw is Dictionary else {}
	var base := int(ledger.get("score", 0))
	var bonus := int(ledger.get("sevastopolVP", 0))
	var vp := base + bonus
	var out := {"status": "scored", "vp": vp, "baseVp": base, "sevastopolVP": bonus,
		"sevastopolHexes": int(ledger.get("sevastopolHexes", 0)),
		"winner": "", "level": null, "label": "", "reason": "final"}
	var bands_v: Variant = row.get("bands", [])
	if bands_v is Array:
		for raw: Variant in bands_v:
			if not raw is Dictionary:
				continue
			var net: Variant = (raw as Dictionary).get("net", [])
			if not net is Array or (net as Array).size() < 2:
				continue
			if vp >= int(net[0]) and vp <= int(net[1]):
				out["winner"] = str((raw as Dictionary).get("winner", ""))
				out["level"] = (raw as Dictionary).get("level", null)
				out["label"] = str((raw as Dictionary).get("label", ""))
				return out
	out["reason"] = "unbanded"
	return out
