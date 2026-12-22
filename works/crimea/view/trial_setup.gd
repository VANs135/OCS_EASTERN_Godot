extends RefCounted

## 克里米亚作品层（L3）试跑初设插件：复用正式对局的作品层初设实现，只保留开发试跑入口。
## 通规试跑壳只负责按作品动态挂载并回传结构化命令；本插件不复制壳尺寸或主题令牌。

const MatchUi := preload("res://works/crimea/view/match_ui.gd")


static func fill(host: Variant, state: Dictionary, side: String) -> void:
	MatchUi.fill_setup(host, state, side)