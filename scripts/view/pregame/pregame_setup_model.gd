extends RefCounted

## 开局前剧本选择页的纯视图模型（L1 通规层）。
## 只做字段投影与文案组装，不读文件、不写作品名、不判断规则；各作差异全部由传入数据决定。

const MODE_LABELS := {
	"solo": "SOLO",
	"pve": "PVE",
	"pvp": "PVP",
	"pvp-multi": "2v2",
	"pve-online": "PVE 联机",
}
const MODE_NOTES := {
	"solo": "本地单机 · 双方轮流操作",
	"pve": "人机对战",
	"pvp": "双人联机",
	"pvp-multi": "四席团队联机",
	"pve-online": "联机合作",
}


static func build(work: Dictionary, scenarios: Array, pregame: Dictionary,
		selected_id: String, selected_options: Dictionary, options_expanded: bool,
		selected_teaching: bool = false) -> Dictionary:
	var cards: Array = []
	var teaching: Array = []
	for entry: Dictionary in scenarios:
		var meta: Dictionary = _meta(pregame, str(entry.get("scenarioId", "")))
		cards.append(_card(entry, meta, selected_id, false, selected_teaching))
		if bool(meta.get("singlePlayerTurn", false)):
			teaching.append(_card(entry, meta, selected_id, true, selected_teaching))
	var selected: Dictionary = {}
	for entry: Dictionary in scenarios:
		if str(entry.get("scenarioId", "")) == selected_id:
			selected = entry
			break
	var groups: Array = []
	if teaching.is_empty():
		groups.append({
			"id": "normal", "title": "常规剧本",
			"note": "%d 个" % cards.size(), "cards": cards,
		})
	else:
		var teach_note := _first_non_empty(teaching, pregame, "teachingNote", "单回合试跑")
		groups.append({"id": "teaching", "title": "教学模式", "note": teach_note,
			"cards": teaching})
		groups.append({
			"id": "normal", "title": "常规剧本",
			"note": "%d 个 · 可与教学模式选同一剧本" % cards.size(), "cards": cards,
		})
	return {
		"countText": "%d 个剧本" % cards.size(),
		"groups": groups,
		"detail": _detail(selected, pregame, selected_id, selected_options, options_expanded),
	}


static func _meta(pregame: Dictionary, scenario_id: String) -> Dictionary:
	var scenarios: Variant = pregame.get("scenarios", {})
	if scenarios is Dictionary:
		var meta: Variant = (scenarios as Dictionary).get(scenario_id, {})
		if meta is Dictionary:
			return meta
	return {}


static func _first_non_empty(cards: Array, pregame: Dictionary, key: String, fallback: String) -> String:
	for card: Dictionary in cards:
		var meta: Dictionary = _meta(pregame, str(card.get("id", "")))
		var text := str(meta.get(key, ""))
		if not text.is_empty():
			return text
	return fallback




static func _card(entry: Dictionary, meta: Dictionary, selected_id: String,
		teaching_card: bool, selected_teaching: bool) -> Dictionary:
	var id := str(entry.get("scenarioId", ""))
	var selected := id == selected_id and teaching_card == selected_teaching
	var first_turn := str(meta.get("firstTurn", ""))
	var last_turn := str(meta.get("lastTurn", ""))
	var date_text := first_turn if last_turn.is_empty() or first_turn == last_turn else "%s–%s" % [first_turn, last_turn]
	if date_text.is_empty():
		date_text = str(entry.get("date", "")).replace("-", ".")
	var turns_text := str(meta.get("turnsLabel", ""))
	if turns_text.is_empty():
		turns_text = str(entry.get("turns", ""))
		if not turns_text.is_empty() and not turns_text.contains("回合"):
			turns_text += " 回合"
	var tag := "教学 · 单回合" if bool(meta.get("singlePlayerTurn", false)) else ""
	return {
		"id": id,
		"numberText": "%02d" % int(entry.get("number", 0)),
		"title": str(entry.get("title", id)),
		"dateText": date_text,
		"turnsText": turns_text,
		"tag": tag,
		"teaching": teaching_card,
		"selected": selected,
		"locked": str(entry.get("status", "")) == "locked",
	}


static func _detail(selected: Dictionary, pregame: Dictionary, selected_id: String,
		selected_options: Dictionary, options_expanded: bool) -> Dictionary:
	if selected.is_empty():
		return {"empty": true}
	var meta: Dictionary = _meta(pregame, selected_id)
	var facts: Array = []
	if meta.has("firstPlayer") or meta.has("firstWeather"):
		facts = [
			{"label": "先手", "value": str(meta.get("firstPlayerLabel", "—"))},
			{"label": "初设", "value": str(meta.get("setupLabel", "—"))},
			{"label": "回合", "value": str(meta.get("turnsLabel", str(selected.get("turns", ""))))},
			{"label": "天气", "value": str(meta.get("weatherLabel", "—"))},
		]
	else:
		facts = [
			{"label": "日期", "value": str(selected.get("date", "—")).replace("-", ".")},
			{"label": "回合", "value": str(selected.get("turns", "—"))},
			{"label": "地图", "value": str(selected.get("maps", "—"))},
			{"label": "类型", "value": str(selected.get("kind", "—"))},
		]
	var modes: Array = selected.get("modes", ["solo"]) if selected.get("modes", []) is Array else ["solo"]
	if modes.is_empty():
		modes = ["solo"]
	var mode_items: Array = []
	for mode: Variant in modes:
		var mode_id := str(mode)
		mode_items.append({"id": mode_id, "label": str(MODE_LABELS.get(mode_id, mode_id.to_upper())),
			"selected": mode_id == str(modes[0])})
	var raw_options: Variant = pregame.get("options", {})
	var option_items: Array = []
	var title := ""
	var code := ""
	if raw_options is Dictionary:
		title = str((raw_options as Dictionary).get("title", ""))
		code = str((raw_options as Dictionary).get("code", ""))
		option_items = (raw_options as Dictionary).get("items", []) if (raw_options as Dictionary).get("items", []) is Array else []
	var forbidden := bool(meta.get("optionalRulesForbidden", false))
	var rows: Array = []
	var picked := 0
	for raw: Variant in option_items:
		if not raw is Dictionary:
			continue
		var id := str((raw as Dictionary).get("id", ""))
		if id.is_empty():
			continue
		var checked := bool(selected_options.get(id, false)) and not forbidden
		if checked:
			picked += 1
		rows.append({"id": id, "label": str((raw as Dictionary).get("label", id)),
			"checked": checked, "disabled": forbidden})
	if title.is_empty():
		title = "可选规则"
	var options := {
		"present": not rows.is_empty(),
		"title": title,
		"code": code,
		"expanded": options_expanded and not forbidden and not rows.is_empty(),
		"countText": "已采用 %d 项" % picked,
		"items": rows,
		"forbidden": forbidden,
		"notice": "本剧本不采用可选规则" if forbidden else "",
	}
	var locked := str(selected.get("status", "")) == "locked"
	var note := str(meta.get("playerNote", ""))
	var primary_label := "进入初设 →"
	if locked:
		primary_label = "未开放"
	var detail := {
		"empty": false,
		"id": selected_id,
		"numberLabel": "剧本 %02d" % int(selected.get("number", 0)),
		"title": str(selected.get("title", selected_id)),
		"subtitle": str(selected.get("titleEn", "")),
		"facts": facts,
		"playerNote": note,
		"modeTitle": "对局模式",
		"modeItems": mode_items,
		"modeNote": str(MODE_NOTES.get(str(modes[0]), "")),
		"options": options,
		"primary": {"label": primary_label, "enabled": not locked},
	}
	return detail