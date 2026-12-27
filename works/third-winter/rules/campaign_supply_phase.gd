extends RefCounted

## 剧本 01 常规增援补给段：TTW 1.7c 的 2d6 补给表、双方落点配额与精确净总量记账。
## 对照 src/match/campaign-supply-award.ts / campaign-supply-placement.ts /
## dnieper-reinforcement.ts 的 supplyTable 与 supplyPlacementPlan。
## 本模块只接补给段；补员/特殊补员与重建仍由后续模块处理。

const Result := preload("res://scripts/core/result.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Tables := preload("res://works/third-winter/rules/campaign_supply_tables.gd")
const Supply := preload("res://works/third-winter/rules/campaign_supply.gd")
const Reinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const EventModifiers := preload("res://works/third-winter/rules/campaign_event_modifiers.gd")
const WorkRules := preload("res://works/third-winter/rules/work_rules.gd")
const ScenarioFlags := preload("res://works/third-winter/rules/campaign_scenario_flags.gd")
const RumaniaAirBox := preload("res://works/third-winter/rules/rumania_air_box.gd")
const CampaignOffmapAir := preload("res://works/third-winter/rules/campaign_offmap_air.gd")

const TOKENS_PER_SP := 4
const RUMANIA_AIR_BOX := "off-map-air:rumania"
const SOVIET_OFFMAP_AIR_BOX := "off-map-air:east"

const FORFEIT := "forfeit-campaign-supply"


static func apply(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var kind := str(action.get("type", ""))
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "reinforcement":
		return Result.failure("campaign_supply_not_due", "当前不是增援阶段")
	if str(cursor.get("phasing", "")) != actor:
		return Result.failure("campaign_supply_wrong_side", "只有当前行动方可以结算补给")
	var reinforcement: Dictionary = state.get("reinforcement", {})
	if str(reinforcement.get("stage", "")) != "ordinary":
		return Result.failure("campaign_supply_not_due", "当前不是常规增援")
	var window: Dictionary = reinforcement.get("window", {})
	if str(window.get("segment", "")) != "supply":
		return Result.failure("campaign_supply_wrong_segment", "当前不是补给段")
	if kind == "roll-campaign-supply":
		return _roll(state, actor, data)
	if kind == "place-campaign-supply":
		return _place(state, actor, action, data)
	if kind == FORFEIT:
		return _forfeit(state, actor, data)
	return Result.failure("campaign_action_unavailable", "这项补给操作尚未迁移")


## 1.7c：某个补给池在盘面上找不到任何合法落点（城市被占、铁路断、无可用 HQ），
## 这份配额无处可放，只能作废；作废后余下配额照常放，余下为 0 就直接进下一段。
static func _forfeit(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var current := plan(state, data, actor)
	var forfeited := []
	for pool: Dictionary in current:
		if (pool.get("sites", []) as Array).is_empty():
			forfeited.append({"pool": str(pool.pool), "tokens": int(pool.tokens)})
	if forfeited.is_empty():
		return Result.failure("campaign_supply_forfeit_none", "没有无处可放的补给配额")
	var next: Dictionary = state.duplicate(true)
	var award: Dictionary = next.reinforcement.window.supplyAward
	var dropped := 0
	var kinds := []
	for item: Dictionary in forfeited:
		dropped += int(item.tokens)
		kinds.append(str(item.pool))
	var pools := []
	for pool: Variant in (award.get("pools", []) as Array):
		if kinds.has(str((pool as Dictionary).get("kind", ""))):
			continue
		pools.append(pool)
	award["pools"] = pools
	award["tokensToPlace"] = int(award.get("tokensToPlace", 0)) - dropped
	var lost: Array = (award.get("forfeited", []) as Array).duplicate(true)
	lost.append_array(forfeited)
	award["forfeited"] = lost
	next.reinforcement.window.supplyAward = award
	if int(award.get("tokensToPlace", 0)) <= 0:
		next.reinforcement.window.segment = ScenarioFlags.after_supply_segment(data, actor)
	return Result.success(next)


static func _roll(state: Dictionary, actor: String, data: Dictionary) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	if window.get("supplyAward") != null:
		return Result.failure("campaign_supply_already_rolled", "本回合补给表已经掷过")
	var rule := Reinforcement.rules(data, actor)
	if rule.has("fixedSupplySp"):
		if int(state.get("turn", 1)) == 1:
			# 首回合补给已在初设中部署：没有可掷的表，直接进补员段。
			var skipped: Dictionary = state.duplicate(true)
			skipped.reinforcement.window.segment = ScenarioFlags.after_supply_segment(data, actor)
			skipped.reinforcement.window.supplyAward = {"fixed": true, "status": "first-turn"}
			return Result.success(skipped)
		var next := state.duplicate(true)
		var gross := int(rule.fixedSupplySp) * TOKENS_PER_SP
		var pools := [{"kind": "fixed-fronts", "tokens": gross}]
		if rule.has("supplySpPerHq"):
			var hq_tokens := 0
			for site: Dictionary in _fixed_hq_sites(state, actor, rule).values():
				hq_tokens += int(site.minTokens)
			pools = [{"kind": "fixed-hqs", "tokens": hq_tokens},
				{"kind": "fixed-edge", "tokens": gross - hq_tokens}]
		next.reinforcement.window.supplyAward = {"fixed": true, "status": "awaiting-placement",
			"pools": pools, "grossTokens": gross, "tokensToPlace": gross}
		_apply_supply_penalty(next, actor, data)
		_trim_overflow(next, data, actor)
		return Result.success(next)
	var date := str(state.get("when", {}).get("date", ""))
	var year := int(date.substr(0, 4)) if date.length() >= 4 else 0
	var draw := Rng.roll_dice(state.get("rng", {}), 2)
	if not draw.ok:
		return draw
	var faces: Dictionary = draw.value.value
	var pools := Tables.supply(actor, int(faces.total), year, lost_axis_cities(state, data))
	if pools.is_empty():
		return Result.failure("campaign_supply_table_missing", "当前年份/骰点没有对应补给表行")
	var divisor := int(rule.get("supplyDivisor", rule.get("ordinaryAwardDivisor", 1)))
	if divisor > 1:
		for pool: Dictionary in pools:
			pool.tokens = ceili(float(pool.tokens) / float(divisor * TOKENS_PER_SP)) * TOKENS_PER_SP
	var next: Dictionary = state.duplicate(true)
	var before := int(state.get("rng", {}).get("drawCount", 0))
	next.rng = draw.value.rng
	var rolls: Array = (window.get("rolls", []) as Array).duplicate(true)
	rolls.append({"check": "supply", "side": actor, "turn": int(state.get("turn", 1)),
		"phase": "reinforcement", "segment": "supply", "step": "roll-supply",
		"dice": faces, "before": before, "after": int(next.rng.drawCount)})
	next.reinforcement.window.rolls = rolls
	var gross := 0
	for pool: Dictionary in pools:
		gross += int(pool.tokens)
	var debt := int(state.get("withdrawalSupplyDebt", {}).get(actor, 0))
	var award := {"dice": faces, "pools": pools, "grossTokens": gross}
	if debt > gross:
		award["status"] = "deduction-pending"
		award["requiredTokens"] = debt
	else:
		award["status"] = "awaiting-placement"
		award["withheldTokens"] = debt
		award["tokensToPlace"] = gross - debt
		var debts: Dictionary = next.get("withdrawalSupplyDebt", {"axis": 0, "soviet": 0})
		debts[actor] = 0
		next["withdrawalSupplyDebt"] = debts
	next.reinforcement.window.supplyAward = award
	_apply_supply_penalty(next, actor, data)
	_trim_overflow(next, data, actor)
	return Result.success(next)


## TTW 1.9：事件造成的补给减少，从本回合授权总量里扣除。
static func _apply_supply_penalty(state: Dictionary, actor: String, data: Dictionary) -> void:
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary:
		return
	var penalty := EventModifiers.supply_penalty(state, actor, int(state.get("turn", 1)))
	if penalty <= 0:
		return
	var cut := penalty * TOKENS_PER_SP
	var pools: Array = (award as Dictionary).get("pools", [])
	for raw: Variant in pools:
		if cut <= 0:
			break
		var pool: Dictionary = raw
		var take := mini(cut, int(pool.get("tokens", 0)))
		pool["tokens"] = int(pool.get("tokens", 0)) - take
		cut -= take
	(award as Dictionary)["pools"] = pools
	var actual := penalty * TOKENS_PER_SP - cut
	(award as Dictionary)["grossTokens"] = maxi(0, int(award.get("grossTokens", 0)) - actual)
	(award as Dictionary)["tokensToPlace"] = maxi(0, int(award.get("tokensToPlace", 0)) - actual)
	(award as Dictionary)["supplyPenaltyTokens"] = actual


static func _place(state: Dictionary, actor: String, action: Dictionary, data: Dictionary) -> Dictionary:
	var window: Dictionary = state.get("reinforcement", {}).get("window", {})
	var award: Variant = window.get("supplyAward")
	if not award is Dictionary or str((award as Dictionary).get("status", "")) != "awaiting-placement":
		return Result.failure("campaign_supply_placement_unavailable", "补给尚未掷骰或已在等待裁定")
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var action_placements: Variant = action.get("placements")
	if not action_placements is Array or (action_placements as Array).is_empty():
		return Result.failure("campaign_supply_bad_placement", "必须给出补给落点清单")
	var plan := plan(state, data, actor)
	if plan.is_empty():
		return Result.failure("campaign_supply_plan_missing", "当前盘面没有可用补给落点")
	var spending := {}
	for raw: Variant in action_placements:
		if not raw is Dictionary:
			return Result.failure("campaign_supply_bad_placement", "补给落点格式不正确")
		var entry: Dictionary = raw
		var pool := str(entry.get("pool", ""))
		var hex := str(entry.get("hex", ""))
		var tokens := int(entry.get("tokens", 0))
		var pool_match := _plan_entry(plan, pool)
		if pool_match.is_empty():
			return Result.failure("campaign_supply_bad_placement", "补给池不属于本回合配额：%s" % pool)
		var quota := _quota(pool_match, hex)
		if quota.is_empty() or tokens <= 0:
			return Result.failure("campaign_supply_bad_placement", "非法补给落点：%s" % hex)
		if not spending.has(pool):
			spending[pool] = {}
		var used: Dictionary = spending[pool]
		var total := int(used.get(hex, 0)) + tokens
		if total > int(quota.maxTokens):
			return Result.failure("campaign_supply_site_quota", "补给落点超过该格配额：%s" % hex)
		used[hex] = total
	var refusal := _spending_refusal(plan, actor, spending, net)
	if not refusal.is_empty():
		return Result.failure(str(refusal.code), str(refusal.message))
	var next: Dictionary = state.duplicate(true)
	for pool: Dictionary in plan:
		var pool_kind := str(pool.pool)
		var used: Dictionary = spending.get(pool_kind, {})
		for hex: String in used:
			Supply.credit_dump(next, actor, hex, int(used[hex]))
	next.reinforcement.window.segment = ScenarioFlags.after_supply_segment(data, actor)
	return Result.success(next)


## 逐池校验落点记账；返回 {code, message}，空字典表示合法。
static func _spending_refusal(plan: Array, actor: String, spending: Dictionary, net: int) -> Dictionary:
	var placed_total := 0
	for pool: Dictionary in plan:
		var used: Dictionary = spending.get(str(pool.pool), {})
		var pool_total := 0
		for hex: String in used:
			pool_total += int(used[hex])
		placed_total += pool_total
		var tokens := int(pool.tokens)
		if bool(pool.get("flexible", false)):
			if pool_total > tokens:
				return {"code": "campaign_supply_pool_total", "message": "补给池落点超过授权总量：%s" % str(pool.pool)}
		elif pool_total != tokens:
			return {"code": "campaign_supply_pool_total", "message": "补给池必须恰好放置授权总量：%s" % str(pool.pool)}
		for site: Dictionary in pool.sites:
			var amount := int(used.get(str(site.hex), 0))
			if amount < int(site.minTokens):
				return {"code": "campaign_supply_site_minimum",
					"message": "补给落点低于强制配额：%s（至少 %dT）" % [str(site.hex), int(site.minTokens)]}
	if placed_total != net:
		return {"code": "campaign_supply_net_total", "message": "必须恰好放置净补给总量 %dT" % net}
	if actor == "axis":
		var refusal := _axis_city_refusal(plan, spending)
		if refusal != "":
			return {"code": "campaign_supply_city_split", "message": refusal}
		if (spending.get("fixed-edge", {}) as Dictionary).size() > 1:
			return {"code": "campaign_supply_edge_split", "message": "剩余补给须全部放在同一入场格"}
	return {}


## 把落点数组折成 pool → hex → T，供方案生成与校验复用。
static func _spending_of(placements: Array) -> Dictionary:
	var spending := {}
	for raw: Variant in placements:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var pool := str(row.get("pool", ""))
		var hex := str(row.get("hex", ""))
		var tokens := int(row.get("tokens", 0))
		if pool == "" or hex == "" or tokens <= 0:
			continue
		if not spending.has(pool):
			spending[pool] = {}
		spending[pool][hex] = int(spending[pool].get(hex, 0)) + tokens
	return spending


## 只读方案：池总量与逐格 min/max，UI 和放置校验共用。
static func plan(state: Dictionary, data: Dictionary, side: String) -> Array:
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary or str((award as Dictionary).get("status", "")) != "awaiting-placement":
		return []
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var pools: Array = (award as Dictionary).get("pools", [])
	var rule := Reinforcement.rules(data, side)
	var result := []
	for pool: Dictionary in pools:
		var kind := str(pool.get("kind", ""))
		var tokens := net if side == "soviet" else int(pool.get("tokens", 0))
		var sites := {}
		if kind == "axis-cities":
			_axis_city_sites(state, data, side, tokens, sites)
		elif kind == "axis-hq":
			_axis_hq_sites(state, data, side, tokens, sites)
		elif kind == "soviet-supply":
			_soviet_sites(state, data, side, tokens, sites)
		elif kind in ["fixed-hqs", "fixed-fronts"]:
			sites = _fixed_hq_sites(state, side, rule)
		elif kind == "fixed-edge":
			var occupied := _occupancy(state)
			for hex: String in rule.get("supplyEdges", []):
				if _free(occupied, side, hex):
					_add(sites, hex, side, 0, tokens, false, "")
		var list := _sorted_sites(sites)
		var capacity := 0
		for site: Dictionary in list:
			capacity += int(site.get("maxTokens", 0))
		result.append({"pool": kind, "tokens": tokens,
			"capacity": capacity,
			"flexible": side == "axis" and int((award as Dictionary).get("withheldTokens", 0)) > 0,
			"sites": list})
	return result


## 12.6：有合法落点的补给必须放完，盘面装不下的那部分当场丢失——
## 与 1.7c 的“无处可放就作废”同理，避免配额大于落点容量时卡在补给段。
static func _trim_overflow(next: Dictionary, data: Dictionary, side: String) -> void:
	var award: Dictionary = next.reinforcement.window.supplyAward
	if str(award.get("status", "")) != "awaiting-placement":
		return
	var kept := []
	var trimmed := []
	var dropped := 0
	for pool: Dictionary in plan(next, data, side):
		var kind := str(pool.get("pool", ""))
		var tokens := int(pool.get("tokens", 0))
		var capacity := int(pool.get("capacity", 0))
		if tokens > capacity:
			trimmed.append({"pool": kind, "tokens": tokens - capacity})
			dropped += tokens - capacity
			tokens = capacity
		kept.append({"kind": kind, "tokens": tokens})
	if dropped <= 0:
		return
	award["pools"] = kept
	award["tokensToPlace"] = int(award.get("tokensToPlace", 0)) - dropped
	var lost: Array = (award.get("forfeited", []) as Array).duplicate(true)
	lost.append_array(trimmed)
	award["forfeited"] = lost
	next.reinforcement.window.supplyAward = award
	if int(award.get("tokensToPlace", 0)) <= 0:
		next.reinforcement.window.segment = ScenarioFlags.after_supply_segment(data, side)


## 侧栏“作废无处可放的补给”用：本轮配额里没有任何合法落点的池总量。
static func forfeitable_tokens(state: Dictionary, data: Dictionary, side: String) -> int:
	var total := 0
	for pool: Dictionary in plan(state, data, side):
		if (pool.get("sites", []) as Array).is_empty():
			total += int(pool.tokens)
	return total


## 侧栏“按配额放置”使用的确定性方案：先满足强制最低额，再按池顺序填充。
## 不是唯一解；玩家后续可用 place-campaign-supply 提交其他合法分配。
static func default_placements(state: Dictionary, data: Dictionary, side: String) -> Array:
	var current := plan(state, data, side)
	if current.is_empty():
		return []
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary:
		return []
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var spending := {}
	for pool: Dictionary in current:
		var kind := str(pool.pool)
		spending[kind] = {}
		for site: Dictionary in pool.sites:
			var minimum := int(site.get("minTokens", 0))
			if minimum > 0:
				spending[kind][str(site.hex)] = minimum
	var used := 0
	for kind: String in spending:
		for hex: String in spending[kind]:
			used += int(spending[kind][hex])
	if used > net:
		return []
	if bool(award.get("fixed", false)):
		for pool: Dictionary in current:
			var required := 0
			for site: Dictionary in pool.sites:
				required += int(site.minTokens)
			if not _fill_pool(spending, pool, int(pool.tokens) - required):
				return []
	elif side == "axis":
		var city := _plan_entry(current, "axis-cities")
		var city_budget := mini(int(city.get("tokens", 0)), net)
		var city_names := _distinct_cities(city)
		if city_budget > 0:
			if city_names.size() > 1:
				var first := int(city_budget / 2)
				var second := city_budget - first
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[0]), first)
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[1]), second)
			elif city_names.size() == 1:
				_assign_site(spending, "axis-cities", _city_anchor(city, city_names[0]), city_budget)
			else:
				return []
			used += city_budget
		var hq := _plan_entry(current, "axis-hq")
		if not _fill_axis_hq(spending, hq, net - used):
			return []
	else:
		var pool := _plan_entry(current, "soviet-supply")
		if not _fill_pool(spending, pool, net - used):
			return []
	var placements := []
	for pool: Dictionary in current:
		var kind := str(pool.pool)
		for hex: String in spending.get(kind, {}):
			var tokens := int(spending[kind][hex])
			if tokens > 0:
				placements.append({"pool": kind, "hex": hex, "tokens": tokens})
	return placements


