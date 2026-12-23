# 东线三作专规 UI 分层与共享方案

2026-12-22 制定。

范围：第三冬、TFB（被遗忘的战役）、克里米亚三作的 UI 分层、专规模块复用，以及“通规集 UI/交互一次修改，所有作品同时生效”的约束。斯摩棱斯克继续作为现有共享层接入方，不在本方案中迁移。

## 1. 现状与问题

当前共享 UI 层 `scripts/view/series_ui/` 只有 6 个组件：`series_theme.gd`、`series_icon.gd`、`series_shell.gd`、`series_action_ui.gd`、`series_barrage_ui.gd`、`series_hotkeys.gd`；预游戏共享层为 `scripts/view/pregame/*`。

接入现状：

- `works/smolensk/view/table.gd:6-10` 已接入 `series_shell / series_action_ui / series_hotkeys / series_barrage_ui`。
- 第三冬由 `scripts/map_view.gd:6` 引用旧 `scripts/view/ttw_shell.gd`；`ttw_shell.gd:16-26` 又复制了一套顶栏/底栏尺寸和颜色令牌。
- TFB 05、克里米亚 03 目前通过 `res://opening-trial.tscn` 进入 `scripts/view/opening_trial.gd`，该文件是试跑表单，不是正式对局盘面。
- `docs/通规UI复用层.md` 已规定 `series_ui` 不得写入作品名、日期、阵营或专规语义。

因此，“通规改一次，所有作品生效”必须先消除旧壳和令牌副本，并把三作共有的专规交互沉到一个独立的 L2 家族共享层，而不是塞进 `series_ui`。

## 2. 三层结构与硬约束

| 层 | 目录 | 放什么 | 修改影响 |
| --- | --- | --- | --- |
| L1 通规 UI | `scripts/view/series_ui/`、`scripts/view/pregame/` | OCS 通规对局壳、主题令牌、地图手势、堆叠条、抽屉、会话窗、动作窗零件、炮击窗、热键、预游戏页 | 改一处，所有接入作品生效 |
| L2 东线家族专规 UI | `scripts/view/series_l2_ui/` | 三作共有的专规模块：方面军姿态、重建补员、环形工事、铁路/物流、离图空军、天气/终局、渡口/预算计数器、预备盒、空投计划 | 改一处，启用该模块的作品全部生效 |
| L3 作品专有 UI | `works/<work>/view/` | 单作独有的窗口、投影适配、能力声明、命令回传 | 只影响本作 |

硬约束：

1. `series_ui` 只放 OCS 通规交互形状与通用令牌，禁止作品引用、作品名、剧本号、日期、阵营和具体专规语义。
2. 方面军姿态、RVGK、环形工事、刻赤渡轮、游击队等不是 OCS 通规，**不得进入 `series_ui`**；三作共有的放 `series_l2_ui`，单作独有的留作品层。
3. 共享 UI 不计算规则、不判断资格、不扣数、不掉步。只读取投影里的 `allowed / disabledReason / reason`，并回传结构化 action。
4. 作品层禁止复制对局壳、主题令牌、顶栏/底栏尺寸和通用窗口布局，禁止用 `if work == ...` 分支共享组件。
5. 整类能力未启用时整段不显示；单个不可用项压暗并给一行拒绝原因。操作面板不留说明段落，程序内不做规则查询入口。
6. 桌面与安卓使用同一套组件树，差异只允许命中区和窗口宽度档位。
7. 操作与视觉改版先定设计稿，再落代码。

## 3. 统一契约

### 3.1 `UiProfile`（作品 → 共享 UI）

每部作品提供一个只读 profile，声明本作启用哪些共享模块和差异参数：

```text
UiProfile = {
  "sides": [...],          # 阵营标签与颜色
  "band": [...],           # 顶栏声明式条目
  "modules": {
    "front_posture": { "enabled": true, ... },
    "fortification": { "enabled": true, ... },
    ...
  }
}
```

差异通过 profile 字段表达，不通过作品名分支表达。例如方面军模块的最低 HQ 数、进攻方面军上限、是否需要边界拉线，都从 profile 读取。

### 3.2 `UiView`（运行时 → 共享 UI）

共享 UI 只读统一投影，不访问运行时状态。

公共段：

```text
UiView.common:
  date, turn, phase, actor, weather, footer, hex, stacks,
  actions[], pending, rejection
```

模块段：

```text
UiView.modules.<module_id>:
  enabled: bool
  其余字段由该模块契约声明；每个可操作项必须带
  allowed / disabledReason / action 类型
```

状态所有权：运行时/会话是唯一权威。UI 的临时选择（当前方面军、拉线草稿、待放置单位、目标格）只存在共享模块宿主内，换阶段、换行动方、会话结束后清空，不写入存档。

### 3.3 结构化动作

共享模块只发送命令字典，由作品控制器交给本作会话验证并写状态，再用新投影刷新界面：

```text
{"type": "front-posture-set", "frontId": "...", "posture": "..."}
{"type": "work-hedgehog", "hex": "D26.4", "payment": {...}}
{"type": "rebuild-place", "side": "...", "unitId": "...", "targetHex": "..."}
```

命令被拒绝时只显示一行原因，不修改 UI 本地副本，不做乐观扣数。

## 4. L2 共享模块清单

| 模块 id | 使用作品 | 共享内容 | 作品注入差异 |
| --- | --- | --- | --- |
| `front_posture` | 三作 | 方面军列表、HQ 分配、姿态切换、进攻轨/回合计数、最低编制校验、守势效果提示、可选边界拉线入口 | 最低 HQ/炮兵要求、进攻方面军上限、强制转守势门槛、是否需要边界、方面军弹幕标记 |
| `fortification` | 三作 | 环形工事等级徽标、构筑/拆除动作行、费用与目标格选择、夺取降级提示 | 等级上限、守备队例外、夺取降级表、目标格限制、付款来源 |
| `replacement` | 三作 | 重建/补员窗、骰点与结果行、目标格/目标 HQ 选择、特殊补员入口 | 补员来源、骰表、特殊补员类型、每回合上限、禁止补员阵营 |
| `rail` | 三作 | 铁路容量条、运输路线/装卸格选择、图缘/转换状态叠层、容量不足原因 | 自动换轨、分区铁路、指定线路、容量规则、零容量状态 |
| `logistics` | 三作 | 运输点/吨位/燃油/延补队/STE 等全局计数条与阶段汇总 | 启用计数、面额、支付动作、配额 |
| `offmap_air` | 三作 | 离图空军盒、飞机阵列、整备费用/免费标识、任务选择、停用/减员面 | 盒归属、容量、整备成本、基地限制、天气拒绝 |
| `weather_victory` | 三作 | 天气/冰情轨、回合结果窗、终局结果窗 | 天气类型、冰情轨、终局判据与显示字段 |
| `crossing` | 第三冬、TFB、克里米亚按能力 | 桥头堡/跨越额度、倒计时、格边状态徽标、支付动作 | 额度、倒计时、可用格边、规则拒绝原因 |
| `reserve_box` | 第三冬、TFB | 预备队/重建盒式面板、单位阵列、最低保有量提示、出场动作 | 盒数量、配额、最低保有量、费用 |
| `airdrop` | 有对应能力的作品 | 空投/空降计划表、绑定单位、目标格、取消与延迟状态 | 可用单位、延迟规则、费用、任务资格 |

单作独有模块（留在 L3，出现第二个复用者后再提升到 L2）：

- 第三冬：方面军边界拉线（作为 `front_posture` 可选能力）、罗马尼亚/东侧离图盒、Kessel HQ 专有部分、剧本一次性动作、随机事件细节。
- TFB：游击队小径与预警抽取、Alert 单位、STE 部署、Kessel 延长、Stavka 补员。
- 克里米亚：港口容量与修复、护航/鱼雷截击、登陆滩头与释放点、刻赤渡轮/冰情、锡瓦什跨越/桥倒计时、Dora/守备队/UR 支援等特殊单位。

