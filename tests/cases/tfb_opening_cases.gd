extends RefCounted

const Opening := preload("res://works/tfb/runtime/opening.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Compiled := preload("res://scripts/rules/series/contracts/compiled_ruleset.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Topology := preload("res://scripts/data/board_topology.gd")
const Maps := preload("res://works/linked-campaigns/data/board.gd")
const JsonFile := preload("res://scripts/data/json_file.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var registry := JsonFile.read(Opening.ROOT + "scenarios/registry.json")
	expect.call(registry.ok and registry.value.document.scenarios.size() == 7, "TFB 七个剧本入库")
	if not registry.ok:
		return
	var linked := Maps.load_map("tfb-ttw")
	expect.call(linked.ok, "戈梅利–基辅使用指定的联动地图")
	if not linked.ok:
		return
	var counts := [708, 671, 233, 129, 46, 284, 174]
	for entry: Dictionary in registry.value.document.scenarios:
		var board: Dictionary = linked.value if entry.number == 6 else {}
		var ready := Opening.create(entry.scenarioId, 1977, board)
		expect.call(ready.ok, "%s 可构建初设：%s" % [entry.scenarioId, ready.get("errorMessage", "")])
		if not ready.ok:
			continue
		var data: Dictionary = ready.value.data
		var state: Dictionary = ready.value.record.state
		expect.call(state.units.size() == counts[entry.number - 1], "TFB 绑定真实盘面格和算子数量")
		expect.call(state.aircraft.size() + state.airOffMap.size() + state.airPending.size()
			== data.setup.get("air_units", []).size(), "TFB 三类飞机初设无重复或遗失")
		var activation_dice: int = state.partisanDraws.filter(
			func(draw: Dictionary) -> bool: return draw.has("activationDie")).size()
		expect.call(state.cursor.phase == Phase.AIRCRAFT_REFIT and state.cursor.first == data.meta.first_player
			and state.setupSide == data.meta.setup_order and state.rng.seed == Rng.create_rng_state(1977).seed
			and state.rng.drawCount == state.partisanDraws.size() + activation_dice,
			"TFB 开局采用通规阶段、剧本规定的先手和确定性随机数")
		expect.call(ready.value.compiled.workId == "tfb" and ready.value.compiled.scenarioId == entry.scenarioId,
			"装配同时保留 TFB 作品层和当前剧本层身份")
		match int(entry.number):
			1:
				expect.call(state.airPending.size() == 85 and state.airUnresolved.size() == 1,
					"01 飞机候选与待补夜战算子分别保留")
				expect.call(state.partisanDraws.size() == 6 and state.partisanPool.size() == 2
					and state.partisanDraws.all(func(draw: Dictionary) -> bool:
						return not draw.has("activationDie") and draw.get("active", true) == false)
					and (state.get("deadPile", []) as Array).size() == 9,
					"01 六枚游击队面朝下放置且不掷激活骰（activate_on 为空），两枚留池；初设死堆 9 枚落盘")
				var dates := Opening.arrivals_on(data, "1943-09-26", "soviet")
				expect.call(not dates.is_empty() and dates[0].entries[0].ref == "Sov 65 Tk Bn",
					"按正式日期和阵营读取印刷增援")
			4:
				expect.call(state.partisanDraws.size() == 6 and state.partisanPool.size() == 2
					and state.partisanDraws.all(func(draw: Dictionary) -> bool:
						return draw.has("activationDie") and draw.has("active"))
					and state.units.size() == 129, "04 六枚游击队面朝下放置并逐枚掷骰定激活，两枚留池")
				expect.call(state.airPending.size() == 20 and state.aircraft.is_empty()
					and state.airOffMap.is_empty(), "04 二十架飞机待玩家放至本方任一空军基地")
			5:
				expect.call(Opening.arrivals_on(data, data.meta.start, "axis").is_empty(),
					"05 没有增援，不套用战役到达表")
				var aircraft: Array = state.aircraft.values()
				expect.call(aircraft.size() == 3 and state.airPending.is_empty()
					and aircraft[0].hex == aircraft[1].hex and aircraft[1].reduced
					and aircraft[2].hex != aircraft[0].hex, "05 三架飞机按两个指定空军基地开局，保留减员")
				var found := {}
				for draw: Dictionary in state.partisanDraws:
					var unit: Dictionary = state.units[draw.unitId]
					if unit.active and unit.side == "soviet" and unit.hex == draw.hex:
						found[unit.ref] = true
				var replay := Opening.create(entry.scenarioId, 1977)
				expect.call(found.size() == 6 and state.partisanPool.size() == 2
					and state.partisanPool.all(func(ref: String) -> bool: return not found.has(ref))
					and replay.ok and replay.value.record.state.partisanDraws == state.partisanDraws,
					"05 六枚活跃游击队不重复、两枚留池、相同种子重放一致")
				var denied := Compiled.veto(ready.value.compiled, "groundMove", {"activeGarrison": true})
				expect.call(denied.ok and denied.value.code == "tfb:garrison-static" and denied.value.layer == "work",
					"通规层的裁定入口执行 TFB 作品否决链")
			6:
				expect.call(state.aircraft.size() == 38 and state.airOffMap.size() == 5
					and state.airPending.is_empty(), "06 的固定飞机与离图飞机分开落位")
				expect.call(state.partisanDraws.size() == 3 and state.partisanPool.size() == 5
					and state.partisanDraws.all(func(draw: Dictionary) -> bool:
						return not draw.has("activationDie") and draw.get("active", true) == false)
					and (state.get("deadPile", []) as Array).size() == 9
					and state.markers.size() == 2 and state.pendingMarkerPlacements.is_empty(),
					"06 三枚游击队面朝下放置且不掷激活骰，五枚留池；初设死堆 9 枚与两枚空军集团军 HQ 标记落盘")
				var ground: Array = state.units.values()
				var air: Array = state.aircraft.values()
				expect.call(data.board.snapshot.id == "tfb-ttw" and _correct_group(data.board, ground)
					and _correct_group(data.board, air), "06 全部落子按印刷图组投影：A/B 第三冬、C/D TFB")
				expect.call(state.markers["06-gomel-kiev-offensive:air-army-hq:2nd"].mapGroup == "third-winter"
					and state.markers["06-gomel-kiev-offensive:air-army-hq:16th"].mapGroup == "tfb",
					"06 两枚空军集团军 HQ 标记按各自图组落位")
				var from_ttw: Dictionary = data.counters["Sov 33 Arty Bde"]
				expect.call(from_ttw.sourceWork == "third-winter"
					and data.counters["Ge 2.Pz KG Schmidthuber"].sourceWork == "tfb",
					"06 使用核对过的借用定义，同时优先采用 TFB 本库定义")
			7:
				var normalized_hexes := {}
				for raw: Variant in state.units.values():
					normalized_hexes[str((raw as Dictionary).get("hex", ""))] = true
				expect.call(state.offMap.is_empty() and state.unresolved.is_empty() \
					and normalized_hexes.has("D18.22") and normalized_hexes.has("D11.13") \
					and not normalized_hexes.has("E18.22") and not normalized_hexes.has("S11.13"),
					"07 印刷笔误归一（E18.22→D18.22、S11.13→D11.13）后无离线或未解析部署")
	var unknown := Opening.create("../registry", 1)
	expect.call(not unknown.ok and unknown.errorCode == "tfb:scenario", "未登记剧本拒绝进入开局")
	var isolated := Opening.create("06-gomel-kiev-offensive", 1977)
	expect.call(not isolated.ok and isolated.errorCode == "tfb:setup-map", "06 拒绝使用同印刷格号的 TFB 独立地图")


static func _correct_group(board: Dictionary, pieces: Array) -> bool:
	for row: Dictionary in pieces:
		if not row.has("at") or row.at == null:
			if str(row.get("hex", "")) == "" or not board.hexes.has(row.hex):
				return false
			continue
		var at: Dictionary = row.at
		var group := "third-winter" if at.map in ["A", "B"] else "tfb"
		var printed := "%s%d.%d" % [at.map, at.col, at.row]
		if row.mapGroup != group or row.hex != Topology.to_world(board, group, printed):
			return false
	return true
