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
const Rng := preload("res://scripts/core/rng.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")
const TfbLogistics := preload("res://works/tfb/rules/logistics.gd")
const TtwVictory := preload("res://works/third-winter/rules/campaign_victory.gd")
const OPENINGS := "res://works/linked-campaigns/data/openings.json"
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
	return MergedCampaign.build(prepared.value)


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
