# P5–P11 设计与证据路径

沿用现有顶层、物理桥、FOC 与批处理入口。`DELTA` 增为第 4 个 Variant，既有拓扑编号与 P4 结果路径保留。三相 Δ 使用六端电机，以外部物理连线接成 A→B、B→C、C→A，分别量测绕组和桥臂线电流。

| 阶段 | 新增入口及源数据 | 结果 |
| --- | --- | --- |
| P5 | `scripts/study_machine.m`、`scripts/dq_operating_points.m`、`scripts/run_four_topology.m` | `results/four_topology/` 下的磁感矩阵、Case 01 外特性和摘要 |
| P6/P8 | `scripts/study_controller.m`、`config/device_library.csv` 及同一批处理入口 | Case 02 资源与 Case 04 母线扫描、最低值、失配约束 |
| P7/P9/P10 | `scripts/study_losses.m`、`scripts/study_platform.m`、`scripts/study_cycle.m` | Case 03 效率 Map、Case 05 筛选和 BOM、循环能耗 |
| P11 | `scripts/run_four_switching.m`、`scripts/plot_four_topology.m`、`scripts/build_four_topology_presentation.mjs` | 代表点、日志、八张 PNG/SVG、`docs/Topology_Comparison_P5_P11.pptx`、技术报告和 `PROJECT_HANDOFF.md` |

本地大体量仿真文件进入已忽略的 `results/raw/`。可提交的独立工况摘要、波形窗口和日志节选放在 `results/four_topology/`。先按常参数模型计算约束上界，再以实际开关模型校验代表点。器件、热、成本和车辆假设分别记录来源与适用区间。
