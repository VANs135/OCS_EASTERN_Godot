extends RefCounted

## 通规 §9.10、§9.10d、§9.13b — 战斗结果义务与进击资格的纯判定，以及 CRT 结果码解析。
## 不持有盘面、不持有作品表；邻接与阈值由调用方注入。

const Result := preload("res://scripts/core/result.gd")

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