## 5. 实施切片与验收

### P0：契约、门禁与测试底座

交付：

- `scripts/view/series_l2_ui/series_l2_contract.gd`：模块 id 注册表、启停判断、投影契约校验、动作构造与副本语义。
- 扩展 `tools/check-series-ui.ps1`：同时扫描 `scripts/view/series_l2_ui`，禁止作品引用、作品名、剧本号、日期和会话外壳。
- 新增 `tools/check-work-ui.ps1`：扫描作品视图、旧壳和 `scripts/map_view.gd`，禁止复制通规主题色和壳尺寸常量。
- `tests/cases/series_l2_ui_cases.gd`：不加载 `works/` 的合成投影测试，覆盖模块启停、契约缺字段拒绝、动作结构、共享层边界。

验收：

- 两道门禁通过；
- `series_ui_cases` 与 `series_l2_ui_cases` 通过；
- 任何共享文件不出现 `res://works/`、作品名或剧本号。

### P1：第三冬迁到共享令牌与共享壳

1. 第三冬旧壳先取消令牌/图标副本，改引 `series_theme.gd` 与 `series_icon.gd`，使主题令牌修改能直接影响第三冬。
2. 再把第三冬入口从 `ttw_shell.gd` 迁到 `series_shell.gd` + 共享宿主，`dnieper_view.gd` 的投影通过适配器转成 `UiView`；规则层与存档字段不动。
3. 第三冬专有窗口先做成作品层插件，接口保持与 L2 模块一致；对照完成后删除 `ttw_shell.gd` 与 `ttw_icon.gd`。

验收：

- 第三冬现有 UI 用例和剧本冒烟通过；
- 入口不再引用 `ttw_shell.gd`；
- 第三冬视图中不再定义通用主题令牌副本。

### P2：沉淀 L2 共有专规模块

按“至少两个作品已具备真实投影”的顺序上移：

1. 方面军姿态（先第三冬，再用 TFB、克里米亚投影参数验证）；
2. 重建与补员；
3. 环形工事；
4. 铁路与物流条；
5. 离图空军、天气/终局、空投计划；
6. RVGK/预备盒、渡口/预算计数器。

每迁一个模块必须补同一套合成用例和至少两部作品的契约用例，不允许先把窗口复制进第二部作品再统一。

### P3：TFB 与克里米亚接入共享对局入口

- 剧本选择页继续使用 `scripts/view/pregame/`，两作补 `pregameData` 和可选规则条目；选项在选剧本页决定，进入对局后锁定。
- 正式可玩剧本的 `scene` 指向共享对局场景，`opening_trial.tscn` 只保留开发试跑。
- 未具备投影的能力不显示空按钮、灰空行或说明段落。

### P4：作品专有模块

按第 4 节清单补齐各作独有窗口；只有出现第二个使用者时才提升到 L2，提升时不得改变原作品行为。

## 6. 验证与门禁

每次只改共享层文件后必须同时通过：

1. `tests/cases/series_ui_cases.gd`（L1 壳与控件）；
2. `tests/cases/series_l2_ui_cases.gd`（L2 合成投影与命令形状）；
3. 三作参数化契约用例（同一套模块用例分别喂入三作投影夹具；未接入前以合成夹具占位，不得声称作品已通过）；
4. 作品现有回归（第三冬相关 UI/动作、TFB 与克里米亚规则及初设、斯摩棱斯克 UI 冒烟）；
5. `tools/check-series-ui.ps1`。

门禁要求：

- `scripts/view/series_ui`、`scripts/view/pregame`、`scripts/view/series_l2_ui` 禁止作品引用、作品名、剧本名、日期、会话外壳；
- 作品视图不得复制共享壳/主题令牌，不得引用旧 `ttw_shell.gd`（P1 完成后启用该检查）；
- 正式可玩剧本的入口必须指向共享对局场景（P3 完成后启用该检查）；`tools/check-entry-gate.ps1` 已启用入口一致性检查：锁定剧本不得配置入口，试跑表单只允许试跑剧本且必须存在作品层 `view/trial_setup.gd`，可玩剧本不得回退试跑表单，共享试跑壳不得写死作品名或按会话名分支；`entryMode=series-match` 的作品非锁定剧本必须指向 `res://scripts/view/series_match.tscn`，且作品层必须提供带 `board_model(view)` / `fill(host, view)` 的 `works/<work>/view/match_ui.gd`；共享对局场景与共享层不得写死作品名或按会话分支。

## 7. 迁移、回滚与兼容

- 斯摩棱斯克继续使用现有 `series_ui`；共享层扩展必须保持其现有接口和默认值，改动后跑 `series_ui_cases` 与斯摩棱斯克冒烟。
- 第三冬渐进迁移：旧 `dnieper_view` 投影继续作为数据源；先换令牌/图标，再换壳和窗口；不改规则状态和存档格式。
- TFB 与克里米亚在正式回合运行时未完成前只建立 profile/投影/入口约束，不用空白窗口占位；锁定剧本保持锁定。
- UI 层不持久化状态，临时选择不进存档；回滚共享组件只回退代码和场景入口，不影响已有对局存档。
- 当前未知项：TFB 与克里米亚的完整回合运行时仍在建设中，港口、护航、登陆、游击队等模块的最终投影字段未定稿，暂留作品层，不在本方案中假称已具备。

## 8. 执行记录

- 2026-12-22：方案定稿。
- 2026-12-22：P0 与 P1-1 第一批执行完成：
  - 新增 `scripts/view/series_l2_ui/series_l2_contract.gd` 与 `tests/cases/series_l2_ui_cases.gd`；
  - `tools/check-series-ui.ps1` 扩扫 `series_l2_ui` 并增加作品名拦截，新增 `tools/check-work-ui.ps1` 拦截令牌副本；
  - `ttw_shell.gd`、`scripts/map_view.gd` 改用 `series_theme.gd` 的尺寸与颜色令牌，`ttw_shell.gd` 图标改用 `series_icon.gd`，删除 `ttw_icon.gd` 副本；
  - 斯摩棱斯克 `map_canvas.gd` 的阵营/标题/面板色改用 `series_theme.gd` 令牌。
  - 验证：两道门禁通过；定向探针 `series_ui_cases`、`series_l2_ui_cases`、`third_winter_record_track_cases`、`ttw_ui_gap_cases` 与三个视图脚本编译共 345 项通过。
