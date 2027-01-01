extends RefCounted

## 通规集战斗交互模型：确认地形后自动滚完奇袭/列移位/战斗骰，只在玩家需要决定时停下。
## 只读宿主给出的待结算报告与可用步数，输出窗口阶段、展示行与命令形状；
## 不掷骰、不扣补给、不写权威状态；骰序与九步判据仍由通规规则层与宿主运行时持有。

const CombatSteps := preload("res://scripts/rules/series/combat_steps.gd")


## 地形确认后的推进：不再要求单独“掷奇袭骰”“确认奇袭”“查看战果”三次点击。
static func after_terrain_confirmed() -> Dictionary:
	return {"roll": true, "skipConfirmationSteps": ["surprise", "battle-dice"],
		"next": "result", "message": ""}


## 最终骰面展示行：奇袭骰、列移位、战斗骰、列位与行位、攻守战力与战果码。
static func report_lines(pending: Dictionary) -> Array:
	var lines: Array = []
	if pending.is_empty() or not pending.has("attacker") or not pending.has("defender"):
		return lines
	var surprise: Variant = pending.get("surpriseDice", [])
	if surprise is Array and (surprise as Array).size() >= 2:
		lines.append({"key": "surpriseDice",
			"text": "奇袭骰 %d + %d = %d" % [int(surprise[0]), int(surprise[1]),
				int(surprise[0]) + int(surprise[1])]})
	else:
		lines.append({"key": "surpriseDice", "text": "奇袭骰 —"})
	var shift := int(pending.get("shift", 0))
	lines.append({"key": "shift", "text": "列移位 %+d" % shift})
	var initial := str(pending.get("initialColumn", ""))
	var column := str(pending.get("column", initial))
	lines.append({"key": "column", "text": "列 %s → %s" % [initial, column] if initial != "" and column != ""
		else "列 %s" % (column if column != "" else "—")})
	lines.append({"key": "row", "text": "行 %s" % str(pending.get("row", "—"))})
	var dice: Variant = pending.get("combatDice", [])
	lines.append({"key": "combatDice", "text": "战斗骰 %s（%d）" % [_faces_text(dice), dice_total(dice)]})
	lines.append({"key": "odds", "text": "攻 / 守 %s / %s" % [_number(pending.get("attack", 0)),
		_number(pending.get("defense", 0))]})
	lines.append({"key": "code", "text": "战果 %s" % str(pending.get("code", ""))})
	return lines


static func _faces_text(raw: Variant) -> String:
	if raw is Array:
		var parts: Array = []
		for face: Variant in raw:
			parts.append(str(int(face)))
		return "+".join(parts) if not parts.is_empty() else "—"
	return str(int(raw)) if raw is int or raw is float else "—"


static func dice_total(raw: Variant) -> int:
	if raw is Array:
		var total := 0
		for face: Variant in raw:
			if face is int or face is float:
				total += int(face)
		return total
	if raw is int or raw is float:
		return int(raw)
	return 0


static func _number(raw: Variant) -> String:
	var value := float(raw) if raw is int or raw is float else 0.0
	return str(int(value)) if is_equal_approx(value, roundf(value)) else str(value)


## 首个未完成决定：
## - 强制损失且无可选损失 → 无需确认，自动按 0 可选损失结算；
## - 无损/仅有强制项 → 自动结算；
## - 存在可选损失或撤退/推进选择 → 停下等玩家决定。
static func first_decision(pending: Dictionary, available_steps: Dictionary = {}) -> Dictionary:
	if pending.is_empty():
		return {"stage": "idle", "stop": false, "kind": "", "autoSettle": false}
	if str(pending.get("kind", "")) == "retreat":
		return {"stage": "retreat", "stop": true, "kind": "retreat", "autoSettle": false,
			"step": "options", "ownStep": 7}
	if pending.has("advance"):
		return {"stage": "advance", "stop": true, "kind": "advance", "autoSettle": false,
			"step": "advance", "ownStep": 8}
	if not pending.has("attacker") or not pending.has("defender"):
		return {"stage": "idle", "stop": false, "kind": "", "autoSettle": false}
	var attacker: Dictionary = pending.get("attacker", {}) if pending.get("attacker", {}) is Dictionary else {}
	var defender: Dictionary = pending.get("defender", {}) if pending.get("defender", {}) is Dictionary else {}
	var mandatory := int(attacker.get("loss", 0)) + int(defender.get("loss", 0))
	var optional_attacker := _option_max(attacker, available_steps.get("attacker", -1))
	var optional_defender := _option_max(defender, available_steps.get("defender", -1))
	var optional := optional_attacker + optional_defender
	if mandatory > 0:
		if optional <= 0:
			return {"stage": "losses", "stop": false, "kind": "forced-losses", "autoSettle": true,
				"step": "losses", "ownStep": 6, "attackingLosses": 0, "defendingLosses": 0}
		return {"stage": "options", "stop": true, "kind": "losses", "autoSettle": false,
			"step": "losses", "ownStep": 6, "optionalAttacker": optional_attacker,
			"optionalDefender": optional_defender, "forcedAttacker": int(attacker.get("loss", 0)),
			"forcedDefender": int(defender.get("loss", 0))}
	if optional > 0:
		return {"stage": "options", "stop": true, "kind": "options", "autoSettle": false,
			"step": "options", "ownStep": 7, "optionalAttacker": optional_attacker,
			"optionalDefender": optional_defender, "forcedAttacker": 0, "forcedDefender": 0}
	return {"stage": "options", "stop": false, "kind": "no-loss", "autoSettle": true,
		"step": "options", "ownStep": 7, "attackingLosses": 0, "defendingLosses": 0}