## 2.1b / 2.3b-B / 2.3c-B 的落点选项：默认方案之外，给玩家可提交的
## 集团军 HQ（每座至多 3 SP）与在补轴心空军基地（每处 1T 或 2T）方案；
## 余量仍落在集团军群 HQ。每个返回项都经同一套落点校验。
static func placement_choices(state: Dictionary, data: Dictionary, side: String) -> Array:
	var current := plan(state, data, side)
	var base := default_placements(state, data, side)
	if current.is_empty() or base.is_empty():
		return []
	var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
	if not award is Dictionary:
		return []
	var net := int((award as Dictionary).get("tokensToPlace", 0))
	var choices := []
	var seen := {}
	_append_choice(choices, seen, current, side, net, base)
	if side != "axis":
		if side == "soviet":
			_append_soviet_offmap_choices(choices, seen, current, side, net, base)
		return choices
	var hq := _plan_entry(current, "axis-hq")
	if hq.is_empty():
		return choices
	var ag_hex := ""
	for site: Dictionary in hq.get("sites", []):
		if (site.get("kinds", []) as Array).has("army-group"):
			ag_hex = str(site.get("hex", ""))
			break
	if ag_hex == "":
		return choices
	var ag_max := 0
	for site: Dictionary in hq.get("sites", []):
		if str(site.get("hex", "")) == ag_hex:
			ag_max = int(site.get("maxTokens", 0))
			break
	var fixed_rows := []
	for row: Variant in base:
		if str((row as Dictionary).get("pool", "")) != "axis-hq":
			fixed_rows.append((row as Dictionary).duplicate(true))
	var pool_tokens := int(hq.get("tokens", 0))
	for site: Dictionary in hq.get("sites", []):
		var hex := str(site.get("hex", ""))
		if hex == ag_hex:
			continue
		var kinds: Array = site.get("kinds", [])
		if kinds.has("army"):
			for sp in [1, 2, 3]:
				var amount: int = int(sp) * TOKENS_PER_SP
				if amount > int(site.get("maxTokens", 0)):
					continue
				var variant := _hq_choice(fixed_rows, hq.pool, hex, amount, ag_hex,
					pool_tokens - amount, ag_max)
				if not variant.is_empty():
					_append_choice(choices, seen, current, side, net, variant)
		if kinds.has("airbase"):
			for amount in [1, 2]:
				if amount > int(site.get("maxTokens", 0)):
					continue
				var variant := _hq_choice(fixed_rows, hq.pool, hex, amount, ag_hex,
					pool_tokens - amount, ag_max)
				if not variant.is_empty():
					_append_choice(choices, seen, current, side, net, variant)
	return choices


