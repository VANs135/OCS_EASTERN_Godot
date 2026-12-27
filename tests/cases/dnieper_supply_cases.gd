extends RefCounted

## 剧本 01 开局补给 trace 原生用例。
## 对照 TS dnieperGroundMovementBoard.traceSupply：815 枚初设地面单位逐枚同布尔。
## 随机警戒营在开局由池抽取，不在只读包的固定单位表里。
## 只读初设包，不推进回合；覆盖边缘源、初设控制、HQ 投送、Kessel、可卸载格、
## Kherson 铁路轮渡与未抵消敌 ZOC。

const ScorpionData := preload("res://scripts/data/scorpion_opening_data.gd")
const CampaignSupply := preload("res://works/third-winter/rules/campaign_supply.gd")
const CampaignBridges := preload("res://works/third-winter/rules/campaign_bridges.gd")

const SCENARIO := "01-dnepr-battles"
const BUNDLE_REL := "works/third-winter/data/packs/01-opening-data.json"

const AXIS_SOURCES := 59
const SOVIET_SOURCES := 21
# 随源库验收基线：初设控制格随地图库改动同步更新，不是规则常量。
# 这里数的是 facts()["controlled"]：己方聚落 52 + 己方 Railhead 端头 6（1.2b/13.3c 卸车格资格）
# + 方面军 HQ 占据格 2（3.3a-B），占领本身仍在 hexControl。
const AXIS_CONTROLLED := 159
const SOVIET_CONTROLLED := 60
const AXIS_HQ := 27
const SOVIET_HQ := 27
# 3.3a-B 后：原 64 个城市/POI/铁路端头 + B53.1、B35.17 两个方面军 HQ 格。
const DETRAINABLE := 66
const GROUND_UNITS := 789


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var bundle := ScorpionData.read_for(BUNDLE_REL, SCENARIO)
	expect.call(bundle.ok, bundle.get("errorMessage", "01 补给数据包可读"))
	if not bundle.ok:
		return
	var data: Dictionary = bundle.value
	_check_facts(expect, data)
	_check_trace(expect, data)
	_check_draw_mobility(expect, data)
	_check_prepared_coverage(expect, data)
	_check_bridge_cache_key(expect, data)


static func _check_facts(expect: Callable, data: Dictionary) -> void:
	var axis := CampaignSupply.facts(data, "axis")
	var soviet := CampaignSupply.facts(data, "soviet")
	var axis_sources: Array = axis.sources
	var soviet_sources: Array = soviet.sources
	var axis_controlled: Array = axis.controlled
	var soviet_controlled: Array = soviet.controlled
	var axis_hq: Array = axis.headquarters
	var soviet_hq: Array = soviet.headquarters
	var axis_combat: Array = axis.enemyCombat
	var axis_zoc: Array = axis.unnegatedEnemyZoc
	expect.call(axis_sources.size() == AXIS_SOURCES,
		"01 轴心边缘补给源 %d · 实 %d" % [AXIS_SOURCES, axis_sources.size()])
	expect.call(soviet_sources.size() == SOVIET_SOURCES,
		"01 苏军边缘补给源 %d · 实 %d" % [SOVIET_SOURCES, soviet_sources.size()])
	expect.call(axis_controlled.size() == AXIS_CONTROLLED,
		"01 轴心初设控制 %d 格 · 实 %d" % [AXIS_CONTROLLED, axis_controlled.size()])
	expect.call(soviet_controlled.size() == SOVIET_CONTROLLED,
		"01 苏军初设控制 %d 格 · 实 %d" % [SOVIET_CONTROLLED, soviet_controlled.size()])
	expect.call(soviet_controlled.has("B53.1") and soviet_controlled.has("B35.17"),
		"3.3a-B：方面军 HQ 格按己方控制节点纳入 facts().controlled")
	expect.call(axis_hq.size() == AXIS_HQ,
		"01 轴心可投送 HQ %d · 实 %d" % [AXIS_HQ, axis_hq.size()])
	expect.call(soviet_hq.size() == SOVIET_HQ,
		"01 苏军可投送 HQ %d · 实 %d" % [SOVIET_HQ, soviet_hq.size()])
	var unload := CampaignSupply.detrainable_hexes(data)
	expect.call(unload.size() == DETRAINABLE, "01 可卸载格 %d · 实 %d" % [DETRAINABLE, unload.size()])
	expect.call(unload.has("D55.5") and unload.has("D55.9"),
		"Village 上的书明 Railhead 仍是可卸载格")
	expect.call(unload.has("B53.1") and unload.has("B35.17"),
		"方面军 HQ 占据格动态成为可卸载格（3.3a-B）")
	expect.call(not unload.has("A10.16"), "普通 Village 不是可卸载格")

	var kessel := false
	for hq: Dictionary in axis.headquarters:
		if hq.get("kessel") == true:
			kessel = true
	expect.call(kessel, "轴心 Kessel HQ 作为 selfContained 源并入")
	var soviet_kessel := false
	for hq: Dictionary in soviet.headquarters:
		if hq.get("kessel") == true:
			soviet_kessel = true
	expect.call(not soviet_kessel, "苏军不并入 Kessel 源")
	expect.call(axis_combat.size() > 0 and axis_zoc.size() > 0,
		"01 轴心面对敌战斗格与未抵消 ZOC")


