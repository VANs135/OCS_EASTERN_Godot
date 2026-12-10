extends RefCounted

## 条款：§3.0–§3.6f、§4.4、§4.6、§4.7b — 单位字段词表用例。
## 样例取自第三冬 08 实库的真实字段（`land`/`hq`/`transport` 三类），不另造键名。

const Units := preload("res://scripts/rules/series/contracts/unit_model.gd")

const INFANTRY := {"side": "soviet", "combat": true, "allowance": 3, "mobility": "leg",
	"definition": "land:id:1723", "printedRe": 1, "actionRating": 2, "strength": 3,
	"combatClass": "other", "attackCapable": true, "stepsLost": 0}
const ARMOR := {"side": "axis", "combat": true, "allowance": 6, "mobility": "track",
	"definition": "land:id:3011", "printedRe": 2, "actionRating": 4, "strength": 8,
	"combatClass": "armored", "attackCapable": true}
const HQ := {"side": "axis", "combat": true, "allowance": 0, "mobility": "leg",
	"definition": "hq:id:4151", "printedRe": 1, "actionRating": 0, "strength": 2,
	"combatClass": "other", "attackCapable": false,
	"headquarters": {"throwRange": 2, "mobility": "leg", "kessel": true}}
const TRANSPORT_POINTS := {"side": "axis", "combat": false, "allowance": 45, "mobility": "wheel",
	"definition": "transport:id:tp_003", "printedRe": 0, "actionRating": 0, "strength": 0,
	"combatClass": "other", "attackCapable": false}


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	_test_basics(expect)
	_test_classes(expect)
	_test_re(expect)
	_test_special(expect)
	_test_markers(expect)
	_test_validate(expect)


static func _test_basics(expect: Callable) -> void:
	expect.call(Units.kind_of(INFANTRY) == "land", "definition 前缀就是类型")
	expect.call(Units.kind_of({"definition": "nocolon"}) == "", "没有冒号就认不出类型")
	expect.call(Units.mobility_of(INFANTRY) == "leg", "步行单位读 mobility")
	expect.call(Units.normalize_mobility("truck") == "wheel", "旧词 truck 归一为轮式")
	expect.call(Units.normalize_mobility("halftrack") == "track", "旧词 halftrack 归一为履带")
	expect.call(Units.allowance_of(ARMOR) == 6, "印刷 MA 原样读")
	expect.call(Units.allowance_of({}) == 0, "缺 MA 按 0")
	expect.call(Units.rebuildable(INFANTRY), "默认可重建")
	expect.call(not Units.rebuildable({"side": "axis", "noRebuild": true}), "黄点单位不可重建")
	expect.call(Units.is_combat_unit(INFANTRY), "有战斗值就是战斗单位")
	expect.call(Units.is_combat_unit(HQ), "指挥部算战斗单位")
	expect.call(not Units.is_combat_unit(TRANSPORT_POINTS), "运输点数不是战斗单位")


static func _test_classes(expect: Callable) -> void:
	expect.call(Units.combat_class(ARMOR) == "armor", "装甲类别归一为 armor")
	expect.call(Units.combat_class({"combatClass": "armored"}) == "armor", "旧词 armored 兼容为 armor")
	expect.call(Units.combat_class({"combatClass": "mech"}) == "mech", "机械化类别原样读")
	expect.call(Units.combat_class({"combatClass": "foo"}) == "other", "未知类别归其他")
	expect.call(Units.attackable(INFANTRY), "普通战斗单位可攻击")
	expect.call(Units.attackable(HQ) == false, "指挥部 arrow 由 attackCapable 决定")
	expect.call(not Units.attackable({"combat": true, "attackCapable": true, "strengthBracketed": true}),
		"括号战斗值不可攻击")
	expect.call(not Units.attackable({"combat": true, "attackCapable": true, "mode": "strat"}),
		"战略模式不可攻击")
	expect.call(not Units.attackable({"combat": true, "attackCapable": true, "mode": "reserve"}),
		"预备模式不可攻击")
	expect.call(Units.printed_rating(ARMOR) == 4, "AR 读印刷值")