## 06 p.43：苏军可从强制配额（各 Front HQ 2 SP）之外的到达 SP 中拨任意 T 数进离图空军盒。
## 从默认方案的非强制余量里逆序挪出，保证其余落点仍满足 3.1b 最低额与总量。
static func _append_soviet_offmap_choices(choices: Array, seen: Dictionary, current: Array,
		side: String, net: int, base: Array) -> void:
	var pool := _plan_entry(current, "soviet-supply")
	if pool.is_empty():
		return
	var box_site := _quota(pool, SOVIET_OFFMAP_AIR_BOX)
	if box_site.is_empty():
		return
	var minimums := {}
	for site: Dictionary in pool.get("sites", []):
		minimums[str(site.hex)] = int(site.get("minTokens", 0))
	var spare := 0
	for row: Dictionary in base:
		if str(row.get("pool", "")) != "soviet-supply":
			continue
		var hex := str(row.get("hex", ""))
		if hex == SOVIET_OFFMAP_AIR_BOX:
			continue
		spare += maxi(0, int(row.get("tokens", 0)) - int(minimums.get(hex, 0)))
	var limit := mini(spare, int(box_site.get("maxTokens", 0)))
	for amount in range(1, limit + 1):
		var variant: Array = base.duplicate(true)
		var remaining := amount
		for index in range(variant.size() - 1, -1, -1):
			var row: Dictionary = variant[index]
			if str(row.get("pool", "")) != "soviet-supply":
				continue
			var hex := str(row.get("hex", ""))
			if hex == SOVIET_OFFMAP_AIR_BOX:
				continue
			var minimum := int(minimums.get(hex, 0))
			var take := mini(remaining, maxi(0, int(row.get("tokens", 0)) - minimum))
			if take <= 0:
				continue
			row["tokens"] = int(row.get("tokens", 0)) - take
			remaining -= take
			if remaining <= 0:
				break
		if remaining > 0:
			continue
		var cleaned := []
		var found := false
		for row: Dictionary in variant:
			if int(row.get("tokens", 0)) <= 0:
				continue
			if str(row.get("pool", "")) == "soviet-supply" and str(row.get("hex", "")) == SOVIET_OFFMAP_AIR_BOX:
				row["tokens"] = int(row.get("tokens", 0)) + amount
				found = true
			cleaned.append(row)
		if not found:
			cleaned.append({"pool": "soviet-supply", "hex": SOVIET_OFFMAP_AIR_BOX,
				"tokens": amount})
		_append_choice(choices, seen, current, side, net, cleaned)


