extends RefCounted

## L2 东线家族专规 UI 共享面板渲染夹具：只用合成 profile/view，证明按钮动作回传、
## 不可用项压暗并显示一行拒绝原因、关闭模块整段不显示，不读取任何作品文件。

const L2Panel := preload("res://scripts/view/series_l2_ui/series_l2_panel.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_render_options(expect, compare)
	_hidden_modules(expect)
	_empty_view(expect)
	_panel_fit(expect, compare)


static func _panel_fit(expect: Callable, compare: Callable) -> void:
	compare.call(L2Panel.panel_height(390.0, 82.0, 26.0), 282.0, "844x390 视口下 L2 面板高度收缩到安全边距内")
	compare.call(L2Panel.panel_height(360.0, 56.0, 8.0), 296.0, "780x360 视口下 L2 面板高度收缩到安全边距内")
	compare.call(L2Panel.panel_height(900.0, 82.0, 26.0), 520.0, "桌面视口下 L2 面板保持最大高度")
	var vp := SubViewport.new()
	vp.size = Vector2i(844, 390)
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(vp)
	var panel = L2Panel.new()
	vp.add_child(panel)
	panel.place_below(82.0, 26.0)
	compare.call(panel.offset_bottom, 364.0, "place_below 底边不越过 844x390 视口")
	expect.call(panel.offset_bottom <= float(vp.size.y) - 26.0, "面板底部留出安全边距")
	vp.free()


static func _view() -> Dictionary:
	return {
		"common": {"date": "1944-01-01", "turn": 1, "phase": "movement", "actor": "a",
			"footer": {}, "hex": {}, "stacks": []},
		"modules": {
			"front_posture": {"enabled": true, "fronts": [{"id": "f1", "title": "前线",
				"postureLabel": "进攻", "options": [
					{"label": "转守势", "enabled": false, "disabledReason": "当前姿态不可切换",
						"action": {"type": "front-posture-set"}},
					{"label": "推进", "enabled": true, "action": {"type": "front-posture-set"}},
				]}]},
			"fortification": {"enabled": false, "levels": {}},
			"rail": {"enabled": true, "capacity": {"title": "运力", "rows": [
				{"label": "干线", "value": "2"}]}},
		},
	}


static func _profile() -> Dictionary:
	return {"modules": {"front_posture": {"enabled": true}, "fortification": {"enabled": false},
		"rail": {"enabled": true}}}


static func _render_options(expect: Callable, compare: Callable) -> void:
	var panel = L2Panel.new()
	var emitted: Array = []
	var stats := {"disabled": 0, "enabled": 0}
	panel.action_requested.connect(func(action: Dictionary) -> void: emitted.append(action))
	panel.set_l2(_profile(), _view())
	var texts: Array = []
	_collect(panel, texts, func(button: Button) -> void:
		if button.text == "转守势":
			stats.disabled += 1
			expect.call(button.disabled, "拒绝原因对应按钮被压暗")
		elif button.text == "推进":
			stats.enabled += 1
			expect.call(not button.disabled, "可用按钮不置灰")
			button.pressed.emit())
	expect.call(texts.has("当前姿态不可切换"), "不可用按钮的拒绝原因有可见文字行")
	compare.call(int(stats.disabled), 1, "不可用按钮存在")
	compare.call(int(stats.enabled), 1, "可用按钮存在")
	compare.call(emitted.size(), 1, "点击可用按钮回传一次动作")
	compare.call(str(emitted[0].get("type", "")) if not emitted.is_empty() else "",
		"front-posture-set", "回传结构化动作类型")
	expect.call(texts.has("运力"), "启用的其它模块同时渲染")
	panel.free()


static func _hidden_modules(expect: Callable) -> void:
	var panel = L2Panel.new()
	panel.set_l2(_profile(), _view())
	var texts: Array = []
	_collect(panel, texts, func(_button: Button) -> void: pass)
	expect.call(not texts.has("工事与障碍"), "profile 关闭的模块整段不显示")
	expect.call(texts.has("阵线姿态"), "profile 开启的模块显示")
	panel.free()


static func _empty_view(expect: Callable) -> void:
	var panel = L2Panel.new()
	panel.clear_l2()
	var texts: Array = []
	_collect(panel, texts, func(_button: Button) -> void: pass)
	expect.call(texts.has("当前剧本未启用专规模块"), "空投影显示一行空状态")
	panel.free()


static func _collect(node: Node, texts: Array, on_button: Callable) -> void:
	if node is Button:
		on_button.call(node as Button)
	elif node is Label:
		var text := (node as Label).text
		if text != "":
			texts.append(text)
	for child: Node in node.get_children():
		_collect(child, texts, on_button)