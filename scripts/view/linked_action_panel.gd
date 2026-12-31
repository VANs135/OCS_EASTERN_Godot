extends VBoxContainer

## 合并盘面「行动」面板（#228）：把已就绪的合并层动作链接进联动初设视图。
## 本文件只做界面接线，判据一律来自合并层与通规层：可达格取 `merged_movement.gd::plan_movement`，
## 供油来源取 `merged_fuel.gd::pending`，提交走 `merged_movement.gd::apply_action` 的统一分派；
## 战斗取 `merged_combat.gd`（目标格/预判、§9.5 `attack_sources`、§9.11/§9.13a `pending_task`）。
## 炮击取 `merged_barrage.gd`（§10.0 炮兵清单 `batteries`、§10.1a 目标格 `targets`、§10.0a 目标方选损窗）。
## 面板不改写盘面状态：提交成功后把返回体交回宿主，由宿主写回并重投影。

const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedCombat := preload("res://works/linked-campaigns/runtime/merged_combat.gd")
const MergedBarrage := preload("res://works/linked-campaigns/runtime/merged_barrage.gd")
const Style := preload("res://scripts/view/series_ui/series_theme.gd")

const ROW_LIMIT := 60
const SIDE_SHORT := {"soviet": "苏", "axis": "德"}
const REASON_LABELS := {
	"link:move-fuel": "断油",
	"link:move-strategic": "战略模式",
	"link:unit-mobility": "缺机动色",
}
const BARRAGE_REASON_LABELS := {
	"link:barrage-spent": "本阶段已行动",
	"link:barrage-battery": "当前模式不可炮击",
	"link:barrage-range": "没有射程",
}
const BARRAGE_KIND_LABELS := {"combat-units": "战斗单位", "airbase": "机场", "port": "港口"}

signal submitted(value)      ## 提交成功，带后端返回体（宿主负责写回与重投影）
signal notice(text)          ## 拒绝原因或提示文案

var _game: Dictionary = {}
var _side := ""
var _pick := ""
var _filter := ""
var _loss_hex := ""                                                    ## 正在选战果的那一格
var _loss_view: Dictionary = {}                                         ## 掷骰返回体（选项清单就在里面）
var _losses := {"attacker": 0, "defender": 0}                            ## 当前选的选项损失步数
var _target_hex := ""                                                    ## 预判中的目标格（§9.5 补给源按格保留）
var _attack_source := ""                                                 ## §9.5 点名的攻方战斗补给源（空 = 内部库存）
var _pending_unit := ""                                                  ## §9.11 正在选撤退路线的件
var _advance_pick: Array = []                                            ## §9.13a 战后推进已勾选的件
var _barrage_ids: Array = []                                             ## §10.0 选中的本方炮兵
var _barrage_hex := ""                                                   ## §10.1a 预判中的炮击目标格
var _barrage_kind := "combat-units"                                      ## §10.0d 目标类别
var _barrage_source := ""                                                ## §10.1b 点名的炮击付款来源（空 = 首个可用来源）
var _barrage_loss_alloc: Dictionary = {}                                 ## §10.0a 目标方步损分配（unitId → 步数）
var _barrage_loss_view: Dictionary = {}                                  ## `losses_preview` 返回体
var _list_mode := ""                                                     ## 行区当前列表（筛选重列按它回到同一张表）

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
	add_child(Style.button("列出本方炮兵（炮击）", list_barrage_batteries, false))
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


## 盘上挂着待作答的结算时，凡会清行区另出列表的入口（列可动件 / 列目标格 / 列炮兵 / 筛选重列）
## 都先弹回答题窗（§9.11 撤退路线 / §9.13a 战后推进 / §10.0a 炮击选损），免得待办行被普通列表冲掉后无处可回。
## 返回真表示已改排待办、调用方应直接收手。
func _pending_first() -> bool:
	if not _pending_task().is_empty():
		_show_pending()
		_hint.text += "（待办未清，先选一项）"
		return true
	if not _barrage_loss_pending().is_empty():
		_show_barrage_loss()
		_hint.text += "（炮击步损待分配）"
		return true
	return false


