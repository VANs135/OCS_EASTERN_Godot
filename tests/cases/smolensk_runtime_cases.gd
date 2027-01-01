extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")
const Arrivals := preload("res://works/smolensk/runtime/arrivals.gd")
const SmolTable := preload("res://works/smolensk/view/table.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	var loaded := Match.start(1977, "00-vitebsk")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 按目录剧本键从实际清单开局 %s" % loaded.get("errorMessage", ""))
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	compare.call(Phase.index_of(game.state.phase), 0, "斯摩棱斯克运行 · 开局在通规阶段表首段")
	compare.call(SmolTable._combat_dice_total([3, 4]), 7, "斯摩棱斯克 UI · 战斗骰数组汇总为总点而非对 Array 做 int()")
	compare.call(SmolTable._combat_dice_total(9), 9, "斯摩棱斯克 UI · 战斗骰单值兼容")
	compare.call(SmolTable._combat_dice_total([]), 0, "斯摩棱斯克 UI · 战斗骰缺失时回退 0")
	var campaign := Match.start(1977, "01-smolensk-campaign")
	expect.call(campaign.ok, "斯摩棱斯克运行 · 战役剧本原生开局 %s" % campaign.get("errorMessage", ""))
	if campaign.ok:
		expect.call(campaign.value.is_setup_open() and campaign.value.actor() == "axis",
			"斯摩棱斯克运行 · 战役先进入轴心初设")
	compare.call(game.board.area.size(), 267, "斯摩棱斯克运行 · 逐格活动区")
	var planes: Array = game.state.units.values().filter(func(unit: Dictionary): return unit.kind == "aircraft")
	compare.call(planes.size(), 7, "斯摩棱斯克运行 · 同型飞机按数量展开")
	compare.call(game.state.dumps["axis:hex:05.27"].tokens, 20, "斯摩棱斯克运行 · 旧库 SP 转 T")
	compare.call(game.state.airBases[0].hex, "19.28", "斯摩棱斯克运行 · 原空军基地位置")
	compare.call(game.state.phase, Phase.AIRCRAFT_REFIT, "斯摩棱斯克运行 · 由系列阶段顺序开局")
	compare.call(game.state.control["19.27"], "soviet", "斯摩棱斯克运行 · 轴军未控制双格目标")
	expect.call(game.advance().ok and game.state.phase == Phase.MOVEMENT, "斯摩棱斯克运行 · 剧本无增援，跳过增援")
	compare.call(Phase.index_of(game.state.phase), 2, "斯摩棱斯克运行 · 停在通规阶段表第三段")
	var motor: Dictionary = game.units_at("14.27").filter(
		func(unit: Dictionary): return unit.get("definitionId") == "ax-motorized-ge-20-mtr-76-mot-inf")[0]
	var id: String = motor.id
	expect.call(game.flip_unit(id).ok, "斯摩棱斯克运行 · 开拔前翻面")
	var denied: Dictionary = game.move_plan(id)
	compare.call(denied.get("errorCode", ""), "smolensk:fuel", "斯摩棱斯克运行 · 无油不得以轮式开拔")
	var payments: Array = game.payment_sources(motor, 1)
	expect.call(not payments.is_empty(), "斯摩棱斯克运行 · 通规直接拖取或 HQ 获取燃料")
	if payments.is_empty():
		return
	var source: Dictionary = payments[0]
	expect.call(game.fuel_unit(id, source.id).ok, "斯摩棱斯克运行 · 付款供油")
	var options: Dictionary = game.move_plan(id)
	expect.call(options.ok, "斯摩棱斯克运行 · 实盘 TEC 查价与最短路")
	if not options.ok or options.value.costs.is_empty():
		expect.call(false, "斯摩棱斯克运行 · 应有合法目的地")
		return
	var destination: String = options.value.costs.keys()[0]
	expect.call(not options.value.costs.has("19.27"), "斯摩棱斯克运行 · 不得走进苏军战斗格")
	expect.call(game.move_unit(id, destination).ok, "斯摩棱斯克运行 · 路线实际落位")
	compare.call(game.state.units[id].hex, destination, "斯摩棱斯克运行 · 实际目的地")
	compare.call(game.state.spent[id], options.value.costs[destination], "斯摩棱斯克运行 · 已耗 MP 与路线预览一致")
	expect.call(not game.flip_unit(id).ok, "斯摩棱斯克运行 · 移动后不能翻面")
	expect.call(not game.advance().ok, "斯摩棱斯克运行 · 先结束当前移动")
	expect.call(game.StackMovement.finish(game).ok, "斯摩棱斯克运行 · 结束移动")
	expect.call(game.advance().ok and game.state.phase == Phase.SUPPLY, "斯摩棱斯克运行 · 正常进入补给")
	expect.call(not game.trace_rows("axis").is_empty(), "斯摩棱斯克运行 · 从数据图查追溯")
	for row: Dictionary in Supply.groups(game):
		if row.has("unitIds"):
			var result := Supply.choose(game, row.hex, row.payments[0].id if not row.payments.is_empty() else "")
			expect.call(result.ok, "斯摩棱斯克运行 · 实盘处理断补 " + row.hex)
			if game.state.pending.get("kind") == "attrition":
				_assign_loss(game, expect)
	expect.call(game.advance().ok and game.actor() == "soviet", "斯摩棱斯克运行 · 反应阶段换执行方")
	expect.call(game.actor() == Phase.conducted_by(Phase.REACTION, game.state.phasing),
		"斯摩棱斯克运行 · 反应方由通规阶段模块判定")
	expect.call(game.advance().ok and game.state.phase == Phase.COMBAT, "斯摩棱斯克运行 · 进入地面战斗")
	_combat(game, motor, expect, compare)
	for iteration: int in range(3):
		expect.call(game.advance().ok, "斯摩棱斯克运行 · 推进至真实终局 %d" % iteration)
	expect.call(game.state.outcome in ["major", "minor", "soviet"], "斯摩棱斯克运行 · 胜负由专规判定")
	expect.call(not game.advance().ok, "斯摩棱斯克运行 · 终局吸收")
	_forced_supply(expect, compare)
	_logistics_rail(expect, compare)
	_rail_turn_reset_work(expect, compare)
	_rail_heads(expect, compare)
	_airbase_work(expect, compare)
	_hedgehog_work(expect, compare)
	_dump_blow_work(expect, compare)
	_reserve_release_work(expect, compare)
	_consolidation_work(expect, compare)
	_breakdown_work(expect, compare)
	_supply_recovery_work(expect, compare)
	_extender_collapse_work(expect, compare)
	_special_rules_work(expect, compare)
	_panzer_dg_work(expect, compare)
	_breakout_attempt_work(expect, compare)
	_breakout_return_work(expect, compare)
	_supply_train_boundary_work(expect, compare)
	_formation_draw_work(expect, compare)
	_early_victory_work(expect, compare)
	_special_entry_work(expect, compare)
	_review_fixes_work(expect, compare)
	_review_atomic_and_retreat_work(expect, compare)


## 本轮 8 条 review finding 中作品层/实盘链路回归：3.5 建造标记入格销毁、3.5 axisUnitMoved 校验失败保留、14.2f 防空先于任务。
static func _review_fixes_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "回归 #111 需剧本1开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.board.construction_bridges.clear()
	game.state["constructionMarkers"] = 3
	game.state["constructionPlacements"] = []
	game.state["axisUnitMoved"] = false
	var src := "05.27"
	var dest := "19.28"
	# 撤退进入：苏方战斗单位沿合法撤退路径进入含建造标记的格即销毁。
	var retreat_src := dest
	var retreat_dest := ""
	for raw_next: Variant in game.board.neighbors_of(retreat_src):
		var next := str(raw_next)
		if game.board.area.has(next):
			retreat_dest = next
			break
	expect.call(retreat_dest != "", "回归 #111 目标格存在邻格供撤退测试")
	if retreat_dest != "":
		game.state.units["build-retreat"] = {"id": "build-retreat", "definitionId": "", "name": "Pionier",
			"kind": "ground", "side": "axis", "hex": retreat_dest, "combat": true, "attackCapable": true,
			"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true, "allowance": 4.0,
			"mobility": "leg", "printedRe": 1.0, "printedSteps": 2, "steps": 2,
			"ability": ["engineer"], "abilities": []}
		var placed: Dictionary = game.place_construction_marker(retreat_dest, "bridge")
		expect.call(placed.ok, "回归 #111 可放置待测桥梁标记 %s" % placed.get("errorMessage", ""))
		game.state.units.clear()
		game.state.units["retreat-sov"] = {"id": "retreat-sov", "definitionId": "", "name": "Rifle",
			"kind": "ground", "side": "soviet", "hex": retreat_src, "combat": true, "attackCapable": true,
			"mode": "combat", "moveMode": false, "disorganized": false, "steps": 2, "stepsLost": 0,
			"printedRe": 1.0, "printedSteps": 2, "printedStepsTotal": 2, "allowance": 4.0, "mobility": "leg"}
		game.state.phase = Phase.COMBAT
		game.state.phasing = "soviet"
		var route := [retreat_src, retreat_dest]
		game.state.pending = {"kind": "retreat", "hex": retreat_dest, "unitId": "retreat-sov",
			"routes": [route], "resolution": {"queue": []}}
		if _has_construction(game, retreat_dest):
			var routed: Dictionary = LandCombat.choose_retreat_path(game, route)
			expect.call(routed.ok, "回归 #111 撤退选路成功 %s" % routed.get("errorMessage", ""))
			if routed.ok:
				expect.call(not _has_construction(game, retreat_dest),
					"回归 #111 撤退进入格内轴方建造标记被苏军摧毁")
	game.state.pending = {}
	game.state.units.clear()
	# 铁路运输进入：苏军战斗单位铁路运抵含建造标记格即销毁。
	game.board.construction_bridges.clear()
	game.state["constructionPlacements"] = []
	game.state["constructionMarkers"] = 3
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state["axisUnitMoved"] = false
	game.state.units["build-rail"] = {"id": "build-rail", "definitionId": "", "name": "Pionier",
		"kind": "ground", "side": "axis", "hex": dest, "combat": true, "attackCapable": true,
		"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true, "allowance": 4.0,
		"mobility": "leg", "printedRe": 1.0, "printedSteps": 2, "steps": 2,
		"ability": ["engineer"], "abilities": []}
	var placed_rail: Dictionary = game.place_construction_marker(dest, "bridge")
	expect.call(placed_rail.ok, "回归 #111 铁路测试放置桥梁标记 %s" % placed_rail.get("errorMessage", ""))
	game.state.units.clear()
	game.state.convertedRailEdges.clear()
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "soviet"
	game.state.railCapRemaining["soviet"] = 20.0
	game.state.units["rail-sov"] = {"id": "rail-sov", "definitionId": "", "name": "Rifle",
		"kind": "ground", "side": "soviet", "hex": src, "combat": true, "attackCapable": true,
		"mode": "move", "moveMode": true, "disorganized": false, "fueled": true, "steps": 2,
		"stepsLost": 0, "printedRe": 1.0, "printedSteps": 2, "allowance": 10.0, "mobility": "leg"}
	if _has_construction(game, dest):
		var railed: Dictionary = game.rail_transport("rail-sov", dest)
		expect.call(railed.ok, "回归 #111 苏军铁路运输可运抵目标格 %s" % railed.get("errorMessage", ""))
		if railed.ok:
			expect.call(not _has_construction(game, dest),
				"回归 #111 铁路运输入格同样按专规 3.5 摧毁建造标记")

	# #113 专规 3.5：阶段校验失败时不得提前清 axisUnitMoved，成功离开阶段才清。
	game.state.units.clear()
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state["replSupplyPending"] = {"axis": 1, "soviet": 0}
	game.state["axisUnitMoved"] = true
	var blocked: Dictionary = game.advance()
	expect.call(not blocked.ok and str(blocked.get("errorCode", "")) == "smolensk:supply-pending",
		"回归 #113 未放置可变增援 SP 时离开增援阶段失败")
	compare.call(bool(game.state.get("axisUnitMoved", false)), true,
		"回归 #113 校验失败保留 axisUnitMoved=true，仍禁止放建造标记")
	game.state["replSupplyPending"] = {"axis": 0, "soviet": 0}
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state["axisUnitMoved"] = true
	var moved_on: Dictionary = game.advance()
	expect.call(moved_on.ok, "回归 #113 清空单位后移动阶段可正常离开 %s" % moved_on.get("errorMessage", ""))
	if moved_on.ok:
		compare.call(bool(game.state.get("axisUnitMoved", false)), false,
			"回归 #113 成功离开阶段后才清 axisUnitMoved")

	# #109 14.2f/14.4f：防空先结算；击毁唯一飞机后任务中止，不放置运输破坏标记。
	var air_game: RefCounted = Match.start(1977, "01-smolensk-campaign").value
	air_game.state.setupFinished = true
	air_game.state.setupSide = ""
	air_game.state.phase = Phase.MOVEMENT
	air_game.state.phasing = "axis"
	air_game.state.pending = {}
	air_game.state.outcome = ""
	air_game.state.spent = {}
	air_game.state.units.clear()
	air_game.state.airBases.clear()
	air_game.state.dumps.clear()
	air_game.state.markers.clear()
	var target_hex := ""
	for raw_hex: Variant in air_game.board.area.keys():
		var hex := str(raw_hex)
		for raw_next: Variant in air_game.board.neighbors_of(hex):
			if air_game.board.edge_of(hex, str(raw_next)).get("rail", false):
				target_hex = hex
				break
		if target_hex != "":
			break
	expect.call(target_hex != "", "回归 #109 地图上存在铁路邻接格可作运输破坏目标")
	if target_hex != "":
		air_game.catalog.aircraft["test-tb"] = {"id": "test-tb", "name": "Test Bomber",
			"aircraftType": "B", "rangeHexes": 60, "barrageStrength": 1.0, "airCombatRating": 0,
			"transportCapacity": 0, "airAbilities": {"canBarrage": true}}
		air_game.state.units["tb1"] = {"id": "tb1", "definitionId": "test-tb", "name": "Test Bomber",
			"kind": "aircraft", "side": "axis", "hex": "05.27", "active": true, "steps": 1,
			"stepsLost": 0, "reduced": false}
		air_game.state.units["enemy-hq"] = {"id": "enemy-hq", "definitionId": "", "name": "HQ",
			"kind": "hq", "side": "soviet", "hex": target_hex, "combat": false, "steps": 1}
		air_game.state.airBases.append({"side": "soviet", "hex": target_hex, "level": 2, "kind": "hex"})
		var hit_seed := -1
		for seed: int in range(1, 200):
			var probe := Rng.roll_dice(Rng.create_rng_state(seed), 2)
			if not probe.ok:
				continue
			var faces: Array = probe.value.value.faces
			if int(faces[0]) + int(faces[1]) >= 10:
				hit_seed = seed
				break
		expect.call(hit_seed > 0, "回归 #109 可取得必中防空骰种")
		if hit_seed > 0:
			air_game.state.rng = Rng.create_rng_state(hit_seed)
			var executed: Dictionary = air_game.execute_air_mission("trainbusting", ["tb1"], target_hex,
				{"inEnemyPatrolZone": true})
			expect.call(executed.ok, "回归 #109 防空命中后任务链可返回防空中止 %s" % executed.get("errorMessage", ""))
			if executed.ok:
				compare.call(bool(executed.value.get("outcome", {}).get("abortedByFlak", false)), true,
					"回归 #109 唯一飞机被防空击毁后任务中止")
				expect.call(not air_game.state.units.has("tb1"), "回归 #109 防空击毁飞机立即落盘")
				var marker_found := false
				for marker: Variant in air_game.state.markers:
					if marker is Dictionary and str((marker as Dictionary).get("hex", "")) == target_hex:
						marker_found = true
				expect.call(not marker_found, "回归 #109 防空击毁后不再执行任务、不放置运输破坏标记")


