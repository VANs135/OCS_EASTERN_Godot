extends RefCounted
## L3（克里米亚作品层，05「铁十字/Cross of Iron」专规）：第 4 乌克兰方面军条件增援。
## 原文：Crimea Playbook p17–p18「The following entries apply ONLY when playing Scenario 5.5」。
## 层级边界：本模块只解析 05 剧本自带的 `conditional` 段（印刷到达窗口、落点、姿态），
## 不做通规的到达/补给/空军结算（§13.6 到达、§12 补给、§15 空军属 L1）。

## 剧本数据里的通道名（`data.json.conditional[].channel`）；运行层按通道取块，不按数组下标。
const CH_ARRIVAL_ROLL := "4th ukrainian arrival roll"
const CH_OF_ARRIVAL := "4th ukrainian activation"
const CH_AFTER_ARRIVAL := "4th ukrainian activation+1"
const CH_SECOND_AFTER_ARRIVAL := "4th ukrainian activation+2"
const CH_WITHDRAW := "4th ukrainian withdraw"
const CH_ANY_TURN_ACTIVATED := "4th ukrainian activation(any)"
const CH_ACTIVATION_CHECK := "4th ukrainian activation check"

const CHANNELS := [CH_ARRIVAL_ROLL, CH_OF_ARRIVAL, CH_AFTER_ARRIVAL,
	CH_SECOND_AFTER_ARRIVAL, CH_WITHDRAW, CH_ANY_TURN_ACTIVATED, CH_ACTIVATION_CHECK]

## 落点写在条目 `note` 的 "src: F15.29 ..." 前缀里（印刷原文按格号分组）。
static var _hex_pattern: RegEx = null


static func has_flow(scenario: Dictionary) -> bool:
	return not blocks_of(scenario).is_empty()


static func blocks_of(scenario: Dictionary) -> Array:
	var raw: Variant = scenario.get("conditional", [])
	if not raw is Array:
		return []
	var out: Array = []
	for raw_block: Variant in (raw as Array):
		if not raw_block is Dictionary:
			continue
		var block: Dictionary = raw_block
		if CHANNELS.has(str(block.get("channel", ""))):
			out.append(block)
	return out


static func block(scenario: Dictionary, channel: String) -> Dictionary:
	for raw_block: Variant in blocks_of(scenario):
		var found: Dictionary = raw_block
		if str(found.get("channel", "")) == channel:
			return found
	return {}


## 到达掷骰日程：返回当日那一档（无当日档返回空字典）。
static func schedule_row(scenario: Dictionary, date: String) -> Dictionary:
	var block_data := block(scenario, CH_ARRIVAL_ROLL)
	var raw: Variant = block_data.get("roll_schedule", [])
	if not raw is Array:
		return {}
	for row: Variant in (raw as Array):
		if row is Dictionary and str((row as Dictionary).get("date", "")) == date:
			return (row as Dictionary).duplicate(true)
	return {}


static func schedule_rows(scenario: Dictionary) -> Array:
	var block_data := block(scenario, CH_ARRIVAL_ROLL)
	var raw: Variant = block_data.get("roll_schedule", [])
	return (raw as Array).duplicate(true) if raw is Array else []


static func automatic(row: Dictionary) -> bool:
	return bool(row.get("automatic", false))


## 当日档的成功判定：`arrives_on` 命中即到达；`automatic` 档不掷骰。
static func roll_succeeds(row: Dictionary, roll: int) -> bool:
	if automatic(row):
		return true
	var raw: Variant = row.get("arrives_on", [])
	if not raw is Array:
		return false
	for value: Variant in (raw as Array):
		if int(value) == roll:
			return true
	return false


## 条目落点格号：从 "src: F15.29 ..." 这类印刷备注里取第一个格号。
static func note_hex(entry: Dictionary) -> String:
	var note := str(entry.get("note", ""))
	if note.is_empty():
		return ""
	if _hex_pattern == null:
		_hex_pattern = RegEx.new()
		_hex_pattern.compile("F?[0-9]{1,2}\\.[0-9]{1,2}")
	var found := _hex_pattern.search(note)
	if found == null:
		return ""
	var raw := found.get_string()
	if not raw.begins_with("F"):
		raw = "F" + raw
	return raw


## 印刷的 Level-I 空军基地（"Place 1T at each Air Base"）在 `markers` 里以
## "Level-I Air Base F10.31" 形式登记；返回去掉标签的格号列表。
static func level_one_airbases(block_data: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = block_data.get("markers", [])
	if not raw is Array:
		return out
	for item: Variant in (raw as Array):
		var spec := str(item)
		if not spec.to_lower().begins_with("level-i air base"):
			continue
		var tail := spec.rstrip(" ").split(" ")
		var hex := str(tail[tail.size() - 1])
		if not hex.is_empty() and not out.has(hex):
			out.append(hex)
	return out


## 印刷补给落点（`supply_placements` 用 col/row 记，不是格号字符串）。
static func supply_placements(block_data: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = block_data.get("supply_placements", [])
	if not raw is Array:
		return out
	for row: Variant in (raw as Array):
		if not row is Dictionary:
			continue
		var item: Dictionary = row
		var col := int(item.get("col", 0))
		var line := int(item.get("row", 0))
		var sp := int(item.get("sp", 0))
		if col <= 0 or line <= 0 or sp <= 0:
			continue
		out.append({"hex": "%d.%02d" % [col, line], "sp": sp})
	return out


## 姿态激活判定（`4th Ukrainian Activation Check`）：2d6 命中 `target` 即本回合进攻姿态。
static func activation_succeeds(block_data: Dictionary, roll: int) -> bool:
	var raw: Variant = block_data.get("target", [])
	if not raw is Array:
		return false
	for value: Variant in (raw as Array):
		if int(value) == roll:
			return true
	return false


## 到达后第 N 回合（1 = 到场后那一回合）。用于「到场后」「到场后第二回合」两块的时间窗。
static func due_turn(arrived_turn: int, offset: int) -> int:
	return arrived_turn + offset


## 入场第二回合起（到场后第 2 回合及以后）方面军处于 Regrouping Posture；
## 到达骰与轴心进入乌克兰格的激活触发都只在此窗口内生效。
static func in_regrouping_window(fu: Dictionary, turn: int) -> bool:
	return bool(fu.get("arrived", false)) and turn >= int(fu.get("arrivedTurn", 0)) + 2
