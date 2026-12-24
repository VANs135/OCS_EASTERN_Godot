extends RefCounted

## 试跑初设窗口作品层插件（L3）边界与交互夹具：
## 共享试跑壳动态挂插件；插件只回传结构化动作；空状态不生成按钮。

const TfbSetup := preload("res://works/tfb/view/trial_setup.gd")
const CrimeaSetup := preload("res://works/crimea/view/trial_setup.gd")


class FakeHost:
	var content_root := VBoxContainer.new()
	var sent: Array = []

	func content() -> VBoxContainer:
		return content_root

	func add_row(title: String) -> HBoxContainer:
		var row := HBoxContainer.new()
		content_root.add_child(row)
		var label := Label.new()
		label.text = title
		row.add_child(label)
		return row

	func add_options(row: Container, values: Array, initial := "") -> OptionButton:
		var option := OptionButton.new()
		row.add_child(option)
		for value: Variant in values:
			option.add_item(str(value))
		var index := values.find(initial)
		if index >= 0:
			option.select(index)
		return option

	func add_button(row: Container, title: String, apply: Callable) -> Button:
		var button := Button.new()
		button.text = title
		button.pressed.connect(apply)
		row.add_child(button)
		return button

	func send_action(action: Dictionary) -> void:
		sent.append(action)


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_shared_trial_boundary(expect)
	_tfb_axis(expect, compare)
	_tfb_soviet(expect, compare)
	_crimea_axis(expect, compare)
	_crimea_ground(expect, compare)
	_crimea_empty(expect)


static func _shared_trial_boundary(expect: Callable) -> void:
	var source := FileAccess.get_file_as_string("res://scripts/view/opening_trial.gd")
	expect.call(not source.is_empty(), "共享试跑壳源码可读")
	expect.call(not source.contains('"tfb"') and not source.contains('"crimea"'),
		"共享试跑壳不写死 TFB/克里米亚作品名")
	expect.call(not source.contains("view.session =="), "共享试跑壳不按 view.session 分支")
	expect.call(source.contains("TRIAL_PLUGIN_PATH"), "共享试跑壳按作品 id 动态定位作品层插件")
	var tfb_script: Script = load("res://works/tfb/view/trial_setup.gd")
	var crimea_script: Script = load("res://works/crimea/view/trial_setup.gd")
	expect.call(tfb_script != null and tfb_script.has_method("fill"), "TFB 作品层初设插件暴露 fill")
	expect.call(crimea_script != null and crimea_script.has_method("fill"), "克里米亚作品层初设插件暴露 fill")


static func _tfb_axis(expect: Callable, compare: Callable) -> void:
	var host := FakeHost.new()
	var state := {
		"openingAlertDraws": [{"hex": "E05.11", "item": "PG"}],
		"openingAlerts": [{"side": "axis", "kind": "pg_ag", "hex": "E05.11"}],
		"partisanTracks": {"P01.01": "P01.02"},
		"trackTargets": {"P01.01": ["P01.02", "P01.03"]},
	}
	TfbSetup.fill(host, state, "axis")
	var texts := _texts(host.content_root)
	expect.call(texts.has("E05.11   PG"), "TFB 插件渲染已抽取的初设预警")
	expect.call(_button(host.content_root, "抽取初设预警单位") == null, "TFB 固定格初设预警不显示手动抽取按钮")
	compare.call(host.sent.size(), 0, "TFB 固定格预警展示不产生手动命令")
	expect.call(_button(host.content_root, "设置朝向") == null, "TFB 轴心不显示游击队小径方向控件")
	host.content_root.free()


static func _tfb_soviet(expect: Callable, compare: Callable) -> void:
	var host := FakeHost.new()
	var state := {
		"openingAlertDraws": [{"hex": "E05.11", "item": "PG"}],
		"openingAlerts": [{"side": "axis", "kind": "pg_ag", "hex": "E05.11"}],
		"partisanTracks": {"P01.01": "P01.02"},
		"trackTargets": {"P01.01": ["P01.02", "P01.03"]},
	}
	TfbSetup.fill(host, state, "soviet")
	expect.call(_button(host.content_root, "抽取初设预警单位") == null, "TFB 苏军不显示预警抽取按钮")
	expect.call(_texts(host.content_root).has("E05.11   PG"), "TFB 初设预警仅作为已落位结果展示")
	var button := _button(host.content_root, "设置朝向")
	expect.call(button != null, "TFB 苏军初设显示游击队小径方向按钮")
	if button != null:
		var option := _first_option(host.content_root)
		if option != null and option.item_count > 1:
			option.select(1)
		button.pressed.emit()
	compare.call(host.sent.size(), 1, "TFB 小径方向按钮回传一次动作")
	compare.call(host.sent[0] if host.sent.size() > 0 else {},
		{"type": "orient-partisan-track", "hex": "P01.01", "target": "P01.03"},
		"TFB 小径方向按当前下拉选择回传")
	host.content_root.free()


