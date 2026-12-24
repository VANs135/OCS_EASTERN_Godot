extends RefCounted

## OCS v4.3 §2.3：每个玩家回合开始前双方各掷 2D6，高者选择先后；平局重掷。
## 剧本可指定某回合固定先手或单方回合作战（如首回合只有一方行动），策略由作品以
## 纯参数带入，本层不写作品名、剧本号与专规词。

const Phase := preload("res://scripts/rules/series/phase_order.gd")
const Initiative := preload("res://scripts/rules/series/initiative.gd")
const Rng := preload("res://scripts/core/rng.gd")
const Result := preload("res://scripts/core/result.gd")
const MAX_TIE_REROLLS := 8


## 策略字段：
##   autoFirst: {"<turn>": "<side>"} 该回合不掷骰，直接由该方选择先后
##   singlePlayerTurns: [<turn>...] 该回合只有先手方行动（回合在其清理阶段后结束）
static func policy_of(runtime: Dictionary) -> Dictionary:
	var raw: Variant = runtime.get("initiative", {})
	return raw if raw is Dictionary else {}


static func is_single_player_turn(policy: Dictionary, turn: int) -> bool:
	var rows: Variant = policy.get("singlePlayerTurns", [])
	if not rows is Array:
		return false
	return (rows as Array).has(turn)


## 固定先手方；空串表示本回合按 §2.3 掷骰。
static func _fixed_first(policy: Dictionary, turn: int) -> String:
	var rows: Variant = policy.get("autoFirst", {})
	if not rows is Dictionary:
		return ""
	var side := str((rows as Dictionary).get(str(turn), ""))
	return side if Phase.other_side(side) != "" else ""


## 掷先手骰并打开先手选择窗口：`state.kind = "opening-first"`，由胜方选择先后。
## 调用方负责在此之后不再改写 cursor（选择动作会重新装配回合起点）。
static func open(state: Dictionary, turn: int, policy: Dictionary) -> Dictionary:
	var forced := _fixed_first(policy, turn)
	if forced != "":
		state["initiative"] = {"turn": turn, "auto": forced, "winner": forced}
		state["kind"] = "opening-first"
		state["firstChooser"] = forced
		return Result.success(null)
	var rng: Dictionary = state.get("rng", {})
	var receipts: Array = []
	for attempt in MAX_TIE_REROLLS:
		var scores := {}
		for side: String in ["axis", "soviet"]:
			var roll := Rng.roll_dice(rng, Initiative.DICE_PER_SIDE)
			if not roll.ok:
				return roll
			scores[side] = int(roll.value.value.total)
			rng = roll.value.rng
		var winner := Initiative.roll_winner(int(scores.axis), int(scores.soviet))
		receipts.append({"axis": int(scores.axis), "soviet": int(scores.soviet), "winner": winner})
		if winner != "":
			state["rng"] = rng
			state["initiative"] = {"turn": turn, "rolls": receipts, "winner": winner}
			state["kind"] = "opening-first"
			state["firstChooser"] = winner
			return Result.success(null)
	state["rng"] = rng
	return Result.failure("initiative:tie", "先手掷骰连续平局，请重试")