static func _hq_choice(fixed_rows: Array, pool: String, hex: String, amount: int,
		ag_hex: String, remainder: int, ag_max: int) -> Array:
	if amount <= 0 or remainder < 0 or remainder > ag_max:
		return []
	var variant := fixed_rows.duplicate(true)
	variant.append({"pool": pool, "hex": hex, "tokens": amount})
	if remainder > 0:
		variant.append({"pool": pool, "hex": ag_hex, "tokens": remainder})
	return variant


static func _append_choice(choices: Array, seen: Dictionary, current: Array, side: String,
		net: int, placements: Array) -> void:
	var spending := _spending_of(placements)
	for entry: Variant in placements:
		var row: Dictionary = entry
		var quota := _quota(_plan_entry(current, str(row.get("pool", ""))), str(row.get("hex", "")))
		if quota.is_empty() or int(row.get("tokens", 0)) <= 0:
			return
		if int((spending.get(str(row.pool), {}) as Dictionary).get(str(row.hex), 0)) > int(quota.maxTokens):
			return
	if not _spending_refusal(current, side, spending, net).is_empty():
		return
	var key := JSON.stringify(placements)
	if seen.has(key):
		return
	seen[key] = true
	choices.append(placements)


## 固定补给的落点选项。苏军可按 T 分配，德军可选任一合法边缘格。
static func fixed_placements(state: Dictionary, data: Dictionary, side: String) -> Array:
	var current := plan(state, data, side)
	var fronts := _plan_entry(current, "fixed-fronts")
	var sites: Array = fronts.get("sites", [])
	if sites.size() == 2:
		var tokens := int(fronts.tokens)
		var choices := []
		for first in range(tokens + 1):
			var split := []
			for row: Dictionary in [{"hex": sites[0].hex, "tokens": first},
				{"hex": sites[1].hex, "tokens": tokens - first}]:
				if int(row.tokens) > 0:
					row["pool"] = "fixed-fronts"
					split.append(row)
			choices.append(split)
		return choices
	var placements := default_placements(state, data, side)
	if placements.is_empty():
		return []
	var choices := [placements]
	var edge_sites: Array = _plan_entry(current, "fixed-edge").get("sites", [])
	if edge_sites.size() == 2:
		var alternate := placements.duplicate(true)
		for row: Dictionary in alternate:
			if row.pool == "fixed-edge":
				row.hex = edge_sites[1].hex
				choices.append(alternate)
				break
	return choices


