extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const LandCombat := preload("res://works/smolensk/runtime/land_combat.gd")
const Supply := preload("res://works/smolensk/runtime/supply.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")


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
