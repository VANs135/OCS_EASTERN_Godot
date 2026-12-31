extends VBoxContainer

## 合并盘面「行动」面板（#228）：把已就绪的合并层动作链接进联动初设视图。
## 本文件只做「选单位 → 列可达格 → 提交」与「断油 → 列来源 → 供油」这两条链的界面接线，
## 判据一律来自合并层与通规层：可达格取 `merged_movement.gd::plan_movement`，供油来源取
## `merged_fuel.gd::pending`，提交走 `merged_movement.gd::apply_action` 的统一分派。
## 面板不改写盘面状态：提交成功后把返回体交回宿主，由宿主写回并重投影。

const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedCombat := preload("res://works/linked-campaigns/runtime/merged_combat.gd")
const Style := preload("res://scripts/view/series_ui/series_theme.gd")

const ROW_LIMIT := 60
const SIDE_SHORT := {"soviet": "苏", "axis": "德"}
const REASON_LABELS := {
	"link:move-fuel": "断油",
	"link:move-strategic": "战略模式",
	"link:unit-mobility": "缺机动色",
}

signal submitted(value)      ## 提交成功，带后端返回体（宿主负责写回与重投影）
signal notice(text)          ## 拒绝原因或提示文案

var _game: Dictionary = {}
var _side := ""
var _pick := ""
var _filter := ""
var _loss_hex := ""                                                    ## 正在选战果的那一格
var _loss_view: Dictionary = {}                                         ## 掷骰返回体（选项清单就在里面）
var _losses := {"attacker": 0, "defender": 0}                            ## 当前选的选项损失步数

var _hint: Label
var _rows: VBoxContainer
var _filter_edit: LineEdit


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	add_child(Style.label("行动", Style.TEXT, 14))
	_filter_edit = LineEdit.new()
	_filter_edit.placeholder_text = "按格号 / 算子筛选"
	_filter_edit.text_changed.connect(_on_filter)
	add_child(_filter_edit)
	add_child(Style.button("列出本阶段可动算子", list_units, false))
	add_child(Style.button("列出可打目标格（战斗/进击）", list_targets, false))
	# 提示紧贴按钮、在列表之上：行数少时列表区会留白，提示若压在留白下方就离操作点太远。
	_hint = Style.label("", Style.DIM, 12)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 2)
	scroll.add_child(_rows)


## 宿主每轮投影后调用：换新盘面引用并复位选择。
func bind(game: Dictionary) -> void:
	_game = game
	_side = MergedCampaign.phase_actor(game) if not game.is_empty() else ""
	_pick = ""
	_clear_rows()
	_hint.text = ""

## 本阶段行动方（宿主判按钮可用性时用；空串表示当前阶段无合法行动方）。
func side() -> String:
	return _side


func _on_filter(text: String) -> void:
	_filter = text.strip_edges()
	if not _pick.is_empty():
		_pick_unit(_pick)
		return
	if _rows.get_child_count() > 0:
		list_units()


func _clear_rows() -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()


func _row(text: String, action: Callable, primary := false, meta: Dictionary = {}) -> void:
	var button := Style.button(text, action, primary)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 12)
	# 行携带自己代表的动作（调试与探针按 `action` 元数据核对点击结果，不解析显示文本）。
	if not meta.is_empty():
		button.set_meta("action", meta)
	_rows.add_child(button)


func _matches(text: String) -> bool:
	return _filter.is_empty() or text.to_lower().contains(_filter.to_lower())


## §6/§12.5：本阶段可动名单。名单本身由合并层算（含断油/战略/缺机动色的分类与可加油件数），
## 界面不重复推断判据，只按 `ready` / `reason` 出两种行。
func list_units() -> void:
	_clear_rows()
	_pick = ""
	if _game.is_empty() or _side == "":
		_hint.text = "当前阶段没有合法行动方。"
		return
	var rows: Array = MergedMovement.movable_units(_game, _side)
	if rows.is_empty():
		_hint.text = "本阶段没有可动的地面算子（移动只在移动阶段、由行动方操作）。"
		return
	var shown := 0
	var hidden := 0
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		var unit_id := str(row.get("unitId", ""))
		if not _matches("%s %s" % [hex, unit_id]):
			continue
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		var ready := bool(row.get("ready", false))
		var reason := str(row.get("reason", ""))
		var text := "%s %s · %s" % [hex, _short_id(unit_id), str(row.get("mobility", ""))]
		var meta := {"op": "pick", "unitId": unit_id, "hex": hex}
		if ready:
			_row("%s · 可动" % text, _pick_unit.bind(unit_id), true, meta)
			continue
		if reason == "link:move-fuel":
			var sources := int(row.get("fuelSources", 0))
			var hq := int(row.get("hqFuel", 0))
			_row("%s · 断油（可取 %d 处 / 司令部 %d）" % [text, sources, hq],
				_pick_unit.bind(unit_id), false, meta)
			continue
		_row("%s · %s" % [text, str(REASON_LABELS.get(reason, reason))],
			_pick_unit.bind(unit_id), false, meta)
	_hint.text = "可动 %d 件%s" % [rows.size(),
		"" if hidden == 0 else "（列表已截断，另有 %d 件请用筛选）" % hidden]