- 2026-12-22：P1–P3 共享与三作作品层落地：
  - L2 共享面板 `scripts/view/series_l2_ui/series_l2_panel.gd` 按 `MODULE_ORDER` 渲染十模块，不可用项压暗并显示一行拒绝原因，动作以结构化 `action_requested` 回传；
  - 三作作品层 `works/{third-winter,tfb,crimea}/view/{ui_profile.gd,series_projection.gd}` 均以真实剧本状态通过 `validate_profile` / `validate_view`，共享面板可直接渲染；
  - TFB 与克里米亚 `data/pregame.json` 与 `works.json` 已接入共享选剧本页；选剧本页勾选的可选规则经 `SeriesSession.series_options_from_rules` 传入 `match.open → opening.create/prepare → Series.resolve` 并记入 `state.seriesRules`（当前只登记共享系列选项 `21.2` / `HR-7`，未开启未实现的 `§21.10`；TFB/克里米亚尚未消费这些选项的规则行为）；
  - `opening_trial.gd` 与 `map_view.gd` 挂载共享 L2 面板（“专规”开关 + 右侧浮动面板），命令经会话 `dispatch` 回传；`native_bridge` / `local_session` 暴露 `l2_profile()` / `l2_view()`；
  - 旧 `scripts/view/ttw_shell.gd` 已移入作品层 `works/third-winter/view/ttw_shell.gd` 作为过渡插件，入口与测试不再引用共享旧路径；`tools/check-work-ui.ps1` 增加禁止引用旧路径检查；
  - 新增 `tests/cases/series_l2_ui_cases.gd`、`series_l2_ui_render_cases.gd`、`series_l2_eastern_works_cases.gd`；
  - 验证：两道门禁通过；定向用例 373/373 通过（`series_ui_cases`、`series_l2_ui_cases`、`series_l2_ui_render_cases`、`series_l2_eastern_works_cases`、`ttw_ui_gap_cases`、`third_winter_record_track_cases`）；全量回归在 08 视图辅助卡 `axis-off-map.counters` 上有 48 条既有断言差异（x=338≠256、长度 18≠19，与本次 UI 分层改动无关，且全量用例运行超过 25 分钟未结束，未作为本次验收依据）。
  - 未完成项：第三冬尚有大量专有窗口仍驻留于作品层过渡壳内，待逐项按 L2 接口抽为其作品插件并最终切到 `series_shell.gd`；TFB/克里米亚正式对局入口与回合运行时未完成前保持试跑入口，锁定剧本保持锁定，不伪造空窗口或动作按钮。
- 2026-12-22：按 review 三条 finding 修正：
  - 第三冬 L2 投影改为按作品 `workId` 开放，覆盖 01–09 全部九个剧本；`weather_victory` 与页脚在 09 无 `status` 时从 `state.opening.dates` / `totalTurns` / `weather` 回退，避免空白日期与 0 回合；`works/third-winter/view/series_projection.gd` 的补员窗口行标题改为中文，并把固定补员、普通补员、Alert、Eq、跳过等字典奖励格式化为可读摘要；
  - `series_l2_panel.gd` 新增 `panel_height()` / `place_below()`，面板最大 520 并按宿主视口高度与底部安全边距收缩，随视口尺寸变化重算；`map_view.gd` 与 `opening_trial.gd` 统一调用，844×390 / 780×360 下底边不越界；
  - 用例补充：三类第三冬视图（07 第聂伯系、08 蝎子、09 基洛沃格勒）会话级 L2 契约、补员摘要格式化、844×390/780×360 面板高度断言；
  - 验证：两道门禁通过；定向用例 406/406 通过；`probe_l2_all_ttw.gd` 对 01–09 全部返回非空且通过契约校验的 L2 投影；`compile_probe.gd` 八份入口/会话/面板脚本全部可加载。
- 2026-12-22：P1 收口（第三冬迁入通规集共享壳 + 作品层窗口插件）：
  - 共享 UI 扩展保持向后兼容：`series_theme.gd::box()` 增加可选 `radius`（默认 0）；`series_shell.gd` 增加声明式顶栏 `rebuild_band(entries)` 与通用 `tab` 页签，抽屉新增 `dock` / `dock-right` 停靠模式与 `position_drawer(mode)`；新增通规浮窗容器 `scripts/view/series_ui/series_window.gd`（标题/副标题/条款徽标/关闭/滚动内容/动作条，`close_requested` 信号）。
  - 第三冬入口 `scripts/map_view.gd` 改引 `works/third-winter/view/ttw_ui.gd` 并连接 `command_requested`；`ttw_ui.gd` 首行 `extends res://scripts/view/series_ui/series_shell.gd`，复用共享顶栏、底行、格盒、堆叠条、抽屉、齿轮菜单、右键菜单与 `SeriesWindow`，只保留作品状态、投影字段读取与命令回传；旧过渡壳 `works/third-winter/view/ttw_shell.gd` 已删除，`ttw_ui.gd` 中旧主题令牌别名全部移除，直接引用 `SeriesTheme.*`。
  - 第三冬专有窗口构建已拆到 `works/third-winter/view/windows/` 作品层插件：`ttw_setup_window.gd`（初设与开局抽屉）、`ttw_sheet_windows.gd`（整备/战斗/终局/主动权/行动抽屉）、`ttw_setup_summary_window.gd`（初设摘要浮窗）、`ttw_float_window.gd`（空军盒与离图空军整备浮窗）、`ttw_overlay_window.gd`（辅助卡叠层）、`ttw_context_menu.gd`（行动菜单）；插件只负责控件构建与回调委托，不复制共享壳或主题令牌。
  - P1-2 适配器口径确认：`works/third-winter/view/series_projection.gd` 即 `dnieper_view.gd → UiView` 适配器，真实剧本 `DnieperView.project` 经它转换后由 `SeriesL2Panel` 消费；`series_l2_eastern_works_cases` 继续用 01/07/08/09 真实状态校验契约与补员摘要。
  - 门禁修复：`tools/check-work-ui.ps1` 原先 `works/*/view` 通配路径未命中，实际只扫到 12 个文件；改为逐作品遍历 `works/<work>/view`（含子目录）后扫描 29 个文件，并拦本地 `TOP/FOOT/...` 尺寸令牌定义、`ttw_shell.gd` 引用、旧过渡壳文件、非 `series_shell.gd` 派生宿主、窗口构建回迁 `ttw_ui.gd` 以及缺失插件文件；`scripts/map_view.gd` 本地 TOP/FOOT 别名已删，直接引用 `SeriesTheme`。
  - 验证：`tools/check-series-ui.ps1`（12 个共享文件）与 `tools/check-work-ui.ps1`（29 个作品/视图文件）均通过；定向用例 406/406（`series_ui_cases`、`series_l2_ui_cases`、`series_l2_ui_render_cases`、`series_l2_eastern_works_cases`、`ttw_ui_gap_cases`、`third_winter_record_track_cases`）；无头编译探针 `series_shell.gd`/`series_window.gd`/`ttw_ui.gd`/`map_view.gd` 全可加载；无头运行探针（真实 01 数据包）覆盖初设抽屉 `tabs=3/content=3/actions=2`、空军页签、辅助卡叠层、行动抽屉、底行拒绝、初设摘要、右键菜单、离图空军浮窗与 780×360 缩放后 `workspace=(780,294)`，无脚本错误。
  - 仍未完成（后续切片，不在本次 P1 收口范围）：P3 的 TFB/克里米亚正式对局入口与完整回合运行时；P4 的作品专有模块补齐；两作可选规则 `21.2` / `HR-7` 的规则层消费与 `§21.10 supplyCaches`。全量回归未在本轮重跑，沿用既有 08 视图辅助卡 48 条差异记录。
