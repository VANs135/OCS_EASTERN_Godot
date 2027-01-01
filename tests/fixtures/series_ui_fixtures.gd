extends RefCounted

## 通规集 UI 共享层无作品夹具：两套不同阵营名、贴图与可用动作的数据。
## 只供共享层独立用例复用，不含任何作品名、剧本数据或会话引用。


static func _texture(color: Color) -> ImageTexture:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


static func datasets() -> Array:
	return [
		{
			"id": "north",
			"title": "北境演习",
			"sides": [
				{"id": "north", "label": "北军", "color": Color("#88aadd")},
				{"id": "south", "label": "南军", "color": Color("#ddaa88")},
			],
			"actions": ["move", "combat"],
			"units": [
				{"id": "n-1", "name": "北军第一营", "side": "north", "definitionId": "n-def",
					"texture": _texture(Color("#3366aa"))},
				{"id": "n-2", "name": "北军第二营", "side": "north", "definitionId": "n-def",
					"texture": _texture(Color("#3366aa"))},
			],
			"definitions": {"n-def": {"id": "n-def", "name": "北军步兵"}},
		},
		{
			"id": "south",
			"title": "南境演习",
			"sides": [
				{"id": "south", "label": "南国", "color": Color("#cc8866")},
				{"id": "north", "label": "北国", "color": Color("#6688cc")},
			],
			"actions": ["move", "combat", "barrage"],
			"units": [
				{"id": "s-1", "name": "南国装甲队", "side": "south", "definitionId": "s-def",
					"texture": _texture(Color("#aa5533"))},
			],
			"definitions": {"s-def": {"id": "s-def", "name": "南国装甲"}},
		},
	]
