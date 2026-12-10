extends RefCounted

## 条款：§16.0a–h 环形工事、§13.8a/c/d 工程能力、§13.3b/c 火车运量与卸货格、§13.3g 铁路修理单位。
## 只校验数值与资格；哪一格有环形工事、库存与盘面状态由作品层给。

const Fort := preload("res://scripts/rules/series/fortification.gd")
const Eng := preload("res://scripts/rules/series/engineering.gd")
const Rail := preload("res://scripts/rules/series/rail_transport.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_registration(expect)
	_test_build_and_reduce(expect)
	_test_combat_effects(expect)
	_test_stacking(expect)
	_test_engineering(expect)
	_test_rail(expect)


static func _test_registration(expect: Callable) -> void:
	expect.call(SeriesRules.RULES.has("fortification"), "fortification 已是 L1 能力点")
	expect.call(str(SeriesRules.RULES["fortification"].get("source", "")).contains("§16.0"),
		"fortification 指向 §16.0")
	var eng := FileAccess.get_file_as_string("res://scripts/rules/series/engineering.gd")
	expect.call(eng.contains("§13.8a") and eng.contains("§13.8c") and eng.contains("§13.8d"),
		"工程模块注明 §13.8a/c/d")
	expect.call(FileAccess.get_file_as_string("res://scripts/rules/series/rail_transport.gd").contains("§13.3c"),
		"铁路模块注明 §13.3c")


static func _test_build_and_reduce(expect: Callable) -> void:
	expect.call(Fort.MAX_LEVEL == 4, "环形工事最高四级")
	expect.call(Fort.can_build(3), "三级还能再加一级")
	expect.call(not Fort.can_build(4), "四级不能超过")
	expect.call(Fort.BUILD_COST == 2, "修建或改进一级 2SP")
	expect.call(Fort.build_ok("movement", true, false, false, true, 2.0), "战斗模式 1RE 不动可以修")
	expect.call(not Fort.build_ok("movement", true, true, false, true, 2.0), "移动过的单位不能修")
	expect.call(not Fort.build_ok("exploit", true, false, false, true, 2.0), "进击阶段不能修")
	expect.call(not Fort.build_ok("movement", true, false, false, true, 1.0), "SP 不足不能修")
	expect.call(Fort.build_ok("movement", false, false, true, false, 2.0), "工程单位不看模式与移动")
	expect.call(Fort.reduce_ok("movement", true, false, false, true), "战斗模式 1RE 不动可以缩")
	expect.call(not Fort.reduce_ok("reaction", true, false, false, true), "反应阶段不能缩")
	expect.call(Fort.reduce_ok("movement", false, false, true, false), "工程单位可以缩")
	expect.call(Fort.level_after_reduce(3) == 2, "三级缩到二级")
	expect.call(Fort.level_after_reduce(1) == 0, "一级再缩即移除")


static func _test_combat_effects(expect: Callable) -> void:
	expect.call(Fort.combat_drm(3) == -3, "三级环形工事防御掷骰 -3")
	expect.call(Fort.combat_drm(0) == 0, "无环形工事无修正")
	expect.call(Fort.surprise_drm(3) == -1, "环形工事对奇袭固定 -1")
	expect.call(Fort.surprise_drm(1) == -1, "一级环形工事同样 -1")
	expect.call(Fort.surprise_drm(0) == 0, "无环形工事不改奇袭")
	expect.call(Fort.grants_heavy_at(1), "有环形工事的格给重型反坦克")
	expect.call(not Fort.grants_heavy_at(0), "无环形工事不给重型反坦克")
	expect.call(Fort.survives_combat(), "战斗与轰炸不缩减环形工事")


static func _test_stacking(expect: Callable) -> void:
	expect.call(Fort.may_place(0), "空格可以修环形工事")
	expect.call(not Fort.may_place(1), "一格只能一个环形工事")
	expect.call(Fort.reserve_can_stay(0), "无环形工事时预备单位可留在格内")
	expect.call(not Fort.reserve_can_stay(2), "阶段末预备不可留在环形工事内")
	expect.call(not Fort.is_mobile(), "环形工事不可移动")
	expect.call(not Fort.needs_supply(), "环形工事从不需要补给")
	expect.call(not Fort.is_combat_unit(), "环形工事是非战斗单位")


static func _test_engineering(expect: Callable) -> void:
	expect.call(Eng.engineering_ok(true, false), "战斗模式具工程能力")
	expect.call(Eng.engineering_ok(false, true), "DG 朝战斗面具工程能力")
	expect.call(not Eng.engineering_ok(false, false), "DG 朝移动面不具工程能力")
	expect.call(Eng.can_create_train_unload(true), "指挥部可造火车卸货格")
	expect.call(not Eng.can_create_train_unload(false), "工程兵不能造火车卸货格")
	expect.call(not Eng.train_unload_survives_switch(false), "失工程能力后卸货格失效")
	expect.call(Eng.build_radius() == 2, "建造半径两格")
	expect.call(Eng.build_task_ok("movement", true, false), "移动阶段未移动可以建造")
	expect.call(not Eng.build_task_ok("movement", true, true), "本阶段移动过不能建造")
	expect.call(not Eng.build_task_ok("exploit", true, false), "进击阶段不能建造")
	expect.call(Eng.build_range_ok(2.0), "两格步行 MP 内可达")
	expect.call(not Eng.build_range_ok(2.5), "超出两格不可达")
	expect.call(Eng.build_ignores_enemy_zoc(), "建造无视敌方 ZOC")


static func _test_rail(expect: Callable) -> void:
	expect.call(Rail.capacity_usable_in("movement"), "铁路运量只在移动阶段用")
	expect.call(not Rail.capacity_usable_in("reaction"), "反应阶段不能用铁路运量")
	expect.call(not Rail.capacity_carries_over(), "运量不能存到下回合")
	expect.call(Rail.train_unload_ok(true, true, true), "三条件齐备时为卸货格")
	expect.call(not Rail.train_unload_ok(false, true, true), "没有村庄城市港口工程指挥部即非卸货格")
	expect.call(not Rail.train_unload_ok(true, false, true), "未控制即非卸货格")
	expect.call(not Rail.train_unload_ok(true, true, false), "路径有 EZOC 即非卸货格")
	expect.call(Rail.extender_link_counts_for_trace(), "延补连接可算追溯路径")
	expect.call(not Rail.extender_link_counts_for_cargo(), "延补队不能用于移动货物")
	expect.call(Rail.rail_repair_conversions(6.0) == 4, "铁路修理单位每阶段最多转换四格")
	expect.call(Rail.rail_repair_conversions(3.0) == 3, "MA 不足四时取 MA")
	expect.call(not Rail.rail_repair_relay_ok(true), "本阶段刚转换过的格不能接力铁路移动")
	expect.call(Rail.rail_repair_relay_ok(false), "未转换过的格可以正常铁路移动")
	expect.call(not Rail.rail_repair_needs_unload_hex(), "铁路修理单位可在任意铁路格装卸")
