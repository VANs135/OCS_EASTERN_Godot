extends RefCounted

## OCS 通规的版本声明与绑定。盘面、表值和作品例外由各机制提供。

const Result := preload("res://scripts/core/result.gd")
const VERSION := "4.3"
# 版本号用于正式续档，生效规则或选项解析不兼容时须更新。
const IMPLEMENTATION_VERSION := 1
const DATA_KEY := "_activeSeriesRules"

const GROUND_TERRAIN := "ground.terrain-cost"
const GROUND_MODES := "ground.modes"
const GROUND_STACKING := "ground.stacking"
const SUPPLY_TRACE := "supply.trace"
const SUPPLY_ATTRITION := "supply.attrition"
## 以下能力点 2026-12-01 起按"实现已落在 scripts/rules/series"登记（TS 侧已退役，
## 不再以 TS 对外面为准）。仍然只有条款、没有 L1 实现的（如 combat、airdrop）留在 CLAUSES。
const GROUND_ZOC := "ground.zoc"
const OVERRUN := "overrun"
const WEATHER := "weather"
const HQ := "hq"
const ARTILLERY := "artillery"
const BARRAGE_SUPPLY := "barrage.supply"
const BARRAGE_OBSERVATION := "barrage.observation"
const BARRAGE_LIMITS := "barrage.limits"
const BREAKDOWN := "breakdown"
const BREAKOUT := "breakout"
const ENGINEERING := "engineering"
const CONSOLIDATION := "ground.consolidation"
const FORMATION := "formation.splitSources"
const AIRBASE := "airbase.work"
const COMBAT_TERRAIN := "combat.terrain"
const COMBAT_SPECIAL := "combat.special"
const COMBAT_OUTCOME := "combat.outcome"
const SUPPLY_BOARD := "supply.board"
const TRANSPORT_POINTS := "transport.points"
const REPLACEMENT := "replacement"
const REINFORCEMENT := "reinforcement"
const SUPPLY_TRANSPORT := "supply.transport"
const SUPPLY_CAPTURE := "supply.capture"
const SUPPLY_SPECIAL := "supply.special"
const SIMULCAST := "sequence.simulcast"
const VISIBILITY := "visibility.fog"
const RESERVE := "modes.reserve"
const DG := "modes.dg"
const REACTION := "phase.reaction"
const EXPLOITATION := "phase.exploitation"
const GLIDER := "air.glider"
const AIR_MISSION := "air.mission"
const AIR_TRANSPORT := "air.transport"
const ROUNDING := "numbers.rounding"
const PHASE_ORDER := "phase.order"
const AIRBASE_BASE := "airbase.base"
const FORTIFICATION := "fortification"
const AIRCRAFT := "air.aircraft"
const AIR_INTERCEPTION := "air.interception"
const NAVAL_CARRIER := "naval.carrier"
const NAVAL_LANDING := "naval.landing"
const NAVAL_SHIPS := "naval.ships"
const NAVAL_CARRIERS := "naval.carriers"
const NAVAL_COMBAT := "naval.combat"
const NAVAL_LANDING_CRAFT := "naval.landing-craft"
const NAVAL_AMPHIBIOUS := "naval.amphibious"
const NAVAL_BEACH_ASSAULT := "naval.beach-assault"
const NAVAL_PORTS := "naval.ports"
const NAVAL_SEALIFT := "naval.sealift"
const RETREAT := "retreat"

