extends VBoxContainer

## 合并盘面「到达」面板（#229）：把增援阶段的待办到达块接成可点的一行一件事。
## 只在本方增援阶段、有本日待办块时显示；落点候选与校验一律取 `merged_campaign.gd::arrival_options`
## 与 `settle_arrivals`——两侧走同一条 `_merged_hex_refusal`，所以面板不会出「点了必被拒」的格，
## 也不在界面里重写任何落点规则（HQ 级别、图字母、§14.2a 基地容量、§13.3h 可卸车格、塞城格）。

const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const Style := preload("res://scripts/view/series_ui/series_theme.gd")

const ROW_LIMIT := 40
const TEXT_LIMIT := 18
const PLACEMENT_LABELS := {
	"withdraw": "撤出", "deadpile": "入死堆", "available": "进可用池", "rvgk": "入 RVGK 盒",
	"front-hq": "方面军 HQ", "army-hq": "集团军 HQ", "airbase": "本方空军基地",
	"sevastopol": "塞城格", "fixed-hex": "印刷点名格", "detrainable": "可卸车格",
	"conditional": "带剧本条件", "variable": "variable", "optional": "可选规则 4.1", "deploy": "Deploy",
	"unsupported": "落点未接线", "": "channel 未登记",
}

signal settled(value)       ## 结算成功，带合并层的到达台账（`game` 是原地改的，宿主直接重投影）
signal notice(text)         ## 拒绝原文或提示

var _game: Dictionary = {}
var _side := ""
var _key := ""

var _hint: Label
var _rows: VBoxContainer
var _hex_edit: LineEdit
var _scroll: ScrollContainer


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	add_child(Style.label("到达", Style.TEXT, 14))
	_hint = Style.label("", Style.DIM, 12)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 92)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_scroll = scroll
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)
	# 候选格一多（可卸车格可以是全图城市格）就靠格号兜底：后端仍是同一套校验，拒了给规则原文。
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	_hex_edit = LineEdit.new()
	_hex_edit.placeholder_text = "落点格号"
	_hex_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(_hex_edit)
	line.add_child(Style.button("落位", _on_hex_button, false))
	add_child(line)


## 宿主每轮投影后调用；不在增援阶段或当天没有待办块时整块隐藏。
func bind(game: Dictionary) -> void:
	_game = game
	_side = MergedCampaign.phase_actor(game) if not game.is_empty() else ""
	_key = ""
	_clear_rows()
	_hint.text = ""
	_hex_edit.text = ""
	var blocks: Array = MergedCampaign.arrival_blocks(game, _side) if not game.is_empty() and _side != "" else []
	visible = not blocks.is_empty()
	if visible:
		_list_blocks(blocks)


func _clear_rows() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()


func _row(text: String, action: Callable, primary := false, meta: Dictionary = {}) -> void:
	var button := Style.button(text, action, primary)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 12)
	if not meta.is_empty():
		button.set_meta("action", meta)
	_rows.add_child(button)


## 待办块逐行：印刷 channel + 件数 + 落盘类别。行不预判能不能结算，点开由合并层给候选或拒绝原文。
func _list_blocks(blocks: Array) -> void:
	var shown := 0
	var hidden := 0
	for raw: Variant in blocks:
		if not raw is Dictionary:
			continue
		var block: Dictionary = raw
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		var key := str(block.get("key", ""))
		var placement := str(block.get("placement", ""))
		var entries: Array = block.get("entries", []) if block.get("entries") is Array else []
		var label := str(PLACEMENT_LABELS.get(placement, placement))
		var text := "%s · %d 件 · %s%s" % [_short_channel(str(block.get("channel", ""))), entries.size(),
			label, " · 需选点" if bool(block.get("needsChoice", false)) else ""]
		_row(text, _pick_block.bind(key), false, {"op": "arrival-pick", "key": key, "placement": placement})
	_hint.text = "本日待办 %d 块%s" % [blocks.size(),
		"" if hidden == 0 else "（已截断 %d 块）" % hidden]
	_fit_rows(shown)


