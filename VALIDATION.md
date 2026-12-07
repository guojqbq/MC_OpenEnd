# MATLAB R2026a 验证记录

## P0 环境与来源

| 检查 | 状态 | 证据 |
| --- | --- | --- |
| 最新 `main` | PASS | `FETCH_HEAD` 与本地 `main` 均为 `cdff966062741fb918a1beefc67e7e4f2bc26e02`。 |
| 参数快照及 Release 哈希 | PASS | 参数 `main` 为 `e4da21c294b4165d707ba2a1a44b4823b8e70725`。ZIP SHA-256 为 `0801916ab9f7f21931ad8539b1d66170e7113a82ee967b2b14aafe3ae33aa31f`。 |
| MATLAB 启动及许可 | PASS | `26.1.0.3251617 (R2026a) Update 2`。Simulink、Simscape、Power_System_Blocks、Motor_Control_Blockset 的 `license('test',...)` 均返回 1。版本调用见 `scripts/check_environment.m`。 |
| 原版九工况重新仿真 | PASS | `results/raw/release-{2000,3000,4000}/resume.log`。九点有效，5 kHz 和 50 kHz 指标均与发布表吻合。 |

P0 的 Matlab 调用为 `addpath('scripts'); check_environment`。参考资产和大型运行输出为本地只读快照或可再生输出。

## P1 固定星点复算

`prepare_fixed_star_v03` 在新副本中清除源模型的星角重构电路和控制。R2026a 已运行清理后 2000/3000/4000 rpm 全部 10/20/30 N·m 工况。九点的转速和平均转矩均通过上游有效点判定。清理后的 5 kHz THD 为 0.265%–1.786%，宽频非基波为 5.397%–21.884%。与原版按点比较，5 kHz THD 最大绝对变化为 0.3183 个百分点。逐点证据见 `results/release_v03_comparison.csv`，清理后日志为 `results/raw/fixed-star-{2000,3000,4000}.log`。

## P2 开绕组与零序

PASS。`check_gate_ports` 逐门极驱动详细三相桥，在 10 V 仿真夹具中识别 `AH, AL, BH, BL, CH, CL`。每次只改变对应极，测得开通极 9.2 V（高）或 0.8 V（低），未选极保持 5 V。`results/raw/gate-port-final.log` 为夹具输出。早期离散桥出现异常直流功率，相关模型和输出作为调试记录保存在本地。正式比较复用 v0.3 的详细三相桥与门极多路复用器。

同母线 844 V、7 kHz、2000 rpm、10 N·m 三模式均完成求解。S0/S1/S2 的 `u0` RMS 分别为 62.284、0.533 和 17.181 V，`i0` RMS 为 37.119、1.126 和 1.301 A。S1 相对 S0 降低约 97.0% 的 `i0` RMS。5 μs 死区下，S2 的 `i0` RMS 为 5.459 A，S1 为 6.114 A。S2 的收益依赖死区与零矢量驻留裕量。证据见 `results/raw/final-oew.log` 与 `final-sensitivity.log`。

## P3 双三相与统一顶层

PASS。`scripts/build_model.m` 生成 `models/PMSM_Topology_Comparison_R2026a.slx`。R2026a 的三个配置均独立通过 `set_param(model,'SimulationCommand','update')` 与 0.015 s 短 `sim`，见 `results/raw/delivery-model-check.log`。双三相的两组绕组通过实际相分离器与两座桥相连，共用六相块的一个转子和 30° 固定结构。`lam` 的单位为 N·m·s/rad，建模中保留物理角度，并用单独粘滞阻尼设置机械摩擦。

名义双三相工况的平均转速 2000.021 rpm，电磁转矩 10.210 N·m，重建转矩与轴侧平衡一致。速度环、两组实际电流反馈、公共 dq 与差模控制均投入。六相参数为总铜量等效假设，来源和敏感性定义见 `config/assumptions.md`。

## P4 比较矩阵与验收边界

`run_all_cases` 的 53 个共母线、分源、动态、四象限、跌落、频率、死区和敏感性工况均完成求解和指标提取。`results/metrics.csv` 的 `Status` 记录执行结果，`SteadyValid`、`SpectralValid`、`PowerBalanceValid` 和 `CurrentLimitExceeded` 单独记录工况验收。五个名义 7 kHz 配置的前三项均通过。解析转矩包络独立于开关仿真结果，以 `calc_envelope` 复算。

