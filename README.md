# MC_OpenEnd — PMSM 三拓扑统一仿真研究

本仓库用于在 **MATLAB/Simulink R2026a** 中建立可复现的电机控制仿真，统一比较：

1. 星接三相 PMSM + 单逆变器 + FOC；
2. 开绕组三相 PMSM + 双逆变器 + FOC，含共模/零序电压与零序电流抑制对照；
3. 双三相（六相）PMSM + 两组三相逆变器 + FOC。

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

已生成的顶层模型位于 `models/PMSM_Topology_Comparison_R2026a.slx`。模型工作区自带默认参数。双击 `Topology`，可在运行前选择 `STAR`、`OPEN_END` 或 `DUAL_THREE_PHASE`。`run_all_cases` 支持工况名数组，例如 `run_all_cases(["star_7k","dual_7k"])`。批处理日志列出 Update 和 Sim 状态，指标汇总在 `results/metrics.csv`，原始波形 MAT 在本地 `results/raw/comparison`。

本次并行运行的原始工况分别位于 `results/raw/study-final-*/raw/comparison`。可将这些目录作为第二个参数传给 `export_results` 合并，后传入的同名工况覆盖先传入的记录。`config/experiment_matrix.csv` 列出名义、频率、供电和动态工况。

主要交付见 [统一模型](models/PMSM_Topology_Comparison_R2026a.slx)、[技术报告](docs/technical_report.md)、[结论](docs/conclusions.md)、[对比演示](docs/Topology_Comparison_Result.pptx) 与 [逐项验证](VALIDATION.md)。

将 [v0.3 发布包](https://github.com/guojqbq/MC_RM108_Softswitch/releases/tag/rm108-star-thd-v0.3) 下载为 `.refs/RM108_StarTHD_v0_3.zip`。原版复算在新解压副本中运行包内的 `run_rm108_thd_matrix_v0_3('optimized')`。清理后复算调用 `prepare_fixed_star_v03`，再按相同方式运行新副本的矩阵。矩阵接受第二个参数 2000、3000 或 4000，以便用不同副本按转速并行。`VALIDATION.md` 记录实际执行及遗留项。

## 安全边界

仅允许仿真和研究脚本工作；不得改动原有电机控制固件、烧写硬件、控制电机台架，或覆盖参数来源目录。模型应保存为独立、可复现的 `.slx` 工程。
