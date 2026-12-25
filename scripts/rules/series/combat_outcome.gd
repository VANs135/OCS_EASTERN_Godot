extends RefCounted

## 条款：§9.7–§9.9（掷骰取列与 CRT 结算）、§9.10、§9.10d、§9.13b（结果义务与进击资格）、§16.0d（环形工事战斗修正）。
## 不持有盘面、不持有作品表；邻接与阈值由调用方注入。

const Result := preload("res://scripts/core/result.gd")
const Crt := preload("res://scripts/rules/series/crt.gd")

const RESULT_CODE_PATTERN := "^A(?:L([1-9]))?(?:o([1-9]))?(?:\\s*e([1-5]))?(?:\\s+D(?:L([1-9]))?(?:o([1-9]))?(DG)?)?$"


## §9.10/§9.11b — 强制损失截断到剩余步数；选项损失不得超过 min(选项, 剩余−强制)，
## 未吃满的选项损失按点数折算为撤退格数。
static func obligations(result: Dictionary, available: int, choice: Dictionary) -> Dictionary:
	var mandatory: int = mini(available, int(result.get("loss", 0)))
	var options: int = 0 if choice.get("ignoreOption", false) == true else int(result.get("option", 0))
	var option_losses: int = int(choice.get("optionLosses", 0))
	if option_losses < 0 or option_losses > mini(options, available - mandatory):
		return Result.failure("combat_option_losses", "战斗选项损失分配无效")
	var losses: int = mandatory + option_losses
	var unmet: int = options - option_losses
	var retreat_distance: int = unmet if available > losses else 0
	return Result.success({"mandatoryLosses": mandatory, "availableOptions": options,
		"optionLosses": option_losses, "totalLosses": losses, "unmetOptions": unmet,
		"retreatDistance": retreat_distance})


## §9.10d/§9.13b — 进击标记资格：CRT 给 e#、非突袭、战斗阶段、选项全吃损失、
## 至多两相邻原点、逐单位 AR ≥ 阈值且非 DG。adjacent(a, b) 判定两原点是否相邻。
static func exploit_eligibility(input: Dictionary, adjacent: Callable = Callable()) -> Array:
	var threshold: Variant = input.get("threshold")
	if threshold == null or input.get("overrun", false) == true \
			or input.get("combatPhase", false) != true or int(input.get("unmetOptions", 0)) != 0:
		return []
	var origins: Array = input.get("origins", [])
	if origins.is_empty() or origins.size() > 2:
		return []
	if origins.size() == 2:
		if not adjacent.is_valid() or not adjacent.call(str(origins[0]), str(origins[1])):
			return []
	var granted: Array = []
	for unit: Dictionary in input.get("attackers", []):
		if unit.get("disorganized", false) != true and int(unit.get("rating", 0)) >= int(threshold):
			granted.append(str(unit.get("id", "")))
	return granted


## 解析 OCS 战斗结果码（例 `AL2o1 e3 DL1o1DG`）；无效码返回 failure。
static func parse_result_code(code: String) -> Dictionary:
	var regex := RegEx.create_from_string(RESULT_CODE_PATTERN)
	var found: Variant = regex.search(code)
	if found == null:
		return Result.failure("combat_result_code", "无效 OCS 战斗结果：%s" % code)
	var captured := false
	for group_index in range(1, 7):
		if found.get_string(group_index) != "":
			captured = true
	if not captured:
		return Result.failure("combat_result_code", "无效 OCS 战斗结果：%s" % code)
	var attacker_loss := int(found.get_string(1)) if found.get_string(1) != "" else 0
	var attacker_option := int(found.get_string(2)) if found.get_string(2) != "" else 0
	var exploit: Variant = int(found.get_string(3)) if found.get_string(3) != "" else null
	var defender_loss := int(found.get_string(4)) if found.get_string(4) != "" else 0
	var defender_option := int(found.get_string(5)) if found.get_string(5) != "" else 0
	var disorganize: bool = found.get_string(6) != ""
	return Result.success({"attacker": {"loss": attacker_loss, "option": attacker_option},
		"defender": {"loss": defender_loss, "option": defender_option},
		"exploit": exploit, "disorganize": disorganize})

## §9.8 — 奇袭阈值判定：正规战 ≥10 加移、≤5 减移；突袭阈值为 ≥9 与 ≤6。
## 返回 "high"/"low"/"none"，横移掷骰与"是否横移"由调用方接着做。
static func surprise_band(surprise_total: int, overrun: bool = false) -> String:
	var high := 9 if overrun else 10
	var low := 6 if overrun else 5
	if surprise_total >= high:
		return "high"
	if surprise_total <= low:
		return "low"
	return "none"

