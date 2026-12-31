extends RefCounted

## 联动初设「行动」面板（`scripts/view/linked_action_panel.gd`）与合并层的契约用例。
##
## 面板不自己判规则，只按合并层给的形状出两种行：可动件→可达格，断油件→付款来源。
## 因此这里锁的不是界面排版，而是**面板依赖的返回形状**：拿不到这些键，界面就会静默变成
## 「点了没反应」。任何一侧改码名或改行形状，先在这里红。

const Setup := preload("res://scripts/session/linked_campaigns.gd")
const MergedCampaign := preload("res://works/linked-campaigns/runtime/merged_campaign.gd")
const MergedMovement := preload("res://works/linked-campaigns/runtime/merged_movement.gd")
const MergedCombat := preload("res://works/linked-campaigns/runtime/merged_combat.gd")

const MAP_ID := "tfb-ttw"
const OPENING_ID := "september"
const SEED := 4321


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var opened := Setup.open_merged(MAP_ID, OPENING_ID, SEED)
	expect.call(opened.ok, "合并初设可装配")
	if not opened.ok:
		return
	var game: Dictionary = opened.value
	var side := MergedCampaign.phase_actor(game)
	expect.call(side != "", "开局有合法行动方")
	if side == "":
		return
	# 开局停在增援阶段：面板在可动名单为空时靠宿主「推进阶段」走到移动阶段，这里走同一条入口。
	var rows: Array = []
	for attempt: int in range(4):
		rows = MergedMovement.movable_units(game, side)
		if not rows.is_empty():
			expect.call(true, "推进 %d 次后到移动阶段（可动名单非空）" % attempt)
			break
		var advanced := MergedMovement.complete_phase(game, side)
		if not advanced.ok:
			expect.call(false, "推进阶段被拒：%s" % str(advanced.get("errorMessage", "")))
			return
		game = advanced.value.state if advanced.value.get("state") is Dictionary else game
	expect.call(not rows.is_empty(), "移动阶段有可动算子")
	if rows.is_empty():
		return

	var ready_row := {}
	var fuel_row := {}
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		for key: String in ["unitId", "hex", "ready", "reason"]:
			if not row.has(key):
				expect.call(false, "可动名单缺键 %s" % key)
				return
		if bool(row.get("ready", false)) and ready_row.is_empty():
			ready_row = row
		if str(row.get("reason", "")) == "link:move-fuel" and fuel_row.is_empty():
			fuel_row = row
	expect.call(not ready_row.is_empty(), "名单里有可动件")
	expect.call(not fuel_row.is_empty(), "名单里有断油件")
	expect.call(not fuel_row.is_empty() and fuel_row.has("fuelSources"), "断油件带 fuelSources 计数")

	# 1) 可动件：规划 → 提交，落格与日志同步。
	if not ready_row.is_empty():
		var unit_id := str(ready_row.get("unitId", ""))
		var from_hex := str(ready_row.get("hex", ""))
		var planned := MergedMovement.plan_movement(game, side, unit_id)
		expect.call(planned.ok, "可动件规划成功")
		if planned.ok:
			var paths: Dictionary = planned.value.get("paths", {}) if planned.value.get("paths") is Dictionary else {}
			expect.call(not paths.is_empty(), "规划带可达格 paths")
			if not paths.is_empty():
				var target := str(paths.keys()[0])
				var moved := MergedMovement.apply_action(game, side,
					{"type": "move-ground", "unitId": unit_id, "target": target})
				expect.call(moved.ok, "移动提交成功")
				if moved.ok:
					expect.call(str(moved.value.get("unitId", "")) == unit_id, "返回体带 unitId")
					expect.call(str(moved.value.get("target", "")) == target, "返回体带 target")
					expect.call(moved.value.get("state") is Dictionary, "返回体带 state（面板据此写回）")
					var units: Dictionary = game.get("units", {}) if game.get("units") is Dictionary else {}
					var piece: Dictionary = units.get(unit_id, {}) if units.has(unit_id) else {}
					expect.call(str(piece.get("hex", "")) == target, "盘面上该件已到目标格")
					expect.call(str(piece.get("hex", "")) != from_hex or from_hex == target, "出发格与目标格一致时不算位移")

	# 2) 断油件：两处拒绝码都要能被识别，付款来源形状要够面板出行。
	if not fuel_row.is_empty():
		var fuel_id := str(fuel_row.get("unitId", ""))
		var refused := MergedMovement.plan_movement(game, side, fuel_id)
		var code := str(refused.get("errorCode", "")) if not refused.ok else ""
		expect.call(str(fuel_row.get("reason", "")) == "link:move-fuel",
			"名单把断油件标成 link:move-fuel")
		expect.call(code in ["link:move-fuel", "move:fuel"],
			"规划被断油拦下且码形可识别（%s）" % code)
		var pending := MergedMovement.fuel_pending(game, side, fuel_id)
		expect.call(pending.ok, "断油件可取付款清单")
		if pending.ok:
			var value: Dictionary = pending.value
			expect.call(int(value.get("tokens", 0)) == 1, "单枚油面额 1T")
			expect.call(value.get("sources") is Array, "付款清单带 sources 数组")
			var sources: Array = value.get("sources", [])
			if not sources.is_empty():
				var source: Dictionary = sources[0]
				for key: String in ["id", "hex", "tokens"]:
					expect.call(source.has(key), "来源行带 %s" % key)
				var paid := MergedMovement.apply_action(game, side,
					{"type": "fuel-unit", "unitId": fuel_id, "source": str(source.get("id", ""))})
				expect.call(paid.ok, "供油提交成功")
				if paid.ok:
					var again := MergedMovement.plan_movement(game, side, fuel_id)
					expect.call(again.ok or str(again.get("errorCode", "")) != "move:fuel",
						"供油后不再因缺油被拒（%s）" % str(again.get("errorCode", "")))

	# 3) 未接动作显式回绝，不静默落到别的窗口。
	var unknown := MergedMovement.apply_action(game, side, {"type": "no-such-action"})
	expect.call(not unknown.ok, "未接动作被拒绝")
	expect.call(str(unknown.get("errorCode", "")) == "link:action", "拒绝码为 link:action")

	# 4) 战斗段（#241）：面板「列出可打目标格 → 点格预判」只依赖这两处返回形状。
	#    移动阶段本就不可打，列表为空是正常结果；要紧的是形状稳定、空列表不崩。
	var fight_rows := MergedCombat.targets(game, side)
	expect.call(fight_rows is Array, "可打目标格返回数组（不可打时为空列表，不崩）")
	for raw: Variant in fight_rows:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		for key: String in ["hex", "defenders", "candidates"]:
			expect.call(row.has(key), "目标格行带 %s" % key)
		break
	var refused := MergedCombat.preview(game, side, {"unitIds": [], "hex": "Z99.99"})
	expect.call(not refused.ok, "空参战名单的预判被拒绝，不静默成功")
	# 5) 战果选项两段（#243）：掷骰段与结算段在没有战果时都要明确回绝，不静默成功。
	var no_roll := MergedCombat.roll_only(game, side, "Z99.99")
	expect.call(not no_roll.ok, "无参战件的掷骰段被拒绝")
	expect.call(str(no_roll.get("step", "")) == "candidates", "掷骰段拒绝停在 candidates 步")
	var no_settle := MergedCombat.finish(game, side, "Z99.99", {})
	expect.call(not no_settle.ok, "无战果时的结算段被拒绝")
	expect.call(str(no_settle.get("step", "")) == "settle", "结算段拒绝停在 settle 步")
