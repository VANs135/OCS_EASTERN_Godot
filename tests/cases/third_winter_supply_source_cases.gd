extends RefCounted

## TTW 3.2b/3.5d：供给阶段要留下“正常抽象 / Kessel / 被喂 / 断补”的来源标记，
## 供 Air Army HQ、RVGK 强制放出与 10 格禁区区分“in-supply”和“只被 Kessel 供给”。

const Supply := preload("res://works/third-winter/rules/campaign_supply.gd")
const Stage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	expect.call(Stage._supply_origin({"fed": ["fed1"]}, "fed1") == "fed", "被 HQ 喂到记 fed")
	expect.call(Stage._supply_origin({"trace": {"u": [{"kind": "self-contained"}]}}, "u")
		== "kessel", "只有 self-contained 记 kessel")
	expect.call(Stage._supply_origin({"trace": {"u": [
		{"kind": "self-contained"}, {"kind": "map", "source": "A"}]}}, "u")
		== "abstract", "同时有正常 trace 优先记 abstract")
	expect.call(Stage._supply_origin({"trace": {"u": []}}, "u") == "", "没有 trace 记空")
	var selected := {"formations": [{"members": ["u"], "selected": "direct:A"}],
		"trace": {"u": [{"kind": "direct", "source": "A"},
		{"kind": "self-contained"}]}}
	expect.call(Stage._supply_origin(selected, "u") == "abstract",
		"按编队选中锚点过滤，正常 trace 仍算 abstract")

	var normal := {"opening": {"units": {"u": {"side": "axis", "combat": true}}}}
	expect.call(Supply.has_abstract_supply(normal, "u"), "无标记旧状态按正常补给")
	expect.call(not Supply.kessel_supplied(normal, "u"), "无标记不算 Kessel 供给")
	var out := {"opening": {"units": {"u": {"outOfSupply": true}}}}
	expect.call(not Supply.has_abstract_supply(out, "u"), "断补不提供抽象补给")
	expect.call(Supply.not_kessel_supplied(out, "u"), "断补仍不是 Kessel 供给")
	var kessel := {"opening": {"units": {"u": {"supplySource": "kessel", "kesselSupplied": true}}}}
	expect.call(not Supply.has_abstract_supply(kessel, "u"), "Kessel 供给不算抽象补给")
	expect.call(Supply.kessel_supplied(kessel, "u"), "Kessel 标记可识别")
	expect.call(not Supply.not_kessel_supplied(kessel, "u"), "Kessel 单位不满足 not_kessel")
	var kessel_hq := {"opening": {"units": {"h": {"hqKind": "kessel",
		"headquarters": {"kessel": true}, "supplySource": "kessel-hq"}}}}
	expect.call(Supply.is_kessel_hq(kessel_hq.opening.units["h"]), "Kessel HQ 识别")
	expect.call(not Supply.has_abstract_supply(kessel_hq, "h"), "Kessel HQ 不提供抽象补给")
	expect.call(Supply.not_kessel_supplied(kessel_hq, "h"), "Kessel HQ 自身不算被 Kessel 供给")
	var fed := {"opening": {"units": {"u": {"supplySource": "fed"}}}}
	expect.call(not Supply.has_abstract_supply(fed, "u"), "被 HQ 喂到不算抽象补给")
