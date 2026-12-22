extends RefCounted

## 第三冬作品层窗口插件：右键/长按行动菜单，使用通规集 SeriesActionUI 构建。

const SeriesActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")


static func rebuild(host) -> void:
	if host._ttw_menu_panel != null and is_instance_valid(host._ttw_menu_panel):
		host._ttw_menu_panel.queue_free()
	host._ttw_menu_panel = null
	host._menu_rows.clear()
	if not host._menu_open:
		return
	var menu: Array = host.view.get("menu", []) if host.view.get("menu") is Array else []
	if menu.is_empty():
		return
	var items: Array = []
	var last_group := ""
	for raw: Variant in menu:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var group := str(row.get("group", ""))
		if group != "" and group != last_group:
			items.append({"label": "— %s —" % group, "action": "", "disabled": true})
			last_group = group
		elif group == "":
			last_group = ""
		var actions: Array = row.get("actions", []) if row.get("actions") is Array else []
		if actions.is_empty() and str(row.get("key", "")) == "":
			items.append({"label": str(row.get("label", "")), "action": "", "disabled": true})
			continue
		var index: int = host._menu_rows.size()
		host._menu_rows.append(row)
		items.append({"label": str(row.get("label", "")), "action": str(index), "disabled": false})
	host._menu_waiting = false
	var local_anchor: Vector2 = host._menu_anchor - host.workspace.get_global_position()
	host._ttw_menu_panel = SeriesActionUI.context_menu(items, local_anchor, host.workspace.size, 250)
	host._ttw_menu_panel.connect("picked", host._on_popup_picked)
	host.workspace.add_child(host._ttw_menu_panel)
	host._ttw_menu_panel.position.x = clampf(host._ttw_menu_panel.position.x, 4.0,
		maxf(host.workspace.size.x - 254.0, 4.0))
	host._ttw_menu_panel.position.y = clampf(host._ttw_menu_panel.position.y, 4.0,
		maxf(host.workspace.size.y - 40.0, 4.0))
	host._ttw_menu_panel.visible = true