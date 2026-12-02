extends RefCounted

## 08 换面与预备命令对照用例。
## 期望值全部来自 dist/godot/08-mode-commands.json（由 scripts/godot-mode-commands.mjs 用 TS 函数算出）。
## 入口契约：static func run(ctx: Dictionary) -> void。

const JsonFile := preload("res://scripts/data/json_file.gd")
const Modes := preload("res://scripts/rules/series/modes.gd")
const GroundModeActions := preload("res://works/third-winter/rules/ground_mode_actions.gd")
const Reserves := preload("res://works/third-winter/rules/reserves.gd")
const CombatTerrain := preload("res://works/third-winter/rules/combat_terrain.gd")

const FIXTURE_REL := "works/third-winter/data/packs/08-mode-commands.json"
const BUNDLE_REL := "works/third-winter/data/packs/08-opening-data.json"
const EPSILON := 1e-9


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var read: Dictionary = JsonFile.read(_fixture_path(FIXTURE_REL))
	if not read.get("ok", false):
		expect.call(false, "08 换面/预备对照夹具可读 · " + str(read.get("errorMessage", FIXTURE_REL)))
		return
	var fixture: Dictionary = read.value.document
	var bundle: Dictionary = _load_bundle(ctx)
	_check_face_rows(ctx, bundle, fixture.get("faceRows", []))
	_check_reserve_rows(ctx, bundle, fixture.get("reserveRows", []))
	_check_switch_rows(ctx, fixture.get("switchRows", []))
	_check_release_rows(ctx, fixture.get("releaseRows", []))
	_check_move_phase_rows(ctx, fixture.get("movePhaseRows", []))
	_check_validate_rows(ctx, fixture.get("validateRows", []))
	_check_predicate_rows(ctx, fixture.get("predicateRows", []))
	_check_mode_basics(ctx)
	_check_switch_wired(ctx, bundle)
	_check_strat_face(ctx, bundle)


static func _load_bundle(ctx: Dictionary) -> Dictionary:
	var args: Array = ctx.get("args", [])
	var path: String = ""
	if args.size() >= 1 and str(args[0]) != "":
		path = str(args[0])
	else:
		path = _fixture_path(BUNDLE_REL)
	var read: Dictionary = JsonFile.read(path)
	if read.get("ok", false):
		return read.value.document
	return {}


static func _fixture_path(rel: String) -> String:
	var base := ProjectSettings.globalize_path("res://").trim_suffix("/")
	return (base + "/" + rel).simplify_path()


static func _check_face_rows(ctx: Dictionary, bundle: Dictionary, rows: Array) -> void:
	var expect: Callable = ctx.expect
	for row: Dictionary in rows:
		var label := str(row.get("label", ""))
		var state: Dictionary = row.get("state", {}).duplicate(true)
		var action: Dictionary = row.get("action", {})
		var outcome: Dictionary = GroundModeActions.set_ground_mode(
			state, str(row.get("actor", "")), action, bundle)
		var expected: Dictionary = row.get("expected", {})
		if expected.get("ok", false):
			expect.call(outcome.ok, label + " 接受")
			if outcome.ok:
				var unit_id := str(action.get("unitId", ""))
				_expect_same(ctx, outcome.value.units.get(unit_id, {}), expected.get("unit", {}), label)
		else:
			var code := str(expected.get("errorCode", ""))
			expect.call(not outcome.ok and str(outcome.get("errorCode", "")) == code,
				label + " 拒绝 " + code)


static func _check_reserve_rows(ctx: Dictionary, bundle: Dictionary, rows: Array) -> void:
	var expect: Callable = ctx.expect
	for row: Dictionary in rows:
		var label := str(row.get("label", ""))
		var state: Dictionary = row.get("state", {}).duplicate(true)
		var actor := str(row.get("actor", ""))
		var action: Dictionary = row.get("action", {})
		var outcome: Dictionary
		match str(row.get("command", "")):
			"mark-reserve":
				outcome = Reserves.mark_reserve(state, actor, action, bundle)
			"leave-reserve":
				outcome = Reserves.leave_reserve(state, actor, action, bundle)
			"release-reserve":
				outcome = Reserves.release_reserve(state, actor, action, bundle)
			_:
				outcome = { "ok": false, "errorCode": "unsupported_action" }
		var expected: Dictionary = row.get("expected", {})
		if expected.get("ok", false):
			expect.call(outcome.ok, label + " 接受")
			if outcome.ok:
				var unit_id := str(action.get("unitId", ""))
				_expect_same(ctx, outcome.value.units.get(unit_id, {}), expected.get("unit", {}), label)
		else:
			var code := str(expected.get("errorCode", ""))
			expect.call(not outcome.ok and str(outcome.get("errorCode", "")) == code,
				label + " 拒绝 " + code)


