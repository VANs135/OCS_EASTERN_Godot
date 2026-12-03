extends RefCounted

## TTW 1.2 / OCS 13.3a：SP 是合法铁路货物。SP 不能自己移动，只能按 token 装车、
## 沿铁路运输、在卸货格落成补给堆。用例用合成四格铁路（h1–h4），h2 为村庄、h4 为城市。

const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var data := _fixture_data()
	var state := _fixture_state()

	# 1) 装 4 token（= 1 SP）从 h1 上车，补给堆从 8 降到 4。
	var loaded := CampaignRailTransport.apply(state, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "supplyHex": "h1", "tokens": 4}, data)
	expect.call(loaded.ok, "SP 可以从铁路格装车：" + str(loaded.get("errorMessage", "")))
	if not loaded.ok:
		return
	expect.call(int(loaded.value.opening.dumps["supply:axis:h1"].tokens) == 4, "装车扣 4 token")
	expect.call(int(loaded.value.railTransport.aboardSp.tokens) == 4, "车上记 4 token")

	# 2) 沿铁路移动 h1→h2：4 token = 1 SP = 1 点运力。
	var moved: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "path": ["h1", "h2"]}, data)
	expect.call(moved.ok, "SP 沿铁路移动：" + str(moved.get("errorMessage", "")))
	expect.call(float(moved.value.railTransport.used) == 1.0, "1 SP 扣 1 点运力")
	expect.call(str(moved.value.railTransport.aboardSp.hex) == "h2", "车上的货停在 h2")

	# 3) 在 h2（村庄、本方控制）卸货，落成 4 token 补给堆。
	var unloaded: Dictionary = CampaignRailTransport.apply(moved.value, "axis",
		{"type": CampaignRailTransport.TYPE_UNLOAD, "railPathToSourceClear": true}, data)
	expect.call(unloaded.ok, "SP 可以在村庄卸货：" + str(unloaded.get("errorMessage", "")))
	expect.call(int(unloaded.value.opening.dumps["supply:axis:h2"].tokens) == 4, "h2 得到 4 token")
	expect.call((unloaded.value.railTransport.aboardSp as Dictionary).is_empty(), "卸完清空车上货")

	# 4) 空车不能移动，也不存在“SP 自己走”。
	var bare: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_MOVE, "path": ["h1", "h2"]}, data)
	expect.call(not bare.ok and str(bare.get("errorCode")) == "rail_aboard", "没有装货不能走铁路")

	# 5) 一格补给不足时整笔拒绝。
	var short: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "supplyHex": "h1", "tokens": 12}, data)
	expect.call(not short.ok and str(short.get("errorCode")) == "rail_supply", "补给不足不装车")

	# 6) 非铁路格不能装车。
	var off_rail: Dictionary = CampaignRailTransport.apply(_fixture_state(), "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "supplyHex": "f1", "tokens": 4}, data)
	expect.call(not off_rail.ok and str(off_rail.get("errorCode")) == "rail_hex", "非铁路格不能装补给")

	# 7) 同一趟不能压两批补给。
	var twice: Dictionary = CampaignRailTransport.apply(loaded.value, "axis",
		{"type": CampaignRailTransport.TYPE_LOAD, "supplyHex": "h1", "tokens": 4}, data)
	expect.call(not twice.ok and str(twice.get("errorCode")) == "rail_aboard", "车上只装一批补给")


## h1(Open)—h2(Village)—h3(Open)—h4(Major City) 一条标准轨铁路；f1 是铁路外空地。
static func _fixture_data() -> Dictionary:
	var gauge := {}
	return {"view": {
		"mapGraph": {
			"neighbors": {"h1": ["h2", "f1"], "h2": ["h1", "h3"], "h3": ["h2", "h4"],
				"h4": ["h3"], "f1": ["h1"]},
			"edges": {"h1|h2": {"rail": "single"}, "h2|h3": {"rail": "single"},
				"h3|h4": {"rail": "single"}},
			"railGauge": gauge,
			"terrains": {"h1": ["Open"], "h2": ["Village"], "h3": ["Open"],
				"h4": ["Major City"], "f1": ["Open"]}},
		"railGauge": gauge}}


static func _fixture_state() -> Dictionary:
	return {
		"kind": "playing",
		"turn": 1,
		"cursor": {"phase": "movement", "phasing": "axis"},
		"supplyDumps": {"axis": {"h1": 8}},
		"opening": {
			"units": {},
			"hexControl": {"h1": "axis", "h2": "axis", "h3": "axis", "h4": "axis"},
			"dumps": {"supply:axis:h1": {"side": "axis", "tokens": 8,
				"location": "on-map", "hex": "h1"}}},
	}
