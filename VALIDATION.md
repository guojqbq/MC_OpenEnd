# MATLAB R2026a 验证记录

## P0 环境与来源

| 检查 | 状态 | 证据 |
| --- | --- | --- |
| 最新 `main` | PASS | `FETCH_HEAD` 与本地 `main` 均为 `cdff966062741fb918a1beefc67e7e4f2bc26e02`。 |
| 参数快照及 Release 哈希 | PASS | 参数 `main` 为 `e4da21c294b4165d707ba2a1a44b4823b8e70725`。ZIP SHA-256 为 `0801916ab9f7f21931ad8539b1d66170e7113a82ee967b2b14aafe3ae33aa31f`。 |
| MATLAB 启动及许可 | PASS | `26.1.0.3251617 (R2026a) Update 2`。Simulink、Simscape、Power_System_Blocks、Motor_Control_Blockset 的 `license('test',...)` 均返回 1。版本调用见 `scripts/check_environment.m`。 |
| 原版九工况重新仿真 | 部分完成 | `results/raw/release-{2000,3000,4000}/resume.log`。已完成六个 10/20 N·m 工况，分别与原表吻合。 |

P0 的 Matlab 调用为 `addpath('scripts'); check_environment`。参考资产和大型运行输出为本地只读快照或可再生输出。

## P1 固定星点复算

`prepare_fixed_star_v03` 在新副本中清除源模型的星角重构电路和控制。R2026a 已运行清理后 2000/3000/4000 rpm 三个 10 N·m 工况。相对原版复算，5 kHz THD 分别变化 +0.3183、+0.0059、−0.1639 个百分点。三点的转速及平均转矩通过上游有效点判定。20/30 N·m 结果继续按原包 0.6 s 工况计算。逐点证据见 `results/release_v03_comparison.csv`。
