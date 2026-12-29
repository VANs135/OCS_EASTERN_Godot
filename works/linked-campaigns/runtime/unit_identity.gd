extends RefCounted

## L3（东线联动层）：单位编队归一的单一来源。
## 合并层（`merged_campaign`）与 06 联动层（`january_campaign`）都要按印面编队把同一军的
## RE 合并起来算（TTW 5.0a 地图边缘军级 RE），因此编队解析只留这一份实现：
## - 初设行带「编队: <code>」注记时按注记取值（母库 `opening.units[].formation` 的投影）；
## - 没有注记时按 `Sov <军号>.Tk <分队号> ...` 这类 ref 前缀补出军级编队；
##   独立旅/团（`Sov 10 Gd Tk Bn` 这类 ref 里没有分队号）不算军，一律返回空串。
## 本文件只做字符串归一，不判规则、不读盘面。


## 从 `note` 里的「编队: X」取出编队代号；注记可能与其他说明用「；」拼接。
static func formation_from_note(row: Dictionary) -> String:
	var note := str(row.get("note", ""))
	var marker := "编队:"
	var at := note.find(marker)
	if at < 0:
		return ""
	var value := note.substr(at + marker.length()).strip_edges()
	var stop := value.find("；")
	if stop >= 0:
		value = value.substr(0, stop).strip_edges()
	return value


## 从带下属分队号的 ref 前缀补出军级编队（`Sov 5.Gd Tk 20 Gd Tk Bde` → `5.Gd Tk`）。
static func formation_from_ref(ref: String) -> String:
	var parts := ref.split(" ", false)
	if parts.size() < 3 or parts[0] != "Sov":
		return ""
	var number := ""
	var guards := false
	var kind := ""
	var index := 1
	var first := parts[1]
	var dot := first.find(".")
	if dot > 0:
		number = first.substr(0, dot)
		var tail := first.substr(dot + 1).to_lower()
		if tail == "gd":
			guards = true
			if index + 1 >= parts.size():
				return ""
			index += 1
			kind = parts[index].to_lower()
		else:
			kind = tail
	else:
		if not first.is_valid_int():
			return ""
		number = first
		index += 1
		if index < parts.size() and parts[index].to_lower() == "gd":
			guards = true
			index += 1
		if index >= parts.size():
			return ""
		kind = parts[index].to_lower()
	if number == "" or kind not in ["tk", "tank", "mech"]:
		return ""
	if index + 1 >= parts.size():
		return ""
	var next := parts[index + 1]
	if not next.is_valid_int() and next.to_lower() != "corps":
		return ""
	var label := "Tk" if kind in ["tk", "tank"] else "Mech"
	return "%s.Gd %s" % [number, label] if guards else "%s.%s" % [number, label]


## 初设/到达行的编队：注记优先，其次 ref 前缀。
static func formation_of(row: Dictionary) -> String:
	var formation := formation_from_note(row)
	if formation == "":
		formation = formation_from_ref(str(row.get("ref", "")))
	return formation


## §12.5c-A 编队油只认「印面写明的编队」：注记 → 生成器搬来的 `stats.formation`（TFB/克里米亚
## 的 counter 定义带 `formation`）→ 空。**不按 ref 前缀推断**：ref 推断是 5.0a 军级 RE 计分的
## 归一口径（`formation_of`），拿它当编队会凭空造出并不存在的编队燃料订阅。
static func label_of(row: Dictionary) -> String:
	var formation := formation_from_note(row)
	if formation != "":
		return formation
	var stats: Variant = row.get("stats")
	if stats is Dictionary:
		return str((stats as Dictionary).get("formation", ""))
	return ""

