extends RefCounted

## L3（第三冬—克里米亚 1 月联动层）：06「达摩克利斯之剑」增援到达表。
## 层级边界：只判联动到达块按印刷 channel 落哪一类位置，不重写通规 §13.6/§14.2a 的到达与堆叠判据。
## 数据来源：`works/crimea/data/source/january-link.json` 的 arrivals（141 块 / 26 个日期 / 346 条），
## 由第三冬 OOA 与克里米亚 OOA 合并而成，条目只带印刷 channel，不带格号。
const Result := preload("res://scripts/core/result.gd")

## 印刷 channel → 落盘类别。键统一小写去首尾空格。
const CHANNELS := {
	"any front hq": "hq",
	"any army or army group hq": "hq",
	"any army or army group hq (hungarian units on maps a/b)": "hq",
	"any airbase": "airbase",
	"any air base": "airbase",
	"available": "available",
	"add to dead pile": "deadpile",
	"sevastopol": "sevastopol",
	"rvgk 1 or 2": "rvgk",
	"withdraw": "withdraw",
	"variable": "variable",
	"lviv or within 10 hexes of lviv, western map edge (optional rule 4.1)": "optional",
}

const RULE := "TTW OOA / CRM 06 p11 增援到达（channel 语义）"

## 印刷 channel 括号里的地图字母限定：Hungarian 变体只限 A/B 图上的 HQ 格（TTW campaign_arrivals._panels 同义）。
const CHANNEL_PANELS := {
	"any army or army group hq (hungarian units on maps a/b)": ["A", "B"],
}


static func normalize(channel: String) -> String:
	return channel.strip_edges().to_lower()


## 返回落盘类别；未登记的 channel 返回空串，由调用方按规则缺口拒绝。
static func placement_of(channel: String) -> String:
	return str(CHANNELS.get(normalize(channel), ""))


## 该类到达是否需要玩家给落点（格号或盒）。
static func needs_choice(placement: String) -> bool:
	return placement in ["hq", "airbase", "sevastopol", "rvgk"]


## 该类到达是否允许在结算时跳过（数据里同一 ref 已由合并初设盘面提供即按已到达处理）。
static func skippable(placement: String) -> bool:
	return placement not in ["withdraw", "deadpile", "available"]


## 印刷 channel 的落点图字母限定（无括号限定返回空数组）。
static func panels_of(channel: String) -> Array:
	var panels: Array = CHANNEL_PANELS.get(normalize(channel), [])
	return panels.duplicate()


## 落点格是否在限定的图字母上：按封版拓扑 `sources` 里各来源的印刷格号首字母判。
static func hex_in_panels(board: Dictionary, hex: String, panels: Array) -> bool:
	if panels.is_empty():
		return true
	var hexes: Dictionary = board.get("hexes", {}) if board.get("hexes") is Dictionary else {}
	var row: Dictionary = hexes.get(hex, {}) if hexes.get(hex) is Dictionary else {}
	for raw: Variant in row.get("sources", []):
		if raw is Dictionary:
			var printed := str((raw as Dictionary).get("hex", ""))
			if printed != "" and printed.substr(0, 1).to_upper() in panels:
				return true
	return false


## 到达条目类别（按算子定义 `category` 归一）：飞机走空军基地与 `aircraft`；`special` 是标记（如 Air Army HQ Marker）。
static func entry_kind(definition: Dictionary) -> String:
	match str(definition.get("category", "")):
		"air":
			return "air"
		"special":
			return "marker"
		_:
			return "ground"


## HQ 级别：只按算子名判（CRM `profile.hq_kind` 对军级司令部也会给 `army`，不可当判据）。
## 苏军方面军 `front`；轴心集团军 `army`；集团军群 `army-group`；其余 HQ（军/空军/合成）返回空串。
static func hq_level(ref: String) -> String:
	var name := ref.strip_edges()
	if name.contains("Front"):
		return "front"
	if name.ends_with(" Army"):
		return "army"
	if name.ends_with("AGS") or name.contains("Army Group"):
		return "army-group"
	return ""


## 印刷 channel 的 HQ 落点级别（同 TTW campaign_arrivals.candidates 的 front-hq / army-or-army-group-hq）：
## `any front hq` 只认苏军方面军级；`any army or army group hq` 只认轴心集团军/集团军群级。
static func hq_site_ok(side: String, level: String) -> bool:
	if side == "soviet":
		return level == "front"
	if side == "axis":
		return level == "army" or level == "army-group"
	return false


static func block_key(block: Dictionary, index: int) -> String:
	return "%s|%s|%d" % [str(block.get("date", "")), str(block.get("side", "")), index]


## 到达单位的数量倍率（`qty` 缺省为 1；飞机与运输点条目会带 qty，数据里可能是整数或数字字符串）。
static func quantity(entry: Dictionary) -> int:
	var raw: Variant = entry.get("qty", 1)
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return maxi(1, int(raw))
	if typeof(raw) == TYPE_STRING and str(raw).is_valid_int():
		return maxi(1, int(str(raw)))
	return 1


## 条目是否属于 SC 级资源（补给点/运输点）而非地面算子。
static func is_resource(ref: String) -> bool:
	return ref == "Supply Point" or ref.begins_with("Truck Points") or ref.begins_with("Wagon Points")


static func refusal(placement: String) -> Variant:
	if placement == "":
		return {"code": "link:06-arrival-channel", "message": "该到达块的印刷 channel 尚未登记落盘规则"}
	if placement == "variable":
		return {"code": "link:06-arrival-variable", "message": "variable 到达块须先按剧本裁决具体条目"}
	if placement == "optional":
		return {"code": "link:06-arrival-optional", "message": "可选规则 4.1 的到达块在未启用该选项时不予落盘"}
	return null


## 落点校验（纯 choice 形态）：hq 须给格号（级别由运行时 `hq_level`/`hq_site_ok` 判：苏军方面军级、轴心集团军级）；
## airbase 须为同方空军基地格；sevastopol 须为塞瓦斯托波尔两格之一；rvgk 须给出 1 或 2 号盒。
static func placement_refusal(placement: String, choice: Dictionary) -> Variant:
	var hex := str(choice.get("hex", ""))
	if placement in ["hq", "airbase", "sevastopol"] and hex == "":
		return {"code": "link:06-arrival-hex", "message": "该到达块须指定落点格"}
	if placement == "rvgk" and str(choice.get("box", "")) not in ["RVGK-1", "RVGK-2"]:
		return {"code": "link:06-arrival-box", "message": "RVGK 到达须指定 RVGK-1 或 RVGK-2"}
	return null


## OCS v4.3 §14.2a：空军基地活跃飞机上限为该基地等级 +4。
static func airbase_capacity(level: int) -> int:
	return maxi(0, level) + 4


static func success(value: Variant = null) -> Dictionary:
	return Result.success(value)