const RULES := {
	AIRBASE_BASE: {
		"source": "OCS v4.3 §15.0a–d、§15.1、§15.2", "window": "空军基地容量、整备费用与次数、防空值、缩减与堆叠",
		"script": preload("res://scripts/rules/series/airbase.gd"),
	},
	FORTIFICATION: {
		"source": "OCS v4.3 §16.0a–§16.0h", "window": "环形工事等级、修建/缩减费用与资格、战斗与奇袭修正、堆叠与生存",
		"script": preload("res://scripts/rules/series/fortification.gd"),
	},
	AIRCRAFT: {
		"source": "OCS v4.3 §14.1a–§14.1d、§14.1f–§14.1g、§14.11", "window": "飞机军力、激活保持、返航回基地、整备与天气、任务阶段、转场与航程",
		"script": preload("res://scripts/rules/series/aircraft.gd"),
	},
	AIR_INTERCEPTION: {
		"source": "OCS v4.3 §14.2b、§14.3d、§14.5、§14.6", "window": "拦截资格与次数、拦截机去留、空战前主动返航、战机扫荡的目标与返航",
		"script": preload("res://scripts/rules/series/air_interception.gd"),
	},
	ROUNDING: {
		"source": "OCS v4.3 §4.1–§4.3", "window": "半进位取整、先合并后取整、修正累乘",
		"script": preload("res://scripts/rules/series/rounding.gd"),
	},	PHASE_ORDER: {
		"source": "OCS v4.3 §2.2（§7.0 反应阶段归属）", "window": "玩家回合八阶段顺序、反应阶段由非阶段玩家执行、清理后换手",
		"script": preload("res://scripts/rules/series/phase_order.gd"),
	},
	RETREAT: {
		"source": "OCS v4.3 §9.12–§9.12g", "window": "完整撤退距离与终点格、第二步 DG 与 ZOC 失序、不可移动单位摧毁、可跟随范围、战斗开始时敌方格禁入、战后推进门槛",
		"script": preload("res://scripts/rules/series/retreat.gd"),
	},
	GROUND_TERRAIN: {
		"source": "OCS v4.3 §6.1d、§6.2", "window": "地面移动、追溯补给",
		"script": preload("res://scripts/rules/series/ground_terrain.gd"),
	},
	GROUND_MODES: {
		"source": "OCS v4.3 §5.4–§5.10、§9.6", "window": "地面移动、战斗与反应",
		"script": preload("res://scripts/rules/series/modes.gd"),
	},
	GROUND_STACKING: {
		"source": "OCS v4.3 §4.8a", "window": "移动阶段末、撤退与进击落点",
		"script": preload("res://scripts/rules/series/stacking.gd"),
	},
	SUPPLY_TRACE: {
		"source": "OCS v4.3 §12.3、§12.6", "window": "补给追溯与 HQ 投送",
		"script": preload("res://scripts/rules/series/supply_network.gd"),
	},
	SUPPLY_ATTRITION: {
		"source": "OCS v4.3 §12.8b–c、Charts p.2", "window": "补给阶段断补损耗",
		"script": preload("res://scripts/rules/series/attrition.gd"),
	},
	NAVAL_SHIPS: {
		"source": "OCS v4.3 §18.1", "window": "海军移动与堆叠",
		"script": preload("res://scripts/rules/series/naval/ships.gd"),
	},
	NAVAL_CARRIERS: {
		"source": "OCS v4.3 §18.2", "window": "航母整备与轰炸限制",
		"script": preload("res://scripts/rules/series/naval/carriers.gd"),
	},
	NAVAL_COMBAT: {
		"source": "OCS v4.3 §18.3", "window": "海军轰炸、反舰与舰船 AA",
		"script": preload("res://scripts/rules/series/naval/combat.gd"),
	},
	NAVAL_LANDING_CRAFT: {
		"source": "OCS v4.3 §18.4", "window": "登陆艇装载、DUKW 与 LST 港口",
		"script": preload("res://scripts/rules/series/naval/landing_craft.gd"),
	},
	NAVAL_AMPHIBIOUS: {
		"source": "OCS v4.3 §18.5", "window": "两栖登陆与 ALT",
		"script": preload("res://scripts/rules/series/naval/amphibious.gd"),
	},
	NAVAL_BEACH_ASSAULT: {
		"source": "OCS v4.3 §18.6", "window": "滩头突击结算",
		"script": preload("res://scripts/rules/series/naval/beach_assault.gd"),
	},
	NAVAL_PORTS: {
		"source": "OCS v4.3 §19.0a–e", "window": "港口容量、伤害、修理与补给源",
		"script": preload("res://scripts/rules/series/naval/ports.gd"),
	},
	NAVAL_SEALIFT: {
		"source": "OCS v4.3 §19.0f", "window": "海运容量与两港限制",
		"script": preload("res://scripts/rules/series/naval/sealift.gd"),
	},
	GROUND_ZOC: {
		"source": "OCS v4.3 §4.5a", "window": "地面移动、补给追溯、撤退与反应",
		"script": preload("res://scripts/rules/series/zoc.gd"),
	},
	OVERRUN: {
		"source": "OCS v4.3 §8.0–§8.1", "window": "地面移动段与反应移动段",
		"script": preload("res://scripts/rules/series/overrun.gd"),
	},
	WEATHER: {
		"source": "OCS v4.3 §17.0a–d", "window": "回合前天气、补给追溯与飞机整备",
		"script": preload("res://scripts/rules/series/weather.gd"),
	},
	HQ: {
		"source": "OCS v4.3 §13.1a–d", "window": "司令部补给投送、投递距离与工程资格",
		"script": preload("res://scripts/rules/series/hq.gd"),
	},
	ARTILLERY: {
		"source": "OCS v4.3 §13.4a–b", "window": "炮兵轰炸资格与括号防御值",
		"script": preload("res://scripts/rules/series/artillery.gd"),
	},
	BARRAGE_SUPPLY: {
		"source": "OCS v4.3 §10.1b", "window": "火炮轰炸的补给消耗",
		"script": preload("res://scripts/rules/series/artillery.gd"),
	},
	BARRAGE_OBSERVATION: {
		"source": "OCS v4.3 §10.0b", "window": "轰炸观察员与无观察员列横移",
		"script": preload("res://scripts/rules/series/barrage.gd"),
	},
	BARRAGE_LIMITS: {
		"source": "OCS v4.3 §10.0e", "window": "每格/每单位每阶段一次、印刷值与阶段门槛",
		"script": preload("res://scripts/rules/series/barrage.gd"),
	},
	BREAKDOWN: {
		"source": "OCS 20.0a–f", "window": "移动开始折分、段末吸收与折分单位资格",
		"script": preload("res://scripts/rules/series/breakdown.gd"),
	},
	BREAKOUT: {
		"source": "OCS v4.3 §12.8e", "window": "补给阶段突围环节",
		"script": preload("res://scripts/rules/series/breakout.gd"),
	},
	ENGINEERING: {
		"source": "OCS v4.3 §13.8b", "window": "普通河流架桥资格",
		"script": preload("res://scripts/rules/series/engineering.gd"),
	},
	CONSOLIDATION: {
		"source": "OCS v4.3 §13.9", "window": "增援阶段重建/合并窗口",
		"script": preload("res://scripts/rules/series/consolidation.gd"),
	},
	FORMATION: {
		"source": "OCS v4.3 §13.7a", "window": "补给阶段编队追溯",
		"script": preload("res://scripts/rules/series/formation.gd"),
	},
	AIRBASE: {
		"source": "OCS v4.3 §15.2–§15.4、§13.8d", "window": "空军基地修建、升级、降级与简易跑道",
		"script": preload("res://scripts/rules/series/airfield_work.gd"),
	},
	COMBAT_TERRAIN: {
		"source": "OCS v4.3 §9.3–§9.4", "window": "地面战斗与突袭的攻防强度",
		"script": preload("res://scripts/rules/series/combat_terrain.gd"),
	},
	COMBAT_SPECIAL: {
		"source": "OCS v4.3 §9.14b、§9.14d–h", "window": "进格特殊战斗、延补队崩溃与空军基地夺取",
		"script": preload("res://scripts/rules/series/special_combat.gd"),
	},
	COMBAT_OUTCOME: {
		"source": "OCS v4.3 §9.10–§9.13b", "window": "结果义务、选项损失折算撤退与进击资格",
		"script": preload("res://scripts/rules/series/combat_outcome.gd"),
	},
	SUPPLY_BOARD: {
		"source": "OCS v4.3 §12.3", "window": "地图图结构装配补给网络棋盘",
		"script": preload("res://scripts/rules/series/supply_board.gd"),
	},
	SUPPLY_TRANSPORT: {
		"source": "OCS v4.3 §12.2", "window": "补给装卸、空运与铁路运输",
		"script": preload("res://scripts/rules/series/supply_transport.gd"),
	},
	SUPPLY_CAPTURE: {
		"source": "OCS v4.3 §9.14b–c、§12.11", "window": "进格夺取敌方补给站与运输点数（夺取表）",
		"script": preload("res://scripts/rules/series/capture.gd"),
	},
	SUPPLY_SPECIAL: {
		"source": "OCS v4.3 §12.9a–c", "window": "非战斗单位、指挥部与空军基地整备的补给需求",
		"script": preload("res://scripts/rules/series/supply_requirements.gd"),
	},
	SIMULCAST: {
		"source": "OCS v4.3 §2.4", "window": "双方宣布的同步操作回合",
		"script": preload("res://scripts/rules/series/simulcast.gd"),
	},
	VISIBILITY: {
		"source": "OCS v4.3 §4.9a–e、§4.8b", "window": "敌方堆叠检查、堆叠顺序与信息纪律",
		"script": preload("res://scripts/rules/series/fog_of_war.gd"),
	},
	RESERVE: {
		"source": "OCS v4.3 §5.4a、§5.7", "window": "预备标记按格额度与 25% 移动力",
		"script": preload("res://scripts/rules/series/reserve_markers.gd"),
	},
	DG: {
		"source": "OCS v4.3 §5.10e", "window": "DG 下的轨距转换、工程、环形工事建造与 HQ 重建",
		"script": preload("res://scripts/rules/series/rail_conversion.gd"),
	},
	REACTION: {
		"source": "OCS v4.3 §7.0", "window": "反应阶段的移动与轰炸",
		"script": preload("res://scripts/rules/series/reaction_phase.gd"),
	},
	EXPLOITATION: {
		"source": "OCS v4.3 §11.0", "window": "进击阶段的移动、轰炸与战斗",
		"script": preload("res://scripts/rules/series/exploitation_phase.gd"),
	},
	GLIDER: {
		"source": "OCS v4.3 §14.10", "window": "滑翔机运输、容量与损失",
		"script": preload("res://scripts/rules/series/glider.gd"),
	},
	AIR_TRANSPORT: {
		"source": "OCS v4.3 §14.9a–f", "window": "空运货类、三档航程模式、容量加总与卸载限额",
		"script": preload("res://scripts/rules/series/air_transport.gd"),
	},
	AIR_MISSION: {
		"source": "OCS v4.3 §14.2a–f、§14.4a–g", "window": "任务架数上限、结算环节、防空影响与命中、巡逻区、载货容量",
		"script": preload("res://scripts/rules/series/air_mission.gd"),
	},
	NAVAL_CARRIER: {
		"source": "OCS v4.3 §18.2c", "window": "航母舰载机任务、移动顺序与随舰转移",
		"script": preload("res://scripts/rules/series/naval/carriers.gd"),
	},
	NAVAL_LANDING: {
		"source": "OCS v4.3 §18.4d", "window": "登陆艇点数拆分、合并与损失",
		"script": preload("res://scripts/rules/series/naval/landing_craft.gd"),
	},
	TRANSPORT_POINTS: {
		"source": "OCS v4.3 §13.2a–§13.2i", "window": "移动阶段运输点数的合并/拆分、装载/卸载与被夺取后的窗口",
		"script": preload("res://scripts/rules/series/transport_points.gd"),
	},
	REPLACEMENT: {
		"source": "OCS v4.3 §13.5a–§13.5c", "window": "增援阶段的重建窗口与补员资格",
		"script": preload("res://scripts/rules/series/replacement.gd"),
	},
	REINFORCEMENT: {
		"source": "OCS v4.3 §13.6a–§13.6c", "window": "增援阶段入场：港口容量、边缘退格、铁路抵达与装载",
		"script": preload("res://scripts/rules/series/reinforcement.gd"),
	},
}

