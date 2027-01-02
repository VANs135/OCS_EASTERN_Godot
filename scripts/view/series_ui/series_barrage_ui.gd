extends RefCounted

## 通规集炮击窗口零件（OCS §10）：三阶段选择/付款/损失分配与通用命令形状。
## 作品层只负责把本地状态投影成 model 字典，并注入棋子格回调与本作命令回调；
## 本文件不读取任何作品状态、不出现作品名/专规规则。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")
const PaymentUI := preload("res://scripts/view/series_ui/series_payment_ui.gd")

## 共享炮击交互状态（选择 / 宣布 / 付款 / 目标方选损）常量。
const STAGE_SELECT := "select"
const STAGE_PAY := "pay"
const STAGE_LOSS := "loss"
const STAGE_CLOSED := "closed"
const ALL_TARGET_KINDS := ["combat-units", "airbase", "port", "trainbusting"]

var ui
var tile_cb: Callable
var hooks: Dictionary


func _init(action_ui, tiles := Callable(), callbacks := {}) -> void:
	ui = action_ui
	tile_cb = tiles
	hooks = callbacks


## 通规 §10 炮击付款步骤：多炮兵合打、弹药缓存/补给支付各有专段，末段开火。
static func pay_steps(has_cache := false, has_re_choice := false, multi_battery := false) -> Array:
	var steps: Array = ["炮兵", "目标"]
	if multi_battery:
		steps.append("合打")
	if has_re_choice:
		steps.append("发射")
	if has_cache:
		steps.append("弹药")
	steps.append("开火")
	return steps


## 通规 §10.0d 目标类别（战斗单位/机场/港口/运输破坏）。
## allowed 为空表示全四类；作品可按盘面能力裁剪（如无海军港口则不显示港口）。
static func kind_entries(allowed: Array = []) -> Array:
	var all: Array = [{"id": "combat-units", "label": "战斗单位"}, {"id": "airbase", "label": "机场"},
		{"id": "port", "label": "港口"}, {"id": "trainbusting", "label": "运输破坏"}]
	if allowed.is_empty():
		return all
	var out: Array = []
	for entry: Dictionary in all:
		if allowed.has(str(entry.id)):
			out.append(entry)
	return out


static func kind_label(kind: String) -> String:
	for entry: Dictionary in kind_entries():
		if str(entry.id) == kind:
			return str(entry.label)
	return kind


## 通规 §10.0a 目标方损失分配命令形状。
static func loss_command(losses: Array, side: String) -> Dictionary:
	var copied: Array = []
	for row: Variant in losses:
		if row is Dictionary:
			copied.append({"unitId": str((row as Dictionary).get("unitId", "")),
				"steps": int((row as Dictionary).get("steps", 0))})
	return {"type": "barrage-allocate", "losses": copied, "side": side}


## 通规 §10 开火命令形状；options 按浅拷贝传入，避免调用方后续改字典影响已提交命令。
static func fire_command(units: Array, target: String, source: String, options: Dictionary) -> Dictionary:
	return {"type": "artillery-barrage", "units": units.duplicate(), "target": target,
		"source": source, "options": options.duplicate(true)}


## 渲染整扇炮击窗。model 字段：
##   stage: select|pay|loss；title/rule；batteries/selected；kinds/kind/selectedCount；
##   target/kindLabel/strength/columns/initialColumn/column/cost/facility/baseText/portDamageText/
##   spotter/shifts/reChoices/shellChoices/remaining/sources/sourceChosen/canFire；
##   loss:{target,required,waiting,waitingText,used,units,alloc,summary,clearable,canConfirm,side,losses}
func draw(model: Dictionary) -> void:
	var stage := str(model.get("stage", "select"))
	if stage == "loss":
		_draw_loss(model)
		return
	ui.heading(str(model.get("title", "炮兵炮击")), str(model.get("rule", "10.0")))
	if stage == "pay":
		var shells: Variant = model.get("shellChoices", {})
		var has_cache: bool = shells is Dictionary and bool((shells as Dictionary).get("visible", false))
		var re_choices: Variant = model.get("reChoices", [])
		var has_re: bool = re_choices is Array and not (re_choices as Array).is_empty()
		var batteries: Variant = model.get("batteries", [])
		var multi: bool = (batteries is Array and (batteries as Array).size() > 1) \
			or float(model.get("selectedCount", 0)) > 1.0
		var steps: Array = pay_steps(has_cache, has_re, multi)
		_set_steps(steps, maxi(0, steps.size() - 2))
		_draw_pay(model)
	else:
		var select_steps: Array = ["炮兵", "目标"]
		if str(model.get("kind", "combat-units")) != "combat-units":
			select_steps.append("设施")
		_set_steps(select_steps, 0)
		_draw_select(model)


func _set_steps(steps: Array, current: int) -> void:
	if ui == null or ui.hud == null:
		return
	if ui.hud.has_method("set_steps"):
		ui.hud.set_steps(steps, current)


func _draw_select(model: Dictionary) -> void:
	var chosen: Array = model.get("selected", [])
	var grid: GridContainer = ui.grid()
	for piece: Dictionary in model.get("batteries", []):
		var id := str(piece.get("id", ""))
		_put_tile(grid, piece, id in chosen, _hook("toggle").bind(id))
	ui.rule()
	ui.chips(ui.hud.content, kind_entries(model.get("kinds", [])), _hook("kind"), str(model.get("kind", "combat-units")))
	ui.kv("已选", "%d 门" % int(model.get("selectedCount", chosen.size())))
	ui.action("取消", _hook("cancel"))