- 2026-12-22：P3/P4 边界收口与两作可选规则消费入口：
  - 共享试跑壳 `scripts/view/opening_trial.gd` 删除按 `view.session` 写死 TFB/克里米亚分支的逻辑，改为按会话作品 id 动态加载 `works/<work>/view/trial_setup.gd`（作品 id 做路径分隔符与 `..` 校验），并通过 `content / add_row / add_options / add_button / send_action` 窄接口向作品层插件暴露宿主能力；TFB 预言抽取与游击队小径朝向、克里米亚初设飞机上基地与初设补给放置控件全部迁入各自作品层插件，插件不复制壳尺寸与主题令牌。
  - 新增 `tools/check-entry-gate.ps1` 作为入口约束门禁：锁定剧本不得配置 `entry/scene`；`entry=scene` 必须有存在且位于 `res://` 的 `scene`；`opening-trial.tscn` 只允许 `trial` 剧本使用，且对应作品必须有带 `static func fill(host, state, side)` 的 `works/<work>/view/trial_setup.gd`；`playable` 剧本不得回退 `opening-trial.tscn`；共享试跑壳不得出现作品名或 `view.session ==` 分支。斯摩棱斯克 `00-vitebsk` 使用本作 `table.tscn` 的试跑入口保持兼容，不纳入试跑表单替换。
  - 通规规则选择新增 `SeriesRules.options_from_state(state)`，从 `state.seriesRules.options` 读回当前已装配选项（缺项回退默认值）；TFB / 克里米亚作品层新增 `rules/options.gd`，把 `21.2`（比例损失）交给 `CombatTerrain.strength`、把 `HR-7`（炮兵因子）交给 `BarrageResolution.volley_strength`。真实 05 / 03 会话用例验证：默认关闭时战斗强度按步损减半、炮兵因子请求被拒；勾选后分别得到比例损失结果与因子折算强度。`§21.10 supplyCaches` 继续不开放：TFB 专规按原设定 `supplyCacheEnabled=false`，克里米亚无缓存来源与初始标记规则，未实现前仍由 `SeriesRules.resolve` 拒绝开启，不伪造缓存。
  - 说明：TFB/克里米亚正式战斗与炮击命令尚未接通，当前 21.2/HR-7 只改变规则层判定入口的结果，不改变初设、移动与补给窗口的可执行动作；`pregame.json` 说明已同步。
  - 克里米亚 L2 天气投影修正：`state.ice` 原样转字符串会显示原始字典，现格式化为「未封冻/已封冻 · 连续 N 次 · 下回合翻转」；`iceTrack` 的 `fall/spring/inactive` 补中文标签（冻结轨/解冻轨/未启用），并加用例禁止天气行出现字典字面量。
  - 修正 `works_catalog_cases.gd` 中过期的锁定数断言（19 → 12），与当前目录 12 个锁定剧本一致。
  - P4 现状：TFB 初设预警/游击队小径与克里米亚初设飞机/补给已落作品层插件；其余清单模块（TFB Alert 单位/STE 部署/Kessel 延长/Stavka 补员，克里米亚港口容量与修复/护航与鱼雷/登陆滩头/刻赤渡轮/锡瓦什跨越/Dora 守备队 UR 支援）仍缺完整回合运行时与投影字段，按第 7 节约束不在 UI 放空按钮或灰空行，待运行时接通后逐项补齐。
  - 验证：`tools/check-series-ui.ps1`（12 个共享文件）、`tools/check-work-ui.ps1`（31 个作品视图文件）、`tools/check-entry-gate.ps1`、`check-scenarios.ps1`、`check-actions.ps1`、`check-master-discipline.ps1`、`check-judgements.ps1` 全部通过；定向回归 467/467（含 L2 三作契约、试跑插件、TFB 规则/初设、克里米亚规则/数据/操作、可选规则、目录）；共享/L2 UI 用例 166/166；无头真实 `opening-trial.tscn` 探针分别以 TFB 05（轴心初设）与克里米亚 03（苏军初设）打开，控件、L2 面板和消息区无脚本错误，克里米亚冰情已无原始字典文本。全量回归未在本轮重跑。
- 2026-12-22：TFB L2 天气投影中文化：`_weather_victory` 只渲染 `ground/flight/ice` 三行，地况/飞行/冰面标题与取值经 `WEATHER_LABELS` 译为中文；TFB 用例新增天气行标题与拒绝原始键值断言。复验：`run_ui_slice.gd` 168/168、`run_current_regression.gd` 469/469，`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-scenarios`、`check-actions`、`check-master-discipline`、`check-judgements` 全部通过。
- 2026-12-22：初设固定地点警告/要塞口径落地：
  - 口径：剧本点名固定地点的警戒单位/要塞由系统自动抽取并放置；只有剧本明确要求“抽取后放到任意指定位置”才由玩家手动放。
  - TFB：`match.open()` 开局即按 `setup.random_alerts` 的固定格自动抽取 `pg_ag` 预警算子并落位（消费一次骰序、扣减 PG/AG 池、记入 `openingAlertDraws`）；撤销 `draw-opening-alert` 手动命令与试跑初设“抽取初设预警单位”按钮，`works/tfb/view/trial_setup.gd` 只展示自动落位结果。05 剧本仍覆盖两处游击队小径朝向与双方交接。
  - 第三冬：01 固定要塞已在 `opening.units` / 固定初设自动落位；02 的 `Ge Fortress 1–8` + `Rum Fortress` 属 2.4b 宣布时才取用的 available 池，不是固定格初设也非抽取后自由指定位置，保持不进 `setupChoices`（`docs/ttw-遗留TODO.md` 对应项已结清）。
  - 验证：`check_series_runtime.gd` 101/101；`run_ui_slice.gd` 168/168；`run_current_regression.gd` 469/469；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-scenarios`、`check-actions`、`check-master-discipline`、`check-judgements`（296 条零引用全在白名单）全部通过。
- 2026-12-22：P3 共享对局入口与投影空段收敛落地：
  - 新增通规集共享正式对局场景 `scripts/view/series_match.gd/.tscn`（复引 `series_shell.gd`、`series_match_board.gd` 与 L2 `series_l2_panel.gd`）：读开局请求、经 `SeriesSession.open` 打开会话、按 `works/<work>/view/match_ui.gd` 动态挂作品盘面模型与初设控件，阶段区提供通用 `opening-first` / `aircraft-refit` / `reinforcement` / `movement` 控件；共享场景不写作品名、不判规则、不设可选规则开关。
  - 新增通规盘面控件 `scripts/view/series_match_board.gd`：只消费 `{hexes, units, dumps}` 展示模型，六角格地形、城市标记、单位堆叠与补给堆标记，支持拖拽平移、滚轮/按钮缩放与 fit；不引用作品或规则。
  - 新增作品层插件 `works/tfb/view/match_ui.gd`、`works/crimea/view/match_ui.gd`：分别从 TFB `map.json` / 克里米亚 `MapData.load_map()` 按运行时 bounds 投影盘面与算子/补给堆；初设填充调用 `fill_setup + add_setup_confirm()`，现有 `view/trial_setup.gd` 改为委托其 `fill_setup` 保持开发试跑入口兼容。
  - `data/catalog/works.json`：TFB / 克里米亚登记 `entryMode: "series-match"`，唯一可进入的试跑剧本 `05-partisan-army` / `03-eviction-notice` 的 `scene` 改指 `res://scripts/view/series_match.tscn`；状态仍为 `trial`（完整回合运行时未接通前不标 playable），锁定剧本保持锁定。
  - 投影空态：`series_l2_panel.gd` 新增 `module_has_content()` / `_window_has_content()`，启用但无真实内容的模块整段跳过，删除“本回合无阵线记录 / 无后勤记录 / 图外空军盒为空 / 当前无渡口跨越条目 / 预备队盒为空 / 当前无空投计划”等空说明段落；共享壳 `series_shell.gd` 补 `advance == null` 保护；无操作的共享对局抽屉自动隐藏。
  - 门禁：`tools/check-entry-gate.ps1` 增加 `entryMode=series-match` 入口指向、作品层 `match_ui.gd` 必备接口与共享对局场景作品名/复用边界检查。
  - 用例：新增 `tests/cases/series_match_cases.gd`（46 项），覆盖共享场景边界、TFB 05 / 克里米亚 03 盘面投影与初设确认、选剧本页可选规则装配后进入对局无开关、L2 空模块整段不显示；`works_catalog_cases.gd` 改断 05/03 指向共享对局场景并校验 `entryMode`。
  - 验证：`check_series_runtime.gd` 101/101；`run_ui_slice.gd` 168/168；`run_current_regression.gd` 472/472；`run_series_match.gd` 46/46；`check-series-ui`（12 文件）、`check-work-ui`（35 文件）、`check-entry-gate`、`check-scenarios`、`check-actions`、`check-master-discipline`、`check-judgements`（296 条零引用全在白名单）全部通过。全量 `tests/runner.gd` 未在本轮运行。