## §9.1/§9.2：本阶段可打的目标格（只读）。目标格与可参战攻方件都由 `merged_combat.gd` 判，
## 界面只把「守几件 / 攻几件」显示出来；点行做预判，不改盘面。
func list_targets() -> void:
	_clear_rows()
	_pick = ""
	if _game.is_empty() or _side == "":
		_hint.text = "当前阶段没有合法行动方。"
		return
	var rows: Array = MergedCombat.targets(_game, _side)
	if rows.is_empty():
		_hint.text = "本阶段没有可打的目标格（要在战斗/进击阶段，且我方参战件邻接敌军）。"
		return
	var shown := 0
	var hidden := 0
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		if not _matches(hex):
			continue
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		_row("%s · 守 %d / 攻 %d" % [hex, int(row.get("defenders", 0)), int(row.get("candidates", 0))],
			preview_battle.bind(hex), false, {"op": "target", "target": hex})
	_hint.text = "可打 %d 格%s · 点格看预判" % [rows.size(),
		"" if hidden == 0 else "（列表已截断，另有 %d 格请用筛选）" % hidden]


## 宣告步预判（战雾：只给战力比与地形/取费，不给战果列）。
func preview_battle(hex: String) -> void:
	_clear_rows()
	_pick = ""
	var ids: Array = MergedCombat.candidates(_game, _side, hex)
	if ids.is_empty():
		_hint.text = "%s 此刻没有可参战的攻方件（可能已断油或本阶段已攻）。" % hex
		return
	var previewed := MergedCombat.preview(_game, _side, {"unitIds": ids, "hex": hex})
	if not previewed.ok:
		_hint.text = "%s：%s" % [hex, str(previewed.get("errorMessage", "预判被拒绝"))]
		return
	var value: Dictionary = previewed.value if previewed.value is Dictionary else {}
	_hint.text = "%s 预判：攻 %s / 守 %s · %s · 攻费 %d 守费 %d · 参战 %d 件" % [hex,
		_number_label(value.get("attack")), _number_label(value.get("defense")),
		str(value.get("category", "")), int(value.get("attackCost", 0)),
		int(value.get("defenseCost", 0)), ids.size()]
	# 预判之下给「解算」：宣告→选地形→掷骰→结算一步走完（战果选项与补给付款先用缺省口径）。
	_row("解算 %s（掷骰 + 结算）" % hex, resolve_battle.bind(hex), true,
		{"op": "resolve", "target": hex})
	_row("掷骰后逐项选战果（%s）" % hex, roll_and_choose.bind(hex), false,
		{"op": "roll", "target": hex})


## 解算一条战斗：整链在 `merged_combat.gd::resolve` 里走完，面板只把结果与提示交回宿主。
## 被拒时停在某一步并把拒绝原文写进提示，不猜规则、不吞错。
func resolve_battle(hex: String) -> void:
	_clear_rows()
	var resolved := MergedCombat.resolve(_game, _side, hex)
	if not resolved.ok:
		_hint.text = "%s 解算停在「%s」：%s" % [hex, str(resolved.get("step", "")),
			str(resolved.get("errorMessage", "被拒绝"))]
		return
	var value: Dictionary = resolved.value if resolved.value is Dictionary else {}
	var notes: Array = value.get("notes", []) if value.get("notes") is Array else []
	var text := "%s 解算：%s（列 %d / 行 %d）· 攻 %s 守 %s · 地形 %s%s" % [hex,
		str(value.get("code", "")), int(value.get("column", 0)), int(value.get("row", 0)),
		_number_label(value.get("attack")), _number_label(value.get("defense")),
		str(value.get("terrain", "")),
		"" if notes.is_empty() else " · " + "、".join(notes)]
	if bool(value.get("retreat", false)):
		text += " · 守方需选撤退路线"
	_hint.text = text
	submitted.emit({"state": _game, "target": hex, "notice": text})


