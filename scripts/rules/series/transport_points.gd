extends RefCounted

## 条款：§4.7d（同阶段只用一种运输类型）、§13.2a–§13.2i — 运输点数的通规判定（合并/拆分、装载/卸载、模式、空运与海运、、§3.3b（运输点数印值即规模）
## 被夺取后的窗口）。作品/专规只给盘面事实（同格、同型、印值 MA、有没有补给站），
## 算子库存、重建分母、计数器部署与状态写入留在作品层。
##
## §13.2a 的"必须在本方其他单位移动前走完"是窗口事实，由调用方传 `others_moved` 进来判定。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")

const Result := preload("res://scripts/core/result.gd")

## §13.2f — 装载/卸载费用是印刷 MA 的 10%，按正常取整（45MA 的卡车付 5MP）。
const LOAD_COST_RATIO := 0.1

## §13.2c — 运载能力以 SP 为单位，不超过印值点数；内部账本的 T 与点数比由作品表给出。
const DEFAULT_TOKENS_PER_POINT := 4


## §13.2d/§13.2g-D — 运输点数永远是移动模式；只有编内卡车可进预备模式。
static func allowed_modes(is_organic_truck: bool) -> Array:
	return ["movement", "reserve"] if is_organic_truck else ["movement"]


## §13.2d — 运输点数永远不能进入战斗、战略、DG 或进击模式。
static func can_enter_mode(mode: String, is_organic_truck: bool) -> bool:
	return mode in allowed_modes(is_organic_truck)


## §13.2f — 装载/卸载整格任意数量的 SP，付印刷 MA 的 10%，正常取整。
static func load_unload_mp_cost(allowance: int) -> int:
	if allowance <= 0:
		return 0
	return int(round(float(allowance) * LOAD_COST_RATIO))


## §13.2c — 合并与拆分不消耗 MP（与 §13.2f 的装载费用不是一回事）。
static func merge_mp_cost() -> int:
	return 0


## §13.2f — 装载只能与补给站同格；直接拖取/投递不能把 SP 装到运输点数上。
static func can_load_here(has_dump_in_hex: bool) -> bool:
	return has_dump_in_hex


## §13.2f — 卸载只能在含友方战斗单位、港口、空军基地或已卸载补给站的格内。
static func can_unload_here(facts: Dictionary) -> bool:
	return facts.get("friendlyCombatUnit") == true or facts.get("port") == true \
		or facts.get("airbase") == true or facts.get("unloadedDump") == true


## §13.2c — 可合并的两枚必须同格、同方、同移动类型与同印值点数，且都是普通运输算子。
## 不同类型（含编内卡车与常规卡车）永远不能合并成同一个算子。
static func mergeable(left: Dictionary, right: Dictionary) -> bool:
	for key: String in ["side", "hex", "mobility"]:
		if str(left.get(key, "")) != str(right.get(key, "")):
			return false
	if int(left.get("allowance", 0)) != int(right.get("allowance", 0)):
		return false
	if left.get("isOrganicTruck", false) or right.get("isOrganicTruck", false):
		return false
	if left.get("isExtender") == true or right.get("isExtender") == true:
		return false
	if left.get("combat") == true or right.get("combat") == true:
		return false
	return true


## §13.2c — 合并/拆分只在友方移动阶段进行，所有涉及的运输点数必须在同一格。
static func window_ok(phase: String, phasing: String, actor: String) -> bool:
	return phase == PhaseNames.MOVEMENT and phasing == actor


## §13.2c — 每一份拆分都要保留点数与货载：点数 > 0，货载不超过点数 × 每点容量。
static func division_ok(points: int, tokens: int, tokens_per_point := DEFAULT_TOKENS_PER_POINT) -> bool:
	return points > 0 and tokens >= 0 and tokens <= points * tokens_per_point


## §13.2c — 拆分后的每一份都必须保留点数与货载：总点数、总货载守恒，每份点数 > 0，
## 货载不超过该份点数乘每点的 T 容量。
static func divisions_ok(rows: Array, divisions: Array, tokens_per_point := DEFAULT_TOKENS_PER_POINT) -> bool:
	if divisions.is_empty():
		return false
	var points := 0
	var tokens := 0
	for row: Variant in rows:
		points += int((row as Dictionary).get("points", 0))
		tokens += int((row as Dictionary).get("tokens", 0))
	var out_points := 0
	var out_tokens := 0
	for value: Variant in divisions:
		if not value is Dictionary:
			return false
		var division: Dictionary = value
		var count_value: Variant = division.get("points", 0)
		var load_value: Variant = division.get("tokens", 0)
		if not _whole(count_value) or not _whole(load_value):
			return false
		var count := int(count_value)
		var load := int(load_value)
		if not division_ok(count, load, tokens_per_point):
			return false
		out_points += count
		out_tokens += load
	return out_points == points and out_tokens == tokens


static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == floor(value)


