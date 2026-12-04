extends RefCounted

## OCS v4.3 §2.3：双方各掷 2D6，高者选择先后。骰序和掷骰回执由调用方保存。
const PhaseOrder := preload("res://scripts/rules/series/phase_order.gd")
const DICE_PER_SIDE := 2


## 空串表示平局，应进入重掷。
static func roll_winner(axis: int, soviet: int) -> String:
	if axis == soviet:
		return ""
	return "axis" if axis > soviet else "soviet"


static func first_player(winner: String, choice: String) -> String:
	var opponent := PhaseOrder.other_side(winner)
	if opponent.is_empty():
		return ""
	match choice:
		"first": return winner
		"second": return opponent
	return ""