- 2026-12-22：按 review 修正共享盘面地图归属（共享 UI/交互，作品地图归作品层）：
  - `scripts/view/series_match_board.gd` 删除内置地形色表，只消费作品层投影的 `hexOrientation` 与每格 `fill`；按声明朝向绘制六角格（flat-top 首顶点 0° 起、pointy-top -90° 起），修复与 TFB/克里米亚 flat-top 中心点阵错位。
  - `works/tfb/view/match_ui.gd`、`works/crimea/view/match_ui.gd` 各自维护本地图地形色表并投影 `hexOrientation: "flat-top"` 与逐格 `fill`：TFB 补 `Heavy Woods`，克里米亚补 `Sivash`、`Spit`（含 `Kerch Strait` 等全量本地地形）；具体地图几何/配色不再进入共享盘面。
  - `tools/check-entry-gate.ps1` 增加作品层对局插件必须投影 `hexOrientation` 与 `fill`、共享盘面不得写死作品名或内置 `TERRAIN_FILL` 的检查；`tests/cases/series_match_cases.gd` 补充 flat-top/pointy-top 顶点角、盘面消费朝向与填色、Sivash/Heavy Woods 色表覆盖及共享盘面边界断言。
- 2026-12-22：TFB/克里米亚接通补给阶段与共享补给 UI：
  - 新增通规共享状态桥 `scripts/rules/series/supply_phase_state.gd`（从规划器目录拆出，只做扁平作品状态与 L1 `SupplyActions` 的适配写入，不认作品名、不判专规）；提供 open/choose/assign/recover/forage/finish/context，`_refresh` 在有待处理步损时清空断补组，`canClose` 仅在 pending/groups/recovery 全空时为真，并清理临时字段。
  - TFB `works/tfb/runtime/match.gd` 与克里米亚 `works/crimea/runtime/match.gd` 接入补给阶段：移动结束进入首个补给阶段、处理断补组/付款/步损/储备恢复/就地取给并收口进入 reaction；TFB 按 3.3a 区分普通 HQ 投送范围（正面印值）与方面军 HQ 10 格指挥半径（方面军 HQ 不入普通投送、不参与断补评估），克里米亚按 34 列轨距、道路/铁路桥与补给源/图上锚点构建追溯网络。后续阶段仍返回 `phase-unwired`。
  - 共享 UI `scripts/view/series_match.gd` 新增 `_supply_controls(view)` 并接入 `PhaseNames.SUPPLY`，只消费 `view.state.supplySummary`，不判规则、不含作品名；摘要为空时不生成控件。
  - 验证：`check_series_runtime.gd` 112/112、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`run_current_regression.gd` 472/472；`check-series-ui`（12 文件）、`check-work-ui`（35 文件）、`check-entry-gate`、`check-scenarios`、`check-actions`（22 个规划器）、`check-master-discipline`、`check-judgements`（296 条零引用全在白名单）全部通过。全量 `tests/runner.gd` 未在本轮重跑。
- 2026-12-22：把 TFB/克里米亚剩余通规阶段全部接入共享 L1：
  - 新增通规 L1 模块：`standard_profiles.gd`（作品算子档案归一为标准 factors/classes/antiTank/bracketed/mobilityByFace 与标准 OCS v4.3 地形战斗列）、`standard_phase_state.gd`（cursor 与 phase/phasing 同步、阶段收口与回合交接、统一清阶段字段）、`standard_context.gd`（构造通规动作上下文、盘面/地形表/轰炸表适配）、`standard_phase_actions.gd`（调度 flip-mode / reserve-release / combat-preview/choose-terrain/roll/overrun-roll/settle/retreat/advance / barrage-preview/fire/allocate）。
  - `ground_movement.gd` 与 `ground_move_actions.gd` 支持传入 phase；反应/进击阶段移动走同一通规移动判定，不复制规则。
  - TFB 与克里米亚 `runtime/match.gd` 接入 `REACTION / COMBAT / EXPLOITATION / CLEANUP` 阶段收口与阶段玩家交接，标准动作全部经 `StandardPhaseActions` 走 L1，不新增作品专属规则实现；`series_session.view()` 的 `movementUnits` 按当前阶段过滤。
  - 共享 UI `scripts/view/series_match.gd` 补齐通规阶段控件：移动阶段开拔前翻面/预备释放；反应/战斗/进击阶段战斗预览、攻方补给源选择、掷骰、战果选项损结算、撤退路线选择、战后推进/放弃、炮击预览/开火、炮击延迟损失分配；清理阶段收口；各阶段结束按钮按阶段文案显示。共享 UI 仍不认作品名、不判专规。
  - 用例：`series_runtime_cases.gd` 增加 TFB 与克里米亚全阶段推进断言，以及翻面/战斗预览走通规 L1 的断言（`check_series_runtime.gd` 128/128）。
  - 验证：`check_series_runtime.gd` 128/128、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`check_series_ground_move.gd` 28/28、`check-layers.ps1` 通过。

- 2026-12-22：补齐通规外围动作与共享菜单（空军整备、空投计划、单枚供油、补给站销毁、环形工事、空军基地施工）：
  - `standard_context.gd`：把作品层 `state.aircraft / airOffMap` 归一进通规 `units(kind=aircraft)`，并把 `openingAirbases` 转成通规 `airBases`；补齐 `refittedBases / airBaseLedger / hedgehogLedger / dumpBlowAttempts` 缺省字段。
  - `standard_profiles.gd`：工程能力从 `combat_category / indep_category` 归一到 `ability / abilities`，且单位已有空数组时也会按定义刷新，避免归一过的旧单位丢工兵能力。
  - `standard_phase_actions.gd`：新增 `air-refit / airdrop-plan / airdrop-cancel / airdrop-delay / airbase-work / hedgehog-work / dump-blow / fuel-unit` 调度；飞机 patch 写回 `state.aircraft / airOffMap`，其它仍经 `ActionSupport`；新增 `options()` 由 L1 规划器产出共享 UI 菜单（空军整备/空投计划/补给站销毁/单枚供油/工程作业），共享 UI 不判规则。
  - `series_session.gd` 的 `view()` 透出 `standardOptions`；TFB/克里米亚仅各加一个 `standard_options()` 薄适配，并在通规上下文补 `canUseSource` 网络可达回调（燃料/工事取款共用）。
  - 共享 UI `series_match.gd` 在空军整备、移动、反应、进击阶段渲染上述通规菜单；无合法选项时不渲染空按钮。
  - 用例：`series_runtime_cases.gd` 增加两作空军整备、空投计划/取消、补给站销毁、单枚供油、环形工事、空军基地施工断言（`check_series_runtime.gd` 141/141）。
  - 验证：`check_series_runtime.gd` 141/141、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`check_series_ground_move.gd` 28/28、`check-layers.ps1`、`tools/check-series-ui.ps1`、`tools/check-work-ui.ps1`、`tools/check-entry-gate.ps1` 通过。

