extends RefCounted

## 剧本 01「第聂伯河战役」的原生盘面投影：初设盘面 + 预回合 + 增援日程 + 突破/移动入口。
## 战役图用 A–D 合版扫描图与资料库实测格心，与 S08 的印刷网格分开。
## 战斗及之后的阶段仍未迁移，因此那些阶段只投影、不给操作。

const ScorpionView := preload("res://scripts/view/scorpion_view.gd")
const TtwRecordTrack := preload("res://scripts/view/ttw_record_track.gd")
const CampaignLayout := preload("res://scripts/view/campaign_layout.gd")
const CampaignReinforcement := preload("res://works/third-winter/rules/campaign_reinforcement.gd")
const CampaignScenarioFlags := preload("res://works/third-winter/rules/campaign_scenario_flags.gd")
const CampaignSetup := preload("res://works/third-winter/rules/campaign_setup.gd")
const Losses := preload("res://works/third-winter/rules/campaign_combat_losses.gd")
const CampaignSupplyPhase := preload("res://works/third-winter/rules/campaign_supply_phase.gd")
const CampaignFuel := preload("res://works/third-winter/rules/campaign_fuel.gd")
const JansenFuel := preload("res://scripts/rules/series/jansen_fuel.gd")
const SeriesFuel := preload("res://scripts/rules/series/fuel.gd")
const CampaignMovement := preload("res://works/third-winter/rules/campaign_movement.gd")
const CampaignCapture := preload("res://works/third-winter/rules/campaign_capture.gd")
const CampaignSupplyStage := preload("res://works/third-winter/rules/campaign_supply_stage.gd")
const CampaignRebuild := preload("res://works/third-winter/rules/campaign_rebuild.gd")
const CampaignRvgk := preload("res://works/third-winter/rules/campaign_rvgk.gd")
const CampaignKampfgruppe := preload("res://works/third-winter/rules/campaign_kampfgruppe.gd")
const CampaignRailTransport := preload("res://works/third-winter/rules/campaign_rail_transport.gd")
const RebuildView := preload("res://scripts/view/dnieper_rebuild_view.gd")
const Reserve := preload("res://works/third-winter/rules/campaign_reserve.gd")
const FrontBarrage := preload("res://works/third-winter/rules/campaign_front_barrage.gd")
const FrontBoundary := preload("res://works/third-winter/rules/campaign_front_boundary.gd")
const FrontGeometry := preload("res://works/third-winter/rules/campaign_front_geometry.gd")
const DnieperMenu := preload("res://scripts/view/dnieper_menu.gd")
const Campaign := preload("res://works/third-winter/rules/campaign.gd")
const Rumania := preload("res://works/third-winter/rules/campaign_rumania.gd")
const CampaignExtenders := preload("res://works/third-winter/rules/campaign_extenders.gd")
const Transport := preload("res://works/third-winter/rules/transport_points.gd")
const UnitModel := preload("res://scripts/rules/series/contracts/unit_model.gd")
const CampaignScenarioRules := preload("res://works/third-winter/rules/campaign_scenario_rules.gd")
const CampaignPanzerLoss := preload("res://works/third-winter/rules/campaign_panzer_loss.gd")
const CampaignAirPlacement := preload("res://works/third-winter/rules/campaign_air_placement.gd")
const CampaignSetupChoice := preload("res://works/third-winter/rules/campaign_setup_choice.gd")
const CampaignFortress := preload("res://works/third-winter/rules/campaign_fortress.gd")
const CampaignAirRefit := preload("res://works/third-winter/rules/campaign_air_refit.gd")
const CampaignAirOperations := preload("res://works/third-winter/rules/campaign_air_operations.gd")
const DropPlan := preload("res://works/third-winter/rules/drop_plan.gd")
const CampaignVolga := preload("res://works/third-winter/rules/campaign_volga.gd")
const CampaignKherson := preload("res://works/third-winter/rules/campaign_kherson_ferry.gd")
const CampaignKessel := preload("res://works/third-winter/rules/campaign_kessel.gd")
const CampaignAirfieldWork := preload("res://works/third-winter/rules/campaign_airfield_work.gd")
const CampaignHedgehogs := preload("res://works/third-winter/rules/campaign_hedgehogs.gd")
const CampaignBridgehead := preload("res://works/third-winter/rules/campaign_bridgehead.gd")
const CampaignPosture := preload("res://works/third-winter/rules/campaign_posture.gd")
const CampaignVictory := preload("res://works/third-winter/rules/campaign_victory.gd")


## 2.1b / 06 p.43：盒外空军基地没有地图格号，补给方案里用可读名称。
static func _supply_site_label(hex: String) -> String:
	if hex == "off-map-air:rumania":
		return "罗马尼亚空军盒"
	if hex == "off-map-air:east":
		return "苏军离图空军盒"
	return hex


static func project(record: Dictionary, selection: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var state: Dictionary = record.state
	var table: Dictionary = data.view.get("hexLayout", {})
	var layout := func(hex: String) -> Dictionary: return CampaignLayout.layout(table, hex)
	var stacks: Array = ScorpionView.map_stacks(state, data, layout)
	var frame := {
		"trackers": [], "inventories": [], "aidCounters": [],
		"auxiliaryCards": auxiliary_cards(state, data, viewer),
		"mapStacks": stacks, "selectedUnits": [], "targets": [], "route": [],
	}
	frame.merge(link_fields(state, data, viewer, selection), true)
	var boundary_lines := _front_boundary_lines(state, data)
	if not boundary_lines.is_empty():
		frame["frontBoundaryLines"] = boundary_lines
	var draft: Variant = selection.get("frontDraw")
	if draft is Dictionary and not (draft as Dictionary).is_empty():
		var drawn := _front_boundary_draft(draft, state, data)
		frame["frontBoundaryDraft"] = drawn
		frame["frontBoundaryHint"] = str(drawn.get("hint", ""))
	var setup_info := _setup_view(state, data, selection, viewer, int(record.revision))
	if not setup_info.is_empty() and str(selection.get("setupAir", "")) != "":
		for raw_base: Variant in setup_info.get("usableHexBases", []):
			var base_hex := str(raw_base)
			var base_point: Dictionary = layout.call(base_hex)
			if not base_point.is_empty():
				frame.targets.append(base_point)
	elif not setup_info.is_empty() and str(selection.get("setupChoice", "")) != "":
		var picked_choice := str(selection.get("setupChoice", ""))
		for raw_choice: Variant in setup_info.get("choices", []):
			if not raw_choice is Dictionary or str((raw_choice as Dictionary).get("id", "")) != picked_choice:
				continue
			for raw_hex: Variant in (raw_choice as Dictionary).get("candidates", []):
				var candidate_point: Dictionary = layout.call(str(raw_hex))
				if not candidate_point.is_empty():
					frame.targets.append(candidate_point)
			break
	var front_barrage := FrontBarrage.active(state)
	if not front_barrage.is_empty():
		if viewer == "soviet":
			frame.selectedUnits = selection.get("frontBatteries", [])
		var center := str(front_barrage.center)
		frame["frontBarrageCenter"] = layout.call(center)
		var neighbors: Dictionary = data.view.get("mapGraph", {}).get("neighbors", {})
		for hex: String in neighbors.get(center, []):
			var position: Dictionary = layout.call(hex)
			if not position.is_empty() and hex not in front_barrage.targets:
				frame.targets.append(position)
	var selected: Variant = selection.get("hex")
	if selected is String and not str(selected).is_empty():
		var placement: Dictionary = layout.call(str(selected))
		if not placement.is_empty():
			var marked := placement.duplicate()
			marked["hex"] = str(selected)
			frame.selectedHex = marked
	var scenario: Dictionary = data.view.get("scenario", {})
	var cursor: Dictionary = state.get("cursor", {})
	var turn := int(state.get("turn", 1))
	var date := str(state.get("when", {}).get("date", ""))
	var label := _phase_label(cursor, state)
	var rebuild: Variant = CampaignRebuild.options(state, viewer, data)
	var roster := RebuildView.roster(rebuild, state, data) if rebuild is Dictionary else _roster(state, data, viewer)
	var unit_id := str(selection.get("unitId", ""))
	var selected_hex := str(selection.get("hex", ""))
	frame["selectedHexInfo"] = _hex_info(state, data, selected_hex, stacks)
	var stack := []
	if selected_hex != "":
		for row: Dictionary in roster:
			if str(row.get("hex", "")) == selected_hex:
				stack.append(row)
	var actions := _actions(record, data, selection, viewer, rebuild)
	# 夺取窗口/吸收窗口期间只留窗口行，其它阶段行不加（会话层同样会拒）。
	var capture_queue: Variant = state.get("capturePending")
	var capture_blocked: bool = capture_queue is Array and not (capture_queue as Array).is_empty()
	var absorb_blocked: bool = state.get("breakdownAbsorb") is Dictionary
	if not capture_blocked and not absorb_blocked:
		actions.append_array(_fortress_rows(state, data, viewer, selection, int(record.revision)))
		actions.append_array(_front_assignments(state, data, viewer, unit_id, int(record.revision)))
	var rvgk_boxes: Dictionary = CampaignRvgk.contents(state, data, viewer)
	var hex_table: Dictionary = data.view.get("hexLayout", {})
	for box_id: String in (rvgk_boxes.get("boxes", {}) as Dictionary):
		var entry: Dictionary = rvgk_boxes.boxes[box_id]
		var marker := str(entry.get("marker", ""))
		if marker != "":
			entry["point"] = CampaignLayout.layout(hex_table, marker)
	var boundary_control := {}
	if FrontBarrage.assignment_window(state, viewer) and FrontBoundary.editable(state):
		var boundary_label := "划定方面军边界（点两个格心）"
		if FrontBoundary.configured(state):
			boundary_label = "重划方面军边界（默认沿用上回合，可改）"
		boundary_control = {"key": "front-boundary:begin:%d" % int(record.revision),
			"label": boundary_label}
	var breakdown_stock: Array = []
	if data.get("view", {}).get("breakdownRows") is Array and not (data.view.breakdownRows as Array).is_empty():
		breakdown_stock = ScorpionView.breakdown_stock(state.get("opening", {}).get("units", {}),
			state.get("opening", {}).get("pieces", []), data)
	return {
		"protocolVersion": 1, "revision": int(record.revision), "actor": viewer,
		"headline": "%s · 第 %d 回合 · %s · %s" % [str(scenario.get("title", "第聂伯河战役")), turn, date, label],
		"phase": label, "phaseId": _phase_id(cursor),
		"status": _status(state, data, viewer, label),
		"airRefit": _air_refit_view(state, data, selection, viewer),
		"combatInfo": _combat_info(state, data),
		"initiativeInfo": _initiative_info(state, data),
		"roster": roster, "stack": stack, "stacking": [], "unitId": unit_id if unit_id != "" else null,
		"unitIds": [unit_id] if unit_id != "" else [], "hex": selected_hex if selected_hex != "" else null,
		"route": [],
		"actions": actions, "menu": [],
		"frontBoundaryControl": boundary_control,
		"ended": cursor.get("phase") == "ended", "victory": state.get("victory"),
		"rebuild": rebuild,
		"reserveMarkers": Reserve.balance(state.get("opening", {}).get("units", {}), data),
		"rvgkBoxes": rvgk_boxes,
		"frontBarrageMarkers": FrontBarrage.markers(state, data) if FrontBarrage.window_open(state, viewer) else [],
		"frontBarrage": front_barrage,
		"setupInfo": setup_info,
		"transportStock": [], "breakdownStock": breakdown_stock, "frame": frame,
	}


## 辅助卡印面上的标记图：战役包的 catalog.markers 只有补给/基地等条目，轨道标记在视图层回退。
## 键沿用 08 目录里同一枚标记的名字，值为 [正面, 背面]；08 目录里有的仍以目录为准。
const CAMPAIGN_MARKER_ASSETS := {
	"Year": ["TTW S7 R14 C10.png", "TTW S7 R14 C10B.png"],
	"Month": ["month.png", ""],
	"Turn": ["TTW S7 R14 C13.png", "TTW S7 R14 C13B.png"],
	"Player Turn": ["TTW S7 R14 C12.png", "TTW S7 R14 C12B.png"],
	"Ground": ["ground.png", ""],
	"Flight": ["flight.png", ""],
	"Axis Reserves Tracker": ["Reserves AvailX.png", "Reserves AvailXB.png"],
	"Soviet Reserves Tracker": ["Reserves Avail.png", "Reserves AvailB.png"],
	"German Pax Tracker": ["TTW S7 R11 C09.png", "TTW S7 R11 C09B.png"],
	"Axis Allies Pax Tracker": ["TTW S7 R11 C10.png", "TTW S7 R11 C10B.png"],
	"German Tiger Eq Tracker": ["TTW S7 R11 C08.png", "TTW S7 R11 C08B.png"],
	"Soviet Pax Tracker": ["TTW S7 R02 C10.png", "TTW S7 R02 C10B.png"],
	"Axis Rail Cap SP": "TTW S7 R14 C14.png",
	"Axis Rail Cap T": "TTW S7 R13 C14.png",
	"Soviet Rail Cap SP": "TTW S7 R14 C15.png",
	"Soviet Rail Cap T": "TTW S7 R13 C15.png",
	"1st Ukr Arty Ready": ["TTW S7 R01 C05.png", "TTW S7 R01 C05B.png"],
	"2nd Ukr Arty Ready": ["TTW S7 R01 C06.png", "TTW S7 R01 C06B.png"],
	"3rd Ukr Arty Ready": ["TTW S7 R01 C07.png", "TTW S7 R01 C07B.png"],
	"4th Ukr Arty Ready": ["TTW S7 R01 C08.png", "TTW S7 R01 C08B.png"],
	"Front 1": ["1 UKR.png", "1 UKRB.png"],
	"Front 2": ["2 UKR.png", "2 UKRB.png"],
	"Front 3": ["3 UKR.png", "3 UKRB.png"],
	"Front 4": ["4 UKR.png", "4 UKRB.png"],
}
## 「苏军离图」卡上方面军 / 炮兵弹幕标记轨的印格中心（卡图像素）。
const FRONT_ORDINALS := ["1st", "2nd", "3rd", "4th"]
const OFFENSIVE_TRACK_ORIGIN := Vector2(250.5, 600.0)
const OFFENSIVE_TRACK_PITCH := 75.0
const OFFENSIVE_REGROUP_REQUIRED := Vector2(932.0, 595.0)
const REGROUPING_TRACK_CENTERS := [Vector2(452.0, 790.0), Vector2(525.0, 790.0), Vector2(599.0, 790.0)]
const REGROUPING_READY_SLOTS := [Vector2(677.5, 743.0), Vector2(729.0, 743.0),
	Vector2(677.5, 833.0), Vector2(729.0, 833.0)]
const BARRAGE_TRACK_ORIGIN := Vector2(246.0, 992.0)
const BARRAGE_TRACK_PITCH := 75.0
const BARRAGE_READY_SLOTS := [Vector2(906.5, 941.5), Vector2(947.5, 941.5),
	Vector2(906.5, 1031.0), Vector2(947.5, 1031.0)]
## 一格宽度不够并排两枚时用的槽内网格（印格都是竖长框）。
const SLOT_BOX := Vector2(64.0, 126.0)
## 1.3：Axis Off Map 卡印好的 Rumania - Off Map Air Box（标定 B16: 738,582,180,153）的四格区。
const RUMANIA_AIR_BOX_AREA := Rect2(742.0, 612.0, 172.0, 118.0)
## 06 p.43 / 09：苏军离图空军基地没有印格，借用苏联离图卡 Special Truck Extenders 左侧留白。
const SOVIET_AIR_BOX_AREA := Rect2(26.0, 268.0, 290.0, 156.0)
const SOVIET_AIR_BOX_CAPTION := Vector2(28.0, 244.0)


static func _card_marker_asset(data: Dictionary, ref: String, face: String = "combat") -> String:
	var asset := ScorpionView._marker_asset(data, ref, face)
	if asset != "":
		return asset
	var entry: Variant = CAMPAIGN_MARKER_ASSETS.get(ref)
	if entry is Array:
		var faces: Array = entry
		return str(faces[1]) if face == "move" and faces.size() > 1 else str(faces[0])
	return str(entry) if entry != null else ""


## 08 同款：年、半年轨月/日、玩家回合、地况、飞行；战役日期取自 state.when（初设回退 firstTurn）。
static func _turn_stamp(state: Dictionary, data: Dictionary) -> Dictionary:
	var first: Dictionary = data.view.get("firstTurn", {})
	var when: Variant = state.get("when")
	var date := str((when as Dictionary).get("date", "")) if when is Dictionary else ""
	var raw_turn: Variant = state.get("turn")
	var number := int(raw_turn) if raw_turn != null else 0
	var dates: Array = data.view.get("turnDates", data.view.get("dates", []))
	if date == "" and number >= 1 and number <= dates.size():
		date = str(dates[number - 1])
	if date == "":
		date = str(first.get("date", ""))
	if number <= 0:
		number = int(first.get("number", 1))
	return {"turn": number, "date": date}


## 半年轨「Half-Week Record」只有 9 个印格（1/5/8/12/15/19/22/26/29），日期落在别处时取最近的一格。
static func _day_slot(date: String) -> float:
	var days := [1, 5, 8, 12, 15, 19, 22, 26, 29]
	var day := int(date.substr(8, 2)) if date.length() >= 10 else 1
	var best := 0
	for index in days.size():
		if absi(int(days[index]) - day) < absi(int(days[best]) - day):
			best = index
	return 120.5 + float(best) * 90.0


## 壳按 (x, y)+size 摆放，而印位是印格中心：这里统一换算成左上角，标记才落在格内。
static func _at_center(center: Vector2, size: float) -> Dictionary:
	return {"x": center.x - size * 0.5, "y": center.y - size * 0.5, "size": size}


static func _turn_weather_card(state: Dictionary, data: Dictionary) -> Dictionary:
	var stamp := _turn_stamp(state, data)
	var date := str(stamp.date)
	var first: Dictionary = data.view.get("firstTurn", {})
	var weather: Variant = state.get("weather")
	if not (weather is Dictionary):
		weather = first
	var ground := str((weather as Dictionary).get("ground", ""))
	var flight := str((weather as Dictionary).get("flight", ""))
	var card := {"counters": [], "captions": []}
	# 印位（Turn Record b.jpg，卡图像素）：年格 70–143 × 83–155，月格 90 间距，日格同间距。
	card.counters.append(_stamp_counter(_at_center(Vector2(106.5, 119.0), 50.0), "track-year",
		"track:year", date.substr(0, 4), _card_marker_asset(data, "Year", "move")))
	var month := int(date.substr(5, 2)) if date.length() >= 7 else 0
	var month_slot := (month - 9) if month >= 9 else (month + 3)
	card.counters.append(_stamp_counter(_at_center(
		Vector2(247.5 + 90.0 * float(clampi(month_slot, 0, 7)), 122.0), 42.0), "track-month",
		"track:month", date.substr(0, 7), _card_marker_asset(data, "Month")))
	card.counters.append(_stamp_counter(_at_center(Vector2(_day_slot(date), 311.5), 36.0),
		"track-turn", "track:turn", "第 %d 回合 · %s" % [int(stamp.turn), date],
		_card_marker_asset(data, "Turn")))
	var cursor: Dictionary = state.get("cursor", {})
	if cursor.has("phasing") and cursor.has("first"):
		var player_turn := 1 if str(cursor.get("phasing")) == str(cursor.get("first")) else 2
		card.counters.append(_stamp_counter(_at_center(Vector2(795.0, 219.0), 51.0),
			"track-player-turn", "track:player-turn", "第 %d 个玩家回合" % player_turn,
			_card_marker_asset(data, "Player Turn", "move" if player_turn == 2 else "combat")))
	var grounds := {"dry": [379.0, "干燥"], "mud": [462.0, "泥泞"],
		"freeze": [546.5, "冻结"], "thaw": [630.5, "解冻"]}
	var ground_slot: Array = grounds.get(ground, [379.0, ground])
	card.counters.append(_stamp_counter(_at_center(Vector2(float(ground_slot[0]), 501.0), 43.0),
		"track-ground", "track:ground", str(ground_slot[1]), _card_marker_asset(data, "Ground")))
	var flights := {"normal": [737.5, "正常飞行"], "limited": [817.0, "飞行受限"],
		"none": [903.5, "禁飞"]}
	var flight_slot: Array = flights.get(flight, [737.5, flight])
	card.counters.append(_stamp_counter(_at_center(Vector2(float(flight_slot[0]), 656.0), 41.0),
		"track-flight", "track:flight", str(flight_slot[1]), _card_marker_asset(data, "Flight")))
	return card


static func _stamp_counter(at: Dictionary, id: String, link: String, label: String, asset: String) -> Dictionary:
	return {"id": id, "link": link, "label": label, "asset": asset,
		"x": float(at.x), "y": float(at.y), "size": float(at.size)}


## 死人堆：地面单位看 deadPile，飞机看 location.kind = dead-pile（与 08 inventories 同源）。
static func _dead_counters(state: Dictionary, data: Dictionary, side: String) -> Array:
	var opening: Dictionary = state.get("opening", {})
	var definitions: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	var counters: Array = []
	var units: Dictionary = opening.get("units", {})
	for id: String in units:
		var unit: Dictionary = units[id]
		if str(unit.get("side", "")) != side or not bool(unit.get("deadPile", false)):
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		counters.append({"id": id, "asset": str(definition.get("faces", {}).get("combat", "")),
			"label": str(definition.get("name", id))})
	for raw: Variant in opening.get("pieces", []):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("side", "")) != side:
			continue
		var location: Variant = piece.get("location", {})
		if not (location is Dictionary) or str((location as Dictionary).get("kind", "")) != "dead-pile":
			continue
		var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
		var faces: Dictionary = definition.get("faces", {})
		counters.append({"id": str(piece.get("id", "")),
			"asset": str(faces.get("move") if piece.get("reduced") else faces.get("combat")),
			"label": str(definition.get("name", piece.get("id", "")))})
	return counters


