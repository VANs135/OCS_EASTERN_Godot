# Issue #8 完成说明（SMO-05 战后推进预选）

- 基线：`54b07f3`（main，含 #4–#7），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `combat-advance-choices` 行为。

## 实现

- 新增共享 `scripts/view/series_ui/series_advance_ui.gd`：
  - 预选态（可推进名单、选中集合、防御格、强制标志、关闭态）与稳定局面键。
  - 点防御格 `select_all`；取消一枚后再点恢复全选。
  - 点图 `click_hex` 按格内可推进者增减；不可推进单位不入预选并返回拒绝原因；守方尚在时拒绝高亮/不改选择。
  - 逐枚 `toggle_unit`、确认 `confirm_command`（只提交选中者）、不推进 `decline_command`（强制时拒绝）、`ring_ids` 选中环、`summary/panel_rows` 面板投影。
  - 预选只改本地态，不写权威状态、不消耗修订与骰序；关闭后点图/确认/放弃均返回已关闭。
- 斯摩棱斯克 `works/smolensk/view/table.gd` 接入：
  - 移除“有选择时点防御格直接提交”；地图点击改走 `AdvanceUI.click_hex`，面板逐枚改选走 `AdvanceUI.toggle_unit`，确认/不推进走共享命令。
  - 选中环 `_map.selected_ids` 与面板勾选共用 `AdvanceUI.ring_ids`；守方尚在时不显示防御格错误高亮。
  - 确认/放弃成功后清理预选与旧战斗选择；重复点击不重开旧战斗；`_render`/`_confirm_advance` 防重复提交。
- 通规运行时 `scripts/rules/series/actions/combat_actions.gd`：
  - 战后推进待办写入 `advanceRequired = Retreat.advance_required(overrun)`。
  - `advance_after_combat` 在 `advanceRequired` 时拒绝空名单（强制推进）。

## 验证

- 共享用例 `tests/cases/series_ui_flow_cases.gd::_advance_flow`：防御格全选/取消后恢复全选、点图逐枚增减、不可推进拒绝、守方尚在不亮、选中环一致、确认只带选中者、空确认拒绝、可选不推进、强制不可放弃、结束后不重开。
- 真实接入 `tests/cases/smolensk_ui_flow_cases.gd::_advance_flow`：
  - 预选不改变位置、修订、骰序与待办。
  - 面板/地图切换、不可推进拒绝、强制面板不推进被运行时拒绝。
  - 确认只推进选中者一次、只增加一次修订，旧单位留在原地；结束后点图不重开旧战斗。
  - 可选局面不推进清掉待办且不移动单位。
- 相关回归命令与结果见本次提交说明；共享 UI 禁用词/层界检查保持 0 违规。
