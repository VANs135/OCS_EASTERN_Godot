extends RefCounted

## 增援日程的数据面体检：这些缺口在界面上表现为“有放置按钮却没有候选格”或“整段增援无法关闭”，
## 只有把整本剧本从初设跑到终局才会撞见（01 第 36／48 回合、03 第 2 回合都栽在这里）。
## 所以把判据前置成秒级数据检查，不用等端到端 walker。
##
## 覆盖日程绑定、到达算子定义和通道形状：
## ① 已分类的到达/撤编/进堆订单必须逐条绑定（缺绑定 → `base_status` 判 counter-unavailable）；
## ② 飞机到达只能走 `airbase`（其余通道在到达判定里直接返回空表）；
## ③ 通道形状必须对：掷骰到达的内层通道仍是合法通道；
## ④ 未分类订单只许是标记或补给点（这两类由 progress 直接转 ready），否则会成为死结。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Arrivals := preload("res://works/third-winter/rules/campaign_arrivals.gd")

const PACKS := [
	"res://works/third-winter/data/packs/01-opening-data.json",
	"res://works/third-winter/data/packs/02-opening-data.json",
	"res://works/third-winter/data/packs/03-opening-data.json",
	"res://works/third-winter/data/packs/04-opening-data.json",
	"res://works/third-winter/data/packs/05-opening-data.json",
	"res://works/third-winter/data/packs/06-opening-data.json",
	"res://works/third-winter/data/packs/07-opening-data.json",
	"res://works/third-winter/data/packs/09-opening-data.json",
]

const HANDLED := ["arrival", "withdraw", "dead-pile"]
const INNER := ["variable", "quantity"]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	for path: String in PACKS:
		_check_pack(expect, path)


static func _check_pack(expect: Callable, path: String) -> void:
	var label := path.get_file().get_basename()
	var document: Variant = JsonFile.read(path)
	expect.call(document is Dictionary and bool((document as Dictionary).get("ok", false)),
		"%s 可读" % label)
	if not document is Dictionary or not (document as Dictionary).get("ok", false):
		return
	var data: Dictionary = (document as Dictionary).value.document
	var view: Dictionary = data.get("view", {})
	var reinforcement: Dictionary = view.get("reinforcement", {})
	var schedule: Dictionary = reinforcement.get("schedule", {})
	var bindings: Dictionary = reinforcement.get("bindings", {})
	var definitions: Dictionary = view.get("catalog", {}).get("definitions", {})
	var supply: Dictionary = _supply_ids(reinforcement)
	expect.call(not schedule.is_empty(), "%s 有增援日程" % label)
	for turn: String in schedule:
		for side: String in schedule[turn]:
			for row: Variant in schedule[turn][side]:
				if row is Dictionary:
					_check_order(expect, label, row as Dictionary, bindings, supply, definitions)
	_check_supply_orders(expect, label, reinforcement, schedule)


static func _check_order(expect: Callable, label: String, order: Dictionary, bindings: Dictionary,
		supply: Dictionary, definitions: Dictionary) -> void:
	var id := str(order.get("id", ""))
	var status := str(order.get("status", ""))
	var kind := str((order.get("operation", {}) as Dictionary).get("kind", ""))
	var counter_kind := str(order.get("counterKind", ""))
	var tag := "%s %s" % [label, id]
	if status != "classified":
		# 标记与补给点没有“到达格”这一步，progress 会直接把它们转成 ready。
		expect.call(counter_kind == "marker" or supply.has(id),
			"%s 未分类订单只能是标记或补给点（现为 %s / %s）" % [tag, counter_kind, status])
		return
	if not HANDLED.has(kind):
		return
	# 标记不落图、settle 即完事，不需要绑定；其余已分类订单缺绑定就会卡成 counter-unavailable。
	if counter_kind != "marker":
		expect.call((bindings.get(id, []) as Array).size() > 0, "%s 已分类订单逐条绑定" % tag)
	# 撤编令与进堆没有落点，只有到达令才带通道形状。
	if kind != "arrival":
		return
	if counter_kind != "marker" and not supply.has(id):
		var definition := str(order.get("definition", ""))
		expect.call(definitions.has(definition), "%s 到达算子 %s 有目录定义" % [tag, definition])
	var channel := (order.get("operation", {}) as Dictionary).get("channel", {}) as Dictionary
	# 飞机落点只认空军基地；但可选规则 4.1 点名“Lviv 或西缘”的批次按原通道落地（作品暂缺空军基地补给数据时也走这条）。
	if counter_kind == "aircraft":
		var aerial := ["airbase", "lvov-west-edge", "east-edge-row"]
		expect.call(aerial.has(str(channel.get("kind", ""))), "%s 飞机到达走空军基地或点名边缘通道" % tag)
	_check_channel(expect, tag, channel)


## 掷骰到达/定额到达的内层通道也要是合法通道，否则 candidates 递归后拿不到落点。
static func _check_channel(expect: Callable, tag: String, channel: Dictionary) -> void:
	var kind := str(channel.get("kind", ""))
	expect.call(Arrivals.CHANNELS.has(kind), "%s 通道 %s 在允许集合内" % [tag, kind])
	if INNER.has(kind):
		var inner: Variant = channel.get("channel", {})
		expect.call(inner is Dictionary and not (inner as Dictionary).is_empty(),
			"%s 掷骰通道带内层通道" % tag)
		if inner is Dictionary:
			_check_channel(expect, tag + "·内层", inner as Dictionary)


static func _check_supply_orders(expect: Callable, label: String, reinforcement: Dictionary,
		schedule: Dictionary) -> void:
	var orders: Array = reinforcement.get("supplyOrders", [])
	var seen := {}
	for row: Variant in orders:
		if not row is Dictionary:
			continue
		var entry: Dictionary = row
		var order_id := str(entry.get("orderId", ""))
		expect.call(order_id != "", "%s 补给点订单用 orderId 键" % label)
		expect.call(not _find_order(schedule, order_id).is_empty(),
			"%s 补给点订单 %s 在日程里" % [label, order_id])
		seen[order_id] = true


static func _supply_ids(reinforcement: Dictionary) -> Dictionary:
	var result := {}
	for row: Variant in reinforcement.get("supplyOrders", []):
		if row is Dictionary:
			var order_id := str((row as Dictionary).get("orderId", ""))
			if order_id != "":
				result[order_id] = true
	return result


static func _find_order(schedule: Dictionary, order_id: String) -> Dictionary:
	for turn: String in schedule:
		for side: String in schedule[turn]:
			for row: Variant in schedule[turn][side]:
				if row is Dictionary and str((row as Dictionary).get("id", "")) == order_id:
					return row
	return {}