const OPTIONS := {
	"proportionalLoss": {"source": "OCS v4.3 §21.2", "default": false, "implemented": true},
	"artilleryFactors": {"source": "OCS House Rule HR-7（10.1）", "default": false, "implemented": true},
	"jansenFuel": {"source": "通规可选 4.2（Jansen Fueling）", "default": false, "implemented": true},
	"supplyCaches": {"source": "OCS v4.3 §21.10", "default": false},
}

## 条款窗口登记。RULES 收的是"实现已落在 scripts/rules/series"的能力点（作品可用
## `requiredSeriesRules` 声明并要求校验）；这里额外登记只有条款、L1 还没有独立实现
## 或只作窗口说明的条目，供作品层与用例追溯，不参与 resolve 的必需能力检查。
const CLAUSES := {
	"combat": {"source": "OCS v4.3 §9.5–§9.13", "window": "战斗/进击阶段的七步战斗状态机"},
	"breakdown": {"source": "OCS 20.0a–f", "window": "移动开始折分、段末吸收与折分单位资格"},
	"airdrop": {"source": "OCS v4.3 §14.10b–d", "window": "空投计划、投送与落地检查"},
	"ground.zoc": {"source": "OCS v4.3 §4.5a", "window": "地面移动、补给追溯、撤退与反应"},
	"overrun": {"source": "OCS v4.3 §8.0–§8.1", "window": "地面移动段与反应移动段"},
	"weather": {"source": "OCS v4.3 §17.0a–d", "window": "回合前天气、补给追溯与飞机整备"},
	"hq": {"source": "OCS v4.3 §13.1a–d", "window": "司令部补给投送、投递距离与工程资格"},
	"artillery": {"source": "OCS v4.3 §13.4a–b", "window": "炮兵轰炸资格与括号防御值"},
	"barrage.supply": {"source": "OCS v4.3 §10.1b", "window": "火炮轰炸的补给消耗"},
	"breakout": {"source": "OCS v4.3 §12.8e", "window": "补给阶段突围环节"},
	"engineering": {"source": "OCS v4.3 §13.8b", "window": "普通河流架桥资格"},
	"ground.consolidation": {"source": "OCS v4.3 §13.9", "window": "增援阶段重建/合并窗口"},
	"formation.splitSources": {"source": "OCS v4.3 §13.7a", "window": "补给阶段编队追溯"},
	"airbase.work": {"source": "OCS v4.3 §15.2–§15.4、§13.8d", "window": "空军基地修建、升级、降级与简易跑道"},
	"combat.terrain": {"source": "OCS v4.3 §9.3–§9.4", "window": "地面战斗与突袭的攻防强度"},
	"combat.special": {"source": "OCS v4.3 §9.14b、§9.14d–h", "window": "进格特殊战斗、延补队崩溃与空军基地夺取"},
	"supply.transport": {"source": "OCS v4.3 §12.2", "window": "补给装卸、空运与铁路运输"},
	"supply.capture": {"source": "OCS v4.3 §9.14b–c、§12.11", "window": "进格夺取敌方补给站与运输点数（夺取表）"},
	"supply.special": {"source": "OCS v4.3 §12.9a–c", "window": "非战斗单位、指挥部与空军基地整备的补给需求"},
	"sequence.simulcast": {"source": "OCS v4.3 §2.4", "window": "双方宣布的同步操作回合"},
	"visibility.fog": {"source": "OCS v4.3 §4.9a–e、§4.8b", "window": "敌方堆叠检查、堆叠顺序与信息纪律"},
	"modes.reserve": {"source": "OCS v4.3 §5.4a、§5.7", "window": "预备标记按格额度与 25% 移动力"},
	"modes.dg": {"source": "OCS v4.3 §5.10e", "window": "DG 下的轨距转换、工程、环形工事建造与 HQ 重建"},
	"barrage.observation": {"source": "OCS v4.3 §10.0b", "window": "轰炸观察员与无观察员列横移"},
	"barrage.limits": {"source": "OCS v4.3 §10.0e", "window": "每格/每单位每阶段一次、印刷值与阶段门槛"},
	"phase.reaction": {"source": "OCS v4.3 §7.0", "window": "反应阶段的移动与轰炸"},
	"phase.exploitation": {"source": "OCS v4.3 §11.0", "window": "进击阶段的移动、轰炸与战斗"},
	"air.glider": {"source": "OCS v4.3 §14.10", "window": "滑翔机运输、容量与损失"},
	"naval.carrier": {"source": "OCS v4.3 §18.2c", "window": "航母舰载机任务、移动顺序与随舰转移"},
	"naval.landing": {"source": "OCS v4.3 §18.4d", "window": "登陆艇点数拆分、合并与损失"},
}


