# Issue #13 完成说明（SMO-10 齿轮菜单存读档窗口与恢复流程）

- 基线：`a3824a9`（main，含 #12），Godot `4.7.2`。
- 对照：Web `91ddd26f` 的 `GearMenu.vue`、`SaveLoadDialog.vue`、`use-autosave.ts`、
  `tests/stores/save-slot.test.ts`、`tests/stores/autosave.test.ts`、`src/stores/session.ts`。

## 复现步骤

1. 用菜单开始一局斯摩棱斯克对局（例如 00 维捷布斯克），打开顶栏齿轮菜单 →「存读档」。
2. 空槽时共享窗显示会话/存储/槽状态，只提供「保存到槽」；点保存后出现槽摘要（剧本、写盘时间、
   形态、回合/阶段、种子、掷骰游标、日志条数、修订）与「保存到槽/从槽读档/清空槽」。
3. 初设未确认（战役剧本初设中）或结算未完成（有待办结算）时，窗口不提供保存按钮并显示阻塞原因；
   直接调用会话保存也会被拒且不写盘。清空槽只删文件，当前盘面不变。
4. 阶段/回合边界（含行动方切换与初设完成）自动写入同一槽；阻塞边界跳过；槽内若是损坏或版本不符的
   旧档，自动保存跳过并保留原档。
5. 退出后在新会话（可换剧本/种子/选项）里从槽读档：恢复存档剧本、阶段、选项、盘面与骰序；
   随后继续一步与未中断会话逐字段一致。
6. 临时目录中篡改/破坏存档：非 JSON/空文件、版本不符、数据指纹不符、未知剧本、坏骰序、图外算子格号、
   回执缺条、元数据与盘面不一致分别拒绝恢复，当前会话不变、原文件不被删除或覆盖。

## 实现

- 会话存储层新增 `scripts/session/match_save.gd`：
  - 单槽信封：`format/version/workId/scenarioId/dataFingerprint/savedAt/meta/record`，并记录
    `stateFloatPaths` 以在 JSON 往返后还原浮点字段类型。
  - `write_slot` 原子写入（同目录临时文件 + rename，失败清理临时文件且不触碰旧档）。
  - `read_slot` 缺档返回 null；空文件/坏 JSON 报 `save_parse`；数字归一并还原浮点路径。
  - `validate_envelope` 校验格式标识、版本（不符带 `layer/expected/actual`）、作品/剧本标识、
    指纹、写入时间、元数据完整性、修订与回执逐条对齐、记录状态存在。
- 斯摩棱斯克会话 `scripts/session/match_session.gd`：
  - 存储能力：`DEFAULT_SAVE_PATH = user://smolensk-save.json`；`set_save_path/configure_save_storage`；
    空路径表示宿主无存储能力（不落盘，也不显示入口）。
  - 保存阻塞：`save_block_reason/save_status/save_block_message` —— 初设未确认返回 `setup`，
    结算未完成（`pending` 非空）返回 `settlement`；手动与自动保存都先检查。
  - 槽操作：`save_slot/load_slot/clear_slot`（并提供 `save_now/load_now/clear_slot_now` 别名）。
    保存前检查阻塞；读档先在 `_validate_saved_document` / `_validate_saved_state` 中完整校验
    （剧本存在、数据指纹、信封、元数据与盘面对齐、选项、骰序可复算、单位/补给站/基地格号在本机地图），
    任一项失败不改当前会话也不改原文件；成功后替换对局并重建命令记录/投影、清空瞬态历史。
  - 自动保存：`auto_save/autosave_if_boundary`；边界键为「回合|阶段|行动方|初设完成标记」；
    `dispatch`、`undo`、`undo_step` 后检测边界变化。阻塞时跳过；槽内存在不可读旧档时返回
    `save_protected` 跳过自动保存，保留原档（玩家显式保存才可覆盖）。
  - 槽摘要与错误：`slot_summary` 只读（剧本、标题、写入时间、形态、回合/阶段、种子、掷骰游标、
    日志条数、修订、终止原因、错误分类）；`save_error_info` 归类为 `versionMismatch`（含涉及层/
    期望/实际）、`notJson`、`corrupt`、`scenarioUnknown`、`rngNotReplayable`、`storageUnavailable` 等；
    `save_version_rows` 提供四层版本行；`last_autosave_at/last_save_error` 供界面反馈。
  - `project()` 的剧本标识改用实际 manifest 的 `scenarioId`，续档前后投影可比。
