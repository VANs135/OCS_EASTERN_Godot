# 已判定的同名函数（不是重复实现）

`tools/duplicate-scan.ps1` 按"同名 + 函数体 ≥4 行"给候选；这里记已经逐条看过、确认语义不同的。
新增条目必须写清为什么不是重复，不能只抄函数名。

- `campaign_replacement_bank.spend` —— 扣补员池（pax / allyPax / air / eqN）；L1 `supply_dumps.spend` 扣地图补给堆点数并维护未卸货额度，两者数据域不同。
- `campaign_victory.credit` —— 记 VP；L1 `supply_dumps.credit` 是把补给点数入到某格补给堆，两者数据域不同。
- `scenario_judges.overlay` —— 剧本号 → 常量与判据注册表（含 veto 闭包）；L1 `hex_control.overlay` 是单位站位 → 当前格控制覆盖，两者语义不同。