static func clause(point: String) -> Dictionary:
	return CLAUSES.get(point, {})


static func resolve(version: Variant, requested: Variant = {}, required: Variant = []) -> Dictionary:
	if not version is String or version != VERSION:
		return Result.failure("series_rules_version", "通规版本 %s 不受支持。当前支持 OCS v%s。" % [str(version), VERSION])
	if not requested is Dictionary or not required is Array:
		return Result.failure("series_rules_declaration", "通规选项须为对象，必需规则点须为列表。")
	var options := {}
	for key: String in OPTIONS:
		options[key] = OPTIONS[key].default
	for key: Variant in requested:
		if not key is String or not OPTIONS.has(key):
			return Result.failure("series_rules_option_unknown", "OCS v%s 无此已登记选项 %s。" % [VERSION, str(key)])
		if not requested[key] is bool:
			return Result.failure("series_rules_option_value", "规则选项 %s 须为布尔值。" % key)
		# 只登记、行为未接通的选项不得在装配时打开，避免"开了却不起作用"。
		if requested[key] and OPTIONS[key].get("implemented", false) != true:
			return Result.failure("series_rules_option_unavailable",
				"规则选项 %s 的原生能力尚未接通。%s" % [key, OPTIONS[key].source])
		options[key] = requested[key]
	for point: Variant in required:
		if not point is String or not RULES.has(point):
			return Result.failure("series_rules_capability", "OCS v%s 缺少必需规则点 %s。" % [VERSION, str(point)])
	var bindings := {}
	for point: String in RULES:
		bindings[point] = RULES[point].script
	options.make_read_only()
	bindings.make_read_only()
	var active := {"version": VERSION, "implementationVersion": IMPLEMENTATION_VERSION,
		"options": options, "bindings": bindings}
	active.make_read_only()
	return Result.success(active)


