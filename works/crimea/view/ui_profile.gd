extends RefCounted

## 克里米亚作品层（L3）：声明接入东线共用专规集（L2）的模块。只放作品启停，不放视图控件。


static func build() -> Dictionary:
	return {
		"workId": "crimea",
		"version": 1,
		"modules": {
			"front_posture": {"enabled": false},
			"fortification": {"enabled": true},
			"replacement": {"enabled": true},
			"rail": {"enabled": true},
			"logistics": {"enabled": true},
			"offmap_air": {"enabled": true},
			"weather_victory": {"enabled": true},
			"crossing": {"enabled": true},
			"reserve_box": {"enabled": true},
			"airdrop": {"enabled": false},
			"conditional_arrivals": {"enabled": true},
		},
	}