- 运行时 `works/smolensk/runtime/match.gd`：
  - 新增 `restore_saved(meta, saved_state)`：按存档的剧本、种子与已解析选项重建 Match 骨架，
    替入权威状态、设置盘面日期、按建造记录重建施工桥缓存并清缓存（不重掷开局骰）。
- 共享窗 `scripts/view/series_ui/series_save_ui.gd`（不引用作品或会话、不写文件/权威状态）：
  - `create/sync/summary` 只读宿主传入的存储能力、可保存性、阻塞原因、会话标签、槽摘要、最近自动
    保存时间、版本行与操作反馈；无存储能力时 `showEntry=false`。
  - `request(state, action, host)` 向宿主发 `save/load/clear` 意图；按摘要先守卫（阻塞拒绝保存、
    空槽拒绝读档/清空、不可读槽拒绝读档），记录成功/失败反馈，并通过可选 `refresh` 回调刷新摘要。
  - `render_window(window, state, hooks)` 用共享 `SeriesWindow` 渲染状态行、动作按钮
    （按可用性显示/隐藏保存、读档、清空）、阻塞/自动保存说明、反馈条、槽摘要、版本不符分层提示、
    其他错误提示与版本行；按钮只调用宿主回调。
- 斯摩棱斯克视图 `works/smolensk/view/table.gd`：
  - `_ready` 为会话启用默认单槽存储；`_gear_items` 仅在 `has_save_storage()` 时追加「存读档」，
    顺序为 设置/表/存读档/退出对局（无存储宿主不出现空入口）。
  - 新增模态层（半透明遮罩 + 居中 `SeriesWindow`），`_open_save_window/_close_save_window/
    _save_context/_save_host/_save_action/_save_intent_save/_save_intent_load/_save_intent_clear/
    _render_save_window/_layout_save_window`；取消键/快捷键在存读档窗打开时优先关闭窗口并拦截普通操作。
  - 读档成功：`_apply_loaded_session` 切换为会话当前对局、复位全部瞬态 UI、重新配置地图并刷新；
    失败保留当前盘面并显示共享窗反馈。`_render` 同步调用边界自动保存检测。

## 验收对照

- 初设未确认/结算未完不提供保存，可用时展示保存/读档/清空，清空不改盘面：
  `smolensk_save_cases.gd::_blocked/_save_restore/_table_integration`、
  `series_ui_flow_cases.gd::_save_flow`（阻塞、可用动作、清空刷新、真实按钮回调与槽摘要）。
- 阶段/回合切换自动保存、阻塞跳过、退出读取继续一步对照未中断会话的剧本/阶段/选项/盘面/骰序：
  `smolensk_save_cases.gd::_autosave/_save_restore`（新会话换剧本/种子/非默认选项读档后逐字段一致，
  再走一步与未中断会话一致；旧档保护与阻塞边界跳过）。
- 临时目录验证损坏、版本不符与拒绝恢复，旧档不被后续自动保存覆盖，无存储宿主不显示空入口：
  `smolensk_save_cases.gd::_rejections/_autosave/_table_integration`、
  `series_ui_flow_cases.gd::_save_flow`（无存储 `showEntry=false` 等）。
- 共享 UI 不引用作品或会话、不写权威状态：共享源扫描 0 违规、
  `series_ui_cases.gd::_shared_boundary`、`series_ui_flow_cases.gd::_boundary`、
  `smolensk_save_cases.gd::_source_guards`。

## 验证

- `series_ui_cases + series_ui_flow_cases + smolensk_save_cases + smolensk_ui_flow_cases +
  match_session_cases + 斯摩棱斯克规则/运行时/供油/堆叠/控件/流程 + save_resume_cases`：`2257/2257`
- `smolensk_save_cases.gd` 单跑：`112/112`
- 共享 UI 禁用词/作品/会话引用扫描：0 违规（16 个共享 UI 文件）
- 脚本语法检查（`table.gd`、`match_session.gd`、`match_save.gd`、`series_save_ui.gd`、`match.gd`）：通过
- 真实场景窗口截图（`docs/ui-preview/`）：
  - `issue13-save-window.png`：齿轮菜单打开的存读档窗，保存成功反馈、槽摘要与三动作按钮。
  - `issue13-save-version.png`：临时槽版本改为 99 后的版本不匹配分层提示（涉及层/期望/实际/建议），
    隐藏读档并保留保存/清空。
- 说明：全量 21441 条未整跑；未录短录屏（以两张同局面对照截图替代）。

## 提交

- 本次改动随提交推送到 `origin/main`，提交信息含 `Closes #13`。