## 815 枚初设单位逐枚比对；随机警戒营由开局池抽取，不在这张只读表里。
static func _check_trace(expect: Callable, data: Dictionary) -> void:
	var expected: Dictionary = data.view.get("supply", {})
	var total := 0
	var missed := 0
	var dropped := {}
	for side: String in ["axis", "soviet"]:
		var want: Dictionary = expected.get(side, {})
		var net := CampaignSupply.network(data, side)
		var units: Dictionary = data.opening.units
		for id: String in want:
			var unit: Dictionary = units.get(id, {})
			var hex := str(unit.get("hex", ""))
			var mobility := str(unit.get("traceDrawMobility", unit.get("mobility", "leg")))
			var actual: bool = net.has_trace(hex, mobility)
			total += 1
			if actual and not bool(want[id]):
				# TS 把补给线当"5 MP 到源"，未实现 v4.3 §12.6a 的"沿公路/铁路不限长度"，
				# 逐格对照时这里是它少判的那批（应为有补给）。
				missed += 1
			elif (not actual) and bool(want[id]):
				dropped[hex] = true
	expect.call(total == GROUND_UNITS, "01 补给 trace 覆盖 %d 枚地面单位 · 实 %d" % [GROUND_UNITS, total])
	# 12.3c 相邻即可：波尔塔瓦 B41.6 的轴心守备队格虽在苏军未抵消 ZOC 内（轮式路径不能离开该格），
	# 但补给能到达相邻的 B42.6，所以它仍算有补给——原生与 TS 现在一致，不再有"原生少判"的格。
	expect.call(dropped.is_empty(), "01 原生不再比 TS 少判任何格 · 实 %s" % str(dropped.keys()))
	expect.call(missed > 0, "01 TS 少判的沿路补给单位已计入 · 实 %d" % missed)

	var summary := {}
	for side: String in ["axis", "soviet"]:
		var count := 0
		var inside: Dictionary = CampaignSupply.trace_units(data, side)
		for value: bool in inside.values():
			if value:
				count += 1
		summary[side] = [count, inside.size()]
	expect.call(summary.axis == [298, 299], "01 轴心开局在补给 298/299 · 实 %s" % str(summary.axis))
	# 专规 1.5 舟桥成 track 桥后，原本被河隔断的苏军单位接入补给：摘掉 9 个苏军舟桥单位后仍是 489/491，
	# 差异只在 B11.15／B10.14 两格所在的河对岸。
	expect.call(summary.soviet == [491, 491], "01 苏军开局在补给 491/491 · 实 %s" % str(summary.soviet))


