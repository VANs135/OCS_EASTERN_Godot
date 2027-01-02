# Issue #15（SMO-12）完成说明：顶栏盒组、战况、战报、快捷键与盘面可见信息

- 对照基线：Web `smolensk` `91ddd26f`；Godot `OCS_EASTERN_Godot` 基线 `cd8f1d2`（#14 提交）
- 关联：跟踪 #3 · 第二批 · 对局壳 · 依赖 #4；齿轮存读档沿用 #13 / SMO-10
- 验收口径：按正式 Web 对局逐窗核查；顶栏只留三枚盒（死人堆 / 地图外空军盒 / 地图外盒）；隐藏信息在投影阶段过滤，绘制层不决定敌情；共享层不引用作品或会话、不写权威状态。

## 一、实现内容

### 1. 共享层（`scripts/view/series_ui/`）

- 新增 `series_rail_ui.gd`（顶栏盒组投影模型）：
  - 只读取作品投影：`viewer`、`sides: [{id, label, short, color, boxes:[{kind, glyph, label, action, hidden}]}]`、`capacity`、`actions`；
  - `box_buttons` / `visible_sides` / `band_entries` / `summary` 全部按投影生成，不写死阵营数量或每方盒数量；盒按钮文案统一「盒名 · 方短名」（如「死人堆 · 轴」）；
  - 支持 `showAllSides`（裁判/无雾全显）、未知 / 隐藏阵营不建按钮、空盒列表不占位。
- 新增 `series_help_ui.gd`（快捷键说明窗）：
  - 只读快捷键文档表，维护开 / 关 / 切换状态与共享浮窗渲染；
  - 渲染按键、说明、条款号与输入框纪律提示，关闭按钮回传宿主；不引用作品或会话。
- `series_hotkeys.gd` 对照 Web `hotkeys.ts` 扩全：
  - 动作：`tool-move`（1/M）、`tool-battle`（2/B/F）、`stack-toggle`（S）、`move-end`（Enter/小键盘 Enter）、`undo`（U/Backspace）、`cancel`（Esc）、`side-next`（T）、`zoom-in`（+/=/小键盘+）、`zoom-out`（-/_/小键盘-）、`fit`（0）、`panel-toggle`（H）、`help-toggle`（?）、`save-open`（Ctrl/Meta+S）；
  - 未绑定键（3 / P / Tab / F5 / Z / 单独 `/`）与未声明修饰键放行；长按重复、松开、非键盘不触发；
  - 新增 `is_typing_owner`（LineEdit / TextEdit 不触发）与 `control_owns_key`（按钮聚焦时 Enter / Space 归控件）；
  - 新增 `docs()` 与 13 条说明（每条有按键、动作、说明、条款号，且逐动作覆盖）。
- `series_shell.gd`：
  - `build` 接收 `rail` 投影直接建条；新增 `rebuild_rail(projection)` / `rail_projection()`；
  - 默认顶栏也改由 `RailUI.band_entries` 从 sides 投影生成（每方提供 `boxes`；旧作品无 `boxes` 时沿用默认三枚盒兜底）；
  - 默认盒按钮顺序固定为 死人堆 / 地图外空军盒 / 地图外盒，文案改为 Web 口径。

### 2. 战雾与信息展示纪律

- `scripts/rules/series/fog_of_war.gd`：
  - `top_combat_unit_of` 对齐 Web `fog.ts`：有 ZOC 时取最上方战斗模式可攻击单位；有 ZOC 但无可攻击单位时回落；全堆叠无 ZOC 时若存在「整叠 DG 前公开顶牌」（`isCombat && dg && dgStackTop`）则保留该枚，否则退为最上方战斗单位；
  - 新增 `unit_view` / `units_view`：把盘面算子字段折算为战雾视图（`kind air/ground`、`isCombat`、`attackCapable`、`inCombatMode`、`projectsZoc`（与 ZOC 规则同一口径）、`airStatus`、`dg`、`dgStackTop`（DG 且仍在原格）、`outOfSupply`、设施、模式 / 储备 / 损失字段）。
