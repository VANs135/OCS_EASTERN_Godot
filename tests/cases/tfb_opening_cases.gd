extends RefCounted

const Opening := preload("res://works/tfb/runtime/opening.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Rng := preload("res://scripts/core/rng.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var registry := JsonFile.read(Opening.ROOT + "scenarios/registry.json")
	expect.call(registry.ok and registry.value.document.scenarios.size() == 7, "TFB 七个剧本入库")
	if not registry.ok:
		return
	var counts := [702, 670, 233, 123, 40, 281, 124]
	for entry: Dictionary in registry.value.document.scenarios:
		var ready := Opening.create(entry.scenarioId, 1977)
		expect.call(ready.ok, "%s 可构建初设：%s" % [entry.scenarioId, ready.get("errorMessage", "")])
		if not ready.ok:
			continue
		var data: Dictionary = ready.value.data
		var state: Dictionary = ready.value.record.state
		expect.call(state.units.size() == counts[entry.number - 1], "TFB 绑定真实盘面格和算子数量")
		expect.call(state.cursor.phase == Phase.AIRCRAFT_REFIT and state.cursor.first == data.meta.first_player
			and state.setupSide == data.meta.setup_order and state.rng == Rng.create_rng_state(1977),
			"TFB 开局采用通规阶段、剧本规定的先手和确定性随机数")
		expect.call(ready.value.compiled.workId == "tfb" and ready.value.compiled.scenarioId == entry.scenarioId,
			"装配同时保留 TFB 作品层和当前剧本层身份")
		match int(entry.number):
			1:
				expect.call(state.airPending.size() == 85 and state.airUnresolved.size() == 1,
					"01 飞机候选与待补夜战算子分别保留")
				var dates := Opening.arrivals_on(data, "1943-09-26", "soviet")
				expect.call(not dates.is_empty() and dates[0].entries[0].ref == "Sov 65 Tk Bn",
					"按正式日期和阵营读取印刷增援")
			5:
				expect.call(Opening.arrivals_on(data, data.meta.start, "axis").is_empty(),
					"05 没有增援，不套用战役到达表")
				var denied := Compiled.veto(ready.value.compiled, "groundMove", {"activeGarrison": true})
				expect.call(denied.ok and denied.value.code == "tfb:garrison-static" and denied.value.layer == "work",
					"通规层的裁定入口执行 TFB 作品否决链")
			6:
				var from_ttw: Dictionary = data.counters["Sov 33 Arty Bde"]
				expect.call(from_ttw.sourceWork == "third-winter"
					and data.counters["Ge 2.Pz KG Schmidthuber"].sourceWork == "tfb",
					"06 使用核对过的借用定义，同时优先采用 TFB 本库定义")
			7:
				expect.call(state.offMap.size() == 2 and state.unresolved.size() == 2
					and state.unresolved[0].printedHex == "E18.22",
					"07 不为缺少地图的部署编造坐标")
	var unknown := Opening.create("../registry", 1)
	expect.call(not unknown.ok and unknown.errorCode == "tfb:scenario", "未登记剧本拒绝进入开局")
