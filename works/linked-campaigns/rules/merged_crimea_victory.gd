extends RefCounted

## L3（东线联动层）：CRM 05「铁十字」独立胜负（Crimea v1.1 §4.1 / 书 5.5 Scenario 3 原文）。
## 原文档序（自上向下依次判定，命中即止）：
##   ① 苏军战略：控制塞瓦斯托波尔两个城市格（F10.04 / F11.05）；
##   ② 苏军战役级：至少 1 个 Attack-Capable 苏军单位处于塞瓦斯托波尔（F10.04）10 格内**且有追溯补给**；
##   ③ 轴心战役级：控制 Feodosiya（F33.08，历史结果）；
##   ④ 轴心战略：控制 Kerch（F45.10）；
##   ⑤ 其余为平局。
##
## 分工：控制判据走 `merged_control.gd::control_of`（`hexControl` 优先、否则按盘面单位普查），
## 印刷格经 `data/board.gd::to_world` 投影成世界格；距离走 L1 `hex_grid.gd::distance`。
##
## **诚实边界**：②档的「追溯补给」依赖 12.6 补给网。补给**源表**已按 §12.6a 落地
## （`merged_supply_sources.gd`：TFB 2.1a/3.1a 边沿源 + TTW 2.1a/3.1a 派生与日期闸门），
## 但源到格的 trace 路径（沿公路/铁路不限长度、离路 5 MP、ZOC 阻挡）尚未装配，
## 因此本组件对②档仍只判**位置与 Attack-Capable**，补给一律标 `not-wired`。当②档只剩补给未判时，
## 组件返回 `pending-trace` 且**不给 winner**——因为②档优先于③④⑤，此时结论无法确定，
## 不能拿③④的结果冒充已结算。
##
## 时点：CRM 05 单作是 36 回合，合并盘面把两作时间线接成 63 回合（1943-09-26 → 1944-04-26），
## 本组件按**合并终局盘面**判（调用方在终局前取），不复用单作的回合数。

const LinkMap := preload("res://works/linked-campaigns/data/board.gd")
const MergedControl := preload("res://works/linked-campaigns/rules/merged_control.gd")
const HexGrid := preload("res://scripts/rules/series/hex_grid.gd")

const WORK := "crimea"
const TRACE_STATUS := "not-wired"


## 本联动包注入的 CRM 05 独立胜负表（`objectives.crimeaStandalone`），缺项返回空字典。
static func data(game: Dictionary) -> Dictionary:
	var objectives_v: Variant = game.get("objectives", {})
	if not objectives_v is Dictionary:
		return {}
	var row: Variant = (objectives_v as Dictionary).get("crimeaStandalone", null)
	return row if row is Dictionary else {}


## 逐档判定并给出组件结果。返回形状：
## `{status, winner, level, label, reason, bands[], control{}, sevastopol[], trace{}}`。
static func component(game: Dictionary) -> Dictionary:
	var sa := data(game)
	if sa.is_empty():
		return {"status": "not-wired", "note": "缺 CRM 05 独立胜负表（objectives.crimeaStandalone）"}
	var terminal_v: Variant = sa.get("terminal", {})
	var terminal: Dictionary = terminal_v if terminal_v is Dictionary else {}
	var bands_v: Variant = terminal.get("bands", [])
	var bands: Array = bands_v if bands_v is Array else []
	var out := {
		"status": "unbanded",
		"winner": "", "level": null, "label": "", "reason": "unbanded",
		"bands": [], "control": {}, "sevastopol": [], "trace": trace_block(),
	}
	var control_seen := {}
	var detail: Array = []
	var decided := false
	for raw: Variant in bands:
		if not raw is Dictionary:
			continue
		var band: Dictionary = raw
		var row := _band_row(game, band, control_seen)
		detail.append(row)
		if decided:
			# 结论已定：后续各档仍逐条判出、供界面显示原文全序，但不再改判。
			continue
		if bool(row.get("satisfied", false)):
			out["status"] = "scored"
			out["winner"] = str(band.get("winner", ""))
			out["level"] = band.get("level", null)
			out["label"] = str(band.get("label", ""))
			out["reason"] = "final"
			out["decisive"] = str(band.get("level", ""))
			decided = true
			continue
		if bool(row.get("pending", false)):
			# 该档优先于后续各档，补给未判即结论未定：不给 winner，如实标 pending-trace。
			out["status"] = "pending-trace"
			out["winner"] = ""
			out["level"] = band.get("level", null)
			out["label"] = str(band.get("label", ""))
			out["reason"] = "pending-trace"
			out["blockedBy"] = (row.get("pendingConditions", []) as Array).duplicate()
			decided = true
	out["bands"] = detail
	out["control"] = control_seen
	out["sevastopol"] = sevastopol_world(game)
	return out