static func _fixed_hq_sites(state: Dictionary, side: String, rule: Dictionary) -> Dictionary:
	var sites := {}
	var occupied := _occupancy(state)
	var minimum := int(rule.get("supplySpPerHq", 0)) * TOKENS_PER_SP
	var maximum := minimum if minimum > 0 else int(rule.get("fixedSupplySp", 0)) * TOKENS_PER_SP
	for unit: Dictionary in state.get("opening", {}).get("units", {}).values():
		var hex := str(unit.get("hex", ""))
		if unit.get("side") == side and unit.get("kind") == "hq" \
				and unit.get("hqKind") == rule.get("supplyHqKind") and hex != "" and _free(occupied, side, hex):
			_add(sites, hex, side, minimum, maximum, minimum > 0, "")
	return sites


## 轴心城市失守数：Uman 单格、Vinnitsa 两格、Odessa 三格；Lvov 不计。
static func lost_axis_cities(state: Dictionary, data: Dictionary) -> int:
	var groups: Array = Reinforcement.view(data).get("axisSupplyCities", [])
	var occupied := _occupancy(state)
	var lost := 0
	for group: Dictionary in groups:
		if str(group.get("city", "")) == "Lvov":
			continue
		var hexes: Array = group.get("hexes", [])
		if hexes.is_empty():
			continue
		var all := true
		for hex: String in hexes:
			if not (occupied.get("soviet", {}) as Dictionary).has(hex):
				all = false
				break
		if all:
			lost += 1
	return lost