static func _review_atomic_and_retreat_work(expect: Callable, compare: Callable) -> void:
	# 14.2f：防空只是任务链中间步；任务校验失败时须整体回滚防空步损、骰子与日志。
	var air_loaded := Match.start(1977, "01-smolensk-campaign")
	if not air_loaded.ok:
		expect.call(false, "回归防空回滚需剧本1开局")
		return
	var air_game: RefCounted = air_loaded.value
	air_game.state.setupFinished = true
	air_game.state.setupSide = ""
	air_game.state.phase = Phase.MOVEMENT
	air_game.state.phasing = "axis"
	air_game.state.pending = {}
	air_game.state.outcome = ""
	air_game.state.spent = {}
	air_game.state.units.clear()
	air_game.state.airBases.clear()
	air_game.state.dumps.clear()
	air_game.state.markers.clear()
	air_game.catalog.aircraft["probe-tr"] = {"id": "probe-tr", "name": "Probe Transport",
		"aircraftType": "T", "rangeHexes": 60, "barrageStrength": 0, "airCombatRating": 0,
		"transportCapacity": 1, "steps": 2, "airAbilities": {"canAirDrop": true, "canBarrage": false}}
	air_game.state.units["tp1"] = {"id": "tp1", "definitionId": "probe-tr", "name": "Probe Transport",
		"kind": "aircraft", "side": "axis", "hex": "05.27", "active": true, "steps": 2,
		"stepsLost": 0, "reduced": false}
	air_game.state.units["drop-inf"] = {"id": "drop-inf", "definitionId": "", "name": "Rifle",
		"kind": "ground", "side": "axis", "hex": "05.27", "combat": true, "steps": 2,
		"stepsLost": 0, "printedRe": 1.0}
	var drop_target := ""
	for raw_next: Variant in air_game.board.neighbors_of("05.27"):
		if air_game.board.area.has(str(raw_next)):
			drop_target = str(raw_next)
			break
	var hit_seed := -1
	for seed: int in range(1, 200):
		var probe := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		if not probe.ok:
			continue
		var faces: Array = probe.value.value.faces
		if int(faces[0]) + int(faces[1]) >= 10:
			hit_seed = seed
			break
	expect.call(drop_target != "" and hit_seed > 0, "回归防空回滚可构造必中巡逻区空投场景")
	if drop_target != "" and hit_seed > 0:
		air_game.state.rng = Rng.create_rng_state(hit_seed)
		var before_atomic := JSON.stringify(air_game.state)
		var denied: Dictionary = air_game.execute_air_mission("air-drop", ["tp1"], drop_target,
			{"inEnemyPatrolZone": true, "cargo": [{"unitId": "drop-inf"}]})
		expect.call(not denied.ok and str(denied.get("errorCode", "")) == "smolensk:airdrop-plan",
			"回归防空回滚空投未登记计划仍按 14.10b 拒绝")
		compare.call(JSON.stringify(air_game.state), before_atomic,
			"回归防空回滚失败后状态（步数/缩编/rng/日志）与调用前完全一致")
		compare.call(int(air_game.state.units.get("tp1", {}).get("steps", -1)), 2,
			"回归防空回滚失败后飞机步数保持 2")
		compare.call(bool(air_game.state.units.get("tp1", {}).get("reduced", true)), false,
			"回归防空回滚失败后飞机未缩编")

	# 五轮 review：拦截缩编后 Flak 命中使 2RE 货载整件全毁，运输结果仍须落 deadPile 与 cargoLosses。
	if drop_target != "" and hit_seed > 0:
		air_game.state.units.clear()
		air_game.state.airBases.clear()
		air_game.state.airBases.append({"side": "axis", "hex": drop_target, "level": 1, "kind": "hex"})
		air_game.catalog.aircraft["probe-tr2"] = {"id": "probe-tr2", "name": "Probe Transport",
			"aircraftType": "T", "rangeHexes": 60, "barrageStrength": 0, "airCombatRating": 0,
			"transportCapacity": 1, "transportCapacityBack": 0.5, "steps": 2,
			"airAbilities": {"canAirDrop": true, "canBarrage": false}}
		air_game.state.units["tp-hit"] = {"id": "tp-hit", "definitionId": "probe-tr2", "name": "Probe Transport",
			"kind": "aircraft", "side": "axis", "hex": "05.27", "active": true, "steps": 1,
			"stepsLost": 1, "reduced": true}
		air_game.state.units["tp-full"] = {"id": "tp-full", "definitionId": "probe-tr2", "name": "Probe Transport",
			"kind": "aircraft", "side": "axis", "hex": "05.27", "active": true, "steps": 2,
			"stepsLost": 0, "reduced": false}
		air_game.state.units["big-inf"] = {"id": "big-inf", "definitionId": "", "name": "Tk Div",
			"kind": "ground", "side": "axis", "hex": "05.27", "combat": true, "steps": 2,
			"stepsLost": 0, "printedRe": 2.0}
		air_game.state.rng = Rng.create_rng_state(hit_seed)
		var lost_cargo: Dictionary = air_game.execute_air_mission("transport", ["tp-hit", "tp-full"],
			drop_target, {"inEnemyPatrolZone": true, "lossIndex": 0, "cargo": [{"unitId": "big-inf"}]})
		expect.call(lost_cargo.ok, "回归五轮 全货损空运任务成功返回 %s" % lost_cargo.get("errorMessage", ""))
		if lost_cargo.ok:
			compare.call(air_game.state.units.has("big-inf"), false,
				"回归五轮 全货损空运货载单位从盘面移除")
			var big_dead := false
			for pile_row: Variant in air_game.state.get("deadPile", []):
				if pile_row is Dictionary and str((pile_row as Dictionary).get("id", "")) == "big-inf":
					big_dead = true
					break
			expect.call(big_dead, "回归五轮 全货损空运被毁 2RE 单位进入 deadPile")
			var big_losses: Array = lost_cargo.value.get("outcome", {}).get("cargoLosses", [])
			compare.call(big_losses.size() == 1 \
				and str((big_losses[0] as Dictionary).get("unitId", "")) == "big-inf", true,
				"回归五轮 全货损空运结果回报 cargoLosses")

	# 合法任务仍须先结算防空并保留命中效果（14.2f/14.4f）。
	var valid_loaded := Match.start(1977, "01-smolensk-campaign")
	if not valid_loaded.ok:
		expect.call(false, "回归防空成功路径需剧本1开局")
		return
	var valid_game: RefCounted = valid_loaded.value
	valid_game.state.setupFinished = true
	valid_game.state.setupSide = ""
	valid_game.state.phase = Phase.MOVEMENT
	valid_game.state.phasing = "axis"
	valid_game.state.pending = {}
	valid_game.state.outcome = ""
	valid_game.state.spent = {}
	valid_game.state.units.clear()
	valid_game.state.airBases.clear()
	valid_game.state.dumps.clear()
	valid_game.state.markers.clear()
	var rail_target := ""
	for raw_hex: Variant in valid_game.board.area.keys():
		var hex := str(raw_hex)
		for raw_next: Variant in valid_game.board.neighbors_of(hex):
			if valid_game.board.edge_of(hex, str(raw_next)).get("rail", false):
				rail_target = hex
				break
		if rail_target != "":
			break
	expect.call(rail_target != "", "回归防空成功路径存在铁路邻接目标格")
	if rail_target != "":
		valid_game.catalog.aircraft["probe-tb"] = {"id": "probe-tb", "name": "Probe Bomber",
			"aircraftType": "B", "rangeHexes": 60, "barrageStrength": 1.0, "airCombatRating": 0,
			"transportCapacity": 0, "airAbilities": {"canBarrage": true}}
		valid_game.state.units["tb2"] = {"id": "tb2", "definitionId": "probe-tb", "name": "Probe Bomber",
			"kind": "aircraft", "side": "axis", "hex": "05.27", "active": true, "steps": 2,
			"stepsLost": 0, "reduced": false}
		valid_game.state.units["probe-hq"] = {"id": "probe-hq", "definitionId": "", "name": "HQ",
			"kind": "hq", "side": "soviet", "hex": rail_target, "combat": false, "steps": 1}
		valid_game.state.airBases.append({"side": "soviet", "hex": rail_target, "level": 2, "kind": "hex"})
		valid_game.state.rng = Rng.create_rng_state(hit_seed if hit_seed > 0 else 1)
		var valid_result: Dictionary = valid_game.execute_air_mission("trainbusting", ["tb2"], rail_target,
			{"inEnemyPatrolZone": true})
		expect.call(valid_result.ok, "回归防空成功路径任务可继续执行 %s" % valid_result.get("errorMessage", ""))
		if valid_result.ok:
			compare.call(int(valid_game.state.units.get("tb2", {}).get("steps", -1)), 1,
				"回归防空成功路径保留防空命中造成的步损")
			compare.call(bool(valid_game.state.units.get("tb2", {}).get("reduced", false)), true,
				"回归防空成功路径保留防空命中造成的缩编")
			expect.call(bool(valid_result.value.get("flak", {}).get("hit", false)),
				"回归防空成功路径结果回报防空命中")
			var busted := false
			for marker: Variant in valid_game.state.markers:
				if marker is Dictionary and str((marker as Dictionary).get("hex", "")) == rail_target:
					busted = true
			expect.call(busted, "回归防空成功路径任务照常落盘运输破坏标记")

	# 专规 3.5：自动结算多格撤退须逐格核对，中途格内的建造标记同样被苏军战斗单位摧毁。
	var retreat_loaded := Match.start(1977, "01-smolensk-campaign")
	if not retreat_loaded.ok:
		expect.call(false, "回归自动多格撤退需剧本1开局")
		return
	var rgame: RefCounted = retreat_loaded.value
	rgame.state.setupFinished = true
	rgame.state.setupSide = ""
	rgame.state.phase = Phase.MOVEMENT
	rgame.state.phasing = "axis"
	rgame.state.pending = {}
	rgame.state.outcome = ""
	rgame.state.spent = {}
	rgame.state.units.clear()
	rgame.state.airBases.clear()
	rgame.state.dumps.clear()
	rgame.state.markers.clear()
	rgame.board.construction_bridges.clear()
	rgame.state["constructionMarkers"] = 10
	rgame.state["constructionPlacements"] = []
	rgame.state["axisUnitMoved"] = false
	var rctx: Dictionary = rgame._action_context()
	var chain: Array = []
	for raw_b: Variant in rgame.board.area.keys():
		var b := str(raw_b)
		var b_neighbors: Array = rgame.board.neighbors_of(b)
		for raw_c: Variant in b_neighbors:
			var c := str(raw_c)
			if not rgame.board.area.has(c) or ActionSupport.is_source(rctx, c, "axis") \
					or ActionSupport.move_cost(rctx, b, c, "leg") == null:
				continue
			for raw_d: Variant in rgame.board.neighbors_of(c):
				var d := str(raw_d)
				if d == b or d == c or not rgame.board.area.has(d) or b_neighbors.has(d) \
						or ActionSupport.is_source(rctx, d, "axis") \
						or ActionSupport.move_cost(rctx, c, d, "leg") == null:
					continue
				for raw_a: Variant in b_neighbors:
					var a := str(raw_a)
					if a != c and a != d:
						chain = [a, b, c, d]
						break
				if not chain.is_empty():
					break
			if not chain.is_empty():
				break
		if not chain.is_empty():
			break
	expect.call(not chain.is_empty(), "回归自动多格撤退可找到合法 2 格撤退链")
	if not chain.is_empty():
		var atk_hex := str(chain[0])
		var def_hex := str(chain[1])
		for raw_mark: Variant in rgame.board.neighbors_of(def_hex):
			var mark_hex := str(raw_mark)
			if not rgame.board.area.has(mark_hex):
				continue
			rgame.state.units["mark-dummy"] = {"id": "mark-dummy", "definitionId": "", "name": "Pionier",
				"kind": "ground", "side": "axis", "hex": mark_hex, "combat": true, "attackCapable": true,
				"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true,
				"allowance": 4.0, "mobility": "leg", "printedRe": 1.0, "printedSteps": 2, "steps": 2}
			var placed: Dictionary = rgame.place_construction_marker(mark_hex, "bridge")
			expect.call(placed.ok, "回归自动多格撤退在邻格 %s 放置建造标记" % mark_hex)
			rgame.state.units.erase("mark-dummy")
		var markers_before: int = (rgame.state.constructionPlacements as Array).size()
		compare.call(markers_before >= 2, true, "回归自动多格撤退至少放置两枚中途候选标记")
		rgame.state.phase = Phase.COMBAT
		rgame.state.phasing = "axis"
		rgame.state.units["atk-auto"] = {"id": "atk-auto", "definitionId": "", "name": "Motor",
			"kind": "ground", "side": "axis", "hex": atk_hex, "combat": true, "attackCapable": true,
			"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true,
			"allowance": 4.0, "mobility": "leg", "printedRe": 4.0, "printedSteps": 4, "steps": 4,
			"stepsLost": 0}
		rgame.state.units["def-auto"] = {"id": "def-auto", "definitionId": "", "name": "Rifle",
			"kind": "ground", "side": "soviet", "hex": def_hex, "combat": true, "attackCapable": true,
			"mode": "combat", "moveMode": false, "disorganized": false,
			"allowance": 4.0, "mobility": "leg", "printedRe": 4.0, "printedSteps": 4, "steps": 4,
			"stepsLost": 0}
		rgame.state.pending = {
			"attacker": {"loss": 0, "option": 0, "exploit": null},
			"defender": {"loss": 0, "option": 2},
			"code": "Do2", "hex": def_hex,
			"attackers": ["atk-auto"], "defenders": ["def-auto"],
			"attackerLead": "atk-auto", "defenderLead": "def-auto",
			"disorganize": false, "exploit": null}
		var auto_settled: Dictionary = LandCombat.settle(rgame, 0, 0, false)
		expect.call(auto_settled.ok, "回归自动多格撤退结算成功 %s" % auto_settled.get("errorMessage", ""))
		if auto_settled.ok:
			compare.call(str(rgame.state.units.get("def-auto", {}).get("hex", "")), str(chain[3]),
				"回归自动多格撤退按两格路线撤到终点")
			var markers_after: int = (rgame.state.constructionPlacements as Array).size()
			compare.call(markers_after < markers_before, true,
				"回归自动多格撤退中途格建造标记被苏军进入摧毁（而非只查终点）")
			compare.call(_has_construction(rgame, str(chain[3])), false,
				"回归自动多格撤退终点无标记残留")


static func _has_construction(game: RefCounted, hex: String) -> bool:
	for row: Variant in game.state.get("constructionPlacements", []):
		if row is Dictionary and str((row as Dictionary).get("hex", "")) == hex:
			return true
	return false


