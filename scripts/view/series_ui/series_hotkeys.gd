extends RefCounted

## 对局表盘通用热键（L1）：把键盘事件映射成各作表盘都认识的抽象命令。
## 不写作品名、不绑定具体棋子或规则；各作只需在 _command 里处理同名动作。

static func command_for(event: InputEvent) -> String:
	if not event is InputEventKey:
		return ""
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return ""
	if key.ctrl_pressed or key.meta_pressed or key.alt_pressed:
		return ""
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			return "advance"
		KEY_U:
			return "undo"
		KEY_ESCAPE:
			return "cancel"
		KEY_PLUS, KEY_EQUAL, KEY_KP_ADD:
			return "zoom-in"
		KEY_MINUS, KEY_KP_SUBTRACT:
			return "zoom-out"
		KEY_0, KEY_KP_0:
			return "fit"
	return ""