static func _axis_city_sites(state: Dictionary, data: Dictionary, side: String, tokens: int,
		sites: Dictionary) -> void:
	var groups: Array = Reinforcement.view(data).get("axisSupplyCities", [])
	var occupied := _occupancy(state)
	var network := _network(state, data, "axis")
	var available := []
	for group: Variant in groups:
		if not group is Dictionary:
			continue
		var item: Dictionary = group
		var hexes := []
		for hex: String in item.get("hexes", []):
			if _controlled(state, occupied, hex, side) and (network as RefCounted).has_connected_unload_site(hex):
				hexes.append(hex)
		if not hexes.is_empty():
			available.append({"city": str(item.get("city", "")), "hexes": hexes})
	var cap := 10 if available.size() > 1 else tokens
	for item: Dictionary in available:
		for hex: String in item.hexes:
			_add(sites, hex, side, 0, cap, false, str(item.city))
	if available.size() == 1:
		for printed: Variant in data.get("view", {}).get("supplySources", {}).get("axis", []):
			var hex := str(printed)
			if _free(occupied, side, hex):
				_add(sites, hex, side, 0, tokens, false, "")


static func _axis_hq_sites(state: Dictionary, data: Dictionary, side: String, tokens: int,
		sites: Dictionary) -> void:
	var occupied := _occupancy(state)
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not _free(occupied, side, hex):
			continue
		var klass := Reinforcement.hq_class(str(unit.get("hqKind", "")))
		if klass == "army":
			_add(sites, hex, side, 0, 3 * TOKENS_PER_SP, true, "")
			_add_kind(sites, hex, "army")
		elif klass == "army-group":
			_add(sites, hex, side, 0, tokens, true, "")
			_add_kind(sites, hex, "army-group")
	# TTW 2.1b：补给表收到的 SP 可在 trace supply 中的任意多处轴心空军基地
	# 各放 1T 或 2T；罗马尼亚空军盒（1.3）是同级的盒外空军基地。
	if side == "axis":
		var network := _network(state, data, "axis")
		for raw: Variant in state.get("opening", {}).get("airBases", []):
			if not raw is Dictionary:
				continue
			var airbase: Dictionary = raw
			var hex := str(airbase.get("hex", ""))
			if str(airbase.get("side", "")) != side or hex == "":
				continue
			if int(airbase.get("level", 0)) <= 0 and not bool(airbase.get("strip", false)):
				continue
			if not _free(occupied, side, hex):
				continue
			if not (network as RefCounted).has_trace(hex, "wheel"):
				continue
			_add(sites, hex, side, 0, 2, true, "")
			_add_kind(sites, hex, "airbase")
		if RumaniaAirBox.configured(data) and RumaniaAirBox.usable_by(side):
			_add(sites, RUMANIA_AIR_BOX, side, 0, 2, true, "")
			_add_kind(sites, RUMANIA_AIR_BOX, "airbase")