static func _option_max(result: Dictionary, available_steps: Variant) -> int:
	var option := maxi(0, int(result.get("option", 0)))
	if (available_steps is int or available_steps is float) and float(available_steps) >= 0.0:
		var available := int(available_steps)
		return maxi(0, mini(option, available - int(result.get("loss", 0))))
	return option


## 自动结算命令（仅用于不必玩家决定的强制/无损情况）；选项步用玩家选择值。
static func settle_command(attacking_losses: int, defending_losses: int) -> Dictionary:
	return {"type": "combat-settle", "attackingLosses": attacking_losses,
		"defendingLosses": defending_losses}


## 提交结算后进入哪一窗口：撤退优先，其次推进，最后结束。
static func next_window(pending: Dictionary) -> String:
	if str(pending.get("kind", "")) == "retreat":
		return "retreat"
	if pending.has("advance"):
		return "advance"
	return "closed"


## 重绘/回看/重复点击不重复扣款或掷骰：同一报告签名只允许自动/提交动作一次。
static func action_guard(signature: String, last_signature: String, action: String) -> Dictionary:
	if signature != "" and signature == last_signature and action in ["auto-settle", "roll"]:
		return {"allow": false, "reason": "duplicate"}
	return {"allow": true, "signature": signature, "reason": ""}


## 报告签名：不含易变的界面步号，只取战斗身份与骰面/战果，供防重复提交。
static func report_signature(pending: Dictionary) -> String:
	if pending.is_empty():
		return ""
	if str(pending.get("kind", "")) == "retreat":
		return "retreat:%s:%s" % [str(pending.get("hex", "")), str(pending.get("unitId", ""))]
	if pending.has("advance"):
		return "advance:%s:%s" % [str(pending.get("hex", "")),
			",".join((pending.get("advance", []) as Array).map(func(id: Variant) -> String: return str(id)))]
	return "%s:%s:%s:%s" % [str(pending.get("hex", "")), str(pending.get("code", "")),
		_faces_text(pending.get("surpriseDice", [])), _faces_text(pending.get("combatDice", []))]


## 九步步骤条：自动跳过奇袭/掷骰两个确认步，只显示“已自动处理”的当前落点。
static func steps_view(own_step: int, pending: Dictionary, stop: bool) -> Dictionary:
	var labels := CombatSteps.nine_labels()
	if pending.has("attacker") and not pending.has("advance") and stop:
		labels[4] = "奇袭✓"
		labels[5] = "掷骰✓"
	return {"labels": labels, "index": clampi(own_step, 0, labels.size() - 1),
		"autoConfirmed": [4, 5]}


## 没有作品专属选项的共享模型：强制/可选/无损三种局面都给出稳定结论。
static func classify_scenario(scenario: String, available_steps: Dictionary = {}) -> Dictionary:
	match scenario:
		"forced":
			return first_decision({"attacker": {"loss": 1, "option": 0}, "defender": {"loss": 0, "option": 0}},
				available_steps)
		"optional":
			return first_decision({"attacker": {"loss": 0, "option": 1}, "defender": {"loss": 0, "option": 0}},
				available_steps)
		"no-loss":
			return first_decision({"attacker": {"loss": 0, "option": 0}, "defender": {"loss": 0, "option": 0}},
				available_steps)
	return {"stage": "unknown", "stop": false, "kind": "", "autoSettle": false}