## 宿主每轮投影后调用：换新盘面引用并复位选择；盘上还挂着待作答的结算（§9.11 撤退路线 /
## §9.13a 战后推进 / §10.0a 炮击选损）就直接把那一步摊开，玩家不必再点任何按钮。
func bind(game: Dictionary) -> void:
	_game = game
	_side = MergedCampaign.phase_actor(game) if not game.is_empty() else ""
	_pick = ""
	_loss_hex = ""
	_loss_view = {}
	_target_hex = ""
	_attack_source = ""
	_pending_unit = ""
	_advance_pick = []
	_barrage_ids = []
	_barrage_hex = ""
	_barrage_kind = "combat-units"
	_barrage_source = ""
	_barrage_loss_alloc = {}
	_barrage_loss_view = {}
	_clear_rows()
	_hint.text = ""
	if not _pending_task().is_empty():
		_show_pending()
	elif not _barrage_loss_pending().is_empty():
		_show_barrage_loss()

## 本阶段行动方（宿主判按钮可用性时用；空串表示当前阶段无合法行动方）。
func side() -> String:
	return _side


func _on_filter(text: String) -> void:
	_filter = text.strip_edges()
	if not _pick.is_empty():
		_pick_unit(_pick)
		return
	if _list_mode == "barrage":
		list_barrage_batteries()
		return
	if _list_mode == "barrage-targets" and not _barrage_ids.is_empty():
		_pick_barrage_battery(str(_barrage_ids[0]))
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
	if _pending_first():
		return
	_list_mode = "units"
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
	if _pending_first():
		return
	_list_mode = "targets"
	_clear_rows()
	_pick = ""
	_target_hex = ""
	_attack_source = ""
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


## 宣告步预判（战雾：只给战力比与地形/取费，不给战果列）；§9.5 顺带把可点的攻击战斗补给源列出来。
func preview_battle(hex: String) -> void:
	_clear_rows()
	_pick = ""
	if _target_hex != hex:
		_target_hex = hex
		_attack_source = ""
	var ids: Array = MergedCombat.candidates(_game, _side, hex)
	if ids.is_empty():
		_hint.text = "%s 此刻没有可参战的攻方件（可能已断油或本阶段已攻）。" % hex
		return
	var previewed := MergedCombat.preview(_game, _side, {"unitIds": ids, "hex": hex})
	if not previewed.ok:
		_hint.text = "%s：%s" % [hex, str(previewed.get("errorMessage", "预判被拒绝"))]
		return
	var value: Dictionary = previewed.value if previewed.value is Dictionary else {}
	var supplied := MergedCombat.attack_sources(_game, _side, hex, ids)
	var sources: Array = []
	if supplied.ok and supplied.value is Dictionary:
		var sv: Dictionary = supplied.value
		sources = sv.get("attackSources", []) if sv.get("attackSources") is Array else []
	# 点名的源已不在清单里（盘面变了 / 库存花光了）就退回内部库存，免得静默拿错源掷骰。
	if _attack_source != "" and not _has_source(sources, _attack_source):
		_attack_source = ""
	_hint.text = "%s 预判：攻 %s / 守 %s · %s · 攻费 %d 守费 %d · 参战 %d 件 · 补给：%s" % [hex,
		_number_label(value.get("attack")), _number_label(value.get("defense")),
		str(value.get("category", "")), int(value.get("attackCost", 0)),
		int(value.get("defenseCost", 0)), ids.size(),
		"内部库存" if _attack_source == "" else _source_label(sources, _attack_source)]
	# 预判之下给「解算」：宣告→选地形→掷骰→结算一步走完（战果选项走缺省；撤退/推进的待办
	# 由 `_show_pending` 接续）。撤退路线一律留给玩家点。
	_row("解算 %s（掷骰 + 结算）" % hex, resolve_battle.bind(hex), true,
		{"op": "resolve", "target": hex})
	_row("掷骰后逐项选战果（%s）" % hex, roll_and_choose.bind(hex), false,
		{"op": "roll", "target": hex})
	# §9.5：指定攻方战斗补给源（掷骰认 `attackSource`）。不点时各参战件先用内部库存，
	# 内部库存不够才按缺省取清单首个源。
	_row("攻击补给：内部库存（缺省）%s" % ("  ✓" if _attack_source == "" else ""),
		_pick_source.bind(""), _attack_source == "", {"op": "source", "source": ""})
	for raw: Variant in sources:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		_row("攻击补给：%s · 库存 %dT%s" % [str(row.get("hex", "")), int(row.get("tokens", 0)),
			"  ✓" if _attack_source == id else ""], _pick_source.bind(id),
			_attack_source == id, {"op": "source", "source": id, "hex": str(row.get("hex", ""))})


