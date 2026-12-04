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