- 2026-12-22：通规空军任务、整编与运输点接入共享层：
  - `standard_profiles.gd`：补齐飞机字段归一（航程、轰炸/空战、运输量、2 步与减损）与 `airAbilities` 推导；`transportPoints>0` 的算子归一为 `kind=transport`，`supply_extender` 定义/能力补 `noncombatKind`；修复括号值布尔构造告警。
  - `standard_phase_actions.gd`：新增 `air-mission / consolidate / transport-load / transport-unload / transport-merge / transport-split` 调度；`air-mission` 先 Flak 再执行，失败不落防空改动；飞机 patch 同时路由 `state.aircraft / airOffMap`；`options()` 产出 `airMissions / consolidations / transports`，全部只由 L1 规划器判定，空菜单不渲染。
  - `standard_context.gd`：`combat_state` 以 `cursor.phase / phasing` 为权威同步；`_cost_alias` 补 `matrix → grid`，兼容共享 `ocs-v43-barrage.json` 的 `costs/matrix`。
  - `air_mission_actions.gd`：`plan` 详情透出 `aircraftIds / target`；TFB `runtime/match.gd` 注入 `missionRefusal`（`Operations.air_refusal`）落实 §1.8 天气与 §3.2c-d 低空扫射专规否决，以及 `aircraftDefinitions`、铁路边 `rail` 标记；TFB `operations.gd` 的 `commandDistance` 仅在 facts 提供距离时生效。
  - 共享 UI `series_match.gd` 接入空军任务、整编、运输点控件，只消费 `standardOptions`，不写作品名、不判专规。
  - 用例：`series_runtime_cases.gd` 增加 TFB 无飞行不出空军菜单、正常天气菜单非空且 Bf.109 无低空扫射、空军任务回写非激活、运输点菜单与装卸断言（`check_series_runtime.gd` 151/151）。

- 2026-12-22：按 review 修正通规空军任务两处缺陷：
  - TFB 低空扫射机型判定：`works/tfb/runtime/match.gd` 新增 `_aircraft_model()`，从档案 `number` 提取型号（`Ju.87D (Lf6)` → `Ju.87D`），不再把通规 `air_type`（`F`/`T`/`Tpt`）当型号传给 `Operations.mission_refusal`；正常天气移动阶段 Ju.87D/Hs.129 可进入低空扫射菜单，Bf.109 仍被拒绝。
  - 防空补丁边界：`scripts/rules/series/actions/air_mission_actions.gd` 的 `resolve_flak` 不再把 `"units"` 写入 `stateSets`（受影响飞机已由 `touched` 的 upsert/remove 覆盖），避免 TFB/克里米亚防空命中时把归一化 `units` 整表写回作品原始 `state.units`、与 `state.aircraft` 重复冲突。
  - 回归：`check_series_runtime.gd` 152/152（新增 TFB Ju.87D 低空扫射菜单断言）、`check_series_actions.gd` 634/634（新增防空 patch 不含 `stateSets.units` 断言）、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`check_series_ground_move.gd` 28/28；门禁通过。`run_current_regression.gd` 471/472，唯一失败为既有 `works_catalog_cases.gd:55` 对 TFB 05 目录备注仍要求含旧词“补给阶段”，与本轮改动无关。

- 2026-12-22：修复通规空军任务防空后幸存机处理（§14.2f / §14.4f / §14.4g）：
  - `standard_phase_actions.gd::_apply_air_mission`：防空前先调用 `plan` 做任务声明校验；防空补丁应用到通规状态副本后，按防空后的 `units` 筛出仍存在且 `steps > 0` 的幸存任务机，只以幸存名单执行 F 步；防空命中时透传 `afterFlak` 让 `AirMissionActions` 按 §14.4g 处理运输能力下降导致的货损；全部任务机被防空击毁时返回成功并把防空补丁写回真实状态（保留掷骰、`airFlak`、`deadPile`，不登记已执行 `airMissions`），修复原先仍用原始 `aircraftIds` 触发 `air-roster` 导致整次任务失败、防空结果回滚的问题。
  - 回归：`series_action_planners_cases.gd` 增加单机击毁中止保留防空、双机编队减损机被击毁后幸存机继续、防空减损运输机按 14.4g 处理货损三类断言；`series_runtime_cases.gd` 增加 TFB 05 缩减 Bf.109G 单机轰炸被防空击毁的真实入口断言（`check_series_runtime.gd` 162/162、`check_series_actions.gd` 650/650）；`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`check_series_ground_move.gd` 28/28、四项门禁通过；`run_current_regression.gd` 471/472（既有 `works_catalog_cases.gd:55` 备注字面失败，与本轮无关）。

- 2026-12-22：TFB 05 轴心增援收口与 Alert 池（TFB §2.4c / 剧本 5）：
  - 数据：新增 `works/tfb/data/alert-pools.json`（AG/PG、Flak、Infantry/Cavalry 三池计数与 1D6→池映射，取代旧 `pg-ag-alert-pool.json`）；`works/tfb/scenarios/05-partisan-army/runtime.json` 登记 `axisReinforcement: {"sp": 2, "alertDraws": 1}`，对应剧本 5 原文“每回合 2 SP 放任意在补给中 HQ，可任意拆分；掷 1D6，1–2 池 A / 3 池 B / 4–6 池 C，抽 1 个 Alert 单位；Kessel HQs: none”。
  - `works/tfb/runtime/match.gd`：开局装载三池并按初设单位扣减，固定格初设预警继续只消费 AG/PG 池；新增 `tfb-reinforce-sp` / `tfb-reinforce-alert` 命令，校验轴心增援阶段、合法 HQ 格处于追溯补给、SP 本回合剩余配额，Alert 先掷 1D6 选池再无放回抽 1 枚落到 HQ 格并扣池、写回 `units` 与 `alertDraws`；`_complete_phase` 在轴心增援未放满 2 SP / 抽完 1 个 Alert 前拒绝收口，完成后进入轴心移动阶段。按 13.1a 在合法 HQ 判定中保留处于 DG 的 HQ（仅对 HQ 去掉 DG 的临时补给探针，不改动现有补给网络对 DG 单位的统一口径）。
  - `works/tfb/view/series_projection.gd`：补员窗展示轴心增援 `SP x/2 · Alert x/1` 与已抽 Alert 记录，并在轴心增援阶段通过共享 L2 `window.options` 输出 `1 SP·hex` / `2 SP·hex` / `抽 Alert·hex`，由共享 `series_l2_panel` 渲染与回传，不新增共享 UI 分支、不写作品判断。
  - 用例：`series_runtime_cases.gd` 的 TFB 主流程继续推进轴心整备→轴心增援，断言合法 HQ 为补给中的 C38.20、L2 给出三个增援动作、未结算不能收口、拒绝超额 SP、Alert 按 1D6 对应池抽取落位且不能重复抽、2 SP 放入 HQ 格（8T）后收口进入轴心移动阶段；另断言处于 DG 的 20 军司令部仍可作为增援落点。
  - 验证：`check_series_runtime.gd` 174/174、`check_series_actions.gd` 650/650、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168。未接项（仍按 P4 跟踪）：Alert 单位被消灭后回池、Kessel HQ 机制（剧本 5 本作无 Kessel HQ）、轴心其他专规追加规则。

- 2026-12-22：TFB/克里米亚回合结束推进日期/天气并接入终局状态：
  - 克里米亚 `works/crimea/runtime/match.gd`：`_complete_phase` 的 `onTurnEnd` 改为 `_on_turn_end`，按 `turnDates` 推进下一回合日期，掷地面/飞行各 1D6 调 `weather_for_turn` 并 `advance_ice`，同步保存 rng/weather/ice；第 4 回合结束后按 Playbook p5 判定终局（半岛＝34.xx 以东且 xx.15 以南图上格；无苏军＝轴心决定性胜利；仅余 F45.10 内苏军或无其他半岛苏军能向刻赤追溯补给＝轴心重大胜利；否则苏军胜），同时把回合号夹回 4，写入 `outcome` 与 `victory`。
  - TFB 05 `works/tfb/runtime/match.gd` 与 `works/tfb/scenarios/05-partisan-army/runtime.json`：登记 `turnDates`（1944-02-19/22/26），回合结束按固定天气表推进日期与天气历史，第 3 回合结束后标记 `ended` 并锁定对局；剧本 05 的终局胜负计分（需战损账本）仍留 P4，不在本轮伪造胜方。
  - 两作终局后 `apply` 拒绝后续命令、`standard_options` 返回空；共享 UI `scripts/view/series_match.gd` 在 `state.outcome` / `state.ended` 时隐藏阶段操作并在页脚显示“对局结束/剧本结束”，通规 UI 不识别作品名。
  - 投影：克里米亚 L3 `_weather_victory` 显示终局胜负状态；TFB L3 在 `ended` 时显示“剧本结束（共 N 回合）”。
  - 用例：`series_runtime_cases.gd` 新增 `_turn_end_advance`（TFB 日期/固定天气/终局锁定；克里米亚天气骰与冰情推进、三种终局分支、终局后命令锁定），`check_series_runtime.gd` 185/185；`check_series_actions.gd` 650/650、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-layers` 全部通过。

