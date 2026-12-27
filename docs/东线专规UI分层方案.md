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
| `conditional_arrivals` | 有按剧本日程触发的作品（当前克里米亚，数据有 `conditional` 段才启用） | 条件增援日程行（日期/channel/到达骰记录）、按格整块落子、到场后第 N 回合条目、姿态切换（Regrouping/Offensive）、激活骰按钮 | 日程与掷骰档位、按格条目组、姿态期限、激活触发条件 |

单作独有模块（留在 L3，出现第二个复用者后再提升到 L2）：

- 第三冬：方面军边界拉线（作为 `front_posture` 可选能力）、罗马尼亚/东侧离图盒、Kessel HQ 专有部分、剧本一次性动作、随机事件细节。
- TFB：游击队小径与预警抽取、Alert 单位、STE 部署、Kessel 延长、Stavka 补员。
- 克里米亚：港口容量与修复、护航/鱼雷截击、登陆滩头与释放点、刻赤渡轮/冰情、锡瓦什跨越/桥倒计时、盒内 dump 支付、Dora/守备队/UR 支援等特殊单位。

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

- 2026-12-23：TFB 05 §3.7b–c 游击队移动/破坏/小径运行期与作品层 UI 接入：
  - 原文核对（`D:\OCS\_tmp_tfb\TFB_Exclusive_Rules.txt` §3.7 第 12 页、2025-03-17 勘误 Interdiction 条目）：活跃游击队可移动但按后勤/Trails 口径且不得进入 Open 地形或敌 ZOC；移动阶段每支游击队可对所在铁路格、相邻轴心机场、相邻轴心补给堆各执行一次破坏，同目标每阶段只能被影响一次；补给损失为整 SP 的 25% 向下取整；小径在游击队起始格或本阶段经过格铺设，受算子数量限制并允许移除 1 个。
  - `works/tfb/rules/partisans.gd`：新增 `is_unit / active / is_open_terrain`；活跃判定为游击队且 `active != false`、`mode == "combat"`、`moveMode != true`；Open 以格主地形 `terrain == "Open"` 判断，避免 Swamp 格同时含 Open 子地形被误封。
  - `works/tfb/rules/operations.gd::partisan_disruption`：补给损失由 `floori(tokens / 4.0)` 改为 `floori(tokens / 16.0)` 个整 SP（1 SP = 4T），返回 `spLost` 与 `tokensLost = spLost * 4`；补给校验 7SP=28T→1SP=4T、3SP=12T→0、4T→0，die<5 无效；铁路 4–6 放阻绝、机场 5–6 毁 1 步保持不变。
  - `works/tfb/rules/terrain.gd::movement_cost`：新增 `partisan` 可选参数；游击队忽略 Primary/Secondary Road 与铁路的移动收益，仅保留 `road_subclass == "Track"` 与 Partisan Track 的 Track 成本。真实数据验证 C35.20 Swamp 进格 Primary Road：轴军 0.5、游击队 3.0；Track 均为 1.0；铁路轴军 1.0、游击队 3.0。
  - `works/tfb/runtime/match.gd`：`open()` 初始化 `partisanMarkers`、`partisanActivity`，游击队 `movementSupported` 改为 `Partisans.active(...)`（Garrison 仍 false）；`_board` 取费对游击队禁入 Open 主地形与敌 ZOC（起始格在 EZOC 仍可离开）、调用游击队 TEC，并在 `Trainbusting.in_zone` 命中时成本 `+1.0`（勘误 Interdiction 等同 OCS 14.8c）；`standard_options()` 在苏联 MOVEMENT 阶段追加 `partisanActions`；新增 `partisan-activity / partisan-track / remove-partisan-track` 命令（要求 side=soviet 且 MOVEMENT）、按回合/阶段/方重置的 ledger（每支游击队破坏一次、铺小径一次、同一目标只受影响一次）、破坏落盘（铁路放 `{kind:"interdiction"}` 标记、机场按候选飞机步数随机毁 1 步、补给堆扣整 SP）、路径格铺设/移除小径并重建 `trackTargets`；`partisan_options` 只读投影给作品层；`_complete_phase` 在 CLEANUP 阶段按 `Trainbusting.keep_after_cleanup` 移除对手阻绝标记。
  - `works/tfb/view/match_ui.gd`：`fill()` 在标准控件后按 `view.standardOptions.partisanActions` 渲染游击队行（破坏目标/铺小径/已有小径/最近 3 条日志），只发命令不读地图、不判规则；共享 L1/L2 未引入 TFB 名称或游击专规。
  - 用例：`tfb_rules_cases` 新增 4 条 `partisan_disruption` 补给取整与门槛断言（46/46）；`series_runtime_cases` 新增 `_tfb_partisan_activities` 覆盖 6 枚活跃游击队可移动、Swamp 进格成本、主路无效 Track 有效并降低铺径成本、禁入 Open 与 EZOC、起始 EZOC 离开、铺径/移除/路径外拒绝/每阶段一次、邻机场投影、机场步损、同目标重复破坏拒绝、未激活拒绝、7SP 补给损失、铁路 4–6 放标记、Interdiction 使轴军进格 +1 MP、轴方不能移除或无游击队投影（269/269）；`series_match_cases` 新增 `PartisanHost` 与 `_tfb_partisan_ui` 覆盖移动阶段行/日志/破坏/铺径/移除按钮回传与轴方无控件（1369/1369）。
  - 说明：初始轴心基地 C36.21 被 Axis 单位 ZOC 完全包围，游击队正常起点无法直接走入相邻非 EZOC 格；测试将游击队置于 C36.22 验证破坏逻辑。当前实现允许已位于 EZOC 内的游击队执行破坏（按 §3.7 “Presence of an Axis unit does not prevent these Partisan activities, unless it projects an EZOC” 取“只要该格在 EZOC 内即不限制活动”的解释待复核）。TFB §3.7 其余未接项：游击队永远 Trace/Combat Supply 与 Front Posture 豁免、仅 Combat/DG Mode、移除游击队回池重建相邻步兵师、Disruptive ZOC 与轴军进入成本/断补阻断、3.7d 反游击队 DRM/免 SP/后方 Security-Police Trace、未激活游击队被进入位移 2 格、Partisan Track 算子存量上限。

- 2026-12-23：TFB §3.7 游击队余项与 §2.4h 后方区域单位限制收口：
  - `works/tfb/rules/partisans.gd`：新增 `is_security_police`、`is_soviet_infantry_division`、`is_disruptive_terrain`、`has_negating_terrain` 与 `enforce_state`，统一强制游击队仅 Combat/DG（无预备/战略/姿态）、`combatSupplyFree=true`、活跃者才可移动；`works/tfb/rules/operations.gd::partisan_disruption` 补给损失改为整 SP 向下取整（1 SP=4T，`floori(tokens/16.0)`，返回 `spLost` 与 `tokensLost=spLost*4`）；`works/tfb/rules/terrain.gd::movement_cost(..., partisan)` 使游击队忽略 Primary/Secondary Road 与铁路收益，仅保留 Track/Partisan Track。
  - `works/tfb/runtime/match.gd`：游击队恒 Trace/Combat Supply、Disruptive ZOC（六邻格 Hills/Light Woods/Heavy Woods/Woods Major/Woods Minor/Swamp，被 Village/City/Road(非 Track)/Axis 单位或 EZOC 抵消）使轴军进格 +1 MP 并阻断其补给 Trace；3.7d Axis Security/Police 攻击游击队 +3 DRM 且免攻方 SP；后方 Security/Police 距最近非游击队苏军战斗单位 >5 格时恒 Trace；活跃游击队可在任意移动阶段回池吸收相邻有步损的苏联步兵师 1 步并锁定该师本移动阶段移动；未激活游击队被 Axis 进入时立即位移 2 格；Partisan Track 默认存量上限 2（可由 `runtime.partisanTrackLimit` 覆盖）；小径铺设/移除更新 `trackTargets`，CLEANUP 保留同方标记。
  - 共享层保持作品无关：`scripts/rules/series/actions/combat_actions.gd` 增加 `attackSupplyFree`、`combatModifier` 回调与 `defenseCost==0` 免守方补给；`combat_supply.gd` 支持 `combatSupplyFree` / `free_ids` 免攻击与防守补给；`supply_actions.gd` 支持 `alwaysInTrace`；`ground_movement.gd` 支持 `board.entryRefusal(state, unit, hex)` 禁止特定单位进入特定格；`overrun_actions.gd` 与 `combat_actions.gd` 支持 `overrunRefusal(unit, target)` 过滤/拒绝突袭。
  - 新增 `works/tfb/rules/rear_area.gd`（§2.4h）：`is_rear_area` 识别 Reserve/Training/Security/Police/Replacement/Koruck/Ersatz/Border 及匈牙利、立陶宛轴方单位（排除 Reserve Corps 军部），`attack_capable` 按标准化 `factors` 与模式效果判定，`entry_refusal` 阻止主动移动到苏军可攻击战斗单位相邻格，`overrun_refusal` 禁止参与突袭但保留攻击/推进/撤退。`match.gd` 在 `_board` 注入 `entryRefusal` 并在 `_standard_context` 注入 `overrunRefusal`。
  - `works/tfb/view/match_ui.gd`：游击队面板补“补员”行与“吸收”按钮；共享 UI 未引入游击队/作品名，作品层只消费 `view.standardOptions.partisanActions`。
  - 用例：`tfb_rules_cases.gd` 55/55（新增 `RearArea` 9 条断言）；`series_action_planners_cases.gd` 689/689（新增 `attackSupplyFree`/`combatModifier`/`overrunRefusal` 与免攻方补给扣款断言）；`series_runtime_cases.gd` 296/296（新增 `_tfb_partisan_rules_ext` 与 `_tfb_rear_area_rules`，覆盖真实剧本 05 警察团与苏军 106 师相邻格、`move-ground` 拒绝、突袭拒绝、游击队回池重建与位移等）；`series_match_cases.gd` 1371/1371；`crimea_operations_cases.gd` 34/34。文档同步：`works/tfb/README.md` 更新 §3.7/§2.4h 已接入与剩余项，`works/crimea/README.md` 明确规则模块已实现但 03 回合/UI 尚未接线。
  - 仍未接入（诚实遗留）：TFB 游击队经 Reinforcement Chart/Special Event 的接收/激活流程（04/06 锁定剧本）、2.5a/b 匈牙利/立陶宛地理限制、供油付款、逐回合随机事件、TFB 01 初始德轨段与第 3 航空集团军 HQ UI、Partisan Track 精确算子存量；克里米亚港口容量/海运容量/修复/渡轮/护航/登陆/特殊单位尚未接入 03 回合驱动与作品层 UI，其他剧本与联动仍待扩展；第三冬九剧本实盘验收与 02/03 自由初设 UI 点击验收仍未运行（未经用户授意不跑 `ai-selfplay`）。'