## §9.5 点选攻方战斗补给源（空串 = 内部库存）；只改下一次掷骰的付款口径，不动盘面。
func _pick_source(source_id: String) -> void:
	_attack_source = source_id
	if _target_hex != "":
		preview_battle(_target_hex)


## 掷骰 / 解算共用的面板选项：撤退路线一律交玩家点；点了补给源就带上 `attackSource`。
func _battle_options() -> Dictionary:
	var options := {"chooseRetreat": true}
	if _attack_source != "":
		options["attackSource"] = _attack_source
	return options


func _has_source(sources: Array, source_id: String) -> bool:
	for raw: Variant in sources:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == source_id:
			return true
	return false


func _source_label(sources: Array, source_id: String) -> String:
	for raw: Variant in sources:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == source_id:
			var row: Dictionary = raw
			return "%s（库存 %dT）" % [str(row.get("hex", "")), int(row.get("tokens", 0))]
	return source_id


## 解算一条战斗：整链在 `merged_combat.gd::resolve` 里走完，面板只把结果与提示交回宿主。
## 被拒时停在某一步并把拒绝原文写进提示，不猜规则、不吞错。
func resolve_battle(hex: String) -> void:
	_clear_rows()
	var resolved := MergedCombat.resolve(_game, _side, hex, _battle_options())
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
	var rolled := MergedCombat.roll_only(_game, _side, hex, _battle_options())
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
	# 落盘前做一次映射；直接传内部键会让选的吃损步数被读成 0。`chooseRetreat` 恒为真：
	# 只要有件要撤，就停在 §9.11 待办等玩家点路线，不替玩家默认取第一条。
	var action := _battle_options()
	action["attackingLosses"] = int(_losses["attacker"])
	action["defendingLosses"] = int(_losses["defender"])
	var settled := MergedCombat.finish(_game, _side, hex, action)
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


## 盘上挂着的战果待办（归一形状由 `merged_combat.gd::pending_task` 给，判据不在界面）。
func _pending_task() -> Dictionary:
	if _game.is_empty():
		return {}
	return MergedCombat.pending_task(_game)


## §9.11 / §9.13a 的战果待办入口：撤退路线逐件点，全落完（或本来就不用撤）再摊战后推进。
func _show_pending() -> void:
	var task := _pending_task()
	if task.is_empty():
		return
	match str(task.get("kind", "")):
		"retreat":
			_show_retreat(task)
		"advance":
			_show_advance(task)