## ②档补给未判的统一说明块（不复制 12.6 判据，只声明缺口）。
static func trace_block() -> Dictionary:
	return {"status": TRACE_STATUS,
		"note": "12.6 trace 路径未建（源表已按 §12.6a 落地，源到格的路径与 5 MP 出网未接）：本档只判位置与 Attack-Capable，补给未判"}


## 塞港两格（世界格）：与到达闸门同口径（`merged_control.city_hexes`，按盘面 `city_name=Sevastopol`），
## 缺地名时回退 `crimeaBonus` 印刷格投影。
static func sevastopol_world(game: Dictionary) -> Array:
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var out: Array = MergedControl.city_hexes(board, WORK, "Sevastopol")
	if not out.is_empty():
		return out
	var objectives_v: Variant = game.get("objectives", {})
	var bonus_v: Variant = (objectives_v as Dictionary).get("crimeaBonus", {}) \
		if objectives_v is Dictionary else {}
	var bonus: Dictionary = bonus_v if bonus_v is Dictionary else {}
	var printed_v: Variant = bonus.get("hexes", [])
	if printed_v is Array:
		for raw: Variant in printed_v:
			var world := LinkMap.to_world(board, WORK, str(raw))
			if world != "" and not out.has(world):
				out.append(world)
	out.sort()
	return out


## 单档：`satisfied`（全部条件为真）、`pending`（除未接判据外全真）、`pendingConditions`。
## `control_seen` 累积印刷格 → `{world, control}`，供 UI 显示与用例核对。
static func _band_row(game: Dictionary, band: Dictionary, control_seen: Dictionary) -> Dictionary:
	var conds_v: Variant = band.get("conditions", [])
	var conds: Array = conds_v if conds_v is Array else []
	var rows: Array = []
	var satisfied := true
	var pending_conds: Array = []
	for raw: Variant in conds:
		if not raw is Dictionary:
			continue
		var cond: Dictionary = raw
		var verdict := condition(game, cond, control_seen)
		var row := {"type": str(cond.get("type", "")), "ok": bool(verdict.get("ok", false)),
			"pending": bool(verdict.get("pending", false)), "facts": verdict.get("facts", {})}
		rows.append(row)
		if bool(row["pending"]):
			satisfied = false
			pending_conds.append(str(row["type"]))
		elif not bool(row["ok"]):
			satisfied = false
	var pending := (not satisfied) and (not pending_conds.is_empty())
	if pending:
		# 除未接判据外必须全真，否则该档本就不成立，不能挂 pending。
		for row: Variant in rows:
			var r: Dictionary = row
			if bool(r.get("pending", false)):
				continue
			if not bool(r.get("ok", false)):
				pending = false
				break
	return {"winner": str(band.get("winner", "")), "level": band.get("level", null),
		"label": str(band.get("label", "")), "satisfied": satisfied, "pending": pending,
		"pendingConditions": pending_conds, "conditions": rows}


## 单条件判定：`control` / `trace_within` / `always`（未知类型按不成立并记 `unknown`）。
static func condition(game: Dictionary, cond: Dictionary, control_seen: Dictionary) -> Dictionary:
	var kind := str(cond.get("type", ""))
	match kind:
		"control":
			return _control_condition(game, cond, control_seen)
		"trace_within":
			return _trace_condition(game, cond)
		"always":
			return {"ok": true, "pending": false, "facts": {}}
	var facts := {"unknown": kind}
	return {"ok": false, "pending": false, "facts": facts}