## OCS 12.3a／12.3d：直接拖取算到补给站的距离始终按轮式 MP；唯一例外是投递距离为
## 步行或履带的指挥部。轮式补给路径不得穿过未经抵消的敌方 ZOC。
static func _check_draw_mobility(expect: Callable, data: Dictionary) -> void:
	var net: RefCounted = CampaignSupply.network(data, "soviet")
	# 专规 1.5 的舟桥会把河面变成 track 桥，缩短轮式距离；本段只考 12.3a「拖取一律按轮式」，
	# 所以先把 9 个苏军舟桥单位摘掉再取网，桥本身的效果在本段末尾单独断言。
	var plain: Dictionary = _without_pontoons(data)
	var raw: RefCounted = CampaignSupply.network(plain, "soviet")
	var leg_id := "campaign-setup:87"
	var leg_hex := "D48.27"
	var leg_dump := "D53.25"
	expect.call(raw.can_draw(leg_hex, leg_dump, "leg"),
		"12.3a %s 按步行 MP 在 %s 的 5 格内" % [leg_hex, leg_dump])
	expect.call(not raw.can_draw(leg_hex, leg_dump, "wheel"),
		"12.3a %s 到 %s 的轮式 MP 超出 5 格" % [leg_hex, leg_dump])
	expect.call(str(raw.draw_mobility(leg_id, "leg")) == "wheel",
		"12.3a 普通步兵直接拖取的计距类型是轮式")
	expect.call(not raw.can_draw_dump(leg_hex, leg_dump, "leg", leg_id),
		"12.3a 步兵直接拖取不再按自身步行 MP 放行 %s" % leg_dump)

	var track_id := "campaign-setup:107"
	expect.call(str(raw.draw_mobility(track_id, "track")) == "wheel",
		"12.3a 履带单位直接拖取的计距类型同样是轮式")
	expect.call(not raw.can_draw_dump("D47.22", "D50.27", "track", track_id),
		"12.3a 履带单位直接拖取不再按履带 MP 放行 D50.27")

	# 专规 1.5：D48.27 就驻着苏军舟桥单位（campaign-setup:88），桥成 track 后上面三条轮式超距全部落回 5 格内。
	expect.call(net.can_draw(leg_hex, leg_dump, "wheel"),
		"1.5 舟桥把 %s 的河面变成 track 桥后，轮式 5 格内可达 %s" % [leg_hex, leg_dump])
	expect.call(net.can_draw_dump("D47.22", "D50.27", "track", track_id),
		"1.5 舟桥成 track 桥后履带单位可直接拖取 D50.27")

	var zoc := {}
	for hex: String in CampaignSupply.facts(data, "soviet").unnegatedEnemyZoc:
		zoc[hex] = true
	expect.call(zoc.has("D47.25"), "D47.25 是未抵消的敌方 ZOC 格")
	expect.call(not net.allows("D47.25", "wheel") and net.allows("D47.25", "leg"),
		"12.3d 未抵消敌 ZOC 只挡轮式补给路径，步行路径不受影响")
	expect.call(net.reach(leg_hex, 5.0, "leg").has("D47.25"),
		"12.3d 步兵按步行 MP 的补给路径原会穿过敌方 ZOC 格")

	# 12.3d 同一句还拦“离开该格”：未抵消敌 ZOC 格不能作为轮式路径的起点，
	# 只能按 12.3c 从相邻格投递（最后一条格边不耗 MP）。
	expect.call(net.blocked_origin("D47.25", "wheel") and not net.blocked_origin("D47.25", "leg"),
		"12.3d 起点拦截只作用于轮式 MP")
	expect.call(net.reach("D47.25", 5.0, "wheel").is_empty(),
		"12.3d 被压制格不能起算轮式补给路径")
	var drawn: Dictionary = net.draw_reach("D47.25", 5.0, "wheel")
	expect.call(drawn.size() > 0 and not drawn.has("D47.25"),
		"12.3c 被压制格改由相邻格取得补给")
	# 相邻格本身也可能被压制，得挑一个轮式路径能进的邻格才谈得上"源落在相邻格"。
	var near_hex := ""
	for candidate: Variant in net._neighbors_of("D47.25"):
		if net.allows(str(candidate), "wheel"):
			near_hex = str(candidate)
			break
	expect.call(near_hex != "", "12.3c D47.25 存在轮式路径可进的相邻格")
	if near_hex == "":
		return
	expect.call(net.can_draw("D47.25", near_hex, "wheel"),
		"12.3c 源落在相邻格时被压制格仍可拖取")
	expect.call(net.can_draw("D47.25", near_hex, "leg"),
		"12.3d 步行/履带路径不受敌 ZOC 影响")

	# 例外：Kessel 指挥部的投递距离是步行，直接拖取仍按步行计距。
	var axis_net: RefCounted = CampaignSupply.network(data, "axis")
	expect.call(str(axis_net.draw_mobility("campaign-setup:654", "wheel")) == "leg",
		"12.3a 投递距离为步行的指挥部按步行计拖取距离")


