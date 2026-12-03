# 设计评审与方案说明 (P0)

## 2026-12-03 接手核验

- 远端 `MC_OpenEnd/main` 经 `git fetch --no-tags origin main` 及 `git merge --ff-only FETCH_HEAD` 核验为 `cdff966062741fb918a1beefc67e7e4f2bc26e02`。后续提交使用 `codex/r2026a-topology-comparison`。
- 参数源的 GitHub `main` 与本机只读副本均为 `e4da21c294b4165d707ba2a1a44b4823b8e70725`。目录有六个文件。基础文档与加载器在 Rs、Ld、Lq、ψf、极对数和母线上一致。饱和工作簿有 `Ld` 和 `Lq` 两表，固定小信号模型仍采用来源常数。外特性 CSV 与 XLSX 为原星/角边界资料。XLSX 分别提供包络、关键拐点和参数限制三个工作表。
- Release ZIP 按文档 SHA-256 校验通过。本地已有目录包含历史输出，独立复算从原 ZIP 解压到 `results/raw`，只采信本轮 `MATRIX_CASE_DONE` 及对应输出。
- R2026a Update 2 启动后核实四项许可，见根目录 `VALIDATION.md`。旧表为接手时发现的开发记录。

日期：2026-11-06
MATLAB：26.1.0.3251617 (R2026a) Update 2，Simscape Electrical 26.1，Simulink 26.1

## 1. 本阶段结论摘要

| 项目 | 结论 | 证据 |
|---|---|---|
| MATLAB/许可 | **可用** | `ver` 输出，见 `results/env/` |
| 参数源仓库 | **已取得** | `.refs/MC_RM108_Softswitch` @ `e4da21c` |
| v0.3 Release | **已下载并校验** | SHA-256 `0801916a…31f`，与 Release 登记一致 |
| v0.3 复算 | **进行中，首点已复现** | `data/v03_baseline/…/matrix_summary_v0_3.csv` |
| 本仓库自建模型 | **电气网络可仿真，闭环调试中** | `models/drive_STAR.slx` |

## 2. 参数源与单位约定

参数唯一来源：`guojqbq/MC_RM108_Softswitch` 的 `main/parameters/motor/`，
本地只读副本 `.refs/MC_RM108_Softswitch`，commit `e4da21c294b4165d707ba2a1a44b4823b8e70725`。
`C:\workspace\MC_RM108_Softswitch` 在本机不存在，已按任务指令改用 GitHub 源，未创建任何新目录。

逐项溯源见 `config/parameter_provenance.csv`（21 条），缺失与不确定项见
`config/assumptions.md`。关键约定：

- 电流一律为**相电流峰值**（`I_rated=500 A pk`、`I_max=735.4 A pk`）。
- `psi_f=0.161 Wb` 是相磁链峰值。
- 机械角速度 rad/s 与 rpm 的换算在模型内显式完成。
- 星接相电阻 = 绕组电阻；开绕组同一绕组两端各引一份，**不是**两倍电阻。

## 3. 三个待确认参数的处理

| 参数 | 源值 | 问题 | 本项目处理 |
|---|---|---|---|
| `L0` | `0.5*Ld = 0.221 mH` | 估算值，非实测 | 标注 ASSUMPTION；P2 对 L0 做 0.25/0.5/1.0×Ld 扫描 |
| `deadtime` | `10e-6 s` | 相对 50 µs 周期占 20%，不合常理 | 不在名义模型启用；P4 单独做死区扫描 |
| `I_trip` | `700 A` | 与 `I_max_pk=735.4 A` 关系不明 | 不设为保护动作；仅在报告中标注为未证实 |

## 4. 拓扑与建模边界

三种固定拓扑，**不做星—角动态切换**：

- **STAR**：单三相两电平桥 + 三相绕组 + 固定星点。
- **OPEN_END**：同一绕组两端各接一组三相桥，共直流母线。
- **DUAL_THREE_PHASE**：`PMSM (Six-Phase)` 块，两组三相绕组、两个星点。

### 已核实的本机库能力（R2026a）

| 库块 | 路径 | 关键事实 |
|---|---|---|
| PMSM | `ee_lib/Electromechanical/Permanent Magnet/PMSM` | `winding_type` 支持 `wye` / `delta` / `openend`；`port_option=expanded` 时开绕组给出 6 个电气端 |
| PMSM (Six-Phase) | 同上目录 | **R2026a 存在**，4 个电气端（两组）+ 机械端；有 `lam` 绕组空间角参数 |
| Converter (Three-Phase) | `ee_lib/Semiconductors & Converters/Converters/` | **不暴露 Simulink 门极端口**，无法用于 PWM 研究 |
| MOSFET (Ideal, Switching) | `ee_lib/Semiconductors & Converters/` | 门极 = `LConn1`（经 Simulink-PS），漏 = `RConn1`，源 = `RConn2` |
| Current Sensor | `ee_lib/Sensors & Transducers/` | `LConn1`/`RConn2` 为串联通路，`RConn1` 输出电流 |
| Ideal Rotational Motion Sensor | `fl_lib/Mechanical/Mechanical Sensors/` | 贯穿元件；`RConn1` 出轴，`RConn2` 出 w，`RConn3` 出角度 |

因此三相桥**由 6 个理想 MOSFET 自建**，以便实现 S0/S1/S2 调制对比。

## 5. 比较边界

必须分两组报告，不能混用：

1. **A 组（主）**：相同直流母线电压、相同总器件预算下的系统级比较。
2. **B 组（辅）**：相同单桥 DC-link 电压下的极限比较，明确多桥带来的成本。

开绕组"电压利用率翻倍"只在 B 组成立，不得直接写成"转矩翻倍"。

## 6. 度量定义

- 零序电压 `u0 = (ua+ub+uc)/3`，`ua = va1-va2`。
- 零序电流 `i0 = (ia+ib+ic)/3`，需真实闭合零序通路。
- 共模电压相对明确的机壳/PE 参考点。
- THD 两套：整数谐波 ≤5 kHz、全部非基波 ≤50 kHz，均以基波功率归一。

## 7. 风险与阻塞

| 风险 | 状态 |
|---|---|
| 下载的 v0.3 模型可执行 | 用户已授权，正在复算 |
| 自建闭环模型的代数环与端口宽度 | 已定位，处理中 |
| 六相参数无实测来源 | 按 SYNTHETIC_ASSUMPTION 建模并做敏感性分析 |
| 器件损耗参数缺失 | 只报导通/开关损耗代理，不声称准确效率 |
