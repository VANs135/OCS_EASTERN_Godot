# docs 索引

`docs/` 下分三类，只有第一类可以自由编辑；第二类是脚本产出，第三类是素材。

## 一、手写文档（6 份有效 + 1 份旧链接占位）

| 文档 | 管什么 |
| --- | --- |
| `ttw-交接.md` | **入门先读这份**。环境与验证命令、架构职责、当前状态、已裁决口径、禁区、接手建议；§10 之后是逐轮修正记录 |
| `ttw-架构.md` | 2026-12-01 迁移期架构快照与结构证据；开头有 2026-12-15 校注，现行口径看 `东线架构路线.md` |
| `ttw-遗留TODO.md` | 仍开放事项、观察项、已结清摘要、验收基线 |
| `ttw-规则资料.md` | 盘面例外登记、TTW/TFB/克里米亚专规对照、四作专规与剧本接入盘点 |
| `东线架构路线.md` | **改架构前先读**：分层定名、七条硬规则、多作入口现状、目标结构与改造顺序 |
| `README.md` | 本索引 |
| `三层架构落地规范.md` | 旧链接占位，规范内容已并入 `东线架构路线.md`；不要再往这里追加 |

2026-12-13 做过一次合并：原先 14 份带日期的叙事文档收敛为 7 份（3 份改名、9 份被吸收后删除、3 份新写），被吸收的 9 份原文可从 `git show 76f3997:docs/<文件名>` 取回。2026-12-15 又把 `三层架构落地规范.md` 的规范条文并入 `东线架构路线.md`，原文件留作旧链接占位。

`2026-12-01-第三冬工程交接.md`、`2026-12-02-第三冬工程交接.md`、`2026-12-01-下一步计划.md`、`2026-12-03-第三冬通规上移TODO.md`、`2026-12-07-第三冬专规接入核查.md`、`2026-12-09-第三冬专规代码审查TODO.md`、`2026-12-03-第三冬专规盘面例外.md`、`2026-12-03-TTW-TFB-克里米亚专规对照.md`、`2026-12-04-四作专规与剧本接入盘点.md`

新内容请直接追加到对应的手写文档，不要再新建带日期的副本。

## 二、工具产出（不要手改）

被门禁或脚本读取，改了会被覆盖或导致门禁误判：

| 文件 | 生产者 |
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