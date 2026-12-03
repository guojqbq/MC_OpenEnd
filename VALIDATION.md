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