static func _soviet_sites(state: Dictionary, data: Dictionary, side: String, tokens: int,
		sites: Dictionary) -> void:
	var occupied := _occupancy(state)
	var fixed_hex := str(Reinforcement.rules(data, side).get("supplyHex", ""))
	if fixed_hex != "":
		if _free(occupied, side, fixed_hex):
			_add(sites, fixed_hex, side, tokens, tokens, false, "")
		return
	# 06 p.43：到达的 SP 可放进离图空军盒，之后再按空运任务送上地图。
	if CampaignOffmapAir.configured(data) and CampaignOffmapAir.accepts_supply(data) \
			and CampaignOffmapAir.usable({"kind": "off-map-air", "box": "east"}, side, data):
		_add(sites, SOVIET_OFFMAP_AIR_BOX, side, 0, tokens, false, "")
	var network := _network(state, data, "soviet")
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		if str(unit.get("side", "")) != side or str(unit.get("kind", "")) != "hq":
			continue
		var hex := str(unit.get("hex", ""))
		if hex == "" or not _free(occupied, side, hex):
			continue
		if Reinforcement.hq_class(str(unit.get("hqKind", ""))) == "front":
			_add(sites, hex, side, 2 * TOKENS_PER_SP, maxi(tokens, 2 * TOKENS_PER_SP), false, "")
	for base: Variant in state.get("opening", {}).get("airBases", []):
		if not base is Dictionary:
			continue
		var airbase: Dictionary = base
		var hex := str(airbase.get("hex", ""))
		if str(airbase.get("side", "")) != side or hex == "":
			continue
		if int(airbase.get("level", 0)) <= 0 and airbase.get("strip") != true:
			continue
		if not _free(occupied, side, hex) or not (network as RefCounted).has_trace(hex, "wheel"):
			continue
		_add(sites, hex, side, 0, 2, true, "")
	# 书明苏军补给城市/入口；B2.35 等按地图包登记的日期逐格开放。
	for printed: Variant in ["B59.10", "B5.24"]:
		var hex := str(printed)
		if _controlled(state, occupied, hex, side) and (network as RefCounted).has_connected_unload_site(hex):
			_add(sites, hex, side, 0, tokens, false, "")
	var date := str(state.get("when", {}).get("date", ""))
	for entry: Dictionary in WorkRules.dated_supply_sources(data):
		if str(entry.get("side", "")) != side or date < str(entry.get("from", "")):
			continue
		var hex := str(entry.get("hex", ""))
		if hex == "":
			continue
		if _source_controlled(state, data, occupied, side, hex):
			_add(sites, hex, side, 0, tokens, false, "")


static func _source_controlled(state: Dictionary, data: Dictionary, occupied: Dictionary, side: String,
		hex: String) -> bool:
	if not _free(occupied, side, hex):
		return false
	if str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == side:
		return true
	return side == "soviet" and (data.get("view", {}).get("supplySources", {}).get("soviet", []) as Array).has(hex)


static func _controlled(state: Dictionary, occupied: Dictionary, hex: String, side: String) -> bool:
	return str(state.get("opening", {}).get("hexControl", {}).get(hex, "")) == side and _free(occupied, side, hex)


static func _free(occupied: Dictionary, side: String, hex: String) -> bool:
	var enemy := "soviet" if side == "axis" else "axis"
	return not (occupied.get(enemy, {}) as Dictionary).has(hex)


static func _occupancy(state: Dictionary) -> Dictionary:
	var result := {"axis": {}, "soviet": {}}
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		var side := str(unit.get("side", ""))
		var hex := str(unit.get("hex", ""))
		if hex != "" and result.has(side):
			result[side][hex] = true
	return result


## 补给落点与溢出裁剪共用同一份带缓存的补给网（含轮式覆盖），
## 避免同一次结算里 _axis_city_sites / _axis_hq_sites / _soviet_sites 各建一遍网络。
static func _network(state: Dictionary, data: Dictionary, side: String) -> RefCounted:
	var entry: Dictionary = Supply.trace_network_entry(state, data, side)
	Supply.trace_covers(entry, "wheel")
	return entry.net