- `dual_regen_neg` 与 `oew_s0_dead_5us` 首次运行因详细 IGBT 块的连续过零终止。使用自适应过零重试均到达停止时间，并通过末窗稳态和功率检查。原日志为 `final-transients.log`、`final-sensitivity.log`，重试日志为 `final-retry.log`。
- 0→12,000 rpm 的短加速指令触发限流及调制约束，三个拓扑均未到达指令，实际相电流峰值均超过各自命令上限。预置 8400 rpm 后，开绕组 S1 通过 10,000 rpm 末窗校核。星接与双三相的负 d 轴电流显示弱磁投入，但稳态误差超过 FFT 门槛。
- 双三相单桥门极关断夹具完成 120 N·m 负载。实际测得 2000.209 rpm、120.228 N·m，关断组最大相电流 RMS 0.038 A。原始记录为 `final-fault.log`，模型入口为 `configure_bridge_shutdown`。
- R2026a 固定 30° 六相块用磁耦合与绕组电阻做模型敏感性分析。几何角度扫频、实物损耗标定、对地漏电和更复杂故障需要额外资料与模型。
- 7 kHz 的 1000 步/PWM 细化中，星接、开绕组 S1 和双三相均通过稳态、频谱与功率检查。双三相首轮因连续过零终止，自适应复跑完成，见 `final-resolution-dual-retry.log`。三者低频 THD 分别为 1.853%、11.787% 和 8.736%。开绕组 S1 的 `i0` RMS 为 1.090 A。

以下示例重跑名义对比与解析包络。

```matlab
addpath('scripts');
run_all_cases('main');
calc_envelope;
```

## P5 四拓扑物理模型及解析外特性

R2026a Update 5 `26.1.0.3346908`，Simulink、Simscape、Simscape Electrical 和 Motor Control Blockset 许可探测均为 1。四个顶层标签均通过 `Update Diagram` 及 0.015 s 独立 `sim`，结果见 `results/four_topology/p5_variant_smoke.csv`。该窗口用于拓扑加载检查，稳态、频谱和功率检查仍沿用 P4 门槛。

`run_four_topology('P5')` 在相同 844 V 和 0.95 调制裕量下输出 11,584 行和 64 组摘要。2401 与 4801 点 Id 网格相比，250 kW 组可行掩码无差异，转矩最大变化 0.08753 N·m。原始数值见 `case01_grid_check.csv`。常参数无上限结果在大电流处是外推上界。应用限制 549.396 N·m 和 200/250/300 kW 供电边界单列，均不代表材料或持续时间的实测许可。

## P6 控制器资源量化

`run_four_topology('P6')` 在 R2026a 输出 4,344 个解析包络点及 12 个资源配置。固定每位置一只 CAB450M12XM3 总芯片数为 30/30/60/60。等六桥臂资源扫描将 Y、Delta 每相分给两套并联半桥，总芯片数均为 60。热筛选及 10% 均流偏差假设下，旋转工况线电流峰值上限依次为 1224/1224/720/684 A。有效芯片绝对面积、并联驱动时序、公共发射/源极寄生以及热阻实测留待确认。并联为解析候选，`SharingNoParallelRequired=0` 标明并联路径仍需验证。

## P7 损耗和效率计算

`run_four_topology('P7')` 生成 12,728 行工况，四拓扑共同可行点 1,826 个。R2026a 对恒转矩 dq 电压功率式与独立的轴端功率、机械阻尼和绕组铜耗核查，最大代数残差 `1.41e−10 W`。这是计算恒等式核查。Simscape 桥侧功率残差、门极事件后处理和分辨率复跑另在 P11 记录。保留冷态旧结果。新 Map 使用 100 ℃ 铜阻、7 kHz、2 μs 统一死区和同一 1200 V 半桥每位置资源。铁耗和磁体损耗字段留缺，频率扫描不作为产品开关频率选定依据。

## P8 母线电压平台匹配