- `works/smolensk/runtime/match.gd`：
  - 新增 `fog_projection(viewer)`：观察方缺省为行动方；己方格全见，敌方格只放行公开顶牌 + 最上方激活飞机 + 设施；返回 `units / visibleIds / hexes(mode, stackSizeHidden, hasZoc, hedgehog) / stackSizeHidden`，不输出隐藏枚数；
  - `_apply_action_patch` 与 `apply_panzer_dg` 在整叠进入 DG 前记录该方该格的公开顶牌（`dgTopHex` 只写原公开顶牌），DG 解除 / 换格后自动失效（`dgStackTop` 由 `hex == dgTopHex` 判定）；
  - 新增 `switch_actor()`：热键 T 只翻行动方（初设 / 待决 / 移动中 / 已终局拒绝），并写日志。
- `scripts/session/match_session.gd`：
  - `project()` 的 `units` 列表改为按 `fog_projection(actor)` 过滤，并带 `fog.viewer / visibleIds / stackSizeHidden`（隐藏信息在投影阶段裁掉）；
  - 命令白名单与分发新增 `side-next`。
- `works/smolensk/view/map_canvas.gd`：
  - 新增 `set_projection(projection)` 与 `display_units / stack_size_hidden`；地图只画投影给的算子，不再在绘制层按阵营判断敌情；
  - 敌方格（`stackSizeHidden`）不画「＋N」枚数角标。
- `works/smolensk/view/table.gd`：
  - `_render` 先取 `_game.fog_projection(_game.actor())` 再交地图 / 底栏 / 格信息盒；`_visible_stack()` 统一过滤可见算子（底栏、单位抽屉、格信息盒堆叠数、选格抽屉均不列隐藏算子）；
  - 顶栏由 `_rail_projection()`（从目录盒卡生成决策方三枚盒）交 `RailUI` / `rebuild_rail`，切方或简报状态变化时重建；抽屉禁止查看对手盒；
  - 战况菜单按 Web 固定为「操作反馈 / 记录轨与盒 / 增援 /（仅补给阶段）补给账本 / 胜利条件」；原空军环节切换移到空军任务窗（`进入轰炸环节（10.0）` / `返回移动环节`）；
  - 新增问号帮助浮层（共享 `HelpUI` + 模态层 + 关闭 / `?` 切换），Esc 链顺序：存读档窗 → 帮助窗 → 菜单 → 右键菜单 → 框选 → 选择 → 动作窗；
  - 热键入口 `_handle_hotkey_event(event, focus)`：先判输入框 / 控件自有键，再派发 `move-end / advance / undo / zoom / fit / side-next / panel-toggle / stack-toggle / tool-move / tool-battle / help-toggle / save-open`；
  - `move-end`：移动中结束移动；无待决 / 无动作窗 / 非初设时进入下一阶段；有待决不误跳；
  - `stack-toggle`（S）整堆叠开关、`tool-move`（1/M）对选中己方单位进移动、`tool-battle`（2/B/F）提示可攻击目标、`panel-toggle`（H）折叠 / 展开侧栏、`side-next`（T）切方并清选择。

### 3. 变更文件

- 新增：`scripts/view/series_ui/series_rail_ui.gd`、`scripts/view/series_ui/series_help_ui.gd`
- 修改：`scripts/view/series_ui/series_hotkeys.gd`、`scripts/view/series_ui/series_shell.gd`、`scripts/rules/series/fog_of_war.gd`、`works/smolensk/runtime/match.gd`、`scripts/session/match_session.gd`、`works/smolensk/view/map_canvas.gd`、`works/smolensk/view/table.gd`、`works/smolensk/README.md`
- 测试：`tests/cases/series_fog_of_war_cases.gd`、`tests/cases/series_ui_cases.gd`、`tests/cases/series_ui_flow_cases.gd`、`tests/cases/smolensk_pregame_cases.gd`、`tests/cases/smolensk_ui_flow_cases.gd`
- 截图：`docs/ui-preview/issue15-topbar-status.png`、`issue15-help.png`、`issue15-fog-axis.png`、`issue15-fog-soviet.png`

## 二、验收对照