static func _check_switch_rows(ctx: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var verdict: Dictionary = Modes.can_switch_mode(row.get("req", {}))
		_expect_same(ctx, verdict, row.get("expected", {}), str(row.get("label", "切换")))


static func _check_release_rows(ctx: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var verdict: Dictionary = Modes.can_release_reserve(row.get("input", {}))
		_expect_same(ctx, verdict, row.get("expected", {}), str(row.get("label", "释放")))


static func _check_move_phase_rows(ctx: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var verdict: Dictionary = Modes.can_move_in_phase(row.get("input", {}), str(row.get("phase", "")))
		_expect_same(ctx, verdict, row.get("expected", {}), str(row.get("label", "阶段")))


static func _check_validate_rows(ctx: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var issues: Array = Modes.validate_mode_state(row.get("state", {}), str(row.get("unitClass", "")))
		_expect_same(ctx, issues, row.get("expected", []), str(row.get("label", "校验")))


static func _check_predicate_rows(ctx: Dictionary, rows: Array) -> void:
	for row: Dictionary in rows:
		var state: Dictionary = row.get("state", {})
		var actual := {
			"exertsZoc": Modes.exerts_zoc(state),
			"canUseTransport": Modes.can_use_transport(state),
			"canEngineer": Modes.can_engineer(state),
			"canStackWithHedgehog": Modes.can_stack_with_hedgehog(state),
			"mustEndMoveInSupply": Modes.must_end_move_in_supply(state),
		}
		_expect_same(ctx, actual, row.get("expected", {}), str(row.get("label", "派生判定")))


## 作品层必须把 5.5/5.6 的判决交给通规集，而不是自己写门禁：
## 补员单位不能进入战斗模式（5.5c）。
## 本作的补员是点数池（`campaign.replacementPools`），盘上没有补员单位，
## 所以 5.5c 的 repl 类别在本作不会出现在换面命令上；换面仍须经通规 `modes.can_switch_mode`
## 才放行——这里用一枚印了双面的真实定义走通成功路径，证明作品层确实把判定交给了通规集。
static func _check_switch_wired(ctx: Dictionary, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var faces: Dictionary = bundle.get("view", {}).get("catalog", {}).get("faces", {})
	var definition := ""
	for key: String in faces.keys():
		var row: Variant = faces[key]
		if row is Dictionary and row.get("combat") is Dictionary and row.get("move") is Dictionary:
			definition = key
			break
	expect.call(definition != "", "08 包里有同时印了战斗面与移动面的定义")
	if definition == "":
		return
	var unit: Dictionary = (faces[definition].combat as Dictionary).duplicate(true)
	unit["side"] = "soviet"
	unit["hex"] = "s1.1"
	unit["combat"] = true
	unit["definition"] = definition
	var state: Dictionary = {
		"kind": "playing", "units": {"switch:test": unit}, "moved": [],
		"cursor": {"phase": "movement", "phasing": "soviet", "turn": 1},
	}
	expect.call(GroundModeActions._unit_class(unit) == "combat",
		"盘上战斗单位折出的类别是 combat（本作盘上没有补员单位）")
	var switched: Dictionary = GroundModeActions.set_ground_mode(state, "soviet",
		{"unitId": "switch:test", "face": "move"}, bundle)
	expect.call(switched.ok, "换面命令经通规判定后放行 · " + str(switched.get("errorCode", "")))
	if switched.ok:
		expect.call(switched.value.units["switch:test"].get("moveMode") == true, "换到移动面")
	var repl: Dictionary = Modes.can_switch_mode({"to": "combat", "orientation": "combat",
		"phase": "movement", "unitClass": "repl"})
	expect.call(repl.get("ok") == false and str(repl.get("rule", "")) == "5.5c",
		"通规 5.5c 仍声明补员不能进战斗模式")


## OCS 5.8 —— 08 的换面命令接受战略模式（投影到移动面 + 写标记），换回即退出。
static func _check_strat_face(ctx: Dictionary, bundle: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var faces: Dictionary = bundle.get("view", {}).get("catalog", {}).get("faces", {})
	var definition := ""
	for key: String in faces.keys():
		var row: Variant = faces[key]
		if row is Dictionary and row.get("combat") is Dictionary and row.get("move") is Dictionary:
			definition = key
			break
	if definition == "":
		return
	var unit: Dictionary = (faces[definition].combat as Dictionary).duplicate(true)
	unit["side"] = "soviet"
	unit["hex"] = "s1.1"
	unit["combat"] = true
	unit["definition"] = definition
	var state: Dictionary = {
		"kind": "playing", "units": {"strat:test": unit}, "moved": [],
		"cursor": {"phase": "movement", "phasing": "soviet", "turn": 1},
	}
	var entered: Dictionary = GroundModeActions.set_ground_mode(state, "soviet",
		{"unitId": "strat:test", "face": "strat"}, bundle)
	expect.call(entered.ok, "5.8 换面命令接受战略模式 · " + str(entered.get("errorCode", "")))
	if not entered.ok:
		return
	var moved: Dictionary = entered.value.units["strat:test"]
	expect.call(moved.get("strat") == true and moved.get("moveMode") == true,
		"5.8 战略模式投影到移动面并写入标记")
	# 5.8 罚则：AR=0、不可射击/战斗——都由盘上模式状态折算进通规效果矩阵，不是另写门禁。
	var state_of: Dictionary = CombatTerrain._ground_state(moved)
	expect.call(str(state_of.get("marker", "")) == "strat", "5.8 盘上模式状态识别战略标记")
	expect.call(Modes.ground_mode_effect(state_of).get("canAttack", true) != true,
		"5.8 战略模式单位不能攻击")
	expect.call(CombatTerrain.combat_rating(moved) == 0, "5.8 战略模式 AR=0")
	var back: Dictionary = GroundModeActions.set_ground_mode(entered.value, "soviet",
		{"unitId": "strat:test", "face": "combat"}, bundle)
	expect.call(back.ok and back.value.units["strat:test"].get("strat") == null,
		"5.8 换回战斗面退出战略模式")


## 通规 5.4/5.7a/5.8 的朝向翻转、效果矩阵与单位类别：合成输入，不依赖夹具。
static func _check_mode_basics(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var combat_state := {"face": "combat", "marker": null, "released": false}
	# 5.5/5.6：基础面翻面等于换模式，不是在原模式里翻朝——这一条交给 can_switch_mode。
	expect.call(not bool(Modes.can_flip_orientation({"state": combat_state, "phase": "movement"}).get("ok")),
		"5.5/5.6 基础面翻面走模式切换")
	expect.call(not bool(Modes.can_flip_orientation({"state": combat_state, "phase": "exploitation"}).get("ok")),
		"5.4 非移动阶段不能翻转朝")
	expect.call(str(Modes.flip_orientation(combat_state).get("face")) == "move", "5.4 翻转后是移动面")
	expect.call(str(Modes.flip_orientation({"face": "move"}).get("face")) == "combat", "5.4 再翻回战斗面")
	var reserve_state := {"face": "move", "marker": "reserve", "released": false}
	expect.call(not bool(Modes.can_flip_orientation({"state": reserve_state, "phase": "movement",
		"enteredReserveThisTurn": true}).get("ok")), "5.7a 本回合刚进预备不能翻面")
	expect.call(bool(Modes.can_flip_orientation({"state": reserve_state, "phase": "movement"}).get("ok")),
		"5.7a 非本回合进入的预备可以翻面")
	expect.call(not bool(Modes.can_flip_orientation({"state": {"face": "move", "marker": "strat"},
		"phase": "movement"}).get("ok")), "5.8 战略模式朝向不可改")
	var effects: Dictionary = Modes.marker_effects()
	expect.call(effects.has("reserve") and effects.has("strat") and effects.has("dg"),
		"5.4 效果矩阵含预备/战略/失序")
	expect.call(absf(float((effects.get("dg", {}) as Dictionary).get("attackFactor", 1.0)) - 0.5) <= EPSILON,
		"5.10 失序攻击因子 0.5")
	expect.call(Modes.mode_unit_class({"specialized": ["replacement"]}) == "repl", "5.5c 补员归类为 repl")
	expect.call(Modes.mode_unit_class({"noncombatKind": "hedgehog"}) == "facility", "5.5c 环形工事归类为 facility")
	expect.call(Modes.mode_unit_class({}) == "combat", "5.5c 缺省归类为 combat")


static func _expect_same(ctx: Dictionary, actual: Variant, expected: Variant, label: String) -> void:
	var expect: Callable = ctx.expect
	expect.call(_same(actual, expected), label)


static func _same(actual: Variant, expected: Variant) -> bool:
	if expected == null:
		return actual == null
	if actual is bool or expected is bool:
		return actual is bool and expected is bool and actual == expected
	if actual is int or actual is float or expected is int or expected is float:
		if not (actual is int or actual is float) or not (expected is int or expected is float):
			return false
		return absf(float(actual) - float(expected)) <= EPSILON
	if actual is String or expected is String:
		return actual is String and expected is String and actual == expected
	if actual is Array and expected is Array:
		if actual.size() != expected.size():
			return false
		for index: int in actual.size():
			if not _same(actual[index], expected[index]):
				return false
		return true
	if actual is Dictionary and expected is Dictionary:
		if actual.size() != expected.size():
			return false
		for key: Variant in expected:
			if not actual.has(key) or not _same(actual[key], expected[key]):
				return false
		return true
	return actual == expected
