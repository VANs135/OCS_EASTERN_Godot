# 通规 UI 共享层（scripts/view/series_ui）

2026-12-21 建立。原 `works/smolensk/view/v32_theme.gd`、`v32_hud.gd`、`v32_icon.gd` 是斯摩棱斯克盘面里直接写死的工作壳；本轮把其中**与规则无关的壳骨架和控件**抽到 `scripts/view/series_ui/`，斯摩棱斯克退为「注入方 + 专规窗口」。其他 OCS 作品可直接引用这一层，不需要复制斯摩棱斯克的视图文件。

> 口径：交互形状可复用，规则语义不可复用，作品数据一律替换。此层不判断「能不能做、掉几步、几费」——那是 L1 判据与 L2 运行时的职责，UI 只读投影与结果。

## 1. 文件与职责

| 文件 | 职责 | 复用方式 |
| --- | --- | --- |
| `series_theme.gd` | v32 冷灰令牌（`BACK/BAR/PANEL/RAISED/SELECTED/GLASS/HAIR/EDGE/ACCENT/TITLE/TEXT/DIM/MUTED/RED/ALERT/AXIS/SOVIET`）、尺寸阶梯（`TOP_HEIGHT=44`、`FOOT_HEIGHT=22`、`HEAD_HEIGHT=30`、`BODY_SIZE=12`、`CONTROL_HEIGHT=30`、`SHEET_WIDTH=320`、`SUPPLY_WIDTH=364`、`FLOAT_WIDTH=430`、`TRAY_SIZE=52`）、`box/create_theme/label/margin/divider/button/icon` | 直接 `preload`，令牌与构造器跨作品一致 |
| `series_icon.gd` | 顶栏 24 格矢量线图标（`advance/back/dead/air/offmap/track/table/status/log/undo/settings/close/plus/minus/fit`） | 由 `series_theme.gd::icon()` 创建；新增图标只加 `PATHS` 路径，不写作品语义 |
| `series_shell.gd` | 对局壳：44px 顶栏图标带 / 地图视口 / 左上格信息盒 / 底部堆叠条 / 缩放方钮 / 右侧抽屉（sheet 320、supply 364、move/unit 左上浮窗 430×212）/ 22px 底行 / 设置与战况菜单 | `Shell.new().build(map, config)`，作品只注入配置与回调 |
| `series_action_ui.gd` | 动作窗零件：`heading/row/kv/rule/grid/action/tile/chips`、`show_context()` 与静态 `context_size/context_position/context_menu/short_name/consolidation_choice`（§13.9 整编选项行→按钮文案与通用命令形状 `{type:"consolidate", unitId, removeId|deadIndex}`）、补给阶段 helper：`supply_recovery_label(row)`（恢复就绪/降到不足 · 耗 T）、`supply_status(row)`（`{label, tone, command}`：`inSupply`→「有补给」/`in`；`canEatOffTheMap`→「可吃地图」/`eat`；其它→「断补」/`out`；`level` 为 `low`/`exhausted` 追加「· 储备不足/· 储备耗尽」）、`supply_recovery_command()`（`{type:"supply-recover"}`）、`supply_eat_command(unit_ids, source)`（`{type:"supply-eat", unitIds:[...], source}`，列表复制） | `ActionUI.new(shell, font, tile_factory, menu_root, anchor_provider)`，作品注入棋子贴图与落点；整编窗口直接复用 `consolidation_choice`，补给窗口复用四个 helper，作品会话层按同形命令接线 |

`series_shell.gd` 的 `config`：

| 键 | 默认 | 说明 |
| --- | --- | --- |
| `sides` | `default_sides()`：轴心 `#9dc0e2` / 苏军 `#e0a79d` | 顶栏盒组所属方；`{id,label,color,buttons?}`。`buttons` 省略时按 `label` 生成「死亡堆 / 空军盒 / 地图外盒」三个盒组按钮（action 后缀 `-<id>`）。非东线双方作品直接覆盖此数组；`set_band_side(id)` 只显示该方盒组 |
| `band` | `_default_band(backLabel)` | 整条顶栏声明式数组：`advance / back / divider / side{id,color,buttons} / icon{glyph,label,action} / undo / spacer / settings`。想增删挪入口只改这里，不改壳代码 |
| `backLabel` | `开始台` | 默认 `back` 入口标题；也可在 `band` 里给 `back` 项单独设 `label` |
| `tileFactory` | 空 → 普通文本按钮 | `func(piece, definition, selected) -> Control`。斯摩棱斯克注入 `counter_face.gd` 的算子扫描图；其他作品注入自己的算子贴图控件 |
| `gearItems` | 设置 / 表 / 退出对局 | 设置菜单条目 `{label, action}`；作品可增删 |

`series_action_ui.gd` 的注入点：

- `tile_factory(piece, definition, selected) -> Control`：同 `tileFactory`，用于抽屉里的棋子阵列、堆叠条以外的棋盘算子格；回退为普通按钮。
- `anchor_provider(hex) -> Vector2`：右键菜单落点的屏幕坐标（斯摩棱斯克传 `map_canvas.screen_center`）；为空或无格时落左上安全区。
- `menu_root: Control`：右键菜单挂载根（斯摩棱斯克传 `table` 自身，使菜单能覆盖顶栏/抽屉）；`null` 时挂到壳上。