## §9.11：撤退件可选路线全在 `task.routes`（每条含起点、依次相邻、末格为落点），点一条即落位；
## 队列里还有下一件就继续摊下一件的路线。
func _show_retreat(task: Dictionary) -> void:
	_clear_rows()
	_pending_unit = str(task.get("unitId", ""))
	var hex := str(task.get("hex", ""))
	var routes: Array = task.get("routes", []) if task.get("routes") is Array else []
	var remaining := int(task.get("remaining", 0))
	if routes.is_empty():
		_hint.text = "撤退（§9.11）：%s 自 %s 没有可用路线。" % [_short_id(_pending_unit), hex]
		return
	var shown := 0
	for raw: Variant in routes:
		if not raw is Array or (raw as Array).is_empty():
			continue
		if shown >= ROW_LIMIT:
			break
		shown += 1
		var path: Array = raw
		_row("撤退 · %s：%s（%d 格）" % [_short_id(_pending_unit), _path_text(path), path.size() - 1],
			_choose_retreat.bind(path), shown == 1,
			{"op": "retreat", "unitId": _pending_unit, "path": path})
	_hint.text = "撤退（§9.11）：%s 自 %s 可选 %d 条路线%s%s · 点一条落位" % [_short_id(_pending_unit),
		hex, routes.size(), "" if routes.size() <= ROW_LIMIT else "（只列前 %d 条）" % ROW_LIMIT,
		"" if remaining <= 1 else " · 另有 %d 件待选" % (remaining - 1)]


func _choose_retreat(path: Array) -> void:
	_clear_rows()
	var result := MergedCombat.choose_retreat_path(_game, _side, {"path": path})
	if not result.ok:
		_hint.text = "撤退（§9.11）：%s" % str(result.get("errorMessage", "被拒绝"))
		return
	var dest := str(path[path.size() - 1]) if path.size() > 0 else ""
	var text := "撤退：%s 退至 %s" % [_short_id(_pending_unit), dest]
	_hint.text = text
	submitted.emit({"state": _game, "notice": text})


## §9.13a：战后推进。可推进件全可勾（默认全不勾，要玩家自己点）；确认只带已勾的件，
## 「不推进」带空名单清掉待办，两条路都把这一格的一次战斗收尾。
func _show_advance(task: Dictionary) -> void:
	_clear_rows()
	var ids: Array = task.get("unitIds", []) if task.get("unitIds") is Array else []
	var hex := str(task.get("hex", ""))
	var units: Dictionary = _game.get("units", {}) if _game.get("units") is Dictionary else {}
	var picked := 0
	for raw: Variant in ids:
		if _advance_pick.has(str(raw)):
			picked += 1
	_row("确认推进（已选 %d / 可推进 %d）" % [picked, ids.size()], _confirm_advance, true,
		{"op": "advance-confirm", "count": picked})
	_row("不推进（结束战后推进）", _decline_advance, false, {"op": "advance-decline"})
	for raw: Variant in ids:
		var id := str(raw)
		var unit: Dictionary = units.get(id, {}) if units.get(id) is Dictionary else {}
		_row("推进 · %s 自 %s → %s（%s）" % [_short_id(id), str(unit.get("hex", "")), hex,
			"✓ 已选" if _advance_pick.has(id) else "未选"], _toggle_advance.bind(id), false,
			{"op": "advance", "unitId": id})
	_hint.text = "战后推进（§9.13a）：%s 可推进 %d 件 · 点行勾选，再点确认" % [hex, ids.size()]


func _toggle_advance(unit_id: String) -> void:
	if _advance_pick.has(unit_id):
		_advance_pick.erase(unit_id)
	else:
		_advance_pick.append(unit_id)
	_show_pending()


func _confirm_advance() -> void:
	_advance_into(_advance_pick.duplicate())


func _decline_advance() -> void:
	_advance_into([])


func _advance_into(ids: Array) -> void:
	var task := _pending_task()
	if task.is_empty() or str(task.get("kind", "")) != "advance":
		return
	var hex := str(task.get("hex", ""))
	_clear_rows()
	var result := MergedCombat.advance(_game, _side, {"unitIds": ids})
	if not result.ok:
		_hint.text = "战后推进（§9.13a）：%s" % str(result.get("errorMessage", "被拒绝"))
		return
	_advance_pick = []
	var text := "放弃战后推进（%s）" % hex
	if not ids.is_empty():
		var names := PackedStringArray()
		for raw: Variant in ids:
			names.append(_short_id(str(raw)))
		text = "战后推进：%s 进入 %s" % ["、".join(names), hex]
	_hint.text = text
	submitted.emit({"state": _game, "notice": text})


