extends RefCounted

## 剧本 07「胡贝口袋」初设：8 回合、苏军先手、轴心先设置，首回合 Freeze + Limited Flight。
## 盘面由剧本书固定；地图外空军基地、方面军边界与终局 VP 计分不代玩家选择，缺口由导出器写进 campaign.gaps。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.create_record(facts.duplicate(true), seed, data)