## 列表区高度贴合行数（增援阶段左列下方空着，不必为了省高度让人滚）：
## 1–6 行按行高铺开，超过就固定在 6 行高由滚动条接。
func _fit_rows(count: int) -> void:
	var rows := clampi(count, 1, 6)
	_scroll.custom_minimum_size = Vector2(0, 30 * rows + 4)


## 点一块：先问合并层这一块能落在哪，再按形状出「盒」「格」「直接结算」三种行。
func _pick_block(key: String) -> void:
	_clear_rows()
	_key = key
	_hex_edit.text = ""
	var options := MergedCampaign.arrival_options(_game, key)
	if not options.ok:
		_hint.text = str(options.get("errorMessage", "该到达块暂时不能结算"))
		return
	var value: Dictionary = options.value if options.value is Dictionary else {}
	var boxes: Array = value.get("boxes", []) if value.get("boxes") is Array else []
	if not boxes.is_empty():
		for raw_box: Variant in boxes:
			var box := str(raw_box)
			_row("放入 %s" % box, _settle.bind(key + "|" + box), false,
				{"op": "arrival-box", "key": key, "box": box})
		_hint.text = "%s：选一个 RVGK 盒" % _placement_label(value)
		return
	var hexes: Array = value.get("hexes", []) if value.get("hexes") is Array else []
	if hexes.is_empty():
		var note := str(value.get("note", ""))
		if bool(value.get("needsChoice", false)):
			_hint.text = "%s：%s" % [_placement_label(value), note if note != "" else "盘面上找不到落点"]
			return
		_row("结算这一块", _settle.bind(key + "|"), true, {"op": "arrival-settle", "key": key})
		_hint.text = "%s：%s" % [_placement_label(value), note]
		return
	var shown := 0
	for raw_hex: Variant in hexes:
		if shown >= ROW_LIMIT:
			break
		shown += 1
		var hex := str(raw_hex)
		_row("→ %s" % hex, _settle.bind(key + "|" + hex), shown == 1,
			{"op": "arrival-hex", "key": key, "hex": hex})
	_hint.text = "%s：%d 个落点%s（也可在下方输入格号）" % [_placement_label(value), hexes.size(),
		"" if hexes.size() <= ROW_LIMIT else "，先列 %d 个" % ROW_LIMIT]
	_fit_rows(shown)


## 提交：`encoded` 为 `key|box`、`key|hex` 或 `key|`（无需选点）。
func _settle(encoded: String) -> void:
	if _key == "":
		return
	var parts := encoded.split("|", true, 1)
	var key := str(parts[0])
	var pick := str(parts[1]) if parts.size() > 1 else ""
	var choice := {}
	if pick.begins_with("RVGK-"):
		choice = {"box": pick}
	elif pick != "":
		choice = {"hex": pick}
	var result := MergedCampaign.settle_arrivals(_game, key, choice)
	if not result.ok:
		notice.emit(str(result.get("errorMessage", "到达结算被拒绝")))
		return
	_key = ""
	settled.emit(result.value)


func _on_hex_button() -> void:
	var hex := _hex_edit.text.strip_edges().to_upper()
	if _key == "":
		_hint.text = "先选一个到达块。"
		return
	if hex == "":
		_hint.text = "先填落点格号（如 M78.62）。"
		return
	_settle(_key + "|" + hex)


func _placement_label(value: Dictionary) -> String:
	var placement := str(value.get("placement", ""))
	return str(PLACEMENT_LABELS.get(placement, placement))


func _short_channel(channel: String) -> String:
	var text := channel.strip_edges()
	if text == "":
		return "（无 channel）"
	return text if text.length() <= TEXT_LIMIT else text.substr(0, TEXT_LIMIT) + "…"
