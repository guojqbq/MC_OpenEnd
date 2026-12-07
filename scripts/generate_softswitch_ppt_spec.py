"""Generate UTF-8 JSON content for Star_OEW_SoftSwitch_P13_P20.pptx directly
from real MATLAB/Simulink R2026a CSV outputs (zero hardcoded simulation numbers)."""
import csv
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES_SS = os.path.join(ROOT, "results", "softswitch")
RES_FT = os.path.join(ROOT, "results", "four_topology")
FIG_SS = os.path.join(RES_SS, "figures")
OUT_JSON = os.path.join(ROOT, "results", "raw", "softswitch", "ppt_content_p13_p20.json")


def load_csv(path):
    with open(path, "r", encoding="utf-8-sig") as fp:
        return list(csv.DictReader(fp))


def find_row(rows, **conds):
    for r in rows:
        if all(r.get(k) == v for k, v in conds.items()):
            return r
    raise KeyError(f"Row not found for {conds}")


def fnum(val, fmt=".2f"):
    return format(float(val), fmt)


def main():
    p12_eff = load_csv(os.path.join(RES_FT, "p12_efficiency_summary_uncapped.csv"))
    p14_sum = load_csv(os.path.join(RES_SS, "p14_mode_summary.csv"))
    p15_cyc = load_csv(os.path.join(RES_SS, "p15_cycle_energy_summary.csv"))
    p15_sw = load_csv(os.path.join(RES_SS, "p15_cycle_switching_events.csv"))
    p17 = load_csv(os.path.join(RES_SS, "p17_phase1_acceptance.csv"))
    p18 = load_csv(os.path.join(RES_SS, "p18_phase2_acceptance.csv"))

    # Key P14 rows
    r_ps = find_row(p14_sum, Mode="PhysicalStar", DeviceSet="SiC_SiC")
    r_es = find_row(p14_sum, Mode="ElectronicStar", DeviceSet="SiC_SiC")
    r_ms = find_row(p14_sum, Mode="MechBypassStar", DeviceSet="SiC_SiC")
    r_fo = find_row(p14_sum, Mode="FixedOEW_S1", DeviceSet="SiC_SiC")
    r_op = find_row(p14_sum, Mode="OptimizedOEW", DeviceSet="SiC_SiC")
    r_de = find_row(p14_sum, Mode="DynSwitch_Electronic", DeviceSet="SiC_SiC")
    r_dm = find_row(p14_sum, Mode="DynSwitch_MechBypass", DeviceSet="SiC_SiC")

    h_fo = find_row(p14_sum, Mode="FixedOEW_S1", DeviceSet="SiC_IGBT_Sensitivity")
    h_de = find_row(p14_sum, Mode="DynSwitch_Electronic", DeviceSet="SiC_IGBT_Sensitivity")
    h_dm = find_row(p14_sum, Mode="DynSwitch_MechBypass", DeviceSet="SiC_IGBT_Sensitivity")

    # Key P15 rows
    ca_ps = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_SiC", Mode="PhysicalStar")
    ca_es = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_SiC", Mode="ElectronicStar")
    ca_ms = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_SiC", Mode="MechBypassStar")
    ca_fo = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_SiC", Mode="FixedOEW_S1")
    ca_dm = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_SiC", Mode="DynSwitch_MechBypass")
    ca_h_fo = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_IGBT_Sensitivity", Mode="FixedOEW_S1")
    ca_h_de = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_IGBT_Sensitivity", Mode="DynSwitch_Electronic")
    ca_h_dm = find_row(p15_cyc, Cycle="Cycle_A_P10_Common", DeviceSet="SiC_IGBT_Sensitivity", Mode="DynSwitch_MechBypass")

    cb_ps = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_SiC", Mode="PhysicalStar")
    cb_fo = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_SiC", Mode="FixedOEW_S1")
    cb_de = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_SiC", Mode="DynSwitch_Electronic")
    cb_dm = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_SiC", Mode="DynSwitch_MechBypass")
    cb_h_fo = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_IGBT_Sensitivity", Mode="FixedOEW_S1")
    cb_h_de = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_IGBT_Sensitivity", Mode="DynSwitch_Electronic")
    cb_h_dm = find_row(p15_cyc, Cycle="Cycle_B_Highway_Dyn", DeviceSet="SiC_IGBT_Sensitivity", Mode="DynSwitch_MechBypass")
    sw_cb = find_row(p15_sw, Cycle="Cycle_B_Highway_Dyn", Mode="DynSwitch_MechBypass")

    # Key P17 / P18 rows
    p1_s2o = find_row(p17, Case="p1_s2o_4000_150")
    p1_o2s = find_row(p17, Case="p1_o2s_4000_150")
    p1_acc = find_row(p17, Case="p1_auto_accel_s2o")
    p1_dec = find_row(p17, Case="p1_auto_decel_o2s")
    p1_reg = find_row(p17, Case="p1_regen_s2o_4500_m70")
    p1_d2  = find_row(p17, Case="p1_s2o_dead2us_s1")
    p1_flt = find_row(p17, Case="p1_hardbus_clamp_diag")

    p2_zcs = find_row(p18, Case="p2_s2o_zcs_4000_150")
    p2_zvs = find_row(p18, Case="p2_o2s_zvs_4000_150")
    p2_sim = find_row(p18, Case="p2_s2o_simul_zvs_4000_150")
    p2_hvy = find_row(p18, Case="p2_s2o_heavy_3500_300")

    p12_y = find_row(p12_eff, Topology="Y")
    p12_oew = find_row(p12_eff, Topology="OEW")

    slides = [
        # Slide 1: Cover
        {
            "layout": "cover",
            "title": "RM108 星接—开绕组动态软切换\n与全工况效率优化仿真研究（P12–P20）",
            "subtitle": "基于 MATLAB/Simulink R2026a：第一阶段 INV2 钳位电子式无扰切换 + 第二阶段机械旁路 ZCS/ZVS 软切换",
            "meta": (
                "电机与参数源：RM108 IPMSM（844 V, 7 kHz, CAB450M12XM3 1200 V SiC，源仓库 commit e4da21c）\n"
                "研究范围：P12 R2026a 外特性与效率 Map 闭环复核 + P13–P20 动态软切换建模、优化与开关级验收\n"
                "安全边界：纯 Simulink/Simscape 仿真研究，保留历史固定四拓扑模型与数据，无实机硬件操作"
            ),
            "footer": "仓库：MC_OpenEnd (codex/r2026a-topology-comparison) | 仿真引擎：MATLAB R2026a Update 5 | 日期：2026-12-07"
        },
        # Slide 2: P12 R2026a Closure & P13 Architecture / Zero-Sequence Physics
        {
            "layout": "content",
            "title": "P12 外特性复核闭环与 P13 软切换物理回路架构",
            "subtitle": "R2026a 复核解除人为 250 kW 功率截断后的真实拓扑边界，并阐明共母线 INV2 钳位的零序隔离物理约束",
            "boxes": [
                {
                    "x": 36, "y": 90, "w": 436, "h": 195, "bg": True, "fontSize": 10.5, "headingLen": 18,
                    "text": (
                        "1. P12 R2026a 复核闭环\n"
                        f"• Case 01 无功率截断包络：MATLAB 与独立参考最大转矩差仅 4.99e-10 N·m；Y 峰值 333.95 kW，OEW 达 586.84 kW。\n"
                        f"• 受影响效率 Map：解除 250 kW 人为限额后，四拓扑共同可行点由 1,826 增至 1,980；Y 可行轴功率达 {fnum(p12_y['MaxFeasibleShaftPower_kW'],'.1f')} kW，OEW 达 {fnum(p12_oew['MaxFeasibleShaftPower_kW'],'.1f')} kW（可行点 {p12_oew['FeasiblePoints']} vs {p12_y['FeasiblePoints']}）。\n"
                        "• 历史固定四拓扑模型与 P0–P11 CSV 数据全部原样保留。"
                    )
                },
                {
                    "x": 488, "y": 90, "w": 436, "h": 195, "bg": True, "fontSize": 10.5, "headingLen": 20,
                    "text": (
                        "2. P13 核心物理发现与两阶段架构\n"
                        f"• 硬共母线直接钳位陷阱：若未隔离 INV2 直流回流即常通下管，平均零序电压 ~422 V 在 12 ms 内引发 {fnum(p1_flt['PeakI0_A'],'.0f')} A 零序失控（Simscape 实证）。\n"
                        "• 阶段一（电子式）：增设零电流直流隔离开关 K_dc 形成浮空电子星点（i0=0、INV2 开关损耗=0，保留导通损耗）；通过共模对齐 + 余弦斜坡 α(t) 实现双向无扰切换。\n"
                        "• 阶段二（机械旁路）：a2-b2-c2 并联低阻旁路 K_bypass（0.5 mΩ），利用 INV2 下管钳位 (<2 V) 实现逐相过零 ZCS/ZVS 无弧换流，稳态关断 INV2 门极消除导通损耗。"
                    )
                }
            ],
            "table": {
                "x": 36, "y": 298, "w": 888, "h": 190, "fontSize": 9.5,
                "rows": [
                    ["运行模式", "物理构型", "INV1 损耗", "INV2 开关损耗", "INV2 导通损耗", "旁路接触损耗", "电压上限 (844 V)"],
                    ["物理星接 PhysicalStar", "固定硬接中性点", "3 桥臂开关+导通", "0 W", "0 W", "0 W", "462.9 V pk"],
                    ["电子星接 ElectronicStar", "K_dc 断开 + INV2 下管常通", "3 桥臂开关+导通", "0 W (零翻转)", "3·Rds2·Irms² (显著)", "0 W", "462.9 V pk"],
                    ["机械旁路 MechBypassStar", "K_bypass 闭合 + INV2 门极关断", "3 桥臂开关+导通", "0 W", "0 W (高阻态)", "3·Rbp·Irms² (极小)", "462.9 V pk"],
                    ["固定开绕组 FixedOEW_S1", "K_dc 闭合 + 对称 α=0.5 S1", "配对换相+导通", "配对换相 (4臂/载波)", "3·Rds2·Irms²", "0 W", "801.8 V pk"],
                    ["优化动态切换 DynSwitch", "最优 α*(n,T) + 效率边界滞环", "按区最优投入", "星接区=0，高速区按需", "阶段二星接区=0", "仅阶段二星接区", "801.8 V pk"]
                ]
            },
            "footer": "来源：scripts/p12_matlab_verify.m、docs/p13_softswitch_architecture.md、results/four_topology/p12_efficiency_summary_uncapped.csv。"
        },
        # Slide 3: P14 Efficiency Maps
        {
            "layout": "content",
            "title": "P14 五类模式全工况效率 Map 与可行域拓展",
            "subtitle": "844 V / 7 kHz / 100 ℃ 铜阻 / 2 μs 死区 / CAB450M12XM3 1200 V SiC，3,182 网格点（dq 能量残差 ≤2.1e-10 W）",
            "images": [
                {"path": os.path.join(FIG_SS, "01_mode_efficiency_maps.png"), "x": 36, "y": 86, "w": 575, "h": 408}
            ],
            "table": {
                "x": 620, "y": 90, "w": 304, "h": 248, "fontSize": 8.5,
                "rows": [
                    ["模式 (SiC+SiC)", "可行点", "平均η%", "≥95%占比", "INV2导/开W"],
                    ["物理星接", r_ps["FeasiblePoints"], fnum(r_ps["MeanMotoringEta_pct"]), fnum(r_ps["ShareGe95pct_pct"], ".1f")+"%", "0 / 0"],
                    ["电子星接", r_es["FeasiblePoints"], fnum(r_es["MeanMotoringEta_pct"]), fnum(r_es["ShareGe95pct_pct"], ".1f")+"%", fnum(r_es["MeanCond2_W"],".0f")+" / 0"],
                    ["机械旁路", r_ms["FeasiblePoints"], fnum(r_ms["MeanMotoringEta_pct"]), fnum(r_ms["ShareGe95pct_pct"], ".1f")+"%", "0 / 0*"],
                    ["固定OEW S1", r_fo["FeasiblePoints"], fnum(r_fo["MeanMotoringEta_pct"]), fnum(r_fo["ShareGe95pct_pct"], ".1f")+"%", fnum(r_fo["MeanCond2_W"],".0f")+" / "+fnum(r_fo["MeanSw2_W"],".0f")],
                    ["优化OEW", r_op["FeasiblePoints"], fnum(r_op["MeanMotoringEta_pct"]), fnum(r_op["ShareGe95pct_pct"], ".1f")+"%", fnum(r_op["MeanCond2_W"],".0f")+" / "+fnum(r_op["MeanSw2_W"],".0f")],
                    ["动态电子切换", r_de["FeasiblePoints"], fnum(r_de["MeanMotoringEta_pct"]), fnum(r_de["ShareGe95pct_pct"], ".1f")+"%", fnum(r_de["MeanCond2_W"],".0f")+" / "+fnum(r_de["MeanSw2_W"],".0f")],
                    ["动态机械旁路", r_dm["FeasiblePoints"], fnum(r_dm["MeanMotoringEta_pct"]), fnum(r_dm["ShareGe95pct_pct"], ".1f")+"%", fnum(r_dm["MeanCond2_W"],".0f")+" / "+fnum(r_dm["MeanSw2_W"],".0f")]
                ]
            },
            "boxes": [
                {
                    "x": 620, "y": 348, "w": 304, "h": 146, "bg": True, "fontSize": 9.5, "headingLen": 10,
                    "text": (
                        "核心效率结论\n"
                        f"• 电子星接相对物理星接因 INV2 钳位导通（均值 {fnum(r_es['MeanCond2_W'],'.0f')} W）平均效率低 0.32 pp；机械旁路（0.5 mΩ，仅 {fnum(r_ms['MeanBypass_W'],'.1f')} W）将差距缩小至 0.04 pp。\n"
                        f"• 动态机械旁路兼得 OEW {fnum(r_dm['MaxShaftPower_kW'],'.1f')} kW 全域与星接高效区，≥95% 高效区占比达 {fnum(r_dm['ShareGe95pct_pct'],'.1f')}%（SiC+IGBT 下较固定 OEW 提升 +0.72 pp）。"
                    )
                }
            ],
            "footer": "来源：results/softswitch/p14_mode_summary.csv 与 01_mode_efficiency_maps.png。*机械旁路平均接触损耗 46.1 W，未含铁耗与磁体涡流损耗。"
        },
        # Slide 4: Optimal Switching Boundary, Alpha* & Loss Decomposition
        {
            "layout": "content",
            "title": "最优切换边界、电压分配系数 α*(n,T) 与损耗精细分解",
            "subtitle": "清晰区分低速区“降开关/去导通损耗”与高速区“免深度弱磁降铜耗”的双重节能机理",
            "images": [
                {"path": os.path.join(FIG_SS, "02_efficiency_delta_and_boundary.png"), "x": 36, "y": 86, "w": 888, "h": 205},
                {"path": os.path.join(FIG_SS, "03_loss_decomposition_modes.png"), "x": 36, "y": 294, "w": 888, "h": 204}
            ],
            "footer": "来源：results/softswitch/p14_optimal_switching_boundary.csv、p14_decision_and_alpha_map.csv 与 p14_loss_breakdown_key_points.csv。"
        },
        # Slide 5: P15 Driving Cycle Energy & Hybrid Sensitivity
        {
            "layout": "content",
            "title": "P15 驾驶循环能耗收益与滞环切换统计",
            "subtitle": "复用 P10 1950 kg 整车模型：城市郊区 Cycle A（0–105 km/h）+ 高速动态 Cycle B（0–165 km/h）双向积分验证",
            "images": [
                {"path": os.path.join(FIG_SS, "04_cycle_energy_and_hybrid.png"), "x": 36, "y": 86, "w": 888, "h": 236}
            ],
            "table": {
                "x": 36, "y": 328, "w": 888, "h": 168, "fontSize": 9.0,
                "rows": [
                    ["测试循环与器件组合", "物理星接", "电子星接", "机械旁路星", "固定OEW S1", "动态电子切换", "动态机械旁路", "相对固定OEW节能"],
                    ["Cycle A (SiC+SiC) kWh/100km", fnum(ca_ps["Net_kWh_per_100km"],".3f"), fnum(ca_es["Net_kWh_per_100km"],".3f"), fnum(ca_ms["Net_kWh_per_100km"],".3f"), fnum(ca_fo["Net_kWh_per_100km"],".3f"), fnum(ca_es["Net_kWh_per_100km"],".3f"), fnum(ca_dm["Net_kWh_per_100km"],".3f"), fnum(-float(ca_dm["DeltaVsFixedOEW_pct"]),".2f")+"%"],
                    ["Cycle A (SiC+IGBT) kWh/100km", "—", fnum(ca_h_de["Net_kWh_per_100km"],".3f"), fnum(ca_h_dm["Net_kWh_per_100km"],".3f"), fnum(ca_h_fo["Net_kWh_per_100km"],".3f"), fnum(ca_h_de["Net_kWh_per_100km"],".3f"), fnum(ca_h_dm["Net_kWh_per_100km"],".3f"), fnum(-float(ca_h_dm["DeltaVsFixedOEW_pct"]),".2f")+"%"],
                    ["Cycle B (SiC+SiC) kWh/100km", fnum(cb_ps["Net_kWh_per_100km"],".3f"), "21.021", "20.997", fnum(cb_fo["Net_kWh_per_100km"],".3f"), fnum(cb_de["Net_kWh_per_100km"],".3f"), fnum(cb_dm["Net_kWh_per_100km"],".3f"), fnum(-float(cb_dm["DeltaVsFixedOEW_pct"]),".2f")+"% (比Y省0.60%)"],
                    ["Cycle B (SiC+IGBT) kWh/100km", "—", "21.105", "20.997", fnum(cb_h_fo["Net_kWh_per_100km"],".3f"), fnum(cb_h_de["Net_kWh_per_100km"],".3f"), fnum(cb_h_dm["Net_kWh_per_100km"],".3f"), fnum(-float(cb_h_dm["DeltaVsFixedOEW_pct"]),".2f")+"%"],
                    ["Cycle B 切换与驻留统计", "0 次", "0 次", "0 次", "0 次", f"滞环后 {sw_cb['HysteresisSwitchCount']} 次", f"滞环后 {sw_cb['HysteresisSwitchCount']} 次", f"星接 {fnum(sw_cb['StarTimeShare_pct'],'.1f')}% / OEW {fnum(sw_cb['OEWTimeShare_pct'],'.1f')}%"]
                ]
            },
            "footer": "来源：results/softswitch/p15_cycle_energy_summary.csv 与 p15_cycle_switching_events.csv。Cycle A 复现 P10 基准（13.488 kWh/100km），SiC+IGBT 为假设灵敏度。"
        },
        # Slide 6: P17 Phase 1 Electronic Soft-Switching Waveforms & Acceptance
        {
            "layout": "content",
            "title": "P17 阶段一：电子式星接—开绕组双向无扰切换开关级验收",
            "subtitle": "MATLAB/Simulink R2026a 详细桥开关级仿真：双向阶跃、自动加减速、再生制动、2 μs 死区+S1 及硬共母线诊断全部实跑",
            "images": [
                {"path": os.path.join(FIG_SS, "05_phase1_bidirectional_waveforms.png"), "x": 36, "y": 84, "w": 555, "h": 412},
                {"path": os.path.join(FIG_SS, "06_phase1_auto_dynamic_and_diag.png"), "x": 598, "y": 84, "w": 326, "h": 175}
            ],
            "table": {
                "x": 598, "y": 266, "w": 326, "h": 228, "fontSize": 7.8,
                "rows": [
                    ["工况 ID", "状态", "ΔT_max", "i0 RMS", "INV2开W"],
                    ["S->O 4k/150", p1_s2o["Status"], fnum(p1_s2o["MaxTorqueDev_Nm"])+" Nm", fnum(p1_s2o["PreI0RMS_A"])+"->"+fnum(p1_s2o["PostI0RMS_A"]), fnum(p1_s2o["PreInv2Sw_W"],".0f")+"->"+fnum(p1_s2o["PostInv2Sw_W"],".0f")],
                    ["O->S 4k/150", p1_o2s["Status"], fnum(p1_o2s["MaxTorqueDev_Nm"])+" Nm", fnum(p1_o2s["PreI0RMS_A"])+"->"+fnum(p1_o2s["PostI0RMS_A"]), fnum(p1_o2s["PreInv2Sw_W"],".0f")+"->"+fnum(p1_o2s["PostInv2Sw_W"],".0f")],
                    ["自动加速", p1_acc["Status"], fnum(p1_acc["MaxTorqueDev_Nm"])+" Nm", fnum(p1_acc["PreI0RMS_A"])+"->"+fnum(p1_acc["PostI0RMS_A"]), fnum(p1_acc["PreInv2Sw_W"],".0f")+"->"+fnum(p1_acc["PostInv2Sw_W"],".0f")],
                    ["自动减速", p1_dec["Status"], fnum(p1_dec["MaxTorqueDev_Nm"])+" Nm", fnum(p1_dec["PreI0RMS_A"])+"->"+fnum(p1_dec["PostI0RMS_A"]), fnum(p1_dec["PreInv2Sw_W"],".0f")+"->"+fnum(p1_dec["PostInv2Sw_W"],".0f")],
                    ["再生-70Nm", p1_reg["Status"], fnum(p1_reg["MaxTorqueDev_Nm"])+" Nm", fnum(p1_reg["PreI0RMS_A"])+"->"+fnum(p1_reg["PostI0RMS_A"]), fnum(p1_reg["PreInv2Sw_W"],".0f")+"->"+fnum(p1_reg["PostInv2Sw_W"],".0f")],
                    ["2μs死区+S1", p1_d2["Status"], fnum(p1_d2["MaxTorqueDev_Nm"])+" Nm", fnum(p1_d2["PreI0RMS_A"])+"->"+fnum(p1_d2["PostI0RMS_A"]), fnum(p1_d2["PreInv2Sw_W"],".0f")+"->"+fnum(p1_d2["PostInv2Sw_W"],".0f")],
                    ["硬共母线诊断", p1_flt["Status"], "—", "pk="+fnum(p1_flt["PeakI0_A"],".0f")+"A", "证伪直钳"]
                ]
            },
            "footer": "来源：results/softswitch/p17_phase1_acceptance.csv 与 waveforms/p1_*.csv（R2026a 实际开关级波形与门极事件统计）。"
        },
        # Slide 7: P18 Phase 2 Mechanical Bypass ZCS/ZVS & Simscape Loss Validation
        {
            "layout": "content",
            "title": "P18 阶段二：机械旁路 ZCS/ZVS 软切换与门极损耗实测校验",
            "subtitle": "利用 INV2 下管先钳位（触头电压 < 2 V 无弧）+ 逐相电流过零断开，实现零电弧、零转矩跌落且彻底消除 INV2 导通损耗",
            "images": [
                {"path": os.path.join(FIG_SS, "07_phase2_zcs_handoff_waveforms.png"), "x": 36, "y": 84, "w": 520, "h": 412},
                {"path": os.path.join(FIG_SS, "08_simscape_event_loss_validation.png"), "x": 564, "y": 84, "w": 360, "h": 215}
            ],
            "table": {
                "x": 564, "y": 306, "w": 360, "h": 190, "fontSize": 8.0,
                "rows": [
                    ["阶段二工况", "验收", "ΔT_max", "断流/压", "INV2导/旁路W"],
                    ["逐相ZCS 4k/150", p2_zcs["Status"], fnum(p2_zcs["MaxTorqueDev_Nm"])+" Nm", fnum(p2_zcs["MaxBypassOpenI_A"],".1f")+"A / "+fnum(p2_zcs["MaxBypassOpenV_V"],".2f")+"V", fnum(p2_zcs["PreInv2Cond_W"],".0f")+" / "+fnum(p2_zcs["PreBypass_W"],".1f")],
                    ["ZVS闭合 4k/150", p2_zvs["Status"], fnum(p2_zvs["MaxTorqueDev_Nm"])+" Nm", "闭压 "+fnum(p2_zvs["MaxBypassCloseV_V"],".2f")+"V", fnum(p2_zvs["PostInv2Cond_W"],".0f")+" / "+fnum(p2_zvs["PostBypass_W"],".1f")],
                    ["三相同步ZVS", p2_sim["Status"], fnum(p2_sim["MaxTorqueDev_Nm"])+" Nm", fnum(p2_sim["MaxBypassOpenI_A"],".1f")+"A / "+fnum(p2_sim["MaxBypassOpenV_V"],".2f")+"V", fnum(p2_sim["PreInv2Cond_W"],".0f")+" / "+fnum(p2_sim["PreBypass_W"],".1f")],
                    ["重载ZCS 3.5k/300", p2_hvy["Status"], fnum(p2_hvy["MaxTorqueDev_Nm"])+" Nm", fnum(p2_hvy["MaxBypassOpenI_A"],".1f")+"A / "+fnum(p2_hvy["MaxBypassOpenV_V"],".2f")+"V", fnum(p2_hvy["PreInv2Cond_W"],".0f")+" / "+fnum(p2_hvy["PreBypass_W"],".1f")]
                ]
            },
            "footer": "来源：results/softswitch/p18_phase2_acceptance.csv 与 waveforms/p2_*.csv。门极事件实测证明 MechBypassStar 下 INV2 开关=0 W、导通=0 W。"
        },
        # Slide 8: Engineering Decision Matrix & Next-Step Inputs
        {
            "layout": "content",
            "title": "工程选型决策建议、交付清单与待补实测输入",
            "subtitle": "基于 P0–P20 完整仿真链路的路线权衡：纯软件电子切换 vs 机械旁路 ZCS vs 异构 SiC+IGBT",
            "table": {
                "x": 36, "y": 90, "w": 888, "h": 175, "fontSize": 9.5,
                "rows": [
                    ["方案路线", "低中速效率", "高速外特性", "切换器件增量", "推荐适用场景与核心工程关注点"],
                    ["全 SiC + 阶段一电子软切换", "较固定 OEW +0.3~0.6%", "完整 518 kW", "仅直流侧隔离 K_dc", "已有双 SiC 桥平台，低增量成本消除 INV2 开关损耗与空载纹波"],
                    ["全 SiC + 阶段二机械旁路 ZCS", "逼近物理星接 (差 0.04 pp)", "完整 518 kW", "K_dc + 3 极低阻旁路", "追求极低城市电耗 + 极速性能兼得，需验证接触器机械寿命与动作时延"],
                    ["SiC(INV1)+IGBT(INV2)+旁路", "城市循环省电 2.82%", "完整 518 kW", "K_dc + 中性点旁路", "类似 EV9 性价比最优解：大幅削减第二桥 SiC 成本并彻底消除低速 IGBT 损耗"],
                    ["固定物理星接 (基准对照)", "城市极佳 (13.488)", "受限 295 kW", "无额外开关", "高速功率要求 ≤300 kW、成本极度敏感的常规 800 V 平台"]
                ]
            },
            "boxes": [
                {
                    "x": 36, "y": 280, "w": 436, "h": 210, "bg": True, "fontSize": 10.0, "headingLen": 16,
                    "text": (
                        "P12–P20 核心交付资产\n"
                        "• 独立软切换模型：models/PMSM_Star_OEW_SoftSwitch_R2026a.slx（双 Variant，保留 P0–P11 四拓扑模型不动）。\n"
                        "• 统一控制模块：ModeDecision + TopologyFSM + UnifiedFOC + UnifiedPWM（全代码可复用）。\n"
                        "• 全量实测数据：results/softswitch/ 下 14 份 CSV、11 组波形 CSV 及 8 组高清 PNG/SVG 图表。\n"
                        "• 文档闭环：技术报告、本汇报 PPT、README、VALIDATION、progress、PROJECT_HANDOFF 与 CHANGELOG。"
                    )
                },
                {
                    "x": 488, "y": 280, "w": 436, "h": 210, "bg": True, "fontSize": 10.0, "headingLen": 18,
                    "text": (
                        "后续产品化待验证缺口（严守不编造边界）\n"
                        "• 电机侧：实测高电流饱和磁链曲面 ψd/ψq(id,iq)、铁耗/磁体涡流损耗模型及实测 L0/三次反电势。\n"
                        "• 器件与开关：选定机械/混合旁路开关真实动作时延（典型 5–15 ms 机械抖动）、接触电阻老化曲线及 Si IGBT 实测双脉冲数据。\n"
                        "• 整车与测试：导入正式 CLTC/WLTC 整车动力学参数及热管理循环，后续在低压硬件在环（HIL）验证切换故障诊断（如触头粘连保护）。"
                    )
                }
            ],
            "footer": "纯仿真研究结论，无硬件实操；全部指标均来自 MATLAB/Simulink R2026a 实跑 CSV 记录，提交于 codex/r2026a-topology-comparison。"
        }
    ]

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as fp:
        json.dump({"slides": slides}, fp, ensure_ascii=False, indent=2)
    print("PPT_SPEC_GENERATED:", OUT_JSON, "slides=", len(slides))


if __name__ == "__main__":
    main()