static func _dead_pile_card(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var contents := _dead_counters(state, data, side)
	var count := contents.size()
	var columns: int = max(1, int(ceil(sqrt(count * 1.4)))) if count else 1
	var rows: int = max(1, int(ceil(float(count) / float(columns))))
	var pitch: float = minf(76.0, minf(840.0 / float(columns), 480.0 / float(rows)))
	var counters: Array = []
	for index in count:
		var counter: Dictionary = (contents[index] as Dictionary).duplicate()
		counter["link"] = "dead:%s" % side
		counter["x"] = 65.0 + pitch * float(index % columns)
		counter["y"] = 130.0 + pitch * float(int(index / columns))
		counter["size"] = pitch - 6.0
		counters.append(counter)
	return {"counters": counters, "captions": []}


## 同一印格里有多枚标记时按网格摊开；印格是竖长框，取能给出最大标记面的列数（2 枚就竖排）。
static func _slot_layout(slot: Vector2, members: Array, box: Vector2 = SLOT_BOX) -> void:
	var count := members.size()
	if count <= 0:
		return
	var cols := 1 if count == 1 else (2 if _grid_cell(count, box, 2) > _grid_cell(count, box, 1) else 1)
	var rows: int = int(ceil(float(count) / float(cols)))
	var cell := _grid_cell(count, box, cols)
	var total := Vector2(float(cols) * cell + float(cols - 1) * 2.0,
		float(rows) * cell + float(rows - 1) * 2.0)
	for index in count:
		var counter: Dictionary = members[index]
		counter["x"] = slot.x - total.x * 0.5 + float(index % cols) * (cell + 2.0)
		counter["y"] = slot.y - total.y * 0.5 + float(int(index / cols)) * (cell + 2.0)
		counter["size"] = cell


static func _grid_cell(count: int, box: Vector2, cols: int) -> float:
	var rows: int = int(ceil(float(count) / float(cols)))
	return minf(60.0, minf((box.x - 4.0 * float(cols)) / float(cols),
		(box.y - 4.0 * float(rows)) / float(rows)))


static func _append_slot(slots: Dictionary, slot: Vector2, counter: Dictionary) -> void:
	if not slots.has(slot):
		slots[slot] = []
	(slots[slot] as Array).append(counter)


## 地图外卡 General Record Track：预备上限、补员点余额、双方铁路运力余量。
## 个位/十位用同一枚标记的 x1 / +10 面；铁路运力按 1 SP = 4 T 用 SP/T 两面。
static func _record_track_counters(card: Dictionary, state: Dictionary, data: Dictionary, side: String) -> void:
	var slots: Dictionary = TtwRecordTrack.new_slots()
	var axis: bool = side == "axis"
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var balance: Dictionary = Reserve.balance(units, data).get(side, {})
	var limit := int(balance.get("limit", 0))
	var tracker := "Axis Reserves Tracker" if axis else "Soviet Reserves Tracker"
	TtwRecordTrack.push_value(slots, side, limit,
		_card_marker_asset(data, tracker, "combat"), _card_marker_asset(data, tracker, "move"),
		"reserve-count:%s" % side, "reserve:%s" % side, "预备标记上限")
	var pools: Dictionary = state.get("campaign", {}).get("replacementPools", {}).get(side, {})
	if axis:
		TtwRecordTrack.push_value(slots, side, int(pools.get("pax", 0)),
			_card_marker_asset(data, "German Pax Tracker", "combat"),
			_card_marker_asset(data, "German Pax Tracker", "move"),
			"pax:axis:german", "pax:axis:german", "德军人员补充点")
		TtwRecordTrack.push_value(slots, side, int(pools.get("allyPax", 0)),
			_card_marker_asset(data, "Axis Allies Pax Tracker", "combat"),
			_card_marker_asset(data, "Axis Allies Pax Tracker", "move"),
			"pax:axis:ally", "pax:axis:ally", "轴心盟军人员补充点")
		TtwRecordTrack.push_value(slots, side, int(pools.get("tiger", 0)),
			_card_marker_asset(data, "German Tiger Eq Tracker", "combat"),
			_card_marker_asset(data, "German Tiger Eq Tracker", "move"),
			"pax:axis:tiger", "pax:axis:tiger", "德军虎式装备补充点")
	else:
		TtwRecordTrack.push_value(slots, side, int(pools.get("pax", 0)),
			_card_marker_asset(data, "Soviet Pax Tracker", "combat"),
			_card_marker_asset(data, "Soviet Pax Tracker", "move"),
			"pax:soviet", "pax:soviet", "苏军人员补充点")
	var turn := int(state.get("turn", 1))
	var remaining: float = CampaignRailTransport.remaining(state, side, turn)
	if remaining >= 0.0:
		TtwRecordTrack.push_rail(slots, side, remaining,
			_card_marker_asset(data, "Axis Rail Cap SP" if axis else "Soviet Rail Cap SP"),
			_card_marker_asset(data, "Axis Rail Cap T" if axis else "Soviet Rail Cap T"),
			"railcap:%s" % side, "railcap:%s" % side,
			"轴心铁路运力" if axis else "苏军铁路运力")
	TtwRecordTrack.flush(card, slots, side)


## 预备标记行：按限额把可用预备标记在 Reserve Markers 条内居中排开；
## 上限本身由 General Record Track 的 Available 十位/个位标记记录。
static func _reserve_counters(card: Dictionary, state: Dictionary, data: Dictionary, side: String) -> void:
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var balance: Dictionary = Reserve.balance(units, data).get(side, {})
	var available := int(balance.get("available", 0))
	var axis: bool = side == "axis"
	var left: float = (204.0 if axis else 146.0) + 4.0
	var right: float = 958.0 if axis else 950.0
	var center_y := 854.0 if axis else 1178.0
	var reserve_link := "reserve:%s" % side
	var width := right - left
	var pitch: float = minf(88.0, width / float(maxi(available, 1)))
	var marker_size: float = minf(50.0, pitch - 4.0)
	var start_x: float = left + (width - pitch * float(available)) * 0.5 + (pitch - marker_size) * 0.5
	for index in available:
		card.counters.append({"id": "reserve:%s:%d" % [side, index], "link": reserve_link,
			"label": "可用预备标记",
			"asset": _card_marker_asset(data, "Axis Reserve" if axis else "Sov Reserve"),
			"x": start_x + pitch * float(index), "y": center_y - marker_size * 0.5, "size": marker_size})


## 3.3c–e：方面军标记按姿态落在 Turns Offensive 1–10 / Turns Regrouping 1–3 / Ready；
## 正面「Turns Offensive」、背面「Turns Regrouping」（与图上 Front HQ 翻面同一对图）。
static func _front_counters(card: Dictionary, state: Dictionary, data: Dictionary) -> void:
	var fronts: Array = FrontBarrage.fronts(state, data)
	if fronts.is_empty():
		return
	var offensive_slots: Dictionary = {}
	var regrouping_slots: Dictionary = {}
	var ready: Array = []
	for raw: Variant in fronts:
		if not raw is Dictionary:
			continue
		var front: Dictionary = raw
		var number := int(front.get("front", 0))
		if number < 1 or number > 4:
			continue
		var posture := str(front.get("posture", ""))
		var turns := int(front.get("turnsInPosture", 0))
		var at_offensive: bool = posture == "offensive"
		# 3.3e：守势计时按回合递增，满最短回合数（3）之后的下一次推进才进卡面 Ready
		# （原例 1 Oct 切 Regrouping → 12 Oct 才可回 Offensive），所以是严格大于。
		var can_switch: bool = (not at_offensive) \
			and turns > int(front.get("minTurnsInPosture", CampaignPosture.MIN_TURNS))
		# 印面 Ready 四个格画的是正面（Turns Offensive）：守势计时越过最短回合数即进 Ready。
		var label := "进攻" if at_offensive else ("守势 · 可转进攻" if can_switch else "守势")
		var counter := {"id": "front:%d" % number, "link": "front:%d" % number,
			"label": "%d 乌克兰方面军 · %s" % [number, label],
			"asset": _card_marker_asset(data, "Front %d" % number,
				"combat" if (at_offensive or can_switch) else "move")}
		if at_offensive:
			# 卡面 Turns Offensive 有 1–9 九格数字格，右侧红格「10 Regroup Required」是
			# 计时越过上限（第 10 格）才落的位置；9 回合时仍显示在 9 号格。
			var slot: Vector2 = OFFENSIVE_REGROUP_REQUIRED \
				if turns > int(front.get("maxOffensiveTurns", CampaignPosture.MAX_OFFENSIVE_TURNS)) \
				else OFFENSIVE_TRACK_ORIGIN + Vector2(OFFENSIVE_TRACK_PITCH * float(clampi(turns, 1, 9) - 1), 0.0)
			_append_slot(offensive_slots, slot, counter)
		elif can_switch:
			# 守势已满最短回合数：进 Ready（下次苏军增援阶段段首可转进攻）。
			ready.append(counter)
			counter["slot"] = REGROUPING_READY_SLOTS[number - 1]
		else:
			_append_slot(regrouping_slots, REGROUPING_TRACK_CENTERS[clampi(turns, 1, 3) - 1], counter)
	for slot: Vector2 in offensive_slots:
		_slot_layout(slot, offensive_slots[slot])
		card.counters.append_array(offensive_slots[slot])
	for slot: Vector2 in regrouping_slots:
		_slot_layout(slot, regrouping_slots[slot])
		card.counters.append_array(regrouping_slots[slot])
	for counter: Dictionary in ready:
		var slot: Vector2 = counter.get("slot")
		counter.erase("slot")
		var size := 42.0
		counter["x"] = slot.x - size * 0.5
		counter["y"] = slot.y - size * 0.5
		counter["size"] = size
		card.counters.append(counter)


## 3.4a–b：炮兵弹幕标记 Ready 时放在 Ready 区的印位（正面），未 Ready 时放计时轨（背面）。
## 计时轨 9 格自左向右推进：刚打完 = 第 1 格，到期 = 第 9 格（下一回合复位）。
## state 里存的是「应恢复回合号」（readyTurn / trackSlot），所以格号 = 10 - (应恢复回合 - 当前回合)。
static func _barrage_counters(card: Dictionary, state: Dictionary, data: Dictionary) -> void:
	var markers: Array = FrontBarrage.markers(state, data)
	if markers.is_empty():
		return
	var turn := int(_turn_stamp(state, data).turn)
	var track_slots: Dictionary = {}
	for raw: Variant in markers:
		if not raw is Dictionary:
			continue
		var marker: Dictionary = raw
		var number := int(marker.get("front", 0))
		if number < 1 or number > 4:
			continue
		var is_ready := str(marker.get("state", "")) == "ready"
		var counter := {"id": "artillery:%d" % number, "link": "barrage:%d" % number,
			"label": "%d 乌克兰方面军炮兵弹幕 · %s" % [number, "就绪" if is_ready else "未就绪"],
			"asset": _card_marker_asset(data, "%s Ukr Arty Ready" % FRONT_ORDINALS[number - 1],
				"combat" if is_ready else "move")}
		if is_ready:
			var slot: Vector2 = BARRAGE_READY_SLOTS[number - 1]
			var size := 36.0
			counter["x"] = slot.x - size * 0.5
			counter["y"] = slot.y - size * 0.5
			counter["size"] = size
			card.counters.append(counter)
		else:
			var due: Variant = marker.get("readyTurn")
			if due == null:
				due = marker.get("trackSlot")
			var slot_number: int = clampi(10 - (int(due) - turn), 1, 9)
			_append_slot(track_slots, BARRAGE_TRACK_ORIGIN + Vector2(BARRAGE_TRACK_PITCH * float(slot_number - 1), 0.0), counter)
	for slot: Vector2 in track_slots:
		_slot_layout(slot, track_slots[slot])
		card.counters.append_array(track_slots[slot])


static func _off_map_card(state: Dictionary, data: Dictionary, side: String, viewer: String) -> Dictionary:
	var card := {"counters": [], "captions": []}
	_record_track_counters(card, state, data, side)
	_reserve_counters(card, state, data, side)
	_off_map_air_counters(card, state, data, side, viewer)
	if side == "soviet":
		_front_counters(card, state, data)
		_barrage_counters(card, state, data)
	return card


## 离图空军盒里的本方飞机（战役态在 `state.opening.pieces`；顶层 `state.pieces` 是 08 旧口径）。
static func _off_map_air_pieces(state: Dictionary, side: String) -> Array:
	var pieces: Array = []
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("kind", "")) != "aircraft" or str(piece.get("side", "")) != side:
			continue
		var location: Variant = piece.get("location")
		if not (location is Dictionary) or str((location as Dictionary).get("kind", "")) != "off-map-air":
			continue
		pieces.append(piece)
	return pieces


