extends RefCounted

## 条款：§13.8a 工程能力资格、§13.8b 架桥、§13.8c 火车卸货格、§13.8d 建造
## OCS v4.3 §13.8a–§13.8d — 工程能力资格、架桥、火车卸货格、建造半径。
## 工程能力归属、架桥单位、Volga 级、渡口与跨河取费留在作品/专规层。

const PhaseNames := preload("res://scripts/rules/series/phase_names.gd")


## 13.8b — 只有 minor/major 普通河流且没有印刷通道时，才需要由架桥/浮桥跨越。
## 已有道路/铁路通道、无河流格边与 Volga 级格边都不走普通架桥。
static func admits_bridge(barrier: String, routes: Array) -> bool:
	return (barrier == "minor" or barrier == "major") and routes.is_empty()
## 13.8a — 指挥部或工程兵须处于战斗模式，或 DG 且朝战斗面，才算具备工程能力。
static func engineering_ok(mode_is_combat: bool, dg_facing_combat: bool) -> bool:
	return mode_is_combat or dg_facing_combat


## 13.8c — 只有指挥部能把所在铁路格变成火车卸货格（工程兵不具此能力）。
static func can_create_train_unload(is_hq: bool) -> bool:
	return is_hq


## 13.8c — 模式切换后不再具备工程能力时，该格卸货状态消失。
static func train_unload_survives_switch(has_engineering: bool) -> bool:
	return has_engineering


## 13.8d — 建造半径 2 格，按步行 MP 计地形（地形会缩短可达范围）。
static func build_radius() -> int:
	return 2


## 13.8d — 建造只在移动阶段，且执行建造的单位在该阶段不能移动。
static func build_task_ok(phase: String, has_engineering: bool, moved_this_phase: bool) -> bool:
	return phase == PhaseNames.MOVEMENT and has_engineering and not moved_this_phase


## 13.8d — 半径按步行 MP 计；距离超过半径则不可达。
static func build_range_ok(walk_mp_distance: float) -> bool:
	return walk_mp_distance >= 0.0 and walk_mp_distance <= float(build_radius())


## 13.8d — 建造无视敌方 ZOC（但地形仍算）。
static func build_ignores_enemy_zoc() -> bool:
	return true