`run_four_topology('P8')` 重新生成 844 V Y 的 181 点峰值与 181 点连续目标，经 594 组母线/匝数/供电筛选，得到 29 组全速域解析匹配。共同母线固定绕组最低值依次为 Y 844.00 V、Delta 638.64 V、OEW S1 487.29 V、DTP 844.00 V。DTP 0.5 匝数系数为 422.00 V，采用等铜量的双倍单相导线截面，峰值电池电流约 592.4 A。OEW 固定绕组 487.29 V 对应约 513.0 A。两者需评估低压高流的线束、铜排、端子及 DC-link 电容。

目标采用 549.396 N·m 应用峰值上限、373.54 N·m 连续需求上限、245 kW 机电侧与 5 kW 逆变器预算。电池功率 250 kW、650 A、10 mΩ 内阻为假设。最低值以桥端带载电压报告，源侧另含压降。隔离分源按两桥均分电压和 97% 调理效率假设，独立报告。各设计逐点弧线见 `case04_pointwise.csv`，电容纹波为平衡相电流推得的保守上界，尚需回路寄生和动态实测验证。

## P9 器件与成本筛选

`run_four_topology('P9')` 扫描 12,096 个候选，429 组满足所定解析包络和器件、结温、供电筛选，85 组处于条件 Pareto。计算按 `1.10×标称桥端电压 + 60 V` 估计最大关断应力，采用器件额定耐压的 80% 或 85% 折减。相同的 844 V / 1200 V / 原匝数 Y 工程基准需每开关位置两个 CAB450M12XM3 模组支路才通过模型筛选，以其电驱 BOM 归一为 100。7 kHz 的最低模型 BOM 分别为 Y 100.0、Delta 88.9、OEW 111.2、DTP 112.7。最低 Delta 候选为 500 V 和八并联 NTH4L018N075SC1，功率器件系数上调 40% 时升至 101.8。器件并联寄生、寿命、过冲、实际热阻与供应链报价均待确认。

## P10 循环能耗

`run_four_topology('P10')` 将同一辆 1950 kg、8.5 速比的合成车辆映射到 Case 03 的双向功率图。480 s、5.28125 km，每种拓扑均覆盖全部 481 个时间采样，插值限于已计算且合格的图域。Y / Delta / OEW / DTP 净能耗依次为 13.4879 / 13.6223 / 13.5173 / 13.4843 kWh/100 km。该例用于复算能量积分与约束作用，待填入可靠车辆和 CLTC/WLTC 输入开展产品级对照。

## P11 验收规则与实跑结果

四 Variant 更新和短 `sim` 以 `PASS_SMOKE` 记录。其余工况 `PASS_STEADY` 需同时满足 P4 的速度误差、转矩平衡、频谱窗、桥端功率平衡和电流峰值判据。运行完成单列 `Execution`，失败原因保留在各标志和各物理量中。物理初始化和额外 dq 参考电压裕量是独立复跑配置，所有工况沿用相同验收门槛。

验收表含 73 次独立开关仿真，4 次短仿真和 35 次稳态验收通过，34 次未达到一项或多项稳态门槛。门极事件脚本处理了 69 次有完整波形的非短窗运行。四拓扑都通过 600 rpm / 200 N·m、4200 rpm / 260 N·m 及低压 4000 rpm / 80 N·m 的稳态检查。低压代表点的母线按 Y/Delta/OEW/DTP 为 631/632/395/432 V。与最低母线解析曲线之间保留约 10 V 启动与控制试验余量。

4,000 rpm / −70 N·m 再生、844 V 下 10,000 rpm / 90 N·m 和 12,000 rpm / 130 N·m、以及上述四个低压下的 10,000 rpm / 90 N·m，均有四拓扑稳态通过记录。对首轮弱磁失配工况，复跑用同一母线和负载选择额外留出 14% 电压余量的初始 dq 参考，保持采样、桥臂保护命令及统计门槛。所有首轮、加密和复跑记录均可按工况 ID 比较。最低桥端电压只在解析模型中逐点搜索，开关级代表点实跑采用上述略高母线。

