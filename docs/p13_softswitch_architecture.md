# P13 代码审计、物理边界分析与最小增量开发方案

## 1. 现有仓库审计与复用清单

### 1.1 仓库与数据源状态
- **主开发仓库**：`C:\workspace\MC_OpenEnd`（分支 `codex/r2026a-topology-comparison`，基线 `d2d0f11`）。
- **只读参数源仓库**：`guojqbq/MC_RM108_Softswitch`（固定快照 `.refs/MC_RM108_Softswitch`，SHA `e4da21c294b4165d707ba2a1a44b4823b8e70725`），与本机 `C:\workspace\MC_RM108_Softswitch\parameters\motor\load_rm108_motor_parameters.m` 逐行一致。
- **MATLAB 环境**：`26.1.0.3346908 (R2026a) Update 5`，Simulink / Simscape / Simscape Electrical / Motor Control Blockset 许可均为 1。
- **历史资产保护**：固定四拓扑模型 `models/PMSM_Topology_Comparison_R2026a.slx`、历史 P0–P11 数据（`results/metrics.csv`、`results/four_topology/case01~05_*.csv`、`cycle_*.csv`、`switching_checks.csv`）及用户未提交思维导图文件均原样保留，不覆写、不删除。

### 1.2 现有模块复用策略（REUSE / EXTEND / NEW）

| 模块/文件 | 分类 | 复用与增量方式 |
|---|---|---|
| `scripts/init_params.m` | **REUSE** | 直接加载 RM108 常量参数（Rs=0.0289 Ω @20℃, Ld=0.442 mH, Lq=1.931 mH, L0=0.221 mH, ψf=0.161 Wb, p=3, Vdc=844 V, Imax=735.4 A pk, fsw=7 kHz）。 |
| `scripts/study_machine.m` | **REUSE** | 复用 Y（`Vdc/√3`）与 OEW（S0/S1/S2）公共 dq 机模型参数。 |
| `scripts/dq_operating_points.m` | **REUSE** | 复用 MTPA / FW / MTPV 解析与稳态约束优化器（1201~4801 点 Id 网格）。 |
| `scripts/study_devices.m` / `switching_energy.m` | **REUSE** | 复用可追溯 SiC 器件库（`CAB450M12XM3` 1200 V 半桥及低压器件）与双脉冲能量缩放函数。 |
| `scripts/device_loss.m` | **EXTEND** | 新增 `scripts/softswitch_loss_model.m`，显式拆分 INV1、INV2 与机械旁路导通/开关/死区/驱动损耗，严格区分物理星接、电子式等效星接、机械旁路星接、固定开绕组与优化开绕组。 |
| `scripts/study_losses.m` / `study_cycle.m` | **EXTEND** | 新增 `scripts/study_softswitch_maps.m` 与 `scripts/study_softswitch_cycle.m`，复用 P7 网格口径（100℃ 铜阻、7 kHz、2 μs 死区）及 P10 车辆参数（1950 kg, 8.5 速比, 0.32 m 胎径），补全高速循环对照。 |
| `scripts/build_switching_drive.m` / `drive_control.m` / `drive_pwm.m` | **EXTEND** | 保留原四拓扑生成脚本不动；新增独立动态软切换模型 `models/PMSM_Star_OEW_SoftSwitch_R2026a.slx`（`scripts/build_softswitch_model.m`），复用相同 RM108 `PMSM (openend)`、两座 `Converter (Three-Phase)` 详细桥、`Six-Pulse Gate Multiplexer` 与机械轴结构。 |

---

## 2. 星接—开绕组动态软切换的物理回路与零序边界审计

在单电池 844 V **共母线**开绕组驱动中，若试图用 INV2 三下桥臂常通（`000`）形成“电子式等效星接”，必须先检查零序闭合回路：

1. **硬共母线直接钳位陷阱**：
   - 若 INV1 与 INV2 直流正负母线永久硬并联，且 INV2 三下桥臂常通将绕组末端 `a2/b2/c2` 固定钳位于 `DC-`（$v_{cm2}=0$），而 INV1 正常运行三相 SVPWM（平均共模电压 $\bar{v}_{cm1} \approx 0.5 V_{dc} = 422\text{ V}$），则三相绕组将承受高达 $422\text{ V}$ 的直流零序电压 $\bar{u}_0 = \bar{v}_{cm1} - v_{cm2}$。
   - 在 $R_s = 0.0289\ \Omega$ 的低阻定子回路中，这将直接导致零序电流失控（理论稳态达数万安培），**物理上不可行**。
2. **第一阶段：实现零开关损耗电子式等效星接的合法电路拓扑**：
   - **构型 1A（共母线 + INV2 直流侧零电流隔离开关 `K_dc`，或独立/分源母线）**：在电子星接稳态下，断开 INV2 直流侧回流开关 `K_dc`（此时 INV2 内部下母排对外浮空），同时将 INV2 三下桥臂常通（`S_a2L=S_b2L=S_c2L=1`），`a2-b2-c2` 通过 INV2 三个下管导通沟道短接形成**浮空电子星点**。此时零序回路物理断路（$i_0 \equiv 0$），INV2 **开关损耗为 0 W**，仅保留三下管导通损耗 $P_{\text{cond,INV2}} = 3 R_{\text{ds,on},2} I_{\text{ph,rms}}^2$。
   - **双向无扰切换时序**：
     - **电子星接 → 开绕组**：① 保持 INV1 闭环 FOC 连续运行，将 INV2 切至与 INV1 共模对齐的零矢量跟随（使 `K_dc` 两端压差趋近 0），在零电流/零压差下闭合 `K_dc` 接入共母线并投运 S1/S2 零序抑制；② 电压分配系数 $\alpha$ 在 `T_ramp`（如 6 ms）内从 $1.0$ 平滑斜坡至目标 $\alpha^*$（如 $0.5$），保持总定子参考电压 $u_1 - u_2 = u_{\text{ref}}$ 恒定，实现转矩与相电流无扰过渡。
     - **开绕组 → 电子星接**：① 确认电压裕量满足星接线性区（含滞环），$\alpha$ 从 $\alpha^*$ 平滑斜坡至 $1.0$，此时 INV2 差模输出电压与直流侧平均功率均归零（$I_{dc2} \approx 0$）；② 在零直流电流下断开 `K_dc` 切断零序回路；③ 将 INV2 三下桥臂常通（`000`），INV2 停止开关。
