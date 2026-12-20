extends RefCounted

## OCS v4.3 §12.11a 通规动作规划器：销毁补给站（全部 SP 或其中一部分）。
## 只读 context.state，不改任何状态；返回摘要 + patch。
## 规则要点：只能在本方移动/反应/进击阶段的移动环节；每个阶段每个补给站只能尝试一次；
## 掷 1 骰查表（25/50/75/100%），损失以 T 取整到最接近值；运输点数不会以此方式被摧毁。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Support := preload("res://scripts/rules/series/actions/action_support.gd")

## §12.1a：1 SP = 4 T。
const SP_TO_T := 4
## §12.11a 销毁补给站表（1d6）。
const BLOW_PCT := {1: 25, 2: 50, 3: 50, 4: 75, 5: 75, 6: 100}
## §12.11a：可尝试销毁的移动环节（移动 / 反应 / 进击）。
const SEGMENTS := [Phase.MOVEMENT, Phase.REACTION, Phase.EXPLOITATION]


static func _code(context: Dictionary, key: String) -> String:
	return "%s:%s" % [str(context.get("errorNamespace", "series")), key]


static func _fail(context: Dictionary, key: String, message: String) -> Dictionary:
	return {"ok": false, "code": _code(context, key), "message": message}


static func _actor(context: Dictionary) -> String:
	var value: Variant = context.get("actor", "")
	if value is String and str(value) != "":
		return str(value)
	var state := Support.state_of(context)
	return Phase.conducted_by(str(state.get("phase", "")), str(state.get("phasing", "")))


static func _attempted_this_phase(state: Dictionary, dump_id: String, turn: int, phase: String,
		actor: String) -> bool:
	var raw_attempts: Variant = state.get("dumpBlowAttempts", {})
	if not raw_attempts is Dictionary:
		return false
	var raw_row: Variant = (raw_attempts as Dictionary).get(dump_id, {})
	if not raw_row is Dictionary:
		return false
	var row: Dictionary = raw_row
	return int(row.get("turn", -1)) == turn and str(row.get("phase", "")) == phase \
		and str(row.get("actor", "")) == actor and int(row.get("count", 0)) >= 1


## §12.11a 百分表：1→25，2–3→50，4–5→75，6→100。
static func _percent_for_die(die: int) -> int:
	return int(BLOW_PCT.get(die, 0))


static func _evaluate(context: Dictionary, dump_id: String, requested_tokens: int) -> Dictionary:
	var state := Support.state_of(context)
	var actor := _actor(context)
	if actor == "":
		return _fail(context, "dump-blow-phase", "当前没有行动方")
	if bool(context.get("setupOpen", false)):
		return _fail(context, "dump-blow-phase", "初设阶段不能销毁补给站")
	if str(state.get("outcome", "")) != "":
		return _fail(context, "dump-blow-phase", "对局已结束")
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		return _fail(context, "dump-blow-pending", "先完成当前结算")
	var phase := str(state.get("phase", ""))
	if not SEGMENTS.has(phase):
		return _fail(context, "dump-blow-phase", "只能在本方移动、反应或进击阶段销毁补给站")
	var raw_dumps: Variant = state.get("dumps", {})
	if not raw_dumps is Dictionary:
		return _fail(context, "dump-blow-missing", "找不到补给站")
	var raw_dump: Variant = (raw_dumps as Dictionary).get(dump_id, {})
	if not raw_dump is Dictionary or (raw_dump as Dictionary).is_empty():
		return _fail(context, "dump-blow-missing", "找不到补给站")
	var dump: Dictionary = raw_dump
	if str(dump.get("side", "")) != actor:
		return _fail(context, "dump-blow-owner", "只能销毁己方补给站")
	var location := str(dump.get("location", "hex"))
	if location != "" and location != "hex" and location != "on-map":
		return _fail(context, "dump-blow-location", "只能销毁地图上的补给站")
	var hex := str(dump.get("hex", ""))
	if hex == "":
		return _fail(context, "dump-blow-location", "补给站不在地图格上")
	var turn := int(state.get("turn", 0))
	if _attempted_this_phase(state, dump_id, turn, phase, actor):
		return _fail(context, "dump-blow-attempted", "本阶段已对该补给站尝试过销毁")
	var tokens := int(dump.get("tokens", 0))
	var sp_t := floori(float(tokens) / float(SP_TO_T)) * SP_TO_T
	if sp_t <= 0:
		return _fail(context, "dump-blow-no-sp", "该补给站没有可销毁的 SP（运输点数不能以此方式摧毁）")
	var target := sp_t if requested_tokens < 0 else mini(requested_tokens, sp_t)
	if target <= 0:
		return _fail(context, "dump-blow-no-sp", "销毁量必须大于 0 T")
	return {"ok": true, "dumpId": dump_id, "hex": hex, "dump": dump, "actor": actor,
		"phase": phase, "turn": turn, "tokens": tokens, "spT": sp_t, "requestedT": target}