| 验收项 | 对应实现 / 用例 |
| --- | --- |
| 本地按决策方展示死亡堆、图外空军盒、地图外盒 | 顶栏 `_rail_projection` 只列决策方三枚盒；`_rail_status_help_flow`：盒组顺序 `死人堆 · 轴 / 地图外空军盒 · 轴 / 地图外盒 · 轴`，切方后换 `· 苏`；对手盒抽屉拒绝查看 |
| 核对容量轨、战报、撤回、设置，齿轮内为设置、表、存读档、退出对局 | 顶栏 `track / log / undo / settings` 入口断言；`_ui_button_texts(_menu_box) == ["设置","表","存读档","退出对局"]` |
| 战况含操作反馈、记录轨与盒、增援和胜利条件，仅补给阶段插入补给账本 | `_status_menu_items` 固定四项；补给阶段五项；断言非补给阶段无补给账本 |
| 终局窗、问号帮助、输入框焦点与 Esc 行为 | `_end_drawer` 标题 / 标记 / 结果 / 回合断言；`?` 打开共享帮助窗；`Esc` 先关帮助不动下层动作、再关下层动作、关存读档窗、关战况菜单；输入框焦点不触发 `?` |
| 整叠 DG 公开顶牌、新进入 ZOC 单位优先级 | `series_fog_of_war_cases._test_dg_public_top` 对齐 Web `fog.test.ts` 夹具：保留 `previous`、新 ZOC `new` 优先、DG 解除回退、仅余 DG 回退；`_fog_projection_flow`：整叠 DG 后只公开原顶牌、插入新 ZOC 后顶牌替换 |
| 切方不泄露隐藏单位 | `_fog_projection_flow`：轴方视角只见 `e1` + 激活飞机（无 `e2`）；切苏方后全见苏方，轴方只公开 `own1`（不泄露 `own2`）；地图 `display_units` 与会话 `view().units` 同步过滤；底栏 / 格信息盒不列隐藏枚数 |
| 另一套盒数量和动作不同的投影能正常显示，不硬编码阵营或盒数量 | `_rail_hotkey_help_flow`：三方投影（2 / 4 / 1 枚盒、自定义 `supply-blue`、`extra-red` 动作）逐项断言；`rebuild_rail` 换方 / 全显 / 未知观察方；共享壳无作品引用 |
| 共享 UI 不引用作品或会话，不写权威状态 | 共享文件清单扩至 19 个；边界扫描与禁用词扫描 0 违规 |

## 三、复现步骤（截图同局面）

1. 启动 `res://works/smolensk/view/table.tscn`，进入 01 战役移动阶段（或任一正常对局阶段）：顶栏只显示决策方三枚盒；点齿轮查看「设置 / 表 / 存读档 / 退出对局」；点战况查看四项；补给阶段再次打开展示补给账本；按 `?` 打开快捷键说明，`Esc` 只关帮助；`Ctrl+S` 开存读档、`Esc` 关；`T` 切方后顶栏盒组与短名同步换方。
2. 战雾夹具（`issue15-fog-axis.png` / `issue15-fog-soviet.png`）：在 19.27 放两枚轴方地面单位、19.28 放两枚苏方地面单位并整叠 DG。轴方视角只见己方两枚与苏方原公开顶牌（DG 顶牌保留、无 ZOC），不显示下方隐藏算子；按 `T` 切苏方后，苏方全见己方两枚，轴方只剩公开顶牌（不泄露 `own2`）。

## 四、验证结果

- 重点回归合并批次（共享 UI、共享战雾、共享对局壳、斯摩棱斯克 UI 接入、会话、规则、运行时、巴辛、堆叠、供油 / 初设、掷骰回执、存读档、整备、空军、补给需求等 21 个用例文件）：`4269/4269`
- 单项：`series_ui_cases.gd` `260/260`、`smolensk_ui_flow_cases.gd` `533/533`、`series_fog_of_war_cases.gd` `46/46`
- 共享 UI 门禁（作品引用 / 作品名与专规词）手动等价扫描：24 个共享文件（`series_ui` / `pregame` / `series_l2_ui`）0 违规
- 全部改动脚本 `--check-only` 语法检查通过；窗口模式 4 张对照截图成功导出
- 说明：全量 21441 条未整跑；未录短录屏，以 4 张同局面静态截图替代。