static func _test_re(expect: Callable) -> void:
	expect.call(Units.re_by_class("battalion") == 0.5, "营级 1/2 RE")
	expect.call(Units.re_by_class("company") == 0.25, "连级 1/4 RE")
	expect.call(Units.re_by_class("replacement") == 0.25, "补员单位 1/4 RE")
	expect.call(Units.re_by_class("") == 1.0, "其他规模算 1 RE")
	expect.call(Units.re_of(ARMOR) == 2.0, "多军力单位用印刷 RE")
	expect.call(Units.re_of({"printedRe": 0, "sizeClass": "battalion"}) == 0.5, "没印刷值就按类别折算")
	expect.call(Units.transport_equivalent(INFANTRY) == 0.5, "步行 MA 3 的 1RE 单位运输当量减半")
	expect.call(Units.transport_equivalent(ARMOR) == 2.0, "履带单位不减半")
	expect.call(Units.transport_equivalent({"mobility": "leg", "allowance": 7, "printedRe": 1}) == 1.0,
		"步行 MA 大于 6 不减半")
	expect.call(Units.transport_equivalent({"mobility": "leg", "allowance": 0, "printedRe": 0,
		"sizeClass": "company"}) == 0.25, "MA 0 不减半，按类别 1/4")
	expect.call(Units.independent({"combat": true, "printedRe": 1}), "单枚 1RE 单位是独立单位")
	expect.call(not Units.independent(ARMOR), "2RE 单位不是独立单位")
	expect.call(not Units.independent({"combat": true, "printedRe": 1, "formation": "3rd Army"}),
		"编队内单位不是独立单位")


static func _test_special(expect: Callable) -> void:
	var kinds: Array = Units.special_kinds(HQ)
	expect.call(kinds.has("headquarters"), "指挥部是 §3.2e 特殊单位")
	expect.call(Units.special_kinds(INFANTRY).is_empty(), "普通步兵没有特殊类别")
	var many: Array = Units.special_kinds({"headquarters": {}, "engineer": true})
	expect.call(many.size() == 2, "可同时带多个特殊类别")
	expect.call(Units.special_kinds({"railRepair": true}).has("rail-repair"), "轨道修理单位认 railRepair")
	expect.call(Units.noncombat_kind(TRANSPORT_POINTS) == "transport-points", "运输点数归非战斗单位")


static func _test_markers(expect: Callable) -> void:
	expect.call(Units.marker_kind({"kind": "supply"}) == "supply", "补给标记")
	expect.call(Units.marker_kind({"kind": "mode"}) == "mode", "模式标记")
	expect.call(Units.marker_kind({"kind": "weather"}) == "weather", "天气标记")
	expect.call(Units.marker_kind({"kind": "turn-phase"}) == "turn-phase", "回合阶段标记")
	expect.call(Units.marker_kind({"kind": "step-loss"}) == "step-loss", "军力损失标记")
	expect.call(Units.marker_kind({"kind": "formation"}) == "formation", "编队标记")
	expect.call(Units.marker_kind({"kind": "bogus"}) == "", "未知标记类别返回空串")


static func _test_validate(expect: Callable) -> void:
	expect.call(Units.validate(INFANTRY).ok, "实库形状通过校验")
	expect.call(Units.validate({"side":"axis","definition":"land:id:1","mobility":"truck"}).ok,
		"旧词 truck 仍通过形状校验")
	expect.call(Units.validate({"side": "axis", "definition": "land:id:1", "combatClass": "armored"}).ok,
		"旧词 armored 仍通过校验")
	expect.call(not Units.validate("x").ok, "单位必须是字典")
	var no_side: Dictionary = Units.validate({"definition": "land:id:1"})
	expect.call(not no_side.ok and str(no_side.violations[0].path) == "side", "缺 side 被拒")
	var bad_class: Dictionary = Units.validate({"side": "axis", "definition": "land:id:1",
		"combatClass": "cavalry"})
	expect.call(not bad_class.ok and str(bad_class.violations[0].path) == "combatClass",
		"战斗类别必须是三类之一")
	var negative_re: Dictionary = Units.validate({"side": "axis", "definition": "land:id:1", "printedRe": -1})
	expect.call(not negative_re.ok and str(negative_re.violations[0].path) == "printedRe",
		"印刷 RE 不能为负")
	var bad_allowance: Dictionary = Units.validate({"side": "axis", "definition": "land:id:1",
		"allowance": "six"})
	expect.call(not bad_allowance.ok and str(bad_allowance.violations[0].path) == "allowance",
		"MA 必须是数字")
