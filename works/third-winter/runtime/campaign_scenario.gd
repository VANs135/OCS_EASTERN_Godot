extends RefCounted

## 01–07 通用战役剧本入口：只从数据包解析初设事实，不写剧本专属字面量。
## 剧本差异留在 registry.json / scenario.json / 数据包（view.scenario、view.firstTurn），不在这里分叉。
##
## 席位、日期、总回合一律由 `dnieper_campaign.create_record` 从数据包取；本函数只做转发，
## 缺数据时由下游报 `campaign_setup_missing`，不再给"代码里的默认剧本号/默认席位"兜底。

const DnieperCampaign := preload("res://works/third-winter/rules/dnieper_campaign.gd")


static func create_record(facts: Dictionary, seed: float, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.create_record(facts.duplicate(true), seed, data)


static func submit(record: Dictionary, seat: String, command: Dictionary, data: Dictionary = {}) -> Dictionary:
	return DnieperCampaign.submit(record, seat, command, data)
