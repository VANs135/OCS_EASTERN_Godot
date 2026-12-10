extends RefCounted

## 条款：§3.0–§3.6f（单位与标记的数据模型）、§4.4（可攻击单位）、§4.6（团级当量）、§4.7b（运输当量减半）
## 三层共用的单位字段词表：键名与取值在这一处固定，作品数据包按此供数。
## 只读不写：本模块不判定战斗、不结算损失，只回答"这枚算子是什么、有哪些面、算几个 RE"。

## 条文要点（逐条对过 OCSv43_Rules_CN.pdf）：
##   §3.0  单位和标记：地面单位分战斗/非战斗两类，另有舰船、飞机与标记。
##   §3.1a 移动类型由底色表示（步行/轮式/履带），字段 `mobility`。
##   §3.1d 行动值下方带黄点的单位不可被重建（13.5c）。
##   §3.2  战斗单位＝所有拥有战斗值的地面单位；两面是不同的模式（5.0）。
##   §3.2a 战斗类别看单位符号底色：装甲/机械化/其他。
##   §3.2b 战斗值在括号内的单位没有可攻击能力（4.4），只能防御。
##   §3.2c 行动值 AR 0–5，模式可把它降到负值。
##   §3.2d 多军力单位印有 RE，损失会同时降战斗值与规模（9.11d）。
##   §3.2e 系列特殊单位：指挥部(13.1)、轨道修理(13.3g)、火炮(13.4)、补员(13.5)、工程兵(13.8)、拆分(20.0)。
##   §3.2f 独立单位＝不属于多单位编队、也不是多军力单位（影响 12.5e 燃料补给）。
##   §3.3  非战斗单位五类：港口、空军基地、环形工事、运输点数、补给点数。
##   §3.4  舰船；§3.5 飞机；§3.6a–f 标记（补给/模式/天气/回合阶段/军力损失/编队）。
##   §4.4  可攻击单位：战斗值带括号、战略模式、预备模式都不算。
##   §4.6  多军力单位 RE＝印刷值；营 1/2；补员与连 1/4；其余 1（作品可有例外）。
##   §4.7b 移动模式印刷 MA 为 1–6 的步行单位，运输当量减半。

const Modes := preload("res://scripts/rules/series/modes.gd")


## 战斗类别（§3.2a）；规范词表与 TTW 数据、combat_terrain.class_index 同口径。
## 旧数据/旧测试若写 armored/mechanized，读入时归一化，不改变盘面值。
const CLASSES := ["armor", "mech", "other"]
const CLASS_ALIASES := {"armored": "armor", "mechanized": "mech"}
## §3.1a — 移动类型只有三种：徒步 leg、轮式 wheel、履带 track。
## 旧数据里的 truck 是轮式卡车 MP 的写法，halftrack 是履带化半摩托化的写法；
## 读入时归一化，新数据与新代码只写规范值。
const MOBILITIES := ["leg", "wheel", "track"]
const MOBILITY_ALIASES := {"truck": "wheel", "halftrack": "track",
	"wheeled": "wheel", "tracked": "track"}
## 非战斗单位五类（§3.3）。
const NONCOMBAT_KINDS := ["port", "airbase", "fortification", "transport-points", "supply-points"]
## definition 前缀 → §3.3 类别名。
const NONCOMBAT_PREFIXES := {
	"port": "port",
	"airbase": "airbase",
	"fort": "fortification",
	"fortification": "fortification",
	"transport": "transport-points",
	"supply": "supply-points",
}
## 标记类别（§3.6a–f）。
const MARKER_KINDS := ["supply", "mode", "weather", "turn-phase", "step-loss", "formation"]
## 特殊单位（§3.2e）与它在作品数据里的标志键。
const SPECIAL_FLAGS := {
	"headquarters": "headquarters",
	"rail-repair": "railRepair",
	"artillery": "artillery",
	"replacement": "replacement",
	"engineer": "engineer",
	"breakdown": "breakdown",
}