## 未经过开局装配的既有模块调用直接使用 v4.3 默认能力。
static func implementation(data: Dictionary, point: String) -> Script:
	if data.has(DATA_KEY):
		return data[DATA_KEY].bindings[point]
	return RULES[point].script


## 当前对局的通规选项（含未装配时的缺省值）；规则分支只读这里，不再自造开关。
static func options(data: Dictionary) -> Dictionary:
	if data.has(DATA_KEY):
		return data[DATA_KEY].options
	var defaults := {}
	for key: String in OPTIONS:
		defaults[key] = OPTIONS[key].default
	return defaults


## 从对局状态里已装配的 seriesRules.options 取通规选项；缺项回退默认值。
## 作品层规则把该字典转交 L1 判定时使用，避免各作重复解析状态形状。
static func options_from_state(state: Dictionary) -> Dictionary:
	var resolved := {}
	for key: String in OPTIONS:
		resolved[key] = OPTIONS[key].default
	var selection_value: Variant = state.get("seriesRules", {})
	if not selection_value is Dictionary:
		return resolved
	var selected: Variant = (selection_value as Dictionary).get("options", {})
	if not selected is Dictionary:
		return resolved
	for key: String in OPTIONS:
		var value: Variant = (selected as Dictionary).get(key, OPTIONS[key].default)
		if value is bool:
			resolved[key] = value
	return resolved


static func selection(active: Dictionary) -> Dictionary:
	return {"version": active.version, "implementationVersion": active.implementationVersion,
		"options": active.options.duplicate()}


static func describe(active: Dictionary, point := "") -> Dictionary:
	if point != "" and not RULES.has(point):
		return Result.failure("series_rules_capability", "OCS v%s 无此生效规则点 %s。" % [VERSION, point])
	var points: Array = RULES.keys() if point == "" else [point]
	var sources := {}
	for id: String in points:
		var rule: Dictionary = RULES[id]
		var script: Script = active.bindings[id]
		sources[id] = {"source": rule.source, "window": rule.window, "module": script.resource_path}
	var option_sources := {}
	for key: String in OPTIONS:
		option_sources[key] = OPTIONS[key].source
	var description := selection(active)
	description.merge({"series": "OCS", "optionSources": option_sources, "rules": sources})
	return Result.success(description)