Delta 在 600 rpm / 200 N·m 从 200 加密到 400 步/载波后，平均转速从 600.580 到 600.199 rpm，桥臂全程峰值由 310.781 到 312.517 A，THD5k 由 1.463% 到 1.168%。固定角接三个节点的相/线电流 KCL 最大误差约 `2.84e−14 A`。三次磁链注入后的绕组 `i0` 为 5.149 A RMS。Δ 端线电压代数和仍约 0，注入量是支路串联反电势。OEW 在 500 V、4000 rpm、80 N·m 和 2 μs 死区两方式均通过稳态，S1/S2 的 `i0` RMS 分别为 5.885/6.282 A，`u0` RMS 28.057/40.057 V。门极事件与厂商能量拟合得到 82.73/109.60 W 开关与恢复估计。8000 rpm 的同母线尝试仍有速度失配，400 步加密降低了该失配状态的 `i0` RMS，但没有使它达到目标速度。

Excel 饱和磁链曲线、IGBT 实装基准、并联均流、器件结温和采购报价条件未满足，相关产品级结论保留为待验证。已检查四页中文 PPTX 的 OpenXML 包、16:9 版式和原生表格，在 PowerPoint 实际打开并导出四页检查版面。八张核心图同时提供 PNG、SVG 与源 CSV。

## P12 专项验证（新增，不覆盖 P0–P11 历史记录）

| 检查项 | 状态 | 证据 |
|---|---|---|
| 独立 dq 约束计算 | PASS（条件解析） | 24 组曲线，每组 181 个速度点，合计 4344 行；实际执行 2401/4801 Id 网格。最大转矩差 0.3161 N·m（含原始常参数上界）。 |
| Y/OEW 电压可行域包含与 DTP 基线等效回归 | PASS（条件解析） | 独立计算函数逐点断言；同电压/电流约束下 OEW 不劣于 Y；原匝数同铜量 DTP 与 Y 重合。 |
| 新 Y 峰值目标最低桥端电压 | PASS（条件解析） | 24 组资源/拓扑/匝数候选，逐点固定转矩搜索；见 p12_voltage_reference_summary/detail.csv。未含持续、完整热与供电约束。 |
| MATLAB 脚本、Simulink 开关级及高电流饱和 | NOT-RUN | 当前环境无 MATLAB/Simulink/Octave，缺少可信磁链表、退磁线与热数据；不得使用旧开关级证据充当 P12 验收。 |
| P7–P10 新目标完整效率/成本及循环 | NOT-RUN | 历史数据保留，P12 新目标仅计算最低电压、铜耗与电机输入需求代理。 |
| PPTX 重建与 PowerPoint 验证 | NOT-RUN | 已修改生成源码，原二进制仍为 P11 版本。 |

独立参考计算实际在 JavaScript 执行环境运行，不是 MATLAB 仿真；原记录状态 PARTIAL，以下补充 R2026a 实跑闭环及 P13–P20 验证证据。

## P12 R2026a 实跑闭环复核（2026-12-07）

| 检查项 | 状态 | 证据 |
|---|---|---|
| MATLAB R2026a 环境与许可 | PASS | `26.1.0.3346908 (R2026a) Update 5`，Simulink / Simscape / Power_System_Blocks / Motor_Control_Blockset 许可均为 1。 |
| `run_four_topology('P6')` 生成无功率上限包络 | PASS | 生成 `results/four_topology/case02_envelope_unlimited.csv`（4,344 行），保留历史 `case02_envelope.csv`。 |
| MATLAB vs JS 独立包络交叉校验 | PASS | `results/four_topology/p12_matlab_crosscheck.csv`：Case 01 无输入限制最大转矩差 `4.99e-10 N·m`；Case 02 2401 vs 4801 网格差 `0.22–0.32 N·m`。 |
| 受影响效率 Map 复核（解除 250 kW 人为限额） | PASS | `results/four_topology/p12_efficiency_map_uncapped.csv`（12,728 行，共同可行点由 1,826 增至 1,980；OEW 可行 2,845 点 / 518.36 kW；dq 能量残差 ≤`2.04e-10 W`）。 |
| 四拓扑工程图 R2026a 重绘 | PASS | `plot_four_topology` 重新生成全部 Case 01/02 主图及 250/245 kW 独立预算对照图（PNG + SVG）。 |

