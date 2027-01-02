# Issue #9 完成说明（SMO-06 地图逐枚选撤退落点）

- 基线：`55fc749`（main，含 #4–#8），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `CombatPanel.vue` / `map-view.ts` / `workbench-combat-advance.ts`
  （地图点落点、自动转下一枚、可回选、按方整方确认）。

## 实现

- 规则层 `scripts/rules/series/actions/combat_actions.gd`：
  - `retreat_plan(context)`：当前待撤方整方预演（只读）。按队列取本方可撤单位，枚举 `9.12` 合法撤退路线；
    对每个落点按同一 `_apply_retreat_work` 结算链在状态副本上试走，选出最优路径并输出引擎后果
    `{destroyed, dg, dgGained, stepsLost, zocEntries}`；无合法落点单位标 `noLanding`。
  - `retreat_commit(context, paths)`：按方一次校验整方选择（未选齐 → `retreat-incomplete`，
    路线失效或名单外单位 → `retreat-path`），任一不合法整方不落盘；通过后按队列序逐枚落位，
    无落点单位按 `9.12` 消灭并进阵亡堆，随后由既有 `_next_retreat_work` 转入下一方或后继推进/收束。
  - `_apply_retreat_work` 增加可选 `stats` 统计进入敌方 ZOC 次数；既有单件 `choose_retreat_path` 不变。
- 作品运行时 `works/smolensk/runtime/land_combat.gd`：
  - `retreat_plan(game)`（只读预演）与 `retreat_paths(game, paths)`（按方提交，落盘后销毁建造标记并续接突袭收束）。
- 会话 `scripts/session/match_session.gd`：新增 `combat-retreat-paths` 命令（含 `COMMANDS` 与行动中允许清单）。
- 共享交互 `scripts/view/series_ui/series_retreat_ui.gd`：
  - 只读规则层预演，本地维护当前单位、暂选结果、最近预览与失效标记；不写权威状态、不消耗修订/骰序。
  - `click_hex`：点当前单位候选落点即暂选并自动转下一枚未选单位；点别枚候选给出拒绝反馈；
    空点不抢普通地图点击；落点/路径/后果同步进预览。
  - `set_current` 回选已选单位改点；`refresh` 用新预演刷新候选，失效暂选移出并聚焦重选；
    `confirm_command` 产出 `{type: "combat-retreat-paths", paths: {...}}`，未选齐/失效/已关闭/空名单分别返回拒绝码；
    `marks` 只给当前单位候选三色分类，`focus_ids` 只给当前单位。
  - `outcome_text` 把引擎后果转成「绕开 ZOC / 进 ZOC·DG / 堆叠再损 1 点 / 被消灭」；
    `rows_view` 输出逐枚行、落点、后果与无合法落点/必死提示。
- 地图 `works/smolensk/view/map_canvas.gd`：新增 `retreat_marks`，按绿（安全）/橙（DG 或再损）/暗红（必死）着色描边。
- 斯摩棱斯克 `works/smolensk/view/table.gd`：
  - 移除旧「路线按钮列表」撤退窗；`_retreat_drawer` 改逐枚单位行 + 当前枚算子 + 后果提示 + 确认按钮。
  - 地图点击在 `pending.kind == "retreat"` 时走 `_retreat_map_click`；`_retreat_sync_map` 只铺当前枚候选三色高亮、
    选中环与悬停/已选路径预览；`_retreat_model` 缓存预演并按 pending 签名刷新候选。
  - `_confirm_retreat` 先经共享 `confirm_command`，失败给对应反馈并聚焦失效单位；成功后关闭旧模型、
    清空暂选/高亮/旧战斗选择并转入后继决定。`_retreat_pick_unit` 支持点面板行回选改点。

## 验收对照

- 只高亮当前单位候选、点落点更新预览并转下一枚、可回选改点、显示引擎 DG/损失/消灭后果：
  共享用例 `series_ui_flow_cases.gd::_retreat_flow`；真实接入 `smolensk_ui_flow_cases.gd::_retreat_attacker_multi`。
- 确认前位置不变；未选齐、候选失效、无法撤退均有反馈且不留下部分生效状态：
  `smolensk_ui_flow_cases.gd::_retreat_attacker_multi/_retreat_defender_multi/_retreat_rule_atomic/_retreat_unable/_retreat_stale_feedback`。
- 分别测攻方、守方和多单位；确认一次后转到正确后继决定并关闭旧高亮：
  `_retreat_attacker_multi`（攻方两枚）、`_retreat_defender_multi`（守方两枚，后继推进待办）、
  `_retreat_both_sides`（攻方确认 → 守方撤退 → 待办清空）。

## 验证

- `series_ui_flow_cases.gd + smolensk_ui_flow_cases.gd`：`471/471`
- `series_ui_cases.gd`：`239/239`
- 相关回归批次（规则/流程/机场/供油/整备/地形等）：`1820/1820`
- 相关回归批次（战斗/撤退/突袭/堆叠移动）：`790/790`
- 共享 UI 禁用词扫描 0 违规；`works/smolensk/view/table.tscn` 无头启动退出码 0。
- 说明：全量 21441 条未整跑；同局面对照截图/短录屏未产出。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #9`。