- 2026-12-22：TFB 05 终局胜负计分（TFB Scenario Book p.25《The Partisan Army》）：
  - 原文核对：苏军分减轴心分；苏军每个德军空军步损 0.5、每个德军团级步损 0.5、第 3 回合结束时 Gorodok 被占领或无法 trace supply 1；轴心 Gorodok 处于 trace supply 1、每消灭 2 个游击队单位 0.5、每消灭 1 个苏联骑兵师 0.5；净分 ≤-1 德军胜、0~1 平、≥2 苏军胜。原文允许 0.5 分，落在两胜负门槛之间的半档按平局。
  - `works/tfb/rules/victory.gd`：新增 `partisan_army(objectives, facts)`，以整数半分汇总六项计分并按 `objectives.terminal.bands` 判胜；新增 `_scenario_band` 处理半档平局。
  - `works/tfb/runtime/match.gd`：开局记录 `vpBaseline`（德军 nation=Ge 团级单位含 Brkdwn Rgt 与步数、德军空军步数、游击队单位、苏联骑兵师）；终局按基线对比当前 `units / aircraft / airOffMap / deadPile` 算步损与整单位消灭；Gorodok 以 `runtime.json` 的 `objectiveHexes.gorodok` 定位，控制权取 `state.control`/格内单位（缺省按初设轴心控制），轴心 trace 复用 `_supply_network(...).has_trace(..., "wheel")`；`onTurnEnd` 第 3 回合结束写 `ended`、`outcome`、`victory`，终局后仍由共享守卫拒绝命令。
  - `works/tfb/scenarios/05-partisan-army/runtime.json`：登记 `objectiveHexes: {"gorodok": "C41.17"}`。
  - `works/tfb/view/series_projection.gd`：L3 投影终局 `scoreText`、六项分项 `rows`、胜负 `status` 与当前分数段高亮；共享 L2 面板原有渲染直接消费，未改通规 UI、未引入作品判断。
  - 用例：`tfb_rules_cases.gd` 新增 6 条计分断言（无战损轴心胜、±半档平局、游击队 2 个一档、苏军 2 分胜）；`series_runtime_cases.gd` 更新 TFB 第 3 回合终局断言并新增 `_tfb_partisan_victory`（基线数量、苏军 2 分胜夹具、投影终局文案/比分/分项、轴心 2 分胜、Gorodok 断补判平）。同时修正 `works_catalog_cases.gd` 既有过时断言（TFB 05 目录备注已改为“全阶段”）。
  - 验证：`check_series_runtime.gd` 192/192、`run_current_regression.gd` 478/478（含 TFB 规则 40/40）、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-layers` 全部通过。
  - 仍未接（P4）：TFB Alert 单位被消灭后回池、TFB 01 空军 HQ 标记落盘、TFB/Crimea 运输点拆分与铁路换轨、Crimea 03 §20.0 拆分池接入、TFB 05/Crimea 03 仍为 trial、第三冬九剧本实盘验收。

- 2026-12-22：按 review 修正通规补给阶段断补消灭单位未入主死亡堆（TFB 05 终局漏计）：
  - 根因：`SupplyActions.plan_assign` 把断补消灭单位写入工作副本 `deadPile` 并经 `patch.stateSets["deadPile"]` 提交，但共享 `SupplyPhase._merge_state_set` 将其改写到 `state["supplyDeadPile"]`，且 `_working_copy` 只从该字段初始化工作死亡堆，主 `state.deadPile` 永不包含断补消灭单位；TFB 05 `_victory_facts` 只统计 `deadPile`，导致游击队/骑兵师漏计。
  - 修复：`scripts/rules/series/supply_phase_state.gd` 统一读写 `state.deadPile`——`_working_copy` 读取主死亡堆，`_merge_state_set` 的 `deadPile` 写回 `state["deadPile"]` 并清除遗留 `supplyDeadPile`；新增 `_dead_pile_with_legacy` 兼容旧状态并在 `open` 时迁移。一次修改同时覆盖 TFB 与克里米亚，不新增作品层补丁。
  - 用例：`series_runtime_cases.gd` 新增 TFB 05 真实 `supply-assign` 断补消灭 2 个骑兵师回归：断言既有阵亡条目保留、两个骑兵师并入 `deadPile`、`supplyDeadPile` 不再存在，且终局 `cavalryDivisionsDestroyed=2`、轴心 2 分对苏军 1 分判德军胜（修复前该局面为 1:1 平局）。
  - 验证：`check_series_runtime.gd` 194/194、`run_current_regression.gd` 478/478、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-layers` 全部通过。

- 2026-12-22：收口 P4 余项并核对两作试跑剧本专规接线：
  - TFB 05 §2.4c：`works/tfb/runtime/match.gd::_return_destroyed_alert_units` 在动作成功后扫描 `state.deadPile` 回填 `state.alertPools`，只对新增阵亡 Alert 计数回池；投影在 L2 面板补 Alert 池行；用例 `_tfb_alert_return` 覆盖。
  - TFB 01 空军 HQ 标记：`works/tfb/runtime/opening.gd` 从 `setup.json.markers.air_army_markers` 读取，固定格 18th→B34.3、16th→D19.9、1st→D29.16 开局自动落盘（先把印刷格 `B34.03/D19.09` 规范化为地图格键），3rd“1st Baltic Front 范围内任选”留在 `pendingMarkerPlacements` 等玩家摆放；`_tfb_air_army_markers` 覆盖 3 固定 + 1 pending。
  - 运输点：`scripts/data/counter_movement.gd::ground` 把 Truck/Wagon/Transport 类算子归一为 `kind="transport"`、`transportPoints/transportKind`；`scripts/rules/series/actions/action_support.gd::make_transport_point` 在作品未提供回调时从盘上同侧同型运输点克隆回退，TFB/Crimea 无需作品回调即可拆分合并。
  - 铁路换轨：`standard_profiles.gd` 把 `rail_repair` 类目归一为 `rail_repair` 能力，TFB 以 `ref` 含 Rail Repair 补能力；`ground_move_actions.gd::plan_move` 路径逐格调用 `RailActions.plan_entered_conversions` 并写回换轨边与阶段账；克里米亚按专规 F34.09 以西 standard、以东 broad 构造地图边 `gauge`，TFB 边按 broad；`standard_phase_state.gd` 每阶段清换轨账。`series_runtime_cases.gd` 新增真实 `move-ground` 进 41.11 自动换轨并写回 `convertedRailEdges`/`railConvertedThisPhase` 的端到端断言。
  - 克里米亚 03 §20.0 拆分池：`breakdownPool/Templates/Serial` 接入 opening，`StandardPhaseActions.breakdown_absorb_due` 阶段收口阻塞，共享 `breakdown_actions.gd` 修复、共享 UI `series_match.gd::_breakdown_controls` 与两作投影拆分池行；`_crimea_breakdown` 覆盖。
  - 目录：TFB `05-partisan-army`、克里米亚 `03-eviction-notice` 状态由 `trial` 改 `playable`（完整回合运行时、共享对局入口、`match_ui.gd` 与上述专规已接通）；`works_catalog_cases.gd` 改断 playable + 共享对局场景 + 备注；入口门禁通过。
  - 验证：`check_series_runtime.gd` 230/230、`run_current_regression.gd` 478/478；`check_series_actions.gd` 650/650、`run_series_match.gd` 1355/1355、`run_ui_slice.gd` 168/168、`check_series_ground_move.gd` 28/28 复跑；`check-entry-gate` 通过。
  - 说明：TFB 01 初始德轨段（D38.32–B35.04）与 3rd 空军 HQ 摆放 UI 仍属锁定剧本后续；第三冬九剧本实盘链路验收未运行（按用户约束不跑内置 AI 自对打）。

