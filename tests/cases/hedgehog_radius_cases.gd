extends RefCounted

## OCS v4.3 13.8d —— 环工事建造半径 2 格，地形效果"以步行 MP 计算"。
## 半径按 2 点腿式 MP 预算走：森林/崎岖（leg 2）占满半径，沼泽（leg 3）与山地（all）到不了；
## 13.8b 架桥不参与半径丈量（只对"友军单位移动进出工程兵所在格"生效）。

const Hedgehogs := preload("res://works/third-winter/rules/hedgehogs.gd")


static func run(ctx: Dictionary) -> void:
	var expect: Callable = ctx.expect
	var graph := {
		"neighbors": {
			"A01.01": ["A01.02", "A02.01", "A02.03", "A01.04"],
			"A01.02": ["A01.01", "A01.03"],
			"A01.03": ["A01.02"],
			"A02.01": ["A01.01", "A02.02"],
			"A02.02": ["A02.01"],
			"A02.03": ["A01.01"],
			"A01.04": ["A01.01"],
		},
		"terrains": {
			"A01.01": ["Open"], "A01.02": ["Woods"], "A01.03": ["Open"],
			"A02.01": ["Forest"], "A02.02": ["Open"], "A02.03": ["Swamp"],
			"A01.04": ["Mountain"],
		},
		"edges": {
			"A01.01|A01.02": {}, "A01.01|A02.01": {}, "A01.01|A02.03": {},
			"A01.01|A01.04": {}, "A01.02|A01.03": {}, "A02.01|A02.02": {},
		},
	}
	var state := {
		"turn": {"weather": {"ground": "dry"}},
		"opening": {"units": {
			"e1": {"side": "axis", "combat": true, "kind": "land", "mobility": "leg",
				"abilities": ["engineering"], "headquarters": "hq:1", "hex": "A01.01"},
			"f1": {"side": "axis", "combat": true, "kind": "land", "hex": "A01.02"},
		}},
	}
	expect.call(Hedgehogs.can_engineer_at(state, "axis", "e1", "A01.03", graph),
		"两格都走 Woods/Open（leg 1+1）在半径内")
	expect.call(Hedgehogs.can_engineer_at(state, "axis", "e1", "A02.01", graph),
		"Forest leg 2 单格可达")
	expect.call(not Hedgehogs.can_engineer_at(state, "axis", "e1", "A02.02", graph),
		"Forest leg 2 + Open leg 1 超 2 点预算")
	expect.call(not Hedgehogs.can_engineer_at(state, "axis", "e1", "A02.03", graph),
		"Swamp leg 3 超出半径")
	expect.call(not Hedgehogs.can_engineer_at(state, "axis", "e1", "A01.04", graph),
		"Mountain（leg=all）不按 2 点预算可达")