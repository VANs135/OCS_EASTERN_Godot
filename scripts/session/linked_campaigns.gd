extends RefCounted

## 联动装配入口。只在会话层注册成员作品服务，联动专规与独立作品彼此解耦。
const Result := preload("res://scripts/core/result.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Map := preload("res://works/linked-campaigns/data/board.gd")
const OpeningRules := preload("res://works/linked-campaigns/rules/opening_rules.gd")
const TfbLink := preload("res://works/linked-campaigns/rules/tfb_third_winter.gd")
const CrimeaLink := preload("res://works/linked-campaigns/rules/third_winter_crimea.gd")
const TfbOperations := preload("res://works/tfb/rules/operations.gd")
const TfbOpening := preload("res://works/tfb/runtime/opening.gd")
const TfbWeather := preload("res://works/tfb/rules/weather.gd")
const TtwWeather := preload("res://works/third-winter/rules/campaign_weather.gd")
const CrimeaCommand := preload("res://works/crimea/rules/command.gd")
const CrimeaWeather := preload("res://works/crimea/rules/weather.gd")
const CrimeaOpening := preload("res://works/linked-campaigns/data/crimea_opening.gd")
const MergedOpening := preload("res://works/linked-campaigns/data/merged_opening.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedSave := preload("res://works/linked-campaigns/runtime/merged_save.gd")
const Rng := preload("res://scripts/core/rng.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const TfbLogistics := preload("res://works/tfb/rules/logistics.gd")
const TtwVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const TtwTerrain := preload("res://works/third-winter/rules/terrain_cost.gd")
const TtwCombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")
const OPENINGS := "res://works/linked-campaigns/data/openings.json"
const SAVE_DIR := "user://saves/linked-campaigns"
const SAVE_SUFFIX := ".sav"
const SAVE_SLOT_MAX := 64
const SERIES_VERSION := "4.3"
const PACKS := {
	"tfb-ttw": {"groups": ["tfb", "third-winter"], "rule": "TFB §4.1"},
	"ttw-crimea": {"groups": ["third-winter", "crimea"], "rule": "Crimea v1.1 §4.1"},
}


static func compile(id: String, scenario_overlay: Dictionary = {}, tables: Dictionary = {}) -> Dictionary:
	if not PACKS.has(id):
		return Result.failure("link:profile", "未知联动规则包 %s" % id)
	var pack: Dictionary = PACKS[id]
	var veto: Callable = TfbLink.transfer_refusal if id == "tfb-ttw" else CrimeaLink.transfer_refusal
	var overlay := {"layer": "work", "id": id, "rulePrefix": pack.rule, "codePrefix": "link:",
		"provides": {"link.mapGroups": pack.groups.duplicate(), "link.mapId": id},
		"judges": {
			"linkTransfer": {"rule": pack.rule, "veto": veto},
			"airMission": {"rule": pack.rule + "、§§2.2、3.2", "veto": air_refusal.bind(id)},
		}}
	var layers := [overlay]
	if not scenario_overlay.is_empty():
		layers.append(scenario_overlay)
	return Compiled.compile(SERIES_VERSION, layers, tables, ["link.mapGroups", "link.mapId"])


## 调用方传手牌/回合日志的临时骰流 roll(reason, group)，成功后提交天气记录。
static func weather(id: String, date: String, turn: int, previous: Dictionary, roll: Callable,
		first_weather: Dictionary = {}, options: Dictionary = {}) -> Dictionary:
	if not PACKS.has(id) or turn < 1 or (turn != 1 and not first_weather.is_empty()):
		return Result.failure("link:weather-context", "联动首回合才可使用剧本天气")
	var parsed := CrimeaWeather.parse_turn_date(date)
	if not parsed.ok:
		return parsed
	var phases := {}
	var histories := {}
	var effects := {}
	for group: String in PACKS[id].groups:
		var prescribed: Dictionary = first_weather.get(group, {})
		if turn == 1 and prescribed.is_empty():
			return Result.failure("link:opening-weather", "首回合须为 %s 提供剧本天气" % group)
		var group_roll := roll.bind(group)
		match group:
			"tfb":
				var result := TfbWeather.resolve(parsed.value, previous.get(group, TfbWeather.initial_history()),
					group_roll, prescribed, options.get("tfbAprilEnds", true))
				if not result.ok:
					return result
				histories[group] = result.value.state
				phases[group] = result.value.weather
				effects[group] = {"endGame": result.value.endGame, "simulcast": result.value.simulcast,
					"iceBegan": result.value.iceBegan}
			"third-winter":
				var result := TtwWeather.resolve(parsed.value, previous.get(group, TtwWeather.initial_history()),
					group_roll, prescribed, TtwWeather.THAW_TIMING)
				if not result.ok:
					return Result.failure("link:ttw-weather", str(result.get("reason", "天气错误")))
				histories[group] = result.state
				phases[group] = result.weather
				effects[group] = {"endGame": result.endGame, "removeFerries": result.removeFerries}
			"crimea":
				var ground_die := 0
				var flight_die := 0
				if prescribed.is_empty():
					ground_die = int(group_roll.call("ground-weather"))
					flight_die = int(group_roll.call("flight-weather"))
				var result := CrimeaWeather.weather_for_turn(date, prescribed, ground_die, flight_die)
				if not result.ok:
					return result
				var ice := CrimeaWeather.advance_ice(previous.get(group, CrimeaWeather.initial_ice()), turn, result.value)
				if not ice.ok:
					return ice
				histories[group] = ice.value
				phases[group] = result.value.merged({"ice": ice.value.frozen})
	return Result.success({"byGroup": phases, "history": histories, "effects": effects})


static func air_refusal(facts: Dictionary, id: String) -> Variant:
	var groups: Array = PACKS[id].groups
	var launch_group: Variant = facts.get("baseGroup")
	var target_group: Variant = facts.get("missionGroup")
	var origin_group: Variant = facts.get("originGroup", launch_group)
	var kind := str(facts.get("kind", "")).replace("_", "-")
	if kind == "refit":
		return null
	if launch_group not in groups or target_group not in groups or origin_group not in groups:
		return {"code": "link:air-region", "message": "空军任务的飞机归属、基地和任务格须属于联动地图组"}
	var weather_by_group: Dictionary = facts.get("weatherByGroup", {})
	for group: String in [launch_group, target_group]:
		var flight: Variant = weather_by_group.get(group, {}).get("flight")
		if flight not in ["normal", "limited", "none"]:
			return {"code": "link:air-weather", "message": "空军基地与任务格均须有已解析飞行天气"}
		var details := facts.merged({"airWeather": flight}, true)
		var outcome: Variant = CrimeaWeather.air_mission_refusal(details) if group == "crimea" \
			else TfbWeather.flight_refusal(details)
		if outcome != null:
			return {"code": "link:air-weather", "message": "%s：%s" % [group, outcome.message]}
	# 飞机转场后仍用本作资格。克里米亚与第三冬的联动属于 1943–44 年规则。
	var member_refusal: Variant = null
	match origin_group:
		"tfb":
			member_refusal = TfbOperations.mission_refusal(facts, true)
		"crimea":
			member_refusal = CrimeaCommand.mission_refusal(facts.merged({"era": "1943-44"}, true))
	if member_refusal != null:
		return {"code": "link:" + str(member_refusal.code).replace(":", "-"),
			"message": member_refusal.message}
	if facts.get("side") == "axis":
		if id == "tfb-ttw" and not TfbLink.air_command_in_range(facts):
			return {"code": "link:air-command", "message": "任务格须在适用的 Luftflotte HQ 60 格内"}
		if id == "ttw-crimea" and not CrimeaLink.air_command_in_range(facts):
			return {"code": "link:air-command", "message": "任务格须在所属地图的 Luftflotte HQ 60 格内"}
	return null


static func tfb_edge_supply(board: Dictionary, side: String, printed_hex: String, edge_name: String,
		marker_column: int) -> bool:
	return TfbLink.edge_supply(board, side, printed_hex, edge_name, marker_column, TfbLogistics.edge_supply)


static func crimea_victory(third_winter_vp: int, soviet_controlled_sevastopol_hexes: int) -> Dictionary:
	var scored := CrimeaLink.victory(third_winter_vp, soviet_controlled_sevastopol_hexes)
	scored["result"] = TtwVictory.result_for(scored.vp)
	return scored


static func prepare(map_id: String, opening_id: String, seed: int) -> Dictionary:
	var manifest := JsonFile.read(OPENINGS)
	if not manifest.ok:
		return manifest
	for opening: Dictionary in manifest.value.document.get(map_id, []):
		if opening.id != opening_id:
			continue
		var rules := compile(map_id, OpeningRules.overlay(opening))
		if not rules.ok:
			return rules
		var board := Map.load_map(map_id)
		if not board.ok:
			return board
		var state := {"mapId": map_id, "opening": opening, "compiled": rules.value, "board": board.value,
			"rng": Rng.create_rng_state(seed), "turn": 0, "history": {}, "weatherByGroup": {}}
		var data_pack := str(opening.get("dataPack", ""))
		if data_pack == "crimea-january":
			var setup := CrimeaOpening.load_january(board.value, opening.start)
			if not setup.ok:
				return setup
			if opening.has("ttwScenarioId"):
				var scoring := TtwVictory.scoring({"scenarioId": str(opening.ttwScenarioId)})
				if scoring.is_empty():
					return Result.failure("link:scoring", "找不到第三冬战役计分配置：%s" % str(opening.ttwScenarioId))
				setup.value["ttwScoring"] = scoring.duplicate(true)
			state["openingData"] = setup.value
			state.history["crimea"] = CrimeaWeather.initial_ice(opening.get("crimeaStartsFrozen", false))
		elif not data_pack.is_empty():
			var setup := MergedOpening.load_snapshot(board.value, opening.start,
				"res://works/linked-campaigns/data/openings/%s.json" % data_pack)
			if not setup.ok:
				return setup
			if opening.has("ttwScenarioId"):
				var scoring := TtwVictory.scoring({"scenarioId": str(opening.ttwScenarioId)})
				if scoring.is_empty():
					return Result.failure("link:scoring", "找不到第三冬战役计分配置：%s" % str(opening.ttwScenarioId))
				setup.value["ttwScoring"] = scoring.duplicate(true)
			if map_id == "tfb-ttw":
				var tfb_scoring := tfb_scoring_data()
				if tfb_scoring.is_empty():
					return Result.failure("link:scoring", "找不到 TFB 5.0 城市表（works/tfb/data/rules.json）")
				setup.value["tfbScoring"] = tfb_scoring
			var tec := merged_tec_data()
			if tec.is_empty():
				return Result.failure("link:tec", "找不到合并盘面取费要的三作地形表")
			setup.value["mergedTec"] = tec
			var combat_terrain := merged_combat_terrain_data()
			if combat_terrain.is_empty():
				return Result.failure("link:combat-terrain", "找不到合并盘面地面战斗要的三作战斗地形表")
			setup.value["mergedCombatTerrain"] = combat_terrain
			var colors := merged_unit_colors()
			if colors.is_empty():
				return Result.failure("link:unit-colors", "找不到合并盘面单位印面机动色要的各作算子母库")
			setup.value["mergedUnitColors"] = colors
			state["openingData"] = setup.value
			if map_id == "ttw-crimea":
				state.history["crimea"] = CrimeaWeather.initial_ice(opening.get("crimeaStartsFrozen", false))
		if map_id == "tfb-ttw" and opening.has("scenarioId"):
			var setup := TfbOpening.create(opening.scenarioId, seed, state.board)
			if not setup.ok:
				return setup
			state["openingData"] = {"record": setup.value.record,
				"reinforcements": setup.value.data.reinforcements, "objectives": setup.value.data.objectives}
			state.rng = setup.value.record.state.rng
		if map_id == "tfb-ttw" and opening.has("tfbStartsFrozen"):
			state.history["tfb"] = TfbWeather.initial_history(bool(opening.get("tfbStartsFrozen", false)))
		if opening.has("firstWeather"):
			return next_weather(state, opening.start, opening.firstWeather)
		return Result.success(state)
	return Result.failure("link:opening-id", "找不到该联动日期的设置索引")


## 正式合并初设的开局入口：prepare 后按 L3 合并回合机装配可推进状态。
static func open_merged(map_id: String, opening_id: String, seed: int) -> Dictionary:
	var prepared := prepare(map_id, opening_id, seed)
	if not prepared.ok:
		return prepared
	var built := MergedCampaign.build(prepared.value)
	if built.ok and built.value is Dictionary:
		_stamp_opening_overstack(built.value)
	return built


## §4.8a：开局时按**归一视图**记一份各侧超堆叠基线（`{side: {hex: re}}`），供
## `MergedCampaign.overstack_gate` 区分「初设固有」与「本阶段新造成/加剧」。基线口径必须与闸门
## 判据同源（合并盘面有印值缺 RE 的件、归一后 RE 变大的件），所以在这里算而不在
## `MergedCampaign.build` 里——后者不能 preload `merged_movement.gd`（会成环）。
static func _stamp_opening_overstack(game: Dictionary) -> void:
	# 两个 side 共用一份视图：`state_view` 一次约 30–35 ms（`ttw-crimea` 实测），
	# 开局装配各建一次等于白花一倍。
	var view := MergedMovement.state_view(game, "soviet")
	var out := {}
	for side: String in ["soviet", "axis"]:
		var rows := {}
		for raw: Variant in MergedMovement.overstacked(game, side, view):
			if raw is Dictionary:
				var hex := str((raw as Dictionary).get("hex", ""))
				if hex != "":
					rows[hex] = float((raw as Dictionary).get("re", 0.0))
		out[side] = rows
	game["openingOverstack"] = out


## ---- 合并层存档的落盘/读盘入口（X 会话层）----
## L3 的 `merged_save.gd` 只管「状态 ↔ 字面量」，路径、槽位命名、目录与文件读写放在这里，
## 免得联动层知道 `user://` 布局。载入顺序是刻意的：先用 `MergedSave.peek` 读外层识别字段，
## 再用**同一个 mapId/openingId** 走 `open_merged` 重建 `base`，最后才贴状态
## （存档不含 `board` 与算子定义表，缺了它们任何落点都无从解析）。
static func save_slot(game: Dictionary, slot: String) -> Dictionary:
	var bad: Variant = _slot_error(slot)
	if bad != null:
		return bad
	if str(game.get("mapId", "")) == "" or str(game.get("openingId", "")) == "":
		return Result.failure("link:save-format", "只有合并开局的状态可以落盘（缺 mapId/openingId）")
	var dir := SAVE_DIR
	var made := DirAccess.make_dir_recursive_absolute(dir)
	if made != OK and made != ERR_ALREADY_EXISTS:
		return Result.failure("link:save-io", "无法创建存档目录：%s" % dir)
	var path: String = _slot_path(slot)
	var text := MergedSave.to_text(game)
	var bytes := text.to_utf8_buffer().size()
	var pending := "%s/.%s-%d-%d.tmp" % [dir, slot, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		return Result.failure("link:save-io", "无法写入存档临时文件：%s" % pending)
	file.store_string(text)
	file.flush()
	file.close()
	if FileAccess.get_file_as_bytes(pending).size() != bytes:
		DirAccess.remove_absolute(pending)
		return Result.failure("link:save-io", "存档写入不完整：%s" % pending)
	var renamed := DirAccess.rename_absolute(pending, path)
	if renamed != OK:
		DirAccess.remove_absolute(pending)
		return Result.failure("link:save-io", "无法落盘存档：%s" % path)
	_slot_cache.erase(path)
	var header := MergedSave.peek(text)
	return Result.success({"path": path, "bytes": bytes, "header": header.value if header.ok else {}})


## 读档：`seed` 用于按开局重建 `base` 的随机源，须与存档侧同一开局设置一致才有意义
## （首回合天气与到达掷骰都在状态里，本参数只影响重建过程的初始随机源）。
static func load_slot(slot: String, seed: int = 1) -> Dictionary:
	var bad: Variant = _slot_error(slot)
	if bad != null:
		return bad
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		return Result.failure("link:save-missing", "没有该存档：%s" % slot)
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return Result.failure("link:save-format", "存档内容为空：%s" % slot)
	var head := MergedSave.peek(text)
	if not head.ok:
		return head
	var header: Dictionary = head.value
	var base := open_merged(str(header.mapId), str(header.openingId), seed)
	if not base.ok:
		return base
	return MergedSave.from_text(text, base.value)


## 存档列表：只读外层识别字段与前缀；字面量损坏的档也列出来并带错误码，
## 让界面能提示「这一格读不了」而不是让它从列表里凭空消失。
## 菜单每次渲染读档页都会调本函数，而单份合并存档 3.4–5.3 MB（整份 str_to_var 实测 ~0.22 s/份），
## 故按「路径 + 修改时间 + 字节数」缓存外层结果（`save_slot`/`delete_slot` 落盘即失效）：
## 返回的每项都是缓存副本，调用方加字段不会污染缓存。
static var _slot_cache: Dictionary = {}

static func list_slots() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return out
	for name: String in DirAccess.get_files_at(SAVE_DIR):
		if not name.ends_with(SAVE_SUFFIX):
			continue
		var path := "%s/%s" % [SAVE_DIR, name]
		var mtime := FileAccess.get_modified_time(path)
		var file := FileAccess.open(path, FileAccess.READ)
		var bytes := file.get_length() if file != null else 0
		if file != null:
			file.close()
		var cached: Dictionary = _slot_cache.get(path, {})
		if not cached.is_empty() and int(cached.get("mtime", -1)) == mtime \
				and int(cached.get("bytes", -1)) == bytes:
			out.append((cached.get("entry", {}) as Dictionary).duplicate(true))
			continue
		var entry := {"slot": name.trim_suffix(SAVE_SUFFIX), "path": path, "bytes": bytes,
			"savedAt": mtime}
		var head := MergedSave.peek(FileAccess.get_file_as_string(path))
		if head.ok:
			entry.merge(head.value, true)
		else:
			entry["errorCode"] = str(head.get("errorCode", ""))
			entry["errorMessage"] = str(head.get("errorMessage", ""))
		_slot_cache[path] = {"mtime": mtime, "bytes": bytes, "entry": entry.duplicate(true)}
		out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.slot) < str(b.slot))
	return out


static func delete_slot(slot: String) -> Dictionary:
	var bad: Variant = _slot_error(slot)
	if bad != null:
		return bad
	var path: String = _slot_path(slot)
	if not FileAccess.file_exists(path):
		return Result.failure("link:save-missing", "没有该存档：%s" % slot)
	var err := DirAccess.remove_absolute(path)
	if err != OK:
		return Result.failure("link:save-io", "无法删除存档：%s" % path)
	_slot_cache.erase(path)
	return Result.success({"slot": slot})


static func _slot_path(slot: String) -> String:
	return "%s/%s%s" % [SAVE_DIR, slot, SAVE_SUFFIX]


## 槽位名即文件名前缀，只认 `a-z 0-9 _ -` 与 1–64 长，避免把路径分隔符或大小写别名带进 `user://`。
static func _slot_error(slot: String) -> Variant:
	if slot.is_empty() or slot.length() > SAVE_SLOT_MAX:
		return Result.failure("link:save-slot", "存档名须为 1–%d 个字符" % SAVE_SLOT_MAX)
	for i in slot.length():
		var c := slot.unicode_at(i)
		var allowed := (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 95 or c == 45
		if not allowed:
			return Result.failure("link:save-slot", "存档名只允许小写字母、数字、下划线与连字符：%s" % slot)
	return null


## TFB §5.0 的 11 城表由会话层转交给联动层：作品之间不直接 preload（check-scenarios R8），
## 联动层只消费注入的 `tfbScoring`（与 `ttwScoring` 同一转交口径）。
static func tfb_scoring_data() -> Dictionary:
	var loaded := JsonFile.read("res://works/tfb/data/rules.json")
	if not loaded.ok:
		return {}
	var data: Variant = loaded.value.document
	if not data is Dictionary or not (data as Dictionary).get("cities") is Array:
		return {}
	return {"cities": ((data as Dictionary).cities as Array).duplicate(true),
		"source": "TFB 规则书 §5.0 Campaign Game Victory Conditions（works/tfb/data/rules.json）"}


## 合并盘面取费要的三作地形表：TFB 的印刷 `rows`（字典）、克里米亚的印刷 `rows`（数组）、
## 第三冬的 `TEC` 常量。三份表都留在各自作品目录里由本层（X）读取转交——联动层不得
## preload 别的作品（`tools/check-scenarios.ps1` R8），L3 只把方言归一成通规形状再算。
static func merged_tec_data() -> Dictionary:
	var tfb := JsonFile.read("res://works/tfb/data/movement-tec.json")
	if not tfb.ok:
		return {}
	var tfb_doc: Variant = tfb.value.document
	if not tfb_doc is Dictionary or not (tfb_doc as Dictionary).get("rows") is Dictionary:
		return {}
	var crimea := JsonFile.read("res://works/crimea/data/map/tec_crimea.json")
	if not crimea.ok:
		return {}
	var crimea_doc: Variant = crimea.value.document
	if not crimea_doc is Dictionary or not (crimea_doc as Dictionary).get("rows") is Array:
		return {}
	return {
		"tfb": ((tfb_doc as Dictionary).rows as Dictionary).duplicate(true),
		"crimea": ((crimea_doc as Dictionary).rows as Array).duplicate(true),
		"third-winter": TtwTerrain.TEC.duplicate(true),
		"source": "TFB TEC（works/tfb/data/movement-tec.json）· 克里米亚 TEC（works/crimea/data/map/tec_crimea.json）· 第三冬 TEC（works/third-winter/rules/terrain_cost.gd）",
	}


## 合并盘面**地面战斗地形表**：第三冬的 `TERRAIN_COMBAT` 常量、克里米亚 TEC 的印面 `combat` 列
## 与 `note` 里的 CRT 地形线。TFB 的印面战斗列仓库内没有（`data/movement-tec.json` 只印移动列），
## 这里如实给空表，由 L3 记 `unverifiedWorks` 并借同名列的另两作值——不现编一张 TFB 表。
## 转交口径同 `merged_tec_data`：作品之间不得 preload（check-scenarios R8），本层（X）读。
static func merged_combat_terrain_data() -> Dictionary:
	var crimea := JsonFile.read("res://works/crimea/data/map/tec_crimea.json")
	if not crimea.ok:
		return {}
	var crimea_doc: Variant = crimea.value.document
	if not crimea_doc is Dictionary or not (crimea_doc as Dictionary).get("rows") is Array:
		return {}
	return {
		"third-winter": TtwCombatTerrain.TERRAIN_COMBAT.duplicate(true),
		"crimea": ((crimea_doc as Dictionary).rows as Array).duplicate(true),
		"#source": "第三冬战斗地形表（works/third-winter/rules/combat_terrain.gd::TERRAIN_COMBAT，Axis Player Booklet TEC 战斗列）· 克里米亚 TEC 印面 combat 列与 note 的 CRT 线（works/crimea/data/map/tec_crimea.json）· TFB 印面战斗列未录入（data/movement-tec.json 只印移动列）",
	}


## 合并盘面单位印面的 MA 底色（`ma_color`）：合并快照生成时只留了 A/AR/MA 字符串，底色被丢掉，
## 而通规 `scripts/data/counter_movement.gd` 正是按底色折算机动类型（白/黑/红/黄 → 徒步/轮式/履带/履带）。
## 因此由本层（X）按各作自己的算子母库补一张 `统计 id → {front, back}` 的色表：
##   TFB `data/counters.json`（按印面名索引，内层 `definition.id` 才是定义 id，与快照 `stats.id` 同一套）；
##   克里米亚 `data/source/units.json::pieces`（`pieces[].id` 即定义 id，色在 `profile.front/back`）。
## 第三冬是平字段方言（`stats` 自带 `mobility`），不进这张表。取不到的件不补色，
## 联动层据此按「印面缺机动类型」显式拒绝，而不是猜一个类型。
static func merged_unit_colors() -> Dictionary:
	var out := {}
	var tfb := JsonFile.read("res://works/tfb/data/counters.json")
	if tfb.ok and tfb.value.document is Dictionary:
		var defs: Variant = (tfb.value.document as Dictionary).get("definitions", {})
		if defs is Dictionary:
			for raw_name: Variant in (defs as Dictionary).keys():
				var entry: Variant = (defs as Dictionary)[raw_name]
				if not entry is Dictionary or not (entry as Dictionary).get("definition") is Dictionary:
					continue
				var definition: Dictionary = (entry as Dictionary).definition
				_add_unit_colors(out, str(definition.get("id", "")), definition)
	var crimea := JsonFile.read("res://works/crimea/data/source/units.json")
	if crimea.ok and crimea.value.document is Dictionary:
		var pieces: Variant = (crimea.value.document as Dictionary).get("pieces", [])
		if pieces is Array:
			for raw: Variant in (pieces as Array):
				if not raw is Dictionary or not (raw as Dictionary).get("profile") is Dictionary:
					continue
				_add_unit_colors(out, str((raw as Dictionary).get("id", "")),
					(raw as Dictionary).profile)
	return out


static func _add_unit_colors(out: Dictionary, id: String, profile: Dictionary) -> void:
	if id == "" or out.has(id):
		return
	var front: Variant = profile.get("front", {})
	var back: Variant = profile.get("back", {})
	var front_color := str((front as Dictionary).get("ma_color", "")) if front is Dictionary else ""
	var back_color := str((back as Dictionary).get("ma_color", "")) if back is Dictionary else ""
	out[id] = {"front": front_color, "back": back_color}


static func next_weather(state: Dictionary, date: String, prescribed: Dictionary = {}) -> Dictionary:
	var turn := int(state.turn) + 1
	if turn == 1 and (date != state.opening.start or prescribed.is_empty()):
		return Result.failure("link:opening-weather", "首回合须提供设置日期和明确的剧本天气")
	if turn > 1 and date <= str(state.get("date", "")):
		return Result.failure("link:weather-order", "天气日期须晚于上一回合")
	var cursor := {"rng": state.rng, "rolls": []}
	var roll := func(reason: String, group: String) -> int:
		var draw := Rng.roll_1d6(cursor.rng)
		if not draw.ok:
			return 0
		cursor.rng = draw.value.rng
		cursor.rolls.append({"reason": reason, "group": group, "die": draw.value.value.faces[0]})
		return int(draw.value.value.faces[0])
	var result := weather(state.mapId, date, turn, state.history, roll, prescribed)
	if not result.ok:
		return result
	return Result.success(state.merged({"weatherByGroup": result.value.byGroup, "history": result.value.history,
		"weatherEffects": result.value.effects, "date": date, "turn": turn, "rng": cursor.rng,
		"weatherRolls": cursor.rolls}, true))
