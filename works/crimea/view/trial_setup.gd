extends RefCounted

## 克里米亚作品层（L3）试跑初设插件：初设飞机上基地与初设补给放置。
## 通规试跑壳只负责按作品动态挂载并回传结构化命令；本插件不复制壳尺寸或主题令牌。


static func fill(host: Variant, state: Dictionary, side: String) -> void:
	var pending: Array = (state.get("pendingPlacements", {}) as Dictionary).values().filter(
		func(piece: Variant) -> bool: return piece is Dictionary and str(piece.get("side", "")) == side)
	if not pending.is_empty():
		var airbases: Dictionary = state.get("openingAirbases", {})
		var bases: Array = airbases.keys().filter(
			func(hex: Variant) -> bool: return airbases[hex].get("side", "") == side)
		var row: HBoxContainer = host.add_row("待部署飞机  %d 架" % pending.size())
		var plane: OptionButton = host.add_options(row, pending.map(
			func(piece: Dictionary) -> String: return str(piece.get("ref", ""))))
		var base: OptionButton = host.add_options(row, bases)
		host.add_button(row, "部署至空军基地", func() -> void:
			_send_aircraft(host, pending, plane, base))
	var opening_supply: Dictionary = state.get("openingSupply", {})
	var remaining := int(opening_supply.get(side, 0))
	if remaining <= 0:
		return
	var supply_row: HBoxContainer = host.add_row("待布设补给  %d SP" % remaining)
	var site := LineEdit.new()
	site.placeholder_text = "Map F 格号"
	site.custom_minimum_size.x = 120
	supply_row.add_child(site)
	var amount := SpinBox.new()
	amount.min_value = 1
	amount.max_value = remaining
	amount.value = remaining
	amount.suffix = " SP"
	supply_row.add_child(amount)
	host.add_button(supply_row, "放置补给", func() -> void:
		_send_supply(host, site, amount))


static func _send_aircraft(host: Variant, pending: Array, plane: OptionButton, base: OptionButton) -> void:
	if plane.selected < 0 or base.selected < 0:
		return
	host.send_action({"type": "base-opening-aircraft", "unitId": pending[plane.selected].id,
		"hex": base.get_item_text(base.selected)})


static func _send_supply(host: Variant, site: LineEdit, amount: SpinBox) -> void:
	host.send_action({"type": "place-opening-supply", "hex": site.text, "sp": int(amount.value)})