static func _special_rules_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "斯摩棱斯克运行 · 专规特殊流程需剧本1开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.board.construction_bridges.clear()
	game.state["constructionMarkers"] = 3
	game.state["constructionPlacements"] = []
	# 专规 3.5：建造标记。
	var hexes: Array = game.board.area.keys()
	hexes.sort()
	var hex: String = str(hexes[0])
	var other: String = str(hexes[1])
	for index: int in [0, 1]:
		var at: String = hex if index == 0 else other
		game.state.units["build-%d" % index] = {"id": "build-%d" % index, "definitionId": "",
			"name": "Pionier", "kind": "ground", "side": "axis", "hex": at, "combat": true,
			"attackCapable": true, "mode": "combat", "moveMode": false, "disorganized": false,
			"fueled": true, "allowance": 4.0, "mobility": "leg", "printedRe": 1.0,
			"printedSteps": 2, "steps": 2, "ability": ["engineer"], "abilities": []}
	expect.call(game.construction_options(hex).has("bridge") and game.construction_options(hex).has("airstrip"),
		"专规 3.5 · 轴方战斗兵格移动前可建桥或简易机场")
	var bridge: Dictionary = game.place_construction_marker(hex, "bridge")
	expect.call(bridge.ok, "专规 3.5 · 放置桥梁标记 %s" % bridge.get("errorMessage", ""))
	compare.call(int(game.state["constructionMarkers"]), 2, "专规 3.5 · 用掉一枚建造标记")
	compare.call(game.board.construction_bridges.has(hex), true, "专规 3.5 · 桥梁标记按 HQ 桥接入移动作战")
	expect.call(game.construction_options(hex).is_empty(), "专规 3.5 · 一格不可叠放两枚建造标记")
	game.state["axisUnitMoved"] = true
	expect.call(not game.construction_options(other).has("bridge"), "专规 3.5 · 单位移动后不得再放标记")
	game.state["axisUnitMoved"] = false
	var strip: Dictionary = game.place_construction_marker(other, "airstrip")
	expect.call(strip.ok, "专规 3.5 · 放置简易机场标记 %s" % strip.get("errorMessage", ""))
	compare.call(int(game._base_at_state(other).get("level", 0)), 1, "专规 3.5 · 简易机场等同 1 级标准机场")
	game.destroy_construction_on_entry({"side": "soviet", "combat": false}, other)
	compare.call((game.state["constructionPlacements"] as Array).size(), 2, "专规 3.5 · 苏方非战斗单位进入不摧毁")
	game.destroy_construction_on_entry({"side": "soviet", "combat": true}, other)
	expect.call(not (game.state["constructionPlacements"] as Array).any(
		func(row: Dictionary) -> bool: return str(row.get("hex", "")) == other),
		"专规 3.5 · 苏方战斗单位进入即摧毁建造标记")
	expect.call(game._base_at_state(other).is_empty(), "专规 3.5 · 被摧毁的简易机场不再提供机场")
	compare.call(int(game.state["constructionMarkers"]), 1, "专规 3.5 · 被摧毁的标记也不回到库存")
	# 专规 2.3c：方面军预备队必须当即领取。
	game.state.units.clear()
	game.state.deadPile = []
	game.board.date = "1941-07-22"
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "soviet"
	game.state.pending = {}
	game.state["replSupplyPending"] = {"soviet": 0, "axis": 0}
	game.state["frontalReserveDone"] = []
	game.state.units["fr-old"] = {"id": "fr-old", "definitionId": "su-motorized-ru-69-mot-div",
		"name": "Ru 69 Mot Div", "kind": "ground", "side": "soviet", "hex": hex, "combat": true,
		"attackCapable": true, "mode": "combat", "moveMode": false, "steps": 4, "stepsLost": 0}
	var il2_id := ""
	for id: String in game.catalog.aircraft:
		if str(game.catalog.aircraft[id].get("name", "")).contains("IL.2"):
			il2_id = id
			break
	var art_id := ""
	for id: String in game.catalog.groundUnits:
		var def: Dictionary = game.catalog.groundUnits[id]
		if str(def.get("branch", "")) == "artillery":
			art_id = id
			break
	var hq_id := ""
	for id: String in game.catalog.groundUnits:
		var hq_def: Dictionary = game.catalog.groundUnits[id]
		if str(hq_def.get("branch", "")) == "hq":
			hq_id = id
			break
	expect.call(il2_id != "" and art_id != "" and hq_id != "", "专规 2.3c · 夹具具备 IL.2、branch=artillery 炮兵与 HQ 定义")
	if il2_id != "":
		game.state.deadPile.append({"side": "soviet", "definitionId": il2_id, "name": "IL.2"})
	if art_id != "":
		game.state.deadPile.append({"side": "soviet", "definitionId": art_id, "name": "Arty"})
	if hq_id != "":
		game.state.deadPile.append({"side": "soviet", "definitionId": hq_id, "name": "HQ"})
	expect.call(not game.frontal_reserve_batch().is_empty(), "专规 2.3c · 22 Jul 苏方增援阶段触发批次")
	var candidates: Array = game.frontal_reserve_candidates()
	expect.call(not candidates.is_empty(), "专规 2.3c · 存在可放置的 HQ 或边缘补给源格")
	if not candidates.is_empty():
		var ground_hex := str(candidates[0])
		game.state.airBases.clear()
		var network: RefCounted = game.board.supply_network(game.state, "soviet")
		var airbase_hex := ""
		for raw_hex: Variant in game.board.area.keys():
			var probe_hex := str(raw_hex)
			if probe_hex != ground_hex and str(game.state.control.get(probe_hex, "")) == "soviet" \
					and network.has_trace(probe_hex):
				airbase_hex = probe_hex
				break
		expect.call(airbase_hex != "", "专规 2.3c · 存在与地面落点不同且处于补给的友方空军基地")
		if airbase_hex != "":
			game.state.airBases.append({"hex": airbase_hex, "side": "soviet", "level": 1, "kind": "hex"})
			compare.call(game.frontal_reserve_airbases(), [airbase_hex], "专规 2.3c · 空军基地候选只含 trace supply 友方基地")
			var bad_airbase: Dictionary = game.claim_frontal_reserve(ground_hex, "artillery", ground_hex)
			expect.call(not bad_airbase.ok and str(bad_airbase.errorCode) == "smolensk:frontal-reserve-airbase",
				"专规 2.3c · IL.2 不得重建在 HQ/边缘补给源等非空军基地格")
			compare.call(game.state.units.has("fr-old"), true, "专规 2.3c · 校验失败不提前改动盘面")
			var ambiguous: Dictionary = game.claim_frontal_reserve(ground_hex, "", airbase_hex)
			expect.call(not ambiguous.ok and str(ambiguous.errorCode) == "smolensk:frontal-reserve-choice",
				"专规 2.3c · 同时存在 HQ 与炮兵时须由玩家选择二选一")
			var claim: Dictionary = game.claim_frontal_reserve(ground_hex, "artillery", airbase_hex)
			expect.call(claim.ok, "专规 2.3c · 领取 2 SP + 转化 + 免费重建 %s" % claim.get("errorMessage", ""))
			if claim.ok:
				compare.call(int(game.state["replSupplyPending"]["soviet"]), 2, "专规 2.3c · 到账 2 SP")
				expect.call(not game.state.units.has("fr-old"), "专规 2.3c · 旧 69 摩步师按 Removal 处理")
				var placed_ok := false
				var aircraft_ok := false
				var rebuilt_arty_ok := false
				for unit: Dictionary in game.state.units.values():
					if str(unit.get("definitionId", "")) == "su-motorized-ru-107-mot-div" and str(unit.get("hex", "")) == ground_hex:
						placed_ok = true
					if str(unit.get("kind", "")) == "aircraft" and str(unit.get("definitionId", "")) == il2_id:
						aircraft_ok = bool(unit.get("active", false)) and str(unit.get("hex", "")) == airbase_hex
					if str(unit.get("definitionId", "")) == art_id and str(unit.get("hex", "")) == ground_hex:
						rebuilt_arty_ok = true
				expect.call(placed_ok, "专规 2.3c · 新 107 摩步师落在所选格")
				expect.call(aircraft_ok, "专规 2.3c · 免费 IL.2 以 Active 落在 trace supply 空军基地")
				expect.call(rebuilt_arty_ok, "专规 2.3c · branch=artillery 的炮兵可按玩家选择免费重建")
				compare.call(game.state.deadPile.size(), 1, "专规 2.3c · 取走 IL.2 与所选炮兵，保留未选 HQ")
				expect.call(game.frontal_reserve_batch().is_empty(), "专规 2.3c · 同批次不可重复领取")


static func _airbase_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "斯摩棱斯克运行 · 空军基地施工需剧本1开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.airBaseLedger = {}
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 5}
	game.state.units["test-eng"] = {"id": "test-eng", "definitionId": "", "name": "Pionier",
		"kind": "ground", "side": "axis", "hex": "05.27", "combat": true, "attackCapable": true,
		"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true,
		"allowance": 4.0, "mobility": "leg", "printedRe": 1.0, "printedSteps": 1, "steps": 1,
		"ability": ["engineer"], "abilities": []}
	expect.call(game.airbase_options("05.27", "axis").has("build"), "斯摩棱斯克运行 · 工兵 2 格内可修建空军基地")
	var built: Dictionary = game.airbase_work("05.27", "build")
	expect.call(built.ok and not game._base_at_state("05.27").is_empty()
		and int(game._base_at_state("05.27").level) == 1,
		"斯摩棱斯克运行 · 修建 1 级空军基地 %s" % built.get("errorMessage", ""))
	compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 1, "斯摩棱斯克运行 · 新建基地耗 4T")
	compare.call(float(game.state.spent["test-eng"]), 4.0, "斯摩棱斯克运行 · 施工工兵本阶段定身")
	expect.call(not game.airbase_work("05.27", "build").ok, "斯摩棱斯克运行 · 工兵已动后不能再施工")
	# 同回合每格一次、降低需 >1 级且免费。
	game._base_at_state("05.27")["level"] = 2
	game.state.spent.clear()
	expect.call(not game.airbase_work("05.27", "reduce").ok, "斯摩棱斯克运行 · 同回合已施工格不能再次改变等级")
	game.state.airBaseLedger.clear()
	var reduced: Dictionary = game.airbase_work("05.27", "reduce")
	expect.call(reduced.ok and int(game._base_at_state("05.27").level) == 1,
		"斯摩棱斯克运行 · 空军基地降低一级免费")
	compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 1, "斯摩棱斯克运行 · 降低基地不扣 T")


static func _hedgehog_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "斯摩棱斯克运行 · 环形工事施工需剧本1开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.hedgehogs = {}
	game.state.hedgehogLedger = {}
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.units.clear()
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 10}
	game.state.units["test-inf"] = {"id": "test-inf", "definitionId": "", "name": "Infantry",
		"kind": "ground", "side": "axis", "hex": "05.27", "combat": true, "attackCapable": true,
		"mode": "combat", "moveMode": false, "disorganized": false, "fueled": true, "reserve": false,
		"allowance": 4.0, "mobility": "leg", "printedRe": 1.0, "printedSteps": 1, "steps": 1,
		"ability": ["infantry"], "abilities": []}
	compare.call(game.hedgehog_options("05.27", "axis"), ["build"],
		"斯摩棱斯克运行 · 目标格 1RE 战斗单位可修建环形工事")
	var built: Dictionary = game.hedgehog_work("05.27", "build")
	expect.call(built.ok, "斯摩棱斯克运行 · 环形工事修建成功")
	compare.call(game.fort_level("05.27"), 1, "斯摩棱斯克运行 · 动态环形工事进入格级等级")
	compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 2, "斯摩棱斯克运行 · 修建环形工事扣 2SP（8T）")
	compare.call(str(game.state.hedgehogs.get("05.27", {}).get("side", "")), "axis",
		"斯摩棱斯克运行 · 动态环形工事记录归属")
	compare.call(game.state.spent.has("test-inf"), true, "斯摩棱斯克运行 · 施工单位本阶段定身")
	compare.call(game.hedgehog_options("05.27", "axis"), [], "斯摩棱斯克运行 · 已达专规 1 级上限且本回合已修建")
	var over: Dictionary = game.hedgehog_work("05.27", "build")
	expect.call(not over.ok, "斯摩棱斯克运行 · 复核重复修建被拒绝")
	# 同回合已修建成账，下回合可免费降低并移除。
	game.state.turn = int(game.state.turn) + 1
	game.state.spent = {}
	compare.call(game.hedgehog_options("05.27", "axis"), ["reduce"],
		"斯摩棱斯克运行 · 下回合可降低己方环形工事")
	var reduced: Dictionary = game.hedgehog_work("05.27", "reduce")
	expect.call(reduced.ok and game.fort_level("05.27") == 0 and not game.state.hedgehogs.has("05.27"),
		"斯摩棱斯克运行 · 环形工事降低至 0 级移除")
	compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 2, "斯摩棱斯克运行 · 降低环形工事不扣 T")
	# 印刷永久工事不可降低（专规 1.3a），且 1 级封顶不可再建（专规 1.3b）。
	game.state.spent = {}
	game.state.dumps["axis:hex:58.35"] = {"side": "axis", "location": "hex", "hex": "58.35", "tokens": 10}
	game.state.units["test-inf"].hex = "58.35"
	compare.call(game.hedgehog_options("58.35", "axis"), [],
		"斯摩棱斯克运行 · 印刷永久工事不可修建或降低")
	var deny_build: Dictionary = game.hedgehog_work("58.35", "build")
	expect.call(not deny_build.ok and str(deny_build.get("errorCode", "")) == "smolensk:hedgehog-level",
		"斯摩棱斯克运行 · 印刷一级工事受专规 1.3b 封顶否决")
	var deny_reduce: Dictionary = game.hedgehog_work("58.35", "reduce")
	expect.call(not deny_reduce.ok and str(deny_reduce.get("errorCode", "")) == "smolensk:permanent-hedgehog",
		"斯摩棱斯克运行 · 印刷永久工事受专规 1.3a 否决")
	# 13.8a：HQ 须战斗面才具工程能力；战斗面 HQ 在邻格可施工并从其可达补给站付款。
	game.state.turn = int(game.state.turn) + 1
	game.state.spent = {}
	game.state.hedgehogs = {}
	game.state.hedgehogLedger = {}
	game.state.units.clear()
	game.state.dumps.clear()
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 8}
	var target := str(game.board.neighbors.get("05.27", [])[0])
	game.state.units["test-hq"] = {"id": "test-hq", "definitionId": "", "name": "HQ",
		"kind": "ground", "side": "axis", "hex": "05.27", "combat": true, "attackCapable": true,
		"mode": "move", "moveMode": true, "disorganized": false, "fueled": true, "reserve": false,
		"allowance": 4.0, "mobility": "leg", "printedRe": 1.0, "printedSteps": 1, "steps": 1,
		"ability": ["hq"], "abilities": ["engineering_when_combat"]}
	compare.call(game.hedgehog_options(target, "axis"), [],
		"斯摩棱斯克运行 · 移动面 HQ 不具工程能力")
	game.state.units["test-hq"].mode = "combat"
	game.state.units["test-hq"].moveMode = false
	compare.call(game.hedgehog_options(target, "axis"), ["build"],
		"斯摩棱斯克运行 · 战斗面 HQ 按 13.8a 具工程能力")
	var hq_built: Dictionary = game.hedgehog_work(target, "build")
	expect.call(hq_built.ok and game.fort_level(target) == 1,
		"斯摩棱斯克运行 · HQ 按 13.8d 在 2 格内修建环形工事 %s" % hq_built.get("errorMessage", ""))


static func _dump_blow_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	if not loaded.ok:
		expect.call(false, "斯摩棱斯克运行 · 销毁补给站需剧本1开局")
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.turn = 1
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.dumpBlowAttempts = {}
	game.state.dumps.clear()
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 10}
	game.state.dumps["soviet:hex:05.28"] = {"side": "soviet", "location": "hex", "hex": "05.28", "tokens": 8}
	var options: Array = game.dump_blow_options("05.27")
	compare.call(options.size(), 1, "斯摩棱斯克运行 · 移动阶段列出己方可销毁补给站")
	if not options.is_empty():
		compare.call(int(options[0].sp), 2, "斯摩棱斯克运行 · 10T 补给站折算 2 SP")
		compare.call(int(options[0].spT), 8, "斯摩棱斯克运行 · 全部 SP 为 8T")
	compare.call(game.dump_blow_options("05.28").size(), 0,
		"斯摩棱斯克运行 · 不能销毁敌方补给站")
	var blew: Dictionary = game.dump_blow("axis:hex:05.27", -1, 4)
	expect.call(blew.ok, "斯摩棱斯克运行 · 移动阶段销毁补给站 %s" % blew.get("errorMessage", ""))
	if blew.ok:
		compare.call(int(blew.value.destroyedT), 6, "斯摩棱斯克运行 · 1d6=4 销毁 75%（6T）")
		compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 4,
			"斯摩棱斯克运行 · 销毁结果落盘余 4T")
		var history: Array = game.state.history
		expect.call(not history.is_empty() and str(history[-1]).contains("销毁补给站"),
			"斯摩棱斯克运行 · 销毁结果写入战报")
	var repeated: Dictionary = game.dump_blow("axis:hex:05.27", -1, 6)
	expect.call(not repeated.ok and str(repeated.get("errorCode", "")) == "smolensk:dump-blow-attempted",
		"斯摩棱斯克运行 · 同一阶段不能再次尝试")
	compare.call(game.dump_blow_options("05.27").size(), 0,
		"斯摩棱斯克运行 · 已尝试的补给站移出可用列表")
	game.state.phase = Phase.EXPLOITATION
	compare.call(game.dump_blow_options("05.27").size(), 1,
		"斯摩棱斯克运行 · 进击阶段可再次尝试销毁同一补给站")
	# 反应阶段由非阶段玩家行动：轴心为阶段方时苏军可销毁苏军补给站。
	game.state.phase = Phase.REACTION
	game.state.phasing = "axis"
	compare.call(game.dump_blow_options("05.27").size(), 0,
		"斯摩棱斯克运行 · 反应阶段轴心未行动时不能销毁其补给站")
	compare.call(game.dump_blow_options("05.28").size(), 1,
		"斯摩棱斯克运行 · 反应阶段苏军可销毁己方补给站")
	var soviet_blew: Dictionary = game.dump_blow("soviet:hex:05.28", -1, 6)
	expect.call(soviet_blew.ok and int(game.state.dumps["soviet:hex:05.28"].tokens) == 0,
		"斯摩棱斯克运行 · 反应阶段 6 点销毁全部 SP")
	game.state.phase = Phase.SUPPLY
	var denied: Dictionary = game.dump_blow("axis:hex:05.27", -1, 6)
	expect.call(not denied.ok and str(denied.get("errorCode", "")) == "smolensk:dump-blow-phase",
		"斯摩棱斯克运行 · 补给阶段不可销毁补给站")