## 掷骰后逐项选战果（§9.9 选项损失）：先把结果码亮出来，再让玩家点双方各吃几步，最后点「结算」。
## 缺省都不吃 = 该撤就撤（§9.11b 未吃满的选项点数折成撤退格数）。两步都走 `merged_combat.gd`
## （`roll_only` / `finish`），面板不自己算义务、也不替玩家决定吃损。
func roll_and_choose(hex: String) -> void:
	_clear_rows()
	var rolled := MergedCombat.roll_only(_game, _side, hex)
	if not rolled.ok:
		_hint.text = "%s 掷骰停在「%s」：%s" % [hex, str(rolled.get("step", "")),
			str(rolled.get("errorMessage", "被拒绝"))]
		return
	_loss_hex = hex
	_losses = {"attacker": 0, "defender": 0}
	_loss_view = rolled.value if rolled.value is Dictionary else {}
	_show_loss_rows()


func _show_loss_rows() -> void:
	_clear_rows()
	var options: Dictionary = _loss_view.get("options", {}) if _loss_view.get("options") is Dictionary else {}
	var atk: Dictionary = options.get("attacker", {}) if options.get("attacker") is Dictionary else {}
	var dfn: Dictionary = options.get("defender", {}) if options.get("defender") is Dictionary else {}
	var notes: Array = _loss_view.get("notes", []) if _loss_view.get("notes") is Array else []
	_hint.text = "%s 掷骰：%s（列 %d / 行 %d）· 攻 %s 守 %s · 攻 o%d（吃 0..%d）· 守 o%d（吃 0..%d）%s" % [
		_loss_hex, str(_loss_view.get("code", "")), int(_loss_view.get("column", 0)),
		int(_loss_view.get("row", 0)), _number_label(_loss_view.get("attack")),
		_number_label(_loss_view.get("defense")), int(atk.get("option", 0)), int(atk.get("max", 0)),
		int(dfn.get("option", 0)), int(dfn.get("max", 0)),
		"" if notes.is_empty() else " · " + "、".join(notes)]
	_row("结算（攻吃 %d / 守吃 %d）" % [int(_losses["attacker"]), int(_losses["defender"])],
		_finish_losses.bind(_loss_hex), true, {"op": "settle", "target": _loss_hex})
	for n in range(int(atk.get("max", 0)) + 1):
		_row("攻方吃 %d 步（强制 %d / 可用 %d）" % [n, int(atk.get("mandatory", 0)),
			int(atk.get("available", 0))], _choose_loss.bind("attacker", n), false,
			{"op": "loss", "side": "attacker", "n": n})
	for n in range(int(dfn.get("max", 0)) + 1):
		_row("守方吃 %d 步（强制 %d / 可用 %d）" % [n, int(dfn.get("mandatory", 0)),
			int(dfn.get("available", 0))], _choose_loss.bind("defender", n), false,
			{"op": "loss", "side": "defender", "n": n})


func _choose_loss(key: String, n: int) -> void:
	_losses[key] = n
	_show_loss_rows()


func _finish_losses(hex: String) -> void:
	_clear_rows()
	# `finish` 认的是 `attackingLosses`/`defendingLosses`，面板内部键是 `attacker`/`defender`，
	# 落盘前做一次映射；直接传内部键会让选的吃损步数被读成 0。
	var losses := {"attackingLosses": int(_losses["attacker"]),
		"defendingLosses": int(_losses["defender"])}
	var settled := MergedCombat.finish(_game, _side, hex, losses)
	if not settled.ok:
		_hint.text = "%s 结算停在「%s」：%s" % [hex, str(settled.get("step", "")),
			str(settled.get("errorMessage", "被拒绝"))]
		return
	var value: Dictionary = settled.value if settled.value is Dictionary else {}
	var text := "%s 结算：%s（列 %d / 行 %d）· 攻 %s 守 %s · 吃损 攻 %d 守 %d%s" % [hex,
		str(value.get("code", "")), int(value.get("column", 0)), int(value.get("row", 0)),
		_number_label(value.get("attack")), _number_label(value.get("defense")),
		int(_losses["attacker"]), int(_losses["defender"]),
		"" if not bool(value.get("retreat", false)) else " · 守方需选撤退路线"]
	_hint.text = text
	submitted.emit({"state": _game, "target": hex, "notice": text})