static func _add(sites: Dictionary, hex: String, side: String, minimum: int, maximum: int,
		additive: bool, city: String) -> void:
	var prior: Dictionary = sites.get(hex, {})
	sites[hex] = {"hex": hex, "side": side,
		"minTokens": int(prior.get("minTokens", 0)) + minimum,
		"maxTokens": int(prior.get("maxTokens", 0)) + maximum if additive else maxi(int(prior.get("maxTokens", 0)), maximum),
		"city": city if city != "" else str(prior.get("city", "")),
		"kinds": (prior.get("kinds", []) as Array).duplicate()}


static func _add_kind(sites: Dictionary, hex: String, kind: String) -> void:
	if not sites.has(hex):
		return
	var kinds: Array = (sites[hex] as Dictionary).get("kinds", [])
	if not kinds.has(kind):
		kinds.append(kind)
	(sites[hex] as Dictionary)["kinds"] = kinds


## 默认方案仍把集团军群 HQ 当余量兜底（2.3c-B），再依次用集团军 HQ、空军基地。
static func _fill_axis_hq(spending: Dictionary, entry: Dictionary, budget: int) -> bool:
	if entry.is_empty():
		return budget == 0
	var pool := str(entry.pool)
	if not spending.has(pool):
		spending[pool] = {}
	var used := 0
	for wanted: String in ["army-group", "army", "airbase"]:
		for site: Dictionary in entry.get("sites", []):
			if not (site.get("kinds", []) as Array).has(wanted):
				continue
			var hex := str(site.hex)
			var current := int(spending[pool].get(hex, 0))
			var room := int(site.maxTokens) - current
			if room <= 0:
				continue
			var add := mini(room, budget - used)
			if add > 0:
				spending[pool][hex] = current + add
				used += add
			if used >= budget:
				return true
	return used == budget


static func _sorted_sites(sites: Dictionary) -> Array:
	var result := []
	for hex: String in sites:
		result.append(sites[hex])
	result.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return str(left.hex) < str(right.hex))
	return result


static func _plan_entry(plan: Array, pool: String) -> Dictionary:
	for entry: Dictionary in plan:
		if str(entry.get("pool", "")) == pool:
			return entry
	return {}


static func _quota(entry: Dictionary, hex: String) -> Dictionary:
	for site: Dictionary in entry.get("sites", []):
		if str(site.get("hex", "")) == hex:
			return site
	return {}


static func _distinct_cities(entry: Dictionary) -> Array:
	var result := []
	for site: Dictionary in entry.get("sites", []):
		var city := str(site.get("city", ""))
		if city != "" and not result.has(city):
			result.append(city)
	return result


static func _assign_site(spending: Dictionary, pool: String, hex: String, tokens: int) -> void:
	if hex == "" or tokens <= 0:
		return
	if not spending.has(pool):
		spending[pool] = {}
	spending[pool][hex] = int(spending[pool].get(hex, 0)) + tokens


static func _city_anchor(entry: Dictionary, city: String) -> String:
	for site: Dictionary in entry.get("sites", []):
		if str(site.get("city", "")) == city:
			return str(site.hex)
	return ""


static func _fill_pool(spending: Dictionary, entry: Dictionary, budget: int) -> bool:
	if entry.is_empty():
		return budget == 0
	if not spending.has(str(entry.pool)):
		spending[str(entry.pool)] = {}
	var used := 0
	for site: Dictionary in entry.get("sites", []):
		var hex := str(site.hex)
		var current := int(spending[str(entry.pool)].get(hex, 0))
		var room := int(site.maxTokens) - current
		if room <= 0:
			continue
		var add := mini(room, budget - used)
		if add > 0:
			spending[str(entry.pool)][hex] = current + add
			used += add
		if used >= budget:
			break
	return used == budget


static func _axis_city_refusal(plan: Array, spending: Dictionary) -> String:
	var city := _plan_entry(plan, "axis-cities")
	if city.is_empty():
		# 本回合没有城市补给池（表里没这一行、或该池已整份作废）时无需检查城市分配。
		return ""
	var cities := _distinct_cities(city)
	if cities.is_empty():
		# 城市池已按容量裁到 0（本地没有可卸车且受控的城市格）= 整份作废，无需再分。
		if int(city.get("tokens", 0)) <= 0:
			return ""
		return "没有可接收城市补给的轴心城市"
	if cities.size() == 1:
		return ""
	var used: Dictionary = spending.get("axis-cities", {})
	var totals := []
	for name: String in cities:
		var amount := 0
		for site: Dictionary in city.sites:
			if str(site.get("city", "")) == name:
				amount += int(used.get(str(site.hex), 0))
		if amount > 0:
			totals.append(amount)
	if totals.size() != 2 or totals[0] != totals[1]:
		return "轴心城市补给必须均分给恰好两座城市"
	return ""