## 离图空军盒的飞机上卡：轴心落在印好的罗马尼亚盒，苏军（06 东侧基地 / 09 初设）落在离图卡留白区。
## 对方盒内飞机不投影（与 08 inventories 的隐藏口径一致）；选中时与盒轨共用 link `air:<side>`。
static func _off_map_air_counters(card: Dictionary, state: Dictionary, data: Dictionary,
		side: String, viewer: String) -> void:
	if viewer != side:
		return
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var pieces: Array = _off_map_air_pieces(state, side)
	if pieces.is_empty():
		return
	var area: Rect2 = RUMANIA_AIR_BOX_AREA if side == "axis" else SOVIET_AIR_BOX_AREA
	if side == "soviet":
		card.captions.append({"x": SOVIET_AIR_BOX_CAPTION.x, "y": SOVIET_AIR_BOX_CAPTION.y,
			"text": "离图空军"})
	var cols := 1
	var cell := 0.0
	for candidate in range(1, mini(4, pieces.size()) + 1):
		var sized := _grid_cell(pieces.size(), area.size, candidate)
		if sized > cell:
			cell = sized
			cols = candidate
	var rows: int = int(ceil(float(pieces.size()) / float(cols)))
	var total := Vector2(float(cols) * cell + float(cols - 1) * 2.0,
		float(rows) * cell + float(rows - 1) * 2.0)
	var start: Vector2 = area.position + (area.size - total) * 0.5
	for index in pieces.size():
		var piece: Dictionary = pieces[index]
		var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
		var faces: Dictionary = definition.get("faces", {})
		var counter := {"id": str(piece.get("id", "")), "link": "air:%s" % side,
			"asset": str(faces.get("move") if piece.get("reduced") == true else faces.get("combat", "")),
			"label": str(definition.get("name", piece.get("id", ""))),
			"x": start.x + float(index % cols) * (cell + 2.0),
			"y": start.y + float(int(index / cols)) * (cell + 2.0), "size": cell}
		if piece.get("active") == false:
			counter["badges"] = [{"label": "非激活", "text": "停"}]
		card.counters.append(counter)


## 3.5a：RVGK 两盒的 Ready / Rebuilding 区按格网摆盒内单位；轴心视角只看到隐藏（空卡）。
static func _rvgk_area(card: Dictionary, state: Dictionary, data: Dictionary, box_id: String,
		rows: Variant, x0: float, y0: float, width: float, height: float) -> void:
	if not (rows is Array) or (rows as Array).is_empty():
		return
	var count: int = (rows as Array).size()
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var definitions: Dictionary = data.view.get("catalog", {}).get("definitions", {})
	var columns: int = max(1, int(ceil(sqrt(float(count) * width / height))))
	var grid_rows: int = max(1, int(ceil(float(count) / float(columns))))
	var pitch: float = minf(48.0, minf(width / float(columns), height / float(grid_rows)))
	var size: float = pitch - 4.0
	var start_x: float = x0 + (width - float(columns) * pitch) * 0.5 + (pitch - size) * 0.5
	var start_y: float = y0 + (height - float(grid_rows) * pitch) * 0.5 + (pitch - size) * 0.5
	for index in count:
		var row: Dictionary = rows[index]
		var unit_id := str(row.get("unitId", ""))
		var unit: Dictionary = units.get(unit_id, {})
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		card.counters.append({"id": unit_id, "link": "rvgk:%s" % box_id,
			"asset": str(definition.get("faces", {}).get("combat", "")),
			"label": str(row.get("name", unit_id)),
			"x": start_x + pitch * float(index % columns),
			"y": start_y + pitch * float(int(index / columns)), "size": size})