static func _reserve_release_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "00-vitebsk")
	if not loaded.ok:
		expect.call(false, "斯摩棱斯克运行 · 预备释放需剧本开局")
		return
	var game: RefCounted = loaded.value
	game.advance()
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.REACTION
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	var reserve_unit: Dictionary = {}
	for unit: Dictionary in game.state.units.values():
		if unit.get("side", "") == "soviet" and unit.get("combat", false) \
				and unit.get("hex", "") != "" and str(unit.get("kind", "")) != "aircraft":
			reserve_unit = unit
			break
	expect.call(not reserve_unit.is_empty(), "斯摩棱斯克运行 · 反应阶段可找到苏军盘上战斗单位")
	if reserve_unit.is_empty():
		return
	reserve_unit["reserve"] = true
	reserve_unit["released"] = false
	reserve_unit["disorganized"] = false
	reserve_unit["exploit"] = false
	var unit_id := str(reserve_unit.id)
	var unit_hex := str(reserve_unit.hex)
	var rows: Array = game.reserve_release_options(unit_hex)
	var listed: Dictionary = {}
	for row: Dictionary in rows:
		if str(row.unitId) == unit_id:
			listed = row
	expect.call(not listed.is_empty(), "斯摩棱斯克运行 · 反应阶段非阶段方列出本方预备")
	if not listed.is_empty():
		compare.call(float(listed.maMult), 0.5, "斯摩棱斯克运行 · 反应阶段释放预备半 MA")
	var half_budget := float(reserve_unit.get("allowance", 0)) * 0.5
	var released: Dictionary = game.release_reserve(unit_id)
	expect.call(released.ok, "斯摩棱斯克运行 · 反应阶段释放本方预备 %s" % released.get("errorMessage", ""))
	if released.ok:
		compare.call(bool(game.state.units[unit_id].get("reserve", true)), false,
			"斯摩棱斯克运行 · 释放后预备标记从盘面移除")
		compare.call(bool(game.state.units[unit_id].get("released", false)), true,
			"斯摩棱斯克运行 · 释放后置本阶段已释放旗标")
		compare.call(game.move_budget(game.state.units[unit_id]), half_budget,
			"斯摩棱斯克运行 · 释放后反应阶段机动预算为半 MA")
		var history: Array = game.state.history
		expect.call(not history.is_empty() and str(history[-1]).contains("释放预备"),
			"斯摩棱斯克运行 · 预备释放写入战报")
	var still_listed := false
	for row: Dictionary in game.reserve_release_options(unit_hex):
		if str(row.unitId) == unit_id:
			still_listed = true
	compare.call(still_listed, false, "斯摩棱斯克运行 · 已释放单位移出可用列表")
	var repeated: Dictionary = game.release_reserve(unit_id)
	expect.call(not repeated.ok and str(repeated.get("errorCode", "")) == "action:reserve-release",
		"斯摩棱斯克运行 · 同一阶段不可重复释放")
	if game.advance().ok:
		compare.call(bool(game.state.units[unit_id].get("released", true)), false,
			"斯摩棱斯克运行 · 换阶段清除已释放旗标")
		compare.call(bool(game.state.units[unit_id].get("reserve", false)), false,
			"斯摩棱斯克运行 · 换阶段后仍保持无预备标记")
	game.state.phase = Phase.EXPLOITATION
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	var axis_unit: Dictionary = {}
	for unit: Dictionary in game.state.units.values():
		if unit.get("side", "") == "axis" and unit.get("combat", false) \
				and unit.get("hex", "") != "" and str(unit.get("kind", "")) != "aircraft":
			axis_unit = unit
			break
	if not axis_unit.is_empty():
		axis_unit["reserve"] = true
		axis_unit["released"] = false
		axis_unit["disorganized"] = false
		axis_unit["exploit"] = false
		var exploit_rows: Array = game.reserve_release_options(str(axis_unit.hex))
		var found := false
		for row: Dictionary in exploit_rows:
			if str(row.unitId) == str(axis_unit.id):
				found = true
				compare.call(float(row.maMult), 1.0, "斯摩棱斯克运行 · 进击阶段释放预备获全 MA")
		expect.call(found, "斯摩棱斯克运行 · 进击阶段阶段方可释放本方预备")
		var exploit_release: Dictionary = game.release_reserve(str(axis_unit.id))
		expect.call(exploit_release.ok, "斯摩棱斯克运行 · 进击阶段释放本方预备 %s" % exploit_release.get("errorMessage", ""))
		if exploit_release.ok:
			compare.call(game.move_budget(game.state.units[str(axis_unit.id)]),
				float(axis_unit.get("allowance", 0)), "斯摩棱斯克运行 · 进击阶段释放后机动预算为全 MA")


static func _consolidation_unit(game: RefCounted, id: String, definition_id: String, hex: String,
		side: String, steps: int, formation: String) -> Dictionary:
	var definition: Dictionary = game.catalog.groundUnits[definition_id]
	var printed := int(definition.get("steps", {}).get("total", 1))
	var raw: Dictionary = definition.get("factors", {}).get("combat", {})
	var unit := {"id": id, "definitionId": definition_id, "name": str(definition.get("vassalName", id)),
		"side": side, "hex": hex, "kind": "ground" if definition.get("isCombat", true) else "transport",
		"combat": definition.get("isCombat", true), "attackCapable": definition.get("attackCapable", false),
		"bracketed": definition.get("attackValueBracketed", false), "mode": "combat", "moveMode": false,
		"reserve": false, "fueled": false, "formation": formation,
		"ability": definition.get("specialized", []), "abilities": definition.get("specialAbilities", []),
		"printedRe": float(definition.get("reSize", 0)), "printedSteps": printed, "steps": steps,
		"stepsLost": printed - steps, "allowance": float(raw.get("ma", 0)),
		"mobility": definition.get("mobilityByFace", {}).get("combat", "leg"),
		"transportPoints": int(definition.get("noncombatDetails", {}).get("transport", 0)), "cargo": 0}
	game.state.units[id] = unit
	return unit


static func _consolidation_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 剧本1可开局供整编验证")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.setupConfirmed = ["axis", "soviet"]
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "soviet"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.deadPile = []
	game.state.dumps.clear()
	game.state.markers.clear()
	for id: String in game.state.units.keys().duplicate():
		game.state.units.erase(id)
	# 13.9-1 同格两支多军力坦克师合并。
	var u1 := _consolidation_unit(game, "test-cu1", "su-armor_tk-ru-13-tk-div", "19.27", "soviet", 2, "13 Tk Div")
	var u2 := _consolidation_unit(game, "test-cu2", "su-armor_tk-ru-14-tk-div", "19.27", "soviet", 1, "14 Tk Div")
	var listed: Dictionary = game.consolidation_options(u1.id)
	expect.call(listed.ok and (listed.value.options as Array).any(
		func(row: Dictionary) -> bool: return str(row.get("removeId", "")) == u2.id),
		"斯摩棱斯克运行 · 整编选项列出同格多军力伙伴")
	var merged: Dictionary = game.consolidate(u1.id, u2.id)
	expect.call(merged.ok, "斯摩棱斯克运行 · 13.9-1 同格多军力合并落盘 %s" % merged.get("errorMessage", ""))
	if merged.ok:
		compare.call(int(game.state.units[u1.id].steps), 3, "斯摩棱斯克运行 · 合并后步数 = 2+1")
		compare.call(int(game.state.units[u1.id].stepsLost), 0, "斯摩棱斯克运行 · 合并后 stepsLost 归零")
		compare.call(game.state.units.has(u2.id), false, "斯摩棱斯克运行 · 被并入单位移出盘面")
	# 非本方增援阶段拒绝。
	game.state.phase = Phase.MOVEMENT
	var early: Dictionary = game.consolidate("test-cu1", "")
	expect.call(not early.ok, "斯摩棱斯克运行 · 非增援阶段多军力合并被拒")
	game.state.phase = Phase.REINFORCEMENT
	# 13.9-3 独立单位并入死亡堆里的编队。
	var ind := _consolidation_unit(game, "test-ci", "su-armor_tk-ru-48-tk-div", "19.28", "soviet", 1, "")
	game.state.deadPile.append({"side": "soviet", "kind": "formation-part",
		"unitId": "su-armor_tk-ru-48-tk-div", "definitionId": "su-armor_tk-ru-48-tk-div",
		"formation": "48 Tk Div", "name": "Ru 48 Tk Div"})
	var absorbed: Dictionary = game.consolidate(ind.id, "", 0)
	expect.call(absorbed.ok, "斯摩棱斯克运行 · 13.9-3 独立单位并入编队 %s" % absorbed.get("errorMessage", ""))
	if absorbed.ok:
		compare.call(str(absorbed.value.kind), "independent-into-formation", "斯摩棱斯克运行 · 判为独立并入编队")
		compare.call(str(game.state.units[ind.id].formation), "48 Tk Div", "斯摩棱斯克运行 · 并入后带编队番号")
		compare.call(game.state.deadPile.is_empty(), true, "斯摩棱斯克运行 · 死亡堆条目被换出")
	# 13.9-2 编队单位与死亡堆另一编队对等单位互换。
	var member := _consolidation_unit(game, "test-cm", "su-armor_tk-ru-48-tk-div", "19.28", "soviet", 2, "48 Tk Div")
	game.state.deadPile.append({"side": "soviet", "kind": "formation-part",
		"unitId": "su-armor_tk-ru-48-tk-div", "definitionId": "su-armor_tk-ru-48-tk-div",
		"formation": "50 Tk Div", "name": "Ru 50 Tk Div"})
	var exchange: Dictionary = game.consolidate(member.id, "", 0)
	expect.call(exchange.ok, "斯摩棱斯克运行 · 13.9-2 编队与死亡堆对等单位互换 %s" % exchange.get("errorMessage", ""))
	if exchange.ok:
		compare.call(str(exchange.value.kind), "formation-exchange", "斯摩棱斯克运行 · 判为编队互换")
		compare.call(str(game.state.units[member.id].formation), "50 Tk Div", "斯摩棱斯克运行 · 换成另一编队身份")
		compare.call(int(game.state.units[member.id].steps), 2, "斯摩棱斯克运行 · 互换后按替换单位满步")
	# 专规 3.3d：轴心多单位编队禁用整编；无编队轴心单位仍可合并。
	game.state.phasing = "axis"
	var a1 := _consolidation_unit(game, "test-ca1", "ax-infantry-ge-5-inf-div", "05.27", "axis", 2, "5 Inf Div")
	var a2 := _consolidation_unit(game, "test-ca2", "ax-infantry-ge-6-inf-div", "05.27", "axis", 1, "6 Inf Div")
	var vetoed: Dictionary = game.consolidate(a1.id, a2.id)
	expect.call(not vetoed.ok and vetoed.get("errorCode", "") == "action:consolidate-veto",
		"斯摩棱斯克运行 · 专规 3.3d 轴心多单位编队不得整编")
	if not vetoed.ok:
		compare.call(str(vetoed.errorMessage), "专规 3.3d：轴心国多单位编队不得整编", "斯摩棱斯克运行 · 3.3d 拒绝文案")
	a1["formation"] = ""
	a2["formation"] = ""
	var allowed: Dictionary = game.consolidate(a1.id, a2.id)
	expect.call(allowed.ok and int(game.state.units[a1.id].steps) == 3, "斯摩棱斯克运行 · 轴心无编队单位仍可合并")
	# 13.9-4 减损飞机任何阶段合并（由阶段玩家执行）。
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "soviet"
	var plane_a := {"id": "test-cp1", "definitionId": "su-aircraft-ru-pe-2", "name": "Ru Pe.2",
		"kind": "aircraft", "side": "soviet", "hex": "19.27", "box": "", "active": true, "steps": 1, "stepsLost": 1}
	var plane_b := plane_a.duplicate(true)
	plane_b["id"] = "test-cp2"
	game.state.units[plane_a.id] = plane_a
	game.state.units[plane_b.id] = plane_b
	var air: Dictionary = game.consolidate(plane_a.id, plane_b.id)
	expect.call(air.ok, "斯摩棱斯克运行 · 13.9-4 移动阶段可合并两架减损同型飞机 %s" % air.get("errorMessage", ""))
	if air.ok:
		compare.call(str(air.value.kind), "aircraft", "斯摩棱斯克运行 · 判为飞机合并")
		compare.call(int(game.state.units[plane_a.id].steps), 2, "斯摩棱斯克运行 · 飞机恢复满步")
		compare.call(game.state.units.has(plane_b.id), false, "斯摩棱斯克运行 · 另一架飞机移除")
	for key: String in ["test-cu1", "test-ci", "test-cm", "test-ca1", "test-cp1"]:
		game.state.units.erase(key)


static func _test_tp(game: RefCounted, id: String, definition_id: String, hex: String, side: String) -> Dictionary:
	var definition: Dictionary = game.catalog.groundUnits[definition_id]
	var kind := "wagon" if str(definition.get("noncombatKind", "")) == "transport_point" \
		and definition.get("mobilityByFace", {}).get("combat", "") == "leg" else "truck"
	if str(definition.get("noncombatKind", "")) == "organic_truck":
		kind = "truck"
	var unit := {"id": id, "definitionId": definition_id, "name": str(definition.get("vassalName", id)),
		"kind": "transport", "side": side, "hex": hex,
		"transportPoints": int(definition.get("noncombatDetails", {}).get("transport", 1)), "cargo": 0,
		"allowance": float(definition.get("factors", {}).get("combat", {}).get("ma", 45)),
		"mobility": definition.get("mobilityByFace", {}).get("combat", "wheel"),
		"transportKind": kind, "combat": false, "fueled": true, "mode": "combat"}
	game.state.units[id] = unit
	return unit


