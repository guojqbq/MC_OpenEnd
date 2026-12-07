# 变更记录

## 2026-12-07

| 阶段 | 变更 | 证据 |
| --- | --- | --- |
| P12–P13 | 快进 P12 分支、审计和复用清单，复跑 Case 01/02、效率 Map 和循环，输出无功率预算对照 | `2027570`，`results/p12_replay/` |
| P14–P15 | 同一 dq0 FOC 上接入电压分配、三桥臂同步钳位、切换状态机和调度决策 | `47f2293`，`run_star_oew_switching`、开关仿真和验收表 |
| P16–P18 | 实际门极事件估算、四模式部分效率 Map、电压分配最优边界、原合成轨迹积分 | `47f2293`，`study_star_oew_efficiency`、`study_star_oew_transition_energy`、`study_star_oew_cycle` |
| P19 | 浮置星点旁路、低电流和低触点电压门槛、INV2 联锁 | `run_star_oew_bypass`、旁路验收和波形 |
| P20 | 技术报告、汇报 PPT、验收、交接和局限性 | `docs/star_oew_report.md`、`VALIDATION.md`、`PROJECT_HANDOFF.md` |