3. **第二阶段：机械旁路及零电流/零电压软切换（ZCS / ZVS）**：
   - 在 `a2-b2-c2` 末端增设低接触电阻机械旁路开关 `K_bypass`（基准 $R_{\text{bypass}} = 0.5\text{ m}\Omega$，灵敏度 $0.2\text{--}2.0\text{ m}\Omega$）短接中性点，稳态下 INV2 全部 6 路门极关断（高阻态），彻底消除 INV2 开关损耗与导通损耗，效率逼近物理星接。
   - **电子辅助换流无弧软切换机制**：
     - **机械星接 → 开绕组**：① `PRE_CLAMP`：先开通 INV2 三下桥臂（`K_dc` 仍断开），将 `K_bypass` 触头电压钳位在 $V_{\text{contact}} = I_{\text{ph}} R_{\text{ds,on},2} < 2\text{ V}$（远低于金属触头 12–15 V 最小起弧电压）；② `ZCS_OPEN_BYPASS`：逐相在各相自然电流过零窗口（$|i_x| < I_{\text{zcs}}$）断开对应机械旁路触头（同时满足零电流 ZCS + 零电压钳位 ZVS，且不中断电流、无转矩跌落！另设三相同步 ZVS 断开作对照）；③ `DC_SYNC → RAMP_TO_OEW`：闭合 `K_dc` 并平滑斜坡 $\alpha: 1 \to \alpha^*$ 进入开绕组运行。
     - **开绕组 → 机械星接**：① 先平滑过渡至浮空电子星接（`K_dc` 断开，INV2 下管钳位）；② 在零压差（$< 2\text{ V}$）下闭合 `K_bypass`；③ 关断 INV2 门极，电流无冲击转入 `K_bypass`。

---

## 3. 五类运行模式损耗模型区分口径

| 模式代号 | 物理构型 | INV1 开关/导通 | INV2 开关损耗 | INV2 导通损耗 | 旁路损耗 | 线电压能力（共母线） |
|---|---|---|---|---|---|---|
| `PhysicalStar` | 固定物理星接 | 3 桥臂 7 kHz + 导通 | 0 | 0 | 0 | $0.95 V_{dc}/\sqrt{3}$ |
| `MechBypassStar` | 机械旁路星接（阶段二） | 3 桥臂 7 kHz + 导通 | 0 | 0（门极关断） | $3 R_{\text{bp}} I_{\text{rms}}^2 + P_{\text{coil}}$ | $0.95 V_{dc}/\sqrt{3}$ |
| `ElectronicStar` | INV2 钳位电子星接（阶段一） | 3 桥臂 7 kHz + 导通 | **0** | **$3 R_{\text{ds},2} I_{\text{rms}}^2$（不可忽略）** | 0 | $0.95 V_{dc}/\sqrt{3}$ |
| `FixedOEW_S1` | 固定开绕组 S1（$\alpha=0.5$） | 3 桥臂配对换相（总 3 桥臂/载波）+ 导通 | 参与配对换相 | $3 R_{\text{ds},2} I_{\text{rms}}^2$ | 0 | $0.95 V_{dc}$ |
| `OptimizedOEW` | 变 $\alpha^*$ 优化开绕组 | 依据工况选优：星接区内 $\alpha^*=1$ 钳位 INV2；高速/大压区平滑过渡至最优 $\alpha^*$（含 S1/异构器件灵敏度） | 仅在需要时投入 | 按实际导通路径计 | 阶段一 0 / 阶段二按模式 | $0.95 V_{dc}$ |

---

## 4. 最小增量目录与文件规划（P13–P20）

- **新增模型**：`models/PMSM_Star_OEW_SoftSwitch_R2026a.slx`（含 `PHASE1_ELECTRONIC` 与 `PHASE2_MECH_BYPASS` 双 Variant）。
- **新增脚本**：
  - `scripts/p12_matlab_verify.m`（P12 R2026a 闭环核查）
  - `scripts/softswitch_loss_model.m`（五模式精细损耗模型）
  - `scripts/study_softswitch_maps.m`（效率 Map、最优 $\alpha^*$、最优切换边界与滞环）
  - `scripts/study_softswitch_cycle.m`（P10 公共循环 + 高速动态循环能耗评估）
  - `scripts/softswitch_decision.m`、`scripts/softswitch_fsm.m`、`scripts/softswitch_control.m`、`scripts/softswitch_pwm.m`（统一控制器与状态机）
  - `scripts/build_softswitch_model.m`、`scripts/run_softswitch_sim.m`（模型生成与阶段一/阶段二批量仿真及验收）
  - `scripts/plot_softswitch_results.m`（全套工程高清 PNG/SVG 图表）
- **新增数据与报告**：
  - `results/softswitch/`（全套 CSV、验收汇总表、高清图表）
  - `results/raw/softswitch/`（本地原始仿真 `.mat` 与执行日志，不污染 Git）
  - `docs/p13_softswitch_architecture.md`、`docs/softswitch_technical_report.md`、`docs/Star_OEW_SoftSwitch_P13_P20.pptx`、`CHANGELOG.md`
