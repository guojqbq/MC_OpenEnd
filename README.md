# MC_OpenEnd — PMSM 四拓扑统一仿真研究

本仓库用于在 **MATLAB/Simulink R2026a** 中建立可复现的电机控制仿真，统一比较：

1. 星接三相 PMSM + 单逆变器 + FOC；
2. 开绕组三相 PMSM + 双逆变器 + FOC，含共模/零序电压与零序电流抑制对照；
3. 双三相（六相）PMSM + 两组三相逆变器 + FOC；
4. 固定角接 PMSM + 单逆变器 + 绕组电流 FOC 和线电流监测。

P5–P11 交付见 [四拓扑技术报告](docs/four_topology_report.md)、[四页中文汇报](docs/Topology_Comparison_P5_P11.pptx)、[交接与复现](PROJECT_HANDOFF.md) 和 [四拓扑结果](results/four_topology/)。Case 04 母线是常参数解析匹配值，实际低压开关验收以逐点记录为准。

### P12 复核与 P13–P20 星接—开绕组动态软切换研究（最新交付）

在完整保留固定四拓扑模型与 P0–P11 历史数据的前提下，新增：
- **独立软切换模型**：[`models/PMSM_Star_OEW_SoftSwitch_R2026a.slx`](models/PMSM_Star_OEW_SoftSwitch_R2026a.slx)（内置 `PHASE1_ELECTRONIC` 电子式 INV2 钳位与 `PHASE2_MECH_BYPASS` 机械旁路 ZCS/ZVS 双 Variant）；
- **技术报告与汇报**：[P13 架构与增量设计](docs/p13_softswitch_architecture.md)、[P12–P20 动态软切换技术报告](docs/softswitch_technical_report.md)、[8 页中文技术汇报 PPT](docs/Star_OEW_SoftSwitch_P13_P20.pptx) 与 [变更记录](CHANGELOG.md)；
- **全量数据与图表**：[`results/softswitch/`](results/softswitch/)（五模式效率 Map、最优分配系数 $\alpha^*$、最优切换边界、双循环能耗、11 组开关级波形与验收表、8 组高清 PNG/SVG 图）。

```matlab
addpath('scripts')
p12_matlab_verify              % P12 R2026a 外特性与无功率上限效率 Map 复核
study_softswitch_maps          % P14 五模式损耗分解、最优 alpha* 与效率 Map
study_softswitch_cycle         % P15 双驾驶循环能耗与滞环切换统计
build_softswitch_model         % P16 构建并冒烟验证双 Variant 软切换 SLX
run_softswitch_sim('all')      % P17-P18 阶段一电子式 + 阶段二机械旁路开关级仿真
plot_softswitch_results        % P19 导出 8 组 PNG/SVG 工程图
```

**最新 Claude Agent 完整主指令：** [docs/AGENT_FULL_TASK.md](docs/AGENT_FULL_TASK.md)

**早期工程细化指令（补充参考）：** [`docs/Claude_Agent_任务指令_R2026a.md`](docs/Claude_Agent_%E4%BB%BB%E5%8A%A1%E6%8C%87%E4%BB%A4_R2026a.md)

**Claude Code 项目入口：** [`CLAUDE.md`](CLAUDE.md)

## 本地准备

建议本仓库克隆到 `C:\workspace\MC_OpenEnd`。

**电机参数权威来源：** [guojqbq/MC_RM108_Softswitch / main / parameters/motor](https://github.com/guojqbq/MC_RM108_Softswitch/tree/main/parameters/motor)。本项目使用**两个仓库**：`MC_OpenEnd` 存放新仿真模型，`MC_RM108_Softswitch` 仅提供源参数。若本机已有 `C:\workspace\MC_RM108_Softswitch\parameters\motor` 且与远端一致，可只读引用；否则由 Agent 自行读取或独立克隆源仓库，不得擅自更改源仓库文件。运行时记录参数来源 commit SHA；源文件包含脚本、常量参数、Ld/Lq 查表与星/角外特性，后者不等于开绕组/六相已验证外特性。

R2026a 需要 Simulink、Simscape 和 Simscape Electrical。复现发布版基线还需要 Motor Control Blockset。在仓库根目录准备固定版本的只读快照。

```powershell
git clone --single-branch --branch main https://github.com/guojqbq/MC_RM108_Softswitch.git .refs/MC_RM108_Softswitch
git -C .refs/MC_RM108_Softswitch switch --detach e4da21c294b4165d707ba2a1a44b4823b8e70725
```

## 构建与运行

```matlab
addpath('scripts')
check_environment
build_model
run_all_cases('main')                       % 同工况 7 kHz，含 S0/S1/S2
run_all_cases('all')                        % 扩展场景，耗时取决于求解器与机器
calc_envelope                              % dq 稳态解析计算
```

已生成的顶层模型位于 `models/PMSM_Topology_Comparison_R2026a.slx`。模型工作区自带默认参数。双击 `Topology`，可在运行前选择 `STAR`、`OPEN_END`、`DUAL_THREE_PHASE` 或 `DELTA`。`run_all_cases` 保留历史入口。比较新工况时给旧入口指定单独输出目录，例如 `run_all_cases("delta_7k",fullfile('results','raw','delta_legacy'))`。默认不传输出目录的 P4 入口会重新生成 `results/metrics.csv`，原始波形 MAT 在本地 `results/raw/comparison`。

```matlab
run_four_topology('all')                    % 四拓扑五 Case，P5–P10
run_four_switching('smoke')                 % 目标文件的四 Variant 短仿真
run_four_switching('replay')                % 低速、基速、弱磁和高速代表点
run_four_switching('collect')               % 汇总本机已经运行的记录与验收状态
study_switch_events                         % 数据手册能量 × 仿真门极事件
plot_four_topology                          % 八张 PNG 与 SVG
```

本次并行运行的原始工况分别位于 `results/raw/study-final-*/raw/comparison`。可将这些目录作为第二个参数传给 `export_results` 合并，后传入的同名工况覆盖先传入的记录。`config/experiment_matrix.csv` 列出名义、频率、供电和动态工况。

主要交付见 [统一模型](models/PMSM_Topology_Comparison_R2026a.slx)、[技术报告](docs/technical_report.md)、[结论](docs/conclusions.md)、[对比演示](docs/Topology_Comparison_Result.pptx) 与 [逐项验证](VALIDATION.md)。

将 [v0.3 发布包](https://github.com/guojqbq/MC_RM108_Softswitch/releases/tag/rm108-star-thd-v0.3) 下载为 `.refs/RM108_StarTHD_v0_3.zip`。原版复算在新解压副本中运行包内的 `run_rm108_thd_matrix_v0_3('optimized')`。清理后复算调用 `prepare_fixed_star_v03`，再按相同方式运行新副本的矩阵。矩阵接受第二个参数 2000、3000 或 4000，以便用不同副本按转速并行。`VALIDATION.md` 记录实际执行及遗留项。

## 安全边界

仅允许仿真和研究脚本工作；不得改动原有电机控制固件、烧写硬件、控制电机台架，或覆盖参数来源目录。模型应保存为独立、可复现的 `.slx` 工程。
