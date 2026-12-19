extends Node

## Session-level selection carried from the menu into the board scene.

var mode_id := "solo"
var scenario_id := "08-korsun-pocket"
var mode_label := "单机 SOLO"
var scenario_label := "08 · 科尔孙口袋：瓶中之蝎"
var work_id := "third-winter"
## 开始前设置（菜单写入；盘面按需读取，不改规则状态）。
var ui_scale := 100
var show_hex_numbers := true
## 显式开局请求（scripts/session/opening_request.gd）；盘面与桥优先读它，旧字段保留兼容。
var opening: Dictionary = {}