## `land:id:1723` → `land`；没有冒号返回空串。
static func kind_of(unit: Dictionary) -> String:
	var definition := str(unit.get("definition", ""))
	var parts := definition.split(":")
	return parts[0] if parts.size() >= 2 else ""


## §3.1a — 移动类型只有 leg / wheel / track；旧词只作读入别名。
static func normalize_mobility(value: Variant) -> String:
	var raw := str(value).strip_edges().to_lower()
	return str(MOBILITY_ALIASES.get(raw, raw))


## §3.1a — 单位移动类型，读入时就归一化。
static func mobility_of(unit: Dictionary) -> String:
	return normalize_mobility(unit.get("mobility", ""))


## §12.5a — 使用 Truck MP 或 Tracked MP 的战斗单位需要燃料；规范化为 wheel/track。
static func is_fuel_mobility(value: Variant) -> bool:
	return normalize_mobility(value) in ["wheel", "track"]


## §3.1 — 移动力上限（印刷 MA）；缺省 0。
static func allowance_of(unit: Dictionary) -> int:
	return int(unit.get("allowance", 0))


## §3.1d — 行动值下方带黄点的单位不可被重建（13.5c），数据里用 `noRebuild` 标。
static func rebuildable(unit: Dictionary) -> bool:
	return unit.get("noRebuild", false) != true


## §3.2 — 是否战斗单位：有战斗值即可；非战斗单位一律 false。
static func is_combat_unit(unit: Dictionary) -> bool:
	if not noncombat_kind(unit).is_empty():
		return false
	return unit.get("combat", false) == true


## §3.2a — 战斗类别，未知按 other；兼容旧词 armored/mechanized。
static func combat_class(unit: Dictionary) -> String:
	var value := str(unit.get("combatClass", "other"))
	value = str(CLASS_ALIASES.get(value, value))
	return value if CLASSES.has(value) else "other"


## §3.2b/§4.4 — 可攻击单位：战斗值带括号、战略模式、预备模式都不算可攻击。
## `attackCapable` 是作品把这三条折算后的结论；括号标志仍单独尊重。
static func attackable(unit: Dictionary) -> bool:
	if unit.get("strengthBracketed", false) == true:
		return false
	if Modes.is_strategic(unit) or unit.get("mode") == "reserve":
		return false
	return unit.get("attackCapable", false) == true


## §3.2c — 印刷行动值（0–5）；模式造成的负值是运行时修正，不在印刷值里。
static func printed_rating(unit: Dictionary) -> int:
	return int(unit.get("actionRating", 0))


## §3.2d — 印刷团级当量；非多军力单位可能没有或为 0。
static func printed_re(unit: Dictionary) -> float:
	return float(unit.get("printedRe", 0.0))


## §4.6 — 没有印刷 RE 时的类别折算：营 1/2、补员与连 1/4、其余 1。
## `sizeClass` 取 `battalion` / `company` / `replacement` / 其他。
static func re_by_class(size_class: String) -> float:
	match size_class:
		"battalion":
			return 0.5
		"company", "replacement":
			return 0.25
	return 1.0


## §4.6 — 该单位的 RE：有印刷值就用印刷值，否则按类别折算。
static func re_of(unit: Dictionary) -> float:
	var printed := printed_re(unit)
	if printed > 0:
		return printed
	return re_by_class(str(unit.get("sizeClass", "")))


## §4.7b — 运输当量：移动模式印刷 MA 为 1–6 的步行单位减半，其余等于 RE。
static func transport_equivalent(unit: Dictionary) -> float:
	var half := mobility_of(unit) == "leg" \
		and allowance_of(unit) >= 1 and allowance_of(unit) <= 6
	return re_of(unit) / 2.0 if half else re_of(unit)