## 本阶段视图快照（合并层 `state_view` 的薄封装；炮击链的预览/开火都要它）。
func _view(side: String) -> Dictionary:
	if _game.is_empty():
		return {}
	return MergedMovement.state_view(_game, side)


## §10.0/§10.1a：本阶段本方炮兵清单（只读）。名单与「能否开火」由 `merged_barrage.gd::batteries`
## 判，界面只把印面轰炸值/射程与不能开火的原因标出来；点一门进入目标格选择。
func list_barrage_batteries() -> void:
	if _pending_first():
		return
	_list_mode = "barrage"
	_clear_rows()
	_pick = ""
	_barrage_ids = []
	_barrage_hex = ""
	_barrage_source = ""
	if _game.is_empty() or _side == "":
		_hint.text = "当前阶段没有合法行动方。"
		return
	var listed := MergedBarrage.batteries(_game, _view(_side), _side)
	if not listed.ok:
		_hint.text = "炮击（§10.0）：%s" % str(listed.get("errorMessage", "当前不可炮击"))
		return
	var value: Dictionary = listed.value if listed.value is Dictionary else {}
	var rows: Array = value.get("batteries", []) if value.get("batteries") is Array else []
	if rows.is_empty():
		_hint.text = "本方盘上没有带轰炸值的炮兵。"
		return
	var shown := 0
	var hidden := 0
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		var hex := str(row.get("hex", ""))
		if not _matches("%s %s %s" % [hex, id, str(row.get("name", ""))]):
			continue
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		var text := "%s %s · 轰炸 %s · 射程 %d" % [hex, _short_id(id),
			_number_label(row.get("barrage")), int(row.get("range", 0))]
		var meta := {"op": "barrage-battery", "unitId": id, "hex": hex}
		if bool(row.get("ready", false)):
			_row("%s · 可炮击" % text, _pick_barrage_battery.bind(id), shown == 1, meta)
			continue
		_row("%s · %s" % [text, str(BARRAGE_REASON_LABELS.get(str(row.get("reason", "")),
			str(row.get("message", "不可炮击"))))], _pick_barrage_battery.bind(id), false, meta)
	_hint.text = "本方炮兵 %d 门%s · 点一门列射程内目标" % [rows.size(),
		"" if hidden == 0 else "（列表已截断，另有 %d 门请用筛选）" % hidden]


## §10.1a：选定炮兵后列射程内可炮击的目标格（只读；判据是 `merged_barrage.gd::targets` 的 L1 预判）。
func _pick_barrage_battery(unit_id: String) -> void:
	_clear_rows()
	_list_mode = "barrage-targets"
	_barrage_ids = [unit_id]
	_barrage_hex = ""
	_barrage_source = ""
	var listed := MergedBarrage.targets(_game, _view(_side), _side, _barrage_ids)
	if not listed.ok:
		_hint.text = "炮击（§10.0）：%s" % str(listed.get("errorMessage", "该炮兵此刻不可炮击"))
		return
	var value: Dictionary = listed.value if listed.value is Dictionary else {}
	var rows: Array = value.get("targets", []) if value.get("targets") is Array else []
	if rows.is_empty():
		_hint.text = "%s 射程内没有可炮击的目标格（或本阶段已轰，或拿不到轰炸费用补给）。" % _short_id(unit_id)
		return
	var shown := 0
	var hidden := 0
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var hex := str(row.get("hex", ""))
		var kind := str(row.get("kind", "combat-units"))
		if not _matches("%s %s" % [hex, kind]):
			continue
		if shown >= ROW_LIMIT:
			hidden += 1
			continue
		shown += 1
		_row("%s · %s" % [hex, _barrage_target_text(row)], preview_barrage.bind(hex, kind), shown == 1,
			{"op": "barrage-target", "hex": hex, "kind": kind})
	_hint.text = "射程内可炮击目标 %d 个%s · 点格看预判" % [rows.size(),
		"" if hidden == 0 else "（列表已截断，另有 %d 个请用筛选）" % hidden]


