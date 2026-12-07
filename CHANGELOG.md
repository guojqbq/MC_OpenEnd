# CHANGELOG — MC_OpenEnd（P0–P20 阶段变更记录）

分支：`codex/r2026a-topology-comparison`  
参数基线：`guojqbq/MC_RM108_Softswitch` `main` @ `e4da21c294b4165d707ba2a1a44b4823b8e70725`

## 2026-12-07 — P12 R2026a 复核闭环与 P13–P20 星接—开绕组动态软切换研究

### P20 — 文档同步、变更记录与最终交付验收
- 更新 `README.md`、`VALIDATION.md`、`progress.md`、`PROJECT_HANDOFF.md`，新增本 `CHANGELOG.md`。
- 核查仓库清洁度（完整保留历史固定四拓扑模型 `PMSM_Topology_Comparison_R2026a.slx`、P0–P11 历史数据及用户未提交思维导图文件），推送开发分支至 GitHub。

### P19 — 工程图表、技术报告与 8 页中文汇报 PPT（`ac50050`）
- 运行 `plot_softswitch_results` 导出 8 组高清 PNG+SVG 工程图至 `results/softswitch/figures/`。
- 撰写完整技术报告 `docs/softswitch_technical_report.md`。
- 通过 `scripts/generate_softswitch_ppt_spec.py` 与 `scripts/build_softswitch_ppt.ps1` 由实测 CSV 自动构建 `docs/Star_OEW_SoftSwitch_P13_P20.pptx`（8 页 16:9），并在 PowerPoint 中导出 8 页 PNG 逐页目视检查确认无重叠。

### P18 — 第二阶段机械旁路及 ZCS/ZVS 软切换开关级仿真（`195c4c4`）
- 优化 `scripts/softswitch_fsm.m`（精确 1 拍延迟补偿过零触发 + 末极 KCL 自然归零）与 `scripts/build_softswitch_drive.m`（旁路参考节点接 INV2 浮空轨），重建模型并实跑 4 组工况。
- 输出 `results/softswitch/p18_phase2_acceptance.csv` 及 `waveforms/p2_*.csv`：全部 4 组触头恢复电压 `< 1.75 V` 无弧、ΔT `2.31–3.31 N·m`、稳态 `INV2 Cond = 0 W`、旁路损耗 `18.42 W`（150 N·m）；揭示并定量记录逐相第 2 极并联环流机理。

### P17 — 第一阶段电子式 INV2 钳位双向无扰切换开关级仿真（`4bd69ff`）
- 实跑 R2026a 7 组开关级工况并输出 `results/softswitch/p17_phase1_acceptance.csv` 及 `waveforms/p1_*.csv`。
- 双向阶跃、自动加减速与再生制动 5 组全部 PASS（ΔT `2.12–4.84 N·m`，电子星接 `i0=0.00018 A`、`INV2 Sw=0.0 W`、`INV2 Cond=148.0 W`）；2 μs 死区+S1 实测 INV2 开关损耗降 34.9%（`CHECK`）；硬共母线直钳零序峰值 `7,174.9 A`（`DIAG_CONFIRMED`）。

### P16 — 统一控制器、电压分配器、状态机与双 Variant 软切换模型（`f704767`）
- 新增 `scripts/init_softswitch_params.m`、`softswitch_decision.m`、`softswitch_fsm.m`、`softswitch_control.m`、`softswitch_pwm.m`、`build_softswitch_drive.m`、`build_softswitch_model.m`、`run_softswitch_sim.m`。
- 生成 `models/PMSM_Star_OEW_SoftSwitch_R2026a.slx`，双 Variant（`PHASE1_ELECTRONIC`、`PHASE2_MECH_BYPASS`）均通过 R2026a `Update Diagram` 和短仿真冒烟验证。

### P15 — 双驾驶循环能耗收益与滞环切换防抖分析（`5598e45`）
- 严格分离 SVPWM 与 DPWM1 调制归因，新增 `scripts/study_softswitch_cycle.m`，在 Cycle A（P10 公共循环）与 Cycle B（165 km/h 高速动态循环）完成 SiC+SiC 与 SiC+IGBT 灵敏度双向积分。
- 输出 `results/softswitch/p15_cycle_energy_summary.csv`、`p15_cycle_traces.csv`、`p15_cycle_switching_events.csv`（全采样 0 无效点，Cycle B 滞环后仅 2 次切换）。

### P14 — 五类模式精细损耗分解、最优 α* 与全工况效率 Map（`f0203ad`）
- 新增 `scripts/softswitch_loss_model.m` 与 `scripts/study_softswitch_maps.m`，在 3,182 网格点上区分物理星接、电子式等效星接、机械旁路星接、固定开绕组与优化开绕组导通及开关损耗。
- 输出 `results/softswitch/p14_*.csv`（含最优切换边界、最优电压分配系数 $\alpha^*(n,T)$、旁路电阻灵敏度及 SiC+IGBT 异构对照）。

### P12–P13 — P12 R2026a 实跑复核闭环与 P13 增量架构设计（`7d2bb61`）
- 新增 `scripts/p12_matlab_verify.m` 并实跑：生成 `case02_envelope_unlimited.csv`、交叉校验 `p12_matlab_crosscheck.csv`（偏差 `4.99e-10 N·m`）、无 250 kW 截断效率 Map `p12_efficiency_map_uncapped.csv`（1,980 共同可行点）及 R2026a 重绘四拓扑图。
- 新增 `docs/p13_softswitch_architecture.md` 完成代码审计与物理回路分析。

## 2026-12-04 — P0–P12 历史里程碑（只读保留）
- `d2d0f11`：P12 独立常参数 dq 包络、最低母线参考及源码修正。
- `1439b48`–`0563df4`：P11 四拓扑开关级验收、八图、四页 PPT 与交接。
- `72d9ae2`–`bb8a0e6`：P5–P10 固定角接扩展、资源/效率/最低母线/BOM/合成循环完整体系。
- `25e48fe`–`d6b59c8`：P0–P4 固定星接 v0.3 复算、开绕组 S0/S1/S2、双三相六相及 53 工况对比矩阵。
