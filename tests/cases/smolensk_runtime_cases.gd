extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const ActionSupport := preload("res://scripts/rules/series/actions/action_support.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Capture := preload("res://scripts/rules/series/capture.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var compare: Callable = ctx.compare
	var loaded := Match.start(1977, "00-vitebsk")
	expect.call(loaded.ok, "斯摩棱斯克运行 · 按目录剧本键从实际清单开局 %s" % loaded.get("errorMessage", ""))
	if not loaded.ok:
		return
	var game: RefCounted = loaded.value
	compare.call(Phase.index_of(game.state.phase), 0, "斯摩棱斯克运行 · 开局在通规阶段表首段")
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
	_rail_heads(expect, compare)
	_airbase_work(expect, compare)
	_hedgehog_work(expect, compare)
	_dump_blow_work(expect, compare)
	_reserve_release_work(expect, compare)
	_consolidation_work(expect, compare)
	_supply_recovery_work(expect, compare)
	_extender_collapse_work(expect, compare)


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
