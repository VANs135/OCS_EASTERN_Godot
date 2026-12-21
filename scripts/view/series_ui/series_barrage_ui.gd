extends RefCounted

## 通规集炮击窗口零件（OCS §10）：三阶段选择/付款/损失分配与通用命令形状。
## 作品层只负责把本地状态投影成 model 字典，并注入棋子格回调与本作命令回调；
## 本文件不读取任何作品状态、不出现作品名/专规规则。

const Style32 := preload("res://scripts/view/series_ui/series_theme.gd")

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