func _barrage_target_text(row: Dictionary) -> String:
	var kind := str(row.get("kind", "combat-units"))
	var label := str(BARRAGE_KIND_LABELS.get(kind, kind))
	if kind == "combat-units":
		label += " %d 件" % int(row.get("defenders", 0))
	return "%s · 轰炸 %s · 列 %d→%d · 费 %dT" % [label, _number_label(row.get("strength")),
		int(row.get("initialColumn", 0)), int(row.get("column", 0)), int(row.get("cost", 0))]


## §10.0/§10.1b：炮击预判（只读，不动盘面）。给两种开火方式与付款源行：
## 「开火（步损交目标方选）」走 §10.0a 选损窗，「开火并当场扣步」不留 pending。
func preview_barrage(hex: String, kind: String) -> void:
	_clear_rows()
	if _barrage_hex != hex or _barrage_kind != kind:
		_barrage_source = ""
	_barrage_hex = hex
	_barrage_kind = kind
	var planned := MergedBarrage.preview(_game, _view(_side), _side,
		{"unitIds": _barrage_ids, "target": hex, "targetKind": kind})
	if not planned.ok:
		_hint.text = "%s 炮击预判：%s" % [hex, str(planned.get("errorMessage", "被拒绝"))]
		return
	var value: Dictionary = planned.value if planned.value is Dictionary else {}
	var sources: Array = value.get("sources", []) if value.get("sources") is Array else []
	if _barrage_source != "" and not _has_source(sources, _barrage_source):
		_barrage_source = ""
	var spotter := ""
	if kind == "combat-units":
		spotter = " · 正确观察员 ✓" if bool(value.get("hasSpotter", false)) else " · 无正确观察员"
	_hint.text = "%s 炮击预判：%s · 轰炸值 %s · 列 %d→%d（偏移 %s）· 费 %dT · 补给来源 %d 处%s" % [hex,
		str(BARRAGE_KIND_LABELS.get(kind, kind)), _number_label(value.get("strength")),
		int(value.get("initialColumn", 0)), int(value.get("column", 0)),
		_signed_label(int(value.get("shiftSum", 0))), int(value.get("cost", 0)), sources.size(), spotter]
	_row("开火（步损交目标方选 §10.0a）", _fire_barrage.bind(true), true,
		{"op": "barrage-fire", "defer": true, "target": hex, "kind": kind})
	_row("开火并当场扣步（不留待办）", _fire_barrage.bind(false), false,
		{"op": "barrage-fire", "defer": false, "target": hex, "kind": kind})
	_row("炮击补给：首个可用来源（缺省）%s" % ("  ✓" if _barrage_source == "" else ""),
		_pick_barrage_source.bind(""), _barrage_source == "", {"op": "barrage-source", "source": ""})
	for raw: Variant in sources:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		_row("炮击补给：%s · 库存 %dT%s" % [str(row.get("hex", "")), int(row.get("tokens", 0)),
			"  ✓" if _barrage_source == id else ""], _pick_barrage_source.bind(id),
			_barrage_source == id, {"op": "barrage-source", "source": id, "hex": str(row.get("hex", ""))})


## §10.1b 点选炮击付款来源（空串 = 首个可用来源，由 L1 `pay_work` 取 `sources[0]`）；只改下一次开火的付款口径。
func _pick_barrage_source(source_id: String) -> void:
	_barrage_source = source_id
	if _barrage_hex != "":
		preview_barrage(_barrage_hex, _barrage_kind)