右键菜单信号契约（`ActionUI.context_menu(items, anchor, view, width)`）：返回的 `PanelContainer` 挂用户信号 `picked(action: String, item: Dictionary)`，点按钮时发出；`item` 保留调用方传入的字典（含 `action` Callable、label、disabled 等）。**作品层挂到场景树后必须 `panel.connect("picked", ...)` 并调用 `item.action`**，否则菜单可见但点击无效（斯摩棱斯克 `table.gd::_show_context` 接 `_on_context_picked`；2026-12-21 修复）。`series_action_ui.gd` 本身不知道作品动作语义，不要在此层调用 `item.action`。

`series_shell.gd` 对外信号与方法保持不变（`requested(action)`、`stack_picked(id)`、`stack_context_requested(id)`；`set_band_side / set_undo_available / update_footer / update_hex / update_tray / reset_drawer / set_drawer_locked / finish_drawer / set_steps / show_band_selection / close_menu / menu_open / show_gear_menu / show_status_menu / show_menu / set_advance_visible`）。

## 2. 通规共享层与专规集的分界

可以放进 `scripts/view/series_ui/` 的：

- OCS 通规的交互形状：顶栏/底行/格信息盒/堆叠条/侧抽屉/浮窗/步骤条/右键菜单/棋子阵列/标签条/按钮条、拒绝原因一行。
- 通用视觉令牌与尺寸；不绑定作品的控件默认值（默认双方标签只是缺省值，可被 `sides` 覆盖）。
- 读投影字段并显示、按 `action` 字符串回传；不计算规则。

禁止进入 `scripts/view/series_ui/` 的：

- 任何作品引用：`res://works/...`、作品目录名、`scripts/session` 外壳；
- 作品名、剧本名/剧本号、具体日期与年份（含 `1941-` 等字面）；
- 斯摩棱斯克专规语义：2.3b NKVD 守方选项全损、2.3c 方面军预备队、2.4 苏军慢动员、3.3c 可变撤离（SS Reich / 14 Mtr）、3.4/3.4a/3.4b 装甲集群义务与补给分配、3.5 桥/简易机场建造标记与点贴片开驻机、3.6 轴方随机事件与补给列车、5.0a/5.0b 胜利阈值与 8.19 切档、7.19 铁路容量升档 / 8.19 特殊补员停止、11 个胜利格、盒组数量、CRT/补给/补员/炮击/空军表值、7 个剧本、轴/苏战斗序列、地图与城市名、981 张算子扫描图；
- 具体算子贴图与字体回退（`counter_face.gd`、`assets.gd` 留在作品层，由工厂注入）。

通规规则本身（如 §9 战斗四段、§10 炮击、§12 补给、§13 铁路、§8.0 突袭）属于 L1 `scripts/rules/series/` 与 `actions/`；若要做成可复用的「战斗结算窗」「炮击窗」，窗口零件（步骤条、损失行、骰值大数、按钮条）放共享层，窗口里的条款号、判据、表值、分支由作品层或 L1 投影提供。

## 3. 作品接入示例

```gdscript
const Shell := preload("res://scripts/view/series_ui/series_shell.gd")
const Theme32 := preload("res://scripts/view/series_ui/series_theme.gd")
const ActionUI := preload("res://scripts/view/series_ui/series_action_ui.gd")

_hud = Shell.new()
add_child(_hud)
_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
_hud.build(_map, {
    "sides": [  # 第三冬 / TFB / 克里米亚按自己的阵营改这里
        {"id": "axis", "label": "轴心", "color": Theme32.AXIS},
        {"id": "soviet", "label": "苏军", "color": Theme32.SOVIET},
    ],
    "tileFactory": Callable(self, "_tray_tile"),   # 作品算子贴图控件，可为空
    "gearItems": [{"label": "设置", "action": "view-settings"}, {"label": "表", "action": "tables"}],
})
_ui = ActionUI.new(_hud, _font, Callable(self, "_tile_factory"), self, Callable(_map, "screen_center"))
_hud.requested.connect(_command)
_hud.stack_picked.connect(_select_unit)
_hud.stack_context_requested.connect(_stack_context)
```

斯摩棱斯克当前接入：`works/smolensk/view/table.gd` 注入 `sides`（轴心/苏军）+ `_tray_tile` + `_tile_factory`（`counter_face.gd`）+ `screen_center` 落点；`works/smolensk/view/counter_face.gd` 与 `scripts/view/opening_trial.gd` 改引 `series_theme.gd`；原 `works/smolensk/view/v32_*.gd` 已删除。`table.gd` 只保留作品侧名称（`_side()` 中文标签）、算子库查表与专规窗口内容。

## 4. 门禁与夹具

- 门禁：`pwsh -NoProfile -File tools/check-series-ui.ps1` —— 扫描 `scripts/view/series_ui/*.gd`，拦 `res://works/`、`works/(smolensk|third-winter|tfb|crimea)`、`scripts/session` 及作品名/专规词；通过输出文件数。
- 夹具：`tests/cases/series_ui_cases.gd`（152 checks，不加载 `works/`）：令牌与样式、默认与自定义 `sides`/`band`、盒组显隐、顶栏回传、抽屉三种宽度与步骤条、堆叠条自定义/默认工厂与右键、设置/战况/自定义菜单、`ActionUI` 零件（含整编行文案与命令形状；补给 helper 的恢复文案、三态状态文案与 level 后缀、恢复/吃地图命令形状及列表不共享引用）、右键菜单几何限幅与点击回传、`show_context` 落点换算、共享层源码不含作品引用。
- 冒烟：`E:\OCS\工作文件\smoke_smol_ui.gd` 走真实斯摩棱斯克盘面，要求 `SMOKE OK` 且无脚本错误。