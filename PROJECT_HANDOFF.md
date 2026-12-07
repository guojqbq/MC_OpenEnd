# RM108 四拓扑交接

## 2026-12-07 动态切换交接

当前开发分支接续 P12 的 `d2d0f11`，参数仓库版本为 `e4da21c`，本机运行环境为 R2026a Update 2。已在原四 Variant 模型执行短仿真，重跑 P5/P6/P7/P10。P12 的常参数解析和效率预算影响已独立记录。完整磁饱和包络、热边界与极限附近全矩阵复核仍属 PARTIAL。

动态研究入口见 [README](README.md)，结果及限制见 [技术报告](docs/star_oew_report.md) 和 [验收](VALIDATION.md)。

| 交付 | 路径 |
| --- | --- |
| 电子切换独立模型 | [RM108_Star_OpenEnd_R2026a.slx](results/star_oew/RM108_Star_OpenEnd_R2026a.slx) |
| 机械旁路独立模型 | [RM108_Star_OpenEnd_Bypass_R2026a.slx](results/star_oew/RM108_Star_OpenEnd_Bypass_R2026a.slx) |
| 新增 Map、循环、波形、验收和测点 | [results/star_oew](results/star_oew/) |
| 汇报 | [P13–P20 PPTX](docs/RM108_Star_OpenEnd_P13_P20.pptx) |

展开原始门极和详细波形时，读取本地 `results/star_oew/raw` 内每工况的 MAT。Map 和验收表可从 README 的入口重新生成。弱磁回返、死区诱发零序偏差及机械带载转移各自仍需验证。源磁链/交叉饱和、退磁、铁耗、实际开关曲线和触点时序是后续缩小不确定性的输入。

交付分支 `codex/r2026a-topology-comparison`。P4 历史基线 `d6b59c87ace8d884b447cf0dc194ca99520d58fb`，本次任务入口 `99f52e8`。MATLAB `26.1.0.3346908 (R2026a) Update 5`。参数仓库 `guojqbq/MC_RM108_Softswitch` 固定于 `e4da21c294b4165d707ba2a1a44b4823b8e70725`。

## 交付位置

| 内容 | 路径 |
| --- | --- |
| 四 Variant 电气模型 | [PMSM_Topology_Comparison_R2026a.slx](models/PMSM_Topology_Comparison_R2026a.slx) |
| 五 Case 定义及来源 | [four_topology_matrix.csv](config/four_topology_matrix.csv)、[assumptions.md](config/assumptions.md)、[device_library.csv](config/device_library.csv) |
| 结果数据、八张图及可复跑工况 | [results/four_topology](results/four_topology/)、[模型验收](VALIDATION.md)、[运行日志节选](results/four_topology/execution_evidence.txt) |
| 公司中文汇报与工程报告 | [四页 PPTX](docs/Topology_Comparison_P5_P11.pptx)、[四拓扑技术报告](docs/four_topology_report.md) |
| 历史 P4 材料 | [P4 演示](docs/Topology_Comparison_Result.pptx)、[P4 结果](results/metrics.csv)、[历史报告](docs/technical_report.md) |

## 阶段变更记录

| 阶段 | 提交 | 主要文件或记录 | R2026a 调用 |
| --- | --- | --- | --- |
| P5 | `72d9ae2` | 顶层、固定 Delta、Case 01、DTP 自/互感、四 Variant 短仿真 | `build_model`、`run_four_topology('P5')`、`run_four_switching('smoke')` |
| P6 | `dc97e0b` | `case02_*` 资源、电流、热约束包络 | `run_four_topology('P6')` |
| P7 | `f9a9185` | `case03_*` 共同域和部分效率、厂商器件数据 | `run_four_topology('P7')` |
| P8 | `0775fc3` | `case04_*` 源侧、桥侧与逐点包络匹配 | `run_four_topology('P8')` |
| P9 | `1754a29` | `case05_*` 耐压、并联、热、BOM 和 Pareto | `run_four_topology('P9')` |
| P10 | `bb8a0e6` | `cycle_*` 工况、积分与分项结果 | `run_four_topology('P10')` |
| P11 | 本交接所在提交 | 模型回归、接受状态、门极事件、波形 CSV、八图、PPT 与报告 | 见下方完整运行顺序 |