static func _logistics_rail(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 剧本1可开局供后勤铁路验证")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.spent = {}
	game.state.outcome = ""
	# 初设：延补队进补给网络；运输点带定义且马车 MA=10。
	expect.call(not game.state.convertedRailEdges.is_empty(), "斯摩棱斯克运行 · 剧本1已换轨走廊从初设落边")
	var initial_extenders: Array = game.state.units.values().filter(
		func(unit: Dictionary) -> bool: return game.is_extender(unit))
	expect.call(not initial_extenders.is_empty(), "斯摩棱斯克运行 · 剧本初设含延补队算子")
	var network: RefCounted = game.board.supply_network(game.state, "axis")
	expect.call(network != null, "斯摩棱斯克运行 · 初设延补队可进补给网络")
	var wagon_tp: Dictionary = game.state.units.get("transport-4", {})
	expect.call(not wagon_tp.is_empty() and wagon_tp.get("definitionId", "") != ""
		and float(wagon_tp.get("allowance", 0.0)) == 10.0,
		"斯摩棱斯克运行 · 初设马车运输点带定义且 MA=10")
	# 装载：同格补给站，付 10% 印值 MA，货载 4T/点。
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 20}
	var t3 := _test_tp(game, "test-t3", "ax-transport-truck-3", "05.27", "axis")
	game.state.units.erase("transport-4")
	game.state.units[t3.id] = t3
	var loaded_tp: Dictionary = game.transport_load(t3.id)
	expect.call(loaded_tp.ok and int(loaded_tp.value.loaded) == 12 and int(loaded_tp.value.mp) == 5,
		"斯摩棱斯克运行 · 运输点装载 12T 付 5MP")
	compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 8, "斯摩棱斯克运行 · 装载从同格补给站扣 T")
	expect.call(not game.transport_load(t3.id).ok, "斯摩棱斯克运行 · 满载拒绝再装")
	# 卸载到空军基地格（19.28）。
	game.state.airBases.append({"side": "axis", "kind": "hex", "hex": "02.02", "level": 1})
	t3.hex = "02.02"
	var unloaded_tp: Dictionary = game.transport_unload(t3.id)
	expect.call(unloaded_tp.ok and int(unloaded_tp.value.unloaded) == 12, "斯摩棱斯克运行 · 空军基地格可卸载")
	expect.call(game._dumps_at("02.02", "axis").size() == 1, "斯摩棱斯克运行 · 卸载生成同格补给站")
	# 合并/拆分守恒。
	var m3 := _test_tp(game, "test-m3", "ax-transport-truck-3", "02.02", "axis")
	var m2 := _test_tp(game, "test-m2", "ax-transport-truck-2", "02.02", "axis")
	m3.cargo = 8
	var merged: Dictionary = game.transport_merge(m3.id)
	expect.call(merged.ok and int(game.state.units[m3.id].transportPoints) == 5
		and int(game.state.units[m3.id].cargo) == 8 and not game.state.units.has(m2.id),
		"斯摩棱斯克运行 · 同格同型运输点合并为 5 点")
	var split: Dictionary = game.transport_split(m3.id)
	expect.call(split.ok and int(game.state.units[m3.id].transportPoints) == 4
		and int(game.state.units[str(split.value.newId)].transportPoints) == 1
		and int(game.state.units[m3.id].cargo) + int(game.state.units[str(split.value.newId)].cargo) == 8,
		"斯摩棱斯克运行 · 运输点拆分点数与货载守恒")
	# 延补队：5 点空载转为延补队，半额 MA；翻回恢复原面额。
	var e3 := _test_tp(game, "test-e3", "ax-transport-truck-3", "02.02", "axis")
	var e2 := _test_tp(game, "test-e2", "ax-transport-truck-2", "02.02", "axis")
	var formed: Dictionary = game.convert_extenders([e3.id, e2.id])
	expect.call(formed.ok and game.state.units.has(str(formed.value.unitId)), "斯摩棱斯克运行 · 5 点运输点数组成延补队")
	if formed.ok:
		var extender: Dictionary = game.state.units[str(formed.value.unitId)]
		compare.call(float(extender.allowance), 20.0, "斯摩棱斯克运行 · 卡车延补队印值 MA=20")
		compare.call(float(game.state.spent[str(formed.value.unitId)]), 10.0, "斯摩棱斯克运行 · 转延补队付半额 MA")
		game.state.spent.erase(extender.id)
		var flipped: Dictionary = game.split_extender(extender.id)
		expect.call(flipped.ok and game.state.units[str(flipped.value.unitIds[0])].transportPoints == 3
			and game.state.units[str(flipped.value.unitIds[1])].transportPoints == 2,
			"斯摩棱斯克运行 · 延补队翻回原 3+2 运输点数")
	# 铁路运输：清空敌军后全图标轨，05.27→02.02。
	for id: String in game.state.units.keys().duplicate():
		game.state.units.erase(id)
	game.state.dumps.clear()
	game.state.markers.clear()
	for key: String in game.board.edges:
		if game.board.edges[key].get("rail", false):
			game.state.convertedRailEdges[key] = true
	game.state.railCapRemaining["axis"] = 5.0
	var r3 := _test_tp(game, "test-r3", "ax-transport-truck-3", "05.27", "axis")
	var rail_move: Dictionary = game.rail_transport(r3.id, "19.28")
	expect.call(rail_move.ok, "斯摩棱斯克运行 · 标轨铁路运输 05.27→19.28 %s" % rail_move.get("errorMessage", ""))
	if rail_move.ok:
		compare.call(str(game.state.units[r3.id].hex), "19.28", "斯摩棱斯克运行 · 铁路运输实际落位")
		compare.call(float(game.state.railCapRemaining["axis"]), 2.0, "斯摩棱斯克运行 · 3 点运输点耗 3 铁路运力")
		compare.call(float(game.state.spent[r3.id]), float(r3.allowance), "斯摩棱斯克运行 · 铁路卸货后不可再移动")
	expect.call(not game.rail_transport(r3.id, "01.03").ok, "斯摩棱斯克运行 · 非卸货城市拒绝铁路运输")
	# 轨距转换：铁路修理单位进入铁路格自动换轨，受每阶段 min(4, MA) 限额。
	game.state.convertedRailEdges.clear()
	game.state.railConvertedThisPhase = {"axis": 0, "soviet": 0}
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 0}
	var rr := _test_tp(game, "test-rr", "ax-transport-truck-1", "05.27", "axis")
	rr["kind"] = "ground"
	rr["combat"] = true
	rr["mode"] = "combat"
	rr["ability"] = ["rail_repair"]
	rr["allowance"] = 4.0
	game.state.spent.erase(rr.id)
	var converted: Dictionary = game.rail_repair_auto_convert(rr, "05.27")
	expect.call(converted.ok and int(game.state.railConvertedThisPhase["axis"]) > 0,
		"斯摩棱斯克运行 · 铁路修理单位自动换轨成功 %s" % converted.get("errorMessage", ""))
	expect.call(not game.rail_repair_auto_convert(rr, "05.27").ok, "斯摩棱斯克运行 · 已是本方轨距时不重复换轨")
	# 13.3f-B 自动换轨：铁路修理单位普通移动进入相邻铁路格时自动转换，无需手动命令。
	game.state.convertedRailEdges.clear()
	game.state.railConvertedThisPhase = {"axis": 0, "soviet": 0}
	game.state.railConvertedByUnitThisPhase = {}
	game.state.convertedRailHexesThisPhase = []
	game.state.railRepairLeapfrog = {}
	game.state.stopped = {}
	rr["mode"] = "combat"
	rr["moveMode"] = false
	game.state.spent.erase(rr.id)
	var rail_neighbor := ""
	for raw_next: Variant in game.board.neighbors_of("05.27"):
		var next := str(raw_next)
		if game.board.edge_of("05.27", next).get("rail", false):
			rail_neighbor = next
			break
	expect.call(rail_neighbor != "", "斯摩棱斯克运行 · 05.27 存在相邻铁路格供自动换轨验证")
	if rail_neighbor != "":
		var auto_moved: Dictionary = game.move_unit(rr.id, rail_neighbor)
		expect.call(auto_moved.ok, "斯摩棱斯克运行 · 铁路修理单位普通移动进入铁路格 %s" % auto_moved.get("errorMessage", ""))
		if auto_moved.ok:
			compare.call(str(game.state.units[rr.id].hex), rail_neighbor, "斯摩棱斯克运行 · 自动换轨后正常落位")
			expect.call(not (game.state.convertedRailEdges as Dictionary).is_empty()
				and int(game.state.railConvertedByUnitThisPhase.get(rr.id, 0)) >= 1
				and not (game.state.convertedRailHexesThisPhase as Array).is_empty(),
				"斯摩棱斯克运行 · 普通移动进入铁路格自动换轨并记单位/格账")
			compare.call(game.state.railRepairLeapfrog.has(rr.id), false, "斯摩棱斯克运行 · 普通移动换轨不触发 13.3g-A 接力限制")
		if not game.state.moving.is_empty():
			expect.call(game.StackMovement.finish(game).ok, "铁路修理单位结束移动")
		game.state.units.erase(rr.id)
		var left_movement: Dictionary = game.advance()
		expect.call(left_movement.ok, "斯摩棱斯克运行 · 清空单位后可离开移动阶段验证换轨账清零")
		if left_movement.ok:
			compare.call(int(game.state.railConvertedThisPhase.get("axis", -1)), 0, "斯摩棱斯克运行 · 换阶段清零换轨额度")
			compare.call((game.state.convertedRailHexesThisPhase as Array).is_empty(), true, "斯摩棱斯克运行 · 换阶段清空已换轨格账")
			compare.call((game.state.railRepairLeapfrog as Dictionary).is_empty(), true, "斯摩棱斯克运行 · 换阶段清空接力标记")


static func _rail_heads(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 剧本1可开局供铁路端头验证")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.setupConfirmed = ["axis", "soviet"]
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	compare.call(game.state.railHeads, ["02.02"], "斯摩棱斯克运行 · 初设按已换轨走廊推导端头 02.02")
	for id: String in game.state.units.keys().duplicate():
		game.state.units.erase(id)
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.stopped = {}
	var rr := _test_tp(game, "test-rh", "ax-transport-truck-1", "02.02", "axis")
	rr["kind"] = "ground"
	rr["combat"] = true
	rr["mode"] = "combat"
	rr["moveMode"] = false
	rr["mobility"] = "leg"
	rr["ability"] = ["rail_repair"]
	rr["allowance"] = 4.0
	rr.erase("transportPoints")
	rr.erase("transportKind")
	var moved: Dictionary = game.move_unit(rr.id, "03.02")
	expect.call(moved.ok, "斯摩棱斯克运行 · 工兵普通移动进入 03.02 自动换轨 %s" % moved.get("errorMessage", ""))
	if moved.ok:
		compare.call(str(game.state.units[rr.id].hex), "03.02", "斯摩棱斯克运行 · 工兵推进到 03.02")
		compare.call(game.state.railHeads, ["03.01"], "斯摩棱斯克运行 · 换轨推进后铁路端头由 02.02 前移到 03.01")
		compare.call(ActionSupport.detrainable(game._action_context(), "03.01"), true,
			"斯摩棱斯克运行 · 新端头 03.01 可火车卸货")


static func _forced_supply(expect: Callable, compare: Callable) -> void:
	var game: RefCounted = Match.start(2).value
	game.advance()
	game.advance()
	game.board.supply_sources = {"axisLive": [], "sovietLive": []}
	var stock := Supply.groups(game)
	expect.call(not stock.is_empty() and not game.advance().ok, "斯摩棱斯克运行 · 有未处理的断补单位时锁阶段")
	if stock.is_empty():
		return
	var row: Dictionary = stock[0]
	expect.call(row.has("unitIds"), "斯摩棱斯克运行 · 断补堆叠列出可选处置")
	expect.call(Supply.choose(game, row.hex, "").ok, "斯摩棱斯克运行 · 使用通规损耗表")
	if game.state.pending.get("kind") == "attrition":
		expect.call(not Supply.assign(game, {}).ok, "斯摩棱斯克运行 · 截止非法的损耗分配")
		_assign_loss(game, expect)
	compare.call(game.state.supplyDecisions.get(row.hex), "cut", "斯摩棱斯克运行 · 断补堆叠只结算一次")
	expect.call(not Supply.choose(game, row.hex, "").ok, "斯摩棱斯克运行 · 不可重掷既有断补结果")


static func _assign_loss(game: RefCounted, expect: Callable) -> void:
	var pending: Dictionary = game.state.pending
	var loss: int = pending.losses
	var allocation := {}
	for id: String in pending.units:
		var take := mini(loss, int(game.state.units[id].steps))
		allocation[id] = take
		loss -= take
	expect.call(Supply.assign(game, allocation).ok, "斯摩棱斯克运行 · 断补步损落实到单位")


static func _combat(game: RefCounted, motor: Dictionary, expect: Callable, compare: Callable) -> void:
	## 独立布置一手近城战斗，供结算、扣款和结果窗状态检查。
	motor.hex = "19.29"
	game.state.dumps["axis:hex:19.29"] = {"side": "axis", "location": "hex", "hex": "19.29", "tokens": 10}
	var declaration := LandCombat.declare(game, [motor.id], "19.28")
	expect.call(declaration.ok, "斯摩棱斯克运行 · 选择相邻守军宣布战斗 %s" % declaration.get("errorMessage", ""))
	if not declaration.ok:
		return
	var plan: Dictionary = declaration.value
	var roll := LandCombat.roll(game, [motor.id], "19.28", "axis:hex:19.29", "", motor.id, plan.defenders[0].id)
	expect.call(roll.ok, "斯摩棱斯克运行 · 真实骰流与通规 CRT %s" % roll.get("errorMessage", ""))
	if not roll.ok:
		return
	compare.call(game.state.dumps["axis:hex:19.29"].tokens, 9, "斯摩棱斯克运行 · 战斗补给扣一次")
	expect.call(not game.advance().ok, "斯摩棱斯克运行 · 待决战果锁定阶段")
	var report: Dictionary = game.state.pending
	var a: int = mini(int(report.attacker.option), maxi(0, int(motor.steps) - int(report.attacker.loss)))
	var steps := 0
	for unit: Dictionary in plan.defenders:
		steps += int(unit.steps)
	var d := mini(int(report.defender.option), maxi(0, steps - int(report.defender.loss)))
	expect.call(LandCombat.settle(game, a, d).ok, "斯摩棱斯克运行 · 应用 CRT 强制损失与选项")
	if game.state.pending.has("advance"):
		expect.call(LandCombat.advance_after_combat(game, [game.state.pending.advance[0]]).ok,
			"斯摩棱斯克运行 · 可在敌军腾空后推进")


static func _supply_unit(id: String, hex: String) -> Dictionary:
	return {"id": id, "definitionId": "ax-motorized-ge-900-mot-inf-bde", "name": id,
		"kind": "ground", "side": "axis", "hex": hex, "combat": true, "attackCapable": true,
		"mode": "combat", "moveMode": false, "fueled": true, "disorganized": false,
		"allowance": 3.0, "mobility": "leg", "printedRe": 1.0, "printedSteps": 1, "steps": 1,
		"stepsLost": 0, "ability": [], "abilities": [], "formation": ""}


static func _supply_recovery_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(2)
	expect.call(loaded.ok, "斯摩棱斯克运行 · 补给恢复验证可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.SUPPLY
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.units.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state["supplyCaches"] = {"axis": 0, "soviet": 0}
	game.state["supplyDecisions"] = {}
	game.state["forageUnits"] = {}
	game.state["foragedHqs"] = {}
	game.state["supplyFedUnits"] = {}
	game.state["supplyFedReBySource"] = {}
	game.state["supplyRecovery"] = {}
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 8}
	var r1 := _supply_unit("test-r1", "05.27")
	r1["internalStocks"] = "exhausted"
	game.state.units["test-r1"] = r1
	game.state.units["test-u1"] = _supply_unit("test-u1", "02.27")
	game.state.units["test-u2"] = _supply_unit("test-u2", "02.27")
	Supply.open(game)
	compare.call(game.state.get("supplyRecoveryDone", true), false,
		"斯摩棱斯克运行 · 补给阶段开启检测到待恢复储备单位")
	var duties := Supply.recovery_duties(game)
	compare.call(duties.size(), 1, "斯摩棱斯克运行 · 待恢复单位清单")
	if not duties.is_empty():
		compare.call(str(duties[0].unitId), "test-r1", "斯摩棱斯克运行 · 待恢复单位为耗尽储备单位")
		compare.call(int(duties[0].fullCost), 4, "斯摩棱斯克运行 · Exhausted 1RE 恢复成本 4T")
		expect.call(bool(duties[0].canDraw), "斯摩棱斯克运行 · 同格补给站可作为恢复来源")
	var recovered := Supply.recover(game)
	expect.call(recovered.ok, "斯摩棱斯克运行 · 结算部队储备恢复 %s" % recovered.get("errorMessage", ""))
	if recovered.ok:
		compare.call(int(game.state.supplyRecovery.spentT), 4, "斯摩棱斯克运行 · 恢复实耗 4T")
		compare.call(int(game.state.supplyRecovery.wastedT), 0, "斯摩棱斯克运行 · 足额恢复无浪费")
		compare.call((game.state.supplyRecovery.recoveries as Array).size(), 1, "斯摩棱斯克运行 · 恢复行数")
		compare.call(game.state.units["test-r1"].has("internalStocks"), false,
			"斯摩棱斯克运行 · 恢复就绪后清除储备不足档位")
		compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 4, "斯摩棱斯克运行 · 恢复从补给站扣 T")
		compare.call(game.state.get("supplyRecoveryDone", false), true, "斯摩棱斯克运行 · 恢复结算落盘")
	expect.call(Supply.recover(game).get("errorCode", "") == "smolensk:supply-recovery-done",
		"斯摩棱斯克运行 · 本阶段不可重复结算储备恢复")
	var assessed := Supply.assess(game)
	var by_id := {}
	for row: Dictionary in assessed:
		by_id[str(row.unitId)] = row
	expect.call(by_id.has("test-r1") and str(by_id["test-r1"].status) == "inSupply"
		and str(by_id["test-r1"].level) == "ready", "斯摩棱斯克运行 · 评估：追溯内单位有补给")
	expect.call(by_id.has("test-u1") and str(by_id["test-u1"].status) == "canEatOffTheMap"
		and bool(by_id["test-u1"].trace) == false,
		"斯摩棱斯克运行 · 评估：断线但可吃地图单位单列")
	expect.call((by_id.get("test-u1", {}).get("sources", []) as Array).has("axis:hex:05.27"),
		"斯摩棱斯克运行 · 评估：带可用补给来源")
	var groups := Supply.groups(game)
	var b_row := {}
	for row: Dictionary in groups:
		if str(row.get("hex", "")) == "02.27":
			b_row = row
	expect.call(not b_row.is_empty() and (b_row.get("unitIds", []) as Array).has("test-u1")
		and (b_row.get("unitIds", []) as Array).has("test-u2"),
		"斯摩棱斯克运行 · 断线堆叠列入待处置组")
	expect.call(not b_row.is_empty() and float(b_row.get("equivalents", 0.0)) == 2.0
		and int(b_row.get("cost", 0)) == 1,
		"斯摩棱斯克运行 · 整堆吃地图 2RE 记 1T 成本")
	expect.call(not b_row.is_empty() and not Supply.eat(game, ["test-r1"], "axis:hex:05.27").ok,
		"斯摩棱斯克运行 · 有补给线的单位不能吃地图")
	var eaten := Supply.eat(game, ["test-u1"], "axis:hex:05.27")
	expect.call(eaten.ok, "斯摩棱斯克运行 · 逐单位吃地图供养 %s" % eaten.get("errorMessage", ""))
	if eaten.ok:
		compare.call(int(eaten.value.costT), 1, "斯摩棱斯克运行 · 首个 1RE 单位吃地图耗 1T")
		compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 3, "斯摩棱斯克运行 · 吃地图从补给站扣 T")
		compare.call(str(game.state.supplyFedUnits.get("test-u1", "")), "axis:hex:05.27",
			"斯摩棱斯克运行 · 记录被供养单位与其来源")
		compare.call(game.state.supplyDecisions.has("02.27"), false,
			"斯摩棱斯克运行 · 堆叠未全喂时不改写格裁定")
	var second := Supply.eat(game, ["test-u2"], "axis:hex:05.27")
	expect.call(second.ok, "斯摩棱斯克运行 · 同来源补喂第二名单位 %s" % second.get("errorMessage", ""))
	if second.ok:
		compare.call(int(second.value.costT), 0, "斯摩棱斯克运行 · 同来源 2RE 合并只收 1T 无零头再扣")
		compare.call(int(game.state.dumps["axis:hex:05.27"].tokens), 3, "斯摩棱斯克运行 · 零头合并后不再扣 T")
		compare.call(float(game.state.supplyFedReBySource.get("axis:hex:05.27", 0.0)), 2.0,
			"斯摩棱斯克运行 · 同来源累计已供养 RE=2")
		compare.call(str(game.state.supplyDecisions.get("02.27", "")), "fed",
			"斯摩棱斯克运行 · 整堆喂完标返回补给")
	expect.call(Supply.eat(game, ["test-u1"], "axis:hex:05.27").get("errorCode", "") == "smolensk:supply-eat-unit",
		"斯摩棱斯克运行 · 已供养单位不可重复吃地图")
	game.state.units["test-u3"] = _supply_unit("test-u3", "03.28")
	game.state.dumps["axis:hex:05.27"]["tokens"] = 0
	expect.call(Supply.eat(game, ["test-u3"], "axis:hex:05.27").get("errorCode", "") == "smolensk:supply-source",
		"斯摩棱斯克运行 · 来源 T 不足拒绝吃地图")
	game.state.units.erase("test-u3")
	var assessed_after := Supply.assess(game)
	for row: Dictionary in assessed_after:
		if str(row.unitId) == "test-u1":
			compare.call(str(row.status), "inSupply", "斯摩棱斯克运行 · 吃地图后评估返回补给")
			compare.call(str(row.fedBy), "axis:hex:05.27", "斯摩棱斯克运行 · 评估带供养来源")
	var left: Dictionary = game.advance()
	expect.call(left.ok and game.state.phase != Phase.SUPPLY, "斯摩棱斯克运行 · 处理后离开补给阶段 %s" % left.get("errorMessage", ""))


