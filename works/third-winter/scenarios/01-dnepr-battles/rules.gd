extends RefCounted

## 剧本 01「第聂伯河战役」的专规清单（L3 剧本层）。
##
## 这里只声明"本剧本独有的条款 + 实现落点"，不写判定、不写状态机：
## 通规条款在 `scripts/rules/series`，作品级差异在 `works/third-winter/rules`。
## 每条都带 probe——实现模块源码里必须真的出现这个字面，用来挡"条款号写在清单里、
## 代码里却没出处"的情况（用例 `scenario_01_rules_cases.gd` 会逐条比对）。
##
## 条款来源：《第三个冬天》剧本书（1.x / 2.x / S02 p.11）与 OCS v4.3 通规引用。

const SCENARIO_ID := "01-dnepr-battles"

const CLAUSES := [
	{"clause": "TTW 1.4b", "module": "campaign_weather", "probe": "1.4b",
		"note": "地面天气按作品天气表的日期行取，01 第 1 回合用剧本指定值"},
	{"clause": "TTW 1.8", "module": "campaign_weather", "probe": "1.8",
		"note": "连续泥泞/封冻计数与四月泥泞终局，接通规 §17.0 的通用解析"},
	{"clause": "TTW 1.4c", "module": "dnieper_volga", "probe": "1.4c",
		"note": "完好/修复桥任何单位可撤，冻结时仅 Leg 可撤"},
	{"clause": "TTW 1.5a", "module": "dnieper_volga", "probe": "1.5a",
		"note": "舟桥/渡口被逼撤退时立即移除，渡口与赫尔松渡口不可撤退"},
	{"clause": "TTW 2.4a", "module": "dnieper_fortress", "probe": "2.4a",
		"note": "要塞宣布可在敌方移动段立即执行，故在阶段路由之前接管"},
	{"clause": "TTW 2.4e", "module": "dnieper_kampfgruppe", "probe": "2.4e",
		"note": "KG 反应跨移动/反应/进击三段"},
	{"clause": "TTW S02 p.11", "module": "dnieper_campaign", "probe": "S02 p.11",
		"note": "26 Jan 双方不掷普通补给表与补员表，做成可执行跳表动作"},
	{"clause": "OCS 8.1e", "module": "dnieper_overrun", "probe": "8.1e",
		"note": "突袭无论结果如何都不给进击标记（通规口径在 series/exploit 系）"},
	{"clause": "OCS 5.0", "module": "dnieper_victory", "probe": "5.0",
		"note": "剧本 01 按战役 VP 判定胜负，天气致终局时改走同一判定"},
]


static func clauses() -> Array:
	return CLAUSES.duplicate(true)


static func modules() -> Array:
	var list: Array = []
	for entry: Dictionary in CLAUSES:
		var name := str(entry.get("module", ""))
		if name != "" and not list.has(name):
			list.append(name)
	return list


static func covers(clause: String) -> bool:
	for entry: Dictionary in CLAUSES:
		if str(entry.get("clause", "")) == clause:
			return true
	return false


## 剧本声明档：这份剧本独占的规则面，供上层装配时核对"这本剧本需要什么"。
static func declared_surfaces() -> Dictionary:
	return {
		"scenarioId": SCENARIO_ID,
		"weather": "table-by-date",
		"victory": "campaign-vp",
		"firstTurnSkips": ["supply", "replacements"],
		"crossPhaseActions": ["fortress-declare", "overrun", "kampfgruppe", "ferry"],
	}
