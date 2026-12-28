extends RefCounted

## L3（东线联动层）：正式合并初设（9 月 / 1 月）到达表的印刷 channel 分类与拒绝口径。
## 只把 TFB / TTW / CRM 合并后的印刷 channel 归一为落盘类别，并复用 06 联动层的
## 通规判据（HQ 级别、图字母限定、§14.2a 基地容量）；不重写通规，不改 L1/L2。
const Arrivals := preload("res://works/linked-campaigns/rules/arrivals.gd")

## 印刷 channel（小写去首尾空格）→ 落盘类别。
## - withdraw / deadpile / available：无需选格或选盒；
## - rvgk：选 RVGK-1 / RVGK-2 盒后直接入盒；
## - front-hq / army-hq / airbase / sevastopol / fixed-hex / detrainable：按落点规则校验后落盘；
## - variable / optional / deploy / unsupported：显式拒绝，不冒充已接线；
## - conditional：带剧本条件（`condition`）的块不进入常态结算。
const CHANNELS := {
	"withdraw": "withdraw",
	"add to dead pile": "deadpile",
	"available": "available",
	"rvgk 1 or 2": "rvgk",
	"any front hq": "front-hq",
	"any army or army group hq": "army-hq",
	"any army or army group hq (hungarian units on maps a/b)": "army-hq",
	"any air base": "airbase",
	"any airbase": "airbase",
	"at any air base": "airbase",
	"sevastopol": "sevastopol",
	"kherson d14.03": "fixed-hex",
	"a1.10 or a9.01": "fixed-hex",
	"at any detrainable hex": "detrainable",
	"variable": "variable",
	"special arrival": "variable",
	"lviv or within 10 hexes of lviv, western map edge (optional rule 4.1)": "optional",
	"optional reinforcement (costs 1 vp), at any army or army group hq": "optional",
	"deploy": "deploy",
	"deployed per random event": "conditional",
	"any north map-edge road hex west of the agn marker": "unsupported",
	"place with any unit of their formation in trace supply": "unsupported",
	"placed at any west map edge rail hex": "unsupported",
}

## 塞瓦斯托波尔城格的**回退**印刷格（CRM 地图库 `map_hexes.json` 的 city_name = Sevastopol：10.04 / 11.05）。
## CRM Playbook p.16 的转隶到达写作 “appears in Sevastopol”。合并层按盘面 `city_name` 派生城格
## （`merged_control.gd::city_hexes`），只有盘面缺该地名时才用这里的印刷格投影兜底。
const SEVASTOPOL_HEXES := ["F10.04", "F11.05"]


## 合并块落盘类别：带 condition 的块优先归 conditional；撤编阶段一律走 withdraw。
static func placement_of(channel: String, phase: String = "", conditional: bool = false) -> String:
	if conditional:
		return "conditional"
	if Arrivals.normalize(phase) == "withdraw":
		return "withdraw"
	return str(CHANNELS.get(Arrivals.normalize(channel), ""))


static func needs_choice(placement: String) -> bool:
	return placement in ["front-hq", "army-hq", "airbase", "sevastopol", "fixed-hex", "detrainable", "rvgk"]


## 塞瓦斯托波尔到达的印刷格（调用方按合并封版地图投影成世界格）。
static func sevastopol_hexes() -> Array:
	return (SEVASTOPOL_HEXES as Array).duplicate()


## 拒绝口径：未登记/空 channel、条件块、variable、可选规则 4.1、Deploy、未接线渠道。
static func refusal(placement: String, _channel: String = "") -> Variant:
	match placement:
		"":
			return {"code": "link:campaign-arrival-channel", "message": "该到达块的印刷 channel 尚未登记落盘规则"}
		"conditional":
			return {"code": "link:campaign-arrival-conditional",
				"message": "该到达块带剧本条件（condition），常态增援结算不落盘"}
		"variable":
			return {"code": "link:campaign-arrival-variable", "message": "variable / special arrival 到达块须先按剧本裁决具体条目"}
		"optional":
			return {"code": "link:campaign-arrival-optional", "message": "可选规则 4.1 / 可选增援到达块在未明确启用时不予落盘"}
		"deploy":
			return {"code": "link:campaign-arrival-deploy", "message": "Deploy / Heinrici 防御基地等部署到达规则尚未接线"}
		"unsupported":
			return {"code": "link:campaign-arrival-unsupported",
				"message": "该印刷 channel 的落点规则尚未接线（需编制补给 / AGN 标记 / 西缘铁路判据）"}
	return null


## 印刷 channel 里的点名格 token（如 “kherson d14.03” → D14.03；“A1.10 or A9.01” → A1.10 / A9.01）。
static func fixed_hex_tokens(channel: String) -> Array:
	var out: Array = []
	for raw_part: String in Arrivals.normalize(channel).split(" or ", false):
		for raw_word: String in raw_part.split(" ", false):
			var token := raw_word.strip_edges().to_upper()
			if _printed_hex(token) and not out.has(token):
				out.append(token)
	return out


static func _printed_hex(token: String) -> bool:
	var dot := token.find(".")
	if dot <= 1 or dot >= token.length() - 1:
		return false
	var head := token.substr(0, dot)
	var letter := head.substr(0, 1)
	if letter < "A" or letter > "Z":
		return false
	if not head.substr(1).is_valid_int():
		return false
	return token.substr(dot + 1).is_valid_int()


## Hungarian 变体括号只限 A/B 图时，仅当块内确有匈牙利单位（Hun 前缀）才把整块落点限定到 A/B 图。
static func panels_for(channel: String, entries: Array) -> Array:
	var panels := Arrivals.panels_of(channel)
	if panels.is_empty():
		return []
	for raw: Variant in entries:
		if raw is Dictionary and str((raw as Dictionary).get("ref", "")).strip_edges().begins_with("Hun "):
			return panels
	return []