static func _extender_collapse_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(2)
	expect.call(loaded.ok, "斯摩棱斯克运行 · 延补队崩溃验证可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.units.clear()
	game.state.dumps.clear()
	game.state.markers.clear()
	game.state.spent = {}
	game.state["stopped"] = {}
	game.state.dumps["axis:hex:05.27"] = {"side": "axis", "location": "hex", "hex": "05.27", "tokens": 10}
	_test_tp(game, "test-e-3", "ax-transport-truck-3", "05.27", "axis")
	_test_tp(game, "test-e-2", "ax-transport-truck-2", "05.27", "axis")
	var formed: Dictionary = game.convert_extenders(["test-e-3", "test-e-2"])
	expect.call(formed.ok, "斯摩棱斯克运行 · 5 点运输点组成延补队 %s" % formed.get("errorMessage", ""))
	if not formed.ok:
		return
	var ext_id := str(formed.value.unitId)
	var extender: Dictionary = game.state.units[ext_id]
	expect.call(game.is_extender(extender), "斯摩棱斯克运行 · 新算子识别为延补队")
	var bad_target: Dictionary = game.collapse_extender(ext_id, "99.99")
	compare.call(str(bad_target.get("errorCode", "")), "action:extender-collapse-target",
		"斯摩棱斯克运行 · 非法崩溃落点被拒绝")
	expect.call(game.state.units.has(ext_id), "斯摩棱斯克运行 · 非法落点不改盘面")
	var rng_before: Dictionary = game.state.rng.duplicate(true)
	var displaced: Dictionary = game.collapse_extender(ext_id, "")
	expect.call(displaced.ok, "斯摩棱斯克运行 · 延补队崩溃有落点位移 %s" % displaced.get("errorMessage", ""))
	if displaced.ok:
		compare.call(bool(displaced.value.captureCheckRequired), false, "斯摩棱斯克运行 · 有合法落点无须 9.14c 夺取")
		var dest := str(displaced.value.hex)
		expect.call(dest != "" and dest != "05.27", "斯摩棱斯克运行 · 崩溃位移到其他有补给格")
		expect.call(not game.state.units.has(ext_id), "斯摩棱斯克运行 · 崩溃后移除延补队算子")
		var total_points := 0
		var all_at_dest := true
		for unit: Dictionary in game.state.units.values():
			if str(unit.get("side", "")) == "axis" and str(unit.get("transportKind", "")) == "truck":
				total_points += int(unit.get("transportPoints", 0))
				all_at_dest = all_at_dest and str(unit.get("hex", "")) == dest
		compare.call(total_points, 5, "斯摩棱斯克运行 · 崩溃翻回 5 点运输点数")
		expect.call(all_at_dest, "斯摩棱斯克运行 · 翻回运输点数落在合法落点")
		compare.call(game.state.rng, rng_before, "斯摩棱斯克运行 · 有落点崩溃不掷夺取骰")
		compare.call(game.state.has("extenderCollapse"), false, "斯摩棱斯克运行 · 有落点不写原地崩溃记录")
		compare.call((game.state.spent as Dictionary).is_empty(), true, "斯摩棱斯克运行 · 崩溃翻面零 MP 代价")
	# 无合法落点：清空补给源，重造第二支延补队。
	game.state.units.clear()
	game.state.dumps.clear()
	game.state["stopped"] = {}
	game.state.spent = {}
	_test_tp(game, "test-e-5", "ax-transport-truck-3", "05.27", "axis")
	_test_tp(game, "test-e-4", "ax-transport-truck-2", "05.27", "axis")
	var second: Dictionary = game.convert_extenders(["test-e-5", "test-e-4"])
	expect.call(second.ok, "斯摩棱斯克运行 · 无补给源前仍可组成第二支延补队")
	if not second.ok:
		return
	var ext2 := str(second.value.unitId)
	# 将该延补队置于远离轴心追溯网的格，模拟补给线被切断后 9.14d 无合法落点。
	game.state.units[ext2]["hex"] = "62.35"
	game.state.rng = {"seed": 7, "state": 7, "drawCount": 0}
	var expected_draw := Rng.roll_die(game.state.rng.duplicate(true))
	var expected_die := int(expected_draw.value.value)
	var expected_rng: Dictionary = expected_draw.value.rng
	var expected_captured := Capture.transport_taken(5, Capture.transport_class(20.0), expected_die)
	var fallback: Dictionary = game.collapse_extender(ext2, "")
	expect.call(fallback.ok, "斯摩棱斯克运行 · 无合法落点走 9.14c 原地崩溃 %s" % fallback.get("errorMessage", ""))
	if fallback.ok:
		compare.call(bool(fallback.value.captureCheckRequired), true, "斯摩棱斯克运行 · 无落点要求夺取判定")
		compare.call(game.state.rng, expected_rng, "斯摩棱斯克运行 · 原地崩溃按骰流推进 rng")
		var record: Dictionary = game.state.get("extenderCollapse", {})
		compare.call(record, {"unitId": ext2, "hex": "62.35", "dice": expected_die,
			"capturedPoints": expected_captured, "capturingSide": "soviet"},
			"斯摩棱斯克运行 · 原地崩溃记录写盘")
		expect.call(not game.state.units.has(ext2), "斯摩棱斯克运行 · 原地崩溃移除延补队")
		var axis_points := 0
		var soviet_points := 0
		var stopped_ids: Array = []
		var axis_stopped := false
		for raw_id: Variant in game.state.units:
			var unit: Dictionary = game.state.units[raw_id]
			var is_stopped := (game.state.get("stopped", {}) as Dictionary).has(str(raw_id))
			if str(unit.get("side", "")) == "soviet":
				soviet_points += int(unit.get("transportPoints", 0))
				if is_stopped:
					stopped_ids.append(str(raw_id))
			else:
				axis_points += int(unit.get("transportPoints", 0))
				axis_stopped = axis_stopped or is_stopped
		compare.call(soviet_points, expected_captured, "斯摩棱斯克运行 · 苏军获得夺取点数")
		compare.call(axis_points, 5 - expected_captured, "斯摩棱斯克运行 · 轴心保留剩余点数")
		compare.call(stopped_ids.size(), 1 if expected_captured > 0 else 0,
			"斯摩棱斯克运行 · 被夺运输点标记已停")
		compare.call(axis_stopped, false, "斯摩棱斯克运行 · 未被夺取的轴心点数不标停")


static func _rail_turn_reset_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 剧本1可开局供铁路运力回满验证")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.pending = {}
	game.state.outcome = ""
	game.state.phase = Phase.CLEANUP
	game.state.phasing = "soviet"
	game.state.first = "axis"
	var dates: Array = game.scenario.turnDates
	var boost := "1941-07-19"
	var idx := -1
	for i: int in range(dates.size()):
		if str(dates[i]) >= boost:
			idx = i
			break
	expect.call(idx > 0, "斯摩棱斯克运行 · 剧本1含 1941-07-19 铁路升档回合")
	if idx <= 0:
		return
	game.state.turn = idx
	game.board.date = str(dates[idx - 1])
	game.state.date = game.board.date
	game.state.railCap = {"axis": 0, "soviet": 2}
	game.state.railCapRemaining = {"axis": 0, "soviet": 0}
	game.state["freeRailSpCities"] = {"axis": {"19.28": 1}}
	var advanced: Dictionary = game.advance()
	expect.call(advanced.ok, "斯摩棱斯克运行 · 清理阶段结束推进到次回合 %s" % advanced.get("errorMessage", ""))
	if not advanced.ok:
		return
	compare.call(int(game.state.turn), idx + 1, "斯摩棱斯克运行 · 新回合编号递增")
	compare.call(str(game.board.date), str(dates[idx]), "斯摩棱斯克运行 · 新回合日期取自剧本日期表")
	var cap: Dictionary = game.state.railCap
	compare.call(int(cap.get("axis", 0)), 1, "斯摩棱斯克运行 · 1941-07-19 起轴心铁路容量升至 1")
	compare.call(int(cap.get("soviet", 0)), 3, "斯摩棱斯克运行 · 1941-07-19 起苏军铁路容量升至 3")
	compare.call(float(game.state.railCapRemaining.get("axis", 0.0)), 1.0, "斯摩棱斯克运行 · 回合结束轴心铁路运力按新容量回满")
	compare.call(float(game.state.railCapRemaining.get("soviet", 0.0)), 3.0, "斯摩棱斯克运行 · 回合结束苏军铁路运力按新容量回满")
	expect.call((game.state.get("freeRailSpCities", {}) as Dictionary).is_empty(),
		"斯摩棱斯克运行 · 新回合清空免费铁路城市格使用记录")
	# 只上调不降：剧本高初设（如轴 1）在升档后不被压低；高于升档值也保持。
	game.board.date = "1941-07-19"
	game.state.railCap = {"axis": 2, "soviet": 2}
	game._raise_rail_cap_for_date()
	compare.call(int(game.state.railCap.get("axis", 0)), 2, "斯摩棱斯克运行 · 铁路容量升档不降低已有更高轴心容量")
	compare.call(int(game.state.railCap.get("soviet", 0)), 3, "斯摩棱斯克运行 · 铁路容量升档仍将苏军容量提至 3")


static func _breakdown_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 剧本1可开局供拆分验证")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	compare.call(int((game.state.breakdownPool.get("axis", {}) as Dictionary).get("4", 0)), 28,
		"斯摩棱斯克运行 · 20.0g 轴心 AR4 拆分池初始数量取剧本数据")
	compare.call(int((game.state.breakdownPool.get("soviet", {}) as Dictionary).get("2", 0)), 6,
		"斯摩棱斯克运行 · 20.0g 苏军 AR2 拆分池初始数量取剧本数据")
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.setupConfirmed = ["axis", "soviet"]
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.deadPile = []
	game.state.dumps.clear()
	game.state.markers.clear()
	for id: String in game.state.units.keys().duplicate():
		game.state.units.erase(id)
	var def_id := ""
	for raw_id: Variant in game.catalog.groundUnits.keys():
		var definition: Dictionary = game.catalog.groundUnits[raw_id]
		var factors: Dictionary = definition.get("factors", {}).get("combat", {})
		if str(definition.get("side", "")) == "axis" and bool(definition.get("isCombat", true)) \
				and str(definition.get("classes", {}).get("combatClass", "other")) == "other" \
				and int(definition.get("steps", {}).get("total", 1)) >= 2 and int(factors.get("ar", 0)) == 4:
			def_id = str(raw_id)
			break
	expect.call(def_id != "", "斯摩棱斯克运行 · 数据中存在 AR4 轴心非装甲多军力师供拆分")
	if def_id == "":
		return
	var unit := _consolidation_unit(game, "test-bd1", def_id, "19.27", "axis", 3, "")
	expect.call(game.breakdown_options().is_empty(), "斯摩棱斯克运行 · 20.0 无窗口时不列可拆分单位")
	game._open_breakdown_window("startMove", "axis")
	var options: Array = game.breakdown_options()
	expect.call(options.any(func(row: Dictionary) -> bool: return str(row.id) == unit.id),
		"斯摩棱斯克运行 · 20.0 移动阶段开始列出可拆分单位")
	var made: Dictionary = game.breakdown_create(unit.id)
	expect.call(made.ok, "斯摩棱斯克运行 · 20.0 拆分创建成功 %s" % made.get("errorMessage", ""))
	if made.ok:
		var child_id := str(made.value.created[0]) if made.value.has("created") and not made.value.created.is_empty() else ""
		if child_id == "":
			var meta: Dictionary = made.value.get("result", {})
			if meta.has("created") and not meta.created.is_empty():
				child_id = str(meta.created[0])
		if child_id == "":
			for raw_id: Variant in game.state.units.keys():
				if str(raw_id).begins_with("breakdown:axis:"):
					child_id = str(raw_id)
		compare.call(game.state.units.has(child_id), true, "斯摩棱斯克运行 · 20.0 拆分单位落盘")
		compare.call(int(game.state.breakdownPool.axis["4"]), 27, "斯摩棱斯克运行 · 20.0g 拆分池扣减 1")
		compare.call(int(game.state.units[unit.id].steps), 2, "斯摩棱斯克运行 · 20.0 母单位减 1 点军力")
		expect.call(not game.breakdown_absorb(unit.id, child_id).ok,
			"斯摩棱斯克运行 · 20.0d 非阶段结束窗口不吸收拆分单位")
		game._close_breakdown_window()
		game._open_breakdown_window("segmentEnd", "")
		var absorb_options: Array = game.breakdown_absorb_options(unit.id)
		expect.call(absorb_options.has(child_id), "斯摩棱斯克运行 · 20.0d 同格减损母单位可吸收拆分单位")
		var absorbed: Dictionary = game.breakdown_absorb(unit.id, child_id)
		expect.call(absorbed.ok, "斯摩棱斯克运行 · 20.0d 阶段结束吸收成功 %s" % absorbed.get("errorMessage", ""))
		compare.call(int(game.state.units[unit.id].steps), 3, "斯摩棱斯克运行 · 20.0d 母单位恢复军力")
		compare.call(game.state.units.has(child_id), false, "斯摩棱斯克运行 · 20.0d 拆分单位移除")
		compare.call(int(game.state.breakdownPool.axis["4"]), 28, "斯摩棱斯克运行 · 20.0d 吸收归还池数量")
		compare.call(game.breakdown_absorb(unit.id, child_id).ok, false, "斯摩棱斯克运行 · 20.0d 重复吸收被拒绝")
		game.state["pending"] = {"advance": [unit.id], "hex": "19.27"}
		game._sync_breakdown_window()
		compare.call(str(game._breakdown_window().get("timing", "")), "advanceAfterCombat",
			"斯摩棱斯克运行 · 20.0a 战后推进开启 advanceAfterCombat 窗口")
		compare.call((game._breakdown_window().get("eligible", []) as Array).has(unit.id), true,
			"斯摩棱斯克运行 · 20.0a 战后推进窗口限定推进单位")
		game.state["pending"] = {"kind": "retreat", "unitId": "test-retreat", "hex": "19.27",
			"routes": [], "resolution": {}}
		game.state.units["test-retreat"] = _consolidation_unit(game, "test-retreat", def_id, "19.27", "soviet", 2, "")
		game._sync_breakdown_window()
		compare.call(str(game._breakdown_window().get("timing", "")), "retreatAfterCombat",
			"斯摩棱斯克运行 · 20.0a 战后撤退开启 retreatAfterCombat 窗口")
		compare.call(str(game._breakdown_window().get("side", "")), "soviet",
			"斯摩棱斯克运行 · 20.0a 撤退窗口归撤退方")
		game.state.units.erase("test-retreat")
		game.state["pending"] = {}
		game._sync_breakdown_window()
		compare.call(game._breakdown_window().is_empty(), true,
			"斯摩棱斯克运行 · 20.0a 战斗挂起清空后关闭拆分窗口")
		game._open_breakdown_window("startMove", "axis")
		var made2: Dictionary = game.breakdown_create(unit.id)
		expect.call(made2.ok, "斯摩棱斯克运行 · 20.0a 移动起手再次拆分成功 %s" % made2.get("errorMessage", ""))
		if made2.ok:
			var child2 := str(made2.value.created[0]) if made2.value.has("created") and not made2.value.created.is_empty() else ""
			if child2 == "":
				var meta2: Dictionary = made2.value.get("result", {})
				if meta2.has("created") and not meta2.created.is_empty():
					child2 = str(meta2.created[0])
			if child2 == "":
				for raw_id: Variant in game.state.units.keys():
					if str(raw_id).begins_with("breakdown:axis:"):
						child2 = str(raw_id)
			expect.call(child2 != "", "斯摩棱斯克运行 · 20.0a 起手拆出单位落盘")
			game._close_breakdown_window()
			expect.call(game.breakdown_options().is_empty(), "斯摩棱斯克运行 · 20.0a 移动开始窗口关闭后不再允许拆分")
			game.state.phase = Phase.MOVEMENT
			game.state.phasing = "axis"
			game.state.pending = {}
			game.state.outcome = ""
			game.state.spent = {}

			var blocked_end: Dictionary = game.advance()
			expect.call(not blocked_end.ok and str(blocked_end.get("errorCode", "")) == "smolensk:breakdown-absorb",
				"斯摩棱斯克运行 · 20.0d 阶段末有待吸收拆分时阻止结束阶段")
			compare.call(str(game._breakdown_window().get("timing", "")), "segmentEnd",
				"斯摩棱斯克运行 · 20.0d 吸收阻塞时自动打开阶段末窗口")
			expect.call(game.breakdown_absorb_options(unit.id).has(child2),
				"斯摩棱斯克运行 · 20.0d 阶段末窗口列出同格可吸收拆分单位")
			var absorbed2: Dictionary = game.breakdown_absorb(unit.id, child2)
			expect.call(absorbed2.ok, "斯摩棱斯克运行 · 20.0d 阶段末窗口内吸收成功 %s" % absorbed2.get("errorMessage", ""))
			if absorbed2.ok:
				var after_absorb: Dictionary = game.advance()
				expect.call(str(after_absorb.get("errorCode", "")) != "smolensk:breakdown-absorb",
					"斯摩棱斯克运行 · 20.0d 吸收完成后可离开阶段")