static func _rvgk_card(state: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	var card := {"counters": [], "captions": []}
	if viewer != "soviet":
		return card
	var contents: Dictionary = CampaignRvgk.contents(state, data, viewer)
	var boxes: Dictionary = contents.get("boxes", {})
	for index in CampaignRvgk.BOXES.size():
		var box_id: String = CampaignRvgk.BOXES[index]
		var entry: Dictionary = boxes.get(box_id, {})
		var x0 := 34.0 + 476.0 * float(index)
		_rvgk_area(card, state, data, box_id, entry.get("ready", []), x0, 132.0, 424.0, 276.0)
		_rvgk_area(card, state, data, box_id, entry.get("rebuilding", []), x0, 482.0, 424.0, 269.0)
	return card


static func auxiliary_cards(state: Dictionary, data: Dictionary, viewer: String) -> Dictionary:
	return {
		"axis-breakdowns": _breakdown_card(state, data, "axis"),
		"soviet-breakdowns": _breakdown_card(state, data, "soviet"),
		"axis-dead": _dead_pile_card(state, data, "axis"),
		"soviet-dead": _dead_pile_card(state, data, "soviet"),
		"axis-off-map": _off_map_card(state, data, "axis", viewer),
		"soviet-off-map": _off_map_card(state, data, "soviet", viewer),
		"soviet-rvgk": _rvgk_card(state, data, viewer),
		"turn-weather": _turn_weather_card(state, data),
	}


## TTW 1.6e / OCS 20.0：拆分卡印盒里按剩余可用量摆出拆分单位图片，徽标写剩余数（拆出/吸收后随动）。
static func _breakdown_card(state: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var card := {"counters": [], "captions": []}
	var view: Dictionary = data.get("view", {})
	if not (view.get("breakdownRows") is Array) or (view.get("breakdownRows") as Array).is_empty():
		return card
	var cards: Dictionary = view.get("breakdownCards", {}) if view.get("breakdownCards") is Dictionary else {}
	if not (cards.get(side) is Array) or (cards.get(side) as Array).is_empty():
		return card
	var opening: Dictionary = state.get("opening", {})
	var used := {}
	for id: String in (opening.get("units", {}) as Dictionary):
		var unit: Dictionary = opening.units[id]
		var definition := str(unit.get("definition", ""))
		if definition != "":
			used[definition] = int(used.get(definition, 0)) + 1
	for raw: Variant in (opening.get("pieces", []) as Array):
		if raw is Dictionary:
			var definition := str((raw as Dictionary).get("definition", ""))
			if definition != "":
				used[definition] = int(used.get(definition, 0)) + 1
	var stock := {}
	for raw: Variant in (view.get("breakdownRows") as Array):
		if raw is Dictionary and str((raw as Dictionary).get("side", "")) == side:
			stock[str((raw as Dictionary).get("definition", ""))] = raw
	var definitions: Dictionary = view.get("catalog", {}).get("definitions", {})
	for raw: Variant in (cards.get(side) as Array):
		if not raw is Dictionary:
			continue
		var box: Dictionary = raw
		var definition := str(box.get("definition", ""))
		var row: Variant = stock.get(definition)
		if row == null:
			continue
		var copies := int((row as Dictionary).get("copies", box.get("copies", 0)))
		var remaining := maxi(0, copies - int(used.get(definition, 0)))
		if remaining <= 0:
			continue
		var entry: Dictionary = definitions.get(definition, {})
		var size: float = minf(60.0, minf(float(box.get("w", 60.0)) - 8.0, float(box.get("h", 60.0)) - 8.0))
		size = maxf(size, 24.0)
		var pool := str((row as Dictionary).get("pool", ""))
		card.counters.append({
			"id": "breakdown-stock:%s:%s" % [side, definition],
			"link": "breakdown:%s:%s" % [side, definition],
			"label": "%s · 剩余 %d" % [str(entry.get("name", definition)), remaining],
			"asset": str((entry.get("faces", {}) as Dictionary).get("combat", "")),
			"x": float(box.get("x", 0.0)) + 4.0,
			"y": float(box.get("y", 0.0)) + (float(box.get("h", 0.0)) - size) * 0.5,
			"size": size,
			"badges": [{"label": "剩余 %s" % pool, "text": str(remaining)}]})
	return card


## 选中态在「辅助卡 / 盘面」共用同一个 link：带预备标记的单位 → 预备标记，RVGK 盒内单位 → 该盒。
static func _selection_link(state: Dictionary, selection: Dictionary, data: Dictionary) -> String:
	var explicit := str(selection.get("link", ""))
	if explicit != "":
		return explicit
	var unit_id: Variant = selection.get("unitId")
	if unit_id == null:
		return ""
	var unit: Variant = state.get("opening", {}).get("units", {}).get(str(unit_id))
	if not (unit is Dictionary):
		return ""
	if (unit as Dictionary).get("reserve") != null:
		return "reserve:%s" % str((unit as Dictionary).get("side", ""))
	var box_id := str((unit as Dictionary).get("rvgkBox", ""))
	if box_id != "":
		return "rvgk:%s" % box_id
	var definition := str((unit as Dictionary).get("definition", ""))
	var rows: Variant = data.get("view", {}).get("breakdownRows", [])
	if definition != "" and rows is Array:
		for raw: Variant in (rows as Array):
			if raw is Dictionary and str((raw as Dictionary).get("definition", "")) == definition:
				return "breakdown:%s:%s" % [str((unit as Dictionary).get("side", "")), definition]
	return ""


static func link_fields(state: Dictionary, data: Dictionary, viewer: String, selection: Dictionary) -> Dictionary:
	var link := _selection_link(state, selection, data)
	return {"boxItems": box_items(state, data, viewer), "link": link,
		"linkTargets": link_targets(state, data, link)}


## 卡上的盒内算子（死人堆、RVGK 盒内单位）不在 roster 上，但点它就是选中它：卡片、盒内和盘面一起亮。
static func box_items(state: Dictionary, data: Dictionary, viewer: String) -> Array:
	var items: Array = []
	for side: String in ["axis", "soviet"]:
		for raw: Variant in _dead_counters(state, data, side):
			var counter: Dictionary = raw
			items.append({"cell": 0, "id": str(counter.id), "link": "dead:%s" % side,
				"asset": counter.asset, "label": counter.label, "side": side, "badges": [], "kind": "piece"})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for raw: Variant in _off_map_air_pieces(state, viewer):
		var piece: Dictionary = raw
		var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
		var faces: Dictionary = definition.get("faces", {})
		var badges: Array = []
		if piece.get("active") == false:
			badges.append({"label": "非激活", "text": "停"})
		items.append({"cell": 0, "id": str(piece.get("id", "")), "link": "air:%s" % viewer,
			"asset": str(faces.get("move") if piece.get("reduced") == true else faces.get("combat", "")),
			"label": str(definition.get("name", piece.get("id", ""))), "side": viewer,
			"badges": badges, "kind": "piece"})
	if viewer != "soviet":
		return items
	var contents: Dictionary = CampaignRvgk.contents(state, data, viewer)
	var boxes: Dictionary = contents.get("boxes", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for box_id: String in CampaignRvgk.BOXES:
		var entry: Dictionary = boxes.get(box_id, {})
		if bool(entry.get("hidden", false)):
			continue
		for kind: String in ["ready", "rebuilding"]:
			for raw: Variant in entry.get(kind, []):
				var row: Dictionary = raw
				var unit_id := str(row.get("unitId", ""))
				var unit: Dictionary = units.get(unit_id, {})
				var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
				items.append({"cell": 0, "id": unit_id, "link": "rvgk:%s" % box_id,
					"asset": str(definition.get("faces", {}).get("combat", "")),
					"label": str(row.get("name", unit_id)), "side": "soviet", "badges": [], "kind": "piece"})
	return items


static func _unit_hex(state: Dictionary, unit_id: String) -> String:
	if unit_id == "":
		return ""
	var unit: Variant = state.get("opening", {}).get("units", {}).get(unit_id)
	return str((unit as Dictionary).get("hex", "")) if unit is Dictionary else ""


## 点卡片上的标记时把对应的盘面格圈出来：预备单位所在格、RVGK 标记格、方面军 HQ 格、弹幕中心格。
static func link_targets(state: Dictionary, data: Dictionary, link: String) -> Dictionary:
	var hexes: Array = []
	if link.begins_with("reserve:"):
		var side := link.substr(8)
		var units: Dictionary = state.get("opening", {}).get("units", {})
		for id: String in units:
			var unit: Dictionary = units[id]
			if str(unit.get("side", "")) == side and unit.get("reserve") != null and str(unit.get("hex", "")) != "":
				hexes.append(str(unit.hex))
	elif link.begins_with("rvgk:"):
		hexes.append(CampaignRvgk.marker_hex(state, data, link.substr(5)))
	elif link.begins_with("barrage:"):
		var number := int(link.substr(8))
		for raw: Variant in FrontBarrage.markers(state, data):
			var marker: Dictionary = raw
			if int(marker.get("front", 0)) == number:
				hexes.append(_unit_hex(state, str(marker.get("frontHqId", ""))))
		var run := FrontBarrage.active(state)
		if not run.is_empty() and int(run.get("front", 0)) == number:
			hexes.append(str(run.get("center", "")))
	elif link.begins_with("front:"):
		var number := int(link.substr(6))
		for raw: Variant in FrontBarrage.fronts(state, data):
			var front: Dictionary = raw
			if int(front.get("front", 0)) == number:
				hexes.append(_unit_hex(state, str(front.get("hqId", ""))))
	elif link.begins_with("breakdown:"):
		# link 形如 breakdown:<side>:<definition>，definition 自带冒号（land:id:1724），只能按首两段切。
		var rest := link.substr(10)
		var sep := rest.find(":")
		if sep > 0:
			var side := rest.substr(0, sep)
			var definition := rest.substr(sep + 1)
			var units: Dictionary = state.get("opening", {}).get("units", {})
			for id: String in units:
				var unit: Dictionary = units[id]
				if str(unit.get("side", "")) == side and str(unit.get("definition", "")) == definition:
					hexes.append(str(unit.get("hex", "")))
	var unique: Array = []
	for hex: String in hexes:
		if hex != "" and not unique.has(hex):
			unique.append(hex)
	var points: Array = []
	var table: Dictionary = data.view.get("hexLayout", {})
	for hex: String in unique:
		var placement := CampaignLayout.layout(table, hex)
		if not placement.is_empty():
			points.append({"hex": hex, "x": float(placement.get("x", 0.0)),
				"y": float(placement.get("y", 0.0)), "scale": float(placement.get("scale", 1.0))})
	return {"hexes": unique, "points": points}


## 左上格盒：格号、地形、控制方、堆叠数与工事等级。战斗迷雾由棋盘视图处理，不在此投影。
static func _hex_info(state: Dictionary, data: Dictionary, hex: String, stacks: Array) -> Dictionary:
	if hex == "":
		return {}
	var terrain := ""
	var terrains: Dictionary = data.get("view", {}).get("mapGraph", {}).get("terrains", {})
	var raw_terrain: Variant = terrains.get(hex, [])
	if raw_terrain is Array:
		var parts: Array = []
		for item: Variant in raw_terrain:
			parts.append(str(item))
		terrain = "/".join(parts)
	elif raw_terrain is String:
		terrain = str(raw_terrain)
	elif raw_terrain is Dictionary:
		terrain = str((raw_terrain as Dictionary).get("name", ""))
	var control := ""
	var table: Variant = state.get("opening", {}).get("hexControl", {})
	if table is Dictionary:
		control = str((table as Dictionary).get(hex, ""))
	var stack_count := 0
	for stack: Variant in stacks:
		if stack is Dictionary and str((stack as Dictionary).get("hex", "")) == hex:
			for page: Variant in (stack as Dictionary).get("pages", []):
				if page is Array:
					stack_count += (page as Array).size()
	var fort := 0
	for raw: Variant in (state.get("opening", {}).get("hedgehogs", []) as Array):
		if raw is Dictionary and str((raw as Dictionary).get("hex", "")) == hex:
			fort = maxi(fort, int((raw as Dictionary).get("level", 0)))
	var fortress := false
	for raw: Variant in (state.get("opening", {}).get("fortresses", []) as Array):
		if raw is Dictionary and hex in (raw as Dictionary).get("hexes", []):
			fortress = true
			break
	return {"hex": hex, "terrain": terrain, "control": control, "stack": stack_count,
		"fort": fort, "fortress": fortress}


static func _status(state: Dictionary, data: Dictionary, viewer: String, label: String) -> Dictionary:
	var turn := int(state.get("turn", data.view.get("firstTurn", {}).get("number", 1)))
	var turns := int(state.get("totalTurns", data.view.get("scenario", {}).get("turns", 0)))
	if turns <= 0:
		turns = int(data.view.get("scenario", {}).get("turns", 0))
	var date := str(state.get("when", {}).get("date", data.view.get("firstTurn", {}).get("date", "")))
	var weather: Variant = state.get("weather")
	var first: Dictionary = data.view.get("firstTurn", {})
	var ground := str((weather as Dictionary).get("ground", first.get("ground", ""))) if weather is Dictionary else str(first.get("ground", ""))
	var flight := str((weather as Dictionary).get("flight", first.get("flight", ""))) if weather is Dictionary else str(first.get("flight", ""))
	return {"date": date.replace("-", "."), "turn": turn, "turns": turns,
		"ground": ground, "flight": flight, "actor": viewer, "phase": label,
		"bridgehead": {"remaining": CampaignBridgehead.remaining(state, turn),
			"limit": CampaignBridgehead.PER_TURN_RE} if CampaignBridgehead.enabled(state) else {},
		"vp": CampaignVictory.score(state)}


## TTW 1.1b + OCS 16.0b–c：移动阶段按选中静止作业单位给环形工事构筑/拆除行。
static func _campaign_hedgehog_rows(state: Dictionary, data: Dictionary, selection: Dictionary,
		viewer: String, revision: int, prefix: String) -> Array:
	var rows := []
	for option: Dictionary in CampaignHedgehogs.options(state, data, viewer, selection):
		var action: Dictionary = option.action
		var hex_id := str(action.get("hex", ""))
		var op := str(action.get("operation", ""))
		rows.append({"key": "%s:%d:hedgehog:%s:%s:%d" % [prefix, revision, op, hex_id, rows.size()],
			"label": str(option.label), "actions": [action]})
	return rows


## 15.1 机场整备：每个可选基地/离图盒带待整备飞机图与费用、名额。
static func _air_refit_view(state: Dictionary, data: Dictionary, selection: Dictionary, viewer: String) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "aircraft-refit":
		return {}
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var pieces: Dictionary = {}
	for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
		if raw is Dictionary:
			pieces[str((raw as Dictionary).get("id", ""))] = raw
	var selected_hex := str(selection.get("hex", ""))
	var bases := []
	for raw: Variant in CampaignAirRefit.bases(state, viewer, data):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		var aircraft := []
		for piece_id: Variant in CampaignAirRefit.pending(state, viewer, entry):
			var piece: Dictionary = pieces.get(str(piece_id), {})
			var definition: Dictionary = definitions.get(str(piece.get("definition", "")), {})
			var faces: Dictionary = definition.get("faces", {})
			var asset: Variant = faces.get("move" if piece.get("reduced") == true else "combat", faces.get("combat"))
			aircraft.append({"id": str(piece_id), "name": str(definition.get("name", piece_id)),
				"asset": asset})
		entry["aircraft"] = aircraft
		entry["refitted"] = CampaignAirRefit.refitted(state, viewer, str(entry.get("key", "")))
		entry["remaining"] = CampaignAirRefit.remaining(state, viewer, entry)
		entry["cost"] = CampaignAirRefit.cost(state, viewer, entry)
		entry["selected"] = selected_hex != "" and str(entry.get("hex", "")) == selected_hex
		bases.append(entry)
	return {"bases": bases}


## 战斗/轰炸结算窗口的算子阵列与图标（决策按钮仍取自 actions / menu）。
static func _combat_info(state: Dictionary, data: Dictionary) -> Dictionary:
	var pending: Variant = state.get("combat")
	var kind := "combat"
	if not pending is Dictionary:
		pending = state.get("barrage")
		kind = "barrage"
	if not pending is Dictionary:
		return {}
	var current: Dictionary = pending
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var target := str(current.get("target", ""))
	var groups := []
	var rows := func(ids: Array) -> Array:
		var list := []
		for raw: Variant in ids:
			var id := str(raw)
			var unit: Dictionary = units.get(id, {})
			var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
			var faces: Dictionary = definition.get("faces", {})
			var total := maxi(1, int(unit.get("printedSteps", 1)))
			var lost := clampi(int(unit.get("stepsLost", 0)), 0, total)
			list.append({"id": id, "name": str(definition.get("name", id)),
				"asset": faces.get("combat", faces.get("move")),
				"steps": total, "lost": lost, "remain": total - lost})
		return list
	if kind == "combat":
		if str(current.get("attacker", "")) != "":
			groups.append({"title": "攻方", "side": str(current.get("attacker", "")),
				"counters": rows.call(current.get("attackers", []))})
		if str(current.get("defender", "")) != "":
			groups.append({"title": "守方", "side": str(current.get("defender", "")),
				"counters": rows.call(current.get("defenders", []))})
	else:
		var ids := []
		for id: String in units:
			var unit: Dictionary = units[id]
			if unit.get("combat") == true and str(unit.get("hex", "")) == target:
				ids.append(id)
		groups.append({"title": "目标格", "side": str(current.get("defender", "")),
			"counters": rows.call(ids)})
	return {"kind": kind, "target": target, "terrain": str(current.get("terrain", "")),
		"step": str(current.get("step", "")), "groups": groups}


## 2.3 主动权窗口：掷骰前/掷骰后等胜者选先后。
static func _initiative_info(state: Dictionary, data: Dictionary) -> Dictionary:
	var pending: Variant = state.get("initiativePending")
	var cursor: Dictionary = state.get("cursor", {})
	if not pending is Dictionary and not (str(cursor.get("phase", "")) == "pre-turn" \
			and str(cursor.get("segment", "")) == "initiative"):
		return {}
	var turn := int(state.get("turn", 1))
	var first := str(cursor.get("first", data.view.get("scenario", {}).get("first", "soviet")))
	var info := {"turn": turn, "turns": int(state.get("totalTurns", data.view.get("scenario", {}).get("turns", 0))),
		"first": first, "rolled": pending is Dictionary}
	if pending is Dictionary:
		info["winner"] = str((pending as Dictionary).get("winner", ""))
		var scores: Dictionary = (pending as Dictionary).get("scores", {})
		info["sovietDice"] = int(scores.get("soviet", 0))
		info["axisDice"] = int(scores.get("axis", 0))
		info["source"] = str((pending as Dictionary).get("source", ""))
	return info


## 移动段只投影本方地面战斗算子；机械化单位付油后才能离开出发格。
static func _roster(state: Dictionary, data: Dictionary, viewer: String) -> Array:
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var assigning := FrontBarrage.assignment_window(state, viewer)
	# OCS 20.0d：阶段末吸收窗口按 1v1 席位隔离——窗口方（可能不是本阶段行动方）
	# 投影本方名册，另一方不排名册。
	var absorb: Variant = state.get("breakdownAbsorb")
	var window_side := str((absorb as Dictionary).get("side", "")) if absorb is Dictionary else ""
	if absorb is Dictionary and window_side != viewer:
		return []
	if phase == "setup":
		var done: Dictionary = state.get("setup", {}).get("done", {})
		if bool(done.get(viewer, false)):
			return []
	elif absorb is Dictionary and window_side == viewer:
		pass
	elif phase in ["movement", "reaction", "combat", "exploitation"]:
		if CampaignMovement.acting_side(cursor) != viewer:
			return []
	elif not assigning:
		return []
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var moved := {}
	var progress: Variant = state.get("groundMovement")
	if progress is Dictionary:
		for id: Variant in (progress as Dictionary).get("moved", []):
			moved[str(id)] = true
	var rows := []
	for id: String in state.get("opening", {}).get("units", {}):
		var unit: Dictionary = state.opening.units[id]
		# 初设是双方各自放置预备，名册同时给出两阵营；进入回合循环后只投影本方。
		if phase != "setup" and str(unit.get("side", "")) != viewer:
			continue
		if assigning and not FrontBarrage.is_army_hq_for(data, unit):
			continue
		var transport := phase == "movement" and CampaignExtenders.transport_on_board(unit, data)
		var special: bool = phase == "movement" and unit.get("ste", false) == true
		var land: bool = unit.get("combat") == true and str(unit.get("kind", "")) in ["land", "hq"]
		if (not land and not transport and not special) or str(unit.get("hex", "")) == "":
			continue
		var definition: Dictionary = definitions.get(str(unit.get("definition", "")), {})
		var profile := CampaignMovement.movement_profile(unit, data)
		var strategic: bool = profile.mode == "strat"
		var label := str(definition.get("name", id))
		var is_extender: bool = (transport or special) and unit.get("extender") is Dictionary
		if special:
			label = "特殊卡车延补队"
		elif is_extender:
			label += " · 延补队"
		var allowance: Variant = profile.get("allowance")
		var finished := moved.has(id)
		if transport or special:
			var movement: Dictionary = state.get("groundMovement", {})
			allowance = 0 if is_extender else maxf(0.0, float(allowance) - float(movement.get("transportSpent", {}).get(id, 0)))
			finished = is_extender or (finished and movement.get("activeTransport") != id)
		if assigning:
			var front := FrontBarrage.assignment_of(state, id)
			if front > 0:
				label += " · 第 %d 方面军" % front
		rows.append({
			"id": id, "unitId": id, "label": label,
			"hex": str(unit.get("hex", "")), "kind": str(unit.get("kind", "")),
			"side": str(unit.get("side", viewer)), "strength": 0 if strategic else unit.get("strength"),
			"actionRating": 0 if strategic else unit.get("actionRating"),
			"mobility": str(profile.get("mobility", "leg")), "allowance": allowance,
			"mode": str(profile.get("mode", "combat")),
			"fueled": SeriesFuel.has_phase_fuel(state, unit), "moved": finished,
			"reserve": unit.has("reserve"), "released": unit.get("released", false) == true,
		})
	return rows


static func _phase_id(cursor: Dictionary) -> String:
	var phase := str(cursor.get("phase", ""))
	if phase == "pre-turn":
		return "%s/%s" % [phase, str(cursor.get("segment", ""))]
	return phase


## TTW 2.1b / 3.1b：初设阶段把「any air base」的飞机落到基地。
## 选中本方空军基地格时给出逐型号的进驻行；剧本声明离图空军盒时另给盒内进驻行。
static func _air_placement_rows(state: Dictionary, data: Dictionary, viewer: String,
		selection: Dictionary, revision: int) -> Array:
	var rows := []
	var pending := CampaignAirPlacement.pool_for(state, viewer)
	if pending.is_empty():
		return rows
	var counts := {}
	for entry: Dictionary in pending:
		var definition := str(entry.get("definition", ""))
		counts[definition] = int(counts.get(definition, 0)) + 1
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var picked := str(selection.get("hex", "")) if selection.get("hex") != null else ""
	var bases := CampaignAirPlacement.bases(state, viewer, data)
	var hex_base := ""
	for entry: Dictionary in bases:
		if str(entry.get("kind", "")) == "hex" and str(entry.get("hex", "")) == picked:
			hex_base = picked
	for definition: String in counts:
		var name := str((definitions.get(definition, {}) as Dictionary).get("name", definition))
		var piece_id := CampaignAirPlacement.next_id_for(state, viewer, definition)
		if hex_base != "":
			rows.append({"key": "action:%d:air-place-%s-%s" % [revision, definition, hex_base],
				"label": "进驻 %s → %s（余 %d 架）" % [name, hex_base, int(counts[definition])],
				"actions": [{"type": CampaignAirPlacement.TYPE, "side": viewer, "pieceId": piece_id,
					"base": {"kind": "hex", "hex": hex_base}}]})
	for entry: Dictionary in bases:
		if str(entry.get("kind", "")) != "off-map-air":
			continue
		var box := str(entry.get("box", "east"))
		var box_label := "罗马尼亚空军盒" if box == "rumania" else "离图空军盒"
		for definition: String in counts:
			var name := str((definitions.get(definition, {}) as Dictionary).get("name", definition))
			rows.append({"key": "action:%d:air-place-box-%s-%s" % [revision, box, definition],
				"label": "进驻%s · %s（余 %d 架）" % [box_label, name, int(counts[definition])],
				"actions": [{"type": CampaignAirPlacement.TYPE, "side": viewer,
					"pieceId": CampaignAirPlacement.next_id_for(state, viewer, definition),
					"base": entry}]})
	return rows


## 初设窗（v32 初设与开局）：固定项已落，界面只需给出三类待落位、预备标记与飞机阵列。
static func _setup_view(state: Dictionary, data: Dictionary, selection: Dictionary,
		viewer: String, revision: int) -> Dictionary:
	var cursor: Dictionary = state.get("cursor", {})
	if str(cursor.get("phase", "")) != "setup":
		return {}
	var opening: Dictionary = state.get("opening", {})
	var units: Dictionary = opening.get("units", {})
	var pieces: Array = opening.get("pieces", [])
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var balance_table := Reserve.balance(units, data)
	var balance: Dictionary = balance_table.get(viewer, {})
	var pool := CampaignAirPlacement.pool_for(state, viewer)
	# 卡片按原始池序合并待落位与已落位：落一张只是在原格压暗，回手也回原格。
	var buckets := {"ok": [], "reduced": []}
	var seq := 0
	for raw: Variant in pool:
		if raw is Dictionary:
			var entry: Dictionary = raw
			var chip := _setup_air_chip(entry, definitions, false)
			var order := int(entry.get("setupOrder", -1))
			if order < 0:
				order = 1000000 + seq
			seq += 1
			buckets["reduced" if bool(chip.reduced) else "ok"].append({"order": order, "chip": chip})
	for raw: Variant in pieces:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("side", "")) != viewer or str(piece.get("kind", "")) != "aircraft" \
				or piece.get("setupPlaced", false) != true:
			continue
		var chip := _setup_air_chip(piece, definitions, true)
		var order := int(piece.get("setupOrder", -1))
		if order < 0:
			order = 1000000 + seq
		seq += 1
		buckets["reduced" if bool(chip.reduced) else "ok"].append({"order": order, "chip": chip})
	var groups := []
	for key: String in ["ok", "reduced"]:
		var bucket: Array = (buckets[key] as Array).duplicate()
		bucket.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("order", 0)) < int(b.get("order", 0)))
		var chips: Array = []
		for row: Variant in bucket:
			chips.append((row as Dictionary).get("chip", {}))
		if chips.is_empty():
			continue
		groups.append({"key": key, "label": "激活 · 完好" if key == "ok" else "激活 · 减损",
			"count": chips.size(), "chips": chips})
	var bases := CampaignAirPlacement.bases(state, viewer, data)
	var usable_hex: Array = []
	var offmap: Array = []
	for raw_base: Variant in bases:
		if not raw_base is Dictionary:
			continue
		var base: Dictionary = raw_base
		if str(base.get("kind", "")) == "hex":
			var hex := str(base.get("hex", ""))
			if hex != "" and CampaignAirPlacement._base_error(state, viewer, base, data) == "":
				usable_hex.append(hex)
		elif str(base.get("kind", "")) == "off-map-air":
			offmap.append(base)
	var fixed_count := 0
	for unit_id: String in units:
		var unit: Dictionary = units[unit_id]
		if str(unit.get("side", "")) == viewer and str(unit.get("hex", "")) != "":
			fixed_count += 1
	var box_air := 0
	for raw: Variant in pieces:
		if not raw is Dictionary:
			continue
		var piece: Dictionary = raw
		if str(piece.get("side", "")) != viewer or str(piece.get("kind", "")) != "aircraft":
			continue
		var location: Variant = piece.get("location")
		if location is Dictionary and str((location as Dictionary).get("kind", "")) == "off-map-air":
			box_air += 1
		elif piece.get("setupPlaced", false) != true and location != null:
			fixed_count += 1
	var posture := CampaignScenarioRules.setup_posture_rows(state, data, viewer, revision)
	var selected_choice := str(selection.get("setupChoice", "")) if selection.get("setupChoice") != null else ""
	var choice_rows := []
	var pending_counts := {"ground": 0, "supply": 0}
	for raw_choice: Variant in CampaignSetupChoice.choices_for(state, viewer):
		if not raw_choice is Dictionary:
			continue
		var choice: Dictionary = raw_choice
		var left := CampaignSetupChoice.remaining(state, choice)
		if left <= 0:
			continue
		var chip := _setup_choice_chip(choice, definitions, data, left)
		chip["selected"] = str(chip.get("id", "")) == selected_choice
		chip["candidates"] = CampaignSetupChoice.candidates(state, choice)
		choice_rows.append(chip)
		var category := str(chip.get("category", "ground"))
		pending_counts[category] = int(pending_counts.get(category, 0)) + 1
	return {
		"side": viewer,
		"rule": "5.7",
		"pending": {"ground": int(pending_counts.get("ground", 0)), "supply": int(pending_counts.get("supply", 0)), "air": pool.size()},
		"reserve": {"used": int(balance.get("used", 0)), "limit": int(balance.get("limit", 0)),
			"available": int(balance.get("available", 0))},
		"fixedCount": fixed_count,
		"choices": choice_rows,
		"choiceSelected": selected_choice,
		"air": {"pending": pool.size(), "groups": groups, "boxCount": box_air,
			"offmapBases": offmap, "selected": str(selection.get("setupAir", ""))},
		"usableHexBases": usable_hex,
		"postureRows": posture,
		"done": bool((state.get("setup", {}).get("done", {}) as Dictionary).get(viewer, false)),
	}