- 2026-12-23：东线三作通规集/专规集 UI 接入收口与专规偏差修正：
  - 共享 L1 `scripts/rules/series/standard_phase_actions.gd::options` 新增五类候选：`flips`（模式翻面）、`reserveReleases`（解除预备）、`combats`（地面战斗）、`overruns`（突袭）、`barrages`（炮击）；仅在 `state.pending` 为空时生成，结算窗口未完成时为空。`_combat_options` 只查本单位相邻格敌方堆叠，`_overrun_options` 只对相邻敌格调用 `OverrunActions.options`，`_barrage_options` 先按 `barrage>0 / range>0 / canBarrage!=false` 预筛再预览，避免无 `unitStats` 上下文下全盘无效预览。
  - 共享规划器：`overrun_actions.gd::options` actor 优先取 `context.actor`（Callable 或值）再取 `state.actor/phasing`，阶段放宽为 `[MOVEMENT, REACTION, EXPLOITATION]`，进击阶段以 `Overrun.exploitation_refusal(row)` 过滤；`combat_actions.gd::declare` 突袭允许 `EXPLOITATION` 并同步 `exploitation_refusal` 资格；`barrage_actions.gd::_battery_plan` 在 `printed<=0` 后增加 `canBarrage` 拒绝（旧上下文缺该字段仍放行）。
  - 共享 UI `scripts/view/series_match.gd`：`standard_controls` 按阶段补齐控制——MOVEMENT 有移动/模式/战斗/通用，REACTION 有窗口/移动/模式/通用/战斗/炮击，COMBAT 有窗口、pending 为空时的“结束战斗，进入进击”（发 `complete-phase`）/战斗/炮击，EXPLOITATION 有窗口/移动/模式/通用/战斗/炮击。`_mode_controls` 只消费 `standardOptions.flips` 与 `reserveReleases`，`_combat_controls` 只消费 `combats/overruns`，`_barrage_controls` 只消费 `barrages`；去掉旧 `allow_overrun` 参数与对 `state.units` 的遍历，共享 UI 不判专规、不写作品名；`_breakdown_controls` 改为中性文案“拆分/吸收”“执行所选”。
  - TFB/克里米亚 runtime：`works/tfb/runtime/match.gd::_standard_context` 与 `works/crimea/runtime/match.gd::_standard_context` 的 `unit_stats` 补齐 `barrage/range/canBarrage/canAttack/printedRe/remainingSteps/usedRe/independentRe/barrageFactor`，`canAttack` 合并模式效果 `canAttack`，使共享 L1 候选在 TFB 与克里米亚可真实产出而非空列表。
  - 专规规则修正（逐条核对原文/规则库）：TFB `rules/command.gd::front_move` 间距改为 `nearestFront <= 15`、`nearestTracedAxis <= 5`（原文 “within 15/5 hexes” 含等号）；克里米亚 `rules/command.gd::front_hq_move` 改为 `<= 20`、`<= 5`（规则库 3.3d“距另一方军 HQ 20 格内或距追溯中的轴心国战斗单位 5 格内不可结束移动”）；克里米亚 `rules/convoy.gd::sail` 增加塞瓦斯托波尔未抵消敌方 ZOC 阻断（失败码 `crimea:convoy-zoc`），并允许 `kind="transportPoint"` 用 `facts.re` 渡运（不要求地面 `mode=="move"`、不参与撤出限制；规则库 1.6）。
  - 用例：`series_action_planners_cases.gd` 新增标准阶段五类候选、阶段门控、pending 门控、进击突袭与 `canBarrage=false` 断言；`tfb_rules_cases.gd` 新增 `front_move` 15/5 边界断言；`crimea_operations_cases.gd` 新增 `Convoy.sail` 正常/超限/EZOC/抵消/transportPoint 与 `front_hq_move` 20/5 边界断言；`series_runtime_cases.gd` 新增 TFB/克里米亚 runtime `unitStats` 及 TFB `standard_options` 五类键断言。
  - 验证：门禁 `check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-layers -Quiet` 全通过。全量用例按模块分 8 片并行运行（四 08 数据包六参数，使用 4.8 console）：全部用例模块 23522/23522 通过；分片 shard 0 因 `tests/runner.gd` 自带旧 08-scorpion 对照块为 2739/2787（48 项 `auxiliaryCards.axis-off-map` 坐标/数量差异，已在基线 `074b264` 单独复现同为 344/392，非本轮引入），其余 7 片 exit 0（1954/1954、2311/2311、2298/2298、3467/3467、2923/2923、6032/6032、2142/2142）。

- 2026-12-23：共享层阶段快照与多炮兵合击收口（在 `4b7d3fb` 之上）：
  - 阶段开始位置快照：`scripts/rules/series/turn_machine.gd` 新增 `snapshot_origins(state)`，把场上单位当前 `hex` 写入 `state.phaseStartOrigins`；`confirm_setup` 两方确认直接进入 `playing`、`choose_opening_first` 选定先手进入 `playing` 时各拍一次。`standard_phase_state.gd::finish_phase` 在 `onPhase` 回调成功后补拍，保证阶段切换后快照等于新阶段开始位置，`Overrun.stack_start_refusal` 的 §8.1 同堆检查不再被 `_clear_phase_flags` 清空绕过。
  - 多炮兵合击：`standard_phase_actions.gd::_barrage_options` 每条单炮兵候选带 `unitIds:[unit_id]`，并按目标格聚合所有已通过 `BarrageActions.preview` 的炮兵；≥2 门时再用完整 `battery_ids` 调 `preview` 产出合击候选（`unitIds` 完整数组、`unitId` 兼容首门、标签“N 门炮兵合击 → …”）。共享 UI `series_match.gd` 新增 `_barrage_entry_ids(entry)`，炮击预览/开火回传完整 `unitIds`，仍只消费 L1 候选、不判规则。
  - 用例：`series_runtime_cases.gd` 新增 `_phase_origins` 覆盖初设结束快照、错开堆叠合流后同堆突袭拒绝、阶段交接后重拍；`series_action_planners_cases.gd` 新增双炮兵同目标合击候选断言；`series_match_cases.gd` 新增 `_standard_controls_contract` 覆盖完整 `unitIds` 优先/回退、多炮兵合击候选渲染、战斗/突袭按钮与 COMBAT 阶段收口按钮。
  - 验证：`series_action_planners_cases` 669/669、`series_runtime_cases` 246/246、`series_match_cases` 1361/1361、`series_ui_cases` 218/218、`series_l2_ui_cases` 59/59、`series_l2_ui_render_cases` 16/16、`series_l2_eastern_works_cases` 73/73、`tfb_rules_cases` 43/43、`tfb_opening_cases` 49/49、`crimea_rules_cases` 82/82、`crimea_operations_cases` 34/34、`works_catalog_cases` 31/31；四项门禁 `check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-layers -Quiet` 全通过。上轮 `4b7d3fb` 已跑全量 23522/23522，本轮未再重复全量单进程长跑。
