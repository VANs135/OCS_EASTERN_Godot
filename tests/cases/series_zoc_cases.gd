extends RefCounted
## OCS v4.3 §4.5a 通规 ZOC：投射、敌方 ZOC、抵消与追溯阻断策略在
## `scripts/rules/series/zoc.gd`，`works/third-winter/rules/supply_position.gd` 与
## `works/.../campaign_supply.gd` 只保留薄委托，不再持有第二份投射判定。

const SeriesZoc := preload("res://scripts/rules/series/zoc.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const SupplyPosition := preload("res://works/third-winter/rules/supply_position.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")

const SERIES_PATH := "res://scripts/rules/series/zoc.gd"
const POSITION_PATH := "res://works/third-winter/rules/supply_position.gd"
const DNIPER_PATH := "res://works/third-winter/rules/campaign_supply.gd"


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_projection(expect)
	_test_enemy_sets(expect)
	_test_policy(expect)
	_test_negation_debt(expect)
	_test_work_delegates(expect)


## 条款登记与模块位置：Godot 先落地的机制走 ruleset.gd 的 CLAUSES，不冒充两侧能力点。
static func _test_registration(expect: Callable) -> void:
	var clause: Dictionary = SeriesRules.clause("ground.zoc")
	expect.call(not clause.is_empty(), "规则集登记地面 ZOC 条款")
	expect.call(str(clause.get("source", "")) == "OCS v4.3 §4.5a", "ZOC 条款指向 OCS v4.3 §4.5a")
	expect.call(not str(clause.get("window", "")).is_empty(), "ZOC 条款登记启用窗口")
	expect.call(SeriesRules.RULES.has("ground.zoc"), "通规 ground.zoc 已在 L1 登记为能力点")
	var source := FileAccess.get_file_as_string(SERIES_PATH)
	expect.call(source.contains("OCS v4.3 §4.5a"), "通规 ZOC 模块注明条款来源")


## 4.5a：战斗面、可攻击、有补给且非 DG／预备／移动面的单位投射 ZOC。
static func _test_projection(expect: Callable) -> void:
	expect.call(SeriesZoc.projects_zoc(_unit()), "战斗面可攻击且有补给的敌军投射 ZOC")
	expect.call(SeriesZoc.projects_zoc(_unit({}, true)), "省略 mode 时按战斗面处理")
	expect.call(not SeriesZoc.projects_zoc(_unit({"attackCapable": false})), "不可攻击的单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"outOfSupply": true})), "断补单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"moveMode": true})), "移动面单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"mode": "move"})), "移动模式单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"mode": "strat"})), "战略模式单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"reserve": "marker:reserve"})), "有身份的预备标记也停止投射 ZOC")
	expect.call(SeriesZoc.projects_zoc(_unit({"reserve": false})), "显式 false 表示没有预备标记")
	var hq := {"combat": true, "side": "axis", "hex": "s1.01", "headquarters": {}}
	var data := {"deployment": {"controlSites": [], "frontControl": {}},
		"view": {"firstTurn": {"ground": "dry"}, "supplySources": {},
			"mapGraph": {"neighbors": {"s1.01": ["s1.02"], "s1.02": ["s1.01"]},
				"edges": {"s1.01|s1.02": {"rail": "single"}}}}}
	expect.call(SupplyPosition.position({"hq": hq}, {}, "axis", data).detrainableFacilities.has("s1.01"),
		"08 铁路旁的普通战斗面 HQ 可卸载")
	hq["reserve"] = "marker:reserve"
	expect.call(SupplyPosition.position({"hq": hq}, {}, "axis", data).detrainableFacilities.is_empty(),
		"08 HQ 带字符串预备标记时不能作为卸载点")
	expect.call(not SeriesZoc.projects_zoc(_unit({"disorganized": true})), "混乱单位不投射 ZOC")
	expect.call(not SeriesZoc.projects_zoc(_unit({"reserve": true})), "预备单位不投射 ZOC")


## 敌方 ZOC 只由敌方战斗单位投射；友军格从原始 ZOC 中抵消。
static func _test_enemy_sets(expect: Callable) -> void:
	var neighbors := {"s1.01": ["s1.02", "s2.01"], "s2.02": ["s2.01"], "s3.03": ["s3.04"]}
	var units := {
		"enemy": _unit({"hex": "s1.01", "side": "soviet"}),
		"friendly": _unit({"hex": "s2.02", "side": "axis"}),
		"noncombat": _unit({"hex": "s3.03", "side": "soviet", "combat": false}),
		"reserve": _unit({"hex": "s3.03", "side": "soviet", "reserve": true}),
	}
	var raw := SeriesZoc.enemy_zoc(units, "axis", neighbors)
	expect.call(raw == ["s1.02", "s2.01"], "敌方 ZOC 只收敌战斗单位的相邻格")
	var cleared := SeriesZoc.unnegated(raw, {"s1.02": true})
	expect.call(cleared == ["s2.01"], "友军占领格抵消该格 ZOC")
	expect.call(SeriesZoc.unnegated([], {"s1.02": true}).is_empty(), "无原始 ZOC 时抵消集为空")


## 4.5a-B/D：铁路运输、转换、海运与预备模式不受 ZOC 阻断；卡车侧动作可被抵消。
static func _test_policy(expect: Callable) -> void:
	expect.call(not SeriesZoc.zoc_affects("truckMovement", false, false), "无原始 ZOC 时不阻断")
	for action: String in ["railTransport", "railConversion", "shipping", "reserveMode",
			"stratMode", "stratMovement", "rebuild", "retreat"]:
		expect.call(SeriesZoc.zoc_affects(action, true, true), "%s 不受 ZOC 抵消影响" % action)
	for action: String in ["truckMovement", "truckSupply", "railSupply", "portSupply", "aircraftRefit"]:
		expect.call(not SeriesZoc.zoc_affects(action, true, true), "%s 在未抵消 ZOC 中受阻" % action)
		expect.call(SeriesZoc.zoc_affects(action, true, false), "%s 在已抵消 ZOC 中放行" % action)