static func _setup_choice_chip(choice: Dictionary, definitions: Dictionary, data: Dictionary, left: int) -> Dictionary:
	var kind := str(choice.get("kind", ""))
	var definition_id := str(choice.get("definition", ""))
	var definition: Dictionary = definitions.get(definition_id, {})
	var category := "supply" if kind in ["supply", "transport"] else "ground"
	var name := str(choice.get("label", ""))
	var asset := ""
	match kind:
		"supply":
			name = "SP"
			asset = ScorpionView._marker_asset(data, "Supply Point 1")
		"hedgehog":
			name = "环形工事"
			asset = ScorpionView._marker_asset(data, "Hedgehog %d" % int(choice.get("level", 1)))
		"transport":
			var label := str(choice.get("label", ""))
			name = "卡车点" if label.contains("Truck") else ("马车点" if label.contains("Wagon") else "运输点")
			var faces: Dictionary = definition.get("faces", {}) if definition.get("faces") is Dictionary else {}
			var face: Variant = faces.get("combat", faces.get("move", ""))
			asset = "" if face == null else str(face)
		"unit":
			name = str(definition.get("name", name))
			var faces: Dictionary = definition.get("faces", {}) if definition.get("faces") is Dictionary else {}
			var face: Variant = faces.get("combat", faces.get("move", ""))
			asset = "" if face == null else str(face)
	return {
		"id": str(choice.get("id", "")), "kind": kind, "category": category,
		"name": name, "asset": asset, "remaining": left, "count": int(choice.get("count", 0)),
		"tokensPerPlacement": int(choice.get("tokensPerPlacement", 0)),
		"uniqueHex": bool(choice.get("uniqueHex", false)),
	}


static func _setup_air_chip(piece: Dictionary, definitions: Dictionary, placed: bool) -> Dictionary:
	var definition_id := str(piece.get("definition", ""))
	var definition: Dictionary = definitions.get(definition_id, {})
	var faces: Dictionary = definition.get("faces", {}) if definition.get("faces") is Dictionary else {}
	var reduced: bool = piece.get("reduced", false) == true
	var face_key := "move" if reduced else "combat"
	var asset: Variant = faces.get(face_key, faces.get("combat", ""))
	if asset == null:
		asset = ""
	return {"id": str(piece.get("id", "")), "definition": definition_id,
		"name": str(definition.get("name", definition_id)), "asset": str(asset),
		"reduced": reduced, "active": bool(piece.get("active", true)), "placed": placed}


## TTW 2.4a：轴心在敌方战斗单位距城 ≤2 格时可随时宣布要塞（含苏军移动段中途）。
## 选中该城某格时给出宣布行；Odessa/Kiev/Poltava 池中够两枚时另给「两个要塞单位」行。
static func _fortress_rows(state: Dictionary, data: Dictionary, viewer: String,
		selection: Dictionary, revision: int) -> Array:
	var rows := []
	if viewer != "axis" or state.get("combat") is Dictionary:
		return rows
	var picked := str(selection.get("hex", "")) if selection.get("hex") != null else ""
	if picked == "":
		return rows
	for entry: Dictionary in CampaignFortress.declare_options(state, data, picked):
		var city := str(entry.get("city", ""))
		var site := str(entry.get("hex", ""))
		var base := {"type": CampaignFortress.TYPE_DECLARE, "city": city, "hex": site}
		if bool(entry.get("german", false)):
			var german: Dictionary = base.duplicate()
			german["fortress"] = "german"
			rows.append({"key": "action:%d:fortress-%s-german" % [revision, site],
				"label": "宣布要塞 · %s（要塞单位＋1 级工事 @%s）" % [city, site],
				"actions": [german]})
			var second := str(entry.get("secondHex", ""))
			if second != "":
				var pair: Dictionary = base.duplicate()
				pair["fortress"] = "german"
				pair["secondHex"] = second
				rows.append({"key": "action:%d:fortress-%s-german-pair" % [revision, site],
					"label": "宣布要塞 · %s（两枚要塞单位 @%s / %s）" % [city, site, second],
					"actions": [pair]})
		if bool(entry.get("rumanian", false)):
			var rumanian: Dictionary = base.duplicate()
			rumanian["fortress"] = "rumanian"
			rows.append({"key": "action:%d:fortress-%s-rumanian" % [revision, site],
				"label": "宣布要塞 · %s（罗军要塞单位＋1 级工事 @%s）" % [city, site],
				"actions": [rumanian]})
	return rows


## 通规 15.1：飞机整备阶段，选中本方空军基地格时逐架列出待整备飞机；
## 费用按基地计（本阶段首次 1T，06 离图盒与标 freeRefit 的基地免费），名额 = 等级×2。
static func _air_refit_rows(state: Dictionary, data: Dictionary, viewer: String,
		selection: Dictionary, revision: int) -> Array:
	var rows := []
	var picked := str(selection.get("hex", "")) if selection.get("hex") != null else ""
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	for entry: Dictionary in CampaignAirRefit.bases(state, viewer, data):
		var kind := str(entry.get("kind", ""))
		if kind == "hex":
			if picked == "" or str(entry.get("hex", "")) != picked:
				continue
		elif kind != "off-map-air":
			continue
		if bool(entry.get("blocked", false)) or CampaignAirRefit.remaining(state, viewer, entry) <= 0:
			continue
		var charge := CampaignAirRefit.cost(state, viewer, entry)
		var fee := "免费" if charge == 0 else "%dT" % charge
		var base_key := str(entry.get("key", picked))
		var base_label := picked
		if kind == "off-map-air":
			base_label = "罗马尼亚空军盒" if str(entry.get("box", "")) == "rumania" else "离图空军盒"
		for piece_id: String in CampaignAirRefit.pending(state, viewer, entry):
			var name := piece_id
			for raw: Variant in (state.get("opening", {}).get("pieces", []) as Array):
				if raw is Dictionary and str((raw as Dictionary).get("id", "")) == piece_id:
					var definition := str((raw as Dictionary).get("definition", ""))
					name = str((definitions.get(definition, {}) as Dictionary).get("name", definition))
			rows.append({"key": "action:%d:air-refit-%s-%s" % [revision, base_key, piece_id],
				"label": "整备 %s @%s（%s，余 %d 架）" % [name, base_label, fee,
					CampaignAirRefit.remaining(state, viewer, entry)],
				"actions": [{"type": CampaignAirRefit.TYPE, "base": base_key, "pieceId": piece_id}]})
	return rows


## TTW 1.4a：轴心对每座首次靠近的伏尔加级桥选择炸毁或保留。
static func _bridge_rows(pending: Dictionary, revision: int) -> Array:
	var offers: Array = pending.get("offers", [])
	if offers.is_empty():
		return []
	var movers: Array = pending.get("movers", [])
	var path: Array = pending.get("path", [])
	var rows := []
	var count := offers.size()
	if count <= 3:
		for mask in range((1 << count) - 1, -1, -1):
			var decisions := {}
			var labels := []
			for index in count:
				var key := str(offers[index])
				var destroy := (mask & (1 << index)) != 0
				decisions[key] = "destroy" if destroy else "decline"
				labels.append("%s桥 %s" % ["炸毁" if destroy else "保留", key.replace("|", "–")])
			rows.append({"key": "action:%d:bridge:%d" % [revision, rows.size()],
				"label": "，".join(labels),
				"actions": [{"type": "move-campaign-ground", "movers": movers,
					"path": path, "bridgeDecisions": decisions}]})
	else:
		for destroy in [true, false]:
			var decisions := {}
			var labels := []
			for raw: Variant in offers:
				var key := str(raw)
				decisions[key] = "destroy" if destroy else "decline"
				labels.append("%s桥 %s" % ["炸毁" if destroy else "保留", key.replace("|", "–")])
			rows.append({"key": "action:%d:bridge:%d" % [revision, rows.size()],
				"label": "，".join(labels),
				"actions": [{"type": "move-campaign-ground", "movers": movers,
					"path": path, "bridgeDecisions": decisions}]})
	return rows


## TTW 3.3c–e：方面军姿态切换；规则层负责窗口、最短回合与数量上限校验。
static func _posture_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int,
		target: String) -> Array:
	var rows := []
	if viewer != "soviet":
		return rows
	for front: Dictionary in CampaignPosture.fronts(state):
		var number := int(front.get("front", 0))
		var action := {"type": CampaignPosture.TYPE_CHANGE, "front": number, "posture": target}
		if not CampaignPosture.apply(state.duplicate(true), "soviet", action, data).ok:
			continue
		var name := str(front.get("name", ""))
		if name == "":
			name = "第 %d 方面军" % number
		rows.append({"key": "action:%d:posture-%s-%d" % [revision, target, number],
			"label": "%s → %s" % [name, "进攻姿态" if target == "offensive" else "整补姿态"],
			"actions": [action]})
	return rows


## TTW 1.5/1.5a/1.5b：战斗面舟桥在本方移动段的架设/撤除渡口与修桥令。
static func _volga_rows(state: Dictionary, data: Dictionary, side: String, revision: int) -> Array:
	var rows := []
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for raw_id: Variant in units:
		var unit_id := str(raw_id)
		var unit: Dictionary = units[raw_id]
		if str(unit.get("side", "")) != side or not CampaignVolga.is_pontoon(unit):
			continue
		var name := str((definitions.get(str(unit.get("definition", "")), {}) as Dictionary).get("name", unit_id))
		var hex := str(unit.get("hex", ""))
		var deploy := {"type": CampaignVolga.TYPE_DEPLOY_FERRY, "unitId": unit_id}
		if CampaignVolga.deploy_ferry(state, side, deploy, data).ok:
			rows.append({"key": "action:%d:volga:%d" % [revision, rows.size()],
				"label": "架设渡口 · %s @%s" % [name, hex], "actions": [deploy]})
		var remove := {"type": CampaignVolga.TYPE_REMOVE_FERRY, "unitId": unit_id}
		if CampaignVolga.remove_ferry(state, side, remove, data).ok:
			rows.append({"key": "action:%d:volga:%d" % [revision, rows.size()],
				"label": "撤除渡口 · %s @%s" % [name, hex], "actions": [remove]})
		for bridge: Variant in CampaignVolga.destroyed_bridges_at(state, graph, hex):
			var key := str(bridge)
			var repair := {"type": CampaignVolga.TYPE_REPAIR_BRIDGE, "unitId": unit_id, "bridgeId": key}
			if CampaignVolga.declare_repair(state, side, repair, data).ok:
				rows.append({"key": "action:%d:volga:%d" % [revision, rows.size()],
					"label": "下达修桥令 · %s @%s（桥 %s）" % [name, hex, key.replace("|", "–")],
					"actions": [repair]})
	return rows


static func _dump_tokens(state: Dictionary, side: String, hex: String) -> int:
	var dumps_value: Variant = state.get("supplyDumps")
	if dumps_value is Dictionary and (dumps_value as Dictionary).has(side) \
			and (dumps_value as Dictionary)[side] is Dictionary:
		return int(((dumps_value as Dictionary)[side] as Dictionary).get(hex, 0))
	var total := 0
	for raw_key: Variant in (state.get("opening", {}).get("dumps", {}) as Dictionary):
		var dump: Variant = state.opening.dumps[raw_key]
		if dump is Dictionary and str((dump as Dictionary).get("side", "")) == side \
				and str((dump as Dictionary).get("hex", "")) == hex \
				and str((dump as Dictionary).get("location", "")) == "on-map":
			total += int((dump as Dictionary).get("tokens", 0))
	return total


## TTW 2.3a(B)：轴心步行单位在 Kessel HQ 两格内免费行军（1–4 格、不更东）。
## 以所选单位为起点枚举可行落点，逐条交规则层验证后各出行动作。
static func _kessel_free_rows(state: Dictionary, data: Dictionary, selection: Dictionary, revision: int) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id == "":
		return []
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return []
	var hqs: Array = CampaignKessel.on_board_hqs(state, data)
	if hqs.is_empty():
		return []
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var allowed := {}
	for hq: Dictionary in hqs:
		var start := str(hq.get("hex", ""))
		if start == "":
			continue
		allowed[start] = true
		for raw1: Variant in neighbors.get(start, []):
			var near := str(raw1)
			allowed[near] = true
			for raw2: Variant in neighbors.get(near, []):
				allowed[str(raw2)] = true
	var from := str(unit.get("hex", ""))
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var name := str((definitions.get(str(unit.get("definition", "")), {}) as Dictionary).get("name", unit_id))
	var rows := []
	var visited := {from: true}
	var queue: Array = [{"hex": from, "path": []}]
	while not queue.is_empty():
		var node: Dictionary = queue.pop_front()
		var path: Array = node.path
		if path.size() >= 4:
			continue
		for raw: Variant in neighbors.get(str(node.hex), []):
			var next_hex := str(raw)
			if visited.has(next_hex) or not allowed.has(next_hex):
				continue
			var next_path: Array = path.duplicate()
			next_path.append(next_hex)
			var verdict := CampaignMovement.check(state, "axis", unit_id, next_path, data, false, true)
			if not verdict.ok:
				continue
			visited[next_hex] = true
			rows.append({"key": "action:%d:kessel-free:%s:%s" % [revision, unit_id, next_hex],
				"label": "Kessel 免费行军 · %s @%s → %s" % [name, from, next_hex],
				"actions": [{"type": CampaignMovement.TYPE_MOVE, "unitId": unit_id,
					"movers": [{"id": unit_id}], "path": next_path, "kesselFreeMove": true}]})
			if next_path.size() < 4:
				queue.append({"hex": next_hex, "path": next_path})
	return rows


## TTW 2.2h / OCS 15.2–15.4：轴心工程单位在两格内新建/降级空军基地或修建简易跑道。
static func _airfield_work_rows(state: Dictionary, data: Dictionary, selection: Dictionary,
		revision: int, side: String) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id == "":
		return []
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("hex", "")) == "":
		return []
	var graph: Dictionary = data.get("view", {}).get("mapGraph", {})
	var neighbors: Dictionary = graph.get("neighbors", {})
	var from := str(unit.get("hex", ""))
	var candidates := {from: true}
	for raw1: Variant in neighbors.get(from, []):
		var near := str(raw1)
		candidates[near] = true
		for raw2: Variant in neighbors.get(near, []):
			candidates[str(raw2)] = true
	var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
	var rows := []
	var payments_by_cost := {}
	for hex_id: String in candidates:
		var base: Variant = CampaignAirfieldWork.current_base(state, hex_id)
		var base_facts: Variant = null
		if base is Dictionary:
			base_facts = {"side": str((base as Dictionary).get("side", "")),
				"level": int((base as Dictionary).get("level", 0)),
				"strip": (base as Dictionary).has("strip") \
					and int((base as Dictionary).get("level", 0)) <= 0}
		for operation: String in ["build-strip", "build", "reduce"]:
			if operation == "build-strip" and base != null:
				continue
			if operation == "build" and base is Dictionary \
					and int((base as Dictionary).get("level", 0)) >= CampaignAirfieldWork.max_level():
				continue
			if operation == "reduce" and (base == null \
					or int((base as Dictionary).get("level", 0)) <= 1):
				continue
			var cost := CampaignAirfieldWork.token_cost(operation, base_facts)
			if not payments_by_cost.has(cost):
				payments_by_cost[cost] = CampaignAirfieldWork.auto_payment(state, data,
					side, unit, cost) if cost > 0 else []
			var payments: Array = payments_by_cost[cost]
			if cost > 0 and payments.is_empty():
				continue
			var action := {"type": CampaignAirfieldWork.TYPE, "operation": operation,
				"hex": hex_id, "unitIds": [unit_id], "payments": payments}
			var verdict := CampaignAirfieldWork.check(state, side, action, data)
			if not verdict.ok:
				continue
			var name := str((definitions.get(str(unit.get("definition", "")), {}) \
				as Dictionary).get("name", unit_id))
			var label := "修建简易跑道（2.2h）· %s @%s" % [name, hex_id]
			if operation == "build":
				label = ("升级空军基地（15.3）" if base != null else "新建空军基地（15.2）") \
					+ " · %s @%s" % [name, hex_id]
			elif operation == "reduce":
				label = "降级空军基地（15.4）· %s @%s" % [name, hex_id]
			rows.append({"key": "action:%d:airfield:%s:%s" % [revision, operation, hex_id],
				"label": label, "actions": [action]})
	return rows


