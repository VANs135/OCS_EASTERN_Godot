extends RefCounted

## 作品层到达通道（`works/third-winter/rules/campaign_arrivals.gd`）：掷骰到达的内层通道
## 必须按“完整到达令”递归，否则 `supports` 认不出 `operation.channel`，落点永远为空，
## 增援段会给出“放置增援”按钮却没有任何候选格（01 第 48 回合曾据此卡死）。

const Arrivals := preload("res://works/third-winter/rules/campaign_arrivals.gd")

const SITES := [
	{"kind": "army-hq", "side": "axis", "hex": "D25.19", "detrainable": true},
	{"kind": "front-hq", "side": "soviet", "hex": "D55.5"},
	{"kind": "airbase", "side": "axis", "hex": "A27.17", "level": 3, "inTrace": true},
]


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_variable(expect)
	_test_quantity(expect)
	_test_flat_shape_is_not_enough(expect)


## TTW 轴心到达表的 Variable 行：掷 4-6 到达任一集团军 HQ 卸车格。
static func _test_variable(expect: Callable) -> void:
	var order := {"counterKind": "land", "operation": {"kind": "arrival",
		"channel": {"kind": "variable", "roll": {"min": 4, "max": 6},
			"channel": {"kind": "army-hq"}}}}
	var result: Dictionary = Arrivals.candidates(order, "axis", SITES, {}, {}, {}, {})
	expect.call(result.has("D25.19"), "掷骰到达按内层集团军 HQ 通道给出落点")
	expect.call(Arrivals.variable_roll(order).get("min") == 4, "掷骰到达保留骰子下界")
	expect.call(Arrivals.supports(order), "掷骰到达被认作可结算的到达令")


## 掷骰定额（装备标记）同样看内层通道。
static func _test_quantity(expect: Callable) -> void:
	var order := {"counterKind": "land", "operation": {"kind": "arrival",
		"channel": {"kind": "quantity", "die": 1, "subtract": 1,
			"channel": {"kind": "front-hq"}}}}
	var result: Dictionary = Arrivals.candidates(order, "soviet", SITES, {}, {}, {}, {})
	expect.call(result.has("D55.5"), "掷骰定额到达按内层方面军 HQ 通道给出落点")


## 反面：只递 {"kind":"arrival","channel":…} 的扁平形状会被当成“不支持”而返回空表，
## 这正是修复前的病灶，用例锁住递归必须走 `_arrival_order`。
static func _test_flat_shape_is_not_enough(expect: Callable) -> void:
	var flat := {"kind": "arrival", "channel": {"kind": "army-hq"}}
	expect.call(Arrivals.supports(flat) == false, "扁平到达令形状不被 supports 接受")
	expect.call(Arrivals.candidates(flat, "axis", SITES, {}, {}, {}, {}).is_empty(),
		"扁平形状取不到落点，说明递归必须还原 operation 包装")
