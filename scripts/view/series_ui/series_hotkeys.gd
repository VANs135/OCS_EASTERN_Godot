extends RefCounted

## 对局表盘通用热键（L1）：把键盘事件映射成各作表盘都认识的抽象命令。
## 对照 Web 91ddd26f · hotkeys.ts：1/M 移动、2/B/F 战斗、S 整堆叠、Enter 结束移动/推进、
## U/Backspace 撤销、Esc 取消、T 切方、+/-/0 缩放、H 侧栏、? 说明、Ctrl+S 存档。
## 不写作品名、不绑定具体棋子或规则；各作只需在 _command 里处理同名动作。

const ACTIONS := ["tool-move", "tool-battle", "stack-toggle", "move-end", "undo",
	"cancel", "side-next", "zoom-in", "zoom-out", "fit", "panel-toggle",
	"help-toggle", "save-open"]

const DOCS := [
	{"keys": "1 / M", "action": "tool-move", "label": "工具：移动（点己方堆叠开始移动）", "rule": "6.1"},
	{"keys": "2 / B / F", "action": "tool-battle", "label": "工具：战斗 / 轰炸 / 空军（点目标格）", "rule": "9.0 / 10.0 / 14.2f"},
	{"keys": "S", "action": "stack-toggle", "label": "整堆叠开关（同格一起动）", "rule": "6.1"},
	{"keys": "Enter", "action": "move-end", "label": "结束本次移动 / 没有待决时进入下一环节", "rule": "6.1 / 2.2"},
	{"keys": "U / Backspace", "action": "undo", "label": "撤销一步", "rule": "6.1"},
	{"keys": "Esc", "action": "cancel", "label": "取消当前交互 / 关小窗", "rule": "—"},
	{"keys": "T", "action": "side-next", "label": "切到对手（只翻行动方，不切视角）", "rule": "2.2"},
	{"keys": "+ / =", "action": "zoom-in", "label": "地图放大", "rule": "—"},
	{"keys": "- / _", "action": "zoom-out", "label": "地图缩小", "rule": "—"},
	{"keys": "0", "action": "fit", "label": "适应窗口", "rule": "—"},
	{"keys": "H", "action": "panel-toggle", "label": "折叠 / 展开侧栏", "rule": "—"},
	{"keys": "Ctrl + S", "action": "save-open", "label": "存档 / 读档", "rule": "D1 / C15"},
	{"keys": "?", "action": "help-toggle", "label": "显示 / 隐藏本说明", "rule": "—"},
]


static func command_for(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return ""
	var modifier := key.ctrl_pressed or key.meta_pressed
	if modifier:
		if key.alt_pressed:
			return ""
		return "save-open" if key.keycode == KEY_S else ""
	if key.alt_pressed:
		return ""
	match key.keycode:
		KEY_1, KEY_M:
			return "tool-move"
		KEY_2, KEY_B, KEY_F:
			return "tool-battle"
		KEY_S:
			return "stack-toggle"
		KEY_ENTER, KEY_KP_ENTER:
			return "move-end"
		KEY_BACKSPACE, KEY_U:
			return "undo"
		KEY_ESCAPE:
			return "cancel"
		KEY_T:
			return "side-next"
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			return "zoom-in"
		KEY_MINUS, KEY_UNDERSCORE, KEY_KP_SUBTRACT:
			return "zoom-out"
		KEY_0, KEY_KP_0:
			return "fit"
		KEY_H:
			return "panel-toggle"
		KEY_QUESTION:
			return "help-toggle"
		KEY_SLASH:
			if key.shift_pressed:
				return "help-toggle"
	return ""


## 输入框（文本编辑）聚焦时一律不触发快捷键，把按键交还输入框。
static func is_typing_owner(focus: Variant) -> bool:
	return focus is LineEdit or focus is TextEdit


## 焦点在按钮/复选等控件上时，回车与空格归控件自身（按钮激活），热键既不派发也不吞键。
static func control_owns_key(event: InputEvent, focus: Variant) -> bool:
	if not event is InputEventKey or not (focus is BaseButton):
		return false
	var key := event as InputEventKey
	return key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]


## 说明表：每条含按键、动作、说明与条款号（供快捷键说明窗与测试逐条核对）。
static func docs() -> Array:
	return DOCS.duplicate(true)