func _draw_pay(model: Dictionary) -> void:
	var grid: GridContainer = ui.grid()
	for piece: Dictionary in model.get("batteries", []):
		_put_tile(grid, piece, true, Callable())
	ui.kv("目标", str(model.get("target", "")))
	ui.kv("类别", str(model.get("kindLabel", kind_label(str(model.get("kind", "combat-units"))))))
	ui.kv("强度", str(model.get("strength", "")))
	var columns: Array = model.get("columns", [])
	var initial := int(model.get("initialColumn", 0))
	var final := int(model.get("column", 0))
	if initial < columns.size() and final < columns.size():
		ui.kv("列位", "%s → %s" % [str(columns[initial]), str(columns[final])])
	ui.kv("费用", str(model.get("cost", "")))
	if bool(model.get("facility", false)):
		var base_text := str(model.get("baseText", ""))
		if base_text != "":
			ui.kv("基地", base_text)
		var port_text := str(model.get("portDamageText", ""))
		if port_text != "":
			ui.kv("港口伤害", port_text)
	else:
		ui.kv("观察员", "有" if bool(model.get("spotter", false)) else "无")
		for shift: Dictionary in model.get("shifts", []):
			ui.kv(str(shift.get("label", "")), str(shift.get("value", "")))
	for choice: Dictionary in model.get("reChoices", []):
		var unit_id := str(choice.get("unitId", ""))
		ui.kv("发射 RE", str(choice.get("chosen", "")))
		ui.chips(ui.hud.content, choice.get("entries", []), _hook("re").bind(unit_id), str(choice.get("chosen", "")))
	ui.rule()
	var shells: Dictionary = model.get("shellChoices", {})
	if bool(shells.get("visible", false)):
		ui.chips(ui.hud.content, shells.get("entries", []), _hook("shells"), str(shells.get("chosen", "0")))
	var sources: Array = model.get("sources", [])
	if int(model.get("remaining", 0)) > 0:
		if sources.is_empty():
			ui.kv("补给", "不可用")
		else:
			ui.chips(ui.hud.content, sources, _hook("source"), str(model.get("sourceChosen", "")))
	ui.action("返回", _hook("back"))
	var fire: Button = ui.action("开火", _hook("fire"), true)
	fire.disabled = not bool(model.get("canFire", true))


func _draw_loss(model: Dictionary) -> void:
	ui.heading(str(model.get("title", "炮击损失")), str(model.get("rule", "10.0a")))
	var loss: Dictionary = model.get("loss", {})
	ui.kv("目标", str(loss.get("target", "")))
	var side_label := str(loss.get("sideLabel", ""))
	if side_label != "":
		ui.kv("决策方", side_label)
	ui.kv("须分配", "%d 步" % int(loss.get("required", 0)))
	if bool(loss.get("waiting", false)):
		ui.row(str(loss.get("waitingText", "等待目标方分配损失")), Style32.DIM)
		return
	ui.kv("已分配", "%d / %d" % [int(loss.get("used", 0)), int(loss.get("required", 0))])
	ui.rule()
	var alloc: Dictionary = loss.get("alloc", {})
	var grid: GridContainer = ui.grid()
	for piece: Dictionary in loss.get("units", []):
		var id := str(piece.get("id", ""))
		_put_tile(grid, piece, int(alloc.get(id, 0)) > 0, _hook("loss-pick").bind(id))
	var summary := str(loss.get("summary", ""))
	if summary != "":
		ui.row(summary, Style32.DIM)
	if bool(loss.get("clearable", false)):
		ui.action("清空", _hook("loss-clear"))
	var confirm: Button = ui.action("确认损失", _hook("loss-confirm"), true)
	confirm.disabled = not bool(loss.get("canConfirm", false))


func _hook(key: String) -> Callable:
	var value: Variant = hooks.get(key, Callable())
	if value is Callable:
		return value as Callable
	return Callable()


func _put_tile(parent: Control, piece: Dictionary, selected: bool, handler: Callable) -> void:
	if tile_cb.is_valid():
		tile_cb.call(parent, piece, selected, handler)
		return
	ui.tile(parent, piece, {}, selected, handler)


# ─────────────────────────── 共享交互状态（§10.0 炮兵炮击） ───────────────────────────
# 作品只注入可选炮兵、整体目标类别、弹药/特例与运行时投影；本段只保存本地选择/确认意图，
# 不读作品状态、不写权威状态。来源选站复用 PaymentUI（与整备/燃料/补给同一套交互）。

