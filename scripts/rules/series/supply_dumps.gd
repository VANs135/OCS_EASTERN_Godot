extends RefCounted

## 通规实现：本文件是 OCS 通规判定本体，作品差异走作品层包装或 ruleset 选项。

## 条款：§12.1a–§12.1d、§12.2a–§12.2b（补给站与接力运输）。TS oracle: src/match/scorpion-dumps.ts.、§3.3a（补给点数为非战斗条目）
## A phase stamp restricts reloading, while all of the dump remains available for expenditure.
const SeriesTransport := preload("res://scripts/rules/series/supply_transport.gd")
const Board := preload("res://scripts/rules/series/contracts/board.gd")


static func same_phase(cursor: Dictionary, stamp: Dictionary) -> bool:
	return SeriesTransport.same_phase(cursor, stamp)


static func unloaded_tokens(state: Dictionary, id: String, dump: Dictionary) -> int:
	var stamp: Variant = dump.get("unloaded")
	if stamp is Dictionary:
		return SeriesTransport.restricted_tokens(int(dump.get("tokens", 0)), stamp, Board.cursor_of(state))
	if dump.get("location") != "on-map":
		return 0
	# TS legacy saves can carry deliveries only in the air mission history.
	var delivered := 0
	for report: Dictionary in Board.air_history(state):
		if not same_phase(Board.cursor_of(state), report):
			continue
		var target: Dictionary = report.get("target", {})
		var airlift: Dictionary = report.airlift if report.get("airlift") is Dictionary else {}
		if target.get("kind") == "hex" and id == "%s:hex:%s" % [report.get("side"), target.get("hex")] \
				and airlift.get("source") == null:
			delivered += int(airlift.get("unloading", {}).get("delivered", 0))
	return mini(int(dump.get("tokens", 0)), delivered)


static func credit(state: Dictionary, side: String, hex: String, tokens: int) -> Dictionary:
	var dumps: Dictionary = state.get("dumps", {}).duplicate(true)
	var id := "%s:hex:%s" % [side, hex]
	var prior: Dictionary = dumps.get(id, {})
	var restricted := unloaded_tokens(state, id, prior) + tokens
	var stamp: Dictionary = Board.stamp_of(Board.cursor_of(state))
	dumps[id] = {"side": side, "location": "on-map", "tokens": int(prior.get("tokens", 0)) + tokens,
		"unloaded": {"turn": stamp.turn, "phasing": stamp.phasing, "phase": stamp.phase, "tokens": restricted}}
	return dumps


## OCS v4.3 §12.2b: expenditure consumes newly unloaded stock first.
static func spend(state: Dictionary, id: String, dump: Dictionary, tokens: int) -> Dictionary:
	var next: Dictionary = dump.duplicate(true)
	next.tokens = int(dump.get("tokens", 0)) - tokens
	var cursor := Board.cursor_of(state)
	var restricted := unloaded_tokens(state, id, dump)
	if restricted > 0:
		next.unloaded = {"turn": cursor.turn, "phasing": cursor.phasing,
			"phase": cursor.phase, "tokens": SeriesTransport.spend_restricted(restricted, tokens)}
	return next
