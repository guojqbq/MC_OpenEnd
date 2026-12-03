# Star THD v0.3 复用审计

## 版本与工况

来源为 [RM108 Star THD v0.3 Release](https://github.com/guojqbq/MC_RM108_Softswitch/releases/tag/rm108-star-thd-v0.3)。ZIP SHA-256 为 `0801916ab9f7f21931ad8539b1d66170e7113a82ee967b2b14aafe3ae33aa31f`。原包九工况为 2000、3000、4000 rpm 各配 10、20、30 N·m。求解时长 0.6 s，统一统计末 100 ms。原包的速度夹具为理想转速源，比较模型另行运行自由机械轴及速度 PI。发布方报告低频整数谐波 0.307%–1.468%，宽频非基波 5.436%–21.909%。项目复算以 `results/release_v03_comparison.csv` 中独立列的日志证据为准。

| 来源 | 处理 | 复用点 |
| --- | --- | --- |
| `PMSM6T_RM108_StarTHD_v0_3_dev.slx` | REUSE / ADAPT | 保留电流控制、开关级三相桥、双更新 SVM、固定转速夹具、测量链、原包九工况脚本。将外部重构连接改为 PMSM 内接星点。 |
| `model/reference/RM108_softswitch.slx` | ADAPT | 使用模块结构识别 v0.3 的遗留网络。旧 FSM、继电器、角接输出映射仅用于查核。 |
| `model/reference/OEWPMSMVelocityControl.slx` | REBUILD | 参考同绕组双端、分桥和机械传感器接法。在比较模型中重新实现同母线 S0/S1/S2 调制、时序、测量及源边界。 |
| R2026a `PMSM (Six-Phase)` | REUSE | 使用物理合成端口和两组星点。R2026a 的两组绕组固定相差 30°。掩膜 `lam` 的单位为 N·m·s/rad，表示阻尼。 |

原包 FFT 采用无低通的线性插值，保留最后重复时刻。固定 100 ms 窗下频率分辨率为 10 Hz，基波为指令机械转速乘极对数。5 kHz 指标累加二次以上的整倍频功率，50 kHz 指标累加除直流和基波之外的正频率功率。两项各取三相最大值。