## TTW 1.4d：赫松铁路渡轮渡运 SP（D14.3 ↔ D15.3，3 RE 双向额度）。
static func _ferry_supply_rows(state: Dictionary, data: Dictionary, side: String, revision: int) -> Array:
	var rows := []
	var remaining_tokens := int(floor((float(CampaignKherson.RE_LIMIT) - CampaignKherson.used(state)) * 4.0 + 0.0001))
	if remaining_tokens < 4:
		return rows
	for from: String in [CampaignKherson.WEST, CampaignKherson.EAST]:
		var to := CampaignKherson.other_hex(from)
		var available := _dump_tokens(state, side, from)
		var max_tokens := mini(available, remaining_tokens)
		max_tokens = int(max_tokens / 4) * 4
		for amount in range(4, max_tokens + 1, 4):
			var action := {"type": CampaignMovement.TYPE_FERRY_SUPPLY, "fromHex": from, "tokens": amount}
			if not CampaignMovement.apply(state.duplicate(true), side, action, data).ok:
				continue
			rows.append({"key": "action:%d:ferry-sp:%d" % [revision, rows.size()],
				"label": "渡运 %d SP · %s → %s" % [int(amount / 4), from, to], "actions": [action]})
	return rows


## 右键菜单补充的 TTW 选中单位/格上下文动作：作战模式、加油、运输重包、整堆、舟桥渡口、
## 赫松渡轮补给、Kessel 免费行军、空军基地工事、KG 标记与 HQ 转移。规则层逐条校验后才出现。
static func context_actions(record: Dictionary, data: Dictionary, selection: Dictionary,
		viewer: String, hex: String, unit_id: String, revision: int) -> Array:
	var state: Dictionary = record.state
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	var rows: Array = []
	if viewer == "":
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var own_id := ""
	if unit_id != "" and units.has(unit_id) and str(units[unit_id].get("side", "")) == viewer:
		own_id = unit_id
	else:
		var selected_id := str(selection.get("unitId", ""))
		if selected_id != "" and units.has(selected_id) \
				and str(units[selected_id].get("side", "")) == viewer \
				and str(units[selected_id].get("hex", "")) == hex:
			own_id = selected_id
	if phase == "supply":
		if viewer != str(cursor.get("phasing", "")):
			return rows
		var ctx_supply: Dictionary = {"hex": hex}
		if own_id != "":
			ctx_supply["unitId"] = own_id
		for row: Dictionary in _actions(record, data, ctx_supply, viewer, null):
			var matched := false
			for action: Variant in row.get("actions", []):
				if not action is Dictionary:
					continue
				var action_type := str((action as Dictionary).get("type", ""))
				if action_type == CampaignSupplyStage.TYPE_RECOVER \
						and own_id != "" and str((action as Dictionary).get("unitId", "")) == own_id:
					matched = true
				elif action_type == "choose-campaign-formation-trace":
					var anchor := str((action as Dictionary).get("anchor", ""))
					if anchor == hex or (own_id != "" and anchor.ends_with(":" + own_id)):
						matched = true
				elif action_type == "assign-campaign-attrition" \
						and str((action as Dictionary).get("hex", "")).to_lower() == hex.to_lower():
					matched = true
			if matched:
				rows.append(row)
		return rows
	if phase != "movement" or str(state.get("movementSegment", "")) != "movement":
		return rows
	if str(cursor.get("phasing", "")) != viewer:
		return rows
	var ctx: Dictionary = {"hex": hex}
	if own_id != "":
		ctx["unitId"] = own_id
	rows.append_array(_mode_actions(state, data, viewer, ctx, revision))
	rows.append_array(_fuel_actions(state, data, viewer, ctx, revision))
	if own_id != "":
		var selected_ids := [own_id]
		var transports := Transport.campaign_options(state, viewer, selected_ids, data)
		var group := Transport.same_hex_group(state.opening.units, viewer, own_id, data)
		if group.size() > 1:
			transports.append_array(Transport.campaign_options(state, viewer, group, data))
		for action: Dictionary in transports:
			var pieces: Array = action.divisions.map(func(row: Dictionary) -> String:
				return "%d 点" % row.points if row.tokens == 0 else "%d 点载 %dT" % [row.points, row.tokens])
			var label := "重包运输点数 · " + " + ".join(pieces)
			if action.unitIds.size() > 1:
				label = "重包同格 %d 枚 · %s" % [action.unitIds.size(), " + ".join(pieces)]
			if action.has("continueWith"):
				label += " · 续移第 %d 枚" % (int(action.continueWith) + 1)
			rows.append({"key": "ctx:%d:transport:%d" % [revision, rows.size()], "label": label,
				"actions": [action]})
		var flip := CampaignExtenders.offer(state, viewer, own_id, data)
		if not flip.is_empty():
			rows.append({"key": "ctx:%d:extender:%s" % [revision, own_id],
				"label": flip.label, "actions": [flip.action]})
		var stack := _stack_action(state, data, viewer, ctx, revision)
		if not stack.is_empty():
			rows.append(stack)
		if viewer == "axis":
			rows.append_array(_kg_marker_rows(state, data, ctx, revision))
			var relocation := CampaignScenarioRules.offer(state, data, ctx)
			if not relocation.is_empty():
				rows.append({"key": "ctx:%d:hq-relocation" % revision,
					"label": relocation.label, "actions": [relocation.action]})
		for row: Dictionary in _volga_rows(state, data, viewer, revision):
			var action_list: Array = row.get("actions", [])
			if action_list.size() == 1 and str((action_list[0] as Dictionary).get("unitId", "")) == own_id:
				rows.append(row)
		rows.append_array(_kessel_free_rows(state, data, ctx, revision))
		rows.append_array(_airfield_work_rows(state, data, ctx, revision, viewer))
		rows.append_array(_campaign_hedgehog_rows(state, data, ctx, viewer, revision, "ctx"))
	if hex == CampaignKherson.WEST or hex == CampaignKherson.EAST:
		rows.append_array(_ferry_supply_rows(state, data, viewer, revision))
	return rows


static func _phase_label(cursor: Dictionary, state: Dictionary) -> String:
	var phase := str(cursor.get("phase", "opening"))
	if phase == "setup":
		return "初设"
	if phase == "pre-turn":
		if str(cursor.get("segment", "")) == "weather":
			return "预回合 · 天气"
		if str(cursor.get("segment", "")) == "initiative":
			return "预回合 · 先手"
		if cursor.has("event"):
			return "预回合 · 事件待结算"
		return "预回合 · 随机事件"
	if phase == "aircraft-refit":
		return "飞机整备"
	if phase == "reinforcement":
		var stage := str(state.get("reinforcement", {}).get("stage", "opening"))
		var names := {"opening": "开局", "ordinary": "常规", "closing": "收尾"}
		var label := "增援 · %s" % str(names.get(stage, stage))
		if stage == "ordinary":
			var segments := {"scheduled": "日程", "supply": "补给", "variable-replacements": "补员",
				"rebuild-consolidate": "重建/合并"}
			var segment := str(state.get("reinforcement", {}).get("window", {}).get("segment", ""))
			label = "%s · %s" % [label, str(segments.get(segment, segment))]
		return label
	if phase == "ended":
		return "对局结束"
	if phase == "reaction":
		if str(state.get("lateTurnSegment", "")) == "shooting":
			return "反应 · 轰炸"
		return "反应 · 移动"
	if phase == "combat":
		if str(state.get("lateTurnSegment", "")) == "ground-combat":
			return "战斗 · 地面"
		return "战斗 · 轰炸" if str(state.get("lateTurnSegment", "")) == "shooting" else "战斗"
	if phase == "exploitation":
		if str(state.get("lateTurnSegment", "")) == "ground-combat":
			return "进击 · 地面"
		return "进击 · 轰炸" if str(state.get("lateTurnSegment", "")) == "shooting" else "进击 · 移动"
	if phase == "cleanup":
		return "清整"
	if phase == "movement":
		if str(state.get("movementSegment", "")) == "breakout":
			return "移动 · 突破"
		if str(state.get("movementSegment", "")) == "barrage":
			return "移动 · 轰炸准备"
		return "移动"
	return phase