static func _crimea_axis(expect: Callable, compare: Callable) -> void:
	var host := FakeHost.new()
	var state := {
		"pendingPlacements": {
			"air1": {"id": "air1", "ref": "Bf 109", "side": "axis", "group": "air",
				"location": {"kind": "airbase-choice"}},
			"air2": {"id": "air2", "ref": "Ju 87", "side": "soviet", "group": "air",
				"location": {"kind": "airbase-choice"}},
		},
		"openingAirbases": {"F10.10": {"side": "axis"}, "F20.20": {"side": "soviet"}},
		"openingSupply": {"axis": 11, "soviet": 0},
	}
	CrimeaSetup.fill(host, state, "axis")
	var deploy := _button(host.content_root, "部署至空军基地")
	expect.call(deploy != null, "克里米亚初设显示飞机部署按钮")
	if deploy != null:
		deploy.pressed.emit()
	compare.call(host.sent[0] if host.sent.size() > 0 else {},
		{"type": "base-opening-aircraft", "unitId": "air1", "hex": "F10.10"},
		"克里米亚飞机部署返回结构化命令")
	var site := _first_line_edit(host.content_root)
	var amount := _first_spin(host.content_root)
	site.text = "F10.11"
	amount.value = 3
	var place := _button(host.content_root, "放置补给")
	expect.call(place != null, "克里米亚初设显示补给放置按钮")
	if place != null:
		place.pressed.emit()
	compare.call(host.sent[1] if host.sent.size() > 1 else {},
		{"type": "place-opening-supply", "hex": "F10.11", "sp": 3},
		"克里米亚补给放置返回格号与 SP")
	host.content_root.free()


static func _crimea_empty(expect: Callable) -> void:
	var host := FakeHost.new()
	CrimeaSetup.fill(host, {"pendingPlacements": {}, "openingAirbases": {}, "openingSupply": {}}, "axis")
	compare_zero(expect, host.content_root.get_child_count(), "克里米亚无待部署项时不渲染空行与空按钮")
	host.content_root.free()


static func _crimea_ground(expect: Callable, compare: Callable) -> void:
	var host := FakeHost.new()
	var state := {
		"pendingPlacements": {
			"unit1": {"id": "unit1", "ref": "Ge 767 Arty Rgt", "side": "axis", "group": "units",
				"location": {"kind": "within", "anchor": "12.29", "radius": 5}},
			"air1": {"id": "air1", "ref": "Bf 109", "side": "axis", "group": "air",
				"location": {"kind": "airbase-choice"}},
		},
		"openingAirbases": {"6.34": {"side": "axis"}, "10.04": {"side": "soviet"}},
		"openingSupply": {},
	}
	CrimeaSetup.fill(host, state, "axis")
	expect.call(_button(host.content_root, "部署至空军基地") != null, "克里米亚待部署飞机仍走空军基地行")
	var row_place := _button(host.content_root, "布设至格")
	expect.call(row_place != null, "克里米亚范围布设地面单位显示布设至格按钮")
	expect.call(_texts(host.content_root).has("待布设地面单位  1 个"), "克里米亚范围单位单独成行不计入飞机数")
	if row_place != null:
		var site := _last_line_edit(host.content_root)
		site.text = "F12.29"
		row_place.pressed.emit()
	compare.call(host.sent.size(), 1, "克里米亚范围单位按钮回传一次动作")
	compare.call(host.sent[0] if host.sent.size() > 0 else {},
		{"type": "place-opening-unit", "unitId": "unit1", "hex": "F12.29"},
		"克里米亚范围单位布设返回单位 id 与格号")
	host.content_root.free()
	var choice_host := FakeHost.new()
	var choice_state := {
		"pendingPlacements": {
			"unit2": {"id": "unit2", "ref": "Axis Truck", "side": "axis", "group": "units",
				"location": {"kind": "choice"}},
		},
		"openingAirbases": {},
		"openingSupply": {},
	}
	CrimeaSetup.fill(choice_host, choice_state, "axis")
	expect.call(_texts(choice_host.content_root).has("待布设地面单位  1 个"),
		"克里米亚 choice 任意格地面单位单独成行")
	var choice_pick := _first_option(choice_host.content_root)
	expect.call(choice_pick != null and choice_pick.item_count == 1
		and choice_pick.get_item_text(0) == "Axis Truck（任意格）",
		"克里米亚 choice 单位标签显示任意格而非空锚点")
	var choice_button := _button(choice_host.content_root, "布设至格")
	expect.call(choice_button != null, "克里米亚 choice 自由落位地面单位显示布设至格按钮")
	if choice_button != null:
		var choice_site := _last_line_edit(choice_host.content_root)
		choice_site.text = "F12.03"
		choice_button.pressed.emit()
	compare.call(choice_host.sent.size(), 1, "克里米亚 choice 单位按钮回传一次动作")
	compare.call(choice_host.sent[0] if choice_host.sent.size() > 0 else {},
		{"type": "place-opening-unit", "unitId": "unit2", "hex": "F12.03"},
		"克里米亚 choice 单位布设返回单位 id 与格号")
	choice_host.content_root.free()


static func _last_line_edit(node: Node) -> LineEdit:
	var found: LineEdit = null
	for child: Node in node.get_children():
		if child is LineEdit:
			found = child as LineEdit
		else:
			var deeper := _last_line_edit(child)
			if deeper != null:
				found = deeper
	return found


static func compare_zero(expect: Callable, actual: int, label: String) -> void:
	expect.call(actual == 0, label)


static func _texts(node: Node) -> Array:
	var result: Array = []
	if node is Label and (node as Label).text != "":
		result.append((node as Label).text)
	for child: Node in node.get_children():
		result.append_array(_texts(child))
	return result


static func _walk(node: Node, predicate: Callable) -> Node:
	if predicate.call(node):
		return node
	for child: Node in node.get_children():
		var found := _walk(child, predicate)
		if found != null:
			return found
	return null


static func _button(node: Node, title: String) -> Button:
	return _walk(node, func(item: Node) -> bool:
		return item is Button and (item as Button).text == title) as Button


static func _first_option(node: Node) -> OptionButton:
	return _walk(node, func(item: Node) -> bool: return item is OptionButton) as OptionButton


static func _first_line_edit(node: Node) -> LineEdit:
	return _walk(node, func(item: Node) -> bool: return item is LineEdit) as LineEdit


static func _first_spin(node: Node) -> SpinBox:
	return _walk(node, func(item: Node) -> bool: return item is SpinBox) as SpinBox