## 4.5b：抵消记在单位上——借道时在场的战斗单位成为承诺者，承诺到本阶段结束；
## 敌方 ZOC 中途消失不提前解锁，新调进格的单位也不能替原承诺者解套。
static func _test_negation_debt(expect: Callable) -> void:
	var neighbors := {"s2.01": ["s1.01", "s2.02", "s3.01"], "s2.02": ["s2.01", "s2.03", "s1.02"],
		"s2.03": ["s2.02"]}
	var units := {
		"enemy": _unit({"hex": "s2.01", "side": "soviet"}),
		"mover": _unit({"hex": "s2.03", "side": "axis"}),
		"bearer": _unit({"hex": "s2.02", "side": "axis"}),
	}
	var raw := SeriesZoc.enemy_zoc(units, "axis", neighbors)
	expect.call(raw == ["s1.01", "s2.02", "s3.01"], "4.5b 敌单位在 s2.01 把 ZOC 投到邻格")
	var start_only := SeriesZoc.negated_entries(["s2.02", "s2.03"], raw, units, "axis", "mover")
	expect.call(start_only.is_empty(), "4.5b 起点格不算抵消")
	expect.call(SeriesZoc.negated_entries(["s2.03", "s2.02"], raw, units, "axis", "mover").is_empty(),
		"4.5b 停在 ZOC 格本身不需要抵消")
	var through := SeriesZoc.negated_entries(["s2.03", "s2.02", "s2.01"], raw, units, "axis", "mover")
	expect.call(through.size() == 1 and str(through[0].get("hex", "")) == "s2.02",
		"4.5b 穿过有友方战斗单位的 ZOC 格记一笔承诺")
	expect.call((through[0].get("units", []) as Array) == ["bearer"],
		"4.5b 承诺者是借道时在场的战斗单位")
	expect.call(SeriesZoc.negation_locked(through, units, "axis", "bearer"),
		"4.5b 承诺者被锁到本阶段结束")
	expect.call(SeriesZoc.negation_locked(["s2.02"], units, "axis", "bearer"),
		"4.5b 旧格式账本按整格战斗单位兜底")
	units["relay"] = _unit({"hex": "s2.02", "side": "axis"})
	expect.call(SeriesZoc.negation_locked(through, units, "axis", "bearer"),
		"4.5b 新调进格的单位不能替原承诺者解套")
	expect.call(not SeriesZoc.negation_locked(through, units, "axis", "relay"),
		"4.5b 不在承诺名单里的单位不受锁")
	var pair := SeriesZoc.negated_entries(["s2.03", "s2.02", "s2.01"], raw, units, "axis", "mover")
	expect.call((pair[0].get("units", []) as Array) == ["bearer", "relay"],
		"4.5b 借道时在场的两枚战斗单位都记进承诺名单")
	expect.call(not SeriesZoc.negation_locked(pair, units, "axis", "bearer"),
		"4.5b 还有另一名承诺者顶着时可以先走")
	var noncombat := {"noncombat": _unit({"hex": "s2.02", "side": "axis", "combat": false})}
	expect.call(not SeriesZoc.negation_locked(through, noncombat, "axis", "noncombat"),
		"4.5b 非战斗单位不承担抵消承诺")

## 作品层只剩委托：常量与判定都从通规模块来，不保留第二份实现。
static func _test_work_delegates(expect: Callable) -> void:
	var unit := _unit()
	expect.call(SupplyPosition.projects_zoc(unit) == SeriesZoc.projects_zoc(unit),
		"08 补给态势委托通规 ZOC 投射")
	expect.call(CampaignSupply.projects_zoc(unit) == SeriesZoc.projects_zoc(unit),
		"01 补给态势委托通规 ZOC 投射")
	var neighbors := {"s1.01": ["s1.02"]}
	var units := {"enemy": _unit({"hex": "s1.01", "side": "soviet"})}
	var data := {"view": {"mapGraph": {"neighbors": neighbors}}}
	expect.call(SupplyPosition.enemy_zoc(units, "axis", data) == SeriesZoc.enemy_zoc(units, "axis", neighbors),
		"08 敌方 ZOC 委托通规判定")
	for action: String in ["truckMovement", "railTransport", "reserveMode"]:
		for negated: bool in [true, false]:
			expect.call(SupplyPosition.zoc_affects(action, true, negated)
				== SeriesZoc.zoc_affects(action, true, negated), "08 ZOC 阻断策略委托通规 · %s" % action)
	var position_source := FileAccess.get_file_as_string(POSITION_PATH)
	expect.call(position_source.contains("res://scripts/rules/series/zoc.gd"),
		"08 补给态势引用通规 ZOC 模块")
	expect.call(not position_source.contains("const NEGATION_EXEMPT") \
		and not position_source.contains("const NON_COMBAT_ACTIONS"),
		"08 补给态势不再保留 ZOC 豁免常量")
	var dnieper_source := FileAccess.get_file_as_string(DNIPER_PATH)
	expect.call(dnieper_source.contains("res://scripts/rules/series/zoc.gd"),
		"01 补给态势引用通规 ZOC 模块")


static func _unit(overrides := {}, default_mode := false) -> Dictionary:
	var unit := {"side": "soviet", "hex": "s1.01", "combat": true, "attackCapable": true}
	if not default_mode:
		unit["mode"] = "combat"
	unit.merge(overrides, true)
	return unit