static func _panzer_dg_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "专规 3.4a · 剧本1可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state["panzerDgResolved"] = {}
	game.board.date = "1941-07-15"
	game.state.date = "1941-07-15"
	var picks: Dictionary = {"guderian": "", "hoth": ""}
	for raw_id: Variant in game.catalog.groundUnits.keys():
		var def: Dictionary = game.catalog.groundUnits[raw_id]
		var group := str(def.get("panzerGroup", ""))
		if picks.has(group) and str(picks[group]) == "" and str(def.get("side", "axis")) == "axis":
			picks[group] = str(raw_id)
	expect.call(str(picks["guderian"]) != "" and str(picks["hoth"]) != "",
		"专规 3.4a · 数据含古德里安与霍特装甲集群师级单位")
	if str(picks["guderian"]) == "" or str(picks["hoth"]) == "":
		return
	var area_keys: Array = game.board.area.keys()
	area_keys.sort()
	var hex_a := ""
	var hex_b := ""
	for raw_hex: Variant in area_keys:
		var nbs: Array = game.board.neighbors_of(str(raw_hex))
		if not nbs.is_empty():
			hex_a = str(raw_hex)
			hex_b = str(nbs[0])
			break
	expect.call(hex_b != "", "专规 3.4a · 棋盘存在相邻格")
	if hex_b == "":
		return
	for pair: Array in [["dg-g", "guderian", hex_a], ["dg-h", "hoth", hex_b]]:
		var def_id := str(picks[str(pair[1])])
		game.state.units[str(pair[0])] = {"id": str(pair[0]), "definitionId": def_id,
			"name": str(game.catalog.groundUnits[def_id].get("vassalName", pair[0])), "kind": "ground",
			"side": "axis", "hex": str(pair[2]), "combat": true, "attackCapable": true,
			"mode": "combat", "moveMode": false, "disorganized": false, "steps": 2,
			"printedSteps": 2, "stepsLost": 0, "panzerGroup": str(pair[1])}
	var obligations: Array = game.panzer_dg_obligations()
	compare.call(obligations.size(), 2, "专规 3.4a · 两同集群相邻单位产生两枚 DG 义务")
	for row: Variant in obligations:
		expect.call(row is Dictionary and ((row as Dictionary).get("unitIds", []) as Array).has("dg-g")
			or row is Dictionary and ((row as Dictionary).get("unitIds", []) as Array).has("dg-h"),
			"专规 3.4a · 义务列出命中单位")
	for row: Variant in obligations:
		expect.call(row is Dictionary and str((row as Dictionary).get("group", "")) in ["guderian", "hoth"],
			"专规 3.4a · 义务带装甲集群键")
	var first: Dictionary = game.apply_panzer_dg("dg-g")
	expect.call(first.ok, "专规 3.4a · 对古德里安单位施加 DG %s" % first.get("errorMessage", ""))
	compare.call(bool(game.state.units["dg-g"].get("disorganized", false)), true,
		"专规 3.4a · 目标单位标记 DG")
	compare.call(game.panzer_dg_obligations().size(), 1, "专规 3.4a · 已处理义务不再重复出现")
	var second: Dictionary = game.apply_panzer_dg("dg-h")
	expect.call(second.ok, "专规 3.4a · 对霍特单位施加 DG %s" % second.get("errorMessage", ""))
	compare.call(bool(game.state.units["dg-h"].get("disorganized", false)), true,
		"专规 3.4a · 第二单位同样标记 DG")
	compare.call(game.panzer_dg_obligations().size(), 0, "专规 3.4a · 全部处理完毕无剩余义务")
	game.board.date = "1941-08-19"
	game.state.date = "1941-08-19"
	game.state["panzerDgResolved"] = {}
	compare.call(game.panzer_dg_obligations().size(), 0, "专规 3.4a · 到期后不再产生 DG 义务")


static func _breakout_attempt_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "通规 12.8e · 突围资格需剧本1开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "soviet"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state.control.clear()
	game.state["supplyDecisions"] = {}
	game.state["forageUnits"] = {}
	game.state["supplyFedUnits"] = {}
	for raw_hex: Variant in game.board.area.keys():
		game.state.control[str(raw_hex)] = "axis"
	var isolated := ""
	for raw_hex: Variant in game.board.area.keys():
		var probe := str(raw_hex)
		if not game.board.is_source(probe, "soviet"):
			isolated = probe
			game.state.control[isolated] = "soviet"
			break
	expect.call(isolated != "", "通规 12.8e · 可构造无 trace supply 的苏军单位格")
	if isolated == "":
		return
	game.state.units["bo-oos"] = {"id": "bo-oos", "definitionId": "", "name": "OOS Rifle",
		"kind": "ground", "side": "soviet", "hex": isolated, "combat": true, "attackCapable": true,
		"mode": "combat", "mobility": "leg", "allowance": 4.0, "steps": 4, "printedSteps": 4,
		"stepsLost": 0, "outOfSupply": false}
	game.state.units["bo-enemy"] = {"id": "bo-enemy", "definitionId": "", "name": "Enemy",
		"kind": "ground", "side": "axis", "hex": "01.01", "combat": true, "attackCapable": true,
		"mode": "combat", "mobility": "leg", "allowance": 4.0, "steps": 4, "printedSteps": 4,
		"stepsLost": 0, "outOfSupply": false}
	var eligibility: Dictionary = LandCombat.breakout_eligibility(game, "bo-oos")
	expect.call(eligibility.ok, "通规 12.8e · 斯摩棱斯克运行层可查询突围资格 %s" % eligibility.get("errorMessage", ""))
	if eligibility.ok:
		expect.call(bool(eligibility.value.eligible), "通规 12.8e · 断补首回合苏军战斗单位在实盘可突围")
		compare.call(int(eligibility.value.drm), 1, "通规 12.8e · 实盘断补首回合 DRM +1")
	var wrong_side: Dictionary = LandCombat.breakout_eligibility(game, "bo-enemy")
	expect.call(not wrong_side.ok and str(wrong_side.errorCode) == "series:breakout-side",
		"通规 12.8e · 苏方行动时不能选择轴心单位突围")
	var attempted: Dictionary = LandCombat.breakout(game, "bo-oos")
	expect.call(attempted.ok, "通规 12.8e · 突围命令经会话运行层可结算 %s" % attempted.get("errorMessage", ""))
	if attempted.ok:
		expect.call(not game.state.units.has("bo-oos"), "通规 12.8e · 突围后单位离开盘面（返场池或死亡堆）")


static func _breakout_return_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "通规 12.8e · 剧本1可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.pending = {}
	game.state.outcome = ""
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state.spent = {}
	game.state["panzerDgResolved"] = {}
	game.state.phase = Phase.CLEANUP
	game.state.phasing = "soviet"
	game.state.first = "axis"
	game.state.turn = 2
	game.board.date = str(game.scenario.turnDates[1])
	game.state.date = str(game.scenario.turnDates[1])
	game.state["breakoutDue"] = []
	game.state["breakoutReturns"] = [{"id": "bo-1", "side": "axis", "name": "Breakout Unit",
		"returnTurn": 3, "hex": "", "steps": 3, "printedSteps": 4, "stepsLost": 1,
		"definitionId": "", "kind": "ground", "disorganized": true, "reserve": true,
		"released": false, "mode": "move", "moveMode": true}]
	var advanced: Dictionary = game.advance()
	expect.call(advanced.ok, "通规 12.8e · 清理阶段推进到返场回合 %s" % advanced.get("errorMessage", ""))
	if not advanced.ok:
		return
	compare.call(int(game.state.turn), 3, "通规 12.8e · 回合推进到返场回合")
	compare.call((game.state["breakoutDue"] as Array).size(), 1, "通规 12.8e · 到期突围单位进入待返场池")
	compare.call((game.state["breakoutReturns"] as Array).size(), 0, "通规 12.8e · 已到期条目移出未来池")
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	var candidates: Array = game.breakout_return_candidates("axis")
	expect.call(not candidates.is_empty(), "通规 12.8e · 己方图边提供返场落点候选")
	if candidates.is_empty():
		return
	var blocked: Dictionary = game.advance()
	compare.call(str(blocked.get("errorCode", "")), "smolensk:breakout-return-place",
		"通规 12.8e · 有待返场且候选非空时阻止跳过增援阶段")
	var bad: Dictionary = game.place_breakout_return("bo-1", "00.00")
	expect.call(not bad.ok, "通规 12.8e · 非法/非图边格落位被拒绝")
	var placed: Dictionary = game.place_breakout_return("bo-1", str(candidates[0]))
	expect.call(placed.ok, "通规 12.8e · 落到首个图边候选格 %s" % placed.get("errorMessage", ""))
	if not placed.ok:
		return
	var unit: Dictionary = game.state.units.get("bo-1", {})
	expect.call(not unit.is_empty(), "通规 12.8e · 返场单位回到盘面")
	compare.call(str(unit.get("hex", "")), str(candidates[0]), "通规 12.8e · 落在选定的图边格")
	compare.call(bool(unit.get("disorganized", true)), false, "通规 12.8e · 返场清除 DG")
	compare.call(bool(unit.get("reserve", true)), false, "通规 12.8e · 返场清除预备状态")
	compare.call(int(unit.get("stepsLost", 0)), 1, "通规 12.8e · 保留此前步损")
	compare.call((game.state["breakoutDue"] as Array).size(), 0, "通规 12.8e · 落位后待返场清空")