## P13–P20 星接—开绕组动态软切换与全工况效率优化验证（2026-12-07）

| 阶段 | 检查项 | 状态 | R2026a 实跑证据与关键数据 |
|---|---|---|---|
| P13 | 代码审计、源参数一致性与回路边界设计 | PASS | 校验本地源仓库与 `.refs` `load_rm108_motor_parameters.m` 零差异；交付 `docs/p13_softswitch_architecture.md`。 |
| P14 | 五模式精细损耗与效率 Map（3,182 网格点） | PASS | `results/softswitch/p14_mode_summary.csv`：PhysicalStar `94.344%`、ElectronicStar `94.023%`（INV2 导通 `368.5 W`、开关 `0 W`）、MechBypassStar `94.305%`（旁路 `46.1 W`）、FixedOEW_S1 `95.466%`、DynSwitch_MechBypass `95.652%`（≥95% 占比 `83.83%`；SiC+IGBT 下较 FixedOEW `+0.724 pp`）。dq 残差 ≤`2.09e-10 W`。 |
| P15 | 双驾驶循环能耗与滞环切换防抖 | PASS | `results/softswitch/p15_cycle_energy_summary.csv`（零无效点）：Cycle A 复现 P10 `13.488 kWh/100km`，动态机械旁路较固定 OEW 节能 `-0.50%`（SiC+SiC）/`-2.82%`（SiC+IGBT）；Cycle B（0–165 km/h）滞环后仅 2 次切换，动态机械旁路 `20.869` 优于物理星接 `-0.60%` 且优于固定 OEW `-0.09%`（SiC+IGBT `-0.62%`）。 |
| P16 | 独立软切换模型构建与双 Variant 冒烟 | PASS | `build_softswitch_model` 生成 `models/PMSM_Star_OEW_SoftSwitch_R2026a.slx`，`PHASE1_ELECTRONIC` 与 `PHASE2_MECH_BYPASS` 均通过 `Update Diagram` 和 `0.015 s` 开关级短仿真（`results/raw/softswitch/p18_p19_final.log`）。 |
| P17 | 阶段一电子式双向无扰切换开关级验收（7 工况） | PASS / CHECK | `results/softswitch/p17_phase1_acceptance.csv`：双向阶跃、自动加减速、再生制动 5 组全部 **PASS**（ΔT `2.12–4.84 N·m`，电子星接 `i0=0.00018 A`、`INV2 Sw=0.0 W`、`INV2 Cond=148.0 W`）；2 μs 死区+S1 稳态转矩达标、实测 INV2 开关损耗降 `34.9%`，因 `i0=12.44 A` 记 `CHECK`；硬共母线直钳零序峰值 `7,174.9 A`（`DIAG_CONFIRMED`）。 |
| P18 | 阶段二机械旁路 ZCS/ZVS 软切换开关级验收（4 工况） | PASS / CHECK | `results/softswitch/p18_phase2_acceptance.csv`：反向 ZVS 闭合（`0.00 V`）与三相同步 ZVS 断开（`0.96 V`）全部 **PASS**；全部 4 组触头电压 `< 1.75 V` 无弧、ΔT `2.31–3.31 N·m`、稳态 `INV2 Cond=0 W`、`Bypass=18.42 W`（150 N·m）；逐相断开揭示第 2 极并联环流（43.95 A @ 1.54 V，第 1 极 `-4.43 A`、第 3 极 `-0.95 μA`），如实记 `CHECK`。 |
| P19 | 高清工程图、技术报告与 8 页中文 PPTX | PASS | `plot_softswitch_results` 导出 8 组 PNG+SVG 图；完成 `docs/softswitch_technical_report.md` 与 `docs/Star_OEW_SoftSwitch_P13_P20.pptx`，并在 PowerPoint 中导出 8 页 PNG 目视检查确认零重叠。 |
| P20 | 文档同步、变更记录与分阶段 GitHub 推送 | PASS | 更新 `README.md`、`VALIDATION.md`、`progress.md`、`PROJECT_HANDOFF.md`、`CHANGELOG.md`，保留原固定四拓扑资产与用户未提交文件，分阶段提交至 `codex/r2026a-topology-comparison`。 |