## 控制条件：所列印刷格**全部**由该方控制才算成立（原文「control both City hexes」）。
static func _control_condition(game: Dictionary, cond: Dictionary, control_seen: Dictionary) -> Dictionary:
	var side := str(cond.get("side", ""))
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var printed_v: Variant = cond.get("hexes", [])
	var printed: Array = printed_v if printed_v is Array else []
	var cells := {}
	var ok := not printed.is_empty()
	for raw: Variant in printed:
		var printed_hex := str(raw)
		var world := LinkMap.to_world(board, WORK, printed_hex)
		# 默认归属走地理口径（`merged_control.WORK_DEFAULT` = 克里米亚初设轴心），
		# 不能拿条件方当默认值，否则缺数据的格会被判成本条件方控制。
		var control := MergedControl.control_of(game, world) if world != "" else ""
		cells[printed_hex] = {"world": world, "control": control}
		if world != "":
			control_seen[printed_hex] = cells[printed_hex]
		if world == "" or control != side:
			ok = false
	return {"ok": ok, "pending": false, "facts": {"side": side, "hexes": cells}}


## 位置条件：该方 on-map 的 Attack-Capable 单位中，有任一距 `from` ≤ `radius`。
## 补给未接 → 只给位置事实，`pending=true` 由调用方决定是否用它否掉整档。
static func _trace_condition(game: Dictionary, cond: Dictionary) -> Dictionary:
	var side := str(cond.get("side", ""))
	var board: Dictionary = game.get("board", {}) if game.get("board") is Dictionary else {}
	var from := LinkMap.to_world(board, WORK, str(cond.get("from", "")))
	var radius := int(cond.get("radius", 0))
	var want_attack := bool(cond.get("attackCapable", false))
	if from == "":
		# 锚点印刷格投影不出来（盘面缺该图或格号不在表里）：不猜距离，也不挂 pending，
		# 让该档按不成立处理并把原因放进 facts，免得 HexGrid 拿空格号算距离。
		return {"ok": false, "pending": false,
			"facts": {"side": side, "from": "", "radius": radius, "attackCapable": want_attack,
				"error": "anchor-unprojected", "printed": str(cond.get("from", "")), "trace": TRACE_STATUS}}
	var units_v: Variant = game.get("units", {})
	var units: Dictionary = units_v if units_v is Dictionary else {}
	var nearest := ""
	var nearest_dist := -1
	var found := 0
	for raw_id: Variant in units.keys():
		var u_v: Variant = units[raw_id]
		if not u_v is Dictionary:
			continue
		var u: Dictionary = u_v
		if str(u.get("side", "")) != side or str(u.get("status", "")) != "on-map":
			continue
		var hex := str(u.get("hex", ""))
		if hex == "":
			continue
		if want_attack and not attack_capable(u):
			continue
		var dist := HexGrid.distance(hex, from)
		if dist > radius:
			continue
		found += 1
		if nearest_dist < 0 or dist < nearest_dist:
			nearest_dist = dist
			nearest = hex
	return {"ok": false, "pending": found > 0,
		"facts": {"side": side, "from": from, "radius": radius, "attackCapable": want_attack,
			"units": found, "nearest": nearest, "nearestDistance": nearest_dist,
			"trace": TRACE_STATUS}}


## OCS Attack-Capable：合并库原始件按 `combat` 归一。`attackCapable` 若某作品注入则一并采信
## （取「任一为真」：CRM 单位库实测无该键，两种口径都回落到 `combat`，但若某处把它写成
## `false` 而 `combat` 为真，按 or 不会把能攻击的件误判成不能攻击）。
static func attack_capable(unit: Dictionary) -> bool:
	if bool(unit.get("combat", false)):
		return true
	return bool(unit.get("attackCapable", false))