static func _supply_train_boundary_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "专规补给列车 · 剧本1可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.REINFORCEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state.control.clear()
	game.board.date = "1941-07-08"
	game.state.date = "1941-07-08"
	for raw_hex: Variant in game.board.area.keys():
		game.state.control[str(raw_hex)] = "axis"
	var detrainable: Array = game.detrainable_supply_candidates("axis")
	expect.call(not detrainable.is_empty(), "专规补给列车 · 轴心存在可卸货城市格")
	if detrainable.is_empty():
		return
	game.state["replSupplyPending"] = {"axis": 1, "soviet": 0}
	game.state["supplyTrainPending"] = {"axis": 1, "soviet": 0}
	game.state["freeRailSpCities"] = {}
	var train_only: Array = game.variable_supply_candidates()
	compare.call(train_only, detrainable, "专规补给列车 · 仅列车待落时只暴露可卸货格")
	var edges: Array = Arrivals.edge_source_candidates(game, "axis", "1941-07-08")
	expect.call(not edges.is_empty(), "专规补给列车 · 轴心存在图边补给源")
	var rejected_hex := ""
	for raw_hex: Variant in edges:
		if not detrainable.has(str(raw_hex)):
			rejected_hex = str(raw_hex)
			break
	expect.call(rejected_hex != "", "专规补给列车 · 存在不属于可卸货格的图边补给源")
	if rejected_hex != "":
		expect.call(not train_only.has(rejected_hex), "专规补给列车 · 仅列车待落时不暴露图边补给源")
		var edge_pick: Dictionary = game.place_variable_supply(rejected_hex)
		expect.call(not edge_pick.ok, "专规补给列车 · 仅列车待落时拒绝图边补给源落盘")
	var train_hex := str(detrainable[0])
	var train_pick: Dictionary = game.place_variable_supply(train_hex)
	expect.call(train_pick.ok, "专规补给列车 · 可落到合法卸货格 %s" % train_pick.get("errorMessage", ""))
	if train_pick.ok:
		compare.call(str((train_pick.value as Dictionary).get("reason", "")), "supplyTrain",
			"专规补给列车 · 落盘走列车路径")
		compare.call(int((game.state["supplyTrainPending"] as Dictionary).get("axis", 0)), 0,
			"专规补给列车 · 落盘扣减列车 pending")
		compare.call(int((game.state["replSupplyPending"] as Dictionary).get("axis", 0)), 0,
			"专规补给列车 · 同步扣减可变增援总 pending")
		compare.call(int((game.state.dumps.get("axis:hex:%s" % train_hex, {}) as Dictionary).get("tokens", 0)), 4,
			"专规补给列车 · 列车 SP 落到格内补给堆")
	# 普通余量存在时，恢复图边/免费铁路候选，不再只限可卸货格。
	game.state["replSupplyPending"] = {"axis": 1, "soviet": 0}
	game.state["supplyTrainPending"] = {"axis": 0, "soviet": 0}
	game.state["freeRailSpCities"] = {}
	var regular: Array = game.variable_supply_candidates()
	expect.call(rejected_hex != "" and regular.has(rejected_hex),
		"专规补给列车 · 普通余量存在时恢复图边候选")


static func _formation_draw_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "03-late-july-start")
	expect.call(loaded.ok, "专规剧本3 · 可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game._apply_setup_effects()
	var draws3: Array = game.state.get("formationDraw", [])
	compare.call(draws3.size(), 2, "专规剧本3 · formationDraw 处理两个组")
	var move_group: Dictionary = {}
	var swap_group: Dictionary = {}
	for raw_row: Variant in draws3:
		if not (raw_row is Dictionary):
			continue
		var row: Dictionary = raw_row
		var kind := str((row.get("group", {}) as Dictionary).get("kind", "")) if row.get("group", {}) is Dictionary else ""
		if kind == "moveMode":
			move_group = row
		elif kind == "mtrAufkSwap":
			swap_group = row
	expect.call(not move_group.is_empty(), "专规剧本3 · 含 moveMode 组")
	compare.call((move_group.get("formations", []) as Array).size(), 5, "专规剧本3 · moveMode 组抽 5 个编队")
	expect.call(not swap_group.is_empty(), "专规剧本3 · 含 mtrAufkSwap 组")
	compare.call((swap_group.get("formations", []) as Array).size(), 5, "专规剧本3 · mtrAufkSwap 组抽 5 个编队")
	var moved_count := 0
	for raw_id: Variant in game.state.units.keys():
		var unit: Dictionary = game.state.units[raw_id]
		if str(unit.get("side", "")) == "axis" and bool(unit.get("combat", false)) \
				and bool(unit.get("moveMode", false)) and str(unit.get("mode", "")) == "move":
			moved_count += 1
	expect.call(moved_count > 0, "专规剧本3 · moveMode 编队战斗单位翻到移动面")
	var loaded5 := Match.start(1977, "05-early-august-start")
	expect.call(loaded5.ok, "专规剧本5 · 可开局")
	if loaded5.ok:
		var game5: RefCounted = loaded5.value
		game5.state.setupFinished = true
		game5.state.setupSide = ""
		game5._apply_setup_effects()
		var draws5: Array = game5.state.get("formationDraw", [])
		compare.call(draws5.size(), 2, "专规剧本5 · formationDraw 处理两个 deadPile 组")
		for raw_row: Variant in draws5:
			if raw_row is Dictionary:
				var kind5 := str(((raw_row as Dictionary).get("group", {}) as Dictionary).get("kind", "")) \
					if (raw_row as Dictionary).get("group", {}) is Dictionary else ""
				var expected := 5 if kind5 == "deadPileKrd" else 7
				if kind5 == "deadPileKrd" or kind5 == "deadPileAufk":
					compare.call(((raw_row as Dictionary).get("formations", []) as Array).size(), expected,
						"专规剧本5 · %s 组抽 %d 个编队" % [kind5, expected])
		expect.call(draws5.any(func(row: Variant) -> bool:
			return row is Dictionary and (row as Dictionary).get("group", {}) is Dictionary \
				and str(((row as Dictionary).get("group", {}) as Dictionary).get("kind", "")) == "deadPileKrd"),
			"专规剧本5 · 含 deadPileKrd 组")
		expect.call(draws5.any(func(row: Variant) -> bool:
			return row is Dictionary and (row as Dictionary).get("group", {}) is Dictionary \
				and str(((row as Dictionary).get("group", {}) as Dictionary).get("kind", "")) == "deadPileAufk"),
			"专规剧本5 · 含 deadPileAufk 组")
	var scratch := Match.start(1977, "01-smolensk-campaign")
	if scratch.ok:
		var game_s: RefCounted = scratch.value
		game_s.state.setupFinished = true
		game_s.state.setupSide = ""
		game_s.state.units.clear()
		game_s.state.airBases.clear()
		game_s.state.dumps.clear()
		game_s.state.deadPile = []
		var hex := str(game_s.board.area.keys()[0])
		var krd_id := ""
		var aufk_id := ""
		for raw_id: Variant in game_s.catalog.groundUnits.keys():
			var def: Dictionary = game_s.catalog.groundUnits[raw_id]
			if str(def.get("formation", "")) != "10PZ":
				continue
			if game_s._recon_subunit(str(raw_id), def, "Krd"):
				krd_id = str(raw_id)
			if game_s._recon_subunit(str(raw_id), def, "Aufk"):
				aufk_id = str(raw_id)
		expect.call(krd_id != "" and aufk_id != "", "专规剧本3/5 · 10PZ 侦察 Krd/Aufk 定义可定位")
		if krd_id != "":
			game_s.state.units["krd-1"] = {"id": "krd-1", "definitionId": krd_id, "name": "10 Krd",
				"kind": "ground", "side": "axis", "hex": hex, "formation": "10 Pz Div", "combat": true}
			game_s._formation_subunit_to_dead_pile("10 Pz Div", "Krd")
			compare.call(game_s.state.units.has("krd-1"), false, "专规剧本3/5 · Krd 子单位从盘面移除")
			expect.call((game_s.state.deadPile as Array).any(
				func(row: Variant) -> bool: return row is Dictionary and str((row as Dictionary).get("unitId", "")) == krd_id),
				"专规剧本3/5 · Krd 子单位进入死堆")
			game_s._formation_subunit_to_dead_pile("10 Pz Div", "Krd")
			compare.call((game_s.state.deadPile as Array).filter(
				func(row: Variant) -> bool: return row is Dictionary and str((row as Dictionary).get("unitId", "")) == krd_id).size(), 1,
				"专规剧本3/5 · 同一子单位不重复入死堆")


static func _early_victory_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "专规 5.0b · 剧本1可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.pending = {}
	game.state.outcome = ""
	game.state["victoryDetail"] = {}
	game.state["victoryFinal"] = false
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state.spent = {}
	game.state["panzerDgResolved"] = {}
	game.state["breakoutReturns"] = []
	game.state["breakoutDue"] = []
	game.state.phase = Phase.CLEANUP
	game.state.phasing = "soviet"
	game.state.first = "axis"
	var dates: Array = game.scenario.turnDates
	var target_turn := -1
	for i: int in range(dates.size()):
		if str(dates[i]) >= "1941-08-19":
			target_turn = i + 1
			break
	expect.call(target_turn > 1, "专规 5.0b · 剧本日期表存在 1941-08-19 之后的回合")
	if target_turn <= 1:
		return
	game.state.turn = target_turn - 1
	game.board.date = str(dates[target_turn - 2])
	game.state.date = str(dates[target_turn - 2])
	for raw_hex: Variant in game.board.area.keys():
		game.state.control[str(raw_hex)] = "axis"
	var advanced: Dictionary = game.advance()
	expect.call(advanced.ok, "专规 5.0b · 清理阶段推进到决胜回合 %s" % advanced.get("errorMessage", ""))
	if not advanced.ok:
		return
	var detail: Dictionary = game.state.get("victoryDetail", {})
	compare.call(str(game.state.outcome), "axis", "专规 5.0b · 决胜时点占全城与阈值即轴心提前胜利")
	compare.call(str(detail.get("clause", "")), "5.0b", "专规 5.0b · 记录提前胜利条款")


static func _special_entry_work(expect: Callable, compare: Callable) -> void:
	var loaded := Match.start(1977, "01-smolensk-campaign")
	expect.call(loaded.ok, "通规 9.14e/f · 剧本1可开局")
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	game.state.setupFinished = true
	game.state.setupSide = ""
	game.state.phase = Phase.MOVEMENT
	game.state.phasing = "axis"
	game.state.pending = {}
	game.state.outcome = ""
	game.state.spent = {}
	game.state.units.clear()
	game.state.airBases.clear()
	game.state.dumps.clear()
	game.state.deadPile = []
	game.state["hedgehogs"] = {}
	game.state.control.clear()
	game.board.date = "1941-07-08"
	game.state.date = "1941-07-08"
	var uid := "entry-unit"
	var unit := _supply_unit(uid, "")
	unit["mode"] = "move"
	unit["moveMode"] = true
	unit["attackCapable"] = true
	unit["combat"] = true
	unit["steps"] = 2
	unit["printedSteps"] = 2
	unit["disorganized"] = false
	unit["allowance"] = 4.0
	unit["mobility"] = "leg"
	unit["hex"] = ""
	game.state.units[uid] = unit
	var source_hex := ""
	var target_hex := ""
	for raw_hex: Variant in game.board.area.keys():
		var h := str(raw_hex)
		var nbs: Array = game.board.neighbors_of(h)
		if nbs.is_empty():
			continue
		var t := str(nbs[0])
		unit["hex"] = h
		var plan: Dictionary = game.move_plan(uid)
		if plan.ok and (plan.value as Dictionary).get("paths", {}).has(t):
			source_hex = h
			target_hex = t
			break
	expect.call(target_hex != "", "通规 9.14e/f · 找到可进格邻接对")
	if target_hex == "":
		return
	unit["hex"] = source_hex
	game.state.units[uid] = unit
	for raw_hex: Variant in game.board.area.keys():
		game.state.control[str(raw_hex)] = "axis"
	game.state.control[target_hex] = "soviet"
	game.state["hedgehogs"] = {target_hex: {"level": 1, "side": "soviet"}}
	game.state.airBases = [{"hex": target_hex, "side": "soviet", "level": 1, "kind": "hex"}]
	var pid := ""
	for raw_id: Variant in game.catalog.aircraft.keys():
		pid = str(raw_id)
		break
	expect.call(pid != "", "通规 9.14f · 数据含可被夺基地俘获的飞机定义")
	if pid == "":
		return
	var plane := {"id": "entry-plane", "definitionId": pid, "name": "Aircraft",
		"kind": "aircraft", "side": "soviet", "hex": target_hex, "steps": 2,
		"reduced": false, "active": true}
	game.state.units[plane.id] = plane
	var long_pid := "test-long-range-aircraft"
	var long_def: Dictionary = (game.catalog.aircraft[pid] as Dictionary).duplicate(true)
	long_def["rangeHexes"] = 999
	game.catalog.aircraft[long_pid] = long_def
	var long_plane := {"id": "entry-plane-long", "definitionId": long_pid, "name": "Long Range",
		"kind": "aircraft", "side": "soviet", "hex": target_hex, "steps": 2,
		"reduced": false, "active": true}
	game.state.units[long_plane.id] = long_plane
	var both_low_seed := 0
	for seed: int in range(1, 600):
		var roll_a := Rng.roll_dice(Rng.create_rng_state(seed), 2)
		var faces_a: Array = (roll_a.value.get("value", {}) as Dictionary).get("faces", [])
		var roll_b := Rng.roll_dice(roll_a.value.get("rng", Rng.create_rng_state(seed)), 2)
		var faces_b: Array = (roll_b.value.get("value", {}) as Dictionary).get("faces", [])
		if faces_a.size() >= 2 and faces_b.size() >= 2 \
				and int(faces_a[0]) + int(faces_a[1]) <= 4 and int(faces_b[0]) + int(faces_b[1]) <= 4:
			both_low_seed = seed
			break
	expect.call(both_low_seed > 0, "通规 9.14f · 可取得两机均步损的确定性种子")
	game.state["rng"] = Rng.create_rng_state(both_low_seed if both_low_seed > 0 else 1)
	var moved: Dictionary = game.move_unit(uid, target_hex)
	expect.call(moved.ok, "通规 9.14e/f · 战斗兵进格移动成功 %s" % moved.get("errorMessage", ""))
	if not moved.ok:
		return
	compare.call(str(game.state.units[uid].get("hex", "")), target_hex, "通规 9.14e/f · 单位落入目标格")
	compare.call(str(game.state.control.get(target_hex, "")), "axis", "通规 9.14e/f · 进格易手控制权")
	expect.call(not (game.state["hedgehogs"] as Dictionary).has(target_hex),
		"通规 9.14e · 被夺的 1 级环形工事降为 0 并移除")
	compare.call(str((game.state.airBases as Array)[0].get("side", "")), "axis",
		"通规 9.14f · 被夺空军基地归属翻转为进入方")
	expect.call(not game.state.units.has("entry-plane"),
		"通规 9.14f · 无友方基地时格内敌机被摧毁移除")
	expect.call((game.state.deadPile as Array).any(func(row: Variant) -> bool:
		return row is Dictionary and (str((row as Dictionary).get("unitId", "")) == pid or str((row as Dictionary).get("definitionId", "")) == pid)),
		"通规 9.14f · 被摧毁飞机记入死堆")
	var long_after: Dictionary = game.state.units.get("entry-plane-long", {})
	compare.call(int(long_after.get("steps", 0)), 1, "通规 9.14f · 图外盒逃逸飞机先结算步损")
	compare.call(bool(long_after.get("reduced", false)), true, "通规 9.14f · 步损后存活飞机标记 reduced")
	compare.call(bool(long_after.get("active", true)), false, "通规 9.14f · 逃逸飞机转为非激活")
	compare.call(str(long_after.get("box", "")), "air", "通规 9.14f · 2 倍航程可达时逃入图外空军盒")
	compare.call(str(long_after.get("hex", "x")), "", "通规 9.14f · 逃入图外盒后清空格位")
	expect.call((game.state.deadPile as Array).any(func(row: Variant) -> bool:
		return row is Dictionary and str((row as Dictionary).get("unitId", "")) == pid \
			and str((row as Dictionary).get("definitionId", "")) == pid),
		"通规 9.14f · 死堆条目同时保留 unitId 与 definitionId")
