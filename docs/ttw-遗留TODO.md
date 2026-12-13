# 第三冬遗留 TODO

2026-12-13 合并。原四份清单（`2026-12-01-下一步计划`、`2026-12-03-第三冬通规上移TODO`、`2026-12-07-第三冬专规接入核查`、`2026-12-09-第三冬专规代码审查TODO`）的条目已 99% 结清，只剩下面「仍开放」这几项，所以合并成一份。历史原文取 `76f3997` 的 git 版本，逐条过程见 `D:\OCS\备忘录\2026-12-11-第三冬规则复核待修清单.md`。

## 一、仍开放

1. **九个剧本逐个从正式开局验收到结局**（唯一延续下来的硬项）。
   阶段审计已 9/9 跑到 `ended`，但实盘的移动、战斗、增援、随机事件与中途存读档仍待补；只跑审计脚本不算数。建议先 01（最大盘面）与 07（无 RVGK、全程进攻姿态），再 08/09。
2. ~~07 与 09「不掷补员」没被执行~~（2026-12-13 **已结清** `4fbbfd9`）。
   落地：新增 `campaign_scenario_flags.gd`（只读 `view.scenario`，`after_supply_segment()` 决定补给段后去补员段还是重建段）；补给段 4 处推进、`_complete`、`_skip`（含 `SKIP_SUPPLY` 分支）全走它；`_roll_main` 无表返回 `campaign_replacements_none`；视图不再给按钮；旧存档停在补员段时可直接放行。同时清掉 07 轴心 `fixedPax: 1` 与 turn 5 日程补员（原文 p.49/p.54「There are no replacements at all」），`fixedPax` 只在 >0 时挡跳表。用例 `tests/cases/dnieper_no_replacements_cases.gd`。
3. ~~运行期桥层缺两层~~（2026-12-13 **已结清** `fff26e9`、`08462f5`）。
   `scripts/rules/series/terrain_cost.gd::step_cost` / `trace_step_cost` 增加末位可选 `overlay`（缺省空，现有调用不变）；新增 `works/third-winter/rules/campaign_bridges.gd` 按这一步现算：13.8a 资格（指挥部/工程兵、战斗面、非预备，DG 朝战斗面也算）、13.8b 大河降小河/小河降无额外消耗（只对友军进出该格生效）、1.5 舟桥对相邻 major/minor 格边出 track 桥（离格或翻面即消失，印刷桥与伏尔加级不参与）。接入 `campaign_movement` 两处取费；overrun 不加 overlay（13.8b 明文）。
   追溯口径（12.3d「6.1 节包含的所有移动限制都适用」）：舟桥是图上桥，追溯可过；13.8b 只管单位进出，追溯不吃降档。用例 `tests/cases/campaign_bridge_cases.gd`；05 `A19.34` 三条 minor 边实图核对通过。
4. **4.5 系列可选规则**：21.2 比例损失、HR-7 炮兵因子。用户口径为优先级最低。
5. **专规 4.0 整节**都是可选规则，优先级最最最低；要做也是“专规集的程序”，不影响默认局。
6. **克里米亚与 TFB 的同类条目**：低优先，等第三冬收尾后再继续（含 `works/linked-campaigns/rules/third_winter_crimea.gd` 的 `KHERSON_NEAR/FAR` 两位行号写法）。

## 二、观察项的核对结论（2026-12-13）

三项都查过代码链路，修法与断言写在 `D:\OCS\备忘录\2026-12-13-第三冬观察项修正TODO.md`；三项现已全部结清（07/09 无补员、桥层两层、seam 补值）。