static func _actions(record: Dictionary, data: Dictionary, selection: Dictionary = {},
		viewer: String = "", rebuild: Variant = null) -> Array:
	var revision := int(record.get("revision", 0))
	var state: Dictionary = record.state
	var cursor: Dictionary = state.get("cursor", {})
	var phase := str(cursor.get("phase", ""))
	# OCS v4.3 §9.14c：进格夺取的拥有者分配窗口。它是阻塞状态，先于战斗面板。
	var capture_pending: Variant = state.get("capturePending")
	if capture_pending is Array and not (capture_pending as Array).is_empty():
		return _capture_rows(state, data, viewer, revision)
	# OCS 20.0d：阶段末吸收窗口是阻塞态，按 1v1 席位隔离：只窗口方拿吸收窗口行
	# （与右键菜单同形），另一方既无吸收行也不给阶段行。
	var absorb_window: Variant = state.get("breakdownAbsorb")
	if absorb_window is Dictionary:
		if str((absorb_window as Dictionary).get("side", "")) != viewer:
			return []
		return DnieperMenu._breakdown_absorb_rows(state, data, viewer, revision)
	# TTW 1.4a：伏尔加桥首进决策窗口（炸毁/保留），处理完才继续移动。
	var bridge_pending: Variant = selection.get("bridgePending")
	if bridge_pending is Dictionary:
		var bridge_rows := _bridge_rows(bridge_pending, revision)
		if not bridge_rows.is_empty():
			return bridge_rows
	var combat: Variant = state.get("combat")
	if combat is Dictionary:
		return result_controls(state, data, viewer, revision)
	# TTW 3.2 / OCS ch.14：待应答的空军任务（拦截/空战/高炮/货载/返航）与基地超容。
	var air_pending := CampaignAirOperations.pending_actor(state, data)
	if air_pending != "":
		if viewer != "" and viewer != air_pending:
			return []
		return _air_pending_rows(state, data, viewer, revision)
	if phase == "setup":
		var rows := []
		var done_map: Dictionary = state.get("setup", {}).get("done", {})
		# TTW 2.1b / 3.1b：原文写 any air base 的飞机在初设阶段由玩家落到空军基地或离图盒。
		if not bool(done_map.get(viewer, false)):
			rows.append_array(_air_placement_rows(state, data, viewer, selection, revision))
		# 剧本 03 p.22：苏军初设阶段自选哪支方面军按第 5 回合进攻姿态开局。
		rows.append_array(CampaignScenarioRules.setup_posture_rows(state, data, viewer, revision))
		# 1v1 席位隔离：初设窗只给当前布设方自己的「完成初设」。
		if not bool(done_map.get(viewer, false)):
			var used := CampaignSetup.reserve_hexes(state.get("opening", {}).get("units", {}), viewer).size()
			var limit := CampaignSetup.marker_limit(data, viewer)
			rows.append({"key": "action:%d:setup-%s" % [revision, viewer],
				"label": "结束%s初设（预备 %d/%d）" % ["苏军" if viewer == "soviet" else "轴心", used, limit],
				"actions": [{"type": "complete-campaign-setup", "side": viewer}]})
		return rows
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "weather":
		return [{"key": "action:%d:weather" % revision, "label": "确定天气（1.4b）",
			"actions": [{"type": "determine-campaign-weather"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "random-event" and not cursor.has("event"):
		return [{"key": "action:%d:event" % revision, "label": "掷随机事件（1.9）",
			"actions": [{"type": "roll-campaign-event"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "random-event" and cursor.has("event"):
		var event: Dictionary = cursor.event
		var table_name := "普通" if str(event.get("table", "")) == "common" else "稀有"
		return [{"key": "action:%d:event-resolve" % revision,
			"label": "结算随机事件（%s %d）" % [table_name, int(event.get("code", 0))],
			"actions": [{"type": "resolve-campaign-event"}]}]
	if phase == "pre-turn" and str(cursor.get("segment", "")) == "initiative":
		var pending: Variant = state.get("initiativePending")
		if pending is Dictionary:
			if viewer != str((pending as Dictionary).get("winner", "")):
				return []
			return [
				{"key": "action:%d:initiative-first" % revision, "label": "选为先手",
					"actions": [{"type": "elect-campaign-initiative", "choice": "first"}]},
				{"key": "action:%d:initiative-second" % revision, "label": "选为后手",
					"actions": [{"type": "elect-campaign-initiative", "choice": "second"}]}]
		return [{"key": "action:%d:initiative" % revision, "label": "掷先手（2d6）",
			"actions": [{"type": "roll-campaign-initiative"}]}]
	if phase == "aircraft-refit":
		var rows: Array = _air_refit_rows(state, data, viewer, selection, revision)
		rows.append_array(_air_drop_plan_view_rows(state, data, viewer, revision))
		rows.append({"key": "action:%d:refit" % revision, "label": "完成飞机整备（2.2）",
			"actions": [{"type": "complete-campaign-refit"}]})
		return rows
	if phase == "reinforcement" and str(record.state.get("reinforcement", {}).get("stage", "")) == "opening":
		return [{"key": "action:%d:reinforcement-opening" % revision, "label": "完成增援开局（1.7）",
			"actions": [{"type": "complete-campaign-reinforcement-opening"}]}]
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "scheduled":
		var side := str(cursor.get("phasing", ""))
		var rows := []
		if CampaignPanzerLoss.due(state, data, side):
			if CampaignPanzerLoss.pending(state):
				for choice: Dictionary in CampaignPanzerLoss.ledger(state).get("choices", []):
					rows.append({"key": "action:%d:panzer-loss:%s" % [revision, str(choice.id)],
						"label": "2.4c 损失 · %s · %s" % [str(choice.name), str(choice.hex)],
						"actions": [{"type": CampaignPanzerLoss.TYPE_CHOOSE, "unitId": str(choice.id)}]})
				return rows
			if not CampaignPanzerLoss.rolled_this_turn(state):
				rows.append({"key": "action:%d:panzer-loss-roll" % revision,
					"label": "掷装甲损失（2.4c，2d6）",
					"actions": [{"type": CampaignPanzerLoss.TYPE_ROLL}]})
		var progress := CampaignReinforcement.progress(state, data, side)
		var ready_rows := 0
		for entry: Dictionary in progress:
			if str(entry.get("status", "")) != "ready":
				continue
			var order_id := str(entry.get("id", ""))
			ready_rows += 1
			if entry.get("withdraw", false):
				rows.append({"key": "action:%d:reinforcement:%s" % [revision, order_id],
					"label": "撤出编成 · %s" % str(entry.get("ref", order_id)),
					"actions": [{"type": "execute-scheduled-reinforcement", "orderId": order_id}]})
				continue
			rows.append({"key": "action:%d:reinforcement:%s" % [revision, order_id],
				"label": "放置增援 · %s" % str(entry.get("ref", order_id)),
				"actions": [{"type": "begin-reinforcement-placement", "orderId": order_id}]})
		# TTW 3.5c：苏军增援阶段可把标记 20 格内、战略模式走得到的在图单位整编放进盒。
		if side == "soviet":
			var rvgk_shared := {}
			for box_id: String in CampaignRvgk.BOXES:
				for ids: Array in CampaignReinforcement.rvgk_enter_groups(state, data, box_id, rvgk_shared):
					rows.append({"key": "action:%d:rvgk-enter-%s-%d" % [revision, box_id, rows.size()],
						"label": "进 %s 盒 · %d 个单位（3.5c）" % [box_id, ids.size()],
						"actions": [{"type": CampaignReinforcement.ENTER_RVGK, "boxId": box_id,
							"unitIds": ids}]})
		if CampaignReinforcement.outstanding(progress).is_empty() and ready_rows == 0:
			rows.append({"key": "action:%d:reinforcement-close" % revision,
				"label": "完成增援日程（1.7）",
				"actions": [{"type": "complete-scheduled-reinforcements"}]})
		# TTW 3.3c：Offensive 只在苏军增援阶段开始时切换；规则层校验窗口与限制。
		if side == "soviet":
			rows.append_array(_posture_rows(state, data, "soviet", revision, "offensive"))
		return rows
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "supply":
		var side := str(cursor.get("phasing", ""))
		var award: Variant = state.get("reinforcement", {}).get("window", {}).get("supplyAward")
		var rule := CampaignReinforcement.rules(data, side)
		if award == null and Campaign.first_turn_skip(data, state, "supply"):
			return [{"key": "action:%d:supply-skip" % revision, "label": "按剧本跳过首回合补给（SP 已就位）",
				"actions": [{"type": Campaign.SKIP_SUPPLY}]}]
		if award == null:
			var label := "领取固定补给（%d SP）" % int(rule.fixedSupplySp) if rule.has("fixedSupplySp") \
				else "掷补给表（1.7c）"
			return [{"key": "action:%d:supply-roll" % revision, "label": label,
				"actions": [{"type": "roll-campaign-supply"}]}]
		if award is Dictionary and str((award as Dictionary).get("status", "")) == "awaiting-placement":
			if bool(award.get("fixed", false)):
				var rows := []
				for placements: Array in CampaignSupplyPhase.fixed_placements(state, data, side):
					var amounts := PackedStringArray()
					for site: Dictionary in placements:
						amounts.append("%s · %dT" % [_supply_site_label(str(site.hex)), int(site.tokens)])
					rows.append({"key": "action:%d:fixed-supply:%d" % [revision, rows.size()],
						"label": "放置固定补给 · " + " / ".join(amounts),
						"actions": [{"type": "place-campaign-supply", "placements": placements}]})
				return rows
			var choices := CampaignSupplyPhase.placement_choices(state, data, side)
			if not choices.is_empty():
				var rows := []
				for index in choices.size():
					var placements: Array = choices[index]
					var amounts := PackedStringArray()
					for site: Dictionary in placements:
						var site_pool := str(site.pool)
						var site_hex := str(site.hex)
						if site_pool == "axis-hq" or (site_pool == "soviet-supply" \
								and site_hex == CampaignSupplyPhase.SOVIET_OFFMAP_AIR_BOX):
							amounts.append("%s %dT" % [_supply_site_label(site_hex), int(site.tokens)])
					var suffix := "默认" if index == 0 else ("按配额")
					if index > 0 and not amounts.is_empty():
						suffix = ("HQ/空军基地 " if side == "axis" else "离图空军盒 ") + " / ".join(amounts)
					rows.append({"key": "action:%d:supply-place:%d" % [revision, index],
						"label": "放置补给（1.7c）· " + suffix,
						"actions": [{"type": "place-campaign-supply", "placements": placements}]})
				return rows
			var forfeitable := CampaignSupplyPhase.forfeitable_tokens(state, data, side)
			if forfeitable > 0:
				return [{"key": "action:%d:supply-forfeit" % revision,
					"label": "作废无处可放的补给（%dT）" % forfeitable,
					"actions": [{"type": CampaignSupplyPhase.FORFEIT}]}]
		return []
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) \
			in ["variable-replacements", "rebuild-consolidate"] and Rumania.due(state, viewer):
		return [{"key": "action:%d:rumania-check" % revision, "label": "掷罗马尼亚崩溃检查（2.5b）",
			"actions": [{"type": Rumania.TYPE_ROLL}]}]
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "ordinary" \
			and str(state.get("reinforcement", {}).get("window", {}).get("segment", "")) == "variable-replacements":
		var window: Dictionary = state.get("reinforcement", {}).get("window", {})
		var award: Variant = window.get("replacementAward")
		# 07/09 原文明写没有补员：该方这一段没有可点的动作（07 轴心有固定 Pax 与日程 Eq，不算无补员）。
		if not CampaignScenarioFlags.has_replacements(data, str(cursor.get("phasing", ""))):
			return []
		var rule := CampaignReinforcement.rules(data, str(cursor.get("phasing", "")))
		if award == null and rule.has("fixedPax"):
			var label := "领取固定补员（%d Pax）" % int(rule.fixedPax) if int(rule.fixedPax) > 0 \
				else "完成补员（本方无补员）"
			return [{"key": "action:%d:replacement-fixed" % revision, "label": label,
				"actions": [{"type": "roll-campaign-replacements"}]}]
		if award == null and Campaign.first_turn_skip(data, state, "replacements"):
			return [{"key": "action:%d:replacement-skip" % revision, "label": "按剧本跳过首回合补员表",
				"actions": [{"type": Campaign.SKIP_REPLACEMENTS}]}]
		if award == null:
			return [{"key": "action:%d:replacement-roll" % revision, "label": "掷补员表（1.7a）",
				"actions": [{"type": "roll-campaign-replacements"}]}]
		if award is Dictionary and bool((award as Dictionary).get("special", false)) \
				and (window.get("specialReplacements", []) as Array).is_empty():
			return [{"key": "action:%d:special-replacement-roll" % revision, "label": "掷特殊补员（1.7b）",
				"actions": [{"type": "roll-campaign-special-replacement"}]}]
		return []
	if rebuild is Dictionary:
		var choices := RebuildView.actions(rebuild, state, data, str(selection.get("unitId", "")), revision)
		choices.append_array(RebuildView.hex_actions(rebuild, state, data, viewer, revision,
			str(selection.get("hex", ""))))
		# TTW 3.3d：Regrouping 只在苏军增援阶段结束时切换。
		if str(cursor.get("phasing", "")) == "soviet":
			choices.append_array(_posture_rows(state, data, "soviet", revision, "regrouping"))
		choices.append({"key": "action:%d:rebuild-close" % revision, "label": "完成重建／整编",
			"actions": [{"type": "complete-campaign-rebuilds"}]})
		return choices
	if phase == "reinforcement" and str(state.get("reinforcement", {}).get("stage", "")) == "closing":
		var closing_rows := []
		if str(cursor.get("phasing", "")) == "soviet":
			closing_rows.append_array(_posture_rows(state, data, "soviet", revision, "regrouping"))
		closing_rows.append({"key": "action:%d:reinforcement-finish" % revision, "label": "结束增援阶段",
			"actions": [{"type": "complete-campaign-reinforcement"}]})
		return closing_rows
	if phase == "supply":
		if viewer != str(cursor.get("phasing", "")):
			return []
		var stage := CampaignSupplyStage.view(state, data, str(cursor.get("phasing", "")))
		var supply_rows := []
		match str(stage.get("segment", "")):
			"stock-recovery":
				var definitions: Dictionary = data.get("view", {}).get("catalog", {}).get("definitions", {})
				for item: Dictionary in stage.get("offers", []):
					var unit: Dictionary = state.opening.units[item.unitId]
					var name := str(definitions.get(unit.get("definition", ""), {}).get("name", item.unitId))
					supply_rows.append({"key": "action:%d:recover:%s:%d" % [revision, item.unitId, item.levels],
						"label": "恢复部队储备 · %s · %d 档 · %dT" % [name, item.levels, item.tokens],
						"actions": [{"type": CampaignSupplyStage.TYPE_RECOVER,
							"unitId": item.unitId, "payments": item.payments}]})
				if (stage.get("unitIds", []) as Array).is_empty():
					var label := "完成部队储备恢复（12.10e）" if (stage.get("remainder", []) as Array).is_empty() \
						else "消耗不足一档的可达补给并结束恢复（12.10eC）"
					supply_rows.append({"key": "action:%d:supply-recovery-close" % revision, "label": label,
						"actions": [{"type": CampaignSupplyStage.TYPE_COMPLETE_RECOVERY}]})
			"trace-and-feeding":
				for entry: Dictionary in stage.get("pending", []):
					supply_rows.append({"key": "action:%d:trace-%s" % [revision, str(entry.formation)],
						"label": "选定编队 trace 锚点：%s → %s" % [str(entry.formation), str(entry.anchor)],
						"actions": [{"type": "choose-campaign-formation-trace",
							"formation": str(entry.formation), "anchor": str(entry.anchor)}]})
				if (stage.get("pending", []) as Array).is_empty() and not bool(stage.get("checked", false)):
					supply_rows.append({"key": "action:%d:supply-attrition-check" % revision,
						"label": "检查缺补给损耗（12.8）",
						"actions": [{"type": "check-campaign-attrition"}]})
			"attrition":
				var window_value: Variant = state.get("supplyPhase")
				var stacks: Array = (window_value as Dictionary).get("attrition", []) if window_value is Dictionary else []
				for item: Dictionary in stacks:
					if item.get("assigned") == true:
						continue
					# 12.8 的损耗步数可在整堆内拆分承担，不要求单枚算子吃下全部。
					var due := int(item.get("losses", 0))
					var allocation := []
					var need := due
					for raw: Variant in item.get("units", []):
						if need <= 0:
							break
						var id := str(raw)
						var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
						if not CampaignSupplyStage.can_lose_steps(unit):
							continue
						var take := mini(Losses.remaining(unit), need)
						if take <= 0:
							continue
						allocation.append({"unitId": id, "steps": take})
						need -= take
					if need == 0 and not allocation.is_empty():
						supply_rows.append({"key": "action:%d:attrition-%s" % [revision, str(item.get("hex", ""))],
							"label": "损耗：%s 共 %d 步" % [str(item.get("hex", "")), due],
							"actions": [{"type": "assign-campaign-attrition", "hex": str(item.get("hex", "")),
								"allocation": allocation}]})
					break
				var unassigned := 0
				for item: Dictionary in stacks:
					if item.get("assigned") != true:
						unassigned += 1
				if unassigned == 0:
					supply_rows.append({"key": "action:%d:supply-close" % revision,
						"label": "完成补给阶段（12.0）",
						"actions": [{"type": "complete-campaign-supply"}]})
			_:
				pass
		return supply_rows
	if phase == "movement":
		var pending: Variant = state.get("barrage")
		if pending is Dictionary and pending.get("kind") == "front":
			return DnieperMenu.build(state, {}, data, viewer, str(pending.target), "", revision) \
				if pending.get("defender") == viewer else []
		if viewer != str(cursor.get("phasing", "")):
			return []
		var rows := _mode_actions(state, data, str(cursor.get("phasing", "")), selection, revision)
		rows.append_array(_fuel_actions(state, data, str(cursor.get("phasing", "")), selection, revision))
		if str(state.get("movementSegment", "")) == "movement":
			var unit_id := str(selection.get("unitId", ""))
			var selected: Array = selection.get("unitIds", [])
			if selected.is_empty() and not unit_id.is_empty():
				selected = [unit_id]
			var transports := Transport.campaign_options(state, viewer, selected, data)
			if selected.size() == 1:
				var group := Transport.same_hex_group(state.opening.units, viewer, selected[0], data)
				if group.size() > 1:
					transports.append_array(Transport.campaign_options(state, viewer, group, data))
			for action: Dictionary in transports:
				var pieces: Array = action.divisions.map(func(row: Dictionary) -> String:
					return "%d 点" % row.points if row.tokens == 0 else "%d 点载 %dT" % [row.points, row.tokens])
				var label := "重包运输点数 · " + " + ".join(pieces)
				if action.unitIds.size() > 1:
					label = "重包同格 %d 枚 · %s" % [action.unitIds.size(), " + ".join(pieces)]
				if action.has("continueWith"):
					label += " · 续移第 %d 枚" % (int(action.continueWith) + 1)
				rows.append({"key": "action:%d:transport:%d" % [revision, rows.size()], "label": label, "actions": [action]})
			var flip := CampaignExtenders.offer(state, viewer, unit_id, data)
			if not flip.is_empty():
				rows.append({"key": "action:%d:extender:%s" % [revision, unit_id],
					"label": flip.label, "actions": [flip.action]})
			if str(cursor.get("phasing", "")) == "soviet":
				rows.append_array(_rvgk_marker_rows(state, data, revision))
			if str(cursor.get("phasing", "")) == "axis":
				rows.append_array(_kg_marker_rows(state, data, selection, revision))
				var relocation := CampaignScenarioRules.offer(state, data, selection)
				if not relocation.is_empty():
					rows.append({"key": "action:%d:hq-relocation" % revision,
						"label": relocation.label, "actions": [relocation.action]})
			var stack := _stack_action(state, data, str(cursor.get("phasing", "")), selection, revision)
			if not stack.is_empty():
				rows.append(stack)
			# TTW 1.5/1.5a/1.5b 舟桥渡口与修桥令；1.4d 赫松渡轮渡运 SP。
			var phasing := str(cursor.get("phasing", ""))
			rows.append_array(_volga_rows(state, data, phasing, revision))
			rows.append_array(_ferry_supply_rows(state, data, phasing, revision))
			if phasing == "axis":
				rows.append_array(_kessel_free_rows(state, data, selection, revision))
			rows.append_array(_airfield_work_rows(state, data, selection, revision, phasing))
			rows.append_array(_campaign_hedgehog_rows(state, data, selection, phasing, revision, "action"))
			rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer, str(selection.get("hex", "")), revision))
		if str(state.get("movementSegment", "")) == "breakout":
			rows.append({"key": "action:%d:breakout-close" % revision, "label": "结束突破段（6.0）",
				"actions": [{"type": "complete-campaign-breakout"}]})
		elif str(state.get("movementSegment", "")) == "movement":
			if str(cursor.get("phasing", "")) == "soviet" and _rvgk_unmoved(state):
				for box_id: String in CampaignRvgk.BOXES:
					var plan := CampaignRvgk.release_plan(state, data, box_id, "soviet")
					if plan.is_empty():
						continue
					rows.append({"key": "action:%d:rvgk-%s" % [revision, box_id],
						"label": "从 %s 盒放出 %d 个单位（3.5d）" % [box_id, plan.size()],
						"actions": [{"type": "release-campaign-rvgk", "boxId": box_id,
							"placements": plan}]})
			rows.append_array(_overstack_rows(state, str(cursor.get("phasing", "")), revision))
			rows.append({"key": "action:%d:movement-close" % revision, "label": "结束移动段（6.0）",
				"actions": [{"type": "complete-campaign-ground-movement"}]})
		elif str(state.get("movementSegment", "")) == "barrage":
			var active := FrontBarrage.active(state)
			var barrage_hex := str(selection.get("hex", ""))
			if active.is_empty():
				rows.append({"key": "action:%d:phase-close" % revision, "label": "结束移动阶段（进入补给）",
					"actions": [{"type": "complete-campaign-movement-phase"}]})
			else:
				var label := "撤回炮兵标记" if active.targets.is_empty() else "结束方面军轰炸"
				rows.append({"key": "action:%d:front-barrage-close" % revision, "label": label,
					"actions": [{"type": FrontBarrage.CLOSE}]})
			rows.append_array(DnieperMenu._air_barrage_rows(state, data, viewer, barrage_hex, revision))
			rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer, barrage_hex, revision))
		return rows
	if phase == "reaction":
		var side := CampaignMovement.acting_side(cursor)
		if viewer != "" and side != viewer:
			return []
		var reaction_rows := []
		if str(state.get("lateTurnSegment", "")) == "movement":
			var stack_row := _stack_action(state, data, side, selection, revision)
			if not stack_row.is_empty():
				reaction_rows.append(stack_row)
			if side == "axis":
				reaction_rows.append_array(_kg_reaction_rows(state, data, revision))
			reaction_rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer,
				str(selection.get("hex", "")), revision))
			reaction_rows.append({"key": "action:%d:reaction-shooting" % revision,
				"label": "结束反应移动（进入射击）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "shooting"}]})
		elif str(state.get("lateTurnSegment", "")) == "shooting":
			var shooting_hex := str(selection.get("hex", ""))
			reaction_rows.append({"key": "action:%d:reaction-close" % revision,
				"label": "结束反应阶段（进入战斗）",
				"actions": [{"type": "complete-campaign-reaction"}]})
			reaction_rows.append_array(DnieperMenu._air_barrage_rows(state, data, viewer, shooting_hex, revision))
			reaction_rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer, shooting_hex, revision))
		return reaction_rows
	if phase == "combat" or phase == "exploitation":
		var side := CampaignMovement.acting_side(cursor)
		if viewer != "" and side != viewer:
			return []
		if state.get("combat") != null or state.get("barrage") != null:
			return []
		var late_rows := []
		var segment := str(state.get("lateTurnSegment", ""))
		if segment == "movement" and phase == "exploitation":
			late_rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer,
				str(selection.get("hex", "")), revision))
			late_rows.append({"key": "action:%d:late-shooting" % revision,
				"label": "结束进击移动（进入射击）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "shooting"}]})
		elif segment == "shooting":
			late_rows.append({"key": "action:%d:late-combat" % revision,
				"label": "结束射击段（进入地面战斗）",
				"actions": [{"type": "complete-campaign-late-segment", "segment": "ground-combat"}]})
			if phase == "exploitation":
				var shooting_hex := str(selection.get("hex", ""))
				late_rows.append_array(DnieperMenu._air_barrage_rows(state, data, viewer, shooting_hex, revision))
				late_rows.append_array(DnieperMenu._air_launch_rows(state, data, viewer, shooting_hex, revision))
		if phase == "combat" and segment == "ground-combat":
			late_rows.append({"key": "action:%d:combat-close" % revision,
				"label": "结束战斗阶段（进入进击）",
				"actions": [{"type": "complete-campaign-combat"}]})
		if phase == "exploitation" and segment == "ground-combat":
			late_rows.append({"key": "action:%d:exploit-close" % revision,
				"label": "结束进击阶段（进入清整）",
				"actions": [{"type": "complete-campaign-exploitation"}]})
		return late_rows
	if phase == "cleanup":
		if viewer != "" and str(cursor.get("phasing", "")) != viewer:
			return []
		return [{"key": "action:%d:cleanup-close" % revision,
			"label": "结束清整（换手/下一回合）",
			"actions": [{"type": "complete-campaign-cleanup"}]}]
	return []


## OCS v4.3 §9.14c：进格夺取的拥有者分配窗口。等待方只看到提示，不给任何可提交动作；
## 拥有者按"哪一枚先吃夺取量"逐行列候选，位移格由规则层的最近合法格填好。
static func _capture_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	var queue: Array = state.capturePending
	var first: Dictionary = queue[0]
	var hex := str(first.get("hex", ""))
	var owner := str(first.get("owner", ""))
	var queued := "" if queue.size() <= 1 else "（另有 %d 处待安排）" % (queue.size() - 1)
	if owner != viewer:
		var owner_label := str(ScorpionView.SIDE_NAMES.get(owner, owner))
		return [{"key": "action:%d:capture-wait" % revision, "group": "夺取位移",
			"label": "等待%s安排 %s 的夺取位移%s" % [owner_label, hex, queued], "actions": []}]
	var candidates: Array = CampaignCapture.settle_actions(state, data)
	if candidates.is_empty():
		return [{"key": "action:%d:capture-blocked" % revision, "group": "夺取位移",
			"label": "%s 的夺取位移没有合法落位%s" % [hex, queued], "actions": []}]
	var rows: Array = []
	for index in candidates.size():
		var action: Dictionary = candidates[index]
		var subject := str(action.get("subject", ""))
		var label := "按候选顺序安排 %s 的夺取位移" % hex
		if subject != "":
			label = "由 %s 优先承担夺取（%s）" % [_short_unit(subject), hex]
		if index == 0:
			label += queued
		rows.append({"key": "action:%d:capture-settle-%d" % [revision, index],
			"group": "夺取位移", "label": label, "actions": [action]})
	return rows


static func _short_unit(unit_id: String) -> String:
	var at := unit_id.rfind(":")
	return unit_id.substr(at + 1) if at >= 0 else unit_id


## 待决结果与地形选择同时出现在侧栏和目标格菜单。
static func result_controls(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	var pending: Variant = state.get("barrage")
	if not pending is Dictionary:
		pending = state.get("combat")
	if not pending is Dictionary:
		return []
	return DnieperMenu.build(state, {}, data, viewer, str(pending.get("target", "")), "", revision)


static func _front_assignments(state: Dictionary, data: Dictionary, viewer: String,
		id: String, revision: int) -> Array:
	var rows: Array = []
	if not FrontBarrage.assignment_window(state, viewer):
		return rows
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(id, {})
	if not FrontBarrage.is_army_hq_for(data, unit):
		return rows
	for front: Dictionary in FrontBarrage.fronts(state, data):
		var number := int(front.front)
		if FrontBarrage.assignment_of(state, id) == number:
			continue
		rows.append({"key": "action:%d:assign-army:%d" % [revision, number],
			"label": "编入第 %d 方面军" % number,
			"actions": [{"type": FrontBarrage.ASSIGN, "front": number, "armyId": id}]})
	return rows


## Q07：四条方面军需要 1|2、2|3、3|4 三条线；返回排序后的相邻对。
static func front_pairs(state: Dictionary, data: Dictionary) -> Array:
	var numbers := []
	for front: Dictionary in FrontBarrage.fronts(state, data):
		numbers.append(int(front.get("front", 0)))
	numbers.sort()
	var pairs := []
	for index in maxi(numbers.size() - 1, 0):
		pairs.append([int(numbers[index]), int(numbers[index + 1])])
	return pairs


static func _front_boundary_lines(state: Dictionary, data: Dictionary) -> Array:
	var lines: Variant = state.get("campaign", {}).get("frontBoundaries", {}).get("lines", [])
	if not lines is Array:
		return []
	return _boundary_points(lines, data)


static func _front_boundary_draft(draft: Dictionary, state: Dictionary, data: Dictionary) -> Dictionary:
	var pairs := front_pairs(state, data)
	var index := int(draft.get("index", 0))
	var lines := _boundary_points(draft.get("lines", []), data)
	var result := {"lines": lines, "index": index, "pairs": pairs.size()}
	var start := str(draft.get("start", ""))
	if start != "":
		var point: Dictionary = CampaignLayout.layout(data.view.get("hexLayout", {}), start)
		if not point.is_empty():
			result["start"] = point
	if index < pairs.size():
		var pair: Array = pairs[index]
		result["pair"] = pair
		result["hint"] = "方面军边界：第 %d/%d 条（%d|%d）· %s" % [
			index + 1, pairs.size(), int(pair[0]), int(pair[1]),
			"点第二个格心" if start != "" else "点第一个格心"]
	return result


static func _boundary_points(lines: Variant, data: Dictionary) -> Array:
	var rows := []
	if not lines is Array:
		return rows
	var table: Dictionary = data.view.get("hexLayout", {})
	var palette := [Color(0.98, 0.72, 0.24), Color(0.42, 0.86, 0.96), Color(0.86, 0.52, 0.98)]
	for item: Variant in lines:
		if not item is Dictionary:
			continue
		var line: Dictionary = FrontGeometry.extend_line(data, item)
		var a: Dictionary = CampaignLayout.layout(table, str(line.get("aOuter", line.get("a", ""))))
		var b: Dictionary = CampaignLayout.layout(table, str(line.get("bOuter", line.get("b", ""))))
		if a.is_empty() or b.is_empty():
			continue
		var pair: Array = line.get("fronts", [])
		var color: Color = palette[(int(pair[0]) - 1) % palette.size()] if pair.size() == 2 else palette[0]
		rows.append({"fronts": pair, "a": a, "b": b, "color": color})
	return rows
static func _mode_actions(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id.is_empty() or str(state.get("movementSegment", "")) != "movement":
		return []
	var rows := []
	for option: Dictionary in CampaignMovement.mode_options(state, data, side, unit_id):
		var mode := str(option.get("mode", ""))
		var orientation := str(option.get("orientation", ""))
		var suffix := mode if orientation == "" else "%s-%s" % [mode, orientation]
		rows.append({"key": "action:%d:mode:%s:%s" % [revision, unit_id, suffix],
			"label": str(option.get("label", mode)),
			"actions": [{"type": "set-campaign-mode", "unitId": unit_id, "mode": mode, "orientation": orientation}]})
	return rows


## 选中单位所在格还有同方可动单位时，给一个整堆移动开关；下一格点击整堆一起走。
static func _stack_action(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Dictionary:
	var unit_id := str(selection.get("unitId", ""))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var selected: Dictionary = units.get(unit_id, {})
	if selected.is_empty() or str(selected.get("side", "")) != side \
			or selected.get("combat") != true or str(selected.get("kind", "")) not in ["land", "hq"]:
		return {}
	var hex := str(selected.get("hex", ""))
	var progress: Variant = state.get("groundMovement")
	var moved: Array = (progress as Dictionary).get("moved", []) if progress is Dictionary else []
	var ids := []
	for id: String in units:
		var unit: Dictionary = units[id]
		var profile := CampaignMovement.movement_profile(unit, data)
		if str(unit.get("side", "")) != side or str(unit.get("hex", "")) != hex \
				or unit.get("combat") != true or str(unit.get("kind", "")) not in ["land", "hq"] \
				or moved.has(id) or float(profile.get("allowance", 0)) <= 0.0 \
				or (UnitModel.is_fuel_mobility(profile.get("mobility", "leg")) \
					and not SeriesFuel.has_phase_fuel(state, unit)):
			continue
		ids.append(id)
	if ids.size() < 2:
		return {}
	return {"key": "action:%d:stack-move" % revision, "label": "整堆移动（%d 枚）" % ids.size(),
		"actions": [{"type": "select-campaign-stack", "unitIds": ids}]}


## 选中未加油的机械化单位时，列出该单位 12.3a/12.3c 拖得到的具象补给站。
static func _fuel_actions(state: Dictionary, data: Dictionary, side: String, selection: Dictionary,
		revision: int) -> Array:
	var unit_id := str(selection.get("unitId", ""))
	if unit_id.is_empty():
		return []
	var unit: Dictionary = state.get("opening", {}).get("units", {}).get(unit_id, {})
	if unit.is_empty() or str(unit.get("side", "")) != side or unit.get("combat") != true:
		return []
	var rows := []
	# TTW 4.2（4.0 可选规则）：整编队 1T。限制由规则层判，菜单有编队就给一行，
	# 即使这名成员自己已加过油，也允许从它所在的编队入口买整编队的 Jansen 油。
	var formation := str(unit.get("formation", ""))
	if not formation.is_empty() and JansenFuel.enabled(state) and JansenFuel.window_open(state, side) \
			and not JansenFuel.active_for(state, side, formation):
		for source: Dictionary in CampaignFuel.sources(state, data, side, unit_id):
			rows.append({"key": "action:%d:jansen:%s" % [revision, str(source.key)],
				"label": "Jansen 整编队加油 1T · %s（4.2）" % str(source.label),
				"actions": [{"type": "fuel-campaign-formation", "formation": formation,
					"sourceKey": str(source.key)}]})
	var profile := CampaignMovement.movement_profile(unit, data)
	if not UnitModel.is_fuel_mobility(profile.get("mobility", "leg")) \
			or SeriesFuel.has_phase_fuel(state, unit):
		return rows
	for source: Dictionary in CampaignFuel.sources(state, data, side, unit_id):
		rows.append({"key": "action:%d:fuel:%s" % [revision, str(source.key)],
			"label": "加油 · %s" % str(source.label),
			"actions": [{"type": "fuel-campaign-unit", "unitId": unit_id, "sourceKey": str(source.key)}]})
	return rows


## 点击命中：战役图只按实测格心，S08 的印刷网格公式不适用。
## 3.5a A：苏军移动阶段的标记铁路移动，一行一条合法终点路线。
static func _rvgk_marker_rows(state: Dictionary, data: Dictionary, revision: int) -> Array:
	var rows := []
	var left := CampaignRailTransport.remaining(state, "soviet", int(state.get("turn", 1)))
	for box_id: String in CampaignRvgk.BOXES:
		for raw: Variant in CampaignRvgk.marker_routes(state, data, box_id):
			var path: Array = raw
			var priced := CampaignRvgk.marker_route_cost(state, data, path)
			if not bool(priced.get("ok", false)) or float(priced.get("cost", 0.0)) > left:
				continue
			var last := str(path[path.size() - 1])
			rows.append({"key": "action:%d:rvgk-marker-%s-%s" % [revision, box_id, last],
				"label": "%s 标记铁路移至 %s（%.1f RE，3.5a）"
					% [box_id, last, float(priced.get("cost", 0.0))],
				"actions": [{"type": "move-campaign-rvgk-marker", "boxId": box_id, "path": path}]})
	rows.append_array(_rvgk_independent_rows(state, data, revision))
	return rows


## 3.5d B：独立单位必须随坦克集团军 HQ 出盒；一行一个 HQ 批次（该 HQ 至多带 5 RE）。
static func _rvgk_independent_rows(state: Dictionary, data: Dictionary, revision: int) -> Array:
	var rows := []
	if not _rvgk_unmoved(state):
		return rows
	for box_id: String in CampaignRvgk.BOXES:
		for raw: Variant in CampaignRvgk.independent_plans(state, data, box_id, "soviet"):
			var plan: Dictionary = raw
			var placements := CampaignRvgk.independent_placements(state, data, box_id, plan)
			if placements.is_empty():
				continue
			var ids: Array = plan.get("units", [])
			rows.append({"key": "action:%d:rvgk-independent-%s" % [revision, str(plan.get("hqId", ""))],
				"label": "放出 %d 个独立单位（随坦克集团军 HQ，共 %d RE，3.5d）"
					% [ids.size(), int(plan.get("re", 0))],
				"actions": [{"type": "release-campaign-rvgk", "boxId": box_id,
					"placements": placements}]})
	return rows


## OCS 4.8a：超堆叠格的拥有者逐枚给出"摧毁"入口，降到 10 RE 后才能收口。
static func _overstack_rows(state: Dictionary, side: String, revision: int) -> Array:
	var rows := []
	var over := CampaignMovement.overstacked(state, side)
	if over.is_empty():
		return rows
	var units: Dictionary = state.get("opening", {}).get("units", {})
	for hex: String in over:
		for id: String in units:
			var unit: Dictionary = units[id]
			if str(unit.get("side", "")) != side or unit.get("deadPile") == true \
					or unit.get("combat") != true or str(unit.get("hex", "")) != hex:
				continue
			rows.append({"key": "action:%d:overstack-%s-%s" % [revision, hex, id],
				"label": "摧毁 %s（%s 超堆叠 %d RE，4.8a）" % [id, hex, int(over[hex])],
				"actions": [{"type": CampaignMovement.TYPE_DISCARD_OVERSTACK, "unitId": id}]})
	return rows


## 2.4e：轴心移动阶段放/收回 KG 标记。放置以选中单位所在格为准。
static func _kg_marker_rows(state: Dictionary, data: Dictionary, selection: Dictionary,
		revision: int) -> Array:
	var rows := []
	var table := CampaignKampfgruppe.marker_table(state)
	var turn := int(state.get("cursor", {}).get("turn", 0))
	var units: Dictionary = state.get("opening", {}).get("units", {})
	var hex := str(units.get(str(selection.get("unitId", "")), {}).get("hex", ""))
	if hex != "" and not CampaignKampfgruppe.stacked(state, hex, data).is_empty() \
			and bool(CampaignKampfgruppe.capacity(state, hex, data).get("ok", false)):
		for key: String in table:
			if str(table[key].get("hex", "")) != "":
				continue
			rows.append({"key": "action:%d:kg-place-%s" % [revision, key],
				"label": "放置 KG 标记 · %s（%s，2.4e）" % [str(table[key].get("name", key)), hex],
				"actions": [{"type": CampaignKampfgruppe.TYPE_PLACE, "marker": key, "hex": hex}]})
	for key: String in table:
		var row: Dictionary = table[key]
		if str(row.get("hex", "")) == "" or int(row.get("turn", 0)) >= turn:
			continue
		rows.append({"key": "action:%d:kg-recall-%s" % [revision, key],
			"label": "收回 KG 标记 · %s（2.4e）" % str(row.get("name", key)),
			"actions": [{"type": CampaignKampfgruppe.TYPE_RECALL, "marker": key}]})
	return rows


## 2.4e：轴心反应阶段的 KG 骰、认领、放 2T。
static func _kg_reaction_rows(state: Dictionary, data: Dictionary, revision: int) -> Array:
	var rows := []
	var window: Variant = state.get("kampfgruppeReaction")
	if not window is Dictionary:
		return [{"key": "action:%d:kg-roll" % revision, "label": "掷 KG 反应骰（2.4e）",
			"actions": [{"type": CampaignKampfgruppe.TYPE_ROLL}]}]
	var used: Array = (window as Dictionary).get("used", [])
	var quota := int((window as Dictionary).get("quota", 0))
	var snapshot := CampaignKampfgruppe.status(state, data)
	if used.size() < quota:
		for key: String in snapshot:
			var row: Dictionary = snapshot[key]
			if bool(row.get("inPool", true)) or not bool(row.get("ok", false)):
				continue
			if used.has(key):
				continue
			rows.append({"key": "action:%d:kg-claim-%s" % [revision, key],
				"label": "认领 KG · %s（RE %d/%d，配额 %d/%d）"
					% [str(row.get("name", key)), int(row.get("re", 0)),
						CampaignKampfgruppe.MAX_RE, used.size(), quota],
				"actions": [{"type": CampaignKampfgruppe.TYPE_CLAIM, "marker": key}]})
	if not used.is_empty() and not bool((window as Dictionary).get("supplyPlaced", false)):
		for raw: Variant in used:
			var key := str(raw)
			var hex := str(snapshot.get(key, {}).get("hex", ""))
			if hex == "":
				continue
			rows.append({"key": "action:%d:kg-supply-%s" % [revision, key],
				"label": "在 %s 给 %s 放 2T（2.4e）" % [hex, str(snapshot.get(key, {}).get("name", key))],
				"actions": [{"type": CampaignKampfgruppe.TYPE_SUPPLY, "marker": key}]})
	return rows


## 3.5d B 只在本方移动阶段开始、尚未移动时给入口。
static func _rvgk_unmoved(state: Dictionary) -> bool:
	var progress: Variant = state.get("groundMovement")
	var moved: Array = (progress as Dictionary).get("moved", []) if progress is Dictionary else []
	return moved.is_empty()


## TTW 3.2 / OCS ch.14：待应答空军任务菜单。复用 08 的纯展示整理，规则校验仍由规则层完成。
static func _air_pending_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	var board := CampaignAirOperations.board_view(state, data)
	var menu: Array = []
	if state.get("airfieldCapacityChoice") is Dictionary:
		ScorpionView._append_air_capacity_menu(board, viewer, data, menu)
	else:
		ScorpionView._append_air_pending_menu(board, viewer, data, menu)
	var rows := []
	for entry: Dictionary in menu:
		rows.append({"key": "action:%d:air:%d" % [revision, rows.size()],
			"label": str(entry.get("label", "")), "actions": entry.get("actions", [])})
	return rows


static func _air_drop_plan_view_rows(state: Dictionary, data: Dictionary, viewer: String, revision: int) -> Array:
	if viewer != "soviet" or str((state.get("cursor", {}) as Dictionary).get("phasing", "")) != "soviet":
		return []
	var plan_value: Variant = state.get("campaignDropPlan")
	if not plan_value is Dictionary or (plan_value as Dictionary).is_empty():
		return []
	var plan: Dictionary = plan_value
	var rows := []
	rows.append({"key": "action:%d:drop-delay" % revision,
		"label": "空投计划（第 %d 回合）延后 1 回合" % int(plan.get("turn", 0)),
		"actions": [{"type": "delay-air-drop"}]})
	rows.append({"key": "action:%d:drop-cancel" % revision, "label": "取消空投计划",
		"actions": [{"type": "cancel-air-drop"}]})
	return rows


static func hex_at(data: Dictionary, x: float, y: float) -> String:
	return CampaignLayout.hex_at(data.view.get("hexLayout", {}), x, y)