## 预计算覆盖必须与逐格 trace()/has_trace 同口径：`_source_targets` 含沿公路/铁路
## 不限长度延伸出的线网目标，不能只从 `_sources` 反向覆盖；否则补给阶段把可用基地误判无 trace。
static func _check_prepared_coverage(expect: Callable, data: Dictionary) -> void:
	var state := {
		"kind": "playing",
		"opening": (data.get("opening", {}) as Dictionary).duplicate(true),
		"weather": {"ground": "dry"},
		"railGauge": (data.get("railGauge", {}) as Dictionary).duplicate(true),
		"campaign": {},
	}
	var expected := {
		"axis": ["D24.6", "B41.6", "C49.26", "C60.13", "C62.25", "D22.12"],
		"soviet": ["B33.30", "B27.30"],
	}
	for side: String in ["axis", "soviet"]:
		var direct: RefCounted = CampaignSupply.network_for(state, data, side)
		var prepared: RefCounted = CampaignSupply.network_for(state, data, side)
		prepared.prepare_trace_coverage("wheel")
		for hex: String in expected[side]:
			expect.call(direct.has_trace(hex, "wheel"),
				"01 %s 直接 trace 认定 %s 有补给" % [side, hex])
			expect.call(prepared.has_trace(hex, "wheel"),
				"prepare_trace_coverage 不丢失线网格 %s 的 %s trace" % [side, hex])
	var direct_soviet: RefCounted = CampaignSupply.network_for(state, data, "soviet")
	var prepared_soviet: RefCounted = CampaignSupply.network_for(state, data, "soviet")
	prepared_soviet.prepare_trace_coverage("leg")
	expect.call(direct_soviet.has_trace("B10.12", "leg")
		and prepared_soviet.has_trace("B10.12", "leg"),
		"prepare_trace_coverage 对步行机动同样不丢失公路/铁路线网目标 B10.12")


## 缓存键必须覆盖桥面态：TTW 1.5 舟桥只在战斗面成桥，切到移动面后桥消失。
## 这些字段不进 facts()，键里漏了就会复用旧桥，把已无 trace 的格判成有补给。
static func _check_bridge_cache_key(expect: Callable, data: Dictionary) -> void:
	var state := {
		"kind": "playing",
		"opening": (data.get("opening", {}) as Dictionary).duplicate(true),
		"weather": {"ground": "dry"},
		"railGauge": (data.get("railGauge", {}) as Dictionary).duplicate(true),
		"campaign": {},
	}
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = state["opening"]["units"]
	var pontoons := []
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != "soviet" or str(unit.get("hex", "")) == "":
			continue
		if CampaignBridges.unit_abilities(unit, definitions).has("pontoon") \
				and CampaignBridges.unit_kind(unit, definitions) != "hq":
			pontoons.append(id)
	expect.call(pontoons.size() == 8, "01 苏军舟桥单位 8 枚 · 实 %d" % pontoons.size())
	if pontoons.is_empty():
		return
	var bridged := ["B10.13", "B10.14", "B11.14", "B11.15"]
	CampaignSupply._trace_network_cache.clear()
	var before: RefCounted = CampaignSupply.trace_network(state, data, "soviet", "wheel")
	for hex: String in bridged:
		expect.call(before.has_trace(hex, "wheel"), "1.5 舟桥在战斗面时 %s 有 wheel trace" % hex)
	for id: String in pontoons:
		units[id]["mode"] = "move"
	var after: RefCounted = CampaignSupply.trace_network(state, data, "soviet", "wheel")
	expect.call(after != before, "舟桥切移动面后缓存键必须换网，不能复用旧桥")
	for hex: String in bridged:
		expect.call(not after.has_trace(hex, "wheel"),
			"1.5 舟桥切移动面后 %s 失去 wheel trace" % hex)
	var fresh: RefCounted = CampaignSupply.network_for(state, data, "soviet")
	for hex: String in bridged:
		expect.call(after.has_trace(hex, "wheel") == fresh.has_trace(hex, "wheel"),
			"缓存网与新建网在 %s 上同口径" % hex)
	for id: String in pontoons:
		units[id].erase("mode")
	CampaignSupply._trace_network_cache.clear()


## 深拷贝初设包并摘掉舟桥能力，用来把 12.3a 的计距口径与专规 1.5 的桥层分开验证。
static func _without_pontoons(data: Dictionary) -> Dictionary:
	var copy: Dictionary = data.duplicate(true)
	var units: Dictionary = copy.get("opening", {}).get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		var abilities: Array = unit.get("abilities", [])
		if not abilities.has("pontoon"):
			continue
		var filtered: Array = []
		for ability: Variant in abilities:
			if str(ability) != "pontoon":
				filtered.append(ability)
		unit["abilities"] = filtered
	return copy
