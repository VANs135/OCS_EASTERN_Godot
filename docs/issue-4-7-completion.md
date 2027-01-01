# Issue #4–#7 完成说明（共享 UI / 斯摩棱斯克接入）

- 基线：`157d61c`（`origin/main` 合并 PR #2，issue 引用版本），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的对应界面行为与共享层边界。
- 范围：通规共享 UI（`scripts/view/series_ui`）、通规动作规划（`scripts/rules/series/actions`）、斯摩棱斯克运行时/视图、共享层与斯摩棱斯克回归用例。
- 约定：共享 UI 不引用 `works/` 或 `scripts/session`，不写权威状态；作品层只注入投影、候选与命令。

## #4 SMO-01 统一对局壳、浮窗与地图事件

实现：
- `series_match_host.gd`：宿主契约（只读模型、合法候选、格心、算子工厂、选择/取消/关闭/撤回/提交/拒绝回调），任务窗点击消费与必答锁定，浮窗定位/拖动/折叠/双击复位纯模型，放弃二次确认。
- `series_shell.gd`：标题栏拖动限幅、双击复位、折叠保留内容并恢复原矩形；`combat` 靠左浮窗；窄屏宽度限幅在工作区内；底栏横向滚轮/自动露出选中枚。
- `series_window.gd`：复用浮窗同样支持拖动、双击复位、折叠保留数据。
- `works/smolensk/view/table.gd`：接入 `MatchHost` 路由窗口结果与任务点击门户；初设隐藏推进、正常对局恢复；设置任务窗状态。
- `tests/fixtures/series_ui_fixtures.gd`：两套不同阵营名、贴图（运行时生成纹理）与可用动作的无作品夹具，同一宿主/壳重复装配验证。

验证：
- 共享用例 `series_ui_flow_cases.gd` 覆盖宿主契约、两侧夹具、点击消费、浮窗落点、窄屏限幅与底栏滚动。
- 原 `series_ui_cases.gd` 边界守卫扩展到 10 个共享文件；原第三冬、`series_match` 场景无头启动正常。

## #5 SMO-02 行军逐枚停车、运输点选择与逐步撤销

实现：
- `movement_actions.gd::plan_stop` + `Match.stop_unit` + `MatchSession` 的 `stop` 命令：单枚停车写入段内 `stopped`，不牵连同堆其它单位。
- `MatchSession.can_undo_step/undo_step`：按最近移动路径逐格退回（在原局面上重放路径前缀，保持骰序），退至起点返回 `atOrigin`，执行其它命令/停车后封账拒绝越界。
- `series_move_ui.gd`：移动组、底栏/地图统一停车入口、最后一枚停下才收窗、运输点暂停、路线/费用预览、撤销反馈、跨格框选去重、底栏滚动目标、移动中只跟随本组。
- 斯摩棱斯克：在既有 `StackMovement` 堆叠移动/框选/共同路线预览上用 `stop` 逐枚移除：底栏/地图统一 `_stop_moving_member`，最后一枚停下自动收窗并移除“结束移动”按钮；移动窗提供“撤销一步”、单运输点“暂停”；`MatchSession` 逐步撤销支持单枚与堆叠路径。

验证：
- `smolensk_ui_flow_cases.gd::_wagon_stop`：01 战役 Lepel `05.27` 三点马车进入友军格后单独停车，同堆友军未被牵连且仍可行动。
- `smolensk_ui_flow_cases.gd::_undo_step`：逐格撤销、退至起点、再次移动、停车封账拒绝；共享用例覆盖暂停/框选/第 13 枚滚动/跟随本组。

## #6 SMO-03 共用初设窗口、飞机四态与逐枚入盒

实现：
- `series_setup_ui.gd`：分段与计数、切方清选择、剩余数核对、飞机四态固定顺序与空组隐藏、按牌面分组、合法落点/图外点、激活容量判定、批量整批校验、固定/二次确认门、唯一主操作与自动放置。
- `mode_actions.gd`：飞机初设落位只能到本方空军基地或空军盒；激活飞机校验基地激活上限；固定初设（`setupFixed/fixedSetup`）拒绝移动/翻面/预备/批量；新增 `plan_setup_move_batch` 整批校验，超容量不部分落位。
- `Match.setup_move_units`、`MatchSession` 的 `setup-air-batch` 命令。
- 斯摩棱斯克初设窗：飞机四态分组、盒位显示与“收入空军盒/点机场落位”、固定初设禁用相关按钮、底注统计。

验证：
- 共享用例覆盖四态顺序、空组隐藏、容量（三级基地 7 架拒第 8）、非激活不占、图外不限、批量原子拒绝、无图外盒不摆空按钮、固定/二次确认、唯一主键。
- `smolensk_ui_flow_cases.gd::_setup_air/_fixed_setup`：真实初设落位、批量拒绝/成功、会话命令、固定初设三类操作拒绝（按远程基线错误码 `14.2a` / `setup:airbase` / `setup:fixed`）。

## #7 SMO-04 确认地形后自动到战果

实现：
- `series_combat_ui.gd`：确认地形后直接滚骰并自动处理奇袭/列移位/战斗骰；结果展示行；首个未完成决定分类（强制/无损自动结算，可选损失/撤退/推进停下）；结算后窗口路由；报告签名防重复。清理斯摩棱斯克旧奇袭/骰面单独确认死代码。
- 斯摩棱斯克：`_confirm_combat_terrain` 直接调用 `_roll_combat`；`_combat_result` 展示奇袭/列移位/骰面/战果，无决定时延迟自动结算且带签名防重复。

验证：
- 共享用例覆盖强制/可选/无损三态、结果行、重复防抖、撤退/推进/关闭路由、突袭分类。
- `smolensk_ui_flow_cases.gd::_combat_fixed/_overrun_fixed`：固定局面固定骰流（seed 1977）结果为 `AL1o1`、骰 `[4,1]`；经界面展示/分类后重放战果与骰序一致；待结算重复点击不重扣补给不重掷；结算进入推进/撤退/关闭；突袭宣布→结算→结果展示→提交后续窗口。

## 回归命令

```powershell
$Godot = 'E:\godot\Godot_v4.7.2-stable_win64_console.exe'
& $Godot --headless --path 'E:\godot\OCS_EASTERN' --check-only --script res://works/smolensk/view/table.gd
& $Godot --headless --path 'E:\godot\OCS_EASTERN' --script tests/runner.gd
```

定向结果（本地执行）：
- `series_ui_flow_cases + series_ui_cases + smolensk_ui_flow_cases`：`489/489`
- 合并远程基线后的核心 12 个用例（共享 UI、斯摩棱斯克接入/运行时、堆叠移动、框选与批量、初设与供油、机场、重建、骰面反馈、会话、动作规划、模式命令）：`2072/2072`
- 战斗/整备相关 6 个用例：`1608/1608`
- 共享 UI 禁用词检查 0 违规、层界扫描 0 违规
- 无头启动 `works/smolensk/view/table.tscn`、`series_match.tscn`、`works/third-winter/view/table.tscn` 均退出码 0、无脚本错误
- 图形启动截图验证：`E:/Temp/smol_evidence/board.png`（盘面可正常渲染；`--smolensk-open-board --smolensk-capture=...`）