## 从干净工作区复现

先按 [README](README.md) 检出固定参数参考副本。R2026a 启动时需能访问本机许可服务。首次 `build_model` 生成四个物理 Variant，短仿真确认每个 Variant 的电气网络可以独立求解。

```matlab
addpath('scripts');
check_environment;
build_model;
run_four_topology('all');
run_four_switching('smoke');
run_four_switching('representative');    % 保留原始初始条件短窗试次
run_four_switching('replay');            % 初始化转速、母线和 dq 参考后的复跑
run_four_switching('regen_check');       % 同一 4 krpm / -70 N m 再生点
run_four_switching('lowbus');            % 用解析最低值加约 10 V 测试 10 krpm
run_four_switching('pilot_lowbus');      % 同目标的 4 krpm / 80 N m 代表点
run_four_switching('sensitivity');       % OEW S1/S2 死区、L0、步长及 Delta 三次磁链
run_four_switching('resolution','Delta');
run_four_switching('zero_medium','OEW');
run_four_switching('reserve_nominal');   % 初始 dq 参考额外留 14% 电压余量
run_four_switching('reserve_lowbus');
run_four_switching('collect');
study_switch_events;
plot_four_topology;
```

并行时为各 MATLAB 进程使用不同拓扑参数，例如 `run_four_switching('replay',"OEW")`。各工况独立缓存，完成后由单个进程汇总。原始 MAT、运行逐点日志和粗采样波形在本地 `results/raw/four_topology/` 或其父目录。已提交 CSV 供独立重绘与复核，P11 简明日志保留版本、工况和输出。重建 PowerPoint 时，将 `MC_SLIDES_MODULES`、`MC_SLIDES_PYTHON` 和 `MC_SLIDES_SKILL_DIR` 分别指向带 `@oai/artifact-tool` 的 Node.js 包目录、配套 Python 可执行文件和 Presentations 技能目录，再从仓库执行 `node scripts/build_four_topology_presentation.mjs`。第 1 页图表从 Case 01 CSV 生成并嵌入可编辑数据。

## 接手时需要确认的输入

- RM108 高电流 dq 磁链/交叉饱和数据、零序电感和三次反电势。另需保护阈值定义、磁体温度与退磁线、机械转速上限及峰值持续时间。
- 候选器件实际料号、可取得的特性曲线或经授权的效率与热数据。并联布局、支路寄生、双脉冲、驱动延迟、冷却、开关关断过冲和报价是最少一组电控验证输入。
- DTP 各组匝数、线径、槽满率、完整磁热参数及允许的重绕工艺。电池实际充放电限值、母线电容 ESR、铜排和端子规格用于把桥端仿真映射到平台。
- 车辆质量和传动/轮胎/阻力数据、正式 CLTC/WLTC 速度轨迹、可用再生与附件策略用于替代合成车辆。

低压 4 krpm 代表点和高转速目标使用同一批独立的开关级仿真结果。未通过的行保留在 `switching_checks.csv`，后续可针对弱磁、死区及调制余量继续改进。项目仅用于仿真。

## P12 接续说明（2026-12-04，PARTIAL）

从本分支最新提交继续。P12 只完成条件解析复核和源码修正，未执行 R2026a，原 PPTX 仍为历史 P11。已提交的独立脚本复现命令：

```bash
node scripts/p12_envelope_reference.mjs
node scripts/p12_voltage_reference.mjs
````

本机 R2026a 环境应先核验原 P5–P11 基线，再运行 `run_four_topology('P6')` 生成独立的 `case02_envelope_unlimited.csv` 和 245 kW 对照，按 `docs/AGENT_FULL_TASK.md` 第9节完成可信饱和/热/保护数据审核、新目标持续包络及 P7–P10 联动计算、四拓扑边界附近的开关级验收。先备份历史结果；不要把常参数原始上界用于产品指标。参考脚本输出 p12_reference_envelope/summary、p12_voltage_reference_summary/detail；对比 SVG 已提交。完成本机复核后运行 `plot_four_topology` 与现有 PPT 生成器，实际打开检查 PPTX 再提交。历史 P11 效率/成本数据仅适用于旧 245/250 kW 目标，禁止与 P12 无输入限制性能收益混用。