## §9.7 — 原始比值：相等取 1；守方为 0 取无穷、攻方为 0 取 0；否则按"大比小、四舍五入"取整后再成倒数。
## 这条口径的意义是不先把双方强度各自取整：2.5:2 应落 1:1 而不是 2:1。
static func odds_value(attack: float, defend: float) -> float:
	if attack == defend:
		return 1.0
	if defend == 0:
		return INF
	if attack == 0:
		return 0.0
	if attack > defend:
		return roundf(attack / defend)
	return 1.0 / roundf(defend / attack)


## §9.7 — 该局落在哪一列：列标由小到大，取最后一个 `a/b ≤ 比值` 的列；表不认这套标时返回 0。
static func column_index(table: Dictionary, terrain: String, attack: float, defend: float) -> int:
	var columns: Variant = table.get("terrainColumns", {}).get(terrain)
	if not columns is Array or columns.is_empty():
		return 0
	var odds := odds_value(attack, defend)
	var index := 0
	for at: int in columns.size():
		var parts := str(columns[at]).split(":")
		if parts.size() != 2:
			continue
		var a := float(parts[0])
		var b := float(parts[1])
		if a == 0 or b == 0:
			continue
		if a / b <= odds:
			index = at
	return index

## §9.7–§9.9 — 掷一局正规战斗：先按原始比值取 odds 列（不得先取整双方强度），
## 再抽 surprise(2d6) → shift(1d6) → combat(2d6)，最后按 CRT 行列取结果码。
## overrun 只改 surprise 阈值（≥9 加移、≤6 减移）；hedgehog 在 surprise 与行值上各减 1。
static func roll_combat(table: Dictionary, terrain: String, attack: float, defend: float,
		modifier: int, hedgehog: int, rolls: RefCounted, overrun: bool = false,
		combat_drm: int = 0) -> Dictionary:
	var columns: Variant = table.get("terrainColumns", {}).get(terrain)
	if not columns is Array or columns.is_empty() or attack < 0 or defend < 0 \
			or not is_finite(attack + defend):
		return Result.failure("combat_odds", "无效战斗兵力比（攻 %s / 守 %s）" % [str(attack), str(defend)])
	var odds: float = odds_value(attack, defend)
	var initial_column := 0
	for index: int in columns.size():
		var label: String = str(columns[index])
		var parts := label.split(":")
		if parts.size() != 2:
			return Result.failure("crt_column", "无效 CRT 列标：%s" % label)
		var a := float(parts[0])
		var b := float(parts[1])
		if a == 0 or b == 0:
			return Result.failure("crt_column", "无效 CRT 列标：%s" % label)
		if a / b <= odds:
			initial_column = index
	var surprise: Array = rolls.two({"kind": "surprise"})
	if rolls.failed():
		return rolls.error
	if surprise.size() != 2:
		return Result.failure("combat_dice", "战斗掷骰须含 2 枚 surprise 骰")
	var surprise_total: int = int(surprise[0]) + int(surprise[1]) + modifier - (1 if hedgehog > 0 else 0)
	var band := surprise_band(surprise_total, overrun)
	var shift: int = 0
	if band == "high":
		shift = rolls.one({"kind": "surprise-shift"})
	elif band == "low":
		shift = -rolls.one({"kind": "surprise-shift"})
	if rolls.failed():
		return rolls.error
	var column: int = clampi(initial_column + shift, 0, columns.size() - 1)
	var combat: Array = rolls.two({"kind": "combat"})
	if rolls.failed():
		return rolls.error
	if combat.size() != 2:
		return Result.failure("combat_dice", "战斗掷骰须含 2 枚 combat 骰")
	var row_match := Crt.match_row_index(table.get("diceRows", []),
		int(combat[0]) + int(combat[1]) + modifier + combat_drm - hedgehog, "crt")
	if not row_match.ok:
		return row_match
	var row: int = int(row_match.value)
	var matrix: Array = table.get("matrix", [])
	if row < 0 or row >= matrix.size():
		return Result.failure("crt_row", "CRT 行越界：%d" % row)
	var matrix_row: Array = matrix[row]
	if column < 0 or column >= matrix_row.size():
		return Result.failure("crt_column", "CRT 列越界：%d" % column)
	var code: String = str(matrix_row[column])
	var parsed := parse_result_code(code)
	if not parsed.ok:
		return parsed
	var value: Dictionary = parsed.value
	var report := {"code": code, "initialColumn": initial_column, "column": column, "row": row,
		"surpriseDice": surprise, "shift": shift, "combatDice": combat,
		"attacker": value.attacker, "defender": value.defender,
		"exploit": value.exploit, "disorganize": value.disorganize}
	if combat_drm != 0:
		report["combatDrm"] = combat_drm
	return Result.success(report)