- 2026-12-23：克里米亚 03 专规运行期与作品层接线（空军/整备/海岸 DRM/铁路端点）：
  - 共享 L1 去作品化钩子：`air_mission_actions.gd` 天气读取兼容 `weather.flight`；`air_refit_actions.gd::plan_base` 支持 `context.airRefitFree(base_hex)` 免 1T（日志“免费”）；`combat_actions.gd::roll` 新增 `options` 参数并写入 `setup.options`，`combatModifier` 可返回整数或 `{drm, stateSets}` / `{error}`；`standard_phase_actions.gd::_roll` 透传 `action.options`。共享 UI `series_match.gd` 新增 `roll_action_extras(kind, context)`（`combat_roll_extras(context)` 为战斗调用包装）与 `overrun_roll_action(entry, view)`，仅向作品插件透传掷骰类型与目标上下文，不含作品名/专规词。
  - 克里米亚 `runtime/match.gd`：`_standard_context` 注入 `airRefitFree`、`missionRefusal`、`combatModifier`；`missionRefusal` 按 `Command.air_refusal` 补齐 era/date/phasing/airWeather/isGerman/aircraftType/distanceFromBase/regroupingAircraft/targetKind/groundCargo；`airRefitFree` 以 meta `air_refit_outside_boundary=free` + 场景边界外判 `_outside_ground_bounds`；`_combat_modifier` 实现剧本 03 海岸炮击支援（仅轴心、守方海岸格、排除 Kerch 半岛北岸、第 1 回合 +2 / 第 2 回合起 +1、每局一次并写 `axisCoastalDrmUsed`）；`open()` 初始化 `railhead`（meta.railhead），新增 `advance-railhead` 移动阶段命令每回合向 Kerch 推进一步且新格不得邻近苏军战斗单位。
  - 克里米亚 L3/L2：`view/match_ui.gd::fill` 在战斗预览处按场景 meta 显示“海岸炮击支援 +N DRM”复选框，经 `roll_action_extras(kind, context)` 把 `options.useCoastalDrm` 交给共享掷骰；铁路端点行显示当前格并提供移动阶段“推进一格”按钮。`view/series_projection.gd` 的铁路运力/跨越模块显示动态铁路端点与海岸炮击支援状态。
  - 用例与门禁：`series_runtime_cases.gd` 新增 `_crimea_03_special_rules`（边界外免费整备、海岸格判定、北岸拒绝、+2/+1 DRM 与一次性、早期苏军战斗阶段飞行拒绝、铁路端点推进及每回合一次），316/316；`crimea_rules_cases` 82/82、`crimea_operations_cases` 34/34、`series_runtime_cases` 316/316 通过；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-scenarios`、`check-actions`、`check-master-discipline` 通过。`check-judgements` 长跑未等待完成。
  - 2026-12-23 修正：`combat_actions.gd` 的 `preview`/`choose_terrain` 统一按 `defenseCost == 0` 归一化已补给并同步 `defenseSupplyFactor`，避免 TFB 免费战斗补给守方在地形选择预览中被折半；`series_action_planners_cases` 补回归（702/702），`series_runtime_cases` 316/316，`check-actions`、`check-series-ui` 通过。

- 2026-12-23：克里米亚刻赤渡轮接入 03 回合驱动与 L2/L3 UI（#134 续切片）：
  - `works/crimea/runtime/match.gd`：预载 `rules/kerch.gd`；`open()` 初始化 `kerchLedger`，每回合结束按新回合重置台账；新增 `ferry-move` 命令（仅移动阶段、本方单位、`Kerch.ferry` 校验端点/模式/苏方方面军 HQ/每航线 2 单位名额，端点被敌战斗单位占据或未抵消敌方 ZOC 时拒绝），成功后写回台账、移动单位到对岸并把单位记入 `spent` 停止本阶段移动。
  - `works/crimea/view/match_ui.gd`：移动阶段在渡轮端点有可用且移动模式的己方单位时显示“刻赤渡轮 45.10/44.09 名额”行、单位→对岸下拉与“渡运”按钮，只发 `ferry-move` 不判规则；`works/crimea/view/series_projection.gd` 的跨越模块追加刻赤渡轮本回合两条航线单位名额投影。
  - 用例与门禁：`tests/cases/series_runtime_cases.gd` 新增 `_crimea_03_ferry`（塔曼→刻赤/卡梅什布伦、渡后停移、战斗模式拒绝、刻赤返塔曼共用航线名额、单航线超过 2 单位报 `crimea:kerch-unit-cap`），`series_runtime_cases` 326/326；`crimea_rules_cases` 82/82、`crimea_operations_cases` 34/34、`tfb_rules_cases` 56/56、`series_l2_eastern_works_cases` 73/73、`series_l2_ui_cases` 59/59 通过；`check-series-ui`、`check-work-ui`、`check-actions`、`check-entry-gate`、`check-scenarios` 通过。
  - 仍未接入（诚实遗留）：克里米亚港口容量/海运容量/修复/护航/登陆/特殊单位仍未接入 03 回合驱动与作品层 UI；`_supply_network` 仍把全部 on-map 格作为本方控制（控制权模型未建）；TFB 04/06 游击队接收/激活、2.5a/b 地理限制、供油付款、逐回合随机事件、TFB 01 初始德轨段与第 3 航空集团军 HQ UI、Partisan Track 精确算子存量；第三冬九剧本实盘验收与 02/03 自由初设 UI 点击验收未运行。

- 2026-12-23：试跑剧本专规范围核对与收口（接上条）：
  - 克里米亚 03：逐条对照 Playbook p5–p6，03 适用专规为场景边界、轴心首移动段免供油、无增援/补员/额外 SP/重建、场景外空军免费整备、海岸炮击支援 +2/+1 DRM（每局一次且排除北岸）、胜利判定（决定性/重大/苏军胜）、铁路端点每回合向 Kerch 推进一格且不邻接苏军战斗单位、20.0 拆分池、F34.09 轨道换轨与刻赤渡轮，均已接入 03 回合驱动并有回归断言。Rail/Sea Cap 在 03 无增援与补员条件下不产生实际扣减，已由 L2 模块显示 meta 值；港口容量/修复、海运/护航/登陆、特殊单位属于 1943–44 剧本（04–07）的规则模块，不在 03 接线范围。`works/crimea/README.md` 同步改为上述准确口径。
  - TFB 05：适用专规为初设无放回抽取与六枚活跃游击队、§3.7 游击队移动/破坏/小径/回池补员/Combat Supply/Disruptive ZOC/Security-Police +3 DRM 与免攻方 SP、§2.4h 后方区域邻接限制与禁突袭、Partisan Track 存量上限、每回合轴心 2 SP 与 Alert 抽取及 Alert 消灭回池、§5.0 终局计分，均已接入并有回归。游击队经 Reinforcement Chart/Special Event 的接收与激活、2.5a/b 地方单位地理限制完整地图区判定、Jansen 编队 1T 加油、逐回合随机事件属于锁定剧本 01/04/06 或战役层，不在 05 接线范围。`works/tfb/README.md` 同步。
  - 第三冬九剧本：以无头链路回归完成 01–09 开局/初设/回合链与 UI 验收（`scenario_open_smoke_cases` 84/84、`scenario_registry_cases` 73/73、`scenario_turn_chain_cases` 46/46、`third_winter_scenario1_wiring_cases` 46/46、`scenario_01_rules_cases` 37/37、`scenario_02_work_cases` 70/70、`scenario_03_work_cases` 47/47、`scenario_04_work_cases` 60/60、`scenario_05_work_cases` 61/61、`scenario_06_work_cases` 78/78、`scenario_07_work_cases` 116/116、`scenario_08_rules_cases` 62/62、`scenario_09_work_cases` 182/182、`series_ui_cases` 218/218）；未启动内置 AI 自对打。02/03 自由初设由作品层 `scenario_02_work_cases` / `scenario_03_work_cases` 覆盖初设选择与落位逻辑，无头环境下未做鼠标点击截图验收。
  - 本轮定向复跑：`series_runtime_cases` 327/327（新增海岸炮击支援须有敌方守方守卫与断言）、`series_action_planners_cases` 702/702；`tfb_opening_cases` 49/49、`tfb_rules_cases` 56/56、`crimea_data_cases` 61/61、`crimea_rules_cases` 82/82、`crimea_operations_cases` 34/34、`series_l2_ui_cases` 59/59、`series_l2_ui_render_cases` 16/16、`series_l2_eastern_works_cases` 73/73、`works_catalog_cases` 31/31、`series_match_cases` 1371/1371。门禁 `check-series-ui.ps1`（12 个共享 UI 文件）、`check-work-ui.ps1`（35 个作品视图文件）、`check-entry-gate.ps1`、`check-actions.ps1`（22 个规划器）、`check-scenarios.ps1` 全通过。工作树改动尚未提交（未收到“推送”指令）。

- 2026-12-23：克里米亚 03 渡轮与海岸 DRM 三条 review 问题收口：
  - 渡后停移：`works/crimea/runtime/match.gd::_ferry_move` 在成功渡运后同时写入共享 `groundActivity.spent[unitId]`（并在缺省时把 `state.turn` 补进 cursor，保证 `GroundActivity` 同阶段账本一致），共享 `GroundMovement.available` / `Adapter.plan_movement` / `move-ground` 均拒绝再次普通移动；原 `state.spent` 保留供整回合 UI 过滤。
  - 渡轮航线 EZOC 风险：`works/crimea/rules/kerch.gd` 新增 `ROUTE_HEXES` 与 `route_hexes(from,to)`（按地图印刷虚线逐格读图：塔曼—刻赤 `47.09, 46.09`；塔曼—卡梅什布伦 `47.09, 46.08, 45.09`，均不含端点格）。`match.gd::_ferry_move` 按共享 `Zoc.enemy_zoc` + `Zoc.unnegated` 判定航线中间格是否处于未抵消 EZOC，经 `Kerch.ferry` 的 `lineEnemyZoc/riskRoll` 触发 1D6；4–6 调用 `Kerch.line_loss` 造成 1 步损失，一步单位按共享步损口径入 `deadPile` 并从盘面移除，航线名额与渡运结果仍记账。
  - 移动阶段突袭海岸 DRM：共享 UI `series_match.gd` 把 `combat_roll_extras()` 泛化为 `roll_action_extras(kind, context)`，`_roll_context` 只透传 kind/hex/ids/phase/actor/scenarioId/turn，新增 `overrun_roll_action(entry, view)` 把作品层声明合并到 `overrun-roll`；作品插件钩子改名为 `roll_action_extras(kind, context)`。克里米亚 `view/match_ui.gd::_fill_coastal_drm` 在移动阶段存在海岸突袭候选时也显示“海岸炮击支援 +N DRM”复选框；`roll_action_extras` 只在 `overrun` + 移动阶段 + 海岸目标时返回 `options.useCoastalDrm`，战斗掷骰继续复用同一钩子；共享层不含作品名与专规词。
  - 用例：`series_runtime_cases.gd` 新增 `_crimea_03_ferry_risk`（EZOC 高骰损步、低骰无损、一步单位入 deadPile、渡后 `plan_movement` 拒绝）并补 `_crimea_03_ferry` 停移与无 EZOC 不掷骰断言；`crimea_rules_cases.gd` 增加双向 `route_hexes` 断言；`series_match_cases.gd` 新增移动阶段海岸突袭复选框与 `overrun_roll_action` 合并声明测试。验证：`crimea_rules_cases` 83/83、`series_runtime_cases` 419/419、`series_match_cases` 1796/1796；`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-actions`、`check-scenarios` 通过。

- 2026-12-23：TFB §3.7a 未激活游击队位移落点与克里米亚控制权模型收口：
  - TFB：`works/tfb/rules/partisans.gd` 新增 `is_deployable_terrain`（Light Woods / Heavy Woods / Swamp 主地形）、`hex_has_road_or_rail`（任一邻边含非 Track 道路或铁路即非法；Track/Trail 按 §3.7c Roads/Trails 区分可用）与 `displacement_legal`（排除轴军格、EZOC、非部署地形及带路/铁的格）；`works/tfb/runtime/match.gd::_displace_inactive_partisans` 只在距离恰好 2 格的合法格中取首个落点，删除原先“找不到合法格就退而选任意非轴军格”的非法回退，无合法落点时游击队保持原位。
  - 克里米亚：`works/crimea/runtime/match.gd` 预载共享 `scripts/rules/series/hex_control.gd`，`open()` 用剧本初设中的可攻击地面单位最近距离推导写入 `state.control`（覆盖全部 68 个可卸车节点；支持 `runtime.initialControl.axis/soviet` 显式覆盖），`_detrainable_hex` 统一城市等级格与 F7.34；`_supply_network` 只收集本方控制且在地图上的格作为 controlled，不再把全部 on-map 格当作本方控制；`_ferry_move` 落地后调用 `_claim_detrainable`，普通移动经共享 `GroundMove.plan_move` 在可卸车格写控制，仅 `attackCapable` 单位触发换手。
  - 用例：`series_runtime_cases.gd` 新增 `_crimea_control`（68 个可卸车节点全有归属、补给网络按方过滤、普通移动进入 F45.10 与渡轮进入 F44.09 均换控制且旧控制方网络排除）并补 TFB §3.7a 位移落点合法性与“最近候选不合法继续寻找合法林/沼”夹具断言；`tfb_rules_cases.gd` 新增 `_partisan_deployment`（林/沼合法、Open/带路铁/轴军/EZOC 非法、仅含 Track/Trail 的林地/沼泽仍合法）。定向验证 `series_runtime_cases` 348/348、`tfb_rules_cases` 60/60。
  - 口径备注：03 初始控制按印刷初设单位距离自动推导，未手写历史包围圈格表；如后续剧本需要，可在对应 `runtime.json` 写 `initialControl.axis/soviet` 覆盖。克里米亚 `_supply_network` 旧“全部 on-map 格均本方控制”占位已在第 372 行历史记录后由本条收口。

- 2026-12-23：TFB §3.7a 位移落点 Track/Trail 口径修正（review）：
  - `works/tfb/rules/partisans.gd::hex_has_road_or_rail` 不再把 `road_subclass == "Track"` 当作 §3.7a 的 road line：`rail_present` 仍非法，`road_present` 仅非 Track 道路非法；与 §3.7c “Roads（Track/Trail 可用）”及 `terrain.gd` 的 Trails 口径一致。
  - `tests/cases/tfb_rules_cases.gd::_partisan_deployment` 增加仅含 Track/Trail 的林地/沼泽合法断言；同步 `works/tfb/README.md` 与方案记录。定向验证 `tfb_rules_cases`、`series_runtime_cases` 通过。

- 2026-12-23：TFB §13.3h 控制权模型收口（含通规 §3.2 战斗单位口径修正）：
  - `works/tfb/runtime/match.gd`：预载共享 `hex_control.gd` 与 `ground_move_actions.gd` 的换手路径接通；`open()` 按初设地面战斗单位（§3.2：含 HQ 与炮兵，`combat=true`，非战斗单位不算）最近距离写入 `state.control`（可卸车格=本作 Village/Minor City/Major City 与方面军 HQ 所在格，支持 `runtime.initialControl` 显式覆盖）；`_supply_network` 只收集本方控制的在盘可卸车格作为 `controlled`，铁路追溯不再无条件放行全部 on-map 格；共享 `GroundMove` 的 `settlement` 路径与作品层 `_claim_occupied_detrainable` 在普通移动/推进/撤退/增援等动作后为占据可卸车格的地面战斗单位换控制。
  - `scripts/rules/series/actions/ground_move_actions.gd`：普通移动经过居民点/可卸车格写控制由 `attackCapable` 改为 `combat`（缺失时兼容旧字段），使无攻击力的 HQ/炮兵等地面战斗单位也按 §13.3h 触发换手；`works/crimea/runtime/match.gd` 的 `_controlling_units` 与 `_claim_detrainable` 同步改为 `combat`。
  - `works/tfb/scenarios/05-partisan-army/runtime.json`：`initialControl.axis` 显式补 `C37.18`（初设前沿相邻轴心 37.17，避免自动推导平局留空），05 开局 10 个可卸车节点全部有归属。
  - 用例：`series_runtime_cases.gd` 新增 `_tfb_control`（10 个可卸车节点全有归属、C31.21/C41.17/C37.18 轴心与 C48.18 苏方、双方补给网络只认本方控制节点、苏方地面战斗单位由 C37.19 进入 C37.18 后换手且轴方网络排除该节点）；`series_action_planners_cases.gd` 新增 HQ/炮兵类战斗单位经过居民点换控制断言；同步 `works/tfb/README.md`。定向验证 `series_runtime_cases`、`tfb_rules_cases`、`tfb_opening_cases`、`series_l2_eastern_works_cases`、`series_match_cases`、`series_action_planners_cases` 通过。

- 2026-12-23：TFB/克里米亚 DG HQ 补给口径修正（通规 §13.1a）：
  - `works/tfb/runtime/match.gd`：`_supply_context` 不再按 `disorganized` 过滤普通 HQ 与方面军 HQ；删除 `_legal_reinforcement_hqs` 中“临时复制状态去 DG”补丁，DG 的 HQ 直接按正常补给网络判定投送、指挥半径与增援/SP 落点。
  - `works/crimea/runtime/match.gd`：`_supply_network` 的 HQ 列表不再按 `disorganized` 过滤，DG HQ 照常按模式射程投送。
  - 用例：`series_runtime_cases.gd` 的 `_tfb_control`/`_crimea_control` 补“DG 后 HQ 仍在补给网络 `_headquarters` 中且 TFB 增援落点仍合法”断言；调整原断补堆付款夹具为把两个集团军 HQ 移出地图（而非置 DG）以制造断补；同步两作 README。定向验证 `series_runtime_cases` 359/359、`tfb_opening_cases` 49/49，其余东线模块回归通过。

- 2026-12-23：TFB §13.3h 控制权 review 修补（共享补给线网与共享进格路径）：
  - `scripts/rules/series/supply_network.gd`：`connect_sources()` 对配置补给源改用 `_rail_node()`，配置源若本身是可卸车格须处于本方控制；`_grow_line_network()` 沿铁路边扩张时要求起讫节点均通过 `_rail_node()`，不再沿铁路绕过敌方控制的可卸车格，公路边保持原逻辑；`trace_cost()` 同步拦截经铁路边进入/穿过未控可卸车格的 5 MP 追溯路径（同格边可走公路则保留）。
  - `scripts/rules/series/actions/movement_actions.gd`：`_arrive_in_work()` 在 `attackCapable` 早退前按 §3.2 `combat` 口径（缺失时回退 `attackCapable`）写入控制权，覆盖无攻击力的 HQ/炮兵经撤退或推进进入可卸车格的换手；非战斗单位仍不写控制，攻击单位专属的夺取与基地逻辑不变。
  - 用例：`series_supply_network_cases.gd` 新增 §13.3h 铁路扩张受阻/本方控制恢复/5 MP 铁路追溯路径受阻/未控可卸车格不可作配置源/公路保留断言；`series_action_planners_cases.gd` 的交互撤退改用 `attackCapable=false` 守方并断言 C 格换控制，另补非战斗单位进格不写控制断言。定向验证 `series_supply_network_cases` 23/23、`series_action_planners_cases` 705/705、`series_runtime_cases`、`tfb_*`、`crimea_*` 与仓库门禁通过。

- 2026-12-23：TFB §2.5a/b 地方单位地理限制接线（东线后续切片）：
  - 新增 `works/tfb/rules/allies.gd`：按 TFB 原图图幅/列/行判定限制区——C/D 图行号 >27（第 27 行以北）与 D 图第聂伯河（D11.27→D7.1）以东，缓存整图集合；支持独立 TFB 板与 A/B 属于第三冬的联动拼接板（读取 `sources` 中的 `tfb` 地址）。提供匈牙利/立陶宛单位识别、`placement_refusal`、`entry_refusal`、立陶宛激活持久台账（苏军进入边境团初设格 5 格内激活该团；进入 Vilnius（A35.22）5 格内全体激活）以及匈牙利空军基地/任务格限制区判定（后续 review 已修正为基地与任务格均在限制区内，见下方 2026-12-23 条目）。
  - `works/tfb/runtime/match.gd`：`open()` 初始化立陶宛初设格与激活台账并校验初设匈牙利地面单位不在限制区；`_board().entryRefusal` 在 §2.4h 后方区域判定前接入 §2.5b 限制区/任意苏军战斗单位邻接与 §2.5a 未激活边境团禁移；`apply()` 成功后刷新立陶宛激活（状态持久，苏军离开不回退）；`_standard_context().missionRefusal` 注入匈牙利飞机的 `nation/baseInRestrictionArea/targetInRestrictionArea`，经既有 `Operations.mission_refusal` 返回 `tfb:hungarian-air`。
  - 用例：`tfb_rules_cases.gd` 新增 `_allied_restrictions`（C/D 限制区边界、匈牙利识别/落位拒绝、立陶宛单团 5 格激活持久化与 Vilnius 全体激活）；`series_runtime_cases.gd` 新增 `_tfb_allied_restrictions`（真实 05 夹具验证匈牙利单位不得邻接非攻击型苏军 HQ、不得进入限制区、`move-ground` 拒绝、立陶宛未激活/激活移动对比、匈牙利飞机基地/任务格限制区判定（后续修正））。定向验证 `tfb_opening_cases` 49/49、`tfb_rules_cases` 70/70、`series_runtime_cases` 442/442、`series_action_planners_cases` 705/705 全通过。
  - 诚实遗留：§2.5b “匈牙利 HQ can rebuild and supply only Hungarian units” 的补给限制已由后续切片接入共享补给网络；其余 05 之外锁定剧本专规项（04/06 游击队接收/激活、Jansen 1T 加油、逐回合随机事件、TFB 01 初始德轨段与第 3 航空集团军 HQ UI、Partisan Track 精确算子存量）保持原状态。

- 2026-12-23：TFB §2.5b 第聂伯河限制区改按真实地形格边判定（review 修正）：
  - `works/tfb/rules/allies.gd`：`_dnepr_east_bank()` 先在图边数据中取 D 图内含 `D11.27|D12.27` 的 `river_class == "major"` 连通河道格边组，再从 `D12.27` 对 D 图格做不跨越这些河边的洪泛得到东岸集合；独立 TFB 板与 `tfb-ttw` 联动板均按 `sources` 中的 TFB 地址工作。移除中心点直线弦、叉积与定向辅助函数，修正 `D11.26`/`D8.1` 等西岸格误判限制区、`D9.20`/`D10.20` 等东岸格漏判限制区的问题。
  - 用例：`tfb_rules_cases.gd` 增加上述两岸代表格断言、匈牙利地面落位拒绝及 `tfb-ttw` 联动板同一限制区断言。定向验证 `tfb_rules_cases` 74/74、`tfb_opening_cases` 49/49、`series_runtime_cases` 与 `series_action_planners_cases` 无失败，六项仓库门禁与 `git diff --check` 通过。

- 2026-12-23：TFB §2.3e/§2.5b 匈牙利 HQ 补给国籍过滤接线（东线后续切片）：
  - 共享层：`scripts/rules/series/supply_network.gd` 增加可选通用过滤回调 `hqUnitAllowed(hq, unit)`，`trace/has_trace/can_use_dump/can_use_dump_via/in_throw_range` 均支持携带单位过滤；无回调或空单位时保持既有通规行为。`scripts/rules/series/actions/supply_network_actions.gd` 传递该回调；`scripts/rules/series/actions/supply_actions.gd` 在 `plan_open/forage_options/assess/plan_eat/groups/plan_close` 按单位判断追溯与投送，混合堆叠只把真正断补的单位列入待处理组，`plan_close` 按单位标记 `outOfSupply`；`plan_eat` 与 `plan_close` 逐单位补查 `alwaysInTrace`，恒追溯单位不会被误判为无补给或允许吃地图。
  - 作品层：`works/tfb/rules/logistics.gd::hq_may_supply` 兼容算子国籍代码 `Ge`/`Hun`，匈牙利 HQ 只允许匈牙利单位，其余 HQ 不额外限制；`works/tfb/runtime/match.gd` 在 `_supply_context` 注入 `hqUnitAllowed`（按 HQ 与目标单位定义 `nation` 调用规则层），`_payment_sources` 调用 `can_use_dump` 时传入目标单位。
  - 用例：`tfb_rules_cases.gd` 增加 `Logistics.hq_may_supply` 四组国籍断言；`series_runtime_cases.gd` 新增 `_tfb_hungarian_hq_supply`（真实 05 地图 C37.22 匈牙利 HQ、C36.20 目标格：匈牙利单位可 trace/投送/由 C37.23 补给堆付款，德军单位均被拒绝；共享补给 `SupplyActions.groups` 混合堆只列德军单位、纯匈牙利堆不再生成待处理组，`plan_close` 按单位判定断补时匈牙利单位不断补、德军单位断补；`series_action_planners_cases.gd` 新增混合堆中 `alwaysInTrace` 单位收口不断补、普通断补单位仍断补及恒追溯单位不得吃地图断言）。定向验证 `series_supply_network_cases` 23/23、`series_action_planners_cases` 709/732、`series_combat_supply_cases` 9/741、`dnieper_supply_phase_cases`、`dnieper_supply_cases`、`ttw_supply_cases`、`third_winter_supply_source_cases`、`third_winter_front_hq_supply_cases`、`tfb_rules_cases` 75/970、`tfb_opening_cases` 49/1019、`series_runtime_cases` 379/379、`series_match_cases` 1377/2396、`crimea_operations_cases` 34/2430 无失败，六项仓库门禁与 `git diff --check` 通过。
  - 说明：规则层 `Reinforcements.rebuild` 仍由调用方提供 `nationalityMatchesHq` facts 判定；TFB 05 运行期目前仅建立轴心 SP/Alert 增援，尚无普通轴心单位重建入口，故未另造运行期重建动作。

- 2026-12-23：TFB 4.2 Jansen 编队加油（可选规则，东线后续切片）：
  - 会话/预游戏层：`works/tfb/data/pregame.json` 增加 `4.2` 可选条目（由共享剧本选择页通用渲染）；`scripts/session/series_session.gd::open` 增加可选规则数组透传，`scripts/view/series_match.gd` 把玩家勾选的 `optionalRules` 一并传入会话；`works/tfb/runtime/opening.gd::create` 与 `match.gd::open` 接收并只保留 TFB 认可的 `4.2` 写入 `state.optionalRules`；`works/crimea/runtime/match.gd::open` 同步可选参数保持适配器签名一致。
  - TFB 规则/运行层：新增 `works/tfb/rules/jansen_fuel.gd`，按 4.2 原文判定可选开关、本方移动阶段窗口（非反应/进击）、战斗面成员、编队成员敌相邻格排除、阶段戳记与每格 1 MP 下限；`works/tfb/runtime/match.gd` 在开局与增援算子落盘时写入 `formation`，`_jansen_options` 复用共享补给网列出可达补给站，新增 `fuel-formation-jansen` 动作只扣 1T 并仅给安全且可在该源拖取/投送的成员记油，`_board` 对受油成员禁止进入敌相邻格并施加道路 1 MP 下限；可选规则未勾选时命令拒绝且不产生任何 Jansen 选项。
  - TFB UI：`works/tfb/view/match_ui.gd` 在移动阶段渲染 `jansenFuel` 选项行并发送 `fuel-formation-jansen`；共享 `series_match.gd` 不增加作品条件分支。
  - 用例：`tfb_rules_cases.gd` 增加开关/窗口/成员筛选/敌补给站与空军基地相邻断言；`series_runtime_cases.gd` 新增 `_tfb_jansen`（默认关闭、勾选 4.2 开局、真实 05 移动阶段 6.Gd Cav 留一枚邻敌成员并移动其余至后方、补给站 1T 付款、邻敌成员不被加油、二次加油拒绝、敌相邻格进入拒绝、道路半 MP 对照边升为 1 MP）。定向验证 `tfb_rules_cases` 81/81、`tfb_opening_cases` 49/130、`series_runtime_cases` 395/525、`series_match_cases` 1377/1902、`series_supply_network_cases` 23/23、`series_action_planners_cases` 709/732、`series_combat_supply_cases` 9/741 及 dnieper/ttw/third-winter/crimea 相关补给回归共 929/929 无失败，六项仓库门禁与 `git diff --check` 通过。

- 2026-12-23：Jansen 整编队加油上收通规可选 + TFB 三处规则修正（review 修正）：
  - 通规层：新增 `scripts/rules/series/jansen_fuel.gd`（作品/剧本中立，兼容 `opening.units` 与 `units`、`supplyDumps` 与 `dumps`、棋盘/地图邻格数据及旧 `optionalRules=["4.2"]`），并在 `scripts/rules/series/ruleset.gd::OPTIONS` 登记 `jansenFuel`（通规可选 4.2）；`SeriesSession.series_options_from_rules` 与 `native_bridge._apply_start_options` 对东线各作统一映射 `4.2 -> jansenFuel`；三作 `pregame.json` 均提供该通规条目，TFB/第三冬删除各自重复的 `rules/jansen_fuel.gd`，TTW/08/共享 UI 全部引用通规模块。共享 `series_match.gd` 新增通规 Jansen 控件，移除 TFB 作品层控件。
  - 规则修正 1（油戳过期）：`Fuel.needs_fuel(unit, side, state)` 支持按 `fueledPhase` 判阶段有效性，`FuelActions.plan_fuel_unit` 写入阶段戳；`Fuel.clear_expired_phase_fuel` 在 `StandardPhaseState`、`ground_movement.finish`、`supply_phase_state.finish` 的阶段交接处清除过期单枚/编队油戳，保留无戳批量油（12.5c-A/B），避免用 Jansen/单枚油后下一阶段永久免油。
  - 规则修正 2（匈牙利空军限制区方向）：`works/tfb/rules/allies.gd::hungarian_air_facts` 与 `operations.gd` 改为基地与任务格**均须在限制区内**（巡逻区可越出，整备/拦截例外），对应 TFB §2.5b 原文；同步测试与 README。
  - 规则修正 3（匈牙利 HQ 补给限制绕过）：共享 `FuelActions._can_use_source` 增加可选带单位回调 `canUseSourceForUnit(side, unit_hex, source_hex, unit)`（保留旧三参 `canUseSource` 兼容其他作品）；TFB `_standard_context` 注入带单位身份的 `can_use_dump` 付款判定，`_legal_reinforcement_hqs` 调用 `has_trace(hex, "wheel", unit)`，阻止德军经匈牙利 HQ/补给站支付 `fuel-unit` 或被列为合法增援落点。
  - 会话旧档兼容：`scripts/session/native_store.gd::LEGACY_SERIES_RULES` 的默认通规选项补上 `jansenFuel: false`，使旧信封迁移与本局默认通规快照继续一致（`save_resume_cases` 89/89）。
  - 用例与验证：更新匈牙利空军限制区与 Jansen 共用模块断言，新增油戳阶段交接清除、通规燃料付款单位过滤回归；东线定向回归 2875/2875、`save_resume_cases` 89/89、`opening_data_cases`（带 08 数据包参数）25/25 通过；全量用例模块跑出 19362/19365，3 项中 1 项为 `opening_data_cases` 未传 08 参数（单独传参已 25/25），2 项为上述 `LEGACY_SERIES_RULES` 缺 `jansenFuel`（已修复并单独复验 89/89），其余用例模块无新增失败；各项仓库门禁与 `git diff --check` 通过。

- 2026-12-24：TFB 04「科韦利要塞」开放与收口（东线后续切片）：
  - 共享层：`scripts/rules/series/actions/hedgehog_actions.gd` 增加通用可选回调 `fortLocked(context)`（返回非空即拒绝并透出 code/message，当前无回调时保持通规原行为）与 `plan_work` 写回工事时保留附加字段（如 `garrison:true`），共享 UI 与 L1 规划器未写作品名/剧本号/专规词。
  - TFB 运行时：`works/tfb/runtime/match.gd` 接入 `_seed_hedgehogs`/`_apply_garrisons`/`_sweep_inactive_garrisons`/`_refresh_garrison_ready`/`_apply_activate_garrison`（守备队初始面朝下、任意苏军战斗单位同格即消灭、距城市任一格 2 格内可激活且允许轴心在苏方段激活）、`_place_pending_aircraft` 的 `@offmap` 图外基地分支（40 格距离与免费整备）、`standard_context` 的 `fortLocked`/`flakContext`（激活守备队 +2 Flak）/`combatOptionOverride`（激活守备队受击各选项按步损）/`airBoxDistance`；`_on_turn_end` 按日期刷新天气/飞行/冰面及方面军姿态计数，`_festung_kovel_facts` 输出 Kovel/Lutsk/Chelm、双线铁路控制与 Bug 河以西事实；`_apply_command` 支持 `activate-garrison` 轴心特判。
  - TFB 作品 UI：`works/tfb/view/match_ui.gd` 在初设待部署飞机行提供“图外基地”按钮；`works/tfb/view/series_projection.gd` 在工事模块投影未激活守备队及其“激活”按钮（仅对局中且满足 2 格条件可点）、已激活守备队条目，并本地修正 `can` 类型推断解析错误。
  - 目录与文档：`data/catalog/works.json` 将 `04-festung-kovel` 改为 `playable`/`scene` 并更新备注；`works/tfb/README.md` 同步 04 能力与剩余缺口（General 战役逐回合特殊事件仍属 01/06 范围）。
  - 用例与验证：`tests/cases/works_catalog_cases.gd` 将锁定数改为 11 并把 04 纳入可玩场景断言；`tests/cases/series_l2_eastern_works_cases.gd` 新增 05 未激活 Pinsk 守备队激活按钮、04 已激活 Pinsk 守备队与进攻姿态第 8 回合投影断言；`tests/cases/tfb_rules_cases.gd`、`tfb_opening_cases.gd` 已有 04 图外基地/锁工事/守备队激活与胜负断言。定向验证 `series_l2_eastern_works_cases` 84/84、`works_catalog_cases` 32/32、`tfb_rules_cases` 97/97、`tfb_opening_cases` 51/51，合计 264/264 通过；stderr 仅 Godot 退出时 1 条 ObjectDB 泄漏警告。
  - 诚实遗留：04 `_offmap_air` 投影仍按 side 汇总、离图盒↔地图基地转场命令未实现；`_front_posture` 仅按阶段+回合数给可点、姿态 DRM/免费防御补给尚未接战斗结算；04 逐回合特殊事件按 §1.9 短剧本不用，未实现。

- 2026-12-24：TFB §2.4e 战斗群（KG）标记链落地（TFB 作品层专规 + TFB L3 控件）：
  - 规则层：新增 `works/tfb/rules/kampfgruppe.gd`（TFB 作品层，不向共享层写作品名/专规词）。`initialize` 消费 `setup.markers.kg_markers`/`kg_marker_hex`，04 的 Gollw 落 C11.16；`capacity` 按印刷装甲数字（Gollw=2，Von Sauc/Von Chol=3）取“除首个连外 RE 合计上限”，连 RE 不计入；`is_eligible` 以 `front/back.ma_color`（黄/红→履带，黑→轮式，白→徒步）只收履带/轮式轴心单位、排除运输；`place`/`recall` 限定轴心移动阶段（池中标记、合法格、有合格单位且不超编，同回合放置不可立即回池）；`entry_refusal` 禁止 KG 格最后一名合格单位移出；`prune` 在合格单位全离开时立即回池；`roll_reaction` 每反应阶段一次 1D6、半值向下为可行动 KG 数；`claim` 每 KG 每反应阶段一次且配额内，认领同格全部合格单位本阶段释放预备并视为已加油；`mark_acted`/`can_supply`/`supply` 给实际移动或突袭过的任一 KG 标记格补给堆一次 +2T。
  - 运行时：`works/tfb/runtime/match.gd` 在 `open()` 初始化 KG；`_board(...).entryRefusal` 追加 KG 最后单位拒绝；`_apply_command` 拦截 `place/recall/roll/claim/place-kampfgruppe-supply`；`apply` 在反应阶段记录 KG 已行动并 `prune`；`standard_options` 追加 `kampfgruppe` 投影；`_complete_phase` 调 `Fuel.clear_expired_phase_fuel` 清除 KG 单阶段油戳。
  - TFB 作品 UI：`works/tfb/view/match_ui.gd` 在操作面板渲染 KG 行（池中选格放置、盘上认领/回池、反应阶段掷骰/选已行动 KG 放 2T），不写规则说明段落。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 新增 `_kampfgruppe` 用例；`tfb_rules_cases` 116/116、`tfb_opening_cases` 51/51、`series_l2_eastern_works_cases` 84/84、`series_l2_ui_cases` 59/59、`works_catalog_cases` 32/32 全部通过；探针 `E:\OCS\工作文件\probe_kg2.gd` 验证掷骰/认领/2T/清油戳。`Vorman (TTW)` 标记未从图像核对，代码暂按 3 待锁定剧本 06 接入时核对。

- 2026-12-24：TFB §3.3d 整编方面军覆盖单位效果接线（东线后续切片）：
  - 共享层通用能力：`scripts/rules/series/combat_supply.gd` 的 `defensive_supply_cost` 识别 `defenseSupplyFree`，`defense_options` 在整堆 `cost == 0` 时直接返回默认免费方案（旧作品无该字段保持原行为）；`scripts/rules/series/actions/combat_actions.gd` 在调用 `combatModifier` 回调前把 `attackerLead`/`defenderLead` 放进 setup 副本，旧回调忽略新增字段不受影响。共享层不写作品名/专规词/剧本号/地图。
  - TFB 运行层：`works/tfb/runtime/match.gd` 新增 `_front_boundary_hexes`（`runtime.frontBoundaryHexes` 为空按单方面军全盘面）、`_front_army_hqs`（界内且 `type == "Army"` 的集团军 HQ）、`_front_covered`（苏军位于界内且补给网络 `trace` 可经界内集团军 HQ 取得追溯；`selfContained` 已含 3.3a-E 的 10 格指挥半径口径）、`_combat_modifier`（覆盖守方主位 +1、覆盖攻方主位 −2，与游击队 Security/Police +3 累加）与 `_front_attack_supply_check`（整编姿态下苏军 `combat-roll`/`overrun-roll` 若含覆盖攻方，外部攻击补给合计每回合上限 8T=2 SP，`attackInternal` 不计）；`_standard_context` 给覆盖单位写 `regroupingCovered`/`defenseSupplyFree` 并令 `unitStats.canBarrage=false`；`_apply_command` 在标准动作成功后把本回合外部攻击补给记账到 `state.frontAttackSupply`，超额返回 `tfb:front-attack-supply`。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 新增 `_front_posture`（覆盖判定与边界清单、免费防御补给、禁炮击、AR +1/−2、8T 上限与内部库存、进攻姿态不套用）；`tfb_rules_cases` 126/126；共享与 TFB 回归 `series_combat_supply_cases`、`combat_cases`、`series_action_planners_cases`、`series_runtime_cases`、`series_l2_eastern_works_cases`、`series_l2_ui_cases`、`works_catalog_cases`、`tfb_opening_cases` 合计 1728/1728 通过。
  - 诚实遗留：§3.3c 整编姿态 Front HQ 的铁路移动（5 RE 轨运力/终点 15、5 格限制，`Command.front_move` 仅有纯规则函数，东线运行期尚无铁路运输动作入口；当前仅拦下普通地面移动）、§3.4 方面军炮兵轰炸标记（3.4a 就绪/目标/同连续格炮兵/免费/分师独立射击）以及轴心攻击整编覆盖守方时的战前 12-16 栏无移位免费炮击尚未接运行期；04 其余遗留（图外基地转场、04 印刷补给/补员/到达表、12.6f 编队锚点分组等）保持。

- 2026-12-24：TFB §3.3c 方面军姿态的移动与空军限制接线：
  - 剧本数据：`works/tfb/scenarios/04-festung-kovel/runtime.json`、`05-partisan-army/runtime.json` 写入 `postureDateLimit`（"1944-03-01"，供 `Command.posture` 按日期区分 1/2 个进攻姿态上限）及 `frontAirArmy`（"1st Air Army"，2nd Belo Front 配属航空集团军）；运行层不再写具体日期字面。
  - TFB 运行层：`works/tfb/runtime/match.gd` 新增 `_front_air_armies`；`_standard_context.missionRefusal` 在方面军整编姿态下对配属航空集团军（按空军算子定义名/ref 识别）的飞机写入 `regroupingAircraft=true`，由 `Operations.air_refusal` 拒绝 Fighter Sweep 与轰炸表任务（设施表目标 `targetKind="air-base"` 与独立机放行）；`_apply_command` 的 `move-ground` 行对方面军 HQ 拒绝进攻姿态任何移动（`tfb:front-hq-move`）并拒绝整编姿态的非铁路地面移动（`tfb:front-hq-rail`）。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 的 `_front_posture` 追加 3 条 expect（整编空军限制/设施表与独立机放行、进攻姿态放行、HQ 移动限制）；`tfb_rules_cases` 129/129，共享+TFB 回归 9 模块合计 1857/1857 通过；`check-master-discipline.ps1`、`check-scenarios.ps1`、`check-actions.ps1` 通过。

- 2026-12-24：TFB §3.4 方面军炮兵弹幕标记接入（作品专规规则 + 运行层 + TFB 作品 UI）：
  - 规则层：新增 `works/tfb/rules/front_barrage.gd`（TFB 作品层，不写共享层）。`initial_ledger` 按 `runtime.barrageMarker.available` 初始化；`placement_ok/placement_hexes/place` 限定苏军、移动阶段、方面军进攻姿态、标记就绪且未放置，目标格须邻接位于“配属且在方面军指挥半径内的集团军 HQ”投送范围内的苏军战斗单位；`validate_volley/volley` 校验战斗模式苏军炮兵、同格或连续相邻格、标记格及相邻格至多 3 个目标格且同格不重轰、每门炮兵每枚 RE 只轰一格；按 §1.6d 独立 RE 炮兵每次齐射耗 1 枚可用 RE（`usedRe` 记进度，耗尽才记入 `usedUnits`），强度按 `BarrageResolution.volley_strength` 计算，正常弹幕密度/地形/环形工事/观察员/战略修正适用，不扣补给；`spend` 在结束后把标记置为第 9 回合后的苏军增援阶段就绪。
  - 运行层：`works/tfb/runtime/match.gd` 在开局初始化 `state.frontBarrage`，`standard_options` 追加 `frontBarrage` 投影（可用/就绪/放置格/就绪回合/剩余炮兵与 RE/可轰目标格），`_apply_command` 接入 `front-barrage-place/volley/end`，移动阶段 `complete-phase` 自动回收已放置标记，进入苏军增援阶段调用 `FrontBarrage.refresh_ready`；`_spend` 与补给成本均为 0。04/05 `runtime.json` 按原剧本 “Barrage Markers: None available” 写 `barrageMarker.available=false`，状态保持禁用；合成状态可测正值路径。
  - 作品 UI：`works/tfb/view/series_projection.gd` 输出 `barrage` 投影与方面军徽标（`弹幕 <格>` / `弹幕就绪` / `弹幕第 N 回合就绪`）；`works/tfb/view/match_ui.gd` 新增 `fill_front_barrage_controls`（放置格选项、炮兵多选累加加入、目标格选项、弹幕与结束弹幕），只留极简控件与状态，不写规则说明段落。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 新增 `_front_barrage_marker`（04 默认禁用、定位方面军/集团军 HQ/炮兵、放置限制、无补给弹幕、同格防重、独立 RE 炮兵连续对两个目标格各射 1 枚 RE 并耗尽记已用、结束后第 10 回合苏军增援阶段就绪及 L3 选项投影）；`tfb_rules_cases` 140/140，`tfb_opening_cases`、`series_l2_ui_cases`、`series_l2_eastern_works_cases`、`works_catalog_cases` 合计 363/363；七项仓库门禁通过。
  - 诚实遗留：移动阶段未细分空军/海军弹幕环节，当前按移动阶段窗口放行；弹幕步损经共享 `BarrageActions.apply_code_to_work` 自动分配，未接入目标方手动选损；同格多炮兵在单次齐射内由 UI 多选累加支持，但每次齐射仍只允许一个目标格；§3.3c 整编姿态方面军 HQ 铁路移动、轴心攻击整编覆盖守方时的战前 12-16 栏无移位免费炮击仍在后续切片。

- 2026-12-24：TFB §3.3d-A 方面军 HQ 铁运与 §3.3c-B 战前免费炮击接线（作品专规规则 + 运行层 + 共享损失分配）：
  - §3.3d-A 方面军 HQ 铁路移动：`works/tfb/runtime/match.gd` 的 `_front_rail_*` 链校验整编/进攻姿态、5 RE 运力、终点距方面军 15 格/5 格限制与铁路连通，`standard_options.frontRail` 暴露合法选项，`_apply_command` 接入 `front-hq-rail-move`；`works/tfb/view/match_ui.gd` 仅渲染选项与按钮。
  - §3.3c-B 战前免费炮击：轴心 `combat-roll` / `overrun-roll` 目标格含整编覆盖苏军时，`_regrouping_barrage_work` 对每个攻方堆掷 2d6 取通规轰炸表 12-16 栏、无移位、不耗补给、不占用正常弹幕标记。步损不再自动扣步：共享 `BarrageActions.apply_code_to_work` 新增可选 `defer_losses`，产生 `lossRequired`；TFB 将各堆步损按 `pending` 队列交给轴心通过共享 `barrage-allocate` 窗口选损，逐堆分配后以 `regroupingBarrageResume` 恢复原战斗，恢复时不再重掷战前炮击；战斗预览 `ids` 在分配后同步为存活攻方，攻方全灭则跳过战斗并清预览。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 的 `_regrouping_covered_barrage` 校验 12-16 栏、不耗补给/不占标记、步损挂起不自动扣步、`combat-roll` 派发、`barrage-allocate` 分配及恢复战斗不重复炮击；`tfb_rules_cases` 162/162，连同 `series_barrage_cases`、`series_action_planners_cases`、`series_combat_supply_cases`、`series_l2_eastern_works_cases`、`tfb_opening_cases` 共 1073/1073 通过。
  - 遗留：§3.4 方面军炮兵弹幕每次齐射仍只允许一个目标格，其步损仍自动分配；移动阶段未细分空军/海军弹幕环节。

- 2026-12-24：克里米亚 04「捕鲟行动」独立对局入口接线（克里米亚作品层专规 + 共享对局入口）：
  - 运行配置：新增 `works/crimea/scenarios/04-sturgeon-catch/runtime.json`（`firstChooser` 空＝固定苏军先手，`groundBounds` 支持 `minCol/maxCol/minRow/maxRow` = 1/22/0/10，`axisFreeMovementFuel=false`，`extraSupplySources.soviet=["F10.04"]` 让苏军向塞瓦斯托波尔港追溯；04 不写死共享层）。
  - 运行时：`works/crimea/runtime/match.gd` 抽出 `_in_ground_bounds` 供 `_board`/`_standard_context`/`_outside_ground_bounds` 共用；新增 `_scenario_id`/`_sturgeon_captured`/`_finish_sturgeon`，`_settle_terminal` 按剧本分派：04 以轴心控制 F10.04/F11.05 两城市格判胜，按占领回合分档（≤6 决定性、7–8 边际、9–10 平局，`optionalReinforcementSets` 每套使档位与截止回合提前 1 回合），第 10 回合结束仍未占两城判苏军胜利；`_on_turn_end` 在每回合结束检查占领与截止回合；`_complete_phase` 增援阶段只在有实际到达块时要求结算，避免无到达表剧本卡在增援阶段；`_supply_sources` 读取 `extraSupplySources`。
  - 目录与文档：`data/catalog/works.json` 将 04 改为 `playable`/`scene` 并更新备注；`works/crimea/scenarios/registry.json` 04 `playable=true`；`works/crimea/README.md` 同步 04 能力与剩余缺口。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 新增 04 装配、边界、补给源、档位分档、可选增援提前两回合、苏军终局与 `_on_turn_end` 触发断言；`series_runtime_cases` 409/409、`crimea_data_cases` 61/61 合计 470/470 通过；探针 `E:\OCS\工作文件\probe_crimea04.gd` 验证 04 布设空军后从第 1 回合连续推进至第 10 回合末正常终局。
  - 诚实遗留：04 可选增援套件仅为胜利档位计数预留 `optionalReinforcementSets`，尚未接入套件实体与进场；逐回合补给/补员印表、随机事件、Odessa/图外航空里程/特殊算子细项仍未接；01/02/05/07 独立对局入口与 06 联动入口仍待接入。

- 2026-12-24：克里米亚 04「捕鲟行动」review 四条 finding 修正（按 Playbook p7–p8 原文）：
  - P1 初始补给落地：`works/crimea/runtime/match.gd` 在 `open()` 末调用 `_materialize_fixed_supply`；仅当 `pools.supply` 为空时，把初设 `Supply Point` 标记（含地图外盒）按印刷数量转为固定 dump（1 SP=4 tokens）：轴心 F18.08 5 SP、苏军 F10.04 5 SP、苏军 Novorossiysk Box 3 SP；对应标记从 `state.markers`/`state.offMap` 移除，不再自由放置。`works/crimea/scenarios/04-sturgeon-catch/runtime.json` 移除无用且会误导的 `initialSupplyPlacement`。`match_ui.board_model` 仍只画带 `hex` 的 dump（盒内 dump 仅用于 SP 统计与盒内显示），`_payment_sources` 不会把无 `hex` 的盒内 dump 用于地图支付（盒内单位支取同盒 dump 已按 §1.3a 于 2026-12-24 接入，见本节末）。
  - P2 可选增援档位方向：目标城市格与分档参数由 `works/crimea/scenarios/04-sturgeon-catch/runtime.json` 的 `captureVictory`（`cities`/`attacker`/`defender`/`decisiveByTurn`/`marginalByTurn`/`shiftPerSet`/`maxSets`）提供，运行层不写死剧本号（通过 `check-master-discipline` R7b）；`_optional_reinforcement_sets` 统一按 0–`maxSets` 夹取，`_on_turn_end` 截止回合 `total - sets * shiftPerSet` 与 `_finish_capture_victory` 的 `<= decisiveByTurn - sets * shiftPerSet`（决定性）/`<= marginalByTurn - sets * shiftPerSet`（边际）同向提前；每套可选增援使全部档位与截止回合提前 1 回合，不再出现“档位向后推、截止向前推”的自相矛盾。
  - P2 平局结果：`_finish_capture_victory` 在 `level == "draw"` 时调用 `_finish(state, "draw", "draw", detail)`，使 `outcome` 与 `victory.winner` 均为 `draw`；`works/crimea/view/series_projection.gd` 的 `SIDE_LABELS` 增加 `draw: 平局`，平局状态栏显示「对局结束：平局」，不再把平局写成轴心。
  - P3 档位/平局 UI 标签：`series_projection._weather_victory` 的 `level_labels` 增加 `marginal: 边际胜利` 与 `draw: 平局`，并用于胜利档位条与状态栏文本；后续作品若沿用该投影也无需再补。

  - 用例与验证：`tests/cases/series_runtime_cases.gd` 更新 04 断言——固定三处 dump 数量与标记移除、F18.08/F10.04 单位 `_payment_sources` 非空、sets0 第 6/7/9 回合 decisive/marginal/draw（平局 `outcome=winner=draw` 且状态栏「对局结束：平局」）、sets2 第 4/6/8 回合 decisive/marginal/draw、sets2 截止提前至第 8 回合末判苏军胜。`series_runtime_cases` 415/415 通过；六项门禁（`check-actions` / `check-master-discipline` / `check-scenarios` / `check-series-ui` / `check-work-ui` / `check-entry-gate`）全部通过，其中 R7b 的 04 剧本号字面已通过 `captureVictory` 配置消除；探针 `probe_crimea04.gd` 实盘推进至第 10 回合正常终局。
  - 诚实遗留：04 可选增援套件实体/进场、逐回合补给/补员印表、随机事件仍未接；盒内固定 dump 当前只参与补给统计与展示，尚未接入盒内单位向盒内 dump 支付的规则路径（需要时按后续切片补）。

- 2026-12-24：克里米亚 04「捕鲟行动」可选增援套件实体与进场接线（作品层专规 + 克里米亚 L2 投影）：
  - 配置：`works/crimea/scenarios/04-sturgeon-catch/runtime.json` 新增 `optionalReinforcements`：轴心 `groundHex/supplyHex=F18.08`（专规 2.1b 的 11 集团军 HQ 格），苏军 `groundBox=novorossiysk`（专规 3.1b/3.5d 与 04 Play Area 限制）；共享层与通规规则层未写作品名/专规词/剧本号。
  - 运行时：`works/crimea/runtime/match.gd` 在 `open()` 初始化 `optionalChosen`/`optionalSerial`/`optionalReinforcementSets`；`apply()` 接入 `choose-optional-reinforcement`；`_choose_optional_reinforcement` 校验本方增援阶段、套件 1..该侧块数、未重复选择，并先在 `_plan_optional_markers`/`_plan_optional_entries`/`_plan_optional_air_bases`/`_plan_optional_supply` 完成全部规划后一次性落地（失败不改状态）。轴心非空地面与 SP 落 F18.08，苏军地面/舰船入 Novorossiysk Box，飞机按通规 13.6 活跃落在处于追溯补给的本方空军基地（支持 `action.hex` 显式指定，未指定时按容量自动分配）；`qty` 展开、`steps_lost`/`face=reduced`/`markers`（`Level-1 Hog` → `Hedgehog 1`）与每套 4 tokens/SP 的 dump 落地；每选一套 `optionalReinforcementSets += 1`。
  - L2 投影：`works/crimea/view/series_projection.gd` 的 `_replacement` 增加双方「可选增援」状态行（已选套件数/套件号）与本方增援阶段按钮（`选苏军套件1/2`、`选轴心套件1/2`，tooltip 列单位/数量/SP/标记）；非本方增援阶段、终局或非当前 actor 不出按钮。共享 L2 面板与 `SeriesSession.dispatch` 直接透传动作，未改通规共享 UI。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 追加 12 条可选增援断言（配置、非增援阶段/非法套件/重复选择/非本方基地/容量不足拒绝、双方四套落地、减步 Wagon 4T 与 Ge 46 少 1 步、每套 +8 tokens、Level-1 Hog、投影 rows/options/tooltip）；`series_runtime_cases` 427/427、`series_l2_eastern_works_cases` 84/84、`series_l2_ui_cases` 59/59、`crimea_data_cases` 61/61、`works_catalog_cases` 31/31、`series_l2_ui_render_cases` 16/16、`crimea_rules_cases` 83/83、`crimea_operations_cases` 34/34 通过；八项门禁（含 `check-layers`，并补 `scripts/rules/series/jansen_fuel.gd` 的 `## 条款：§4.2` 注释以过条款注释门禁）与 `git diff --check` 通过；探针 `probe04_optional_apply.gd` 验证四套选择/落地/拒绝。
  - 诚实遗留：可选增援飞机的 L2 按钮未提供逐基地选择（动作支持 `action.hex`，按钮默认按容量自动分配）；04 逐回合补给/补员印表、随机事件、盒内 dump 尚未接入盒内单位支付路径；01/02/05/07 独立入口、06 linkedOnly 等此前遗留保持不变。