## §6.1f、§13.2c：重包继承原队最重的移动消耗，只有尚在移动的队伍能选一份继续。
static func repack_movement(ids: Array, moved: Array, spent: Dictionary, active: String,
		continue_with: Variant, output_count: int) -> Dictionary:
	var started := false
	var ended := false
	var used := 0.0
	for id: String in ids:
		if id in moved:
			started = true
			ended = ended or id != active
		used = maxf(used, float(spent.get(id, 0)))
	var continuation := -1
	if continue_with != null:
		if not (continue_with is int or continue_with is float) or continue_with < 0 \
				or continue_with >= output_count or int(continue_with) != continue_with or ended or active not in ids:
			return Result.failure("transport_continuation", "只有正在移动的运输队可以保留续跑")
		continuation = int(continue_with)
	return Result.success({"started": started, "spent": used, "continuation": continuation})


## §13.2c：算子库存按实体类型计数，允许超过较新清单的旧档减少占用。
static func excess_stock(before: Dictionary, after: Dictionary, limits: Dictionary) -> String:
	for key: String in limits:
		var used := int(after.get(key, 0))
		if used > int(limits[key]) and used > int(before.get(key, 0)):
			return key
	return ""


## §13.2c：用可用印值分解总点数，降序遍历，避免重复的排列。
static func partitions(total: int, denominations: Array, limit := 80) -> Array:
	var ordered := denominations.duplicate()
	ordered.sort()
	ordered.reverse()
	var results := []
	_partition(total, ordered, 0, [], results, limit)
	return results


static func _partition(remaining: int, denominations: Array, start: int, selected: Array,
		results: Array, limit: int) -> void:
	if remaining == 0:
		results.append(selected.duplicate())
		return
	for index in range(start, denominations.size()):
		if results.size() >= limit:
			return
		var count: int = denominations[index]
		if count < 1 or count > remaining:
			continue
		selected.append(count)
		_partition(remaining - count, denominations, index, selected, results, limit)
		selected.pop_back()


## §13.2c：货载仍由玩家分配，每份最多按点数容纳对应 SP。
static func cargo_partitions(total: int, points: Array, limit := 24) -> Array:
	var results := []
	if not points.is_empty():
		_split_cargo(total, points, 0, [], results, limit)
	return results


static func _split_cargo(remaining: int, points: Array, index: int, selected: Array,
		results: Array, limit: int) -> void:
	var capacity := int(points[index]) * DEFAULT_TOKENS_PER_POINT
	if index == points.size() - 1:
		if remaining <= capacity:
			results.append(selected + [remaining])
		return
	for take in range(0, mini(capacity, remaining) + 1):
		if results.size() >= limit:
			return
		selected.append(take)
		_split_cargo(remaining - take, points, index + 1, selected, results, limit)
		selected.pop_back()


## §13.2e — 运输点数可被海运/铁路运输，不能被空运（"骡子"例外由作品标记）。
static func airliftable(is_mule: bool) -> bool:
	return is_mule


## §13.2e — 铁路/海运的运输费用等于运输点数的规模，装载时费用不变。
static func transport_cost(points: int) -> int:
	if points <= 0:
		return 0
	return points


## §4.7、§13.2e：以 RE/SP 当量计费，运输点数按自身印值，所载 SP 已包含在其中。
static func transport_equivalent(unit: Dictionary, points: int) -> float:
	if points > 0:
		return float(transport_cost(points))
	return maxf(0.0, float(unit.get("currentRe", unit.get("printedRe", 0))))


## §13.2a — 运输点数必须在本方其他单位移动前完成移动；它可以在暂停时用所载 SP 付燃料与建造，
## 但不能预付战斗或轰炸的补给。
static func must_finish_before_others(others_moved: bool) -> bool:
	return not others_moved


## §13.2a — 装载在运输点数上的 SP 可直接被相邻单位/指挥部拖取使用，此时视为已卸载。
static func may_prepay_combat_supply() -> bool:
	return false


## §13.2i — 在移动阶段被夺取的运输点数可立即移动；其他阶段夺取的要等夺取方下一个移动阶段。
static func captured_may_move_now(phase: String) -> bool:
	return phase == PhaseNames.MOVEMENT
## §4.7d — 一个单位在同一阶段内只能用一种运输类型移动（铁路→空运接力不合法）。
static func single_transport_type_ok(used_types: Array, next_type: String) -> bool:
	if next_type.is_empty():
		return false
	if used_types.is_empty():
		return true
	return used_types.size() == 1 and str(used_types[0]) == next_type


## §4.7d — 被运输单位在该阶段可消耗的 MA 份额：铁路/空运/ALT 登陆可花一半，
## 空投、滩头突击与海运移动的整个阶段不能消耗任何 MP。
static func transported_mp_fraction(transport_kind: String) -> float:
	match transport_kind:
		"rail", "airlift", "alt-landing":
			return 0.5
		"airdrop", "beach-assault", "sealift":
			return 0.0
	return 0.0
