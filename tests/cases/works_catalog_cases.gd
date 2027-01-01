extends RefCounted

## 作品目录与显式开局请求：菜单、桥和盘面共用的选择来源。
## 全部剧本可查，进入对局仍由各条目的开放状态决定。

const WorksCatalog := preload("res://scripts/session/works_catalog.gd")
const OpeningRequest := preload("res://scripts/session/opening_request.gd")
const AppState := preload("res://scripts/app_state.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var catalog := WorksCatalog.entries()
	expect.call(catalog.ok, catalog.get("errorMessage", "作品目录可读"))
	if not catalog.ok:
		return
	var works: Array = catalog.value.works
	var scenarios: Array = catalog.value.scenarios
	# 六作 = 四个单作壳（第三冬 / 斯摩棱斯克 / TFB / 克里米亚）+ 两个联动作品（#226 开放入口）。
	expect.call(works.size() == 6 and scenarios.size() == 34, "目录登记六作（四作 + 两个联动）共 34 个剧本")

	var keys := {}
	for entry: Dictionary in scenarios:
		keys["%s/%s" % [entry.workId, entry.scenarioId]] = true
	expect.call(keys.size() == scenarios.size(), "作品与剧本键不重复")

	var by_work := {}
	var locked := 0
	for entry: Dictionary in scenarios:
		by_work[entry.workId] = int(by_work.get(entry.workId, 0)) + 1
		if entry.status == "locked":
			locked += 1
			expect.call(OpeningRequest.validate(OpeningRequest.make(entry)).get("errorCode") == "opening:locked",
				"%s 可查，未接会话时拒绝启动" % entry.scenarioId)
	expect.call(by_work.get("third-winter", 0) == 9, "第三冬九个剧本全部在目录里")
	expect.call(by_work.get("smolensk", 0) == 8 and by_work.get("tfb", 0) == 7 \
		and by_work.get("crimea", 0) == 7 and locked == 2, "其余三作登记全部数据包，2 项锁定只可查看")
	var third_winter_scene := "res://works/third-winter/view/table.tscn"
	expect.call(ResourceLoader.exists(third_winter_scene), "第三冬对局场景文件存在")
	for scenario_id: String in ["01-dnepr-battles", "02-gotterdammerung", "03-red-thunder",
			"04-mansteins-fire-brigade", "05-ii-ss-pz-corps-strike", "06-rumanian-finish",
			"07-hubes-pocket", "09-kirovograd-armor-defense"]:
		var third_winter_entry := WorksCatalog.scenario(scenario_id)
		expect.call(str(third_winter_entry.get("entry", "")) == "scene"
			and str(third_winter_entry.get("scene", "")) == third_winter_scene,
			"%s 以 entry=scene 指向第三冬对局场景" % scenario_id)
	expect.call(str(WorksCatalog.scenario("08-korsun-pocket").get("entry", "")) == "bridge-default",
		"08 保留显式 bridge-default 入口")
	var entry_less := 0
	for entry: Dictionary in scenarios:
		if str(entry.get("status", "")) != "locked" and str(entry.get("entry", "")) == "":
			entry_less += 1
	expect.call(entry_less == 0, "目录不再有无 entry 走旧分支的剧本")
	var menu_source := FileAccess.get_file_as_string("res://scripts/menu.gd")
	expect.call(menu_source.contains("change_scene_to_file(scene if scene != \"\" else \"res://main-native.tscn\")"),
		"菜单续档按目录 scene 打开，无 scene 时回落原生桥")

	for scenario_id in ["tfb-ttw-september-opening", "tfb-ttw-january-opening", "ttw-crimea-september-opening"]:
		var linked_entry := WorksCatalog.scenario(scenario_id)
		expect.call(not linked_entry.is_empty() and not str(linked_entry.get("mapId", "")).is_empty() \
			and not str(linked_entry.get("openingId", "")).is_empty(),
			"%s 目录条目带联动地图组与开局键" % scenario_id)
	var linked_match := WorksCatalog.scenario_for_linked("tfb-ttw", "september")
	expect.call(str(linked_match.get("scenarioId", "")) == "tfb-ttw-september-opening",
		"联动存档按 mapId/openingId 反查到对应剧本入口")
	expect.call(WorksCatalog.scenario_for_linked("tfb-ttw", "nope").is_empty() \
		and WorksCatalog.scenario_for_linked("", "september").is_empty(),
		"不匹配或缺键的联动反查返回空")

	var vitebsk := WorksCatalog.scenario("00-vitebsk")
	expect.call(str(vitebsk.get("status", "")) == "trial", "维捷布斯克按试跑标注")
	expect.call(str(vitebsk.get("scene", "")).ends_with("table.tscn")
		and ResourceLoader.exists(str(vitebsk.get("scene", ""))), "试跑条目指向真实对局场景")
	var entry_modes := {}
	for work_entry: Dictionary in works:
		entry_modes[str(work_entry.workId)] = str(work_entry.get("entryMode", ""))
	for work_id: String in ["tfb", "crimea"]:
		expect.call(entry_modes.get(work_id, "") == "series-match",
			"%s 作品层登记共享对局入口" % work_id)
	for scenario_id: String in ["01-red-army-resurgent", "02-liberation-offensive", "03-vitebsk-winter-siege", "04-festung-kovel",
			"07-fighting-retreat", "05-partisan-army", "03-eviction-notice", "01-rite-of-passage",
			"02-tiger-by-the-tail", "05-cross-of-iron", "07-liberation-offensive"]:
		var playable := WorksCatalog.scenario(scenario_id)
		expect.call(playable.get("status") == "playable"
			and playable.get("scene") == "res://scripts/view/series_match.tscn"
			and ResourceLoader.exists(str(playable.get("scene", "")))
			and OpeningRequest.validate(OpeningRequest.make(playable)).ok,
			"%s 从目录进入共享对局场景可玩" % scenario_id)
	for scenario_id: String in ["06-sword-of-damocles"]:
		expect.call(WorksCatalog.scenario(scenario_id).get("status") == "locked"
			and WorksCatalog.scenario(scenario_id).get("note", "").contains("待接"),
			"克里米亚 %s 保持锁定" % scenario_id)
	expect.call(WorksCatalog.scenario("05-cross-of-iron").get("note", "").contains("护航")
		and WorksCatalog.scenario("05-cross-of-iron").get("note", "").contains("护航封锁")
		and WorksCatalog.scenario("05-cross-of-iron").get("note", "").contains("TP 载货")
		and WorksCatalog.scenario("05-cross-of-iron").get("note", "").contains("未接线"),
		"克里米亚 05 目录备注标注护航航线、护航封锁/TP 与未接线项")
	expect.call(WorksCatalog.scenario("07-liberation-offensive").get("note", "").contains("护航")
		and WorksCatalog.scenario("07-liberation-offensive").get("note", "").contains("护航封锁")
		and WorksCatalog.scenario("07-liberation-offensive").get("note", "").contains("TP 载货")
		and WorksCatalog.scenario("07-liberation-offensive").get("note", "").contains("撤离 RE"),
		"克里米亚 07 目录备注标注护航航线、护航封锁/TP 与撤离 RE 分档")
	expect.call(WorksCatalog.scenario("05-partisan-army").get("note", "").contains("终局"),
		"TFB 05 目录备注标注全阶段与终局")
	expect.call(WorksCatalog.scenario("04-festung-kovel").get("note", "").contains("图外空军基地")
		and WorksCatalog.scenario("04-festung-kovel").get("note", "").contains("终局"),
		"TFB 04 目录备注标注图外基地与终局计分")
	expect.call(WorksCatalog.scenario("03-vitebsk-winter-siege").get("note", "").contains("方面军")
		and WorksCatalog.scenario("03-vitebsk-winter-siege").get("note", "").contains("终局"),
		"TFB 03 目录备注标注双方面军与终局判定")
	expect.call(WorksCatalog.scenario("01-red-army-resurgent").get("note", "").contains("方面军")
		and WorksCatalog.scenario("01-red-army-resurgent").get("note", "").contains("终局")
		and WorksCatalog.scenario("01-red-army-resurgent").get("note", "").contains("未接线"),
		"TFB 01 目录备注标注四面方面军、终局计分与未接线项")
	expect.call(WorksCatalog.scenario("02-liberation-offensive").get("note", "").contains("方面军")
		and WorksCatalog.scenario("02-liberation-offensive").get("note", "").contains("终局")
		and WorksCatalog.scenario("02-liberation-offensive").get("note", "").contains("未接线"),
		"TFB 02 目录备注标注四面方面军、泥泞终局与未接线项")
	expect.call(WorksCatalog.scenario("07-fighting-retreat").get("note", "").contains("受限")
		and WorksCatalog.scenario("07-fighting-retreat").get("note", "").contains("图外")
		and WorksCatalog.scenario("07-fighting-retreat").get("note", "").contains("半档"),
		"TFB 07 目录备注标注受限单位、图外双盒与半档终局")

	var dnepr := WorksCatalog.scenario("01-dnepr-battles")
	expect.call(str(dnepr.get("dataPack", "")).begins_with("res://")
		and FileAccess.file_exists(str(dnepr.get("dataPack", ""))), "01 数据包按 res:// 解析且存在")
	expect.call(str(dnepr.get("save", "")).begins_with("user://"), "01 存档名在 user:// 下")

	var request := OpeningRequest.make(dnepr, "solo", "soviet", 12345)
	expect.call(OpeningRequest.validate(request).ok, "完整开局请求通过目录校验")
	var bad_mode := request.duplicate(true)
	bad_mode.modeId = "pvp"
	expect.call(not OpeningRequest.validate(bad_mode).ok, "目录未开放的模式被拒绝")
	var bad_work := request.duplicate(true)
	bad_work.workId = "smolensk"
	expect.call(not OpeningRequest.validate(bad_work).ok, "作品与剧本不匹配被拒绝")

	var state := AppState.new()
	OpeningRequest.apply(state, request)
	expect.call(str(state.opening.get("scenarioId", "")) == "01-dnepr-battles"
		and str(state.work_id) == "third-winter", "开局请求写入 AppState")
	var restored := OpeningRequest.from_app_state(state)
	expect.call(int(restored.get("seed", 0)) == 12345 and str(restored.get("modeId", "")) == "solo",
		"AppState 读回同一份开局请求")
	state.free()