## §3.1c/§3.2f — 独立单位：既不在多单位编队，也不是多军力单位。编队归属由 `formation`（上级番号）给出。
static func independent(unit: Dictionary) -> bool:
	if not str(unit.get("formation", "")).is_empty():
		return false
	return printed_re(unit) <= 1.0


## §3.2e — 特殊单位类别列表（可能多个）；都不是返回空数组。
static func special_kinds(unit: Dictionary) -> Array:
	var out: Array = []
	for name: String in SPECIAL_FLAGS.keys():
		if unit.get(str(SPECIAL_FLAGS[name]), null) != null:
			out.append(name)
	return out


## §3.3/§3.3a/§3.3b/§3.3c — 非战斗单位的五类归类：补给点数(SP)、运输点数、港口、空军基地、环形工事；不是非战斗单位返回空串。
## definition 前缀与规则书类别名的对应：transport → 运输点数，supply → 补给点数。
static func noncombat_kind(unit: Dictionary) -> String:
	var declared := str(unit.get("type", ""))
	if NONCOMBAT_KINDS.has(declared):
		return declared
	var mapped := str(NONCOMBAT_PREFIXES.get(kind_of(unit), ""))
	return mapped


## §3.6a–f — 标记类别（补给/模式/天气/回合阶段/军力损失 step-loss/编队）；未知返回空串。
static func marker_kind(marker: Dictionary) -> String:
	var value := str(marker.get("kind", ""))
	return value if MARKER_KINDS.has(value) else ""


## 形状校验：返回 {ok, violations:[{path, rule, detail}]}。
## 只校 L1 依赖的那一层：字段名与取值类型，不校作品私有的语义字段。
static func validate(unit: Variant) -> Dictionary:
	var violations: Array = []
	if not unit is Dictionary:
		return _report([{"path": "unit", "rule": "unit", "detail": "单位必须是字典"}])
	for key: String in ["side", "definition"]:
		if str(unit.get(key, "")).strip_edges().is_empty():
			violations.append({"path": key, "rule": "unit", "detail": "缺少 %s" % key})
	if unit.has("combat") and not unit["combat"] is bool:
		violations.append({"path": "combat", "rule": "unit", "detail": "combat 必须是布尔"})
	if unit.has("allowance") and not (unit["allowance"] is int or unit["allowance"] is float):
		violations.append({"path": "allowance", "rule": "unit", "detail": "allowance 必须是数字"})
	if unit.has("mobility") and not unit["mobility"] is String:
		violations.append({"path": "mobility", "rule": "unit", "detail": "mobility 必须是字符串"})
	elif unit.has("mobility"):
		var normalized_mobility := normalize_mobility(unit["mobility"])
		if not normalized_mobility.is_empty() and not MOBILITIES.has(normalized_mobility):
			violations.append({"path": "mobility", "rule": "unit",
				"detail": "mobility 应为 leg/wheel/track（兼容旧词 truck/halftrack）"})
	if unit.has("combatClass"):
		var raw_class := str(unit["combatClass"])
		var normalized := str(CLASS_ALIASES.get(raw_class, raw_class))
		if not CLASSES.has(normalized):
			violations.append({"path": "combatClass", "rule": "unit",
				"detail": "combatClass 应为 armor/mech/other（兼容 armored/mechanized）"})
	if unit.has("printedRe") and float(unit["printedRe"]) < 0:
		violations.append({"path": "printedRe", "rule": "unit", "detail": "printedRe 不能为负"})
	if unit.has("actionRating") and not (unit["actionRating"] is int or unit["actionRating"] is float):
		violations.append({"path": "actionRating", "rule": "unit", "detail": "actionRating 必须是数字"})
	if not kind_of(unit).is_empty() and kind_of(unit).contains(" "):
		violations.append({"path": "definition", "rule": "unit", "detail": "definition 前缀不能含空格"})
	return _report(violations)


static func _report(violations: Array) -> Dictionary:
	return {"ok": violations.is_empty(), "violations": violations}
