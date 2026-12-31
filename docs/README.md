# docs 索引

`docs/` 下分三类：一份主方案、一组门禁数据、一组素材。

## 一、主方案（唯一一份，可直接编辑）

| 文档 | 管什么 |
| --- | --- |
| `东线方案.md` | **入门、改架构、改规则前先读这份**。项目统计、作品与剧本矩阵、四层定名与七条硬规则、统一契约、入口与运行、十一项门禁、已实现能力、已裁决口径、未完成与待裁决、路线图、工程约束、批次日志、本目录索引 |
| `ttw-规则资料.md` | 事实性参考：盘面例外登记（1.2b POI 卸货格、B2.35 北侧图边单轨）、三作专规对照与中文术语、勘误与空军取表、联动覆盖、规则归属、四作专规与剧本接入盘点。三作各自的 `README.md` 链向它 |

2026-12-31 做过一次合并：原 `东线专规UI分层方案.md`、`东线架构路线.md`、`三层架构落地规范.md`、
`通规动作层边界.md`、`通规UI复用层.md`、`ttw-架构.md`、`ttw-交接.md`、`ttw-遗留TODO.md`、
`smolensk-结算TODO.md` 九份手写文档的全部有效内容已并入 `东线方案.md` 后删除，
原文可从 git 历史 `7da07f9` 及更早的提交取回。

方案性内容一律写进 `东线方案.md` 的对应章；批次过程只留一行到其附录 A，细节留在 commit message。
作品自己的说明留在各作 `README.md`（如 `works/linked-campaigns/README.md`）。

## 二、门禁数据（不要手改、不要删）

被门禁或脚本读取，改了会被覆盖或导致门禁误判：

| 文件 | 生产者 / 消费者 |
| --- | --- |
| `clause-catalog.md` / `clause-catalog.json` | `tools/clause-coverage.ps1` |
| `unwired-judgements.md` | `tools/check-judgements.ps1` |
| `series-ledger.md` | `tools/build-series-ledger.ps1`、`tools/duplicate-scan.ps1` |
| `delegation-audit.md` | `tools/delegation-audit.ps1`、`tools/check-judgements.ps1` |
| `duplicate-accepted.md` | `tools/duplicate-scan.ps1` |
| `gate-whitelist.txt` / `l2-naming-whitelist.txt` | `tools/check-scenarios.ps1` |
| `r7-whitelist.txt` | `tools/check-master-discipline.ps1` |

白名单只允许减少条目，增加条目等于放宽门禁。

## 三、素材

`ui-preview/`：界面预览图、`音乐试听.html` 与说明，带 `.gdignore`，不参与构建。

## 仓库外的资料

- 规则原文：`D:\war game\OCS各作数据库\OCS第三个冬天\TTBDATA NEW\_source_text\`（通规 `_ocs_v43_clean.txt`、专规 `_ttw_living_clean.txt`），剧本原文在 `TTBDATA NEW\_ttw_scenarios_raw.txt`。
- 逐轮复核原始记录：`D:\OCS\备忘录\`。
- 一次性工具与临时产物：`E:\OCS\工作文件\`（不入库）。
