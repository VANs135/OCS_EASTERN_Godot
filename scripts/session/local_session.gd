extends RefCounted

## Native 08 session for the printed opening. Mirrors desktop/local/controller.mjs for the setup
## phase: seat-gated submission, selection, the protocol-v1 requests the map sends, and projection.
## Later phases keep the TypeScript engine as the oracle until their mechanisms are migrated.

const SESSION_PATH := "res://scripts/session/local_session.gd"
const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const HexLayout := preload("res://scripts/view/hex_layout.gd")
const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const ScorpionMatch := preload("res://works/third-winter/scenarios/08-korsun-pocket/scorpion_match.gd")
const ScorpionOpening := preload("res://works/third-winter/scenarios/08-korsun-pocket/opening.gd")
const DnieperView := preload("res://scripts/view/dnieper_view.gd")
const SeriesL2Projection := preload("res://works/third-winter/view/series_projection.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const KirovogradView := preload("res://scripts/view/kirovograd_view.gd")
const KirovogradOpening := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/opening.gd")
const KirovogradMatch := preload("res://works/third-winter/scenarios/09-kirovograd-armor-defense/kirovograd_match.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const FrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const CampaignAirPlacement := preload("res://works/third-winter/rules/campaign_air_placement.gd")
const CampaignSetupChoice := preload("res://works/third-winter/rules/campaign_setup_choice.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const Result := preload("res://scripts/core/result.gd")
const NativeStore := preload("res://scripts/session/native_store.gd")
const SeriesRules := preload("res://scripts/rules/series/ruleset.gd")
const ThirdWinterRules := preload("res://works/third-winter/rules/work_rules.gd")

const DNEPER := "01-dnepr-battles"
const GOTTERDAMMERUNG := "02-gotterdammerung"
const RED_THUNDER := "03-red-thunder"
const FIRE_BRIGADE := "04-mansteins-fire-brigade"
const II_SS := "05-ii-ss-pz-corps-strike"
const RUMANIAN := "06-rumanian-finish"
const HUBE := "07-hubes-pocket"
const KIROVOGRAD := "09-kirovograd-armor-defense"

const POINT_ACTIONS := ["base-aircraft", "place-setup-alert", "place-arrival", "place-supply", "place-alert"]

var _data: Dictionary
var _record: Dictionary
var _selection: Dictionary = {}
var _shown: Dictionary = {}
var _menu: Array = []
var _hex_ids: Dictionary = {}
var _command_count: int = 0
var _front_boundary: Dictionary = {}
var _undo: Array = []


static func open(data: Dictionary, seed: float) -> Dictionary:
	var special := ScorpionData.attach_special_rules(data)
	if not special.ok:
		return special
	var assembly := _assemble_series(data)
	if not assembly.ok:
		return assembly
	var opening: Dictionary
	if _is_dnieper(data) or _is_gotterdammerung(data) or _is_red_thunder(data) \
			or _is_fire_brigade(data) or _is_ii_ss(data) or _is_rumanian(data) or _is_hube(data):
		opening = Campaign.create_record(data.opening, seed, data)
	elif _is_kirovograd(data):
		opening = KirovogradOpening.create_record(data.opening, seed, data)
	else:
		opening = ScorpionOpening.create_record(data.opening, seed)
	if not opening.ok:
		return opening
	var session: RefCounted = load(SESSION_PATH).new(assembly.value)
	session._record = opening.value
	session._shown = session.project(str((opening.value.state.get("opening", {}) as Dictionary).get("seat", "soviet")) if (_is_dnieper(data) or _is_gotterdammerung(data) \
		or _is_red_thunder(data) or _is_fire_brigade(data) or _is_ii_ss(data) or _is_rumanian(data) \
		or _is_hube(data)) \
		else (KirovogradView.decision_side(opening.value.state) if _is_kirovograd(data) else "axis"))
	return Result.success(session)


## 注意：这里是浅复制，`opening`/`view`/`campaign` 与调用方共用同一批字典；
## `ScorpionData.attach_shared_libraries` 补的定义与初设会落到调用方那份上，
## 后面 `create_record(data.opening, …)` 才能看到 RVGK 盒内定义。改动此约定要同时改 create_record 的入参。
static func _assemble_series(data: Dictionary) -> Dictionary:
	var rules := SeriesRules.resolve(data.get("rulesVersion", SeriesRules.VERSION),
		data.get("seriesOptions", {}), data.get("requiredSeriesRules", []))
	if not rules.ok:
		return Result.failure(rules.errorCode, "%s／%s · %s" % [
			str(data.get("workId", "third-winter")), str(data.get("scenarioId", "")), rules.errorMessage])
	var assembled := data.duplicate()
	assembled[SeriesRules.DATA_KEY] = rules.value
	if assembled.get("workId", "third-winter") == "third-winter":
		var work_rules := ThirdWinterRules.assemble()
		if not work_rules.ok:
			return work_rules
		assembled[ThirdWinterRules.DATA_KEY] = work_rules.value
		# 实盘直接读包 JSON，不走 ScorpionData.read_for：共享库（RVGK 盒内定义、运输、空军集团军标记、
		# 专规边界、简易跑道）在这里补装，保证实盘与测试看到同一份数据。
		var libraries := ScorpionData.attach_shared_libraries(assembled)
		if not libraries.ok:
			return libraries
	return Result.success(assembled)


static func _is_dnieper(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == DNEPER


static func _is_kirovograd(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == KIROVOGRAD


static func _is_gotterdammerung(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == GOTTERDAMMERUNG


static func _is_red_thunder(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == RED_THUNDER


static func _is_fire_brigade(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == FIRE_BRIGADE


static func _is_ii_ss(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == II_SS


static func _is_rumanian(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == RUMANIAN


static func _is_hube(data: Dictionary) -> bool:
	return str(data.get("scenarioId", "")) == HUBE


func _is_dnieper_session() -> bool:
	return _is_dnieper(_data)


func _is_kirovograd_session() -> bool:
	return _is_kirovograd(_data)


func _uses_kirovograd_campaign_controls() -> bool:
	return _is_kirovograd_session() and KirovogradView.uses_campaign_controls(_record.state)


## 战役剧本（01–07 与 09 的战役化初设）共用初设自由项与初设飞机的点击链路，
## 不按剧本号分叉：谁的初设面板有 chip，点击就落给同一条链路。
func _uses_campaign_setup_controls() -> bool:
	return _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
		or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() \
		or _is_hube_session() or _uses_kirovograd_campaign_controls()


## 战役初设（01–07）看 cursor.phase，09 的脚本化初设看 state.kind。
func _in_setup() -> bool:
	if str(_record.state.get("kind", "")) == "setup":
		return true
	return str((_record.state.get("cursor", {}) as Dictionary).get("phase", "")) == "setup"


func _is_gotterdammerung_session() -> bool:
	return _is_gotterdammerung(_data)


func _is_red_thunder_session() -> bool:
	return _is_red_thunder(_data)


func _is_fire_brigade_session() -> bool:
	return _is_fire_brigade(_data)


func _is_ii_ss_session() -> bool:
	return _is_ii_ss(_data)


func _is_rumanian_session() -> bool:
	return _is_rumanian(_data)


func _is_hube_session() -> bool:
	return _is_hube(_data)


func _init(data: Dictionary) -> void:
	_data = data
	for hex: String in data.get("hexIds", []):
		_hex_ids[hex] = true


## 续档：校验通过的权威记录直接入会话，不重掷开局骰。
static func resume(data: Dictionary, record: Dictionary, saved: Dictionary = {}) -> Dictionary:
	var special := ScorpionData.attach_special_rules(data)
	if not special.ok:
		return special
	var assembly := _assemble_series(data)
	if not assembly.ok:
		return assembly
	if not saved.is_empty():
		var expected := SeriesRules.selection(assembly.value[SeriesRules.DATA_KEY])
		if saved.get("seriesRules", NativeStore.LEGACY_SERIES_RULES) != expected:
			return Result.failure("save_series_rules", "存档的 OCS 通规版本、实现版本或选项与当前对局不同。原存档已保留。")
	var session: RefCounted = load(SESSION_PATH).new(assembly.value)
	session._record = record.duplicate(true)
	for receipt: Dictionary in record.get("receipts", []):
		var id := str(receipt.get("id", ""))
		if id.begins_with("native:"):
			session._command_count = maxi(session._command_count, int(id.trim_prefix("native:")))
	session._shown = session.project(session._actor())
	return Result.success(session)


func save_to(path: String, fingerprint: String) -> Dictionary:
	return NativeStore.save(path, _record, fingerprint, SeriesRules.selection(_data[SeriesRules.DATA_KEY]))


func revision() -> int:
	return _record.revision


func state() -> Dictionary:
	return _record.state


## The command log itself, for tests that replay oracle receipts into the same match.
func record() -> Dictionary:
	return _record


func view() -> Dictionary:
	return _shown


## Protocol-v1 request handling. Unknown or out-of-window requests fail without touching the board.
func dispatch(request: Dictionary) -> Dictionary:
	var kind: String = str(request.get("kind", ""))
	if kind == "ready":
		kind = "view"
	if kind == "view":
		return Result.success(_shown)
	if kind == "describe-series-rules":
		return SeriesRules.describe(_data[SeriesRules.DATA_KEY], str(request.get("point", "")))
	# The map omits the revision on counter picks; a supplied revision must still be current.
	if request.has("revision") and int(request.revision) != _record.revision:
		return Result.failure("stale_revision", "局面已更新，请重新选择")
	match kind:
		"select-unit":
			# 侧栏选算子视为退出拉线态，避免下一次点格仍被当成边界端点。
			_front_boundary = {}
			var target_id := str(request.get("unitId", ""))
			var picked := _pick_unit(target_id)
			if not picked.ok:
				# 盒内算子（死人堆 / 地图外空军）不在 roster 上，但仍是同一枚，点它就选中它。
				var boxed := _select_box_piece(target_id)
				if not boxed.ok:
					return picked
		"link":
			# 辅助卡或盒轨上点了一枚标记：选中态回到盘面，同一 link 在卡与盒里一起高亮。
			var chosen_link := str(request.get("link", ""))
			_selection = {} if chosen_link == "" else {"link": chosen_link}
			_shown = _render()
			return Result.success(_shown)
		"setup-air-pick":
			if not _in_setup():
				return Result.failure("setup_air_pick_phase", "初设已经结束")
			var piece_id := str(request.get("pieceId", ""))
			_selection = {} if piece_id == "" else {"setupAir": piece_id}
			_menu = []
			_shown = _render()
			return Result.success(_shown)
		"setup-choice-pick":
			if not _in_setup():
				return Result.failure("setup_choice_pick_phase", "初设已经结束")
			var choice_id := str(request.get("choiceId", ""))
			_selection = {} if choice_id == "" else {"setupChoice": choice_id}
			_menu = []
			_shown = _render()
			return Result.success(_shown)
		"command-actions":
			var batch_value: Variant = request.get("actions", [])
			if not batch_value is Array or (batch_value as Array).is_empty():
				return Result.failure("invalid_command_actions", "无法识别此操作")
			return _run(batch_value)
		"setup-air-place":
			if not _in_setup():
				return Result.failure("setup_air_place_phase", "初设已经结束")
			var place_id := str(request.get("pieceId", ""))
			var base_value: Variant = request.get("base", {})
			if place_id == "" or not base_value is Dictionary:
				return Result.failure("invalid_setup_air_place", "无法识别此操作")
			return _setup_place_air(place_id, base_value)
		"setup-choice-place":
			if not _in_setup():
				return Result.failure("setup_choice_place_phase", "初设已经结束")
			var chosen_choice := str(request.get("choiceId", ""))
			var chosen_hex := str(request.get("hex", ""))
			if chosen_choice == "" or chosen_hex == "":
				return Result.failure("invalid_setup_choice_place", "无法识别此操作")
			return _setup_place_choice(chosen_choice, chosen_hex)
		"board-left":
			return _board_left(request)
		"board-menu":
			return _board_menu(request)
		"undo":
			return _undo_last()
		"apply":
			if str(request.get("key", "")).begins_with("front-boundary:begin:"):
				return _begin_front_boundary()
			var chosen: Dictionary = {}
			for control: Dictionary in _shown.get("actions", []) + _menu + _shown.get("menu", []):
				if control.get("key") == request.get("key"):
					chosen = control
					break
			if chosen.is_empty():
				return Result.failure("unavailable_action", "这项操作已不可用")
			var chosen_actions: Array = chosen.get("actions", [])
			if chosen_actions.is_empty():
				chosen_actions = _actions_of(chosen)
			return _run(chosen_actions)
		"command":
			var action: Variant = request.get("action")
			if not action is Dictionary or not action.get("type") is String:
				return Result.failure("invalid_command_action", "无法识别此操作")
			return _run([action], str(request.get("seat", "")))
		_:
			return Result.failure("invalid_request", "无法识别此操作")
	_shown = _render()
	return Result.success(_shown)


func project(viewer: String) -> Dictionary:
	var projected: Dictionary
	if _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
			or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session():
		var shown_selection: Dictionary = _selection.duplicate(true)
		if not _front_boundary.is_empty():
			shown_selection["frontDraw"] = _front_boundary.duplicate(true)
		projected = DnieperView.project(_record, shown_selection, _data, viewer)
	elif _is_kirovograd_session():
		projected = KirovogradView.project(_record, _selection, _data, viewer)
	else:
		projected = ScorpionView.project(_record, _selection, _data, viewer)
	if not projected.is_empty():
		projected["canUndo"] = not _undo.is_empty()
	return projected


## 东线共用专规集（L2）投影：第三冬九个剧本统一走作品层投影，按会话视图可用字段自动裁剪。
func l2_profile() -> Dictionary:
	if not _is_third_winter_session():
		return {}
	return SeriesL2Projection.build_profile()


func l2_view() -> Dictionary:
	if not _is_third_winter_session():
		return {}
	return SeriesL2Projection.project(project(_actor()), _record.state, _data)


func _is_third_winter_session() -> bool:
	return str(_data.get("workId", "third-winter")) == "third-winter"


func _undo_last() -> Dictionary:
	if _undo.is_empty():
		return Result.failure("undo_empty", "没有可撤回的操作")
	var snapshot: Dictionary = _undo.pop_back()
	_record = snapshot.get("record", _record)
	_selection = snapshot.get("selection", {})
	_menu = []
	_front_boundary = {}
	_shown = _render()
	return Result.success(_shown)


func _render() -> Dictionary:
	# The desktop projection hides the opponent's off-map air box, so the viewer is the acting side.
	return project(_actor())


func _actor() -> String:
	if _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
			or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session():
		# 反应阶段由非行动方操作（OCS 2.2），其余阶段沿用当前行动方。
		# 9.14c：进格夺取的分配窗口交给原属方，镜头与提交座位都跟着切换。
		var capture_queue: Variant = _record.state.get("capturePending")
		if capture_queue is Array and not (capture_queue as Array).is_empty():
			return str((capture_queue[0] as Dictionary).get("owner", ""))
		# OCS 20.0d：阶段末吸收窗口把席位交给窗口方（先收口方，清完切另一方）。
		var absorb_window: Variant = _record.state.get("breakdownAbsorb")
		if absorb_window is Dictionary and str((absorb_window as Dictionary).get("side", "")) != "":
			return str((absorb_window as Dictionary).get("side", ""))
		var air_pending := CampaignAirOperations.pending_actor(_record.state, _data)
		if air_pending != "":
			return air_pending
		var pending: Variant = _record.state.get("barrage")
		if pending is Dictionary and pending.get("kind") == "front":
			return str(pending.defender)
		var combat: Variant = _record.state.get("combat")
		if combat is Dictionary and combat.get("step") in ["defender-supply", "defender-result"]:
			return str(combat.defender)
		# 2.3：先手骰已掷出、等胜者选先后时，镜头要交给胜者，否则他看不到这个选择。
		var initiative: Variant = _record.state.get("initiativePending")
		if initiative is Dictionary and str((initiative as Dictionary).get("winner", "")) != "":
			return str((initiative as Dictionary).get("winner"))
		var cursor: Dictionary = _record.state.get("cursor", {})
		if str(cursor.get("phase", "")) == "setup":
			var done_value: Variant = _record.state.get("setup", {}).get("done", {})
			var done: Dictionary = done_value if done_value is Dictionary else {}
			var first := str((_record.state.get("opening", {}) as Dictionary).get("seat", "soviet"))
			if not bool(done.get(first, false)):
				return first
			var second := "axis" if first == "soviet" else "soviet"
			if not bool(done.get(second, false)):
				return second
		if cursor.has("phasing"):
			return CampaignMovement.acting_side(cursor)
		return str((_record.state.get("opening", {}) as Dictionary).get("seat", "soviet"))
	if _is_kirovograd_session():
		return KirovogradView.decision_side(_record.state)
	return ScorpionView.decision_side(_record.state)


## 初设飞机落位：同型可连续点格/入盒，落一枚后自动接同型下一枚。
func _setup_place_air(piece_id: String, base: Dictionary) -> Dictionary:
	var actor_side := _actor()
	if CampaignAirPlacement._base_error(_record.state, actor_side, base, _data) != "":
		return Result.success(_shown)
	var pool_entry := {}
	for raw: Variant in CampaignAirPlacement.pool_for(_record.state, actor_side):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
			pool_entry = raw
			break
	var definition := str(pool_entry.get("definition", ""))
	var placed := _run([{"type": CampaignAirPlacement.TYPE, "side": actor_side,
		"pieceId": piece_id, "base": base}])
	if not placed.ok:
		return placed
	var next_id := ""
	for raw: Variant in CampaignAirPlacement.pool_for(_record.state, actor_side):
		if raw is Dictionary and str((raw as Dictionary).get("definition", "")) == definition:
			next_id = str((raw as Dictionary).get("id", ""))
			break
	_selection = {"setupAir": next_id} if next_id != "" else {}
	_shown = _render()
	return Result.success(_shown)


## 初设自由项落位（SP / 运输点 / 工事 / 任意 HQ 单位）：同一项未放完时保持选中，继续点下一格。
func _setup_place_choice(choice_id: String, hex: String) -> Dictionary:
	var actor_side := _actor()
	if CampaignSetupChoice.placement_error(_record.state, actor_side, choice_id, hex, _data) != "":
		return Result.success(_shown)
	var placed := _run([{"type": CampaignSetupChoice.TYPE, "side": actor_side,
		"choiceId": choice_id, "hex": hex}])
	if not placed.ok:
		return placed
	var choice := CampaignSetupChoice._choice(_record.state, choice_id)
	var left := 0 if choice.is_empty() else CampaignSetupChoice.remaining(_record.state, choice)
	_selection = {"setupChoice": choice_id} if left > 0 else {}
	_shown = _render()
	return Result.success(_shown)


## 盒内算子（死人堆 / 地图外空军）不在 roster 上，但仍是同一枚：点它就选中它，卡片与盒轨一起亮。
func _select_box_piece(unit_id: String) -> Dictionary:
	if unit_id == "":
		return Result.failure("invalid_unit", "请选择当前一方的算子")
	for raw: Variant in _shown.get("frame", {}).get("boxItems", []):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == unit_id:
			_selection = {"unitId": unit_id, "link": str((raw as Dictionary).get("link", ""))}
			_shown = _render()
			return Result.success(_shown)
	return Result.failure("invalid_unit", "请选择当前一方的算子")


func _pick_unit(unit_id: String) -> Dictionary:
	var entries: Array = _shown.get("roster", [])
	var unit: Dictionary = {}
	for entry: Dictionary in entries:
		if entry.id == unit_id:
			unit = entry
			break
	if unit.is_empty():
		return Result.failure("invalid_unit", "请选择当前一方的算子")
	var unit_ids: Array = _shown.get("unitIds", []).duplicate()
	if unit_ids.has(unit_id):
		unit_ids.erase(unit_id)
	else:
		# The setup phase has no ground/air grouping: a counter is picked on its own.
		unit_ids = [unit_id]
	var primary: Dictionary = {}
	for entry: Dictionary in entries:
		if unit_ids.size() and entry.id == unit_ids.back():
			primary = entry
			break
	var previous_stack: Variant = _selection.get("stackHex")
	_selection = {"unitIds": unit_ids}
	if not primary.is_empty():
		_selection.unitId = primary.id
		_selection.hex = primary.get("hex")
	if previous_stack != null and previous_stack == unit.get("hex"):
		_selection.stackHex = previous_stack
	return Result.success({})


func _board_left(request: Dictionary) -> Dictionary:
	var hit := _hit_at(request)
	if hit.is_empty():
		return Result.success(_shown)
	if not _front_boundary.is_empty():
		return _front_boundary_click(str(hit.get("hex", "")))
	# 初设自由项（SP / 运输点 / 工事 / 任意 HQ 单位）与初设飞机：01–07 共用一条点击链路。
	if _in_setup() and _uses_campaign_setup_controls():
		var setup_pick := str(_selection.get("setupChoice", ""))
		if setup_pick != "":
			if str(hit.get("hex", "")) == "":
				return Result.success(_shown)
			return _setup_place_choice(setup_pick, str(hit.get("hex", "")))
		var setup_piece := str(_selection.get("setupAir", ""))
		if setup_piece != "":
			if str(hit.get("hex", "")) == "":
				return Result.success(_shown)
			return _setup_place_air(setup_piece, {"kind": "hex", "hex": str(hit.get("hex", ""))})
	if _is_kirovograd_session() and not _uses_kirovograd_campaign_controls():
		var step := KirovogradView.active_step(_record.state)
		var hex := str(hit.get("hex", ""))
		if str(step.get("kind", "")) == "place" and (step.get("destinations", []) as Array).has(hex):
			return _run([{"type": "setup-place", "stepId": str(step.get("id", "")), "hex": hex}])
		var picked_id := str(hit.get("unitId", ""))
		if picked_id != "" and (hit.get("ownIds", []) as Array).has(picked_id):
			var picked := _pick_unit(picked_id)
			if not picked.ok:
				return picked
			_shown = _render()
			return Result.success(_shown)
		# 移动阶段点目标格：沿用已选算子提交单格 ground-move，规则层仍做整条路线校验。
		if str(_record.state.get("kind", "")) == "playing" and hex != "":
			var unit_id := str(_selection.get("unitId", ""))
			var unit: Dictionary = _record.state.get("units", {}).get(unit_id, {})
			if unit_id != "" and str(unit.get("hex", "")) != hex:
				return _run([{"type": "ground-move", "unitId": unit_id, "path": [hex]}])
		_selection = {} if hex.is_empty() else {"hex": hex}
		_shown = _render()
		return Result.success(_shown)
	if _is_dnieper_session() or _uses_kirovograd_campaign_controls():
		if _selection.has("reinforcementOrder"):
			return _place_reinforcement(str(hit.get("hex", "")))
		var unit_id := str(_selection.get("unitId", ""))
		var clicked := str(hit.unitId)
		if not hit.ownIds.has(clicked):
			clicked = str(hit.ownIds[0]) if unit_id == "" and hit.ownIds.size() == 1 else ""
		if clicked != "":
			var picked := _pick_unit(clicked)
			if not picked.ok:
				return picked
			_shown = _render()
			return Result.success(_shown)
		var phase := str(_record.state.cursor.get("phase", ""))
		var can_move := phase in ["movement", "reaction"] \
			or (phase == "exploitation" and str(_record.state.get("lateTurnSegment", "")) == "movement")
		if unit_id != "" and not can_move:
			_shown = _render()
			return Result.success(_shown)
		# 1.2a 盘面铁路选路：已登车的单位点任意图格，先按铁路找线（含图外 `off:` 对），
		# 再由规则层逐段校验；不再退回普通地面移动。
		if unit_id != "" and str(hit.get("hex", "")) != "" \
				and str(hit.get("hex", "")) != _unit_hex(unit_id):
			if CampaignRailTransport.aboard(_record.state, unit_id):
				return _move_dnieper_rail(unit_id, str(hit.get("hex", "")))
		var stack_ids: Array = _selection.get("stackUnitIds", [])
		if unit_id != "" and not stack_ids.is_empty() and str(hit.get("hex", "")) != "":
			var from := ""
			for entry: Dictionary in _shown.get("roster", []):
				if str(entry.get("id", "")) == unit_id:
					from = str(entry.get("hex", ""))
					break
			if str(hit.hex) != from:
				return _move_dnieper_stack(stack_ids, str(hit.hex))
		if unit_id != "" and str(hit.get("hex", "")) != "":
			for entry: Dictionary in _shown.get("roster", []):
				if str(entry.get("id", "")) != unit_id:
					continue
				if str(entry.get("hex", "")) == str(hit.hex):
					break
				return _move_dnieper_unit(unit_id, str(hit.hex))
		# 未选算子时点格只做高亮。
		_selection = {} if str(hit.get("hex", "")).is_empty() else {"hex": hit.hex}
		_shown = _render()
		return Result.success(_shown)
	var current: Dictionary = {"unitId": _shown.get("unitId"), "unitIds": _shown.get("unitIds", [])}
	if hit.unitId != "" and hit.ownIds.has(hit.unitId):
		var picked := _pick_unit(hit.unitId)
		if not picked.ok:
			return picked
		_shown = _render()
		return Result.success(_shown)
	# 盘面上的预备标记单位由 _selection_link 反投回卡片与盒轨，这里不需要额外分支。
	var subject: Dictionary = {"unitId": current.unitId, "unitIds": current.unitIds, "hex": hit.hex, "route": []}
	var direct: Array = []
	for choice: Dictionary in ScorpionView.choices(_record.state, _actor(), subject, _data):
		if choice.actions.size() != 1:
			continue
		var action: Dictionary = choice.actions[0]
		if not POINT_ACTIONS.has(action.type) or not _action_target(action, hit):
			continue
		if action.type == "base-aircraft" and hit.ownIds.has(subject.unitId):
			continue
		if _available(choice.actions):
			direct.append(choice)
	if not bool(request.get("confirm", false)) and direct.size() == 1:
		return _run(direct[0].actions)
	if hit.hex != "":
		_selection = {"unitId": current.unitId, "unitIds": current.unitIds, "hex": hit.hex, "route": []}
		if hit.ownIds.size() > 0:
			_selection.stackHex = hit.hex
	_shown = _render()
	return Result.success(_shown)


## 右键动作菜单：只产出 operation，点击菜单项后由 _run 走规则层。
func _board_menu(request: Dictionary) -> Dictionary:
	if not _front_boundary.is_empty():
		return Result.success(_shown)
	var hit := _hit_at(request)
	if _is_kirovograd_session() and _in_setup():
		var step := KirovogradView.active_step(_record.state)
		if str(step.get("kind", "")) != "confirm":
			_menu = []
			_shown = _render()
			_shown["menu"] = _menu
			return Result.success(_shown)
	if _is_dnieper_session() or _uses_kirovograd_campaign_controls() or (_is_kirovograd_session() and _in_setup()):
		var hex := str(hit.get("hex", ""))
		var unit_id := str(hit.get("unitId", ""))
		if unit_id == "" and (hit.get("ownIds", []) as Array).size() == 1:
			unit_id = str(hit.ownIds[0])
		_menu = DnieperMenu.build(_record.state, _selection, _data, _actor(), hex, unit_id,
			int(_record.revision))
		var revision := int(_record.revision)
		var seen := {}
		for entry: Dictionary in _menu:
			seen[JSON.stringify(entry.get("actions", []))] = true
		for raw_row: Variant in DnieperView.context_actions(_record, _data, _selection,
				_actor(), hex, unit_id, revision):
			if not raw_row is Dictionary:
				continue
			var sig := JSON.stringify((raw_row as Dictionary).get("actions", []))
			if seen.has(sig):
				continue
			seen[sig] = true
			var row: Dictionary = (raw_row as Dictionary).duplicate(true)
			row["key"] = "menu:%d:ctx:%d" % [revision, _menu.size()]
			_menu.append(row)
	else:
		var context: Dictionary = _selection.duplicate(true)
		var hit_hex := str(hit.get("hex", ""))
		if hit_hex != "":
			context["hex"] = hit_hex
		var hit_unit := str(hit.get("unitId", ""))
		if hit_unit != "" and (hit.get("ownIds", []) as Array).has(hit_unit):
			context["unitId"] = hit_unit
		_menu = ScorpionView.menu_entries(_record.state, _actor(), context, _data)
		var revision := int(_record.revision)
		for index in range(_menu.size()):
			_menu[index]["key"] = "menu:%d:%d" % [revision, index]
		_shown = _render()
		_shown["menu"] = _menu
		return Result.success(_shown)
	_shown = _render()
	_shown["menu"] = _menu
	return Result.success(_shown)


func _action_target(action: Dictionary, hit: Dictionary) -> bool:
	var base: Dictionary = action.get("base", {})
	if base.get("kind") == "off-map-air":
		return bool(hit.get("box", false))
	if hit.hex == "":
		return false
	return action.get("hex") == hit.hex or base.get("hex") == hit.hex \
		or action.get("target", {}).get("id") == hit.hex or action.get("target", {}).get("hex") == hit.hex


## Preview runs on an isolated copy so a rejected probe leaves the board and the RNG untouched.
func _available(actions: Array) -> bool:
	var preview := _record.duplicate(true)
	for action: Dictionary in actions:
		var outcome := ScorpionMatch.submit(preview, _actor(),
			{"id": "preview:%d" % _command_count, "expectedRevision": preview.revision, "action": action}, _data)
		if not outcome.ok:
			return false
		preview = outcome.value.record
	return true


## seat_override 仅用于集成用例把待决窗口的应答方（守方/被轰炸方）显式送入规则层；
## 缺省仍按视图席位 _actor() 解析。规则层自身的席位门禁不变。
func _run(actions: Array, seat_override: String = "") -> Dictionary:
	var boundary_commit := actions.size() == 1 and actions[0] is Dictionary \
		and str((actions[0] as Dictionary).get("type", "")) == FrontBoundary.TYPE_SET
	if not boundary_commit:
		_front_boundary = {}
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session() or _uses_kirovograd_campaign_controls()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "select-campaign-stack":
		return _begin_stack(actions[0].get("unitIds", []))
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "begin-reinforcement-placement":
		return _begin_reinforcement(str(actions[0].get("orderId", "")))
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "toggle-front-barrage-battery":
		return _toggle_front_battery(str(actions[0].get("unitId", "")))
	if (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()) and actions.size() == 1 and actions[0] is Dictionary \
			and str(actions[0].get("type", "")) == "set-barrage-factors":
		return _set_barrage_factors(str(actions[0].get("unitId", "")), int(actions[0].get("factors", 0)))
	var next := _record.duplicate(true)
	var keep_selection := (_is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session() or _uses_kirovograd_campaign_controls()) \
		and actions.size() == 1 and actions[0] is Dictionary \
		and str(actions[0].get("type", "")) in ["set-campaign-mode", CampaignRailTransport.TYPE_LOAD]
	var prior_selection: Dictionary = _selection.duplicate(true)
	for action: Dictionary in actions:
		_command_count += 1
		var seat := _actor() if seat_override == "" else seat_override
		if _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
				or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session():
			var campaign := Campaign.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not campaign.ok:
				return campaign
			next = campaign.value.record
			continue
		if _is_kirovograd_session():
			var kirovograd := KirovogradMatch.submit(next, seat,
				{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
			if not kirovograd.ok:
				return kirovograd
			next = kirovograd.value.record
			continue
		var outcome := ScorpionMatch.submit(next, seat,
			{"id": "native:%d" % _command_count, "expectedRevision": next.revision, "action": action}, _data)
		if not outcome.ok:
			return outcome
		next = outcome.value.record
	if next != _record:
		_undo.append({"record": _record.duplicate(true), "selection": prior_selection.duplicate(true)})
		if _undo.size() > 32:
			_undo.pop_front()
	_record = next
	# Setup actions do not retain a counter selection; mode changes keep the selected counter.
	_selection = prior_selection if keep_selection else {}
	_menu = []
	_shown = _render()
	return Result.success(_shown)


func _toggle_front_battery(id: String) -> Dictionary:
	if not FrontBarrage.window_open(_record.state, _actor()) or FrontBarrage.active(_record.state).is_empty() \
			or _record.state.get("barrage") != null or DnieperMenu.front_barrage_capacity(_record.state, _data, id) <= 0:
		return Result.failure("front_barrage_battery", "请选择具备免费轰炸资格的火炮")
	var picked: Array = _selection.get("frontBatteries", [])
	if id in picked:
		picked.erase(id)
	else:
		picked.append(id)
	_selection["frontBatteries"] = picked
	_menu = []
	_shown = _render()
	return Result.success(_shown)


## HR-7：为单门炮兵记下本次只打的因子数；0 表示恢复全因子。
func _set_barrage_factors(id: String, factors: int) -> Dictionary:
	var unit: Dictionary = _record.state.get("opening", {}).get("units", {}).get(id, {})
	if unit.is_empty() or str(unit.get("side", "")) != _actor():
		return Result.failure("barrage_factors", "请选择本方炮兵")
	var chosen: Dictionary = (_selection.get("barrageFactors", {}) as Dictionary).duplicate()
	if factors <= 0:
		chosen.erase(id)
	else:
		chosen[id] = factors
	_selection["barrageFactors"] = chosen
	_menu = []
	_shown = _render()
	return Result.success(_shown)


## The view mints stable keys per revision, so the key index resolves the printed command directly.
func _actions_of(control: Dictionary) -> Array:
	var key: String = str(control.get("key", ""))
	var prefix := "action:%d:" % _record.revision
	if not key.begins_with(prefix):
		return []
	var target := int(key.substr(prefix.length()))
	var legal: Array = ScorpionView.choices(_record.state, _actor(),
		{"unitId": _shown.get("unitId"), "unitIds": _shown.get("unitIds", []), "hex": _selection.get("hex")}, _data)
	var index := 0
	for choice: Dictionary in legal:
		var action: Dictionary = choice.actions[0]
		if _shown.get("unitIds", []).size() >= 2 and action.type == "ground-move":
			continue
		if index == target:
			return choice.actions
		index += 1
	return []


## 增援到达是“先选令、再点格”的两步操作；本方法只进入放置态，不推进修订。
## Q07：苏军增援阶段点两个格心拉一条方面军边界；三条画完后一次提交。
func _begin_front_boundary() -> Dictionary:
	if not FrontBarrage.assignment_window(_record.state, _actor()):
		return Result.failure("front_boundary_phase", "方面军边界只在苏军增援阶段划定")
	if not FrontBoundary.editable(_record.state):
		return Result.failure("front_boundary_fixed", "本次增援的方面军边界已经划定")
	_front_boundary = {"index": 0, "lines": [], "start": ""}
	_selection = {}
	_shown = _render()
	return Result.success(_shown)


func _front_boundary_click(hex: String) -> Dictionary:
	if not FrontBarrage.assignment_window(_record.state, _actor()):
		_front_boundary = {}
		return Result.failure("front_boundary_phase", "方面军边界只在苏军增援阶段划定")
	if hex == "":
		return Result.success(_shown)
	var start := str(_front_boundary.get("start", ""))
	if start == "":
		_front_boundary["start"] = hex
		_selection = {"hex": hex}
		_shown = _render()
		return Result.success(_shown)
	if hex == start:
		return Result.success(_shown)
	var pairs := DnieperView.front_pairs(_record.state, _data)
	var index := int(_front_boundary.get("index", 0))
	if index < 0 or index >= pairs.size():
		_front_boundary = {}
		return Result.failure("front_boundary_shape", "边界线条数已超出方面军数")
	var lines: Array = _front_boundary.get("lines", [])
	lines.append({"fronts": pairs[index], "a": start, "b": hex})
	_front_boundary["lines"] = lines
	_front_boundary["index"] = index + 1
	_front_boundary["start"] = ""
	if index + 1 >= pairs.size():
		# 画完最后一条线时先预演，不把“边界内 Army HQ 不够 4 个”的线直接落盘。
		var preview := FrontBoundary.preview(_record.state, _data, lines)
		if not preview.ok:
			lines.pop_back()
			_front_boundary["lines"] = lines
			_front_boundary["index"] = index
			_front_boundary["start"] = ""
			_selection = {}
			_shown = _render()
			return preview
		var counts: Dictionary = preview.value.get("counts", {})
		var total_hqs := 0
		var short := []
		for front: Dictionary in FrontBarrage.fronts(_record.state, _data):
			var number := int(front.get("front", 0))
			var count := int(counts.get(number, 0))
			total_hqs += count
			if count < int(FrontBoundary.MIN_ARMY_HQ):
				short.append("第 %d 方面军 %d 个" % [number, count])
		if total_hqs > 0 and not short.is_empty():
			lines.pop_back()
			_front_boundary["lines"] = lines
			_front_boundary["index"] = index
			_front_boundary["start"] = ""
			_selection = {}
			_shown = _render()
			return Result.failure("front_boundary_draw_count",
				"边界内 Army HQ 数量不足（%s），每方面军至少 %d 个；请重画第 %d 条"
				% ["、".join(short), int(FrontBoundary.MIN_ARMY_HQ), index + 1])
		var outcome := _run([{"type": FrontBoundary.TYPE_SET, "boundaries": lines}])
		_front_boundary = {}
		if not outcome.ok:
			_selection = {"hex": hex}
			_shown = _render()
			return outcome
		_selection = {}
		_shown = _render()
		return Result.success(_shown)
	_selection = {"hex": hex}
	_shown = _render()
	return Result.success(_shown)


func _begin_reinforcement(order_id: String) -> Dictionary:
	var state: Dictionary = _record.state
	var side := str(state.get("cursor", {}).get("phasing", ""))
	for entry: Dictionary in CampaignReinforcement.progress(state, _data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		if str(entry.get("status", "")) != "ready":
			return Result.failure("campaign_reinforcement_not_ready", "这条增援令尚不可执行")
		_selection = {"reinforcementOrder": order_id}
		_shown = _render()
		return Result.success(_shown)
	return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于当前窗口")


func _place_reinforcement(hex: String) -> Dictionary:
	var order_id := str(_selection.get("reinforcementOrder", ""))
	var state: Dictionary = _record.state
	var side := str(state.get("cursor", {}).get("phasing", ""))
	for entry: Dictionary in CampaignReinforcement.progress(state, _data, side):
		if str(entry.get("id", "")) != order_id:
			continue
		var candidates: Dictionary = entry.get("candidates", {})
		if not candidates.has(hex):
			return Result.failure("campaign_reinforcement_bad_placement", "该格不是这条增援令的合法到达格")
		var action := {"type": "execute-scheduled-reinforcement", "orderId": order_id}
		if entry.has("supply"):
			action["hex"] = hex
		else:
			var placements := []
			for counter_id: String in entry.get("counterIds", []):
				placements.append({"counterId": counter_id, "hex": hex})
			action["placements"] = placements
		return _run([action])
	return Result.failure("campaign_reinforcement_not_due", "这条增援令不属于当前窗口")


func _unit_hex(unit_id: String) -> String:
	var unit: Dictionary = _record.state.get("opening", {}).get("units", {}).get(unit_id, {})
	return str(unit.get("hex", ""))


## 已登车单位点目标格：路由层给出完整路径（含自动选定的图外口），再交规则层。
func _move_dnieper_rail(unit_id: String, hex: String) -> Dictionary:
	var route := CampaignRailTransport.rail_route(_record.state, _data, _actor(), _unit_hex(unit_id), hex)
	if not route.ok:
		return route
	var outcome := _run([{"type": CampaignRailTransport.TYPE_MOVE, "unitId": unit_id,
		"path": route.value.path}])
	if not outcome.ok:
		return outcome
	_selection = {"unitId": unit_id, "unitIds": [unit_id], "hex": hex}
	_shown = _render()
	return Result.success(_shown)


## TTW 1.4a：若本次地面移动会触发伏尔加桥首进决策，记下待选窗口交给视图出「炸毁/保留」行。
func _bridge_pending(unit_ids: Array, path: Array) -> Dictionary:
	var units: Dictionary = _record.state.get("opening", {}).get("units", {})
	var mover: Dictionary = units.get(str(unit_ids[0]), {})
	if mover.is_empty():
		return {}
	var graph: Dictionary = _data.get("view", {}).get("mapGraph", {})
	var offers: Variant = CampaignVolga.decisions_for_path(_record.state, graph, mover, path)
	if not offers is Array or (offers as Array).is_empty():
		return {}
	var movers := []
	for id: Variant in unit_ids:
		movers.append({"id": str(id)})
	return {"offers": (offers as Array).duplicate(), "movers": movers, "path": path.duplicate()}


func _move_dnieper_unit(unit_id: String, hex: String) -> Dictionary:
	var outcome := _run([{"type": "move-campaign-ground", "unitId": unit_id,
		"movers": [{"id": unit_id}], "path": [hex]}])
	if not outcome.ok:
		if str(outcome.get("errorCode", "")) == "movement_bridge_decision":
			var pending := _bridge_pending([unit_id], [hex])
			if not pending.is_empty():
				_selection = {"unitId": unit_id, "unitIds": [unit_id], "hex": hex,
					"bridgePending": pending}
				_shown = _render()
				return Result.success(_shown)
		return outcome
	# _run 清空选择；移动后保留该算子，方便连续走下一格。
	_selection = {"unitId": unit_id, "unitIds": [unit_id], "hex": hex}
	_shown = _render()
	return Result.success(_shown)


## 整堆开关只改选择态，不推进修订；下一次点目标格才整堆提交。
func _begin_stack(ids_value: Variant) -> Dictionary:
	if not ids_value is Array or (ids_value as Array).size() < 2:
		return Result.failure("movement_stack", "整堆移动至少需要两枚单位")
	var ids := []
	for id: Variant in ids_value:
		ids.append(str(id))
	var units: Dictionary = _record.state.get("opening", {}).get("units", {})
	var first: Dictionary = units.get(str(ids[0]), {})
	if first.is_empty():
		return Result.failure("movement_unit", "整堆移动的单位不在盘面")
	var hex := str(first.get("hex", ""))
	for id: String in ids:
		var unit: Dictionary = units.get(id, {})
		if unit.is_empty() or str(unit.get("hex", "")) != hex \
				or str(unit.get("side", "")) != str(first.get("side", "")):
			return Result.failure("movement_stack_mixed", "整堆移动的单位必须在同一格")
	_selection = {"unitId": ids[0], "unitIds": ids, "stackUnitIds": ids, "hex": hex}
	_shown = _render()
	return Result.success(_shown)


func _move_dnieper_stack(ids: Array, hex: String) -> Dictionary:
	var movers := []
	for id: String in ids:
		movers.append({"id": id})
	var outcome := _run([{"type": "move-campaign-ground", "movers": movers, "path": [hex]}])
	if not outcome.ok:
		if str(outcome.get("errorCode", "")) == "movement_bridge_decision":
			var pending := _bridge_pending(ids, [hex])
			if not pending.is_empty():
				_selection = {"unitId": str(ids[0]), "unitIds": ids, "stackUnitIds": ids,
					"hex": hex, "bridgePending": pending}
				_shown = _render()
				return Result.success(_shown)
		return outcome
	_selection = {"unitId": str(ids[0]), "unitIds": ids, "stackUnitIds": ids, "hex": hex}
	_shown = _render()
	return Result.success(_shown)


func _selected_id() -> Variant:
	for entry: Dictionary in _shown.get("roster", []):
		if entry.id == _shown.get("unitId"):
			return entry.id
	return null


func _hit_at(request: Dictionary) -> Dictionary:
	var x := float(request.get("x", 0.0))
	var y := float(request.get("y", 0.0))
	var hex := ""
	var campaign := _is_dnieper_session() or _is_gotterdammerung_session() or _is_red_thunder_session() \
		or _is_fire_brigade_session() or _is_ii_ss_session() or _is_rumanian_session() or _is_hube_session()
	if campaign:
		hex = DnieperView.hex_at(_data, x, y)
	elif _is_kirovograd_session():
		hex = KirovogradView.hex_at(_data, x, y)
	else:
		hex = HexLayout.hex_at(x, y)
	var box_hit := false
	if not campaign and not _is_kirovograd_session():
		var box_id := -1
		for raw: Variant in (_data.get("view", {}).get("model", {}) as Dictionary).get("boxes", []):
			if not raw is Dictionary:
				continue
			var box: Dictionary = raw
			var bx := float(box.get("x", 0.0))
			var by := float(box.get("y", 0.0))
			if x >= bx and x <= bx + float(box.get("w", 0.0)) \
					and y >= by and y <= by + float(box.get("h", 0.0)):
				box_id = int(box.get("id", -1))
				break
		if box_id >= 0:
			for raw: Variant in _shown.get("frame", {}).get("inventories", []):
				if raw is Dictionary and int((raw as Dictionary).get("cell", -1)) == box_id \
						and str((raw as Dictionary).get("label", "")).contains("地图外空军"):
					box_hit = true
					break
	if hex.is_empty() or not _hex_ids.has(hex):
		if box_hit:
			return {"hex": "", "unitId": "", "ownIds": [], "box": true}
		return {}
	var counters: Array = []
	for stack: Dictionary in _shown.get("frame", {}).get("mapStacks", []):
		if stack.get("hex") != hex:
			continue
		for page: Array in stack.get("pages", []):
			counters.append_array(page)
	var unit_id := ""
	for counter: Dictionary in counters:
		if counter.get("id") == request.get("unitId"):
			unit_id = counter.id
			break
	var own_ids: Array = []
	for counter: Dictionary in counters:
		if ScorpionView._roster_has(_shown.get("roster", []), counter.get("id")):
			own_ids.append(counter.get("id"))
	return {"hex": hex, "unitId": unit_id, "ownIds": own_ids, "box": box_hit}