- 2026-12-24：克里米亚 04 可选增援 review 两条 P2 修正（按专规 2.1b / 通规 9.14e 工事状态）：
  - 轴心进场格跟随 11 集团军 HQ：`works/crimea/scenarios/04-sturgeon-catch/runtime.json` 将轴心 `optionalReinforcements` 改为 `groundHqRef/supplyHqRef = "Ge HQ 11 Army"`；`works/crimea/runtime/match.gd` 新增 `_optional_hq_hex` / `_optional_destination_hex`，运行期按 `ref` 定位在场 HQ 当前格，校验在 04 `groundBounds` 内、友方控制且无敌军、为卸车格且属德国轨距（col<34）；HQ 不在场、所在格不合法或被敌方控制时整批拒绝（`crimea:optional-hq`），不静默退回 F18.08。固定 `groundHex/supplyHex` 配置仍保留兼容其它配置路径。
  - Hedgehog 接入 `state.hedgehogs`：`open()` 从初设 `Hedgehog N` 标记建立 `state.hedgehogs` 与 `hedgehogLedger`；可选增援落地 `Hedgehog N` 标记时经 `_record_hedgehog` 同步写入 `state.hedgehogs`（不覆盖更高等级）；克里米亚 `_standard_context` 的 `fortLevel` 闭包现能返回 F10.04 Level-1。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 更新可选增援配置断言，并新增初设 Hedgehog 入表、苏军套件1 的 `hedgehogs["10.04"]`/`fortLevel("10.04")==1`、HQ 移至 F15.06 后地面与 SP 跟随、HQ 不在场拒绝且不退回 F18.08、HQ 格被敌方控制拒绝共 4 条断言；`series_runtime_cases` 431/431 及受影响回归、八项门禁与 `git diff --check` 全部通过。

- 2026-12-24：克里米亚 04「捕鲟行动」逐回合补给/补员印表接入（作品层专规 + 克里米亚 L3 投影，共享通规层未改）：
  - 规则依据：辅助卡 Axis/Soviet Tables Display 的 Replacement 与 Supply 表（June–July 1942 列：轴心补给 4/5/5/6 SP、苏军恒 3 SP；双方补员列全为 `-`，未修正 11–12 按脚注适用 Rebuild Chart Special Result）、专规 1.10a（Pax 可保存，Eq/Air 即用即弃，Special 供装备类团/旅或师一步重建）、2.1b（轴心 SP 放 11 集团军 HQ 的友方德国轨距卸车格，否则地图边缘补给源，最多 2T 可放 Constanta Box；苏军放 Novorossiysk 或在场方面军 HQ）、Playbook 04 总则（首回合双方不掷补给/补员表；苏军 Setup `Saved Pax: 10`）与 1.11（Mini-Scenario 不使用随机事件）。
  - 规则模块：新增 `works/crimea/rules/reinforcement_tables.gd`（作品层），按日期映射辅助卡 Sep 1941–Mar 1942 / Jun–Jul 1942 / Sep 1943–May 1944 三列，提供 `period_for_date`、`supply_tokens`、`replacement`；补员表按修正后骰值取列、按未修正 11–12 追加 special，补给值以 tokens 计（1 SP=4T）。
  - 运行层：`works/crimea/scenarios/04-sturgeon-catch/runtime.json` 增 `reinforcementTables`（`enabled`、`skipFirstTurn`、`savedPax.soviet=10`）；`works/crimea/runtime/match.gd` 在 `open()` 初始化 `state.reinforcementTables`/`supplyRolls`/`replacementRolls` 与苏军 `replacements.soviet.pax=10`，`apply()` 接入 `roll-supply` / `roll-replacements`（仅本方增援阶段；首回合按剧本拒绝且不耗随机数；同回合不可重掷；失败不改状态/随机数）并保证两张表都掷完才允许 `complete-phase` 结束增援阶段。轴心补给落 11 集团军 HQ 合法德国轨距卸车格，否则回退地图边缘补给源 F36.35；支持 `constantaTokens` 0–2 将最多 2T 放 Constanta Box；苏军默认入 Novorossiysk Box，支持 `hex` 指定在场方面军 HQ 格。补员表 June–July 1942 仅未修正 11–12 记 `specialTargets`（04 Dead Pile 为步兵师/旅，无适用装备类目标），不加 Pax/Eq/Air；Mud -1 DRM 按辅助卡接入。
  - L3 投影：`works/crimea/view/series_projection.gd` 的 `_replacement` 将补员池按 `Pax 10` 可读显示，首回合显示「首回合不掷补给表与补员表」，第 2 回合起在本方增援阶段给出「掷补给表」「掷补员表」按钮（位于可选增援按钮之前），掷后显示「补给表（本回合）」「补员表（本回合）」结果行（骰值、点数/SP、落点、特殊重建无适用目标提示）；共享 L2 UI 未改。
  - 文档：`works/crimea/README.md` 与 `data/catalog/works.json` 更新 04 能力与缺口，明确 04 为 Mini-Scenario 不接随机事件。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 新增 23 条断言（三时期列查表、补给/补员表值、Saved Pax 10 入池与首回合按钮/拒绝、第 2 回合双表按钮与未掷完禁结束、苏军 3 SP 入盒、重掷拒绝、补员表 Special 触发与无目标提示、轴心 HQ/Constanta 2T/HQ 缺失回退 F36.35、非方面军 HQ 落点拒绝）；`series_runtime_cases` 454/454，连同 `series_l2_eastern_works_cases`(84)、`series_l2_ui_cases`(59)、`series_l2_ui_render_cases`(16)、`crimea_data_cases`(61)、`crimea_rules_cases`(83)、`crimea_operations_cases`(34)、`works_catalog_cases`(31) 合计 822/822；八项门禁（`check-master-discipline`、`check-actions`、`check-scenarios`、`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-judgements`、`check-layers`）与 `git diff --check` 通过；工作探针 `probe_crimea04.gd` 补掷双表后从开局连续推进 10 回合正常终局（未入库）。
  - 诚实遗留：04 的 Pax/Special 重建消费动作（含 Dead Pile 重建落位）尚未接入；补给表的 Constanta Box 2T 与苏军方面军 HQ 选择目前仅动作参数支持，L2 按钮未单独给出选项（默认全落 HQ/Novorossiysk Box）；1943–44 时期列的 Eq/Air/Alert 落账与 All SP→Constanta 规则未接入运行期（当前仅 04 Jun–Jul 1942 启用印表）；盒内 dump 支付、01/02/05/07 独立入口与联动仍保持此前状态。

- 2026-12-24：克里米亚 04「捕鲟行动」Death Pile Pax 重建接线（作品层专规 + 克里米亚 L3 投影，共享通规/L2 UI 未改）：
  - 规则依据：克里米亚专规 1.10a（轴心灵活重建：补员假定位于任意处于追溯补给的 HQ 格；苏军刚性重建：补员假定位于在场方面军 HQ 格，否则 Novorossiysk Box；Pax 可留存，Eq/Air 不可留存；Special 未修正 11–12 可为团/旅或多点军力师一步重建）、OCS v4.3 §13.5/§13.5a–c 与专规第 12 页 Common Rebuild Table（步兵营 1 Pax；步兵团/KG/旅或多步师一步 2 Pax；PG 一步 1 Eq+1 Pax；装备营 1 Eq；炮兵/迫击炮/火箭/Werfer/高炮/防空团、旅或多步师一步需 Special；滑雪/铁路炮兵/围城炮/突击工兵/独特装甲带黄圈不可重建）。
  - 规则模块：新增 `works/crimea/rules/rebuild.gd`（作品层），提供 `printed_steps`、`is_front_hq`（仅方面军 HQ，普通集团军 HQ 不算）、`cost`、`total_cost`，覆盖克里米亚单位缩写（Arty/Mtn/Engr/Constr/UR/Polizei 等）、装备类别回退与黄圈不可重建判定；Eq/Special 类返回对应费用但不走纯 Pax 消费。
  - 运行层：`works/crimea/runtime/match.gd` 增加 `rebuild-dead-unit` 动作与 `_rebuild_dead_unit` / `_rebuild_destination`：仅本方增援阶段、印表启用、未 `no_rebuilds`、死亡堆索引/阵营/步数/模式合法且 Pax 足够时，移除死亡堆项、扣 Pax、按 `scenarioId:rebuilt:N` 生成 `group=rebuilt` 算子（1 步为减步面、满编不带减步，写入 `steps_lost`/`reduced`/模式）；轴心默认取按格号排序首个处于追溯补给的在场 HQ 格（支持 `hqHex` 指定），苏军取场方面军 HQ 格否则 Novorossiysk Box；落图走 `Counter.ground` + `_supply_unit` + `_claim_detrainable`，落盒追加 `offMap[box]`；日志写 `state.rebuilds`。
  - L3 投影：`works/crimea/view/series_projection.gd` 在印表启用时显示本回合本方「重建 X」日志行，增援阶段为本方死亡堆中纯 Pax 可重建单位追加「重建 X（1步）/（满编）」按钮，tooltip 含 Pax 消耗与落点说明（苏军显示方面军 HQ 格或 `Novorossiysk Box`，轴心显示「处于追溯补给的 HQ 格」）；仅作品层投影，不向共享 L2 写专规词。
  - 文档：`works/crimea/README.md`、`data/catalog/works.json` 同步 04 Pax 重建能力与剩余缺口。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 更新既有增援按钮计数断言（保留前两项可选增援、追加重建按钮）并新增 `_crimea_04_rebuild` 18 条断言（表费用、黄圈/Special/Eq 判定、非增援阶段/越界/非法步数/非法模式/非本方拒绝、苏军 1 步与满编重建落 Novorossiysk Box、Pax 不足不改状态、轴心默认与指定 HQ 落点、无追溯补给 HQ 拒绝、L3 日志行与按钮移除）；`series_runtime_cases` 473/473，连同 `series_l2_eastern_works_cases`(84)、`series_l2_ui_cases`(59)、`series_l2_ui_render_cases`(16)、`crimea_data_cases`(61)、`crimea_rules_cases`(83)、`crimea_operations_cases`(34)、`works_catalog_cases`(31) 合计 841/841；八项门禁全部通过。
  - 诚实遗留：仅纯 Pax 费用重建已接入运行期与按钮，04 死亡堆全部为步兵师/旅故当前不阻塞；Eq/Special 重建消费（装备类/特殊重建目标）仍留后续切片；补给表的 Constanta Box 2T 与苏军方面军 HQ 选择仍仅动作参数支持（L2 按钮未单独给选项）；1943–44 时期列的 Eq/Air/Alert 落账与 All SP→Constanta、盒内 dump 支付、01/02/05/07 独立入口与联动保持此前状态。