## 建立炮击交互态。context 字段：
##   batteries: 可选消防列表（[{id,name,hex,...}]）
##   selected: 已选炮兵 id 列表
##   targetKinds / targetKind: 作品注入的整体目标类别（combat-units/airbase/port/trainbusting）
##   options: 随开火命令透传的基础选项（如 deferLosses）
static func create(context: Dictionary = {}) -> Dictionary:
	var batteries: Array = []
	var seen := {}
	for raw: Variant in _list(context.get("batteries", [])):
		if not raw is Dictionary:
			continue
		var unit: Dictionary = (raw as Dictionary).duplicate(true)
		var id := str(unit.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		batteries.append(unit)
	var selected: Array = []
	for raw: Variant in _list(context.get("selected", [])):
		var id := str(raw)
		if seen.has(id) and not selected.has(id):
			selected.append(id)
	var target_kinds: Array = []
	for raw: Variant in _list(context.get("targetKinds", [])):
		var kind := str(raw)
		if kind != "" and not target_kinds.has(kind):
			target_kinds.append(kind)
	if target_kinds.is_empty():
		target_kinds = ALL_TARGET_KINDS.duplicate()
	var target_kind := str(context.get("targetKind", target_kinds[0]))
	if not target_kinds.has(target_kind):
		target_kind = str(target_kinds[0])
	return {
		"kind": "artillery",
		"batteries": batteries,
		"selected": selected,
		"targetKinds": target_kinds,
		"targetKind": target_kind,
		"target": "",
		"preview": {},
		"projection": {},
		"declared": false,
		"closed": false,
		"fired": false,
		"stale": false,
		"error": "",
		"notice": "",
		"needsRefresh": false,
		"re": {},
		"reChoices": [],
		"shells": 0,
		"shellId": "0",
		"shellOptions": [],
		"remaining": 0,
		"payment": {},
		"options": _dict(context.get("options", {})).duplicate(true),
	}


static func stage_of(state: Dictionary) -> String:
	if bool(state.get("fired", false)) or bool(state.get("closed", false)):
		return STAGE_CLOSED
	if not bool(state.get("declared", false)):
		return STAGE_SELECT
	return STAGE_PAY


static func is_declared(state: Dictionary) -> bool:
	return bool(state.get("declared", false))


static func is_closed(state: Dictionary) -> bool:
	return bool(state.get("closed", false)) or bool(state.get("fired", false))


static func selected_ids(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _list(state.get("selected", [])):
		var id := str(raw)
		if not out.has(id):
			out.append(id)
	return out


static func selected_count(state: Dictionary) -> int:
	return selected_ids(state).size()


static func target_of(state: Dictionary) -> String:
	return str(state.get("target", ""))


static func target_kind_of(state: Dictionary) -> String:
	return str(state.get("targetKind", "combat-units"))


static func shells_of(state: Dictionary) -> int:
	return int(state.get("shells", 0))


static func remaining_cost(state: Dictionary) -> int:
	return int(state.get("remaining", 0))


static func preview_of(state: Dictionary) -> Dictionary:
	return _dict(state.get("preview", {})).duplicate(true)


## 未宣布时选中/取消一枚炮；已宣布后锁定，不可再改写参炸单位或目标。
static func toggle_unit(state: Dictionary, unit_id: String) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if bool(state.get("declared", false)):
		return _fail("barrage:declared", "已宣布轰炸，目标与参炸单位已锁定，不能改写")
	var id := str(unit_id)
	if not _has_battery(state, id):
		return _fail("barrage:unit", "参炸单位不在候选清单内")
	var selected := selected_ids(state)
	var action := "select"
	if selected.has(id):
		selected.erase(id)
		action = "deselect"
	else:
		selected.append(id)
	state["selected"] = selected
	state["notice"] = ""
	return {"ok": true, "action": action, "selected": selected.duplicate(),
		"selectedCount": selected.size(), "changed": true}


## 未宣布时按候选集同步参炸名单（例如地图框选）：名单外与重复 id 自动剔除。
static func set_selection(state: Dictionary, ids: Array) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if bool(state.get("declared", false)):
		return _fail("barrage:declared", "已宣布轰炸，目标与参炸单位已锁定，不能改写")
	var next: Array = []
	for raw: Variant in ids:
		var id := str(raw)
		if _has_battery(state, id) and not next.has(id):
			next.append(id)
	var changed := next != selected_ids(state)
	state["selected"] = next
	state["notice"] = ""
	return {"ok": true, "selected": next.duplicate(), "selectedCount": next.size(),
		"changed": changed}


static func set_target_kind(state: Dictionary, kind: String) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if bool(state.get("declared", false)):
		return _fail("barrage:declared", "已宣布轰炸，目标已锁定，不能改写目标类别")
	var value := str(kind)
	if not _list(state.get("targetKinds", [])).has(value):
		return _fail("barrage:target-kind", "不支持的轰炸目标类别")
	var changed := value != target_kind_of(state)
	state["targetKind"] = value
	state["notice"] = ""
	return {"ok": true, "targetKind": value, "changed": changed}


## 在地图目标格宣布炮击：同窗进入付款/结算；已宣布后再次改写目标被拒，过期配置不能绕回选择。
static func declare_target(state: Dictionary, hex: String, projection: Dictionary) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if bool(state.get("declared", false)):
		return {"ok": false, "errorCode": "barrage:declared",
			"message": "已宣布轰炸，目标已锁定，不能改写目标", "target": target_of(state)}
	if selected_ids(state).is_empty():
		return _fail("barrage:no-unit", "请先选择参炸单位")
	if str(hex) == "":
		return _fail("barrage:target", "请在地图上选择目标格")
	if not bool(projection.get("ok", false)):
		return {"ok": false, "errorCode": "barrage:preview",
			"message": str(projection.get("errorMessage", projection.get("message", "当前不能在该格宣布炮击"))),
			"target": target_of(state)}
	state["target"] = str(hex)
	state["declared"] = true
	state["stale"] = false
	state["error"] = ""
	state["notice"] = ""
	state["needsRefresh"] = false
	state["re"] = {}
	state["shells"] = 0
	state["shellId"] = "0"
	_apply_projection(state, projection)
	_rebuild_payment(state, false)
	return {"ok": true, "target": str(state.get("target", "")),
		"selected": selected_ids(state), "targetKind": target_kind_of(state),
		"declared": true, "shells": int(state.get("shells", 0)),
		"shellId": str(state.get("shellId", "0")), "remaining": int(state.get("remaining", 0)),
		"source": selected_source(state), "preview": preview_of(state)}


## 运行时投影刷新（如改发射 RE 后重新查表）：保留已锁定目标与合法来源；失效只标 stale，不改目标。
static func refresh_projection(state: Dictionary, projection: Dictionary) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if not bool(state.get("declared", false)):
		return _fail("barrage:undeclared", "请先在地图目标格宣布炮击")
	if not bool(projection.get("ok", false)):
		state["stale"] = true
		state["error"] = str(projection.get("errorMessage", projection.get("message", "炮击配置已失效")))
		state["projection"] = {}
		state["preview"] = {}
		state["reChoices"] = []
		state["shellOptions"] = []
		state["payment"] = {}
		state["remaining"] = 0
		state["needsRefresh"] = false
		return {"ok": false, "errorCode": "barrage:stale", "message": str(state.get("error", "")),
			"target": target_of(state), "declared": true}
	state["stale"] = false
	state["error"] = ""
	state["needsRefresh"] = false
	_apply_projection(state, projection)
	_rebuild_payment(state, true)
	return {"ok": true, "target": target_of(state), "selected": selected_ids(state),
		"shells": int(state.get("shells", 0)), "remaining": int(state.get("remaining", 0)),
		"source": selected_source(state), "preview": preview_of(state)}


## 改某门独立炮兵的发射 RE；预览需由调用方按新选项重查后 refresh_projection。
static func set_re(state: Dictionary, unit_id: String, value: String) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if not bool(state.get("declared", false)):
		return _fail("barrage:undeclared", "请先在地图目标格宣布炮击")
	var uid := str(unit_id)
	var choice: Dictionary = {}
	for raw: Variant in _list(state.get("reChoices", [])):
		if raw is Dictionary and str((raw as Dictionary).get("unitId", "")) == uid:
			choice = raw
			break
	if choice.is_empty():
		return _fail("barrage:re", "该炮兵没有可选的发射 RE")
	var value_id := str(value)
	var valid := false
	for raw: Variant in _list(choice.get("entries", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == value_id:
			valid = true
			break
	if not valid:
		return _fail("barrage:re", "发射 RE 不在可选档位内")
	var overrides := _dict(state.get("re", {}))
	var current := str(choice.get("chosen", value_id))
	if overrides.has(uid):
		current = str(int(overrides[uid]))
	if current == value_id:
		return {"ok": true, "unitId": uid, "value": value_id, "changed": false}
	overrides[uid] = int(value_id)
	state["re"] = overrides
	state["needsRefresh"] = true
	state["notice"] = ""
	return {"ok": true, "unitId": uid, "value": value_id, "changed": true}


## 选弹药缓存档（21.10）：按投影选项切换，自动重建来源并尽量保留仍合法的已选来源。
static func set_shells(state: Dictionary, value: Variant) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if not bool(state.get("declared", false)):
		return _fail("barrage:undeclared", "请先在地图目标格宣布炮击")
	var key := str(value)
	var option: Dictionary = {}
	for raw: Variant in _list(state.get("shellOptions", [])):
		if raw is Dictionary and (str((raw as Dictionary).get("id", "")) == key \
				or str(int((raw as Dictionary).get("count", 0))) == key):
			option = raw
			break
	if option.is_empty():
		return _fail("barrage:shell", "无效的弹药缓存枚数")
	var new_id := str(option.get("id", "0"))
	if new_id == str(state.get("shellId", "0")):
		return {"ok": true, "shellId": new_id, "shells": int(option.get("count", 0)),
			"remaining": int(state.get("remaining", 0)), "source": selected_source(state),
			"changed": false}
	state["shellId"] = new_id
	state["shells"] = int(option.get("count", 0))
	state["notice"] = ""
	_rebuild_payment(state, true)
	return {"ok": true, "shellId": new_id, "shells": int(option.get("count", 0)),
		"remaining": int(state.get("remaining", 0)), "source": selected_source(state),
		"changed": true}


## 来源清单点选（复用 PaymentUI；同格多源精确到 id）。
static func select_source(state: Dictionary, source_id: String) -> Dictionary:
	if is_closed(state):
		return _fail("barrage:closed", "本次炮击已结束")
	if not bool(state.get("declared", false)):
		return _fail("barrage:undeclared", "请先在地图目标格宣布炮击")
	if bool(state.get("stale", false)) or bool(state.get("needsRefresh", false)):
		var msg := str(state.get("error", "")) if str(state.get("error", "")) != "" \
			else "炮击配置已变更，请重新预览"
		return {"ok": false, "errorCode": "barrage:stale", "message": msg,
			"selected": selected_source(state), "changed": false}
	if int(state.get("remaining", 0)) <= 0:
		return _fail("barrage:free", "本次轰炸无需补给来源")
	var payment := _dict(state.get("payment", {}))
	var result: Dictionary = PaymentUI.select_source(payment, str(source_id))
	if not bool(result.get("ok", false)):
		var code := str(result.get("errorCode", "payment:source")).trim_prefix("payment:")
		return {"ok": false, "errorCode": "barrage:" + code,
			"message": str(result.get("message", "该来源不在候选清单内")),
			"selected": selected_source(state), "changed": false}
	state["notice"] = ""
	return {"ok": true, "selected": str(result.get("selected", source_id)),
		"changed": bool(result.get("changed", false))}


## 已宣布后地图点击只服务付款选站：不再改写目标；非来源格/过期配置恒消费并提示。
static func click_hex(state: Dictionary, hex: String) -> Dictionary:
	var target := target_of(state)
	if is_closed(state) or not bool(state.get("declared", false)):
		return {"consumed": false, "action": "pass", "sourceId": "", "selected": "",
			"notice": "", "message": "", "changed": false, "target": target}
	var current := selected_source(state)
	if bool(state.get("stale", false)) or bool(state.get("needsRefresh", false)):
		var msg := str(state.get("error", "")) if str(state.get("error", "")) != "" \
			else "炮击配置已变更，请重新预览"
		return {"consumed": true, "action": "locked", "reason": "stale", "hex": str(hex),
			"sourceId": "", "selected": current, "notice": msg, "message": msg,
			"changed": false, "target": target}
	if int(state.get("remaining", 0)) <= 0:
		var msg := "本次轰炸无需补给来源；目标已锁定"
		state["notice"] = msg
		return {"consumed": true, "action": "locked", "reason": "no-source-needed",
			"hex": str(hex), "sourceId": "", "selected": "", "notice": msg, "message": msg,
			"changed": false, "target": target}
	var payment := _dict(state.get("payment", {}))
	if payment.is_empty():
		var msg := "没有可支付轰炸费用的补给来源"
		state["notice"] = msg
		return {"consumed": true, "action": "reject", "reason": "no-source", "hex": str(hex),
			"sourceId": "", "selected": current, "notice": msg, "message": msg,
			"changed": false, "target": target}
	var result: Dictionary = PaymentUI.click_hex(payment, str(hex))
	if not bool(result.get("consumed", false)):
		var msg := "已宣布轰炸，目标已锁定，不能改写"
		state["notice"] = msg
		return {"consumed": true, "action": "locked", "reason": "declared", "hex": str(hex),
			"sourceId": "", "selected": current, "notice": msg, "message": msg,
			"changed": false, "target": target}
	var action := str(result.get("action", ""))
	var notice := str(result.get("notice", result.get("message", "")))
	if action == "select":
		state["notice"] = ""
		notice = ""
	elif action == "reject" and str(result.get("reason", "")) == "not-candidate":
		notice = "已宣布轰炸，目标已锁定；请点高亮补给来源或选择清单来源"
		state["notice"] = notice
	else:
		state["notice"] = notice
	var picked := selected_source(state)
	var source_id := str(result.get("sourceId", ""))
	if action == "select" and source_id == "":
		source_id = picked
	result["target"] = target
	result["selected"] = picked
	result["sourceId"] = source_id
	result["changed"] = picked != current
	result["notice"] = notice
	result["message"] = notice
	return result


static func selected_source(state: Dictionary) -> String:
	if is_closed(state) or not bool(state.get("declared", false)):
		return ""
	if int(state.get("remaining", 0)) <= 0:
		return ""
	var payment := _dict(state.get("payment", {}))
	if payment.is_empty():
		return ""
	return PaymentUI.selected_source(payment)


static func sources(state: Dictionary) -> Array:
	if int(state.get("remaining", 0)) <= 0:
		return []
	var payment := _dict(state.get("payment", {}))
	if payment.is_empty():
		return []
	return PaymentUI.sources_view(payment)


static func same_hex_groups(state: Dictionary) -> Array:
	if int(state.get("remaining", 0)) <= 0:
		return []
	var payment := _dict(state.get("payment", {}))
	if payment.is_empty():
		return []
	return PaymentUI.same_hex_groups(payment)


static func map_marks(state: Dictionary) -> Dictionary:
	if is_closed(state) or not bool(state.get("declared", false)):
		return {}
	if bool(state.get("stale", false)) or bool(state.get("needsRefresh", false)):
		return {}
	if int(state.get("remaining", 0)) <= 0:
		return {}
	var payment := _dict(state.get("payment", {}))
	if payment.is_empty():
		return {}
	return PaymentUI.map_marks(payment)


static func highlight_hexes(state: Dictionary) -> Array:
	var marks := map_marks(state)
	var out: Array = []
	for raw_hex: Variant in marks:
		out.append(str(raw_hex))
	return out


static func can_fire(state: Dictionary) -> bool:
	return str(_blocked(state).get("reason", "")) == ""


## 确认开火：同一状态只产出一次命令；运行时拒绝由 reopen 回滚后再试。
static func fire_order(state: Dictionary) -> Dictionary:
	var blocked := _blocked(state)
	if str(blocked.get("reason", "")) != "":
		var reason := str(blocked.get("reason", ""))
		return {"ok": false, "errorCode": "barrage:" + reason,
			"message": str(blocked.get("message", "当前无法开火"))}
	var selected := selected_ids(state)
	var source := selected_source(state)
	var options: Dictionary = _dict(state.get("options", {})).duplicate(true)
	options["targetKind"] = target_kind_of(state)
	var batteries: Array = []
	var overrides := _dict(state.get("re", {}))
	for raw_id: Variant in selected:
		var id := str(raw_id)
		if overrides.has(id):
			batteries.append({"id": id, "firingRe": int(overrides[id])})
	if not batteries.is_empty():
		options["batteries"] = batteries
	if int(state.get("shells", 0)) > 0:
		options["shells"] = int(state.get("shells", 0))
	var command := fire_command(selected, target_of(state), source, options)
	state["fired"] = true
	state["closed"] = true
	state["notice"] = ""
	return {"ok": true, "command": command, "source": source, "target": target_of(state),
		"units": selected, "options": options.duplicate(true)}


## 运行时拒绝后回滚开火确认标记（保留已宣布目标/来源，允许修正后再试）。
static func reopen(state: Dictionary) -> Dictionary:
	if bool(state.get("fired", false)):
		state["fired"] = false
		state["closed"] = false
	state["notice"] = ""
	return {"ok": true, "target": target_of(state), "declared": bool(state.get("declared", false))}


## 取消整次炮击：未开火则不扣费、不产命令；清空选子与已宣布目标。
static func cancel(state: Dictionary) -> Dictionary:
	var was_fired := bool(state.get("fired", false))
	state["closed"] = true
	state["fired"] = false
	state["declared"] = false
	state["selected"] = []
	state["target"] = ""
	state["preview"] = {}
	state["projection"] = {}
	state["payment"] = {}
	state["shellOptions"] = []
	state["reChoices"] = []
	state["re"] = {}
	state["shells"] = 0
	state["shellId"] = "0"
	state["remaining"] = 0
	state["stale"] = false
	state["error"] = ""
	state["notice"] = ""
	state["needsRefresh"] = false
	return {"ok": true, "cancelled": true, "charged": was_fired, "command": null,
		"selected": [], "target": ""}


static func summary(state: Dictionary) -> Dictionary:
	var blocked := _blocked(state)
	var plan := _dict(state.get("preview", {}))
	var proj := _dict(state.get("projection", {}))
	return {
		"kind": "artillery",
		"stage": stage_of(state),
		"selected": selected_ids(state),
		"selectedCount": selected_ids(state).size(),
		"selectedBatteries": _selected_batteries(state),
		"targetKinds": _list(state.get("targetKinds", [])).duplicate(),
		"targetKind": target_kind_of(state),
		"target": target_of(state),
		"declared": bool(state.get("declared", false)),
		"closed": bool(state.get("closed", false)),
		"fired": bool(state.get("fired", false)),
		"stale": bool(state.get("stale", false)),
		"error": str(state.get("error", "")),
		"notice": str(state.get("notice", "")),
		"needsRefresh": bool(state.get("needsRefresh", false)),
		"preview": plan.duplicate(true),
		"projection": proj.duplicate(true),
		"reChoices": _re_choices_view(state),
		"re": _dict(state.get("re", {})).duplicate(true),
		"shells": int(state.get("shells", 0)),
		"shellId": str(state.get("shellId", "0")),
		"shellOptions": _shell_options_view(state),
		"cost": int(plan.get("cost", 0)),
		"remaining": int(state.get("remaining", 0)),
		"sources": sources(state),
		"sourceChosen": selected_source(state),
		"sameHexGroups": same_hex_groups(state),
		"mapMarks": map_marks(state),
		"canDeclare": stage_of(state) == STAGE_SELECT and not selected_ids(state).is_empty(),
		"canFire": str(blocked.get("reason", "")) == "",
		"blocked": str(blocked.get("reason", "")),
		"blockedMessage": str(blocked.get("message", "")),
		"canCancel": not bool(state.get("fired", false)),
	}


## 选择步渲染模型（与既有 draw 接口一致）。
static func select_model(state: Dictionary, title := "炮兵炮击", rule := "10.0") -> Dictionary:
	return {"stage": STAGE_SELECT, "title": title, "rule": rule,
		"batteries": _list(state.get("batteries", [])),
		"selected": selected_ids(state), "kind": target_kind_of(state),
		"kinds": _list(state.get("targetKinds", [])),
		"selectedCount": selected_ids(state).size()}


## 付款/结算步渲染模型（与既有 draw 接口一致；已宣布目标在 pay 模型里只读）。
static func pay_model(state: Dictionary, title := "炮兵炮击", rule := "10.0") -> Dictionary:
	var plan := _dict(state.get("preview", {}))
	var proj := _dict(state.get("projection", {}))
	var facility := bool(proj.get("facility", plan.get("facility", false)))
	var shell_entries: Array = []
	var shell_options := _list(state.get("shellOptions", []))
	for raw: Variant in shell_options:
		if raw is Dictionary:
			shell_entries.append({"id": str((raw as Dictionary).get("id", "")),
				"label": str((raw as Dictionary).get("label", ""))})
	var source_entries: Array = []
	for raw: Variant in sources(state):
		if raw is Dictionary:
			source_entries.append({"id": str((raw as Dictionary).get("id", "")),
				"label": str((raw as Dictionary).get("label", ""))})
	return {"stage": STAGE_PAY, "title": title, "rule": rule,
		"batteries": _selected_batteries(state), "target": target_of(state),
		"kind": target_kind_of(state), "kindLabel": kind_label(target_kind_of(state)),
		"strength": _number_text(float(plan.get("strength", 0.0))),
		"columns": _list(proj.get("columns", [])).duplicate(true),
		"initialColumn": int(plan.get("initialColumn", 0)),
		"column": int(plan.get("column", 0)),
		"cost": "%dT" % int(plan.get("cost", 0)), "facility": facility,
		"baseText": str(proj.get("baseText", "")),
		"portDamageText": str(proj.get("portDamageText", "")),
		"spotter": bool(plan.get("hasSpotter", false)),
		"shifts": _list(proj.get("shifts", [])).duplicate(true),
		"reChoices": _re_choices_view(state),
		"shellChoices": {"visible": shell_entries.size() > 1, "entries": shell_entries,
			"chosen": str(state.get("shellId", "0"))},
		"remaining": int(state.get("remaining", 0)),
		"sources": source_entries, "sourceChosen": selected_source(state),
		"canFire": bool(can_fire(state))}


# ─────────────────────────── 共享目标方选损（§10.0a） ───────────────────────────

## 建立目标方选损态。projection 来自运行时（target/side/required/available/units[{id,name,steps}]）。
static func create_loss(projection: Dictionary = {}, context: Dictionary = {}) -> Dictionary:
	var units: Array = []
	var seen := {}
	for raw: Variant in _list(projection.get("units", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := str(row.get("id", ""))
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		units.append({"id": id, "name": str(row.get("name", id)),
			"hex": str(row.get("hex", "")), "steps": maxi(0, int(row.get("steps", 0)))})
	var available := 0
	for unit: Dictionary in units:
		available += int(unit.get("steps", 0))
	var target := str(projection.get("target", ""))
	var side := str(projection.get("side", ""))
	var required := mini(maxi(0, int(projection.get("required", 0))), available)
	return {
		"key": str(projection.get("pairKey", "%s:%s:%d" % [target, side, required])),
		"target": target,
		"side": side,
		"enemy": str(projection.get("enemy", side)),
		"required": required,
		"available": available,
		"units": units,
		"alloc": {},
		"waiting": bool(context.get("waiting", false)),
		"waitingText": str(context.get("waitingText", "等待目标方分配损失")),
		"closed": false,
		"confirmed": false,
		"code": str(projection.get("code", "")),
		"dg": bool(projection.get("dg", false)),
		"notice": str(context.get("notice", "")),
	}


static func loss_key(state: Dictionary) -> String:
	return str(state.get("key", ""))


static func loss_waiting(state: Dictionary) -> bool:
	return bool(state.get("waiting", false))


static func loss_add(state: Dictionary, unit_id: String) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return _fail("barrage:done", "本次炮击损失已提交，请勿重复结算")
	if bool(state.get("waiting", false)):
		return _fail("barrage:waiting", str(state.get("waitingText", "等待目标方分配损失")))
	var id := str(unit_id)
	var unit := _loss_unit(state, id)
	if unit.is_empty():
		return _fail("barrage:unit", "该单位不在目标格损失候选内")
	var alloc := _dict(state.get("alloc", {}))
	var used := _loss_used(state)
	if used >= int(state.get("required", 0)):
		return _fail("barrage:loss-full", "损失已分足")
	if int(alloc.get(id, 0)) >= int(unit.get("steps", 0)):
		return _fail("barrage:loss-max", "超过该单位可用步数")
	alloc[id] = int(alloc.get(id, 0)) + 1
	state["alloc"] = alloc
	state["notice"] = ""
	return {"ok": true, "action": "add", "unitId": id, "alloc": alloc.duplicate(),
		"used": used + 1, "required": int(state.get("required", 0)), "changed": true}


static func loss_remove(state: Dictionary, unit_id: String) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return _fail("barrage:done", "本次炮击损失已提交，请勿重复结算")
	if bool(state.get("waiting", false)):
		return _fail("barrage:waiting", str(state.get("waitingText", "等待目标方分配损失")))
	var id := str(unit_id)
	var alloc := _dict(state.get("alloc", {}))
	var current := int(alloc.get(id, 0))
	if current <= 0:
		return {"ok": true, "action": "remove", "unitId": id, "alloc": alloc.duplicate(),
			"used": _loss_used(state), "changed": false}
	if current == 1:
		alloc.erase(id)
	else:
		alloc[id] = current - 1
	state["alloc"] = alloc
	state["notice"] = ""
	return {"ok": true, "action": "remove", "unitId": id, "alloc": alloc.duplicate(),
		"used": _loss_used(state), "changed": true}


static func loss_clear(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return _fail("barrage:done", "本次炮击损失已提交，请勿重复结算")
	if bool(state.get("waiting", false)):
		return _fail("barrage:waiting", str(state.get("waitingText", "等待目标方分配损失")))
	state["alloc"] = {}
	state["notice"] = ""
	return {"ok": true, "action": "clear", "alloc": {}, "used": 0, "changed": true}


static func loss_summary(state: Dictionary) -> Dictionary:
	var units: Array = []
	var alloc := _dict(state.get("alloc", {}))
	var used := 0
	var parts: Array = []
	for raw: Variant in _list(state.get("units", [])):
		if not raw is Dictionary:
			continue
		var unit: Dictionary = (raw as Dictionary).duplicate(true)
		var amount := int(alloc.get(str(unit.get("id", "")), 0))
		unit["alloc"] = amount
		used += amount
		if amount > 0:
			parts.append("%s −%d" % [str(unit.get("name", unit.get("id", ""))), amount])
		units.append(unit)
	var required := int(state.get("required", 0))
	var waiting := bool(state.get("waiting", false))
	var closed := bool(state.get("closed", false))
	var confirmed := bool(state.get("confirmed", false))
	return {
		"key": loss_key(state), "target": str(state.get("target", "")),
		"side": str(state.get("side", "")), "enemy": str(state.get("enemy", "")),
		"required": required, "available": int(state.get("available", 0)),
		"used": used, "units": units, "alloc": alloc.duplicate(true),
		"summary": " · ".join(PackedStringArray(parts)),
		"clearable": used > 0, "waiting": waiting,
		"waitingText": str(state.get("waitingText", "等待目标方分配损失")),
		"closed": closed, "confirmed": confirmed,
		"canConfirm": not waiting and not closed and not confirmed and used == required,
		"code": str(state.get("code", "")), "dg": bool(state.get("dg", false)),
		"notice": str(state.get("notice", "")),
	}


## 确认选损：必须由目标方（side）足额分配；同一状态只产出一次 barrage-allocate 命令。
static func loss_confirm(state: Dictionary) -> Dictionary:
	if bool(state.get("closed", false)) or bool(state.get("confirmed", false)):
		return _fail("barrage:done", "本次炮击损失已提交，请勿重复结算")
	if bool(state.get("waiting", false)):
		return _fail("barrage:waiting", str(state.get("waitingText", "等待目标方分配损失")))
	var required := int(state.get("required", 0))
	var used := _loss_used(state)
	if used != required:
		return _fail("barrage:loss-incomplete", "还需分配 %d 步损失（已分 %d / 需 %d）" % [
			maxi(0, required - used), used, required])
	var alloc := _dict(state.get("alloc", {}))
	var losses: Array = []
	for raw: Variant in _list(state.get("units", [])):
		if not raw is Dictionary:
			continue
		var id := str((raw as Dictionary).get("id", ""))
		var steps := int(alloc.get(id, 0))
		if steps > 0:
			losses.append({"unitId": id, "steps": steps})
	var side := str(state.get("side", ""))
	var command := loss_command(losses, side)
	state["confirmed"] = true
	state["closed"] = true
	state["notice"] = ""
	return {"ok": true, "command": command, "losses": losses.duplicate(true),
		"side": side, "target": str(state.get("target", "")), "used": used,
		"required": required}


## 运行时拒绝后回滚选损确认标记（保留已分配草稿）。
static func loss_reopen(state: Dictionary) -> Dictionary:
	if bool(state.get("confirmed", false)):
		state["confirmed"] = false
		state["closed"] = false
	state["notice"] = ""
	return {"ok": true, "key": loss_key(state)}


static func loss_model(state: Dictionary, title := "炮击损失", rule := "10.0a") -> Dictionary:
	var info := loss_summary(state)
	return {"stage": STAGE_LOSS, "title": title, "rule": rule, "loss": {
		"target": str(info.get("target", "")), "required": int(info.get("required", 0)),
		"waiting": bool(info.get("waiting", false)),
		"waitingText": str(info.get("waitingText", "等待目标方分配损失")),
		"used": int(info.get("used", 0)), "units": info.get("units", []),
		"alloc": info.get("alloc", {}), "summary": str(info.get("summary", "")),
		"clearable": bool(info.get("clearable", false)),
		"canConfirm": bool(info.get("canConfirm", false)),
		"side": str(info.get("side", "")), "sideLabel": _side_label(str(info.get("side", ""))),
	}}


static func _blocked(state: Dictionary) -> Dictionary:
	if bool(state.get("fired", false)):
		return {"reason": "done", "message": "本次炮击已结算，请勿重复提交"}
	if bool(state.get("closed", false)):
		return {"reason": "closed", "message": "本次炮击已结束"}
	if not bool(state.get("declared", false)):
		if selected_ids(state).is_empty():
			return {"reason": "no-unit", "message": "请先选择参炸单位"}
		return {"reason": "no-target", "message": "请在地图选择目标格（10.0d）"}
	if bool(state.get("stale", false)):
		var msg := str(state.get("error", ""))
		if msg == "":
			msg = "炮击配置已失效，请取消后重新宣布"
		return {"reason": "stale", "message": msg}
	if bool(state.get("needsRefresh", false)):
		return {"reason": "stale", "message": "参炸配置已变更，请重新预览"}
	if int(state.get("remaining", 0)) > 0:
		if sources(state).is_empty():
			return {"reason": "no-source", "message": "没有可支付轰炸费用的补给来源"}
		if selected_source(state) == "":
			return {"reason": "no-selection", "message": "请点高亮补给站或选择清单中的一项"}
	return {"reason": "", "message": ""}


static func _apply_projection(state: Dictionary, projection: Dictionary) -> void:
	var plan: Dictionary = _dict(projection.get("preview", {}))
	if plan.is_empty() and projection.get("value") is Dictionary:
		plan = projection.get("value", {})
	state["preview"] = plan.duplicate(true)
	state["projection"] = projection.duplicate(true)
	var overrides := _dict(state.get("re", {}))
	var re_choices: Array = []
	for raw: Variant in _list(projection.get("reChoices", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var uid := str(row.get("unitId", ""))
		if uid != "" and overrides.has(uid):
			row["chosen"] = str(int(overrides[uid]))
		re_choices.append(row)
	state["reChoices"] = re_choices
	var shell_options: Array = []
	for raw: Variant in _list(projection.get("shellOptions", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var count := int(row.get("count", 0))
		row["id"] = str(row.get("id", str(count)))
		row["count"] = count
		row["remaining"] = int(row.get("remaining", 0))
		row["label"] = str(row.get("label", "缓存×%d" % count))
		var rows: Array = []
		for raw_s: Variant in _list(row.get("sources", [])):
			if raw_s is Dictionary:
				var srow: Dictionary = raw_s
				rows.append({"id": str(srow.get("id", "")), "hex": str(srow.get("hex", "")),
					"tokens": int(srow.get("tokens", 0)),
					"subject": str(srow.get("subject", "补给站"))})
		row["sources"] = rows
		shell_options.append(row)
	if shell_options.is_empty():
		var rows: Array = []
		for raw_s: Variant in _list(projection.get("sources", plan.get("sources", []))):
			if raw_s is Dictionary:
				var srow: Dictionary = raw_s
				rows.append({"id": str(srow.get("id", "")), "hex": str(srow.get("hex", "")),
					"tokens": int(srow.get("tokens", 0)),
					"subject": str(srow.get("subject", "补给站"))})
		shell_options.append({"id": "0", "count": 0, "label": "无弹药",
			"remaining": int(plan.get("cost", 0)), "sources": rows})
	state["shellOptions"] = shell_options
	if _shell_option(state, str(state.get("shellId", "0"))).is_empty():
		state["shellId"] = str((shell_options[0] as Dictionary).get("id", "0"))


static func _shell_option(state: Dictionary, key: String) -> Dictionary:
	for raw: Variant in _list(state.get("shellOptions", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("id", "")) == key or str(int(row.get("count", 0))) == key:
			return row
	return {}


static func _rebuild_payment(state: Dictionary, preserve_source: bool) -> void:
	var option := _shell_option(state, str(state.get("shellId", "0")))
	if option.is_empty():
		state["payment"] = {}
		state["remaining"] = 0
		return
	var remaining := int(option.get("remaining", 0))
	var payment_sources: Array = []
	for raw: Variant in _list(option.get("sources", [])):
		if raw is Dictionary:
			var row: Dictionary = raw
			var id := str(row.get("id", ""))
			if id == "":
				continue
			payment_sources.append({"id": id, "hex": str(row.get("hex", "")),
				"tokens": int(row.get("tokens", 0)),
				"subject": str(row.get("subject", "补给站"))})
	var previous := selected_source(state) if preserve_source else ""
	var initial := ""
	if remaining > 0:
		if previous != "":
			for raw: Variant in payment_sources:
				var row: Dictionary = raw
				if str(row.get("id", "")) == previous and int(row.get("tokens", 0)) >= remaining:
					initial = previous
					break
		if initial == "" and payment_sources.size() == 1:
			var only: Dictionary = payment_sources[0]
			if int(only.get("tokens", 0)) >= remaining:
				initial = str(only.get("id", ""))
	var payment_slots := selected_ids(state)
	if payment_slots.is_empty():
		payment_slots.append("artillery-subject")
	var payment := PaymentUI.create({
		"step": PaymentUI.STEP_PAY,
		"base": "",
		"aircraft": payment_slots,
		"capacity": 0,
		"cost": remaining,
		"free": remaining <= 0,
		"sources": payment_sources if remaining > 0 else [],
		"selected": initial,
		"autoSelect": false,
		"commandType": "artillery-barrage",
		"commandMode": "custom",
	})
	state["payment"] = payment
	state["remaining"] = remaining
	state["shells"] = int(option.get("count", 0))


static func _selected_batteries(state: Dictionary) -> Array:
	var selected := selected_ids(state)
	var out: Array = []
	for raw: Variant in _list(state.get("batteries", [])):
		if raw is Dictionary and selected.has(str((raw as Dictionary).get("id", ""))):
			out.append((raw as Dictionary).duplicate(true))
	return out


static func _has_battery(state: Dictionary, id: String) -> bool:
	if id == "":
		return false
	for raw: Variant in _list(state.get("batteries", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == id:
			return true
	return false


static func _re_choices_view(state: Dictionary) -> Array:
	var out: Array = []
	var overrides := _dict(state.get("re", {}))
	for raw: Variant in _list(state.get("reChoices", [])):
		if not raw is Dictionary:
			continue
		var row: Dictionary = (raw as Dictionary).duplicate(true)
		var uid := str(row.get("unitId", ""))
		if overrides.has(uid):
			row["chosen"] = str(int(overrides[uid]))
		out.append(row)
	return out


static func _shell_options_view(state: Dictionary) -> Array:
	var out: Array = []
	for raw: Variant in _list(state.get("shellOptions", [])):
		if raw is Dictionary:
			out.append({"id": str((raw as Dictionary).get("id", "")),
				"count": int((raw as Dictionary).get("count", 0)),
				"label": str((raw as Dictionary).get("label", "")),
				"remaining": int((raw as Dictionary).get("remaining", 0))})
	return out


static func _loss_unit(state: Dictionary, unit_id: String) -> Dictionary:
	for raw: Variant in _list(state.get("units", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == unit_id:
			return raw
	return {}


static func _loss_used(state: Dictionary) -> int:
	var used := 0
	var alloc := _dict(state.get("alloc", {}))
	for raw: Variant in _list(state.get("units", [])):
		if raw is Dictionary:
			used += int(alloc.get(str((raw as Dictionary).get("id", "")), 0))
	return used


static func _side_label(side: String) -> String:
	if side == "axis":
		return "轴心"
	if side == "soviet":
		return "苏军"
	return side


static func _number_text(value: float) -> String:
	return str(int(roundi(value))) if is_equal_approx(value, roundf(value)) else str(snappedf(value, 0.01))


static func _fail(code: String, message: String) -> Dictionary:
	return {"ok": false, "errorCode": code, "message": message}


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}