## 当前可尝试销毁的己方补给站（不含本阶段已尝试、非己方、无整 SP 或非移动环节）。
## 返回按 id 排序的只读条目：{id, hex, tokens, sp, t, spT}。
static func options(context: Dictionary, side := "") -> Array:
	var state := Support.state_of(context)
	var actor := side if side != "" else _actor(context)
	var out: Array = []
	if actor == "" or bool(context.get("setupOpen", false)) or str(state.get("outcome", "")) != "":
		return out
	var pending: Variant = state.get("pending", {})
	if pending is Dictionary and not (pending as Dictionary).is_empty():
		return out
	if not SEGMENTS.has(str(state.get("phase", ""))):
		return out
	var raw_dumps: Variant = state.get("dumps", {})
	if not raw_dumps is Dictionary:
		return out
	var local := context.duplicate()
	local["actor"] = actor
	var ids: Array = (raw_dumps as Dictionary).keys()
	ids.sort()
	for raw_id: Variant in ids:
		var dump_id := str(raw_id)
		var evaluated := _evaluate(local, dump_id, -1)
		if not bool(evaluated.get("ok", false)):
			continue
		var tokens := int(evaluated.tokens)
		out.append({"id": dump_id, "hex": str(evaluated.hex), "tokens": tokens,
			"sp": floori(float(tokens) / float(SP_TO_T)), "t": tokens % SP_TO_T,
			"spT": int(evaluated.spT)})
	return out


## 12.11a：执行一次销毁尝试。requested_tokens < 0 表示销毁该站全部 SP；
## fixed_die 为 0 时从 state.rng 现掷 1d6，否则使用给定骰面（便于复算与测试）。
static func plan_blow(context: Dictionary, dump_id: String, requested_tokens := -1,
		fixed_die := 0) -> Dictionary:
	var evaluated := _evaluate(context, dump_id, requested_tokens)
	if not bool(evaluated.get("ok", false)):
		return Result.failure(str(evaluated.get("code", _code(context, "dump-blow-refused"))),
			str(evaluated.get("message", "当前无法销毁补给站")))
	var state := Support.state_of(context)
	var die := fixed_die
	var new_rng: Variant = null
	if die == 0:
		var rolled := Rng.roll_die(state.get("rng", {}))
		if not rolled.ok:
			return rolled
		die = int(rolled.value.value)
		new_rng = rolled.value.rng
	elif die < 1 or die > 6:
		return Result.failure(_code(context, "dump-blow-die"), "骰面必须在 1–6 之间")
	var percent := _percent_for_die(die)
	var requested := int(evaluated.requestedT)
	var before := int(evaluated.tokens)
	var destroyed := clampi(roundi(float(requested) * float(percent) / 100.0), 0, before)
	var after := before - destroyed
	var dump: Dictionary = (evaluated.dump as Dictionary).duplicate(true)
	dump["tokens"] = after
	var patch := Support.base_patch()
	(patch.dumpUpserts as Dictionary)[dump_id] = dump
	var attempts: Dictionary = {}
	var raw_attempts: Variant = state.get("dumpBlowAttempts", {})
	if raw_attempts is Dictionary:
		attempts = (raw_attempts as Dictionary).duplicate(true)
	attempts[dump_id] = {"turn": int(evaluated.turn), "phase": str(evaluated.phase),
		"actor": str(evaluated.actor), "count": 1}
	(patch.stateSets as Dictionary)["dumpBlowAttempts"] = attempts
	if new_rng != null:
		(patch.stateSets as Dictionary)["rng"] = new_rng
	var after_sp := floori(float(after) / float(SP_TO_T))
	var after_t := after % SP_TO_T
	(patch.logs as Array).append("%s 销毁补给站：1d6=%d → %d%%，销毁 %dT（余 %d SP + %d T）" % [
		str(evaluated.hex), die, percent, destroyed, after_sp, after_t])
	return Result.success({"dumpId": dump_id, "hex": str(evaluated.hex), "die": die,
		"percent": percent, "requestedT": requested, "destroyedT": destroyed,
		"tokensBefore": before, "tokensAfter": after, "spAfter": after_sp, "tAfter": after_t,
		"patch": patch})