- 2026-12-24：克里米亚 04「捕鲟行动」Death Pile Eq/Special 重建接线（作品层专规 + 克里米亚 L3 投影，共享通规/L2 UI 未改）：
  - 规则依据：克里米亚专规 1.10a（Eq (#) 获得带 AR 值的 Eq，只可从死亡堆重建 AR <= 该值的单位，不可重建飞机、不可留存；Special 未修正 11–12 可为装备类团/旅或多步师一步提供重建）、OCS v4.3 §13.5/§13.5a–c 与专规第 12 页 Common Rebuild Table。
  - 规则模块：`works/crimea/rules/rebuild.gd` 新增 `ar(profile)` 读取印面 AR 与 `payment(profile, steps, resources)` 统一评估 Pax/Eq/Special 支付；Eq 按 AR 过滤、优先消耗最低可用 Eq，Eq 不足/AR 不足/Special 不足分别返回资源类别，供运行层与投影共用同一判据。
  - 运行层：`works/crimea/runtime/match.gd` 的 `_roll_replacements` 把补员表掷出的 Eq AR 列表与 Special 数量写入本方 `replacements` 本阶段可用结果（仍保留 Pax 可留存）；`_rebuild_dead_unit` 改为先经 `Rebuild.payment` 校验并扣减 Pax/Eq/Special，移除“Eq/Special 尚未接入”拒绝；`_complete_phase` 在成功结束增援阶段时清除未用的 Eq/Special（1.10a 不可留存）；`_special_rebuild_targets` 改用 `Rebuild.cost` 判定 Special 目标，覆盖装备类团/旅与多步师。
  - L3 投影：`works/crimea/view/series_projection.gd` 的补员池行显示 `Eq(n)` / `特殊重建×N`；`_append_rebuild_options` 不再以 Pax>0 提前返回，按 `Rebuild.payment` 为可支付的死亡堆单位生成按钮，tooltip 列出 Pax/Eq（含 AR 上限）/Special 消耗；重建日志行输出 `Eq(n)` / `特殊重建×N`，Pax-only 行格式保持不变。
  - 文档：`works/crimea/README.md`、`data/catalog/works.json` 同步 Eq/Special 重建口径与剩余缺口。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 的 `_crimea_04_rebuild` 追加 Eq/Special 规则与运行回归（AR 读取、装备营需 Eq、无 Eq/低 AR 拒绝且不改状态、L3 投影按钮与 tooltip、Eq(4) 重建并消耗不扣 Pax、Special 目标识别、缺 Special 拒绝、Special 重建炮兵营落 Novorossiysk Box、结束增援阶段清掉未用 Eq/Special 而 Pax 留存）；`series_runtime_cases` 485/485 通过，其余受影响回归与八项门禁随后复核。
  - 诚实遗留：04 的 1943–44 时期列 Eq/Air/Alert 落账与 All SP→Constanta 未接入（当前仅 04 June–July 1942 列启用，Eq 为合成/后续剧本路径）；补给表的 Constanta Box 2T 与苏军方面军 HQ 选择仍仅动作参数支持（L2 按钮未单独给选项）；盒内 dump 支付、01/02/05/07 独立入口与联动保持此前状态。

- 2026-12-24：克里米亚 04 补给表 Constanta Box 与苏军方面军 HQ 落点 L3 选项（作品层专规 + 克里米亚 L3 投影）：
  - 规则依据：克里米亚专规 2.1b（1941-42 轴心补给/增援所得 SP 至多 2T 可置 Constanta Box；苏军补给按辅助卡与 04 Playbook 入 Novorossiysk Box 或在场方面军 HQ 格）与辅助卡 Supply 表。
  - 规则模块：`works/crimea/rules/reinforcement_tables.gd` 新增 `constanta_limit(side, period)`：轴心 1941-42 两个时期列上限 2T，苏军与 1943-44 列当前返回 0（All SP→Constanta 尚未接入）。
  - 运行层：`works/crimea/runtime/match.gd::_roll_supply` 使用 `Tables.constanta_limit` 校验 `constantaTokens`（含整数校验），拒绝苏军或越界选择且不消耗随机数，不再允许非轴心阵营把补给误放入 Constanta Box。
  - L3 投影：`works/crimea/view/series_projection.gd` 在补员窗掷补给表处为轴心输出 `掷补给表` 与 `掷补给表（Constanta 1T/2T）` 三个选项（按 `constanta_limit` 生成）；为苏军按 `state.units` 中在场方面军 HQ 格输出 `掷补给表（→格号）` 选项（`MapData.normalize_hex`、去重排序、跳过 steps<=0），动作携带 `constantaTokens` 或 `hex`；共享通规/L2 UI 未改。
  - 文档：`works/crimea/README.md`、`data/catalog/works.json` 同步补给表落点选项口径。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 的 `_crimea_04_tables` 追加 `constanta_limit` 断言、轴心 L3 三个补给表选项（0/1/2T）断言、苏军在场方面军 HQ 落点按钮与真实掷骰落入该 HQ 格而不进 Novorossiysk Box 断言、苏军请求 Constanta Box 被拒且不耗随机数断言；`series_runtime_cases` 489/489，连同 `series_l2_eastern_works_cases`(84)、`series_l2_ui_cases`(59)、`crimea_data_cases`(61)、`crimea_rules_cases`(83) 共 776/776 通过，八项门禁与 `git diff --check` 复核通过。
  - 诚实遗留：04 的 1943–44 时期列 Eq/Air/Alert 落账与 All SP→Constanta 未接入；盒内 dump 支付、01/02/05/07 独立入口与联动保持此前状态。

- 2026-12-24：克里米亚 04 重建 review 两条 finding 修正（通规模式状态层 + 克里米亚 L3 投影，共享 L1/L2 UI 未改）：
  - 通规模式状态（L1）：`scripts/rules/series/standard_context.gd::mode_state` 识别 `strat` 布尔标记与旧 `mode="strat"`（`Modes.is_strategic`），输出 `marker="strat"`，保留 DG > exploit > reserve > strat 优先级；战略模式重建单位经共享 `CombatActions` / 克里米亚 `unitStats` 读取时 `canAttack=false`、`canBarrage=false`、`barrageFactor=0`、`ar=0`（OCS v4.3 §5.8）。`works/smolensk/runtime/match.gd::mode_state` 删除本地重复实现，改为委托 `StandardContext.mode_state`，通规修复一次作用所有作品。
  - 克里米亚 L3 重建投影（作品层）：`works/crimea/rules/rebuild.gd` 抽出 `is_hq`（运行时 `_is_hq_profile` 委托同一判据）；`works/crimea/runtime/match.gd` 暴露只读 `rebuild_placement` 供 L3 投影读取与动作同口径的落点资格；`works/crimea/view/series_projection.gd` 增加可选 `game` 参数，轴心重建按钮仅在运行时落点可用时显示，tooltip 显示实际 HQ 格（如 14.03），无处于追溯补给且朝战斗面的 HQ 时不显示必然失败按钮；`scripts/session/series_session.gd::l2_view` 向作品 L3 投影传入运行时 game，TFB 投影签名同步兼容可选第三参数但行为不变。无 game 的纯投影调用按战时模式资格回退，不再输出固定「处于追溯补给的 HQ 格」。
  - 文档：`works/crimea/README.md`、`data/catalog/works.json` 同步 L3 重建按钮落点口径。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 新增通规 `mode_state`（strat 布尔/旧 `mode=strat`/DG 优先）、战略重建单位 `unitStats` 归零、轴心 L3 落点显示 14.03、轴心 HQ 全非战斗模式不显示重建按钮、DG 朝战斗面恢复按钮等 5 条断言；`series_runtime_cases` 494/494，连同 `mode_commands_cases`、`series_action_planners_cases`、`series_ui_cases`、`series_l2_ui_cases`、`series_l2_ui_render_cases`、`series_l2_eastern_works_cases`、`match_session_cases`、`smolensk_runtime_cases`、`crimea_data_cases`、`crimea_rules_cases`、`crimea_operations_cases`、`works_catalog_cases` 共 1886/1886 通过；八项门禁（`check-layers`、`check-master-discipline`、`check-actions`、`check-scenarios`、`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-judgements`）与 `duplicate-scan`、`clause-coverage` 通过；工作探针 `probe_strat_rebuild.gd` / `probe_rebuild_ui.gd` 复核战略单位数值归零与 HQ 移动模式不出重建按钮。

- 2026-12-24：克里米亚 04 可选增援飞机 L3 逐基地选择（作品层专规 + 克里米亚 L3 投影，不改共享 L1/L2 UI）：
  - 规则依据：通规 13.6 新到/重建飞机须落在处于追溯补给的本方空军基地，且受基地活跃飞机堆叠上限；克里米亚专规 3.1b 与 04 Playbook p7 的可选增援套件同口径。
  - 运行层：`works/crimea/runtime/match.gd` 抽出 `_optional_airbase_pool` 与 `_optional_air_count`，新增只读 `optional_airbase_choices(state, side, block, game)` 返回套件飞机数、各本方基地 `used/limit/available` 与合计可用容量；`_plan_optional_air_bases` 复用同一池，动作校验口径不变（显式 `hex` 须为基地且容量足够，未指定时按容量自动分配）。
  - L3 投影：`works/crimea/view/series_projection.gd` 的 `_append_optional_options` 在传入运行态时对含飞机套件逐基地输出 `选X套件N（→格号）` 按钮并带 `action.hex` 与「空军基地 格号（活跃 used/limit）」提示，只列出单基地可容纳整批飞机的基地；单基地均不足但合计容量足够时保留「（自动分配）」按钮，无合法容量时不显示必然失败的按钮；未传 `game` 的纯投影调用回退原单按钮行为。
  - 文档：`works/crimea/README.md`、`data/catalog/works.json` 同步 04 可选增援飞机逐基地口径。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 新增 2 条断言（轴心 L3 逐基地按钮标签/提示/落点均为本方基地且含 18.08/10.13；苏军按指定 F48.08 按钮落机并保持活跃）；`series_runtime_cases` 496/496，连同 `series_l2_eastern_works_cases`、`series_l2_ui_cases`、`series_l2_ui_render_cases`、`match_session_cases`、`crimea_data_cases`、`crimea_rules_cases`、`crimea_operations_cases`、`works_catalog_cases`、`mode_commands_cases`、`series_action_planners_cases`、`series_ui_cases` 共 1959/1959 通过；八项门禁与 `duplicate-scan`、`clause-coverage` 全部通过；探针 `probe_optional_air.gd` 复核双方可选套件按钮清单与容量提示。
  - 诚实遗留：04 的 1943–44 时期列 Eq/Air/Alert 落账与 All SP→Constanta 仍未接入；01/02/05/07 独立入口与联动保持此前状态；后续 1943–44 剧本（04–07）的港口/海运/护航/登陆/特殊单位保持此前状态（不在 03 接入范围）；盒内 dump 支付已于同日按 §1.3a 接入（见下条）。

- 2026-12-24：克里米亚 §1.3a 盒内 dump 支付接入（作品层 L3，不改 L1/L2）：
  - 规则依据：克里米亚专规 §1.3a 原文「箱内永无战斗/弹幕；箱内飞机免费整备；箱提供 trace，但图上单位不得自箱取 SP 或 trace」、§1.3c 新罗西斯克箱进出条文。
  - 运行层：`works/crimea/runtime/match.gd` 新增 `_unit_box()`（读 `location.kind == "box"` 或 `box` 字段），`_payment_sources()` 对盒内单位只返回同一盒内、同方、有 token 的 dump（行带 `box`、`hex` 留空）；图上单位显式跳过 `location == "off-map"` 的盒内 dump，支付判据与《通规》无关，仍由克里米亚 L3 承担。
  - 用例与验证：`tests/cases/series_runtime_cases.gd` 新增 `_crimea_off_map_payment` 3 条断言（盒内单位只取同盒 dump、跨盒不可取、图上单位不得取盒内 dump）；`series_runtime_cases` 499/499 通过。
  - 诚实遗留：盒内单位出入图（§1.3c 1 MP/铁路进出）与盒内进攻的运行时动作尚未接入；判据已就位，动作接入后由同一 `_payment_sources` 统一付款。
- 2026-12-24：初设自由项/初设飞机点击链路提到会话通用分支（L1 会话接线，不做作品专属判据）：
  - 问题：`scripts/session/local_session.gd::_board_left` 原先把 `setupChoice`/`setupAir` 落位放在 `_is_dnieper_session() or _uses_kirovograd_campaign_controls()` 里，02/03 及 04–07 的真实点击落进通用 `_selection = {"hex": hex}` 分支，条目账本不写、盘面不落。
  - 修法：新增 `_uses_campaign_setup_controls()`（01–07 七个战役剧本 + 09 的战役化初设），并把落位分支提到 `_front_boundary` 之后、09 脚本化初设分支之前，按 `_in_setup()` 门控；原有的重复分支一并删掉，只留一条链路。判据只依赖"是否有初设 chip"，不写作品名/专规词/剧本编号分支。
  - 用例与验证：新建 `tests/cases/third_winter_setup_choice_click_cases.gd`（02 补给/运输、03 高射炮营，各含"点非候选格不落位/不推进修订"与账本+盘面同源断言，补给按目标格既有 dump 做增量核对）；该模块 25/25、`scenario_03_special_cases` 42/42、`series_runtime_cases` 499/499，扩展回归 852/852 通过。

### 2026-12-24 待完成任务分层复核（口径修正）

- 03 适用专规已全部接入；港口容量与修复、海运/护航、登陆滩头与释放点、特殊单位属于后续 1943–44 剧本（04–07）的作品层模块，不是 03 待办。`works/crimea/README.md` 与方案 §4 单作 L3 清单同口径。
- 盒内 dump 支付按克里米亚专规 1.3a/c 属作品层 L3（复用 `Board.dump_id_off_map` 只作 ID 契约）；已于 2026-12-24 在 `works/crimea/runtime/match.gd::_payment_sources` 接入（盒内单位只取同盒 dump，图上单位不得取盒内 dump），L1 不新增盒内支付规划器，出现第二个同款复用作品后再考虑提升到 L2。
- L1 通规只接通用判据的生产动作与必要共享交互：当前白名单相关的 `sealift`（19.0f）、`amphibious`（18.5）、`beach_assault`（18.6）、`landing_craft`（18.7）、`ships`/`can_naval_bombard`（18.x）等；`NavalPorts.port_capacity_t` 已由 `works/crimea/rules/ports.gd` 消费，不重复列。`scripts/view/series_ui/` 只放不写作品名、专规词、剧本号的通规共享交互形状。
- L2 东线共用专规集暂无新增模块：现有补员重建、铁路/物流、方面军姿态、环形工事、离图空军、天气/终局、渡口、预备盒、空投模块继续复用；单作独有模块留 L3，等第二个真实复用者再抽共享模块。
- L3 克里米亚：04–07 的港口/海运/护航/登陆/特殊单位；1943–44 时期列 Eq/Air/Alert 落账与 All SP→Constanta；05/07 独立入口保持 `locked`；06 与 1 月联动的增援到达已接（`rules/arrivals.gd` + `arrival_blocks`/`settle_arrivals`：印刷 channel→落盘类别、HQ 格按级别判（苏军方面军级 / 轴心集团军级、Hungarian 变体限 A/B 图）、条目按类别分流（飞机落空军基地与 `aircraft`、`special` 落 `markers`）、撤离撤除、RVGK 盒、死亡堆、空军基地容量、塞港受控门禁，`variable`/可选 4.1 显式拒绝），仍余 06 的地面/空军动作链与 L3 投影、9 月联动合并初设；图外航空里程与特殊算子细项；盒内单位出入图与盒内进攻动作（盒内 dump 支付判据已接入）。01/02 玩家布设、到达结算、受限/22 Inf Div、Odessa 3.6c、Optional Play Continuation、02 Sea Cap/Massive Assault/Seaborne Assault Marker、Odessa/Constanta 盒、rail_cap 运行消耗与 1.11 逐回合随机事件均已接入，两作已改为 `playable` 并开放共享对局入口。
- L3 TFB：01/02/03/06/07 锁定剧本入口/初设/到达/回合驱动（04/05 当前 `playable`）；AGN/AGS OOA 推进、出入图回合闭锁、严寒冰面 TEC 移动；轴方 HQ 损失/免费重建台账、要塞宣告/离城、坦克猎手机型、补给/补员/到达印表；游击队接收/激活（01/06 或战役层）与 Partisan Track 正式算子绑定；General 逐回合事件、星号回合与逐项事件、秘密目标/供给结算；§3.4 目标方选损接入既有 L1 共享选损窗口；最短路径/HQ 配属/可见性及 9 月、1 月、戈梅利–基辅正式初设与完整回放。
- L3 第三冬：01–09 九个剧本实盘验收（移动/战斗/增援/随机事件/中途存读档）；02/03 初设自由项点击验收（已完成，见上条）；03 `Sov 76 AA Div` catalog/fingerprint 一致性测试（已完成）；全量回归基线收尾（`run-tests.ps1` / `OCS_SAVE_TEST_DIR`，未经授权不跑 `ai-selfplay`）。
- 工程与数据：剧本数据包、初设/印表数值和全量回归基线分别归 D 数据包与工程验收，不归 L1/L2/L3 功能层。

- 2026-12-24：克里米亚 07「解放攻势」/ 05「铁十字」回合入口与剧本数据胜负（L1 先手窗口 + 克里米亚 L3）：
  - 分层口径：§2.3「每回合双方各掷 2D6，高者选先后」属通规，落到 `scripts/rules/series/initiative_window.gd`（L1），只提供 `policy_of / is_single_player_turn / fixed_first / open`，不写作品名、专规词、剧本号；固定先手、单方回合、印表开关全部由剧本 `runtime.json` 参数带入，其他作品接线即可复用（一次修改所有作品生效）。分档胜负属剧本数据 + 作品层：`works/crimea/rules/victory.gd` 读 `objectives.terminal.bands[].conditions`，条件种类 `control / trace_within / presence / absence / evacuated_re / always`。
  - L1 变更：新增 `initiative_window.gd`（固定先手 → `kind="opening-first"` + `firstChooser`；否则双方各 2D6、平局重掷上限 8 次，写 `state.initiative` 回执）；`standard_phase_state.finish_phase` 新增 `hooks.singlePlayerTurn` 透传给 `Turn.advance`（单方回合在清理阶段后直接结束回合）。
  - L3 变更：`works/crimea/runtime/match.gd` 在 `_on_turn_end` 末按 `runtime.initiative` 打开先手窗口、`_complete_phase` 传 `singlePlayerTurn`、`_settle_terminal` 优先用结构化分档、新增 `_victory_context(state, game)`（`on_map` / `distance` / `network_for` 三个 Callable）；新增 `works/crimea/scenarios/{07-liberation-offensive,05-cross-of-iron}/runtime.json`（07：第 1 回合无 Axis Player Turn、第 2 回合苏军自动先手、印表启用且首回合跳过；05：不固定先手、印表同样首回合跳过）；两份 `data.json` 的 `objectives.terminal.bands[]` 补 `conditions` 并重算 `scenario.json` 的 `data.fingerprint`；`registry.json` 中 05/07 置 `playable`。
  - 用例与验证：新增 `tests/cases/crimea_0507_cases.gd`（48 项：runtime 参数、先手策略与掷骰回执、07/05 分档求值、两剧本开局装配、07 第 2 回合窗口与终局分档链路）；`crimea_0507_cases` 48/48、`series_runtime_cases` 500/500，连同 `crimea_data_cases`、`crimea_rules_cases`、`crimea_operations_cases`、`match_session_cases`、`works_catalog_cases`、`scenario_registry_cases`、`scenario_open_smoke_cases` 共 916/919 → 修掉 03 用例对回合收尾的过期预期（新回合按 §2.3 开先手窗口、随机流多耗 4 次抽取）后全绿。
  - 审查修正：`victory.gd` 的 `trace_within` 判据由 `network.can_use_dump(hex, anchor, "wheel", id)` 改为 `network.has_trace(hex, "wheel")`。原文「in trace supply within 10 hexes of Sevastopol (F10.04)」的意思是「处于对本方补给源的追溯补给、且距锚点格 N 格内」，锚点格只定半径，不当作补给源、也不因锚点格有敌方战斗单位而失效；原判据把锚点当补给源，轴心守住塞瓦斯托波尔时第二档恒假。`crimea_0507_cases.gd` 同步补 6 项（桩补给网 4 项 + 05 真实补给网终局链路 2 项，共 54 项）。
  - 诚实遗留：07 的「撤离到 Constanta 的 RE」因 `BOX_IDS` 暂无 Romania/Constanta 盒而恒为 0（撤离动作不可达）；05 的七个第 4 乌克兰方面军条件增援块（到达掷骰与到场后 Regrouping→Offensive Posture 激活）尚未接线；1943–44 时期列 Eq/Air/Alert 落账仍与 04 共用同一开放项。

- 2026-12-25：克里米亚 01「通往克里米亚之门」/ 02「虎尾」范围初设、VP 台账终局与 05/07 runtime 补全（作品层 L3 + 剧本数据 + 测试；L1/L2 未改）：
  - 规则依据（`D:\war game\OCS各作数据库\OCS克里米亚\_playbook\ocr.txt`）：01 第 46–58 行 Set Up Order: Soviet first / First Player: Axis has initiative and chooses；01 第 140–169 行、02 第 381–414 行胜负——双方各按控制港口未受损等级得 VP（01 共 17 VP 九港；02 另加 Taman/Temryuk/Anapa 共 20 VP 十二港），每个开局在场且受轴心控制的塞瓦斯托波尔 2 格内 Hedgehog 得 VP（01 每格 4、02 每格 1），BB Sevastopol 受损 1 / 击沉 2，净差 ≥3 决定性胜利、≥1 普通胜利、平分平局；02 第 518–528 行 Saved Pax 苏 0/轴 2，01 为苏 2/轴 1，均首回合不掷补给补员表。
  - 作品层 L3：`works/crimea/rules/victory.gd` 新增 `vp_hexes(game)`、`vp_ledger(state, game)` 与 `vp_net` 条件（`side=both/leader` 按台账领先方定胜者；`evaluate` 含 `vp_net` 时自动注入 `vpLedger`）；`works/crimea/runtime/match.gd` 的 `openingSupply` 按方累加、`groundBounds`/`initialSupplyPlacement` 缺省容错、新增 `place-opening-unit` → `_place_pending_unit`（锚点+半径+`groundBounds` 校验，落位即写 `state.units`）、开局控制跟踪扩到港口格与 Hedgehog 格、`_claim_detrainable` 允许已记账的 VP 格被战斗单位进入即换手；`works/crimea/view/match_ui.gd::fill_setup` 把待布设拆为飞机与地面，地面范围单位新增「待布设地面单位」行（下拉 + 格号 + 布设至格）。
  - 数据包：01/02 `data.json` 的 `objectives.terminal.bands` 改为带 `conditions` 的三档（`vp_net both min=3` → substantial；`min=1` → victory；`always` → draw），`scenario.json` 重算 `data.fingerprint`；新增 `01-rite-of-passage/runtime.json`、`02-tiger-by-the-tail/runtime.json`（`firstChooser=axis`、`reinforcementTables.enabled/skipFirstTurn/savedPax`）；05/07 `runtime.json` 补 `groundBounds: {}`，07 补 `initialSupplyPlacement: {axis: any, soviet: any}`（苏军 15+6 合并 21 SP；区域限制未校验已在 `source` 注明）。
  - 顺带修正：`works/tfb/view/match_ui.gd` 战前炮击「加入炮兵」按钮的 lambda 自引用 `add_button`（GDScript 自初始化不可见）导致该脚本编译失败，已拆成先声明再赋值。
  - 用例与验证：新增 `tests/cases/crimea_0102_cases.gd`（54 项：runtime 参数、01/02 VP 台账与三档、BB 受损/击沉、范围布设拒绝超距与落位、01/02 初设→先手→终局链路、05/07 runtime 与 07 开局补给）；`tests/cases/eastern_trial_plugins_cases.gd` 增 `_crimea_ground` 3 项覆盖地面布设行；定向回归 12 个模块 1125/1125 通过；七道门禁全部通过。
  - 诚实遗留：01/02 增援到达块（`Catalog.arrivals_for`，含 `entries=[]` 的 `release_from_box` / `naval_transport_roll_secret` 事件块）尚未结算，`_complete_phase` 在增援阶段仍以 `crimea:arrivals-open` 阻断（02 第 1 回合苏军增援阶段即阻断，01 自第 4 回合起阻断），故 01/02 仍保持 `locked`；01 苏军未激活规则、02 Massive Assault / Seaborne Assault Marker / Sea Cap / rail_cap、Odessa/Constanta 盒、06 联动入口与 1 月联动实盘仍待接；02 开局 33.08/45.10/46.10 等格归属来自 `HexControl.seed` 最近单位推导，是否需 `runtime.initialControl` 显式指定待复核。

- 2026-12-25：克里米亚 06「达摩克利斯之剑」联动入口契约核对（作品层 L3 + 联动数据；L1/L2 未改）：
  - 原文依据（Playbook p10–p11，`ocr.txt` 第 1400–1560 行）：26 Jan 44 布置，用于与《第三个冬天 The Third Winter》合并（§4.1）；首回合双方不掷补给/补员表；四个 UR 旅随方面军姿态；胜负沿第三冬并加「苏军控制塞瓦斯托波尔两格 +2 VP」。`january-link.json` meta：`first_player=soviet`、`setup_order=axis`、1944-01-26→1944-04-26、27 回合。
  - 契约核对结果：独立入口按 `linkedOnly` 拒绝（`crimea:linked-scenario`）；联动入口 `prepare("ttw-crimea", "january", seed)` 可装配 1,068 地面单位（全部投影到封版 `worldHex`）、120 架飞机、257 标记、121 死堆、146 个增援块（26 个日期）、7 条转隶、27 回合、三档终局（净分 -99..6 轴心 / 7..11 平 / 12..99 苏军，突死 -2/16）；首回合分图天气 A–D 封冻禁飞、F 封冻正常飞行且刻赤冰面冻结；`crimea_victory(ttwVP, 塞港两格控制数)` 仅在双格同时控制时 +2 VP。
  - 数据包与目录：`works/linked-campaigns/data/openings.json` 的 `ttw-crimea/january` 与 `tfb-ttw/gomel-kiev` 对齐，补 `scenarioId=06-sword-of-damocles`、`end=1944-04-26`、`turns=27`、`firstSide=soviet`；`data/catalog/works.json` 06 备注更新为「数据已装配、独立入口按 linkedOnly 拒绝、联动回合机与 06 专属事件待接」，06 仍 `locked` 且不配 `entry/scene`。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd` 新增 `_crimea_06_contract` 7 项；`linked_campaign_cases` 49/49、`works_catalog_cases` 31/31、`scenario_registry_cases` 73/73、`crimea_data_cases` 61/61 共 214/214 通过。
  - 诚实遗留：联动回合驱动（跨图组动作/阶段推进、区域运力台账、06 专属事件：首回合不掷印表、UR 旅姿态、海岸方面军、塞港撤运配额、第 17 集团军留域实际拦截）尚未接入，06 保持 `locked`；9 月 26 日联动开局仍 `awaiting-verified-setup`。

- 2026-12-25：review（范围 `df276af..91fec57`）两条 finding 修正——克里米亚非聚落记账格换手与「In any hex」自由布设（只动 L3 作品层，L1 通规与 L2 未改）：
  - P2（§13.3h 换手）：L1 `scripts/rules/series/actions/ground_move_actions.gd` 普通移动以 `board.settlement(hex)` 判是否写 `state.control[hex]=side`；克里米亚 L3 `_board` 的 `settlement` 原先只返回 `_detrainable_hex`（聚落格），导致 01 的 11.04/11.06/12.04/12.05 与 02 的 11.06/12.04/12.05 等非聚落海防工事格进不去账、02 的 11.04 开局也未落账。修法：`works/crimea/runtime/match.gd` 新增 `_tracked_control_hexes(game, state)`（可卸车聚落格 ∪ `Victory.vp_hexes` ∪ `state.hedgehogs` 键，去重保序），开局 `open()` 的 `HexControl.seed`、`_claim_detrainable` 与 `_board(game, state)` 的 `settlement` 三处共用同一判据；`_board` 仅 `match.gd` 内两处调用（`move-ground`、`plan_movement`），均已传入 `state`。通规 hook 无需改动。
  - P3（choice 初设）：07「解放攻势」Playbook「In any hex」待布设地面单位由 Catalog 给 `location.kind=choice`；`_place_pending_unit` 原仅接受 `within` 而必拒。修法：`_place_pending_unit` 支持 `kind in ["within", "choice"]`（choice 仅校验图上可占据格，落位写 `piece.location={"kind":"hex","hex":target}`；within 仍校锚点/半径/格距；非二者报 `setup:unit-placement`）；`works/crimea/view/match_ui.gd::fill_setup` 地面行只收 `within/choice`，choice 标签显示「（任意格）」。全剧本 pending 扫描：01/02 仅 within、07 仅 choice，其余仅飞机。
  - 用例与验证：`tests/cases/crimea_0102_cases.gd` 新增 `_fort_control_cases`（01/02 普通移动 12.03→F11.04 成功、control 换 axis、VP 台账 0→4 / 13→14，settlement 含 11.04 不含 12.03）与 `_flow_07_setup_cases`（choice 拒绝海面 F10.05 不消耗条目、落 F12.03 转入在场单位）；`tests/cases/eastern_trial_plugins_cases.gd::_crimea_ground` 增 4 项覆盖 choice 标签与按钮回传。定向回归 `crimea_0102` 73/73、`eastern_trial_plugins` 30/30、`crimea_0507` 54/54、`crimea_rules` 83/83、`crimea_data` 61/61、`crimea_operations` 34/34、`linked_campaign` 49/49；七道门禁通过。

- 2026-12-25：克里米亚 01/02 增援到达结算、02 范围初设覆盖与全回合链路（作品层 L3 + 剧本数据 + L1 `ground_movement` 盒内 dump 修复）；01/02 专规未齐，按方案约束保持 `locked`：
  - 规则依据：克里米亚专规 1.10b/2.1b/3.1b/3.1a（到达、撤编/替换、Pax 入池、轴心德国轨距卸车格/边缘补给源、苏军 Novorossiysk Box 或 Temryuk/Taman、苏军控制港口作为补给源）；Playbook p16–p17 的 01/02 增援日程（10-05 Odessa 157 Rifle Div 释放与轴心拆分单位、11-22 Odessa Rifle Bde→109 Rifle Div、12-19 73 Inf Div #2→KG Hitzfeld、02 12-26 秘密海军运输 5–6）；Playbook p04 的 02 苏军初设 `F10.04 (Sevastopol, may be placed within 2 hexes except F12.03)`；通规 13.6/14.2a 到达飞机 Active 落处于追溯补给的本方空军基地并受活跃堆叠上限。
  - 作品层 L3：`works/crimea/runtime/match.gd` 新增 `resolve-arrivals` 动作与整套到达结算（`state.arrivalLog` 记账、重复结算拒绝、轴心 11 集团军 HQ 轨距卸车格/边缘补给源、苏军盒/格落点与 `groundHex`/`groundBox` 选择、到达飞机逐基地分配或 `airHex`、撤编/替换原位保留状态标记与盒内替换留盒、`release_from_box` 置 `boxRelease` 标记、`naval_transport_roll(_secret)` 按掷骰入盒、Pax 入池）；`_complete_phase` 在到达未结算时以 `crimea:arrivals-open` 阻断；`_apply_setup_placement_overrides` 按 `runtime.setupPlacementOverrides` 把固定初设条目改回待布设并支持可选 `exclude`，`choose-opening-first` 成功后按最终落位重算 `state.control`；`_supply_network` 将 `state.control` 下的苏军控制港口并入苏军补给源。
  - 数据包：01/02 `runtime.json` 增 `arrivals`（01 轴心 `hqRef=Ge HQ 11 Army`、苏军 `novorossiysk`/F55.09/F48.08、`release_from_box` odessa 的 `Sov 157 Rifle Div`、替换 1941-11-22 与 1941-12-19）；02 增 `arrivals`（`naval_transport_roll_secret`/`naval_transport_roll` min 5、`Sov Naval Transport`）与 `setupPlacementOverrides`（22 个 F10.04 锚定苏军改为 within 半径 2 排除 12.03）。
  - L1 顺带修复：`scripts/rules/series/ground_movement.gd::plan` 的 dump 站点循环跳过 `location != hex` 或无 `hex` 的盒内 dump，避免存在盒内 dump 时任意 `move-ground` 报 `Invalid access to property or key 'hex'`；属通规层通用修复，所有作品生效。
  - L3 投影：`works/crimea/view/series_projection.gd` 增 `BOX_LABELS["odessa"]`，`_append_arrival_window` 按 `Match.arrival_choices` 输出已结算/待结算与候选落点按钮；`rules/victory.gd` 增 `port_hexes(game)` 供补给源与到达口径复用。
  - 目录与文档：01/02 仍保持 `locked`（未配 `entry/scene`），`data/catalog/works.json` 备注如实列出已接入链路与未接专规；`works/crimea/README.md` 同步；`tests/cases/works_catalog_cases.gd` 恢复 `locked == 10` 并对 01/02 锁定态与备注断言。
  - 用例与验证：`tests/cases/crimea_0102_cases.gd` 新增 02 完整初设流程（50 项待布设、F12.03 拒绝）、到达结算用例（01 10-05/10-12/10-19/11-22/12-19 与 02 12-26 海军运输掷骰）及 02 `_fort_control_cases` 经完整初设落位重算控制权；`crimea_0102_cases` 90/90；`crimea_data_cases` 61、`crimea_rules_cases` 83、`crimea_operations_cases` 34、`crimea_0507_cases` 54、`series_ground_move_cases` 28、`works_catalog_cases` 33、`eastern_trial_plugins_cases` 30、`series_l2_eastern_works_cases` 84、`match_session_cases` 54、`scenario_registry_cases` 73、`series_action_planners_cases` 709、`series_runtime_cases` 500 全部通过；全回合探针 01 `END steps=475 turn=28 outcome=soviet fails=0`、02 `END steps=339 turn=20 outcome=soviet fails=0`；门禁 `check-master-discipline`、`check-actions`、`check-scenarios`、`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-judgements`、`duplicate-scan`、`clause-coverage` 全部通过。
  - 诚实遗留（故两作保持 `locked`）：01 22 Inf Div 释放按 Playbook p15–p16 应为 5 Oct 掷 1、8 Oct 1–2、12 Oct 1–3、15 Oct 1–4、19 Oct 1–5、22 Oct 无条件，且三枚带星单位被攻击/炮击即全体释放（`data.json` 原 5 Oct 直解与缺少 8 Oct 条有误，待按原文重排并接线）；Odessa Holding Box 3.6c 完整激活/撤离流程仅标 `boxRelease`；02 常规海军运输门槛按 12-26 条取 `min=5` 并在 `source` 注明；01 苏军未激活、02 Massive Assault/Seaborne Assault Marker/Sea Cap/rail_cap、Odessa/Constanta 盒其余动作、06 与 1 月联动、9 月合并初设、图外航空里程与盒内单位出入图/进攻动作保持此前状态。

- 2026-12-25（review 修正，6 条 finding）：
  - P2-1：02 Playbook p04 的 `With any friendly units: 4x Wagon Pts` 属独立条目，不再并入 F10.04 两格限制。`runtime.json` 的 `setupPlacementOverrides` 拆为 F10.04 组（18 个 ref，`within` 10.04 半径 2 排除 12.03）与 `Sov Wagon` 组（`kind=choice` + `withFriendly=true`）；`_place_pending_unit` 对 `withFriendly` 要求目标格已有本方地面单位（`setup:unit-friendly`），`match_ui` 标签显示「任意友军所在格」。
  - P2-2 / P2-3：`rules/ports.gd` 新增 `PORT_HEXES`（全套 12 个地图港口）、`AZOV_PORTS`、`axis_supply_sources(control, date, facts)`（2.1a 控制塞瓦斯托波尔 + 1.1d 有效容量 ≥1 SP：1941–42 的 Alushta/Sudak/Anapa 排除；亚速海港口须控制刻赤海峡两岸且未结冰）；`Victory.port_hexes` 改为返回全套 12 港口（不再依赖剧本 VP 计分表）。`match.gd::_port_supply_sources` 统一给出本方控制港口源（苏军按 3.1a、轴心按 2.1a/1.1d）并接入 `_supply_network`；`_tracked_control_hexes` 纳入全套港口格。
  - P3-4：02 F10.04 的 5 SP 按 Playbook p04 改为范围初设：`runtime.setupSupplyOverrides` 从 `soviet:hex:10.04` 固定 dump 扣除 20 tokens 并加入 `openingSupply["soviet"]=5` 与 `openingSupplyRules`（within 10.04 半径 2 排除 12.03）；`_place_supply` 校验规则并扣减 remaining（失败返回 `crimea:opening-sp-range` / `crimea:opening-sp-rule`），`match_ui` 的待布设补给行提示范围；其余 02 固定 dump 不动。
  - P3-5：`state.airBases` 由 `openingAirbases` 初始化并作为运行期基地归属来源；L1 `ground_move_actions.gd` 普通移动攻占敌方基地格时翻面 `airBases`；L1 `ground_movement.gd` 的敌方基地阻挡改读当前 `state.airBases`（缺省回退开局表）；`_tracked_control_hexes` 纳入空军基地格，`_optional_airbase_pool` 改读 `state.airBases`（缺省回退 `openingAirbases`）按当前归属与追溯补给筛选。
  - P3-6：`works/crimea/README.md` 更正为 `_complete_phase` 在增援阶段到达未结算时以 `crimea:arrivals-open` 阻断（与代码及 `docs` 一致）。
  - 用例：`tests/cases/crimea_0102_cases.gd` 更新 02 初设计数（7 F15.06 + 18 F10.04 + 4 Sov Wagon + 21 飞机 = 50）、新增 Sov Wagon `withFriendly`、5 SP 范围/排除校验与 dump 余额、港口全集/轴心港口源（年代/塞港/亚速海冰封/两岸）与 01 普通移动攻占 F18.08 基地后的基地池用例；`tests/cases/series_runtime_cases.gd` 03 控制权断言改为 68 个可卸车节点均有归属且记账格均在 tracked 内。定向回归 11 个相关模块 1836/1836 通过。

- 2026-12-25：批次 2 L1 通用海军/两栖/港口动作接线（通规集 L1；未改作品层与 L2）：
  - 新增 `scripts/rules/series/actions/naval_actions.gd`（16 个通用动作）：`naval-sealift`（19.0f 海运，Sea Cap/港口容量/ZOC/模式台账）、`naval-amphibious`（18.5 两栖卸载，含港口 SP 卸载、ALT 判定与港口容量）、`naval-beach-assault`（18.6 滩头突击，含守方 ALT 分支）、`naval-move`（18.1e/18.4b）、`naval-damage`（18.3d）、`naval-cleanup`（18.1d）、`naval-bombard`（18.3/10.0e，对地/对舰/设施三类目标，岸防与港口设施落盘）、`landing-craft-load/form/lst-port/split/merge/loss`（18.7 登陆艇装载/DUKW 编队/LST 转港/拆分合并/受击损失）、`port-work/port-hit/port-capture`（19.0 港口降容/修理/受击/占领）；所有判定调用 `scripts/rules/series/naval/*` 与 `NavalPorts`，不改写 `context.state`，返回 `patch` 由作品 runtime 落盘。
  - `scripts/rules/series/standard_phase_actions.gd` 顶部接入 `NavalActions`，`handles()` 与 `_plan()` 增 16 个动作分发；港口/海况/ZOC/海运力/ALT 由 context 回调 `portAt`、`enemyZocAt`、`zocNegatedAt`、`seaCap`、`seaFactsAt`、`coastalHexAt`、`altTable`、`altTerrainRank` 注入，缺省回落 state/board，不含任何作品名或专规分支。
  - 规则核对：OCS v4.3 通规 18.1/18.3/18.4/18.5/18.6/18.7、19.0a–f、13.8a–d、4.7a–d（港口每回合降容/修理一次、4 点伤害 80/60/40/20%、修理 1SP/点、工程兵 2 格步行 MP 内且阶段内未移动、登陆艇命中同格 DG、Sea Cap 每点 1SP 仅移动阶段）。
  - 用例与门禁：新增 `tests/cases/series_naval_actions_cases.gd` 127/127；定向回归 `series_naval_actions_cases` + `series_action_planners_cases` + `series_runtime_cases` + `naval_ports_cases` + `naval_sealift_cases` + `series_naval_clauses_cases` 合计 1416/1416；`docs/unwired-judgements.md` 摘除已接线判据 64 条（余 228 条），`clause-coverage` 451 条已引用 444 + 豁免 7（未引用 0）；八项门禁（master-discipline/actions/scenarios/series-ui/work-ui/entry-gate/duplicate-scan/clause-coverage）与 `check-only`、`git diff --check` 通过。
  - 诚实遗留：克里米亚 07/05 作品层尚未在 `_standard_context` 注入上述海军回调、`state.ports` 与 07/05 港口/护航/滩头投影及动作入口，批次 2 的 L3 部分继续按方案推进；其余作品无海军动作调用方。

- 2026-12-25：批次 2 克里米亚 05/07 海军 L3 运行层与投影（作品层 L3 + L1 通用字段泛化；未改 L2）：
  - 规则依据：克里米亚专规 1.1d/3.5a–f、Playbook 07 p13（轴心 Sea Cap 三项苏军减半条件、F9.06 封锁标记、 evacuated to Constanta 档位）、05/07 `data.json` 的港口伤害与滩头标记。
  - 新增 `works/crimea/rules/sea_cap.gd`（`base_values` 支持 `soviet/soviet_1943/soviet_1944/axis`，`axis_halvings` 统计炮火覆盖 F10.04、56 集团军海岸格、F9.06 封锁三项，`values` 按条件逐项减半）。`works/crimea/rules/ports.gd` 新增 `era_of`、`initial_ports`、`synced_ports`：开局按 12 港生成 `state.ports`（F10.04 1943–44 固定 8T/4 hits/不可修、F45.10 2SP、F44.09 0.5SP、F46.10 1T 且刻赤条纹、F48.08/F55.09 亚速海区）；`synced_ports` 以 `state.control` 为唯一控制源并写 `repairCostT`（小港按当前受损容量、其余 4T）。
  - `works/crimea/runtime/match.gd`：`open`/`choose-opening-first` 初始化并同步 `state.ports`、`state.beachhead`（05 待部署、07 已部署 F47.11）、`state.sovietInterdictionHex`、`state.seaCap` 与 `axisSeaCapHalving`；`_with_naval_fields` 把苏军 `BB/CL/Fleet` 归一为通规舰船（`navalKind=ship`、`speedClass=fast`、黑海/舰队标记），把 `Sov Naval Transport` 归一为 20 格航速的两栖运输艇（容量取自印刷 `transport`），不归一 `Ge KM ... Naval Rgt`；`_standard_context` 注入 `portAt`（07 滩头作为 1SP LST 港）、`enemyZocAt`、`zocNegatedAt`、`seaCap`、`seaFactsAt`（海域/海岸格，友方港/滩头与三处通道可进）、`coastalHexAt`；`apply` 拦截 `place-beachhead/remove-beachhead`（增援阶段十格内友方海岸，移除后 9 回合记录轨）、`naval-move` 亚速海禁入、`port-work` 禁止自愿降容与 1943–44 塞瓦斯托波尔修理、`port-capture` 同步控制权；`_claim_detrainable` 滩头格被敌方占时回退为待部署并重计 9 回合。
  - L1 通用泛化（无作品名/专规分支）：`plan_naval_move` 支持单位 `navalSpeed` 覆盖印刷航速；`NavalPorts.can_repair_port`/`port_after_repair`/`plan_port_work` 支持港口 `repairCostT` 与 `tokensAvailable`，标准港缺省仍为 1SP/4T。
  - 投影：`works/crimea/view/series_projection.gd::_crossing` 改为实时显示 `seaCap`（含轴心减半原因）、07 F9.06 苏军封锁标记、滩头状态/可部署候选（仅增援阶段苏军、有真实 `place-beachhead` 动作）与 12 港口容量/控制/命中/修理成本/敌 ZOC 状态；所有按钮都有 L3 运行时消费。
  - 用例与验证：`tests/cases/crimea_0507_cases.gd` 追加 `_naval_l3_cases`（覆盖 Sea Cap 分档与叠加减半、12 港容量/固定受损/条纹/亚速区、滩头部署/移除/港口回调、封锁标记与投影、港口夺取同步、亚速海禁入、塞港修理与降容拒绝），`crimea_0507_cases` 91/91；回归 `series_naval_actions_cases` 166、`naval_ports_cases` 44、`naval_core_cases` 116、`naval_combat_cases` 36、`crimea_rules_cases` 83、`series_naval_clauses_cases` 16、`series_runtime_cases` 500、`series_action_planners_cases` 709、`naval_landing_cases` 65、`naval_ships_cases` 41、`naval_traceability_cases` 99、`crimea_operations_cases` 34 全部通过；`check-layers.ps1`（层界/表归属/条款注释）与 `tools/check-judgements.ps1`（228 条白名单）通过。
  - 诚实遗留：通用 ALT 表数值未在仓库/正文给出，`naval_amphibious` 的 ALT 分支按既有 `altTable` 留白机制处理；两栖准备标记（3/5 回合、Ready 可在无限保持、拆除/重建）与 07 轴心撤离到 Constanta 的海上运输台账、`convoy.gd` 鱼雷截击/护航航线尚未接入 05/07 回合驱动；特殊单位（Dora/守备队/UR）与 1943–44 时期列补给/补员细项仍按此前遗留清单推进。

- 2026-12-25（review 修正，2 P1 + 3 P2；仅作品层 L3 `works/crimea` 与用例/文档，L1 通规与 L2 共享层未改）：
  - P1-1（§1.1a 亚速海）：删除按列/行矩形猜测的 `_is_azov_cell`，新增 `_azov_water_hexes`（从捷姆留克 F55.09 外水格沿 `_is_water_cell` 连通扩展、以刻赤海峡格为屏障，排除锡瓦什/黑海分量）与 `_is_azov_hex`；`_beachhead_facts.inAzov`、`_naval_move_refusal`、`_beachhead_hex_legal` 统一改用该判据，并保留 `Ports.AZOV_PORTS` 港口语义。05 开局唯一合法候选 F55.03（安纳帕，黑海）恢复，F54.03/F36.03 等黑海水格不再误判为亚速海。
  - P1-2（§3.5b 滩头被占）：新增 `_enemy_ground_combat_at` 与 `_check_beachhead_capture`；`move-ground` 落盘后按 `path`+`mover` 检查经过/到达滩头格，`StandardPhaseActions` 与 `port-capture` 成功后及 `_claim_detrainable` 入口均调用同一钩子；被占后进入 `displaced`（不再立即置 ready+9，且 `_beachhead_port` 仅 `deployed` 生效）。07 普通移动进入 F47.11 已覆盖。
  - P2-3（§3.5b 二选一）：`displaced` 记录 `displacedFrom/displacedTurn`；新增 L3 动作 `relocate-beachhead`（移至合法格后保持 deployed、不进记录轨）与 `remove-beachhead`（deployed/displaced 均可移除，移除才置 `readyTurn=turn+9` 并清 displaced 字段）；`place-beachhead` 在 displaced 时拒绝；合法落点统一走 `Match._beachhead_hex_legal`（苏军控制、海岸格、56 集团军 HQ 十格内、非亚速海港/水域、海峡未冻、无敌方地面战斗单位）。投影按 `displaced` 显示被占状态，仅苏军视角给出走位候选与移除按钮，轴心视角无按钮；`_beachhead_candidates` 改为复用 `_beachhead_hex_legal`。
  - P2-4（07 Playbook p13 轴心 Sea Cap 减半）：`_sea_cap_halving_facts` 的炮兵排除扩至 `katy/mortar/mtr`（覆盖 `Sov 19 Mtr Bde` 与 `19.Tk 179.Mtr Rgt`），并跳过 `navalKind`/载运/非地面类型单位（黑海舰队不按地面炮兵计）。
  - P2-5（§3.5c `location`）：`_naval_move_refusal` 目的格解析与 L1 `_action_hex` 同序支持 `path/hexes/hex/target/location`，并同时拒绝亚速海水格与 `AZOV_PORTS`。
  - 用例与验证：`tests/cases/crimea_0507_cases.gd` 由 91 项扩至 107 项（新增亚速海连通判据/黑海不误判、`location` 拒绝与放行、19 Mtr/黑海舰队不触发减半、2a Gd Arty Div 触发减半、07 `move-ground` 进入 F47.11 触发 displaced、05 投影候选 F55.03、被占二选一/移位/移除计轨/轴心无按钮）；定向回归 16 个模块 `1069/1069` 通过（crimea_0507 107、crimea_rules 83、crimea_data 61、crimea_operations 34、series_l2_eastern_works 84、eastern_trial_plugins 30、works_catalog 33、match_session 54、series_naval_actions 166、naval_core 116、naval_combat 36、naval_ports 44、naval_landing 65、naval_ships 41、naval_traceability 99、series_naval_clauses 16）；八项门禁（check-layers/actions/scenarios/series-ui/work-ui/entry-gate/judgements/master-discipline）全部通过。

- 2026-12-25：克里米亚 1943–44 印表、Air/Alert 落账与重建限制（作品层 L3 `works/crimea`；补员/补给表值仍在作品规则模块 `rules/reinforcement_tables.gd`，未新增 L1 通规分支）：
  - 规则依据：克里米亚辅助卡 Axis/Soviet Tables（1943–44 补给/补员表、DRM 与 Notes）、专规 1.10a（Air 恢复或死亡堆重建空军单位、Eq/Air 不可留存、Alert 抽池放置与阵亡回池）、2.1b（Eq 与 1943–44 Pax 仅德军；1943-10-26 起轴心重建仅 Constanta Box；Alert 可落任意轴心 HQ 即使被包围）、1.3d（Constanta Box 名义 HQ）、地图 1.1a（Taman 半岛范围）。
  - `rules/reinforcement_tables.gd`：新增 `PERIOD_APR_MAY_44`、`supply_period_for_date`（苏军 1944-04-08..05-12 走 28/32 tokens 单列，4th Ukr 5 SP + Coastal 2/3 SP）、`constanta_forced`（1943–44 轴心全部 SP 强制入 Constanta Box）、`soviet_taman_supply_drm_window`（1943-01-01..1944-04-01）、`axis_constanta_rebuild_only`（1943-10-26 起）与 `_date_cmp` 年月日分量比较（满足 R7a 母版纪律，无日期字面量）。
  - `runtime/match.gd`：`apply` 外层统一 `_recycle_destroyed_alerts`（阵亡 `isAlert` 回池）；`_complete_phase` 在增援阶段有 `pendingAlert` 时以 `crimea:alert-open` 阻断（无 HQ 则作废）；`_clear_immediate_replacements` 阶段末清 `air`；`_init_alert_pool` 从 `pools.alert` 建池；`_draw_alert_unit` 按权重抽取；`_place_alert_unit` 生成 `isAlert/alertPoolRef` 算子落到任一 Axis HQ 格并清待放置；`_roll_supply` 接入 1943–44 强制 Constanta、苏军 Apr–May 44 列、轴心 4th Ukr/孤立 -2 与苏军 Taman 无轴心地面单位 -5 DRM，并记 `supplyPeriod`/`frontBreakdown`；`_roll_replacements` 接入 Taman 苏控 -2 DRM、Axis 1943–44 `alert` 抽取与 `air` 入待用池；`_rebuild_dead_unit` 拒绝空军与轴心非德军 Eq/1943-44 Pax；`_rebuild_destination` 对 1943-10-26 起轴心直接落 Constanta Box；新增 `_recover_air_unit`（图上受损飞机清 `reduced`/`steps_lost`）、`_available_airbase_hexes` 与 `_rebuild_air_unit`（死亡堆空军落追溯补给且活跃容量富余的本方基地）、只读 `air_replacement_choices` 供投影使用。
  - `view/series_projection.gd`：补给/补员 tooltip 区分 1943–44 强制 Constanta 与苏军 Apr 8–May 12 列；`pendingAlert` 时显示待放置行与本方 HQ 格放置按钮；`Air` 待用结果给出恢复/逐基地重建按钮与日志；`_append_rebuild_options` 与运行层共用 `_rebuild_payment_allowed` 过滤轴心非德军 Eq/1943-44 Pax；本回合新增「Alert 放置」「Air 恢复/重建」日志行。
  - 用例与验证：`tests/cases/crimea_0507_cases.gd` 新增 `_table_1943_cases` 24 项（107→131），覆盖 1943–44 补给列与 DRM、强制 Constanta、轴心 Pax/Eq 限制、Alert 抽取/阻断/放置/阵亡回池/无 HQ 作废、Air 恢复/死亡堆重建及投影按钮/日志；`crimea_0507_cases` 131/131。
  - 文档：`works/crimea/README.md` 与本文同步（04/05/07 条目移除 1943–44 开放项）。
  - 诚实遗留：05 的七个第 4 乌克兰方面军条件增援块（到达掷骰与到场后 Regrouping→Offensive Posture 激活）仍未接线；07「撤离到 Constanta 的 RE」分档因 `BOX_IDS` 无 Romania/Constanta 盒仍恒为 0；07 初设 35 架 `any_airbase` 飞机仍需按初设流程落基地后才会进入 `state.aircraft`（本轮测试以手工注入飞机覆盖 Air 恢复/重建）。

- 2026-12-25（review 修正）：Taman 半岛判据按地图 1.1a 改为陆地块，不再按列号切（作品层 L3 `works/crimea/runtime/match.gd`）：
  - 原文与证据：1.1a 定义「塔曼半岛：刻赤海峡以东、F62.17 以南的陆地」，同条又定义「克里米亚：F16.26 与 F27.23 以南(含)并延伸至 F47.11 的陆地」。海峡斜穿地图（F47.10/F48.10/F49.10 与 F46.07–F49.09 一线为 Kerch Strait/封锁水域），旧判据 `col >= 46 and print_row <= 17` 把海峡西侧的 F46.10（Kolonka）/F46.11/F47.11 误判为塔曼，导致 05 `1943-09-26` 时 F46.10 的轴心单位把苏军补给表 -5 DRM 抵消。
  - 修正：`_is_taman_hex` 改为查 `_taman_hex_set`——从 Taman 城 F48.08 沿陆地格（`on_map`、非 `blocked_water`、非 `Blocked`/`Kerch Strait`、`print_row <= 17` 即 F62.17 以南）求连通块，块一次求出后挂在本次对局地图字典 `_taman_hexes` 上复用；152 格，行 0–16、列 47–63，同克里米亚（含 F45.10/F46.10/F46.11/F47.11/F44.09）无陆路连通。`_taman_soviet_controlled`（2.1b 的 -2 DRM 只看 F48.08 控制权）语义未改动。
  - 用例与验证：`crimea_0507_cases` 131→133，新增「F46.10/F46.11/F47.11 不属塔曼、F48.08/F50.10/F55.09 属塔曼」边界断言，并把 -5 DRM 用例改为按格号点名清塔曼侧轴心单位（不再用被测函数挑单位）、保留 F46.10 轴心单位仍得 `drm=-5,tokens=4`，另加「轴心只在 F48.08 时无 -5 DRM」反向用例；`crimea_0507_cases` 133/133。

- 2026-12-25：07/05 初设 `any_airbase` 飞机落基地走通（作品层 L3 用例收口，运行层与 L1 未改）：
  - 结论：`Match._setup` 的 `base-opening-aircraft` 与 L1 `scripts/rules/series/setup_placement.gd::base_aircraft`（§14.2a/§15.0bD）链路本已完备，缺的是「真实初设流程走通 + 覆盖」——此前 `state.aircraft` 恒为 0，Air 恢复/重建只能用测试手工注入的飞机验证。本轮以真实流程把 07 的 35 架（苏军 27 / 轴心 8）与 05 的 13 架（苏军 7 / 轴心 6）逐架落本方基地，双方确认后正常进入对局第 1 回合。
  - 实测数据：07 开局 `openingAirbases` 26 个（苏军 16 / 轴心 10）、待布设飞机 35 架 + 地面 8 个、初设补给 axis 8 SP / soviet 21 SP；落位后各基地活跃架数均不超过 §14.2a 的 4+等级（如 F10.04 等级 3 → 上限 7）。05 开局 17 个基地、飞机 13 架、无待布设地面单位与初设补给余额。
  - 用例：`tests/cases/crimea_0507_cases.gd` 新增 `_air_setup_cases`（133→201），内含初设全流程桩 `_complete_setup`/`_setup_action`/`_setup_candidates`（按本方基地顺序落飞机、按候选格顺序落地面单位与初设补给，逐方确认）；断言把印刷架数钉死（07 苏 27 / 轴 8、05 苏 7 / 轴 6），并覆盖「全部落基地且 `pendingPlacements` 清空」「进入 `playing`」「每架带本方阵营与基地格」「各基地活跃架数 ≤ 4+等级」，并追加一条真实落位飞机的 §15.1 Air 补员恢复用例（受损 `reduced=true` + `replacements.soviet.air=1` → `recover-air-unit` 复原且消耗 1 点 Air）。
  - 验证：定向回归 8 个模块 1130/1130（crimea_0507 201、series_runtime 500、crimea_rules 83、crimea_0102 113、crimea_operations 34、crimea_data 61、series_l2_eastern_works 84、match_session 54）；十项门禁全部 exit=0（check-layers/actions/scenarios/series-ui/work-ui/entry-gate/judgements/master-discipline/duplicate-scan/clause-coverage，条款 451 已引用 444 + 7 豁免 + 0 未引用）。
  - 层级判断：本项无规则代码改动，只补作品层用例与文档；L1 容量/归属/堆叠判据沿用既有实现，未改 L2 共享层。
  - 诚实遗留（余两项，均在 05/07 作品层 L3）：① 05 的七个第 4 乌克兰方面军条件增援块（到达掷骰 `roll_schedule` 与到场后 Regrouping→Offensive Posture 激活）仍未接线；② 07「撤离到 Constanta 的 RE」分档因 `BOX_IDS` 无 Romania/Constanta 盒仍恒为 0。

- 2026-12-25：05「铁十字」第 4 乌克兰方面军条件增援接线（作品层 L3 规则/运行时 + L2 模块登记 + 用例）：
  - 层级判断：整条流程属剧本印刷日程（到达骰六档、按格整块条目、到场后第 N 回合、激活后的“任何激活回合”块），只出现在 05 Cross of Iron 的 Playbook p17/p18，规则库 `crm_rules_db.json` 无对应条款，因此落 L3；其中「增援到达」「补给落点」「空军基地容量」仍是 L1 既有能力（§13.6/§12/§14.2a），未在作品层重写判据。
  - L3 规则：新增 `works/crimea/rules/fourth_ukrainian.gd`（纯判定、无盘面副作用）：通道常量、`has_flow/blocks_of/block`、`schedule_row(s)/automatic/roll_succeeds`、`note_hex`（从 note 的 `src: Fxx.yy` 取首个格号）、`level_one_airbases`、`supply_placements`、`activation_succeeds`、`due_turn`。
  - L3 运行时：`works/crimea/runtime/match.gd` 在 `open()` 初始化 `state.fourthUkrainian`，新增动作 `roll-fourth-ukrainian-arrival`（仅本方增援阶段、仅印刷窗口日、每日一次）与 `roll-fourth-ukrainian-activation`（2D6 11–12，落点取玩家选的 4 Ukr HQ 格），`_on_turn_end` 推进「到场后第 N 回合」与姿态；到场按块整块落印刷格：先登记 F10.31/F15.29/F34.30 三处 Level-I 基地（各 1T），再落地面条目（15.29 六枚、20.27 三枚、31.28 五枚、10.31/34.30 各一枚），`8th Air Army` 按标记落 F24.34 而不当飞机（首跑曾把它误塞进机位、飞机数变 5，本轮修正）；4 架飞机按「任何乌克兰空军基地」取本块新建基地、按 §14.2a 容量顺序分配。到场第二回合置 Regrouping 并给 `fourthUkrainian` 飞机打 `regrouping` 标记（由 L1 空军消费），激活档转 Offensive 并清标记。
  - L2 登记：条件增援属「有第二个潜在复用者」的专规形态，故在共享契约登记通用模块 id `conditional_arrivals`（不写作品名/专规词）：`scripts/view/series_l2_ui/series_l2_contract.gd` 的 `MODULE_ORDER` 与 `MODULE_SPECS`（必需字段 `rows: ARRAY`）；`works/crimea/view/ui_profile.gd` 置 `enabled=true`，投影侧再以 `FourthUkrainian.has_flow(data)` 收窄，仅 05（数据有 `conditional` 段）启用，03/07 与其两作投影不受影响。
  - 用例：`tests/cases/crimea_0507_cases.gd` 201→245（纯判定 10 项 + 到场整块实测 16 枚/4 架/三处 L1 基地 + 12+8 点 SP + 到场后 25 枚 + 激活档 HQ 格再 +3 枚/+12 点 SP + 非窗口与重复掷骰拒绝 + 投影模块与两个按钮 + Regrouping 生效前拒绝激活 + 投影经共享面板实渲染）。验证：八模块 1194/1194 全过，十项门禁 exit=0。
  - 2026-12-25（本批 review 修正两条）：① 共享 L2 面板 `scripts/view/series_l2_ui/series_l2_panel.gd` 的 `MODULE_TITLES`、`module_has_content`、`_render_module` 三张按模块分派的表原先漏了 `conditional_arrivals`，`_rebuild` 因 `module_has_content` 返回 false 整段跳过，05 的 4 Ukr 行与两个骰子按钮在实机上不可达（只读探针实证：投影 `rows=1 options=1` 而面板 82 条文字里无 4 Ukr）；现补标题「条件增援」、按 `rows` 非空判内容、新增 `_render_conditional_arrivals`（行用 `_kv`、按钮走 `_options_row`），并抽到共享层用例 `series_l2_ui_render_cases` 与 05 实测面板渲染断言。② 激活骰原先在到场当回合同样可掷，可在 Regrouping 生效前拿到「任何激活回合」的 3 枚拆分与 3 SP；按 Playbook「Starting the second turn after arrival … This change in one of two ways」改为 `turn >= arrivedTurn + 2` 才给按钮，运行层同条件返回 `crimea:fourth-ukrainian-regrouping-pending`。
  - 核对结论（不接线）：Withdraw 块（19 Tank Corps 79/202、8-4-5 Gd Cav Div(10)）日期经 p17/p18 原图核定为 5 Mar 1944 档，超出本剧本 36 回合（末回合 1944-01-22），剧本内不可达；05 印刷 Railheads F10.31/F36.35 与 1 Jan 1944 档的「前推到 F13.29/F27.25」需要双端点铁路模型，现有 `state.railhead` 为单端点，留待改造；激活骰的触发条件「轴心地面单位移动/攻击进入任一 Ukraine hex」缺格集几何判据（1.1a 只有文字定义），目前只实现 2D6 11–12 路径。

- 2026-12-25：01「通往克里米亚之门」Phantom Threat 受限单位与轴心 22 Inf Div 释放（作品层 L3 规则/运行时/数据 + 用例；01 仍 locked，未接 UI 投影）：
  - 规则原文与层级判断：Playbook p1 5.1「The Phantom Threat Group & Batov」约束全体苏军地面单位（不是仅印刷 `restricted` 的 4 枚 Group Batov），激活口径五条——在轴心 ZOC 内（含敌堆「moves past」途经一瞬）/ 受攻击或炮击 / 进入预备模式 / Group Batov 第 2 回合（29 Sep 41）/ 第 3 回合（1 Oct 41）苏军移动阶段逐格掷 1 骰（1 = 该格全激活且满 MA，2–6 = 该格全激活但本回合半 MA），该回合苏军移动阶段后全部正常移动与攻击；5 Oct 1941 前重建落场即激活；飞机、舰船（含登陆艇）与 Wagon 豁免；只有已激活单位才可用战略/铁路/海运。p3 初设表脚注与 p15–p16 Axis Order of Arrival 给 22 Inf Div 三枚带 `*` 单位（勘误 F20.26/F24.26/F27.24）释放前不得移动或攻击、任一枚被攻击或炮击全部立即释放、5/8/12/15/19 Oct 逐档掷 1D6（1 / 1–2 / 1–3 / 1–4 / 1–5 命中即全部释放）、22 Oct 无条件释放。以上仅见 01 剧本印刷页，规则库 `crm_rules_db.json` 无对应条款，故整条落 L3；移动力、ZOC、战斗、炮击、突袭、海运与回合驱动全部沿用 L1。
  - L3 规则：新增 `works/crimea/rules/restricted.gd`（纯判定）：`EXEMPT_KINDS`、`has_phantom/batov_turn/activation_roll_turn/rebuild_active_before`（重建截止日只读剧本数据，代码内不写日期字面）、`exempt/phantom_unit/ooa_unit`、`ooa_flow/ooa_schedule/ooa_row/row_automatic/row_releases`、`activation_roll_full`、`is_phantom_active/is_ooa_released/is_restricted`。
  - 数据：`scenarios/01-rite-of-passage/data.json` 的 `meta.phantom_threat` 补 `activation_roll_turn: 3` 与 `rebuild_active_before: "1941-10-05"`；新增顶层 `restricted_release`（title/side/group/hexes 三格/roll_schedule 六档）；`scenario.json` fingerprint 同步重算。
  - L3 运行时：`works/crimea/runtime/match.gd` 开局建 `state.restricted` 账本（active/halfMa/allActive/rollTurn/released）并在每次成功动作后 `_restricted_refresh`（轴心 ZOC 经 `Zoc.enemy_zoc` 归一、`attacked`/`barraged`/`pending` 取受击格、预备标记、印刷激活回合、重建截止日；22 Inf Div 任一枚受击即全部释放）；`move-ground` 与 `plan_movement` 拒绝受限单位；`move-ground` 成功后 `_restricted_watch_move` 按路径格邻格激活苏军（轴心移动模式不投射 ZOC 则不触发）；`_standard_context.unit_stats` 对受限单位置 `canAttack/canBarrage=false` 并注入 `overrunRefusal`；海运侧 `naval-sealift`、`landing-craft-load`（unit 货）、`naval-amphibious`、`naval-beach-assault` 的受限地面单位一律拒绝（`crimea:restricted-phantom`），舰船与登陆艇自身不受限；新增动作 `roll-restricted-activation`（仅第 3 回合苏军移动阶段、每回合一次，按格排序逐格 1 骰，1 点格满 MA、2–6 点格把 `allowance` 折半并记 `halfMa`）与 `roll-restricted-release`（仅轴心增援阶段、仅印刷窗口日，1D6 命中 `releases_on` 或 `automatic` 档即释放）；第 3 回合苏军移动阶段结束时 `_restricted_after_movement` 置 `allActive`；`_on_turn_end` 的 `_restricted_turn_start` 还原上回合半 MA、超期兜底 `allActive` 并按 22 Oct 档自动释放。错误码 `crimea:restricted-rule/-phase/-turn/-rolled/-released/-window/-ooa/-phantom`。
  - 用例：`tests/cases/crimea_0102_cases.gd` 157→159（数据口径、开局账本、未激活拒动/拒攻/拒突袭/拒海运与登陆艇/两栖/滩头突击、ZOC/预备/受击三路激活、Batov 第 2 回合、逐格激活骰与半 MA 还原、第 3 回合阶段结束全解除、重建截止日、22 Inf Div 六档逐种子掷骰与 22 Oct 自动释放、受击即释放）。验证：十三模块 3394/3394 全过（crimea_0102 159、crimea_0507 245、crimea_data 61、crimea_rules 83、crimea_operations 34、series_runtime 500、series_l2_eastern_works 84、works_catalog 33、series_action_planners 709、series_l2_ui 61、series_match 1385、series_l2_ui_render 20、naval_sealift 20）；门禁全过（check-actions/check-scenarios/check-series-ui/check-work-ui/check-entry-gate/check-judgements/check-master-discipline，duplicate-scan 无新候选，clause-coverage 451 条已引用 444 + 7 豁免 + 0 未引用）。
  - 附带修正：上一批 05 4 Ukr 新增 L2 模块 `conditional_arrivals` 时漏改 `tests/cases/series_l2_ui_cases.gd` 的模块数与顺序断言（10→11），修后 61/61。
  - 诚实遗留：① 01 仍 `locked`，`state.restricted` 的 UI 投影与两个掷骰入口未接（解锁前处理）；② 01 剩余专规（Odessa Holding Box 3.6c 完整激活撤离、Optional Play Continuation 的 22 Dec 宣布、Taman Force 落 F48.08、6 架苏机、Amphibious Landing 标记 Ready 等）与 02 Massive Assault / Seaborne Assault Marker / Sea Cap / rail_cap / Odessa、Constanta 盒未接入。
  - 2026-12-25（本批 review 修正）：`match.gd::_apply_action` 的 `ferry-move` 分支原先在全部受限校验之前直接派发 `_ferry_move`，未激活苏军地面单位（如 01 开局 45.10 的 Sov 13 MC Rgt）翻到移动面后可借 §1.4a 刻赤渡轮渡到 F48.08，绕过 5.1「Soviet ground units may not move or attack until they are activated」与 22 Inf Div 脚注「may not move or attack until released」；现于该分支前置 `_restricted_move_refusal`（与 `move-ground` 同口径；只改 L3 运行时，未改 L1），未激活苏军 / 未释放 22 Inf Div 渡运分别返回 `crimea:restricted-phantom` / `crimea:restricted-ooa`，已激活单位渡运不受影响。补 4 条用例（端点有受限单位、可翻面但渡运被拒且留原地、已激活单位同格可渡、22 Inf Div 未释放单位渡运被拒），crimea_0102 159→163；十三模块 3398/3398，七项门禁全过。

- 2026-12-26：02「虎尾」专规特殊规则与 01 两栖登陆禁用（作品层 L3 `works/crimea` + 用例/文档；L1 通规与 L2 共享层未改）：
  - 规则依据：Playbook p3–p5 5.2 Scenario 2（Sea Cap: 3 SP in 1941, 2 SP in 1942；Seaborne Assault Marker starts in Ready box；Soviet player has one Massive Assault during this scenario：在苏军移动阶段宣布，该回合无德军 Reaction，下回合苏军先手，可 double-move；Rail Cap Crimea 0 SP / Taman 1 SP / Axis 2T）与 Playbook p2 5.1（01 Seaborne Assault Marker: Soviet player may not make Amphibious Landings）。
  - L3 规则：`rules/sea_cap.gd::base_values` 支持 `sea_cap_values` 的年份键（1941/1942），保留 `soviet/soviet_1943/soviet_1944` 与标量分支。
  - L3 运行时：`match.gd` 新增 `_merged_scenario_meta`（setup.meta 为底、顶层 meta 覆盖）、`_initial_seaborne_assault`（01 forbidden / 02 ready box）与 `_amphibious_refusal`（`naval-amphibious`/`naval-beach-assault` 在 01 返回 `crimea:amphibious-forbidden`，非 ready 返回 `crimea:amphibious-not-ready`）；`state.massiveAssault` 账本、`_massive_assault_config/_massive_assault_turn` 兼容 01 续玩与 02 剧本专规，`declare-massive-assault` 在 02 无塔曼前置且每剧本一次，`_massive_assault_skips_reaction` 接入 `SupplyPhase.finish`，`_on_turn_end` 用统一账本固定下回合苏军先手。
  - L3 投影：`series_projection.gd` 增 `_append_scenario_massive_assault`（02 显示「大规模突击」可用/已用行与苏军移动阶段按钮，01 仍走续玩模块）；`_crossing` 显示「两栖突击计划」状态（01 禁止 / 02 就绪 Ready）；既有 `_rail` 读取 02 `rail_cap_values` 三行。
  - 用例与验证：`tests/cases/crimea_0102_cases.gd` 新增 `_tiger_special_cases`（19 项），`crimea_0102_cases` 263→282；十三模块全量 `CHECK 3517/3517`；七项门禁（含 `check-judgements`）exit=0；`git diff --check` exit=0。
  - 当时遗留（均已在同日续条补齐）：02 Odessa/Constanta 盒、rail_cap 运行消耗动作、01/02 逐回合随机事件（1.11 随机事件表）；两作当时保持 `locked`。

- 2026-12-26（续）：克里米亚 01/02 批次 3 收尾（03/04/05/07 不改；L1 只新增通用回调，L2 未新增模块）：
  - 规则依据：OCS 1.11 与 Playbook p26–p29 Random Event Table（除迷你剧本外每回合天气后、先手掷骰前掷 1D6，1–4 无事件、5–6 再掷 2D6 查 11–66 全表）；克里米亚专规 3.6d（苏军克里米亚/塔曼两个独立铁路运力不合并）与 5.2 初设（Off-Map Boxes: Odessa and Constanta in use；1941–42 轴心补给表至多 2T 放 Constanta Box）；01/02 `runtime.json` 的 `railCap` 分区值（01 轴心 2 / 苏军克里米亚 2 / 苏军塔曼 1；02 轴心 2 / 苏军克里米亚 0 / 苏军塔曼 1）。
  - L1 通规：`scripts/rules/series/actions/rail_actions.gd` 新增 `cap_key(context, unit, state, side)` 通用 `railCapKey` 回调（缺省仍按 side，不影响斯摩棱斯克/其他作品），`plan_transport` 按回调返回的键扣减 `railCapRemaining`；`works/crimea` 注入塔曼/克里米亚分区判定与 `rail-transport` 动作。`scripts/rules/series/combat_outcome.gd::roll_combat` 增可选 `combat_drm`（只修正 CRT 战斗骰行，不动 Surprise），`actions/combat_actions.gd` 把 `combatModifier` 回执的 `combatDrm` 透传进去，供事件 32「战斗骰（非 Surprise）±1 DRM」按规则落位，缺省 0 不影响既有战斗。
  - L3 规则：新增 `works/crimea/rules/random_events.gd`（Playbook p26–p29 34 条事件表、`triggers`、`code_from_dice`、`available_for_era` 年代过滤）；`works/crimea/rules/sea_cap.gd` 保持年份 Sea Cap 并接入事件减半；`data/catalog.gd::BOX_IDS` 增 `Constanta Box`/`Odessa Box`；01/02 `runtime.json` 增 `railCap` 分区与 `randomEvents.enabled=true`。
  - L3 运行时：`works/crimea/runtime/match.gd` `Match.open` 初始化 `offMap` 盒（02 的 odessa/constanta 为空数组，轴心盒控制；01 保留 Odessa Box 3.6c 专用账本）、`state.railCap/railCapRemaining`、`state.randomEvents/eventTimers/eventTurnMods/eventMarkers`；`_on_turn_end` 天气后、先手窗之前结算 1D6/2D6 随机事件并回满 rail_cap；`_apply_random_event` 覆盖 11–66 全表（意大利巡逻艇 Sea Cap 减半 3 回合、发现补给堆、海上水雷、BB 主炮/筑垒、地震 Interdiction、空中索道、筑垒作业、Su.2 首次/重复 Air、Pax、Simulcast、对方 Air 补员、Inertia 自动先手、Assault Boat +1 AR 一次性、游击队攻势/袭击、Werfer 升级、Re-Roll 一次性、护航 -1 补给/补员 DRM、Hero +1 AR、海岸炮、Reserve 增减、Lend Lease Truck 1T/2T、1943–44 潜艇/游击队年代项等）；`_combat_modifier` 接入事件 32/54/31 修正；`_roll_supply/_roll_replacements` 接入事件 44；`Fix`：`_standard_context` 补 `isDetrainable` 与 `railCapKey` 回调。
  - L3 投影：`series_projection.gd` 天气与状态栏增「随机事件」「同时回合」「事件标记」「事件计数」「铁路运力」行，`offmap_air` 对 02 的 Odessa/Constanta 盒显示轴心可用。
  - 目录与文档：`data/catalog/works.json` 将 01/02 改为 `playable`、`entry=scene`、`scene=res://scripts/view/series_match.tscn` 并更新备注；`works/crimea/README.md` 同步已完成项与剩余细项。
  - 用例与验证：`tests/cases/crimea_0102_cases.gd` 新增 `_late_batch_cases`（02 盒与 Constanta 2T 补给/越界拒绝、01/02 分区 rail_cap 扣减/耗尽拒绝/事件 51 半额回合回满、投影行、随机事件表 34 条与年代过滤、1D6/2D6 调度、事件 11/12/22/31/43/44/51/54/32、回合结束接线），`crimea_0102_cases` 282→306；十三模块 `CHECK 3543/3543`（另跑 6 个战斗模块 498/498，合计 4041/4041）；门禁与 `git diff --check` 复核通过。`tests/cases/works_catalog_cases.gd` 同步 01/02 playable 与锁定数 8。
  - 诚实遗留：01/02 图外航空里程、盒内单位出入图/盒内进攻动作、特殊算子细项未接；05/07 独立入口、06 联动与 9 月联动合并初设保持此前状态。

- 2026-12-26（review 修正）：克里米亚 01/02 批次 3 缺陷修正（L1 只增通用回调，不改作品名/专规词；L2 不新增模块）：
  - L1 通规：`turn_machine.gd::advance_skipping` + `standard_phase_state.gd`/`supply_phase_state.gd` 的 `skipPhases` 通用跳阶段；`air_refit_actions.gd::block_reason` 增通用 `refitBlockedAt` 回调；`barrage_actions.gd` 增 `barrageCostAdjust`/`barrageCostConsume` 成本修正回调并合并 `stateSets`；`rail_actions.gd::route_cost` 增 `trainbustingInZone` 回调供铁路运力读取运输破坏区。
  - L3 规则/运行时：`match.gd` 随机事件 32/66 按 `1 SP=4 tokens` 结算（32 从图上恰扣 4 tokens，66 在 Constanta 放 4 tokens）；事件 14 BB Sevastopol 置 `vpExempt` 且 Hedgehog 升级上限 4（`victory.gd::_unit_damaged` 跳过豁免单位，`_record_hedgehog` 夹到 4）；事件 42 升级后经 `Counter.ground` 重建派生字段（MA 1）；事件 31/32/54 经 `match_ui.gd` 对局面板选项 + `roll_action_extras` 接入真实 `combatModifier`；事件 46 不再自动选基地，`choose-partisan-airbase` 由苏军选择并置 Inactive，`refitBlockedAt` 拒绝该基地 Refit；事件 24 Simulcast 禁止攻击动作并跳过 Reaction/Combat/Exploitation；事件 53 前两次轴心炮击减 2T（可对 `BarrageActions.preview/fire` 生效并扣次数）；事件 61 从库内 7 枚 `Ge KM … Coastal Arty Bn` 选 1 枚实际落轴心港口；事件 52 实际移除合格轴心单位 2 步并记返场回合，场外期间 32/35/36/41/46/51 转无事件，到期返场；事件 16 只累加 `axisTamanSupply` 容量，`_roll_supply` 新增 `tamanTokens` 校验并从本次补给所得中改放 F48.08（不新增总量，控制权须轴心）；事件 62/63 接入轴心 Reserve 标记额度/移用/移除动作与投影；事件 15/32/33 Interdiction 标记带合法 hex 并接入移动 +1 MP 与铁路运力翻倍；`rail-transport` 补调用 `_claim_detrainable`/滩头捕获/受限观察/airBases 翻面/`_sync_ports`。
  - 用例与验证：`tests/cases/crimea_0102_cases.gd` 新增 `_event_rule_fix_cases`，覆盖上述事件与 rail-transport 易手（含真实 `BarrageActions.preview/fire` 折扣和事件 53 扣次），`crimea_0102_cases` 306→323；受影响 26 个测试模块合计 `CHECK 5063/5063`（`crimea_0102_cases` 323、共享 UI/动作 2444、战斗/炮击/空军 916、其余克里米亚/目录/运行时 1380）；七项门禁与 `git diff --check` 通过。

- 2026-12-26（续）：克里米亚 06「达摩克利斯之剑」1 月联动回合机后端与专属事件（L3 `works/linked-campaigns`；L1 通规/L2 共享 UI 未改，06 仍 `locked`、无独立入口）：
  - 规则依据：Crimea Playbook p10–p12 §5.6（与第三冬联动：首回合双方不掷补给/补员表；4 乌克兰方面军 Regrouping 时 3 个 UR 旅在方面军边界内且一回合未动则放随行工兵/机枪旅、UR 移动或方面军转 Offensive 即移除；轴心攻击这些堆叠得该方面军 Regrouping 收益并叠加固有 Level-1 Hedgehog 收益；UR 堆叠受损 UR 旅最后消灭；UR 被消灭则随行旅按成功 Breakout 放若干回合后的回合轨；苏军控制塞瓦斯托波尔两格城市格 +2 VP；苏军克里米亚 Rail Cap 2T、塔曼 2 SP、Sea Cap 3 SP、Reserve 3，轴心 Rail Cap 2 SP、Sea Cap 1 SP、Reserve 2、塞港损伤 4）与 OCS v4.3 §12.8e（成功 Breakout 后重掷 1d6 决定未来返回回合数）、§16.0（Hedgehog 战斗/奇袭收益与 2 级上限）、第三冬 5.0/5.0b（VP 三档与突然死亡）。
  - L3 规则：新增 `works/linked-campaigns/rules/sword_of_damocles.gd`（纯判定，不写盘面副作用）：`UR_STACKS` 三组 UR 旅/工兵旅/机枪旅映射、`SOVIET_SETUP`/`AXIS_SETUP` 印刷初设常量、`first_turn_roll_allowed`、`auxiliary_support`、`stack_defense`、`loss_order`、`breakout_returns`、`victory_outcome`。
  - L3 运行时：新增 `works/linked-campaigns/runtime/january_campaign.gd`（只依赖本层与 `scripts/core`、`scripts/rules` 通用件，无作品交叉引用）：`build(prepared)` 在 `scripts/session/linked_campaigns.gd::prepare("ttw-crimea","january",seed)` 结果上装配 `units`(1068)/`aircraft+airPool`(120)/`markers+markerPool`(257)、`airBases`(86)/`hedgehogs`(39)/有效 `railheads`(13，含 Playbook p11 三个 F 图端点 F13.29/F27.25/F48.08 的按格补足与原始 `railheadMarkers` 10 条并存)/`supplyPoints`(51)/预备队计数(15/10)、铁路海运容量与塞港 4 点损伤、双方方面军姿态（第四乌克兰 Regrouping、滨海首回合 Offensive）、两栖/炮击准备/滩头标记、`urStacks` 三堆叠初态与 `scheduledReturns`/`turnArrivals`；`end_player_turn(game, next_weather)` 驱先手→后手→整回合，进入下回合通过回调调用 `Linked.next_weather`（缺失/失败不改写状态）并挂入按日到达块与到期返场；`move_ur_brigade`/`set_fourth_ukrainian_posture`/`refresh_ur_support`/`ur_stack_defense`/`destroy_ur_stack`/`roll_allowed`/`set_victory_inputs`/`finalize_victory` 覆盖 06 专属事件与终局，未配置独立入口或实盘动作/投影。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd` 新增 `_crimea_06_runtime`（46 项；本模块 48→96），覆盖合并初设装配、railhead 有效端点、首回合禁骰、UR 三堆叠初态/防御收益/损失顺序/移动/转攻势/姿态转回/静止一回合回位、突围返回骰排入第 3/5 回合 dueReturns、先手→后手→天气/日期/到达切换、无天气回调拒绝、27 回合（54 个玩家回合）确定性推进到 1944-04-26 苏军 12 VP 胜、5.0b 轴心 −4/苏军 16 突然死亡与终局后拒绝续推。`linked_campaign_cases` 96/96 通过。
  - 诚实遗留：06 仍不可实盘开局（无动作链/投影/独立入口，目录保持 `locked`）；`january_campaign.gd` 未实现 06 的地面/空军/补给补员动作与第三冬 14 条 VP 来源台账（塞港 +2 VP 与总 VP 档位/突然死亡已接）；9 月联动仍待合并初设；TFB 04/05 遗留、TFB 锁定剧本与第三冬 01–09 实盘验收保持原待办。
  - 2026-12-26（review 修正）：L3 运行时 `works/linked-campaigns/runtime/january_campaign.gd` 的 `set_victory_inputs` 与 `finalize_victory` 入口补终局守卫：`game.over == true` 时返回 `link:06-over`，不改写 `victory`/`outcome`/`victoryInputs`，修复终局后合法输入把 `victory` 退回 pending 而与 `outcome`/`over` 不一致；`tests/cases/linked_campaign_cases.gd` 增 2 项终局后拒绝断言（96→98）。


- 2026-12-26（续）：克里米亚 06 联动第三冬 5.0a 14 条 VP 来源台账（L3 `works/linked-campaigns` + `scripts/session` 注入；L1 通规/L2 共享 UI 未改，06 仍 `locked`、无独立入口）：
  - 规则依据：TTW Exclusive Rules 5.0a（苏军计分来源：5.0 起始分、五个终局控制城市各 +2（Kiev/Odessa/Uman/Vinnitsa/Tarnopol，多格城市须全部控制；每项只记一次）、Rumania 投降 +2、每个被消灭的 Axis Army HQ +1、摧毁 Army Group South HQ +2、地图边缘 A1.18–A1.35 / C13.01–C19.01 单个 Tank/Mech Corps 达 4 RE 各 +2、1 Feb 1944 苏军清整时第聂伯河 Kiev–Dnepropetrovsk 邻格任一轴心战斗单位 −1 与 Nikopol 被占且河南 5 格内另有 ≥10 格被轴心战斗单位占据 −1、可选 58 装甲军部署苏军 +2）、5.0b 突然死亡（≤−2 / ≥16 立即结束）与 TTW Scenarios p12 Scenario 2「The VP tally at scenario start is 2, as the Soviets have captured Kiev (2 VP)」。
  - L3 规则：新增 `works/linked-campaigns/rules/january_victory.gd`：`initial` 建立 14 条 `vpSources` 台账与 start_tally，`credit/_post` 按来源单次/可重复（HQ per each）记账并同步 `victoryInputs`；`settle_cleanup` 在 `date` 命中计分配置时结算第聂伯河邻格/尼科波尔并每次清整检查地图边缘军级 RE（同一 formation 合计）；`settle_end` 按 `board.hexes.city_name` 聚合五城、用 `precredited` 处理预记城市（守住不重复、失守 −2 扣回）并由 `hexControl` 折算塞瓦斯托波尔双格 +2；河段/以南判定在合并地图 `board.edges/neighbors` 上按 `river_class` 与 B8.35 连通分量实现，不跨作品 preload。
  - L3 运行时与注入：`scripts/session/linked_campaigns.gd::prepare` 对 `january` 按 `openings.json.ttwScenarioId` 注入 `openingData.ttwScoring`（`TtwVictory.scoring`）；`works/linked-campaigns/runtime/january_campaign.gd` `build` 要求计分配置并初始化 `vpLedger/hexControl`，`_build_units` 从定义 `combat_category` 与初设 note/`ref` 前缀补 `combat/formation/currentRe`（`编队:` 注记优先，缺失时按 `Sov 5.Gd Tk 20 Gd Tk Bde` 这类军级带分队编号前缀补出，独立旅/团不误认）；新增 `set_hex_control(_printed)`、`settle_soviet_cleanup`（`end_player_turn` 苏方回合末自动调用）、`record_hq_loss`、`record_rumania_surrender`、`record_optional_deployment`；`finalize_victory` 在非 manual 时自动 `settle_end`；旧 `set_victory_inputs` 改为 manual 覆盖（不破坏既有 27 回合人工输入用例）。
  - 数据修正：`works/third-winter/data/campaign-scoring.json` 的 `02-gotterdammerung.endCities` 补 `"precredited": ["Kiev"]`（按上述 Scenario 2 原文，起始 2 VP 已含 Kiev，终局守住不重复 +2、失守扣回 −2；此前遗漏会使 TTW 02 终局多计 Kiev 2 VP）；`works/linked-campaigns/data/openings.json` january 条加 `"ttwScenarioId": "02-gotterdammerung"`。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd` 新增 `_crimea_06_vp_ledger`（24 项；`linked_campaign_cases` 98→122），覆盖 14 条来源初始化与预记 Kiev、初设编队注记/ref 前缀补全、非 2 月 1 日不计时点、苏方回合末自动第聂伯河邻格 −1 且单次去重、尼科波尔 9/10 格门槛与同日合并结算、地图边缘 3/4 RE/A1 与 C13.01–C19.01、非坦克集团军排除、同一军注记/ref 两种写法归一合计、终局五城含 Sevas+2=12 苏胜、预记 Kiev 失守 −2、多格城市须全控、HQ/AG South/罗马尼亚/可选 58 装甲军逐项与单次限制、非法来源拒绝、台账累计 16 触发突然死亡与终局后拒绝；`linked_campaign_cases` 122/122 通过（同时通过 `dnieper_cleanup_cases` 42/42、`ttw_scenario_end_cases` 70/70、`scenario_02_data_cases` 27/27、`scenario_02_work_cases` 70/70、`works_catalog_cases` 34/34；`check-actions`/`check-scenarios`/`check-series-ui`/`check-work-ui`/`check-entry-gate`/`check-master-discipline` 六项门禁 exit=0，`git diff --check` exit=0）。
  - 诚实遗留：06 仍不可实盘开局（无动作链/投影/独立入口，目录保持 `locked`）；`january_campaign.gd` 未实现 06 的地面/空军/补给补员动作与 L3 投影；9 月联动仍待合并初设；TFB 04/05 遗留、TFB 锁定剧本与第三冬 01–09 实盘验收保持原待办。

- 2026-12-26（review 修正）：06 联动初设战斗分类/RE、初始控制与第聂伯河段口径修正（均属 L3 `works/linked-campaigns` 数据/规则/运行时，L1/L2 未改）：
  - L3 数据：新增 `works/linked-campaigns/data/january_unit_values.json`（1,477 个联动算子按名索引的 `combat/re`；TTW 取各开场包定义与 02 的 `printedRe/combat`，02 优先、其余包补 22 个 02 包外单位、6 个仅见 `units_formation.json` 的军级编队标记按非战斗 0 RE；CRM 取源 profile `RE` 与 `_with_naval_fields` 口径，缺省 1.0；按 OCS v4.3 §3.2–3.3 判定战斗单位：地面含战斗力者、HQ 与炮兵均为战斗单位，卡车等非战斗运输与编队/飞机/舰队不计）；新增 `works/linked-campaigns/data/january_initial_control.json`（TTW 02 `opening.hexControl` 211 条印刷格归属，含基辅五格苏军、敖德萨/文尼察/塔尔诺波尔轴心）。
  - L3 数据加载：`works/linked-campaigns/data/crimea_opening.gd` 校验并合并两张数据表写入 `unitDefinitions[].combat/re`，将初始控制印刷格经 `Map.to_world` 映射为世界格写入 `openingData.initialHexControl`；缺失/非法条目拒绝装配。
  - L3 运行时：`works/linked-campaigns/runtime/january_campaign.gd` 的 `_build_units` 直接采用定义中的 `combat/re`（不再按 `combat_category` 猜分类、不再默认 RE 1.0）；`build` 从 `initialHexControl` 初始化 `game.hexControl`，不再清空；预记基辅终局未失守则保留起始 2 VP、失守才扣回。
  - L3 规则：`works/linked-campaigns/rules/january_victory.gd::dnieper_span` 改在 `dnieper_reach` 集合内用 `board.neighbors` 全相邻格 BFS（仅要求两端在河段内），与第三冬 `DnieperRiver.span` 的 55 格完全一致；位于河段格内的轴心战斗单位不触发邻格 −1 VP；删除不再使用的 `NON_COMBAT_CATEGORIES` 与河边专用邻接辅助。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd` 增 6 项断言（128/128）：初始控制 211 格与基辅五格苏军/敖德萨三格轴心、23.Tk 真实 `combat/re` 与卡车非战斗/迫击炮/HQ/海军团分类/CRM RE、河段 55 格含 D34.29、河段格内轴心单位不触发 −1、23.Tk 三旅+SU 3.5 RE 不计与增补 457 迫击炮团 4.5 RE 记 +2、无操作终局保留基辅预记 2 VP、显式失守基辅仍扣回 −2；`linked_campaign_cases` 128/128 通过，受影响回归与门禁复验见批次记录。

- 2026-12-26（续）：克里米亚 06 联动 1 月增援到达结算（L3 `works/linked-campaigns`；L1 通规/L2 共享 UI 未改，06 仍 `locked`、无独立入口）：
  - 规则依据：Crimea Playbook p10–p11 与第三冬 OOA 合并出的 `works/crimea/data/source/january-link.json` arrivals（141 块 / 26 个日期 / 346 条目），条目只带印刷 channel 不带格号；OCS v4.3 §13.6（增援到达落本方军级/集团军级 HQ 或空军基地）与 §14.2a（空军基地活跃飞机上限 = 基地等级 +4）。
  - L3 规则：新增 `works/linked-campaigns/rules/arrivals.gd`（纯判定、无盘面副作用）：`CHANNELS` 把印刷 channel 归一为落盘类别（`any front hq`/`any army or army group hq` 含 Hungarian maps A/B 变体 → `hq`；`any airbase`/`any air base` → `airbase`；`available` → `available`；`add to dead pile` → `deadpile`；`rvgk 1 or 2` → `rvgk`；`Sevastopol` → `sevastopol`；`withdraw` → `withdraw`；`variable` 与可选规则 4.1 的 `Lviv or within 10 hexes…` 各自单列）、`placement_of/needs_choice/skippable/block_key/quantity/is_resource/refusal/placement_refusal/airbase_capacity`。
  - L3 运行时：`works/linked-campaigns/runtime/january_campaign.gd` 新增 `arrivalLog/arrivalPool/withdrawn/arrivalSeq` 账本与 `arrival_blocks(game, side)`（当前日期 + 当前行动方、已结算块不再列出、逐条目带 `inPlay`/`resource`）、`settle_arrivals(game, key, choice)`（撤离按同 ref 在场单位移盘面并记台账、`available` 记预备队计数/离图池、`add to dead pile` 直接进死堆、`hq` 校同方军级/集团军级 HQ 格、`airbase` 校本方基地并按等级 +4 查活跃机数后落 `aircraft`、`sevastopol` 校 F10.03/F10.04 且本方控制、`rvgk` 由 choice 指定 RVGK-1/2 盒、其余地面条目按 `arrivalSeq` 生成 `jan:r:*` 并回写 `unitsByRef`）；`variable`/可选 4.1 分别返回 `link:06-arrival-variable` / `link:06-arrival-optional`，同一 ref 已在合并初设盘面时按「已由初设吸收」跳过并留痕（1 月表 328 个不同 ref 中 89 个与合并初设重叠，均按此跳过）；到达块无任何可落盘条目且无跳过记录时返回 `link:06-arrival-empty`。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd` 新增 `_crimea_06_arrivals`（24 项；`linked_campaign_cases` 128→152），覆盖首回合 8 块（3 个前线 HQ + 5 个撤离）、channel 大小写无关映射、未登记/`variable`/可选 4.1 拒绝、§14.2a 容量、HQ 落点错方/缺格/正常落盘与重复拒绝、首回合 11 枚撤离条目均不在合并初设故结算为无操作留痕、注入在场单位验证撤除写台账、1944-02-12 同日 RVGK 与死堆块（无盒号拒绝、按盒登记、重复拒绝）、1944-03-05 `variable` 与 1944-04-12 可选 4.1 拒绝、1944-01-29 塞港到达在苏控时被拒；`linked_campaign_cases` 152/152 通过（4.7.2）。
  - 文档：`works/linked-campaigns/README.md` 补 06 到达口径与诚实遗留（无阶段机，仅按「当前日期 + 当前行动方」放行；`variable` 与可选 4.1 待裁决；首回合 11 枚撤离条目与合并初设不重叠）。
  - 诚实遗留：06 仍不可实盘开局（无动作链/投影/独立入口，目录保持 `locked`）；`variable` 块（1944-03-05 轴心 113 Inf Div / 1 Mtn Div）与可选规则 4.1 的 27 条目尚无裁决口径；9 月联动仍待合并初设；TFB 04/05 遗留、TFB 锁定剧本与第三冬 01–09 实盘验收保持原待办。

  - 验证口径：`check-layers` / `check-judgements`（228 条白名单）/ `check-actions` / `check-scenarios` / `check-series-ui` / `check-work-ui` / `check-entry-gate` / `check-master-discipline` / `duplicate-scan` / `clause-coverage` 全 exit=0；`save_resume_cases` 单模块 89/89。Godot 4.8 全量 20825/20873，48 条失败经单独复跑 08 六包（`tests/runner.gd` 仅传 `08-opening-data/scorpion/supply/terrain/trace/arrivals`）原样重现，全部是 `axis-off-map.counters[*]` 的辅助卡坐标与数量断言（如 `counters[0].x 338.0 ≠ 256`），本批次改动只落在 `works/linked-campaigns` 与文档，未触及 `works/third-winter` 数据与视图代码，故判定为 4.8 与本项目 pin 的 4.7.2 之间的辅助卡版面漂移，属既有环境差异；4.7.2 全量因 `save_resume` 段挂起（仓库已知）未能跑完。

- 2026-12-26（review 修正）：06 增援到达 F1–F4（L3 `works/linked-campaigns`；L1 通规/L2 共享 UI 未改，06 仍 `locked`、无独立入口）：
  - F1 HQ 级别：`arrivals.gd` 新增 `hq_level`（按算子名：`… Front` → 方面军、`… Army` → 集团军、`AGS`/`Army Group` → 集团军群，其余军/空军/合成司令部返回空串）与 `hq_site_ok`（苏军只认方面军级、轴心只认集团军/集团军群级），不再用 `ref.contains("HQ")`；对照 CRM Soviet OOA「Appear at a Front HQ location」与第三冬 `works/third-winter/rules/campaign_arrivals.gd` 的 `front-hq`/`army-or-army-group-hq` 判据（CRM `profile.hq_kind` 对军级也给 `army`，不可用）。`CHANNEL_PANELS`/`panels_of`/`hex_in_panels` 接 Hungarian maps A/B 变体：HQ 落点须在 A/B 图上，越图返回新错误码 `link:06-arrival-panel`。
  - F2 条目按类别分流：`arrivals.gd` 新增 `entry_kind(definition)`（`category=air` → `air`、`special` → `marker`、其余 `ground`）；`january_campaign.gd::settle_arrivals` 按类别分派 `_place_arrival_air` / `_place_arrival_marker` / `_place_arrival_unit`（后两者带类别 guard）；`any front hq` 通道里的飞机条目（1944-02-05 `Sov IL.4 Naval Torp`、1944-02-08 与 1944-03-05 `Sov Li.2`）不再落 `units`，须给本方空军基地格（只有飞机条目的块 `hex` 直接当基地格，飞机+地面混合块由 `airHex` 另给），给 HQ/非基地格返回 `link:06-arrival-airbase`。
  - F3 `inPlay` 只看合并初设：`build` 新增 `setupRefs`（`_setup_refs`：初设地面单位 + 已落盘飞机；离图 `airPool` 不算），同 ref 异日再到的飞机不再按「已在场」跳过——1944-02-19 与 1944-03-22 两架 `Yak.9`、2/8 与 3/5 两架 `Li.2` 均各落 1 架。§14.2a 容量 `need` 只计本块实际会落盘的 `air` 条目。
  - F4 标记条目（2026-12-26 复核更正）：`8th Air Army HQ Marker` 在 1944-04-01 的块实为第三冬苏军 OOA 第 3–4 页的「Withdraw 8th Air Army (4th Ukr) Air Units」，已改数据为 `withdraw`（见本文件末尾复核修正条）；运行时对 `category=special` 条目的 `_place_arrival_marker` 落盘路径保留，但 1 月到达表已无此类到达条目。
  - `quantity` 兼容数字字符串 qty（如 `"1"`）。
  - 用例与验证：`tests/cases/linked_campaign_cases.gd::_crimea_06_arrivals` 24→38 项（`linked_campaign_cases` 152→166，4.7.2）：HQ 级别纯函数与盘面选格、苏军集团军级/轴心军级 HQ 格被拒、轴心集团军级格可结算、Hungarian A/B 越图拒 `link:06-arrival-panel` 与 A/B 图内结算、IL.4 给 HQ 格拒 `link:06-arrival-airbase`/给基地格落 aircraft 且 units 不变、Li.2 两批与 Yak.9 两批均落盘、marker 落 markers 且 aircraft/units 不变、6 架 IL.2 在已驻 5 架的 2 级基地超容量被拒、异日同 ref 注入飞机不再跳过；`linked_campaign_cases` 166/166、`save_resume_cases` 89/89、`crimea_data_cases` 61/61；`check-layers` / `check-judgements`（228 白名单）/ `check-actions` / `check-scenarios` / `check-series-ui` / `check-work-ui` / `check-entry-gate` / `check-master-discipline` / `duplicate-scan` / `clause-coverage` 全 exit=0。
  - 文档：`works/linked-campaigns/README.md` 到达口径段同步（HQ 级别、A/B 图限定、条目类别分流与 `airHex`、`setupRefs`、`link:06-arrival-panel`、容量只计飞机条目）。
  - 诚实遗留：同前（06 仍 `locked`、无动作链/投影/独立入口；`variable`/可选 4.1 待裁决；9 月联动待合并初设）。（已解决：`8th Air Army HQ Marker` 重复并非初设吸收口径问题，而是 1944-04-01 那 6 个 `any airbase` 块属 OCR/解析误判；按 OOA 原文改为一个 `withdraw` 块后，结算撤掉合并初设盘面那枚 marker 与 8th Air Army 飞机，不再重复落盘。）
- 2026-12-26（续）：批次 4 TFB 04/05 遗留补齐（只改 L3 `works/tfb` + 文档；L1 通规、L2 共享专规 UI 未改）：
  - 规则依据核对：04 剧本册 Set-Up（「Reinforcements: Per Order of Arrival listed after the setup. Ignore the Campaign OOA.」）与其后 OOA 唯一一条「5 Apr 44 / Any detrainable hex / 3-5-5 Tiger Co (2/505)」、04 苏军条款「off-map Air Base 40 hexes from the east edge… refit air units at no cost… unlimited capacity… No air combat is possible」、05「Reinforcements: None」；OCS v4.3 §13.6（到达不得延迟）、§13.6b（到达可停在 EZOC）、§14.11（基地转移 2× 航程，战斗机正常航程内保持激活，其余转非激活）、§15.1A（整备在飞机整备阶段）、§14.2a/18.2a（空战不涉图外盒）。04/05 原剧本 `barrageMarker.available=false`，故 §3.4「方面军炮兵弹幕步损目标方选损」对 04/05 不适用（其余剧本仍列后续核对）；整编覆盖与战斗结算接线已在前批完成，本轮复核无新增缺口。
  - L3 规则（纯判定）：`works/tfb/rules/reinforcements.gd` 增 `arrival_hex_allowed(channel, facts)`（渠道 `Any detrainable hex` 要求剧本范围内、可卸车格、无敌方战斗单位；其它渠道不放行）；新增 `works/tfb/rules/airfield.gd`：`box_of(config, side)`（图外基地归属）、`refit_verdict(facts)`（限盒内、飞机整备阶段、非激活、剧本声明免费整备，不限容量）、`transfer_verdict(facts)`（两倍印刷航程，复用通规 `aircraft.gd::transfer_range_ok` 与 `transfer_keeps_active`）。
  - L3 运行时 `works/tfb/runtime/match.gd`：`open()` 加 `state.arrivalsPlaced` 台账；`_pending_arrivals`（按印刷日期+阵营列出未落盘条目，键 `date|side|组序|条目序`）/`_arrival_hex_facts`/`_arrival_hexes`/`_apply_tfb_arrival`（动作 `tfb-arrival-place`：仅当前行动方增援阶段、`tfb-arrival-hex` 挡非法落点、按 `Counter.ground` 建算子入 `state.units`、记台账、重复放置 `tfb:arrival-none`）；`_complete_phase` 增援阶段在收口前统一查 `_pending_arrivals`（苏军沿用原检查、轴心分支新增，错误码 `tfb:arrivals-open`）；`_offmap_air_config`/`_offmap_air_distance`（替掉 `airBoxDistance` 闭包内重复算法，40 格 + 东界 C35.05–C35.27 带最近六角距）/`_friendly_airbase_hexes`/`_apply_air_refit_box`（`tfb-air-refit-box`：整备阶段盒内本方非激活飞机全部转激活，无付款、无容量）/`_apply_air_transfer`（`tfb-air-transfer`：移动阶段盒↔地图本方基地，须激活飞机，校验本方基地、2× 航程与激活规则，写回 `state.aircraft` 或 `state.airOffMap`）；`standard_options` 增 `arrivals` 与 `airBox`（整备阶段 `refitReady`；移动阶段 `boxPlanes`/`mapPlanes`/`mapBases`）。
  - L3 投影与对局控件：`works/tfb/view/series_projection.gd::_arrival_rows` 在补员窗口列当日到达条目与「待放置（渠道）/已到达 格」状态（键与运行层台账一致）；`works/tfb/view/match_ui.gd` 增 `fill_arrival_controls`（每条目一行：合法可卸车格 OptionButton +「到达」按钮，23+ 格不挤占 L2 按钮行）与 `fill_air_box_controls`（整备阶段「整备全部 N 架」；移动阶段「图外空军基地 → 地图基地」飞机/基地双下拉 +「转场」及「地图基地 → 图外空军基地」飞机下拉 +「转场」）。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 新增 `_tfb04_arrivals_and_offmap_air`（31 项；`tfb_rules_cases` 166→197）：到达渠道纯判定四类、图外基地归属/整备三类拒绝/转场航程与激活判定、04 5 Apr 到达选项与 `tfb:arrivals-open` 闸门、越界/错方/合法落盘/台账键/重复拒绝/选项消失/结清配额后可收口、04 仅苏军有图外基地、轴心整备被拒、`airBox` 整备与移动投影、C18.12 距离 57、非基地落点被拒、Yak.9（F/81）57 格转场保持激活、IL.2（T/48）57 格转场转非激活、非激活飞机不得转场、C18.12 转回盒仍激活；`tfb_rules_cases` 197/197、`tfb_opening_cases` 51/51、`series_runtime_cases` 500/500、`series_l2_eastern_works_cases` 85/85、`works_catalog_cases` 34/34；十道门禁全 exit=0（`check-judgements` 白名单 228→227：`aircraft.transfer_range_ok` 已由 `airfield.gd` 接线并摘除）。
  - 文档：`works/tfb/README.md` 04 段与 §§1.6–2.5 行同步（到达表、图外空军基地整备与转场、后续核对列改「其它剧本的印刷补给／补员／到达表」「初设进场空军的激活态默认值」）；`data/catalog/works.json` 04 备注更新（补 KG 链与姿态覆盖、到达表与图外基地转场，删「KG 标记链待补」）与 05 备注注明到达表为空、无图外基地。
  - 诚实遗留：TFB 初设进场飞机未记 `active` 默认值（`state.aircraft`/`airOffMap` 行无 `active` 键，本批转场/整备按「非激活」读取，是否让初设飞机默认激活待裁决）；04 的 AGN/AGS 自动推进、其余剧本的到达渠道（`Any Army or Army Group HQ`/`Any Front HQ`/`At any Air Base` 等）与印刷补给/补员表仍在后续核对表；批次 5（TFB 锁定剧本 03→02→07→01→06）与批次 6（第三冬 01–09 实盘验收）尚未开始。
- 2026-12-26（续）：批次 5 第一步 TFB 03「维捷布斯克：冬季围城」运行层 + 投影 + 目录解锁（只改 L3 `works/tfb` + `data/catalog/works.json` + 文档；L1 通规、L2 共享专规 UI 未改）：
  - 规则依据核对：剧本 3 原文（TFS Scenario Book pp.19–22：6 回合 15 Dec–1 Jan、B 图边界东 B31.16–B31.35 / 南 B7.16–B31.16 / 西 B7.16–B7.35、轴心先布设苏军先手（`first_player=soviet`/`setup_order=axis`）、轴心每回合 4 SP + 2 Pax + 1 随机 Alert（1–3 从 AG/PG 池抽 1 枚）、苏军每回合 3 SP 可变补员（任意 Trace 内集团军 HQ，不含方面军 HQ）、29 Dec 十条撤编、到达表 15 Dec 三枚 `Ge 1/505–3/505 Tiger Co`（Any detrainable hex）与 19 Dec `1x Tiger Repl` + `Ge HQ 3 Pz Army`、维捷布斯克两格守备队已激活 Polotsk 未激活、双面三级空军基地、胜利三档）；2025-03-17 勘误（15–26 Dec Freeze+有限飞行、29 Dec–1 Jan Deep Freeze+禁飞、B8.15/B10.15 “etc.” 可玩格）；OCS v4.3 §13.6/§13.6b（到达不得延迟、可停 EZOC）、§12.5/§13.6、§3.3a–3.3e（方面军姿态与整编）、§14.1a；TFB 专规梳理 1.7c（撤编）、3.3a–3.3e。
  - 配置：新增 `works/tfb/scenarios/03-vitebsk-winter-siege/runtime.json`（weather `freeze/limited/ice`、`weatherByDate` 6 天、`turnDates`、`bounds` B 图 7–31 列 16–35 行、`extraPlayableHexes` B8.15/B10.15/B20.15/B24.15、`victoryMode=vitebsk`、`objectiveHexes` 两格、`frontHqs`/`frontAirArmies`、`frontPosture=offensive`/`frontPostureTurns=4`/`postureDateLimit=1944-03-01`、`sovietArrival {sp:3,pax:0,at:"armyHq"}`、`axisReinforcement {sp:4,pax:2,alertDraws:1}`、`initialTokens` 空、`barrageMarker.available=false`）；`setup.json` 增 `active_garrisons`（B18.18/B18.19）与 13 条 `random_alerts` 的 `kind`（pg_ag 8 / infantry 5）、双方三级基地；`scenario.json` 同步 `setup.json` sha256（`cab096e5…f368`）。
  - L3 规则：`works/tfb/rules/victory.gd::vitebsk(facts)` 三档（苏军占两格决定性胜利；轴心占一或两格且处于无需 Kessel HQ 的追溯补给轴心胜利；其余苏军小胜）；到达渠道沿用 `rules/reinforcements.gd::arrival_hex_allowed`。
  - L3 运行时 `works/tfb/runtime/match.gd`：open 写 `sovietArrival`/`arrivalGrants`/`withdrawals`；`_front_hq_refs/_units/_unit` 解析多面军；开局面军姿态（两面军均进攻第 4 回合）、§3.3c 进攻姿态面军 HQ 禁地面移动（`tfb:front-hq-move`）、整编转姿态与铁运 entries（多面军铁运须带 `unitId`）；`_apply_axis_reinforcement` 增 `tfb-reinforce-pax`（失败码 `tfb:reinforcement-pax`）；`_soviet_reinforcement_status`/`_legal_soviet_army_hqs`/`_soviet_reinforcement_options`/`_apply_soviet_reinforcement`（`tfb-reinforce-soviet-sp {hex,sp}`，失败码 `tfb:reinforcement-window/-config/-hq/-sp`）；`_on_turn_end` 调 `_apply_scheduled_withdrawals`（`state.withdrawals` 台账 + 死堆清理）与 `_apply_arrival_grants`（幂等记账 `src: 1x Tiger Repl` → `state.arrivalGrants`）；`_pending_arrivals` 跳过 `phase!="reinforce"` 与 `kind in ["rp","withdraw"]`；`_complete_phase` 苏军闸门 `tfb:front-regroup`（满 9 回合须转整编）与 `tfb:soviet-reinforcements-open`（3 SP 未放完）；`_vitebsk_facts`/`_axis_kessel_in_range`/`_settle_terminal` mode `vitebsk`；`_in_play` 支持 `extraPlayableHexes`；`_friendly_airbase_hexes` 含三级基地；`_front_rail_front` 收紧：多面军无 `unitId` 不再默认第一张卡（`tfb:front-rail-unit`），单面军可省略。
  - L3 投影与控件：`works/tfb/view/series_projection.gd` 03 投影（多面军 `_front_card`、`_replacement` 轴心 Pax/苏军补员/撤编/到达补员记账行与按钮、`_arrival_rows` 分支与 `null`/`src: ` 前缀处理、`_weather_victory` 按 level 匹配、`_score_rows` vitebsk 三行与 `_score_text`）；`works/tfb/view/match_ui.gd` 盘面纳入 `extraPlayableHexes`、`fill_front_rail_controls` 多行 entries、`_friendly_airbases` 含 level3。
  - 目录与文档：`data/catalog/works.json` 03 → `playable`/`entry=scene`/`scene=res://scripts/view/series_match.tscn` 并写备注（含 Kessel HQ 与要塞单位尚未接线）；`tests/cases/works_catalog_cases.gd` locked 8→7、03 进入可玩清单、备注断言（34→35）；`works/tfb/README.md` 改「03、04、05 已接通共享对局入口」+ 03 段 + §§1.6–1.7 表行；本方案。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd::_tfb03_vitebsk`（+37，234/234）；`tests/cases/series_runtime_cases.gd::_tfb03_vitebsk_flow`/`_tfb03_bases`/`_tfb03_drive_supply`/`_tfb03_relieve_stacking`（+169，669/669）；`tests/cases/series_l2_eastern_works_cases.gd::_tfb03`（+18，103/103）；`tfb_opening_cases` 51/51、`works_catalog_cases` 35/35；十道门禁全 exit=0（`check-judgements` 白名单 227：测试侧改用 `_tfb03_re` 自算 RE，避免新测试直接调只在模块内复用的 `Stacking.unit_re` 而把它变成「只有测试」）。
  - 诚实遗留：`free_sp`（axis 3 / sov 5）无运行层；`extraPlayableHexes` 仅 B8.15/B10.15/B20.15/B24.15（勘误 “etc.” 其余 row-15 可玩格待核）；Kessel HQ（3 Pz Corps）与要塞单位 2 枚未建算子，胜负判定按场上 HQ 印值投送范围近似 Kessel 覆盖（半径缺省 2）；`arrivalGrants` 的 `1x Tiger Repl` 仅记账无消费；两方面军共用全盘边界，整编限制按「任一方面军整编即全局限制」偏严近似；`sovietArrival.at=armyHq` 且 pax=0；Truck Extenders/Reserve 5/Rail Cap None 未额外接线（`railCapRemaining` 缺省 -1，整编面军铁运视为不限，与 04/05 同口径）；`_apply_arrival_grants`/`_pending_arrivals` 的 `group_index` 与 `_arrival_rows` 的 seq 在「同日期同方多组混排」时可能错位（03 未触发）；T1–T5 苏军未加油机械化军不能移动（规则正常）。批次 5 余下剧本 02→07→01→06 与批次 6 尚未开始。
- 2026-12-26（review 修正）：两处按规则原文修正（只改 L3 作品层：`works/tfb` 剧本配置与 `works/linked-campaigns` 数据/运行时/规则注释；L1 通规、L2 共享专规 UI 未改）：
  - TFB 03 勘误可玩格漏 `B20.15`：`works/tfb/scenarios/03-vitebsk-winter-siege/runtime.json` 的 `extraPlayableHexes` 补 `B20.15`（勘误 p1「B8.15, B10.15, etc. are playable」，`B20.15` 上正有初设 `Ge 256 Inf Div`，此前被 `TfbMatch._in_play` 判出局，盘面 `board_model` 剔除该师且 `GroundMove.plan` 返回 `move:outside`）。`_in_play` 与 `match_ui._scenario_hexes` 都按该配置取格，补格后该师在盘面可见并可正常出发；`works/tfb/README.md` 03 段与诚实遗留、本方案 03 配置/遗留条同步。
  - 06 联动 `8th Air Army HQ Marker` 重复根因：1944-04-01 苏军那 6 个 `any airbase` 块（marker + 6 IL.2 / 2 La.5 / 1 La.5 Gd / 3 Yak.7b / 1 Yak.9）是把第三冬苏军 OOA 第 3–4 页「Withdraw 8th Air Army (4th Ukr) Air Units」误解析为到达；`works/crimea/data/source/january-link.json` 合并为 1 个 `withdraw` 块（14 条），到达块 146→141、条目仍 346。合并初设盘面那枚 marker（D32.03）与 `airPool` 中 11 架 8th Air Army 飞机不再重复落盘。
  - L3 运行时 `works/linked-campaigns/runtime/january_campaign.gd::settle_arrivals` 的 `withdraw` 分支按条目类别分流：地面（`units` 置 `hex=""`/`status="withdrawn"`，原逻辑）、盘面标记（从 `markers` 移除）、飞机（在盘 `aircraft` 同地面置 withdrawn，在池 `airPool` 移出池）；同 ref 的在场条目随首个同名条目一并撤除、后续同名条目记 `not-in-play`，均记 `game.withdrawn` 与 `entry_log.withdrawn`；`rules/arrivals.gd` 块数注释与 `works/linked-campaigns/README.md` 到达口径段同步。
  - 用例：`tests/cases/tfb_rules_cases.gd::_tfb03_vitebsk` 改 `_in_play("B20.15")` 为真并加初设 Ge 256 Inf Div 在 B20.15、`plan_movement` 不再 `move:outside` 断言（234→236）；`tests/cases/series_l2_eastern_works_cases.gd::_tfb03` 加 `_scenario_hexes`/`board_model` 含 B20.15（103→104）；`tests/cases/linked_campaign_cases.gd::_crimea_06_arrivals` 把「8th Air Army HQ Marker 落 markers」改为「1944-04-01 块为 withdraw（marker 1 + 飞机 13）、结算撤盘面 marker 与池中 11 架飞机共 12 项、同 ref 余下 8 条记 not-in-play」，容量用例改为合成注入 6 架 IL.2 的 `any airbase` 块；合并初设块数断言 146→141。
  - 验证：`tfb_rules_cases` 236/236、`series_l2_eastern_works_cases` 104/104、`linked_campaign_cases` 167/167、`crimea_data_cases` 61/61、`tfb_opening_cases` 51/51、`series_runtime_cases` 669/669、`works_catalog_cases` 35/35、`dnieper_cleanup_cases` 42/42、`ttw_scenario_end_cases` 70/70、`scenario_02_data_cases` 27/27、`scenario_02_work_cases` 70/70；十道门禁全 exit=0（`check-judgements` 白名单 227）。
  - 范围外提醒（未改）：`works/third-winter/data/packs/02-opening-data.json` 与母库 `D:\war game\OCS各作数据库\OCS第三个冬天\scenarios\02-gotterdammerung\reinforcements.json` 中同样的 8th Air Army `any airbase` 误分类属第三冬 02 旧账，待裁决是否一并按 withdraw 修。
- 2026-12-26（续）：批次 5-4 TFB 02「解放攻势」运行层 + 投影 + 目录解锁（只改 L3 `works/tfb` + `data/catalog/works.json` + 测试与文档；L1 通规、L2 共享专规 UI 未改）：
  - 规则依据核对：剧本 2 原文（TFS Scenario Book pp.10–18：27 回合 26 Jan–26 Apr、A–D 四图、轴心先布设苏军先手、26 Jan 为 1st Belo 进攻第 3 回合 / 1st Baltic 进攻第 4 回合 / Western 与 2nd Belo 在 “Ready” box（记整编第 3 回合）、首回合 1.8a Freeze/No Flight/River Ice、其后掷骰与 4 月连续 3 次 Mud 立即终局、§3.3c–e 姿态窗口与同时最多两面、1 Mar 1944 起限一面、进攻最少 3 回合最多 9 回合、整编最少 3 回合；§2.4g Heinrici Defense Bases 抽签格；到达表渠道 Any Front HQ / Any Army or Army Group HQ / At any Air Base / 点名印刷格；5.0a 净 VP 计分与 ≥6/≤3 阈值）、OCS v4.3 §13.6/§13.6b（到达不得延迟、可停 EZOC 不得落敌战斗单位格）。
  - 配置：新增 `works/tfb/scenarios/02-liberation-offensive/runtime.json`（`weather` freeze/none/ice、`weatherByDate` 仅 1944-01-26、`turnDates` 27 项、`bounds.panels` A–D、`victoryMode=campaign`、`frontHqs` 四面、`frontPostures` 四面初设姿态与回合、`postureDateLimit=1944-03-01`、`sovietArrival`/`axisReinforcement` 空、`barrageMarker.available=false`）；`setup.json` 补 `Sov HQ 1st Belo Front`（C58.03）至 671 枚、`supply.axis_supply_sources`(21)/`soviet_supply_sources`(33)、`random_alerts` 24 条补 `kind`（infantry 13 / pg_ag 11）并把 7 个 Heinrici 抽签格移至 `markers.heinrici_hexes`；`reinforcements.json` 11 个撤编组统一为 `phase:"withdraw"` + 条目 `kind:"withdraw"`、条件块 48/49/55 补 `condition` 中文；`scenario.json` 同步 sha256。
  - L3 规则：`works/tfb/rules/victory.gd` 拆出 `city_breakdown(city_rules, control, map, resolve_printed)`（`standard()` 改调它）并新增 `campaign(facts)`（净 VP、≥6/≤3 阈值与 facts 明细）；`works/tfb/rules/reinforcements.gd::arrival_hex_allowed` 扩渠道并加 `named_hex_tokens`/`canonical_printed`。
  - L3 运行时 `works/tfb/runtime/match.gd`：open 容缺 `on_map_sp`/`initialTokens`、按 `_front_posture_row` 载入四面姿态；`_in_play` 支持 `bounds.panels` 多图；`_complete_phase` 苏军到达配置改为「非空才要求」并去掉轴心空配置失败；`_weather_preset` 缺/空 schedule 返 base、缺该日返 `{}`；`_on_turn_end` 闭包回写 rng、按日期掷骰、`endGame` 时置 `ended`/`endReason="april-mud"` 并直接 `_settle_terminal` 早退；`_settle_terminal` 加 `campaign` 分支（`_campaign_city_rules` 读 `works/tfb/data/rules.json cities`、`_campaign_facts` 城市控制 + 死堆轴心 Army/Pz Army HQ +1 与 Army Group HQ +2）；`_pending_arrivals`/`_apply_scheduled_withdrawals` 跳过 `condition != ""` 组；`_apply_arrival_grants` 记任意非空非 withdraw 的 `kind`；到达渠道按 `_arrival_hex_facts`（inPlay/detrainable/enemyCombat/frontHq/armyHq/airBase/named）、`_arrival_hq_hexes`、`_arrival_hexes` 分派，`_apply_tfb_arrival` 飞机条目写 `state.aircraft["<scenario>:arr-air:<n>"]` 并置 active；`_source_hexes` 读 `supply["<side>_supply_sources"]`；`_standard_context` 整编覆盖按最近方面军 HQ 近似。
  - L3 投影与控件：`works/tfb/view/series_projection.gd` 加 `CAMPAIGN_CITY_LABELS`、`_score_rows` campaign 15 行与 `_score_text` 回落 `saved.label`、`_front_card` 多面军动作带 `unitId`；`works/tfb/view/match_ui.gd::_scenario_hexes` 支持 `bounds.panels` 多图。
  - 目录与文档：`data/catalog/works.json` 02 → `playable`/`entry=scene`/`scene=res://scripts/view/series_match.tscn` 并写备注（含「未接线」）；`tests/cases/works_catalog_cases.gd` locked 7→6、02 进入可玩清单与备注断言；`works/tfb/README.md` 02 段与诚实遗留；本方案。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd::_tfb02_liberation_offensive`（+34，270/270）；`tests/cases/series_l2_eastern_works_cases.gd::_tfb02`/`_expect_tfb02_rows`（+15，119/119）；`works_catalog_cases` 36/36、`tfb_opening_cases` 51/51（`tests/cases/tfb_opening_cases.gd` 02 初设算子数 670→671，补 `Sov HQ 1st Belo Front`）、`series_runtime_cases` 669/669、`series_match_cases` 1385/1385、`linked_campaign_cases` 167/167；九道门禁（check-actions / check-entry-gate / check-judgements（227 白名单）/ check-master-discipline / check-scenarios / check-series-ui / check-work-ui / clause-coverage / duplicate-scan）全 exit=0，`git diff --check` exit=0。
  - 诚实遗留：27 回合补给/补员双骰表未接线；四面军共用的 Front Barrage 单账本不支持（`barrageMarker.available=false`）；§5.0a ≥4RE 坦克/机械化/骑兵军西缘退出无离图出口机制（恒 0）；紧急增援/STAVKA 呼吁加减 VP 未接线（`eventVP` 恒 0，条件块仅标 `condition`）；5.0b 可选方案未做；「Ready box」语义未完全解明（2nd Belo/Western 记整编第 3 回合）；方面军边界无地图数据，整编覆盖按「最近方面军 HQ」几何近似、`frontAirArmies` 未绑定 02；`Any Front HQ`/`At any Air Base` 未校验 Trace；`points`/`marker` 只记账不消费；02 初设 17 个面朝下游击队员格未落盘；「Placed at any west map edge rail hex」通道未实现（仅在条件块内）；§2.4g Heinrici Defense Bases 7 格仅登记未静态接线；02 撤编名单中 Sov 2.Gd Tk Corps 等 5 个不在盘的 ref 仅记账。批次 5 余下剧本 07→01→06 与批次 6 尚未开始。
- 2026-12-26（批次 5-4 review 修正）：四条均为 L3 `works/tfb` 内修正（L1 通规、L2 共享专规 UI 未改）：
  - 到达投影：`works/tfb/view/series_projection.gd::_arrival_rows` 跳过带 `condition` 的条件块组，非空 `kind` 条目统一按 `arrivalGrants` 显示已记账（`GRANT_KIND_LABELS`: rp 补员 / points 点数 / marker 标记），行名改用 `label_ref`，消除 02-19 运输点空名「待放置」与 04-08 条件块误列待放置。
  - 到达飞机容量：`works/tfb/runtime/match.gd::_apply_tfb_arrival` 飞机分支落点前按 `Airbase.active_stack_limit(4+基地等级, false)` 校验同格本方 active 飞机数，超限返回 `tfb:airbase-capacity`；`_arrival_hexes` 经 `_arrival_options` 传入条目 ref/count，飞机条目剔除满载基地（新增 `_airbase_level`/`_active_aircraft_at`/`_airbase_capacity_ok`）。
  - §3.3e 三一限一面：`_complete_phase` 苏方增援段在 `date >= postureDateLimit` 时校验进攻姿态方面军 ≤1，否则返回 `tfb:front-posture-limit`（不因 3 月 1 日前合法转入双进攻而豁免）。
  - april-mud 天气投影：`_weather_victory` 遇到 `weather` 值为 `null` 的行跳过，终局不再显示 `飞行: <null>`。
  - 用例：`tfb_rules_cases.gd::_tfb02_liberation_offensive` 加 §14.2a 满基地拒绝/候选剔除/改落与 03-01 双进攻收口闸门断言（270→273）；`series_l2_eastern_works_cases.gd::_expect_tfb02_rows` 加 02-19 运输点已记账、04-08 条件块不列待放置、flight=null 天气行断言（119→122）；README 02 段同步。验证：`tfb_rules_cases` 273/273、`series_l2_eastern_works_cases` 122/122、`series_runtime_cases` 669/669、`series_match_cases` 1385/1385、`linked_campaign_cases` 167/167、`works_catalog_cases` 36/36、`tfb_opening_cases` 51/51；九道门禁（check-actions / check-entry-gate / check-judgements（227 白名单）/ check-master-discipline / check-scenarios / check-series-ui / check-work-ui / clause-coverage / duplicate-scan）全 exit=0，`git diff --check` exit=0。
- 2026-12-26（续）：批次 5-5 TFB 07「退却 Fighting Retreat」数据包 + 运行层 + 投影 + 目录解锁（初版只改 L3 `works/tfb` + `data/catalog/works.json` + 测试与文档；复核修正中 L1 通规增加简易机场通用整备/堆叠容量支持）：
  - 规则依据核对：Bonus Scenario PDF pp.1–4（7 回合 8–29 Nov 43、可用 C/D 图 C60–C62 与 D1–D22 row5–23、8–19 Nov Dry/Normal Flight，22 Nov 起 Freeze/Limited Flight、苏军设于 xx.18 行及以北 15 枚单位 19 Nov 前不得移动/攻击/炮击且被轴心攻击或炮击立即全体解除、每回合轴心 5 SP + 1 Pax + 1 随机 Infantry Alert 落 C60.12/C61.14、苏军追补每集团军 HQ 各 1 SP + Pax、到达表 12 Nov 2x 随机 Infantry Alert / 19 Nov 固定 3 单位 + 1 随机 PG/AG Alert、15 Nov 撤 11th Army HQ / 29 Nov 撤 23/95 Tank Bde Group、四城最后占领 1/1/1/2 VP + 德军 HQ 各 0.5 VP 半档决胜）、OCS v4.3 §13.6b（增援不得落敌战斗单位格）。
  - 数据：`works/tfb/scenarios/07-fighting-retreat/` 五文件重建并新增 `runtime.json`（初设 168 枚 + 6 游击队 + 7 条初设随机 Alert 共 181 枚；21 架 any_airbase 飞机含 IL.2/Yak.9/Yak.7b 各 1 reduced；印刷笔误 S11.13→D11.13、E18.22→D18.22、D12:12→D12.12、D60.12→C60.12 归一；7 回合日期表、weather/weatherByDate、bounds.rects、victoryMode=fighting-retreat、四城 1/1/1/2、germanHqTypes 与 0.5、frontHq 虚拟锚点 D17.10 进攻、offMapAirBases 双方各一盒、sovietArrival perHq 1+1、axisReinforcement 5/1/1 固定两格、restrictions 19 Nov）；`scenario.json` 重算 sha256，`data/catalog/works.json` 07 改 playable/entry=scene 并写备注。
  - L3 规则：`works/tfb/rules/victory.gd` 新增 `fighting_retreat`（四城 held 计分 + 0.5×德军 HQ 死亡数，读 `terminal.bands` 半档分段）与 facts 明细。
  - L3 运行时 `works/tfb/runtime/match.gd`：open 装载受限 15 枚、四城最后占领、方面军虚拟锚点、perHq 合法 HQ、alert 池与初设 7 条随机 Alert；`_release_restricted` 轴心战斗/炮击目标格命中或日期到期自动解除；苏军受限拦截 `tfb:restricted-move`/`tfb:restricted-attack`；方面军姿态回合末计时；`_on_turn_end` 按日期切换天气、19 Nov 自动解除、撤编与到达记账；`_legal_soviet_per_hq`/`_soviet_reinforcement_options`/`_apply_soviet_reinforcement` 实现 perHq 每合法集团军 HQ 各 1 SP + 1 Pax 与收口门禁；Alert 抽取支持 `until:AG/PG` 定向候选与扣池，轴心固定 Infantry 池；轴心增援固定落点 C60.12/C61.14 并按 OCS 13.6b 剔除含敌战斗单位格；`_base_fixed_aircraft`/`_airbase_capacity_ok`/`_friendly_airbase_hexes`/`_place_pending_aircraft` 支持简易机场（上限 4）与 3 级基地（7）；初设 `place-aircraft` 复用 L1 `Setup.base_aircraft` 落盘即激活并校验 §14.2a 堆叠上限；`_offmap_air_config`/`_offmap_air_distance` 支持双方双盒及距边界 10 格，`_offmap_grid_distance` 统一 C/D 跨图幅列距；`_settle_terminal` 接 fighting-retreat。
  - L3 投影与控件：`series_projection.gd` 新增四城标签与最后占领、`_front_posture` 投影方面军虚拟卡、`_replacement` 增加 perHq 行/按钮、`_weather_victory` 增加受限状态行、`_score_rows` fighting-retreat 六行；`match_ui.gd` 增 `_canonical_hex_id` 归一基地格 id（`D20.07`→`D20.7`），`_offmap_airbase` 按 side 选盒、`_friendly_airbases` 含简易机场、`_scenario_hexes` 支持 bounds.rects。
  - 用例与验证：`tests/cases/tfb_rules_cases.gd` 新增 `_tfb07_fighting_retreat`（40 项，273→313）覆盖半档、初设 181 枚/Alert 池/受限 15/方面军锚点/perHq/天气与可用格/环形工事笔误/空军基地与双盒/受限拦截与解除/撤编时间线/轴心与苏军增援/到达随机 Alert/最后占领与终局/投影；`tests/cases/works_catalog_cases.gd` locked 6→5、07 可玩与备注（36→37）；`tests/cases/tfb_opening_cases.gd` 07 初设 124→174 且断言笔误归一后无离线/未解析部署（51/51）。回归：`series_action_planners_cases` 711/711、`series_l2_eastern_works_cases` 122/122、`series_runtime_cases` 669/669、`series_match_cases` 1385/1385、`linked_campaign_cases` 167/167；十道门禁（check-actions / check-entry-gate / check-judgements（227 白名单）/ check-master-discipline / check-scenarios / check-series-ui / check-work-ui / check-layers / clause-coverage / duplicate-scan）全 exit=0，`git diff --check` exit=0。
  - review 修正：① 受限判据改按行号 `row >= 18`（xx.18 行及以北），重标 15 枚（去掉 11 枚错标单位、补 7 枚漏标单位）；② 初设 `place-aircraft` 复用 L1 `Setup.base_aircraft` 并在图外盒置 `active=true`，落盘即激活且执行 §14.2a 活跃堆叠上限（简易机场 4、普通 4+等级），超限返回 `tfb:airbase-capacity`，TFB 03 初设测试改为按基地轮转；③ 19 Nov 随机 Alert 去掉 `until:"PG"`，按整池 `pg_ag` 无放回抽取；④ L1 `standard_context.gd` 保留 `airstrip`、`air_refit_actions.gd::capacity` 接 `Airbase.refit_capacity/active_stack_limit`，补共享 2 条与 TFB 07 简易机场容量断言；⑤ 15 Nov 撤编组 `turn` 2→3。文档/README/目录备注同步。
  - 诚实遗留：Sov Penal Bn A 按 “Place with any Soviet unit” 暂固定 D16.12；轴心 9 个 T 运输点仅数据登记（运行层无运输点引擎）；Rail Cap none、Reserve 4、Truck Extenders none 与 Breakdown 池限制未额外接线；`setup.dead_pile` 仅数据说明（运行层不落 `state.deadPile`，苏军死堆不计分）；批次 5 余下剧本 01→06 与批次 6 尚未开始。
- 2026-12-27（续）：批次 5-6 TFB 01「红军再起 The Red Army Resurgent」数据规范化 + `runtime.json` + 运行层支持 + 目录解锁（只改 L3 `works/tfb` + `data/catalog/works.json` + 测试与文档；L1 通规、L2 共享专规 UI 未改）：
  - 规则依据核对：TFB Scenario Book Scenario 1 pp.1–9 与 Axis/Soviet OOA（63 回合 1943-09-26–1944-04-26、A–D 四图、首回合 1.8a Dry/Normal Flight、初始游击队 6 枚面朝下、AGN/AGS 标记 11 次日期移动、四面方面军初设姿态、补给源 33 轴心/21 苏军、到达表 152 组与渠道、32 组撤编、9 组条件块、§5.0a 净 VP 计分）、TFB 专规 1.8a/2.1a–c/2.4a/2.4g/3.1a–b/3.3–3.4/3.7/3.11/5.0、OCS v4.3 §13.6/§13.6b/§14.2a。
  - 数据：`works/tfb/scenarios/01-red-army-resurgent/setup.json` 的 18 条 `random_alerts` 补 `kind`（infantry 10 / pg_ag 8），`supply` 补 `axis_supply_sources` 33 格与 `soviet_supply_sources` 21 格，`markers` 增 `partisan_pool` 8 枚/`partisans_face_down:true`/`partisans_activate_on:[]`，`dead_pile` 保留 9 条全文 `raw` 并扩 `units` 为 4 苏军 + 5 轴心；`reinforcements.json` 152 组中 32 组设 `phase:"withdraw"`/`channel:"Withdraw"`（有 ref 条目补 `kind:"withdraw"`）、组 34 的 1943-11-19 `Add to Dead Pile` 条目为 `Sov 3.Gd Cav 5 Gd Cav Div`、组 43 的 1943-12-01 北缘道路条目拆为普通 `Ge HQ 1 Corps` 与条件 `Ge 32/81/132 Inf Div`、9 组含 `condition`（含 26 Sep 双骰块、5 Dec `Ge 329 Inf Div`、8 Dec Random PG/AG Alert、12 Dec `Ge 16.Pz Div` 可选增援、22 Dec Deploy、8 Apr Kovel 的 `Ge 5.SS Pz KG Gille Pz` 改 `turn:58`、8 Apr 紧急增援块、8 Apr 西缘铁路块）；1944-02-05 去掉误列 `Sov 2.Gd Cav Corps`/`Sov 7.Gd Cav Corps`，并以同日期 `Place with any unit of their formation in Trace supply` 组落 `Sov 2.Gd Cav 1459 SU Bn`/`Sov 7.Gd Cav 1816 SU Bn`；新增 `runtime.json`（首回合天气、`weatherByDate` 仅 1943-09-26、63 项 `turnDates`、`bounds.panels` A–D、`victoryMode:"campaign"`、四面 `frontHqs`/`frontPostures`（1st Belo offensive 6、2nd Belo offensive 5、Western regrouping 3、1st Baltic regrouping 3）、`postureDateLimit:"1944-03-01"`、`barrageMarker.available:false`、11 条 `markerMoves`）；`scenario.json` 同步四文件 sha256。
  - L3 规则与运行时：`works/tfb/rules/reinforcements.gd::arrival_hex_allowed` 新增 `Place with any unit of their formation in Trace supply`（同编制且 Trace 在场）与 `Any north map-edge road hex west of the AGN marker`（当前 AGN 列以西的北缘道路格）；`works/tfb/runtime/opening.gd` 的 `Opening.create` 输出 `deadPile` 种子并在 `activate_on` 为空数组时不掷游击队激活骰；`works/tfb/runtime/match.gd` 的 `open` 写 `markerPositions`、`_on_turn_end` 按日期调用 `_apply_marker_moves`、`_apply_arrival_grants` 对 `kind=="dead-pile"` 追加 `state.deadPile` 并留 `arrivalGrants` 台账、新增 `_initial_marker_positions`/`_apply_marker_moves`/`_ref_formation`/`_unit_formation`/`_formation_arrival_hexes`/`_north_row_road_hexes`/`_north_edge_road_hexes_west_of_agn` 与 `_arrival_hex_facts` 的 `formationUnit`/`inTrace`/`northEdgeRoadWestOfAgn`；`_apply_scheduled_withdrawals` 对撤编 ref 按编制展开（同时移出盘面同编制单位并清理同编制死堆，记入同一 `unitIds`/`hexes`/`deadPileRemoved`），修正 01 `Ge 12.Pz Div` 等编制级撤编，02 `Sov 2.Gd Tk Corps` 等同样按编制展开。
  - 投影与目录：01 复用 TFB L3 纯投影 `series_projection.gd`（四面方面军卡、到达/撤编/补员行、15 行 `campaign` 计分、天气与方面军姿态）与 `match_ui.gd`；`data/catalog/works.json` 01 条目 `locked`→`playable`、加 `entry:"scene"`/`scene:"res://scripts/view/series_match.tscn"` 并重写 `note`（含方面军/终局/未接线说明）。
  - 用例与验证：`tests/cases/tfb_opening_cases.gd` 初设计数 702→708（6 枚游击）并增 01 断言（6 枚游击 `partisanDraws` 无 `activationDie` 且 `active=false`、`partisanPool.size()==2`、`deadPile.size()==9`，52/52）；`tests/cases/tfb_rules_cases.gd` 增 `_tfb01_red_army`（22 项，335/335），覆盖 open、63 日期、Dry/Normal 天气、726 单位/18 alerts/9 死堆、6 游击无骰、`markerPositions`、补给源 33/21、四面方面军姿态、4 个 `markerMoves` 日期、10-08 两 KG 撤编、01-19 `Ge 12.Pz Div` 按编制展开移出 7 枚在盘 + 死堆 I-29、11-19 dead-pile grant（9→10）、12-01 条件组过滤 + 北缘道路候选/拒绝 A51.7/落盘 `Ge HQ 1 Corps`、02-05 两个 SU Bn formation-Trace 渠道与落盘、04-08 仅 `Ge 152 Repl Div` 待到达、终局 `campaign` 净 VP 事实；`tests/cases/works_catalog_cases.gd` locked 5→4、01 进可玩清单并加备注断言（38/38）；其余回归 `series_runtime_cases` 669/669、`series_l2_eastern_works_cases` 122/122、`linked_campaign_cases` 167/167、`series_match_cases` 1385/1385、`series_action_planners_cases` 711/711，十道门禁全 exit=0（`check-judgements` 白名单 227），`git diff --check` exit=0。
  - 文档：`works/tfb/README.md` 可玩清单加 01、补 01 段与诚实遗留、表行同步（到达表 01/02/03/04/05 已接、AGN/AGS 01 已接标记日期移动）；本方案。
  - 诚实遗留：01 的 63 回合补给/补员双骰表未接线；四面军共用的 Front Barrage 单账本不支持（`barrageMarker.available=false`）；Special Events 1.9/每第三回合、STAVKA 3.11 申请窗口、1 Dec/5 Dec/8 Dec 北缘掷骰到达流程、1 Jan 44 苏 Rail Cap 9→12、2.4g Heinrici/Panther Deploy、Gomel Garrison 可选激活未接线；§5.0a ≥4RE 坦克/机械化/骑兵军西缘退出无离图出口机制（恒 0）；紧急增援/STAVKA 呼吁加减 VP 未接线（`eventVP` 恒 0，条件块仅标 `condition`）；「Ready box」语义未完全解明（Western/1st Baltic 记整编第 3 回合）；方面军边界无地图数据，整编覆盖按「最近方面军 HQ」几何近似、`frontAirArmies` 未绑定 01；`Any Front HQ`/`At any Air Base` 未校验 Trace；`points`/`marker` 只记账不消费；RVGK-3 盒、3rd Air Army 任选、5 个自由 level 2 基地与 `air_army_markers` 未接线；初设 85 架 `any_airbase` 飞机落点与 1 条缺算子夜战飞机按既有 TFB 口径保留。批次 5 余下剧本 06 联动与批次 6 尚未开始。
- 2026-12-27：TFB 06「戈梅利–基辅攻势」联动收尾（L3 `works/linked-campaigns` 与 TFB 06 数据包；L1 通规/L2 共享 UI 未改，06 仍 `locked`、无独立/共享对局入口）：
  - 初设数据修复（`works/tfb/scenarios/06-gomel-kiev-offensive/setup.json`，六项）：`dead_pile.units` 平表 9 条（苏 4 装甲师单位 + 轴 4 Pz + 20.PG 120 Aufk Bn），`air_army_markers` 2nd=B17.19（第三冬）/16th=D19.09（TFB），游击队 3 枚面朝下初设（D1.04/D4.05/D5.04）+ 8 枚池抽 3 留 5、`partisans_activate_on=[]`，`supply.on_map_sp` 按 `{soviet,axis}` 分列，`active_garrisons=["D16.15"]`，苏军 3 级基地 4 处（B20.29/D24.01/D20.07/D15.03）且轴心 B2.24 单列 `axis_level3_air_bases`；`scenario.json` 回写 setup sha256 `5f4857e00736c66de6aa3a4a8ee06f441f98fe46d14da0f5f8f5544aa4fc2979`。
  - L3 规则模块：新增 `works/linked-campaigns/rules/gomel_kiev.gd`（拼接世界格/印刷分图换算、可玩区 1,330 格（世界矩形列 58–95 行 52–86）、普里皮亚季河（TTW B6.33→TFB C58.14）压住的大河连通分量作阻断后沿 Map A 西缘洪泛出河西侧、再截取 Bxx.33 行以北（世界行 ≥67）得 97 格西北目标区（修正旧口径误用行 ≤67/166 格）；轴心装甲师死堆口径：formation 含 Pz Div/panzer division，排除 20 PG、炮兵与 Organic Truck；到达四渠道落点与候选；游击队奇数日期判定；计分 facts 与三档净分）。
  - L3 回合机：新增 `works/linked-campaigns/runtime/gomel_kiev_campaign.gd`（在 `prepare("tfb-ttw","gomel-kiev",seed)` 上装配 284 地面/38 在盘飞机/5 图外/9 死堆/3 面朝下随机游击队/5 留池/2 航空集团军 HQ 标记；14 处空军基地、10 处初设补给堆、8 条铁路端点、Map A 西缘 18 格；13 回合 1943-09-26→1943-11-05；方面军姿态 3/6 回合与弹幕初始 Ready/Track6、9 回合冷却；`end_player_turn` 遵循 `january_campaign.gd` 契约：推进先手→后手，整回合推进或天气回调成功后返回新状态；回合交界推进姿态计时、第 6 回合 1st Belorussian 弹幕就绪、第 9 回合 1943-10-22 撤编 `Sov 6 Gd AT Bde` 并记 `withdrawals`、第 13 回合终局；到达结算按渠道落点/容量，SP 入堆、Truck Point 记 `arrivalGrants`，到达算子按单调 `arrivalSeq` 分配唯一 id（撤编后不覆盖既有到达单位），缺本地定义算子按占位落盘并标 `definitionMissing`；苏军两图组各 1D6÷3 送本组方面军 HQ，轴心两图组各 1D6 合计÷4 送轴心 HQ/基辅 5 格/Gomel；特殊补员日 5 Oct/19 Oct/1 Nov 记 2D6 并标 `tableLookupPending=true`；游击队奇数日期回合可原地翻开 1 枚在盘未激活（面朝下）游击队（TFB §3.7b，不从 5 枚留池生成或扣池）；基辅 5 格与 Gomel 最后通过者、死堆装甲师 VP、8 战斗 step 西缘离场 VP、西北目标区无苏军 1 VP、终局净分 6+ 苏决定性/4–5 苏战术/3 平/≤2 轴心胜（`winner` 平局为 `draw`，`label` 按 `objectives.bands.level` 匹配）；已修 `_entry_kind` 对 `Any Soviet Air Base` 缺定义飞机不误判 ground、撤编按 ref 遍历在盘并写 notOnMap、`roll_supply` 先在 dumps 副本落账失败不半写）。
  - 用例与验证：新增 `tests/cases/gomel_kiev_campaign_cases.gd`（130 项）并更新 `tests/cases/tfb_opening_cases.gd`、`tests/cases/linked_campaign_cases.gd` 06 断言；本轮定向 `gomel_kiev_campaign_cases` 130/130、`linked_campaign_cases` 167/167、`tfb_opening_cases` 54/54 合计 351/351 通过。全量 `run-tests.ps1` 21360/21408：48 项失败均为既有第三冬 08/桥视图黄金向量比对（`axis-off-map.counters` 长度 18≠19、坐标 338≠256，位于 `tests/runner.gd` 的 `_compare_view` 路径，与本次 06 数据/联动改动无关，未改动）；九项门禁（`check-master-discipline` 修正 `gomel_kiev_campaign.gd` 去掉共享层剧本号字面后、`check-actions`、`check-scenarios`、`check-series-ui`、`check-work-ui`、`check-entry-gate`、`check-judgements`、`duplicate-scan`、`clause-coverage`）全部 exit=0，`git diff --check` 无错误。探针 `probe_tfb06_campaign.gd` 核实 97 格目标区与开局计分（苏死堆 4 装甲师 2 VP、轴心 Gomel 1 VP；D1.04 面朝下游击队 M63.72 在目标区内故 `noSovietsInNorthwestObjective=false`，轴心不得该 1 VP）。
  - 文档：`works/tfb/README.md`、`works/linked-campaigns/README.md` 补 06 接入与诚实遗留；`data/catalog/works.json` 06 保持 `locked` 并更新 note（后端回合机已具备，无共享动作链/L3 投影/UI 入口）。
  - 诚实遗留：06 仍 `locked` 且无共享对局/动作链/UI 入口；苏军特殊补员 2D6→算子类别表与轴心可变补员表未编码（仅记骰/到期）；到达 ref 中 `Sov 193 Rifle Div`、`Sov 237 Rifle Div`、`Sov Yak.7b`、`Ge 2.Pz II-3 Pz Bn`、`Sov 68 Gd Rifle Div`、`Sov 1454 SU Bn` 无本地精确定义，以占位落盘并标 `definitionMissing`；图外空军基地、Kessel HQ、KG 标记、要塞单位、Truck Extenders、Reserve/Rail Cap、跨图组 MUF/Luftflotte/炮兵限制目前仅配置或记账，不在共享动作层拦截；轴心补给落点仅校验 HQ/Kiev/Gomel 格未收窄 Trace/控制；批次 6（第三冬 01–09 实盘验收）仍待推进。
  - review 修正：① 游击队激活按 TFB §3.7b 改为原地翻开一枚在盘 `active=false` 的苏军游击队（`activate_partisan(game, unitId)`），校验在盘未激活 unitId、不接受池名/落点，不扣 5 枚留池也不生成新单位；无在盘未激活游击队时 `partisan_activation_allowed=false`；② 到达算子 id 改用状态内单调 `arrivalSeq`（初设 `build` 归零），修复 22 Oct 撤编后 26 Oct 到达复用 `units.size()+1` 覆盖 5 Oct `Sov 237 Rifle Div` 的缺陷，飞机到达同用该序号；③ `finalize_victory` 改为按 `objectives.bands.level` 匹配档位并给平局写 `winner=draw`，修复苏军决定性/战术胜利及平局 `outcome.label` 误值。用例 `gomel_kiev_campaign_cases.gd` 130→140（增游击队翻面/留池不变/翻完不再生成、10-05→10-22 撤编→10-26 到达不覆盖、四档 `winner/level/label` 断言），定向回归 `gomel_kiev_campaign_cases` 140/140、`linked_campaign_cases` 167/167、`tfb_opening_cases` 54/54（361/361）。
- 2026-12-27（续）：批次 6 起步——第三冬审计阻塞修复、08 黄金视图快照刷新与 walker 实盘能力补齐（只改 L3 `works/third-winter`、工具 `tools/` 与文档；L1 通规、L2 共享专规 UI 未改）：
  - 阶段审计超堆叠（`tools/campaign-flow-audit.gd`）：movement 普通段收口前查 `CampaignMovement.overstacked(state, actor)`，非空时在格内本方战斗且未进死堆单位中选 RE 最小（同 RE 按 unitId）者发 `eliminate-campaign-overstack`（OCS 4.8a）。02 审计里 4 枚增援落首候选格造成的 `movement_overstack：D44.1 14 RE` 消失（800 步内出现 15 次自选消灭）。
  - 补给阶段小数 RE（`works/third-winter/rules/campaign_supply_stage.gd::_feed`）：`SupplyStage.position` 可给出 0.5/0.25 RE，旧代码 `int()` 全截成 0 使 `feed-campaign-units` 报 `campaign_supply_feeding_unmigrated`；改为 float 累计与 `absf(… ) <= 0.0001` 比较，计费 `ceili`，`reBySource` 存 float；审计 `_feed_payments` 同步改 float。02 审计原补给阻塞消失，但只跑到 800 步 / 第 11 回合 `max-steps`（exit 1），未到 `ended`；`recovery_cost` 已核对：多步单位 RE 均为整数、单步单位恢复费用固定 2T，当前不触发小数截断，不列为缺陷。
  - 08 黄金视图快照（`works/third-winter/data/packs/08-scorpion.json`）：旧快照仍是 `9936661` 前布局（预备计数旧 id `reserve-count:axis` / 19 枚）；按当前原生投影刷新 bootstrap 与 50 个可比较 step 的 `frame.auxiliaryCards`（预备标记拆为 `reserve-count:axis:ones` / 18 枚），仅 `auxiliaryCards` 变化（含 int→float 数值等价）。定向 08 全链 `run_08_check.gd` 392/392 通过。rev31（aircraft-refit）`ScorpionView.project` 为空且 runner 跳过该条比较，保持旧 aux。
  - 实盘验收入口（`tools/turn-chain-walker.gd`）：09 初设按 `state.setup.steps` 驱动 `setup-place/setup-draw/setup-confirm`；08 初设走包装行 `__apply`；campaign 阶段真实做一步 `move-campaign-ground`（09 用 `ground-move`）、一次 `declare-campaign-combat` 并打完攻方结果→守方结果→进击、一次 `LocalSession.save_to` → `NativeStore.read/restore` → `LocalSession.resume` 中途存读档；苏军增援阶段自动把未编入有效方面军的在盘集团军 HQ 编入当前 HQ 最少的方面军；结果行增加 `move/combat/event/save/resume` 标志。
  - 2026-12-27 收尾（九剧本实盘到 `ended`）：campaign 战斗宣告只在 `lateTurnSegment == "ground-combat"` 时尝试，修掉旧逻辑在 `shooting` 段被 `CampaignCombat._declare_combat` 拒绝后仍记 `combatKey`、整回合不再宣告战斗的缺陷（01 `stop_turn=2` 复核 `combat=true`）。九剧本以 `max_steps=6000` 全量重跑全部 `status=ended`：01 2604 步/39 回合/1944-02-01、02 1487/22/1944-04-08、03 440/6/1944-04-26、04 604/9/1944-01-22、05 379/6/1944-04-26、06 342/6/1944-04-26、07 458/8/1944-04-15、08 120/3/phase=cleanup、09 198/5/1944-01-19；九本全部 `move=true combat=true save=true resume=true`，01–03 `event=true`（04–09 本次路线未触发事件），日志零 `SCRIPT ERROR`/断言（`E:\OCS\工作文件\walker_final_20261227\walker_0*.log`）。08 走独立分支：初设 `__apply`，移动/战斗经显式 `ground-move`/`declare-combat` 命令进入 `ScorpionMatch.submit`，存读档走 `LocalSession.save_to` / `NativeStore.read/restore` / `LocalSession.resume`；`phase=cleanup` 是第 3 回合短剧本正常终局。
  - 验证与门禁：全量回归 `21441/21441`、`EXIT=0`、无 `SCRIPT ERROR`/断言失败（`E:\OCS\工作文件\full_tests_20261227_fix1.log`）；补桥面态缓存键与 14 条断言后为 `21455/21455`、`EXIT=0`（`E:\OCS\工作文件\full_tests_20261227_fix2.log`）；check-layers / check-master-discipline / check-scenarios / check-actions / check-judgements 均 exit 0，`git diff --check` 干净。
  - 诚实遗留（2026-12-27 收尾）：批次 6 九剧本实盘与全量回归已收尾。04–09 的 `event=false` 仅表示本次 walker 路线未触发随机事件，不是失败；若要专门覆盖逐回合事件分支需另设事件场景。补给网缓存键的桥面态缺口已修（2026-12-27 追加）：缓存键补 `_bridge_signature()`（工程/舟桥单位的 `mode`/`moveMode`/`reserve`），复现证据为 01 苏军 8 枚舟桥全切移动面后新建网对 `B10.13/B10.14/B11.14/B11.15` 判无 trace，而旧缓存仍判有（`stale_hit=true`，分叉 4 格），消费者是 `trace_network_entry` 的全部调用点：`campaign_supply_stage.gd:41`、`campaign_supply_phase.gd:774`、`campaign_rvgk.gd:1025`、`campaign_luftflotte.gd:169`、`campaign_supply.gd:497`（`kessel_only_units`）及 `campaign_supply.gd:362`（`trace_network` 包装）；`dnieper_supply_cases::_check_bridge_cache_key` 锁定该行为，control overlay 经 `facts().controlled` 已覆盖。已核实不再列为遗留：02/03 自由初设 UI 点击验收（2026-12-24 `third_winter_setup_choice_click_cases` 25/25）、03 catalog/fingerprint 一致性（`scenario_03_special_cases.gd::_test_setup_choice_catalog`）、02 包 `8th Air Army HQ Marker` 已是 `withdraw`、`recovery_cost` 当前无小数多步单位触发、08 的 `ScorpionMatch` 移动/战斗/存读档入口已由 walker 显式命令实跑覆盖。
