extends RefCounted

const Match := preload("res://works/smolensk/runtime/match.gd")
const Session := preload("res://scripts/session/match_session.gd")
const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Table := preload("res://works/smolensk/view/table.gd")
const Setup := preload("res://works/smolensk/runtime/setup_placement.gd")


static func _select(table: Control, definition_id: String) -> void:
	for candidate: Dictionary in table._game.rebuild_candidates():
		if candidate.definitionId == definition_id:
			table._select_rebuild(candidate.key)
			return


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	# 种子 5 的编队抽签将第 7 装甲师第 6 摩步团与侦察营互换。
	var game: RefCounted = Match.start(5, "01-smolensk-campaign").value
	game.confirm_setup()
	for item: Dictionary in Setup.items(game, game.actor()):
		if item.hex == "":
			game.setup_move_unit(item.id, Setup.candidates(game, item).keys()[0])
	expect.call(game.confirm_setup().ok, "完成全剧本初设")
	game.state.phase = Phase.REINFORCEMENT
	game.state.replHoldings.axis = {"pax": 1, "eq": 3, "ftr": 0, "tac": 0}
	var table := Table.new()
	table._game = game
	table._session = Session.from_match(game)
	table._hud = Table.Hud.new()
	table.add_child(table._hud)
	table._briefing = false
	table._show("rebuild")
	_select(table, "ax-armor_pz-ge-7-pz-6-mot-inf")
	table._pick_hex("04.07")
	var infantry: Dictionary = game.state.units.get(table._unit_id, {})
	expect.call(table._session.revision() == 1 and table._rebuild_key == "" and table._action == "rebuild"
		and game.state.replHoldings.axis.pax == 0 and game.state.replHoldings.axis.eq == 2,
		"首次重建耗 1 Pax 和 1 Eq，清空已失效的候选下标")
	expect.call(infantry.get("combat", false) and infantry.formation == "7 Pz Div" and infantry.allowance == 3,
		"初设死亡堆的摩步团保留编队和战斗属性")

	_select(table, "ax-armor_pz-ge-7-pz-iii-25-pz")
	expect.call(table._action == "rebuild-place", "选下一枚立即接受地图点击")
	var before: Dictionary = game.state.duplicate(true)
	table._pick_hex("15.25")
	expect.call(game.state == before and table._action == "rebuild-place" and table._notice != "",
		"超出指挥部范围不扣点，允许改点合法格")
	table._pick_hex("04.07")
	var panzer: Dictionary = game.state.units.get(table._unit_id, {})
	expect.call(table._session.revision() == 2 and game.state.replHoldings.axis.eq == 1
		and panzer.get("definitionId") == "ax-armor_pz-ge-7-pz-iii-25-pz" and panzer.allowance == 8
		and panzer.formation == "7 Pz Div" and panzer.id != infantry.id and game.units_at("04.07").size() == 2,
		"零 Pax 时同一指挥部、同一格再建 7-5-8，焦点转到新营")

	_select(table, "ax-armor_pz-ge-3-pz-ii-6-pz")
	table._pick_hex("04.18")
	expect.call(table._session.revision() == 3 and game.state.replHoldings.axis.eq == 0
		and table._selected_hex == "04.18", "换另一个指挥部继续重建")
	before = game.state.duplicate(true)
	_select(table, "ax-armor_pz-ge-4-pz-ii-35-pz")
	table._pick_hex("04.07")
	expect.call(game.state == before and table._notice.contains("补员不足"), "Eq 用完后明确提示且不改动局面")
	table._command("undo")
	expect.call(game.state.replHoldings.axis.eq == 1 and game.units_at("04.07").size() == 2,
		"撤回仅退还最后一次的 Eq，保留前两枚")
	table.free()
