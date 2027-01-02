# Issue #11 完成说明（SMO-08 增援同窗切屏与慢动员/重建接入）

- 基线：`4a785cb`（main，含 #10），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `ReinforcementPanel.vue`、`SlowMobilizationStep.vue`、
  `reinforcement-roll-one-window.test.ts`、`slow-mobilization-flow.test.ts`。

## 实现

- 共享层新增 `scripts/view/series_ui/series_reinforcement_ui.gd`（不引用作品/会话、不写权威状态）：
  - 分屏：`build_steps/screen_create/screen_refresh/screen_current/screen_next/screen_back/screen_goto`。
    过滤 `visible=false`/`empty=true` 的步骤，不留空步骤；换屏回执恒 `endedPhase=false`，未满足条件可阻断。
    当前步骤被隐藏（如配额步骤已无待办）时同序收敛到下一可见屏。
  - 增援清单与落点：`arrival_create/arrival_sync/arrival_stats/arrival_view/arrival_select/
    arrival_open_library/arrival_set_filter/arrival_library_rows/arrival_pick_record/arrival_click_hex/
    arrival_place_box/arrival_finish`。覆盖强制移除先行、选库型号、地图落点拒绝、剩余/已放统计、
    可继续判定与反馈；完成第一屏只返回可换屏，不结束阶段。
  - 掷骰与落位同窗：`roll_create/roll_sync/roll_stats/roll_finish/roll_rows/roll_event_rows`。
    补给/补员结果与附加事件结果同屏；未掷骰、待落项未清或有阻塞项时拒绝换屏。
  - 分组配额：`groups_create/groups_sync/groups_toggle/groups_stats/groups_view/
    groups_submit_command`。逐组限额、同一提交命令携带所有组、未选齐整批拒绝、同步保留有效选择。
  - 重建流程：`rebuild_create/rebuild_sync/rebuild_select/rebuild_set_type/rebuild_set_mode/
    rebuild_set_quote/rebuild_can_place/rebuild_click_hex/rebuild_place_box/rebuild_cancel/
    rebuild_after_commit/rebuild_view`。选择对象、报价、合法落点；取消清选择且 `charged=false`、无命令。
- 斯摩棱斯克运行时：
  - `match.gd` 新增 `mobilization_submit(groups)`：多集团军一次提交，先全量校验（缺组/超配额/跨组/
    错误方/重复）再原子落盘；`unlock_mobilization_batch` 等既有接口保留。
  - `rebuild.gd::plan` 增加 `quote_only` 与 `costText`，`match.gd` 新增 `rebuild_quote`（只读报价，不落位不扣费）。
  - `variable_reinforcement.gd` 修正随机事件文档键（`axisArrivals`）；随机事件表正确载入并进入同窗结果。
  - `match_session.gd` 新增 `mobilization-submit` 命令。
- 斯摩棱斯克界面 `works/smolensk/view/table.gd`：
  - 去掉常列的五个切换页签，改为共享分屏驱动的增援窗口：到达投放 → 掷骰与落位（补员/随机事件/特殊补员同窗）
    → 慢动员（仅苏方、有锁定师与当日配额且有待办时出现）→ 重建。
  - 第一屏“完成到达 · 下一屏”只切屏不结束阶段；每屏提供上一屏/下一屏，状态栏显示当前环节。
  - 到达屏接入共享清单/统计/选库/落点/拒绝反馈；掷骰屏合并原可变增援、随机事件与特殊补员；
    “掷骰检定”一把完成 1.6b 与本日特殊补员检定，待放 SP/返场原地处理；“下一屏”经共享判定。
  - 慢动员屏按 30/28/24 集团军同窗分栏，点算子选/取消、限额提示，窗底“提交全部”一次提交全部集团军；
    提交后当日无待办自动进入重建；返回上一屏再回来不重置已选配额。
  - 重建屏接入共享模型：候选对象、表行/模式、报价费用/不足提示、合法落点、图外机场；
    新增“取消重建”清选择不扣费；成功后清选择并结算。

## 验收对照

- 当日援军/附加事件同窗、第一屏完成换屏不结束阶段、落点/剩余/拒绝/可继续同步：
  `series_ui_flow_cases.gd::_reinforcement_flow`；真实接入 `smolensk_ui_flow_cases.gd::_reinforcement_arrival_flow/
  _reinforcement_roll_same_window`。
- 苏方 7/8 无慢动员、适用回合在重建前、轴方不显示；多集团军一次提交、返回不重置配额或重掷：
  `smolensk_ui_flow_cases.gd::_reinforcement_screens/_reinforcement_roll_same_window/_reinforcement_slow_flow`
  与共享 `_reinforcement_flow`（无慢动员模型 `screen_step_ids == [arrival, roll, rebuild]`）。
- 没有慢动员的模型不留空步骤；重建选对象、付款落位、取消不扣费：
  共享 `_reinforcement_flow` 与真实接入 `_reinforcement_rebuild_flow`、既有 `smolensk_rebuild_cases.gd`。

## 验证

- `series_ui_flow_cases.gd + smolensk_ui_flow_cases.gd + series_ui_cases.gd`：`972/972`
- 共享 UI/接入/重建/运行时合并批次：`1407/1407`
- 斯摩棱斯克数据/规则/流程/机场/供油/框选/堆叠/模式/会话批次：`692/692`
- 共享增援规则用例：`27/27`；共享 UI 禁用词扫描 0 违规（共享层不含作品专有词）
- `works/smolensk/view/table.tscn` 无头启动退出码 0；增援四屏真实渲染冒烟无报错。
- 说明：全量 21441 条未整跑；同局面对照截图/短录屏未产出。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #11`。