## §10.0/§10.0a 开火：整链在 `merged_barrage.gd::fire`（内含 L1 预判/掷骰/结算/扣款），
## 面板只把 report 交回宿主；带步损时 bind 会接 §10.0a 选损窗。
func _fire_barrage(defer: bool) -> void:
	if _barrage_hex == "" or _barrage_ids.is_empty():
		return
	_clear_rows()
	var hex := _barrage_hex
	var action := {"unitIds": _barrage_ids.duplicate(), "target": hex, "targetKind": _barrage_kind,
		"deferLosses": defer}
	if _barrage_source != "":
		action["source"] = _barrage_source
	var fired := MergedBarrage.fire(_game, _view(_side), _side, action)
	if not fired.ok:
		_hint.text = "%s 炮击被拒：%s" % [hex, str(fired.get("errorMessage", "被拒绝"))]
		return
	var value: Dictionary = fired.value if fired.value is Dictionary else {}
	var report: Dictionary = value.get("report", {}) if value.get("report") is Dictionary else {}
	var dice: Array = report.get("dice", []) if report.get("dice") is Array else []
	var text := "%s 炮击：%s（骰 %s）· 轰炸值 %s · 列 %d · 费 %dT · 来源 %s%s" % [hex,
		str(report.get("code", "")), _dice_text(dice), _number_label(report.get("strength")),
		int(report.get("column", 0)), int(report.get("cost", 0)),
		_short_id(str(report.get("source", ""))), " · DG 全格混乱" if bool(report.get("dg", false)) else ""]
	if bool(report.get("awaitingAllocation", false)):
		text += " · 步损 %d 步待目标方分配" % int(report.get("lossRequired", 0))
	elif int(report.get("stepLosses", 0)) > 0:
		text += " · 步损 %d 步（当场扣）" % int(report.get("stepLosses", 0))
	var destroyed: Array = report.get("destroyed", []) if report.get("destroyed") is Array else []
	if not destroyed.is_empty():
		text += " · 消灭 %d 件" % destroyed.size()
	_hint.text = text
	submitted.emit({"state": _game, "notice": text})


## §10.0a 挂起的炮击步损结算（目标方分配窗）；无挂起返回空字典。
func _barrage_loss_pending() -> Dictionary:
	if _game.is_empty():
		return {}
	var pending: Variant = _game.get("pending", {})
	if pending is Dictionary and str((pending as Dictionary).get("kind", "")) == "barrage-losses":
		return pending
	return {}


## §10.0a 目标方选损窗：候选与所需步数由 `merged_barrage.gd::losses_preview` 给（L1 同口径），
## 点「＋/－」在候选单位间摊步数，凑满 `required` 后「提交」走 `losses_resolve`（仅目标方可提交）。
func _show_barrage_loss() -> void:
	_clear_rows()
	var pending := _barrage_loss_pending()
	if pending.is_empty():
		return
	var owner := str(pending.get("side", ""))
	var previewed := MergedBarrage.losses_preview(_game, _view(owner), owner)
	if not previewed.ok:
		_hint.text = "炮击选损（§10.0a）：%s" % str(previewed.get("errorMessage", "无法列损失候选"))
		return
	_barrage_loss_view = previewed.value if previewed.value is Dictionary else {}
	var candidates: Array = _barrage_loss_view.get("candidates", []) \
		if _barrage_loss_view.get("candidates") is Array else []
	var required := int(_barrage_loss_view.get("required", 0))
	var target := str(_barrage_loss_view.get("target", ""))
	# 候选变了（盘面换了 / 单位已灭）就清掉不在名单里的分配。
	var valid := {}
	for raw: Variant in candidates:
		if raw is Dictionary:
			valid[str((raw as Dictionary).get("id", ""))] = true
	for raw_id: Variant in _barrage_loss_alloc.keys():
		if not valid.has(str(raw_id)):
			_barrage_loss_alloc.erase(raw_id)
	var total := _barrage_loss_total(candidates)
	_row("提交炮击损失（已分 %d / 需 %d）" % [total, required], _submit_barrage_loss, total == required,
		{"op": "barrage-loss-submit", "total": total, "required": required})
	for raw: Variant in candidates:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		var avail := int(row.get("steps", 0))
		var alloc := int(_barrage_loss_alloc.get(id, 0))
		var label := "%s · %s" % [_short_id(id), str(row.get("ref", ""))]
		_row("＋ 分摊 %s（已分 %d / 可用 %d）" % [label, alloc, avail],
			_bump_barrage_loss.bind(id, 1), false, {"op": "barrage-loss-add", "unitId": id, "steps": alloc})
		_row("－ 分摊 %s（已分 %d）" % [label, alloc],
			_bump_barrage_loss.bind(id, -1), false, {"op": "barrage-loss-sub", "unitId": id, "steps": alloc})
	_hint.text = "炮击选损（§10.0a）：%s 结果 %s%s · 需 %d 步 · 由%s分配（已分 %d）%s" % [target,
		str(_barrage_loss_view.get("code", "")), " · DG" if bool(_barrage_loss_view.get("dg", false)) else "",
		required, str(SIDE_SHORT.get(owner, owner)), total,
		" · 点提交落盘" if total == required else (" · 超出所需步数，请先减回去" if total > required else " · 凑满所需步数再提交")]


