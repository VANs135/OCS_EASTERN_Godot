extends RefCounted

## 开局前剧本选择页、可选规则接线与表盘通用热键的回归。

const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const PregameData := preload("res://scripts/session/pregame_data.gd")
const Model := preload("res://scripts/view/pregame/pregame_setup_model.gd")
const Options := preload("res://works/smolensk/rules/options.gd")
const Match := preload("res://works/smolensk/runtime/match.gd")
const Hotkeys := preload("res://scripts/view/series_ui/series_hotkeys.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	_test_options(expect, compare)
	_test_pregame_model(expect, compare)
	_test_match_options(expect)
	_test_hotkeys(expect, compare)


static func _test_options(expect: Callable, compare: Callable) -> void:
	var resolved := Options.resolve(["4.1a-2.3e", "4.1c-rail-repair", "4.1a-3.4", "3.4b-sp-panzer"])
	expect.call(bool(resolved.ignoreSovietOperationalLimits), "选项 · 4.1a-2.3e 忽略苏军作战限制")
	expect.call(bool(resolved.earlyRailRepairRoutes), "选项 · 4.1c 铁路早期路线")
	expect.call(not bool(resolved.panzerDividingLine), "选项 · 4.1a 忽略 3.4 关闭分界线")
	expect.call(bool(resolved.panzerSupply), "选项 · 3.4b SP 需按装甲集群分配")
	expect.call(not bool(resolved.panzerDividingLine) and str(resolved.agreedOptions[2]) == "4.1a-3.4",
		"3.4b 不误触发 4.1a-3.4 之外的判断")
	var legacy := Options.resolve(["4.1a 忽略 3.4（Guderian & Hoth）", "4.1a 忽略 2.3e（苏军作战限制）"])
	expect.call(not bool(legacy.panzerDividingLine) and bool(legacy.ignoreSovietOperationalLimits),
		"选项 · 旧中文标签仍可解析")
	var compiled := Options.compile_options(resolved)
	expect.call(compiled.size() == Options.DEFAULTS.size(), "选项 · 编译只输出 DEFAULTS 布尔键")
	expect.call(bool(compiled.earlyRailRepairRoutes) and not compiled.has("agreedOptions"),
		"选项 · agreedOptions 不进入 Rules.compile")
	var explicit := Options.resolve({"panzerSupply": true})
	expect.call(bool(explicit.panzerSupply), "选项 · 显式布尔键被接受")
	compare.call(Options.resolve({"resolved": resolved}), resolved, "选项 · resolved 可往返保存")


static func _test_pregame_model(expect: Callable, compare: Callable) -> void:
	var loaded := WorksCatalog.entries()
	expect.call(loaded.ok, "目录可读取")
	if not loaded.ok:
		return
	var work: Dictionary = {}
	var rows: Array = []
	for entry: Dictionary in loaded.value.works:
		if str(entry.get("workId", "")) == "smolensk":
			work = entry
	for entry: Dictionary in loaded.value.scenarios:
		if str(entry.get("workId", "")) == "smolensk":
			rows.append(entry)
	expect.call(not work.is_empty() and rows.size() == 8, "斯摩棱斯克 8 个剧本进入目录")
	if work.is_empty() or rows.is_empty():
		return
	var pregame := PregameData.for_work(work)
	expect.call(PregameData.option_items(pregame).size() == 12, "斯摩棱斯克开局前数据有 12 条共识")
	var intro_meta := PregameData.scenario_meta(pregame, "00-vitebsk")
	expect.call(bool(intro_meta.get("singlePlayerTurn", false)) and bool(intro_meta.get("optionalRulesForbidden", false)),
		"Intro 标为单回合试跑且禁止可选规则")
	expect.call(str(intro_meta.get("weatherLabel", "")) == "受限飞行（Limited Flight）" and str(intro_meta.get("turnsLabel", "")) == "1 回合",
		"Intro 开局前事实字段齐全")
	var forbidden_model := Model.build(work, rows, pregame, "00-vitebsk", {"4.1a-2.3e": true}, true)
	var groups: Array = forbidden_model.groups
	expect.call(groups.size() == 2 and str(groups[0].id) == "teaching" and str(groups[1].id) == "normal",
		"教学/常规分组同时出现，常规组保留同一剧本")
	expect.call((groups[0].cards as Array).size() == 1 and str(groups[0].cards[0].tag) == "教学 · 单回合",
		"教学组只列单回合试跑剧本")
	expect.call(str(groups[0].cards[0].title) == str(groups[1].cards[0].title), "教学与常规指向同一剧本标题")
	expect.call(bool(groups[0].cards[0].selected) == false and bool(groups[1].cards[0].selected),
		"同一剧本选中状态只在常规卡上")
	var teaching_model := Model.build(work, rows, pregame, "00-vitebsk", {}, false, true)
	expect.call(bool(teaching_model.groups[0].cards[0].selected) and not bool(teaching_model.groups[1].cards[0].selected),
		"从教学组进入时选中状态只落在教学卡")
	var blocked: Dictionary = forbidden_model.detail
	expect.call(bool(blocked.options.forbidden), "Intro 右列显示可选规则禁用")
	expect.call(str(blocked.options.notice) == "本剧本不采用可选规则" and str(blocked.options.countText) == "已采用 0 项",
		"Intro 即便有勾选也显示 0 项")
	expect.call(bool(blocked.options.expanded) == false, "禁用剧本不展开选项")
	expect.call(str(blocked.primary.label) == "进入初设 →" and bool(blocked.primary.enabled), "Intro 主按钮可进入初设")
	var model := Model.build(work, rows, pregame, "01-smolensk-campaign", {"4.1a-2.3e": true, "4.1c-rail-repair": true}, true)
	var detail: Dictionary = model.detail
	expect.call(str(detail.options.countText) == "已采用 2 项", "常规剧本右列统计已采用选项")
	expect.call(bool(detail.options.expanded) and (detail.options.items as Array).size() == 12, "决策列内联展开 12 条选项")
	var checked_count := 0
	for item: Dictionary in detail.options.items:
		if bool(item.checked):
			checked_count += 1
	expect.call(checked_count == 2, "只有勾选的 2 条显示选中")
	expect.call(str(detail.numberLabel) == "剧本 01", "右列标出当前剧本号")
	var facts: Array = detail.facts
	expect.call(facts.size() == 4 and str(facts[0].value) == "轴心国" and str(facts[2].value) == "19 回合",
		"剧本 01 事实行：先手/回合来自作品数据")
	expect.call(str(detail.modeItems[0].label) == "SOLO" and (detail.modeItems as Array).size() == 1,
		"对局模式如实显示目录里的 SOLO")
	expect.call(not detail.modeNote.is_empty(), "对局模式带单机说明")
	var second := PregameData.for_work(_work_by_id(loaded.value.works, "third-winter"))
	expect.call(PregameData.option_items(second).size() == 6, "第三冬沿用同一组件与 6 条可选规则")
	compare.call(PregameData.option_items(second)[0].id, "21.2", "第三冬选项 id 保持兼容")


static func _work_by_id(works: Array, work_id: String) -> Dictionary:
	for entry: Dictionary in works:
		if str(entry.get("workId", "")) == work_id:
			return entry
	return {}


static func _test_match_options(expect: Callable) -> void:
	var intro := Match.start(11, "00-vitebsk", {"optionalRules": ["4.1a-2.3e", "3.4b-sp-panzer"]})
	expect.call(intro.ok, "Match.start · Intro 可开局")
	if intro.ok:
		var intro_options: Dictionary = intro.value.state.options
		expect.call((intro_options.agreedOptions as Array).is_empty()
			and not bool(intro_options.ignoreSovietOperationalLimits) and not bool(intro_options.panzerSupply),
			"Intro 即使传入选项也不采用")
	var game := Match.start(11, "01-smolensk-campaign",
		{"optionalRules": ["4.1a-2.3e", "4.1c-rail-repair", "4.1a-3.4", "3.4b-sp-panzer"]})
	expect.call(game.ok, "Match.start · 01 带选项可开局")
	if game.ok:
		var options: Dictionary = game.value.state.options
		expect.call(bool(options.ignoreSovietOperationalLimits) and bool(options.earlyRailRepairRoutes),
			"选项进入对局状态")
		expect.call(game.value._panzer_option_ignored(), "4.1a-3.4 让分界线义务忽略")
		expect.call(game.value._panzer_option_enabled("3.4b"), "3.4b 开关进入对局状态")
		expect.call(not game.value._panzer_rules_active(), "忽略 3.4 时 3.4b 不生效")
		var judged: Dictionary = game.value.compiled.provides["smolensk.options"].value
		expect.call(bool(judged.earlyRailRepairRoutes) and bool(judged.ignoreSovietOperationalLimits),
			"规则编译器拿到编译后的选项")
		expect.call(not bool(judged.panzerDividingLine), "规则编译器拿到 4.1a-3.4 结果")
	var supply_only := Match.start(11, "01-smolensk-campaign", {"optionalRules": ["3.4b-sp-panzer"]})
	expect.call(supply_only.ok, "Match.start · 仅 3.4b 可开局")
	if supply_only.ok:
		expect.call(not supply_only.value._panzer_option_ignored() and supply_only.value._panzer_option_enabled("3.4b"),
			"仅开 3.4b 时分界线义务仍保留")
		expect.call(supply_only.value._panzer_rules_active(), "仅开 3.4b 时装甲集群补给规则生效")


static func _test_hotkeys(expect: Callable, compare: Callable) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ENTER
	compare.call(Hotkeys.command_for(key), "advance", "热键 · Enter 推进/确认")
	key.keycode = KEY_KP_ENTER
	compare.call(Hotkeys.command_for(key), "advance", "热键 · 小键盘 Enter")
	key.keycode = KEY_U
	compare.call(Hotkeys.command_for(key), "undo", "热键 · U 撤销")
	key.keycode = KEY_ESCAPE
	compare.call(Hotkeys.command_for(key), "cancel", "热键 · Esc 取消")
	key.keycode = KEY_PLUS
	compare.call(Hotkeys.command_for(key), "zoom-in", "热键 · + 放大")
	key.keycode = KEY_EQUAL
	compare.call(Hotkeys.command_for(key), "zoom-in", "热键 · = 放大")
	key.keycode = KEY_MINUS
	compare.call(Hotkeys.command_for(key), "zoom-out", "热键 · - 缩小")
	key.keycode = KEY_0
	compare.call(Hotkeys.command_for(key), "fit", "热键 · 0 适应窗口")
	key.keycode = KEY_U
	key.ctrl_pressed = true
	compare.call(Hotkeys.command_for(key), "", "热键 · Ctrl+U 不触发")
	key.ctrl_pressed = false
	key.echo = true
	compare.call(Hotkeys.command_for(key), "", "热键 · 长按重复不触发")
	key.echo = false
	key.pressed = false
	compare.call(Hotkeys.command_for(key), "", "热键 · 松开不触发")
	expect.call(Hotkeys.command_for(InputEventMouseButton.new()) == "", "热键 · 非键盘事件忽略")