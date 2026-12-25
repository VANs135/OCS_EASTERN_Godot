extends RefCounted

## 01 专规 §3.6c：Odessa Holding Box（敖德萨存放盒）激活、撤运与清盒。
## 配置来自剧本 data.json 的 meta.odessa_evacuation；本层只做纯判定，不持有状态。
## 3.6c 原文：轴心国地面单位移动到 xx21 行以南的回合激活并可由图转运；撤运若未更早触发则自 1941-10-26 开始；
## 须用 Sea Cap 运至任意可用港或新罗西斯克盒；激活后 4 个苏军玩家回合内撤出，第 4 回合后余部入死亡堆；
## 开局在盒内的预备标志在海上作战群 HQ 移出盒的下个回合起可用；盒清空的下个回合控制权转交轴心国。


static func _block(scenario: Dictionary) -> Dictionary:
	var meta: Variant = scenario.get("meta", {})
	if not meta is Dictionary:
		return {}
	var block: Variant = (meta as Dictionary).get("odessa_evacuation", {})
	return block if block is Dictionary else {}


static func has_box(scenario: Dictionary) -> bool:
	return _block(scenario).has("box")


static func box_id(scenario: Dictionary) -> String:
	return str(_block(scenario).get("box", "odessa"))


static func trigger_row(scenario: Dictionary) -> int:
	return int(_block(scenario).get("row", 21))


static func start_turn(scenario: Dictionary) -> int:
	return int(_block(scenario).get("turn", 0))


static func start_date(scenario: Dictionary) -> String:
	return str(_block(scenario).get("date", ""))


static func withdraw_turns(scenario: Dictionary) -> int:
	return maxi(1, int(_block(scenario).get("withdraw_player_turns", 4)))


static func hq_ref(scenario: Dictionary) -> String:
	return str(_block(scenario).get("hq_ref", ""))


static func novorossiysk_box() -> String:
	return "novorossiysk"


## 3.6c：xx21 行以南＝地图印行号小于 21（印行号向南递减，0 行为图框外）。
static func south_of_row(print_row: int, row: int) -> bool:
	return print_row > 0 and print_row < row


## 激活当回合即苏军第 1 个玩家回合；第 N 个玩家回合结束时（新回合开始）清盒。
static func deadline_turn(activated_turn: int, withdraw: int) -> int:
	return activated_turn + maxi(1, withdraw) - 1


static func remaining_turns(turn: int, deadline: int) -> int:
	if deadline <= 0:
		return 0
	return maxi(0, deadline - turn + 1)


static func ledger(state: Dictionary) -> Dictionary:
	var info: Variant = state.get("odessaBox", null)
	return info if info is Dictionary else {}


static func is_active(info: Dictionary) -> bool:
	return bool(info.get("active", false))


static func is_purged(info: Dictionary) -> bool:
	return bool(info.get("purged", false))


static func control_side(info: Dictionary) -> String:
	return str(info.get("control", "soviet"))


static func reserve_available(info: Dictionary) -> bool:
	return bool(info.get("reserveAvailable", false))


## 盒内所有地面算子（初设 group="units" 与到达/替换件 group="arrival" 同属盒内）。
static func box_units(state: Dictionary, box: String) -> Array:
	var out: Array = []
	var offmap: Variant = state.get("offMap", {})
	if not offmap is Dictionary:
		return out
	var pieces: Variant = (offmap as Dictionary).get(box, [])
	if not pieces is Array:
		return out
	for raw: Variant in (pieces as Array):
		if raw is Dictionary:
			out.append(raw)
	return out


## 3.6c + OOA：盒内单位可运出＝撤运已激活未清盒，或该件带可运出标记（157 步兵师 1941-10-05 起，即使 3.6c 条件未满足）。
static func unit_evacuable(info: Dictionary, piece: Dictionary) -> bool:
	if piece.get("boxRelease", false) == true:
		return true
	return is_active(info) and not is_purged(info)