## 点一枚算子：本层先算可达格；被断油拦下时改列供油来源（供完再回来走子）。
func _pick_unit(unit_id: String) -> void:
	_clear_rows()
	_pick = unit_id
	if _game.is_empty() or _side == "":
		return
	var planned := MergedMovement.plan_movement(_game, _side, unit_id)
	if planned.ok:
		_list_reach(unit_id, planned.value)
		return
	var code := str(planned.get("errorCode", ""))
	# 断油有两处口子：合并层自己的 `link:move-fuel` 与 L1 `ground_movement.gd` 的 `move:fuel`
	# （可达搜索先返回后者），两者都按「先供油」处理，不把玩家堵在提示里。
	if code == "link:move-fuel" or code == "move:fuel":
		_list_fuel(unit_id)
		return
	_hint.text = "%s：%s" % [_short_id(unit_id), str(planned.get("errorMessage", "不可移动"))]


## 可达格逐行；格按路径代价升序，便于先看最近的一圈。
func _list_reach(unit_id: String, value: Dictionary) -> void:
	var paths: Dictionary = value.get("paths", {}) if value.get("paths") is Dictionary else {}
	var costs: Dictionary = value.get("costs", {}) if value.get("costs") is Dictionary else {}
	if paths.is_empty():
		_hint.text = "%s 此刻没有可达格。" % _short_id(unit_id)
		return
	var hexes: Array = paths.keys()
	hexes.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float(costs.get(a, 0.0)) < float(costs.get(b, 0.0)))
	var shown := 0
	var hidden := 0
	for raw_hex: Variant in hexes:
		var hex := str(raw_hex)
		if not _matches(hex):
			continue
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		_row("→ %s · %s MP" % [hex, _cost_label(costs.get(raw_hex, 0.0))],
			move_to.bind(hex), shown == 1, {"op": "move", "target": hex, "unitId": unit_id})
	if shown == 0:
		_hint.text = "没有符合筛选的可达格。"
		return
	_hint.text = "%s 可达 %d 格%s · 点格落子" % [_short_id(unit_id), hexes.size(),
		"" if hidden == 0 else "（已截断 %d 格，请用筛选）" % hidden]


## §12.5c-C：断油时的付款来源（只列合并层判过可支取的站/车），点一处即付 1T。
func _list_fuel(unit_id: String) -> void:
	var pending := MergedMovement.fuel_pending(_game, _side, unit_id)
	if not pending.ok:
		_hint.text = "%s：%s" % [_short_id(unit_id), str(pending.get("errorMessage", "无法供油"))]
		return
	var value: Dictionary = pending.value if pending.value is Dictionary else {}
	var sources: Array = value.get("sources", []) if value.get("sources") is Array else []
	if sources.is_empty():
		_hint.text = "%s 断油，且本阶段取不到可支取的补给。" % _short_id(unit_id)
		return
	for raw: Variant in sources:
		if not raw is Dictionary:
			continue
		var source: Dictionary = raw
		_row("加油 · %s（库存 %dT）" % [str(source.get("hex", "")), int(source.get("tokens", 0))],
			_pay_fuel.bind(unit_id + "|" + str(source.get("id", ""))), false,
			{"op": "fuel", "unitId": unit_id, "source": str(source.get("id", ""))})
	_hint.text = "%s 断油（§12.5）：选一处补给付 %dT，付完即可走子。" % [_short_id(unit_id),
		int(value.get("tokens", 1))]


func move_to(hex: String) -> void:
	if _pick.is_empty():
		return
	var result := MergedMovement.apply_action(_game, _side,
		{"type": "move-ground", "unitId": _pick, "target": hex})
	if not result.ok:
		notice.emit(str(result.get("errorMessage", "移动被拒绝")))
		return
	_pick = ""
	submitted.emit(result.value)


func _pay_fuel(encoded: String) -> void:
	var parts := encoded.split("|", true, 1)
	if parts.size() < 2:
		return
	var unit_id := str(parts[0])
	var result := MergedMovement.apply_action(_game, _side,
		{"type": "fuel-unit", "unitId": unit_id, "source": str(parts[1])})
	if not result.ok:
		notice.emit(str(result.get("errorMessage", "供油被拒绝")))
		return
	submitted.emit(result.value)


func _short_id(unit_id: String) -> String:
	var parts := unit_id.split(":")
	if parts.size() <= 2:
		return unit_id
	return str(parts[parts.size() - 1])


func _cost_label(raw: Variant) -> String:
	if not (raw is float or raw is int):
		return "—"
	var value := float(raw)
	return str(int(value)) if value == floorf(value) else str(value)


## 战力比之类的小数：整数不拖小数点，其余保留一位。
func _number_label(raw: Variant) -> String:
	if not (raw is float or raw is int):
		return "—"
	var value := float(raw)
	return str(int(value)) if value == floorf(value) else "%.1f" % value