func _barrage_loss_total(candidates: Array) -> int:
	var total := 0
	for raw: Variant in candidates:
		if raw is Dictionary:
			total += int(_barrage_loss_alloc.get(str((raw as Dictionary).get("id", "")), 0))
	return total


func _bump_barrage_loss(unit_id: String, delta: int) -> void:
	var avail := 0
	var candidates: Array = _barrage_loss_view.get("candidates", []) \
		if _barrage_loss_view.get("candidates") is Array else []
	for raw: Variant in candidates:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == unit_id:
			avail = int((raw as Dictionary).get("steps", 0))
			break
	var next := clampi(int(_barrage_loss_alloc.get(unit_id, 0)) + delta, 0, avail)
	if next <= 0:
		_barrage_loss_alloc.erase(unit_id)
	else:
		_barrage_loss_alloc[unit_id] = next
	_show_barrage_loss()


func _submit_barrage_loss() -> void:
	var pending := _barrage_loss_pending()
	if pending.is_empty():
		return
	var owner := str(pending.get("side", ""))
	var target := str(_barrage_loss_view.get("target", pending.get("target", "")))
	var candidates: Array = _barrage_loss_view.get("candidates", []) \
		if _barrage_loss_view.get("candidates") is Array else []
	var allocations: Array = []
	for raw: Variant in candidates:
		if not raw is Dictionary:
			continue
		var id := str((raw as Dictionary).get("id", ""))
		var steps := int(_barrage_loss_alloc.get(id, 0))
		if steps > 0:
			allocations.append({"unitId": id, "steps": steps})
	_clear_rows()
	var resolved := MergedBarrage.losses_resolve(_game, _view(owner), owner, allocations)
	if not resolved.ok:
		_hint.text = "炮击选损（§10.0a）：%s" % str(resolved.get("errorMessage", "被拒绝"))
		return
	var value: Dictionary = resolved.value if resolved.value is Dictionary else {}
	var report: Dictionary = value.get("report", {}) if value.get("report") is Dictionary else {}
	var destroyed: Array = report.get("destroyed", []) if report.get("destroyed") is Array else []
	_barrage_loss_alloc = {}
	var text := "炮击损失分配（%s）：%s 扣 %d 步%s" % [target, str(SIDE_SHORT.get(owner, owner)),
		int(report.get("stepLosses", 0)), "" if destroyed.is_empty() else " · 消灭 %d 件" % destroyed.size()]
	_hint.text = text
	submitted.emit({"state": _game, "notice": text})


func _signed_label(n: int) -> String:
	return str(n) if n <= 0 else "+%d" % n


func _dice_text(dice: Array) -> String:
	var out := PackedStringArray()
	for raw: Variant in dice:
		out.append(str(raw))
	return "、".join(out) if not out.is_empty() else "—"


func _path_text(path: Array) -> String:
	var out := PackedStringArray()
	for raw: Variant in path:
		out.append(str(raw))
	return " → ".join(out)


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