- **地图库 D 34/35 的 `seam_dup_of` 为空**（**已补** `4554540`）：`p50_build_db.py` 用 4.0 px 阈值配对，D↔B 实测 5.7–5.8 px 未命中；`q230_seam_dedupe.py` 另按 70 px 写 `seam_twin`/`seam_primary`，所以 D 侧只有 twin。已按 twin+primary 补齐非主侧的 `seam_dup_of`（源库与仓库快照各 +124 格），248 对孪生格 terrain 逐对相等、twin 互指、0 异常；引擎不读 `seam_*`，属数据卫生。
- **其余「无消费者」字段是冗余不是缺口**：`view.scenario.fortresses` 与 `opening.fortresses` 重复；`missionHexRestriction` 由 2.2c 的「无 Luftflotte HQ 即放行」自然覆盖；`offMapAir.hexes`（07）与 `opening.airBases` 的免费整补登记互重；`mapMarkers` 的 Railhead / RVGK / Wrong Gauge / Special Truck Extender 分别由 `opening.railheads`、`opening.rvgkMarkers`、逐边 `mapGraph.railGauge`（14 个错轨格号的铁路边全为 `standard`）、`transport.json::specialExtenders` 承载。`Pontoon Track Bridge` 标记按 1.5 原文只是 play aid。

## 三、已结清摘要

- **通规 L1 / 过河 / 补给**：12.x「1 SP = 4T」口径已全库统一（01–07 合计 172/365/262/106/132/139/267 T）；12.3d 离格 ZOC 阻挡、12.3c 相邻投递、12.3a 轮式计距、12.5a 换面支付燃料、12.5c-C 单独单位燃料时效、4.5b 格级抵消债、4.8a/13.6a 超堆叠收口、5.8a 战略移动判定均已落地并有正反用例。
- **专规 L2**：RVGK 全链（接缝距离、起点判圈、盘面落点、入盒与最低保有量、免费油阶段）、2.2a 低空扫射收紧为 Ju.87G/Hs.129、2.2f 反坦克轰炸、要塞宣布、图外空军基地、07 一次性 HQ 转移与进攻姿态、03 泥泞终局与补给源、02 第四乌克兰方面军与 Volga 桥逐边状态、04 重建落任意 HQ、06 补给补漏、盘上标记/吨位/运输点接线，全部完成。
- **KG 标记池**：按剧本原文重排（01–03 四枚；04 Balck+Breith；05 Balck+Hube；06 Vorman+Breith；07 Breith 在池、Hube 开局在 A27.9；08 Hube+Breith）。09 的原文（原石译剧本手册 p62–64，扫描页无文本层）**没有 KG 标记可用列表**，已清空其 `kgMarkers`；同日把 `marker_table` 的回落语义改成「未声明才给四枚，显式空表就是没有」，并补 09 的 `noReplacements` / `noRvGK` / `noRailCap`（原文：不进行补员掷骰、不使用 RVGK 区域与指示物、双方铁路运力 0）。07 的 `mapMarkers` 重复条目已删。
- **08 子层**：地图数据库按全图重建（城市名/地形/轨级），防空损失待决持久化、Ju.87G 轰炸值按印面改 17/9、Ju.87D 取消低空扫射资格、天气飞行门禁接通。
- **工程**：仓库清理（`25f8f89`）、格号写法消歧（`6de06e7`）、专规常量去零（`76f3997`）、文档合并（`790b5a4`）。

## 四、验收基线

- 全量 `.\run-tests.ps1`：`15752/15752` 通过，失败 0，`SCRIPT ERROR` 0；末尾两条 `ERROR: Parse JSON failed`（`native_store.gd`）是故意造坏存档的噪声。
- 五项门禁分开跑、全 exit 0：`check-layers`、`tools/check-scenarios.ps1`、`tools/check-master-discipline.ps1`、`tools/check-judgements.ps1`（约 269 秒，307 条零引用全在白名单）、`tools/clause-coverage.ps1`（451＝已引用 448＋结构性豁免 9＋未引用 0）。
- 跑 `run-tests.ps1` 时把 `OCS_SAVE_TEST_DIR` 指向可写独立目录，否则续档用例会因默认目录不可写而红。