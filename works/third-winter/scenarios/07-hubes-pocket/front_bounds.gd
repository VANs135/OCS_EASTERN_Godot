extends RefCounted

## 07 p.49 的方面军编成边界声明转发。
## 判定在 L2 `campaign_formation_bounds.gd`；本文件只保留剧本包的入口形状，
## 具体启用参数与编成数量由数据包 `view.scenario.formationBounds` 提供。

const Rules := preload("res://works/third-winter/rules/campaign_formation_bounds.gd")


static func formation_fronts(state: Dictionary, data: Dictionary) -> Dictionary:
	return Rules.formation_fronts(state, data)


static func ownership(state: Dictionary, data: Dictionary) -> Dictionary:
	return Rules.ownership(state, data)


static func boundary_required(state: Dictionary, data: Dictionary) -> String:
	return Rules.boundary_required(state, data)


static func boundary_error(state: Dictionary, data: Dictionary) -> String:
	return Rules.boundary_error(state, data)


static func validate(state: Dictionary, data: Dictionary) -> Dictionary:
	return Rules.validate(state, data)


static func movement_error(state: Dictionary, data: Dictionary, unit: Dictionary, to: String) -> String:
	return Rules.movement_error(state, data, unit, to)
