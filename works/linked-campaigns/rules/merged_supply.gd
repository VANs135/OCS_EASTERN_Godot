extends RefCounted

## L3（联动层）：正式合并初设的补给站台账（§12.1a–§12.1c）。
##
## 本文件只做一层数据装配：把合并盘面的 `Supply Point` 标记落成 `game.dumps`，
## 供通规 `supply_dumps.gd`（取用/消耗）、`supply_network.gd`（拖取距离）、
## `actions/fuel_actions.gd`（付款来源枚举）直接消费。规则判据一律不在这里复制。
##
## 印面口径（与作品层 `works/crimea/runtime/match.gd::_put_fixed_dump` 同一口径）：
##   `Supply Point N` 的 N 是 **SP 数**，落成 `tokens = N × 4`（12.1a：1 SP = 4T）；
##   同格多枚累计；无 `count` 的行（12.1c 的字母通用 dump，点数记在纸上）不落账——
##   合并快照拿不到纸面点数，宁可缺账也不猜值，缺账格由上层按「本格无补给站」处理；
##   空格号（unplaced）与无 `side` 的行不入账。
##
## 尚未接线（本层不猜，交给后续批次）：
##   运输件/马车货舱（`cargo`）形式的移动 dump —— 合并快照的运输件货舱尚未装配；
##   图外盒（off-map box）dump —— 三快照的补给点都带印刷格号，暂无盒内 SP 行。

const SP_TOKENS := 4


static func is_supply_marker(piece: Dictionary) -> bool:
	var ref := str(piece.get("ref", ""))
	return ref == "Supply Point" or ref.begins_with("Supply Point ")


## 印面点数（SP）；缺 `count` 或无值一律 0（不落账）。
static func sp_of(piece: Dictionary) -> int:
	if not is_supply_marker(piece):
		return 0
	var amount: Variant = piece.get("count")
	if amount is int or amount is float:
		return maxi(0, int(amount))
	if amount is String and (amount as String).is_valid_int():
		return maxi(0, int(amount))
	return 0


## 12.1b：dump 的键与通规 `supply_dumps.gd::credit` 同形（`side:hex:<格号>`）。
static func dump_id(side: String, hex: String) -> String:
	return "%s:hex:%s" % [side, hex]


## 盘面标记行 → `dumps` 台账（只读装配，不改标记本身）。
static func dumps(markers: Array) -> Dictionary:
	var out := {}
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		var side := str(piece.get("side", ""))
		var hex := str(piece.get("hex", ""))
		var sp := sp_of(piece)
		if side == "" or hex == "" or sp <= 0:
			continue
		var id := dump_id(side, hex)
		var prior: Variant = out.get(id, null)
		var tokens := sp * SP_TOKENS
		if prior is Dictionary:
			tokens += int((prior as Dictionary).get("tokens", 0))
		out[id] = {"side": side, "hex": hex, "location": "on-map", "tokens": tokens}
	return out


## 台账里各方的 SP 合计（只读核对口径；`tokens / 4` 即 SP）。
static func sp_totals(dumps: Dictionary) -> Dictionary:
	var tokens := {}
	for raw_id: Variant in dumps:
		var row: Variant = dumps[raw_id]
		if not row is Dictionary:
			continue
		var side := str((row as Dictionary).get("side", ""))
		tokens[side] = int(tokens.get(side, 0)) + int((row as Dictionary).get("tokens", 0))
	var out := {}
	for raw_side: Variant in tokens:
		out[str(raw_side)] = int(round(float(tokens[raw_side]) / float(SP_TOKENS)))
	return out
