function plot_softswitch_results()
%PLOT_SOFTSWITCH_RESULTS Generate 8 publication-grade PNG + SVG engineering
%figures for P14-P19 Star <-> Open-End dynamic soft-switching study.
root = fileparts(fileparts(mfilename('fullpath')));
resDir = fullfile(root, 'results', 'softswitch');
waveDir = fullfile(resDir, 'waveforms');
figDir = fullfile(resDir, 'figures');
if ~isfolder(figDir), mkdir(figDir); end

% Unified color palette (consistent with P5-P12: blue/gold/teal/purple + coral)
cBlue   = [0.11 0.37 0.66]; % PhysicalStar / INV1
cGold   = [0.80 0.50 0.08]; % ElectronicStar / Bypass
cTeal   = [0.02 0.52 0.46]; % DynSwitch_MechBypass / OEW
cPurple = [0.45 0.36 0.64]; % FixedOEW_S1
cCoral  = [0.82 0.25 0.22]; % Fault / Alert / INV2 Sw
cGray   = [0.42 0.47 0.52];

%% Load P14 / P15 / P17 / P18 CSV data
maps = readtable(fullfile(resDir, 'p14_mode_efficiency_maps.csv'), 'TextType', 'string');
dec  = readtable(fullfile(resDir, 'p14_decision_and_alpha_map.csv'), 'TextType', 'string');
bnd  = readtable(fullfile(resDir, 'p14_optimal_switching_boundary.csv'), 'TextType', 'string');
kp   = readtable(fullfile(resDir, 'p14_loss_breakdown_key_points.csv'), 'TextType', 'string');
cyc  = readtable(fullfile(resDir, 'p15_cycle_energy_summary.csv'), 'TextType', 'string');
trc  = readtable(fullfile(resDir, 'p15_cycle_traces.csv'), 'TextType', 'string');
p1   = readtable(fullfile(resDir, 'p17_phase1_acceptance.csv'), 'TextType', 'string');
p2   = readtable(fullfile(resDir, 'p18_phase2_acceptance.csv'), 'TextType', 'string');

nGrid = unique(dec.Speed_rpm);
tGrid = unique(dec.Torque_Nm);
motMask = tGrid >= 0;
tMot = tGrid(motMask);

%% Figure 1: Four-Mode Efficiency Maps (Motoring Quadrant, 0-18 krpm)
F = new_fig([50 50 1180 760]);
lay = tiledlayout(F, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
panelSpec = { ...
    'Eta_PhysStar_pct',   '(a) Physical Star (Y, 6 switches, 295.3 kW max)'; ...
    'Eta_ElecStar_pct',   '(b) Electronic Star (INV2 Clamped, Psw2=0, Pcond2>0)'; ...
    'Eta_FixedOEW_S1_pct','(c) Fixed Open-End S1 (alpha=0.5, 518.4 kW max)'; ...
    'Eta_DynMech_pct',    '(d) Dynamic Mech-Bypass Soft-Switch (Full Envelope)' ...
};
levels = [80 86 90 92 94 95 96 97 97.5 98];
for k = 1:4
    ax = nexttile(lay); hold(ax, 'on');
    Z = reshape(dec.(panelSpec{k, 1}), numel(nGrid), numel(tGrid));
    Zm = Z(:, motMask).';
    contourf(ax, nGrid/1000, tMot, Zm, levels, 'LineColor', [0.25 0.25 0.25], 'LineWidth', 0.4);
    colormap(ax, turbo);
    clim(ax, [85 98.5]);
    % Overlay Star feasible envelope on OEW/Dyn panels
    plot(ax, bnd.Speed_rpm/1000, bnd.StarFeasibleMax_Nm, '--k', 'LineWidth', 1.4, 'DisplayName', 'Star max torque');
    if k == 4
        plot(ax, bnd.Speed_rpm/1000, bnd.OptSwitchTorque_Mech_Nm, 'w-', 'LineWidth', 2.0, 'DisplayName', 'Optimal switch boundary');
        legend(ax, 'Location', 'northeast');
    end
    title(ax, panelSpec{k, 2}, 'FontWeight', 'bold');
    xlabel(ax, 'Speed (krpm)'); ylabel(ax, 'Shaft Torque (N m)');
    xlim(ax, [0 18]); ylim(ax, [0 560]); grid(ax, 'on');
    cb = colorbar(ax); cb.Label.String = 'Partial \eta (%)';
end
title(lay, 'RM108 844 V / 7 kHz / 100 C Winding: Four-Mode Partial Efficiency Maps (CAB450M12XM3 SiC)');
save_fig(F, figDir, '01_mode_efficiency_maps');

%% Figure 2: Delta-Eta Map + Optimal Switching Boundary & Optimal Voltage Allocation alpha*(n,T)
F = new_fig([50 50 1180 500]);
lay = tiledlayout(F, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

ax1 = nexttile(lay); hold(ax1, 'on');
dEta = reshape(dec.Eta_DynMech_pct - dec.Eta_FixedOEW_S1_pct, numel(nGrid), numel(tGrid));
dEtaM = dEta(:, motMask).';
img = imagesc(ax1, nGrid/1000, tMot, dEtaM, 'AlphaData', isfinite(dEtaM));
img.Parent.Color = [0.93 0.93 0.93];
ax1.YDir = 'normal';
c = linspace(0, 1, 128).';
colormap(ax1, [c c ones(128,1); ones(128,1) flipud(c) flipud(c)]);
clim(ax1, [-0.5 1.5]);
plot(ax1, bnd.Speed_rpm/1000, bnd.OptSwitchTorque_Mech_Nm, '-k', 'LineWidth', 2.0, 'DisplayName', 'Optimal switch boundary (Star->OEW)');
plot(ax1, bnd.Speed_rpm/1000, bnd.Hyst_OEWToStar_Nm, '--k', 'LineWidth', 1.4, 'DisplayName', 'Hysteresis return (OEW->Star)');
plot(ax1, bnd.Speed_rpm/1000, bnd.StarFeasibleMax_Nm, ':', 'Color', cCoral, 'LineWidth', 1.8, 'DisplayName', 'Star voltage/thermal limit');
xlabel(ax1, 'Speed (krpm)'); ylabel(ax1, 'Shaft Torque (N m)');
xlim(ax1, [0 18]); ylim(ax1, [0 560]); grid(ax1, 'on');
cb1 = colorbar(ax1); cb1.Label.String = '\Delta\eta = DynMech - FixedOEW S1 (pp)';
title(ax1, '(a) Efficiency Gain over Fixed OEW S1 & Hysteresis Boundary');
legend(ax1, 'Location', 'northeast');

ax2 = nexttile(lay); hold(ax2, 'on');
Aopt = reshape(dec.AlphaOpt_SiC, numel(nGrid), numel(tGrid));
AoptM = Aopt(:, motMask).';
img2 = imagesc(ax2, nGrid/1000, tMot, AoptM, 'AlphaData', isfinite(AoptM));
img2.Parent.Color = [0.93 0.93 0.93];
ax2.YDir = 'normal';
colormap(ax2, parula);
clim(ax2, [0.5 1.0]);
plot(ax2, bnd.Speed_rpm/1000, bnd.StarLinearNoFW_Nm, '-w', 'LineWidth', 1.8, 'DisplayName', 'Star linear limit (0.98 Vy,lim)');
xlabel(ax2, 'Speed (krpm)'); ylabel(ax2, 'Shaft Torque (N m)');
xlim(ax2, [0 18]); ylim(ax2, [0 560]); grid(ax2, 'on');
cb2 = colorbar(ax2); cb2.Label.String = 'Optimal Voltage Share \alpha* to INV1';
title(ax2, '(b) Optimal Voltage Allocation \alpha*(n,T) (1.0 = INV2 Clamped)');
legend(ax2, 'Location', 'northeast');
save_fig(F, figDir, '02_efficiency_delta_and_boundary');

%% Figure 3: Loss Decomposition Across Modes at Representative Operating Points
F = new_fig([50 50 1180 500]);
lay = tiledlayout(F, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
mOrder = ["PhysicalStar","MechBypassStar","ElectronicStar","FixedOEW_S1","FixedOEW_S0","OptimizedOEW"];
mLabels = {'Phys Y','Mech BP','Elec Y','OEW S1','OEW S0','Opt OEW'};
pts = [4000 150; 8000 200];
ptTitles = {'(a) 4000 rpm / 150 N m (62.8 kW, Star Linear Zone)', '(b) 8000 rpm / 200 N m (167.6 kW, Star FW vs OEW MTPA)'};
pal = [0.74 0.45 0.18; 0.16 0.42 0.70; 0.90 0.62 0.12; 0.35 0.72 0.42; 0.05 0.56 0.52; 0.84 0.28 0.24; 0.62 0.65 0.70];
for pIdx = 1:2
    ax = nexttile(lay);
    sub = kp(kp.Speed_rpm == pts(pIdx,1) & kp.Torque_Nm == pts(pIdx,2), :);
    mat = zeros(numel(mOrder), 7);
    etas = nan(numel(mOrder), 1);
    for m = 1:numel(mOrder)
        r = sub(sub.Mode == mOrder(m), :);
        if ~isempty(r) && logical(r.Feasible)
            mat(m, :) = [r.Copper_W, r.Cond1_W, r.Cond2_W, r.Bypass_W, r.Sw1_W, r.Sw2_W, r.Deadtime_W + r.GateAux_W] / 1000;
            etas(m) = r.Eta_pct;
        end
    end
    b = bar(ax, mat, 'stacked');
    for j = 1:numel(b), b(j).FaceColor = pal(j, :); end
    ax.XTick = 1:numel(mOrder); ax.XTickLabel = mLabels;
    ylabel(ax, 'Modeled Loss (kW)'); grid(ax, 'on');
    title(ax, ptTitles{pIdx});
    tot = sum(mat, 2);
    for m = 1:numel(mOrder)
        if isfinite(etas(m))
            text(ax, m, tot(m) + 0.04*max(tot), sprintf('%.2f%%', etas(m)), ...
                'HorizontalAlignment', 'center', 'FontSize', 8.5, 'FontWeight', 'bold');
        end
    end
    ylim(ax, [0 1.18 * max(tot)]);
    if pIdx == 1
        legend(ax, {'Copper','INV1 Cond','INV2 Cond','Bypass R','INV1 Sw','INV2 Sw','Dead+Gate+Aux'}, ...
            'Location', 'northwest', 'FontSize', 8);
    end
end
title(lay, 'Explicit Distinction of INV1/INV2 Conduction, Switching & Bypass Losses (844 V, 7 kHz)');
save_fig(F, figDir, '03_loss_decomposition_modes');

%% Figure 4: Driving Cycle Energy Savings (SiC+SiC & SiC+IGBT) and Cycle B Mode Trace
F = new_fig([50 50 1180 500]);
lay = tiledlayout(F, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

ax1 = nexttile(lay);
cModes = ["ElectronicStar","MechBypassStar","DynSwitch_Electronic","DynSwitch_MechBypass"];
cLabels = {'Elec Y','Mech BP','Dyn Elec','Dyn Mech'};
gData = zeros(4, 4); % rows: modes; cols: CycA-SiC, CycB-SiC, CycA-Hyb, CycB-Hyb
colDefs = { ...
    "Cycle_A_P10_Common",  "SiC_SiC"; ...
    "Cycle_B_Highway_Dyn", "SiC_SiC"; ...
    "Cycle_A_P10_Common",  "SiC_IGBT_Sensitivity"; ...
    "Cycle_B_Highway_Dyn", "SiC_IGBT_Sensitivity" ...
};
for col = 1:4
    for m = 1:4
        r = cyc(cyc.Cycle == colDefs{col,1} & cyc.DeviceSet == colDefs{col,2} & cyc.Mode == cModes(m), :);
        if ~isempty(r), gData(m, col) = -r.DeltaVsFixedOEW_pct; end % positive = energy SAVED vs FixedOEW_S1
    end
end
b = bar(ax1, gData);
bCols = [cBlue; cTeal; cGold; cCoral];
for k = 1:4, b(k).FaceColor = bCols(k, :); end
ax1.XTick = 1:4; ax1.XTickLabel = cLabels;
yline(ax1, 0, '-k');
ylabel(ax1, 'Cycle Energy Saving vs Fixed OEW S1 (%)');
title(ax1, '(a) Net Cycle Energy Saving (+ = Lower kWh/100km)');
legend(ax1, {'Cycle A (SiC+SiC)','Cycle B (SiC+SiC)','Cycle A (SiC+IGBT)','Cycle B (SiC+IGBT)'}, ...
    'Location', 'northwest', 'FontSize', 8);
grid(ax1, 'on');

ax2 = nexttile(lay); hold(ax2, 'on');
tb = trc(trc.Cycle == "Cycle_B_Highway_Dyn" & trc.Mode == "DynSwitch_MechBypass", :);
oewOn = tb.ActiveModeID == 2;
% Shade OEW regions
dOew = diff([0; oewOn; 0]);
starts = find(dOew == 1); ends = find(dOew == -1) - 1;
for s = 1:numel(starts)
    patch(ax2, [tb.Time_s(starts(s)) tb.Time_s(ends(s)) tb.Time_s(ends(s)) tb.Time_s(starts(s))], ...
        [0 0 180 180], [0.85 0.95 0.93], 'EdgeColor', 'none', 'HandleVisibility', 'off');
end
yyaxis(ax2, 'left');
plot(ax2, tb.Time_s, tb.Vehicle_kmh, '-', 'Color', cBlue, 'LineWidth', 1.8, 'DisplayName', 'Vehicle Speed (km/h)');
ylabel(ax2, 'Vehicle Speed (km/h)'); ylim(ax2, [0 180]);
yyaxis(ax2, 'right');
plot(ax2, tb.Time_s, tb.MotorTorque_Nm, '-', 'Color', cGold, 'LineWidth', 1.2, 'DisplayName', 'Motor Torque (N m)');
ylabel(ax2, 'Motor Torque (N m)'); ylim(ax2, [-100 120]);
xlabel(ax2, 'Time (s)'); grid(ax2, 'on');
title(ax2, '(b) Cycle B Dynamic Trace (Shaded = OEW Active, 2 Switches)');
legend(ax2, 'Location', 'northwest');
save_fig(F, figDir, '04_cycle_energy_and_hybrid');

%% Figure 5: Phase 1 Bidirectional Bumpless Switching Waveforms (4000 rpm, 150 Nm)
wS2O = readtable(fullfile(waveDir, 'p1_s2o_4000_150.csv'));
wO2S = readtable(fullfile(waveDir, 'p1_o2s_4000_150.csv'));
F = new_fig([40 40 1200 840]);
lay = tiledlayout(F, 4, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
wPair = {wS2O, wO2S};
colT = {'Phase 1: Electronic Star -> Open-End (4000 rpm, 150 N m)', 'Phase 1: Open-End -> Electronic Star (4000 rpm, 150 N m)'};
for cIdx = 1:2
    W = wPair{cIdx};
    tZoom = (W.Time_ms >= 35) & (W.Time_ms <= 85);
    Wz = W(tZoom, :);
    % Row 1: Alpha & K_dc
    ax = nexttile(lay, cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Alpha, '-', 'Color', cBlue, 'LineWidth', 1.8, 'DisplayName', '\alpha (INV1 share)');
    plot(ax, Wz.Time_ms, Wz.Kdc, '--', 'Color', cCoral, 'LineWidth', 1.5, 'DisplayName', 'K_{dc} (1=Closed)');
    ylim(ax, [-0.1 1.15]); xlim(ax, [35 85]); grid(ax, 'on');
    ylabel(ax, '\alpha / K_{dc}'); title(ax, colT{cIdx}, 'FontWeight', 'bold');
    if cIdx == 1, legend(ax, 'Location', 'southwest'); end
    % Row 2: Torque & Speed
    ax = nexttile(lay, 2 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Torque_Nm, '-', 'Color', cTeal, 'LineWidth', 1.5, 'DisplayName', 'T_e (N m)');
    yline(ax, 150, ':k', 'LineWidth', 1.0, 'DisplayName', 'T_{ref}');
    ylim(ax, [130 170]); xlim(ax, [35 85]); grid(ax, 'on'); ylabel(ax, 'Torque (N m)');
    if cIdx == 1, legend(ax, 'Location', 'southwest'); end
    % Row 3: 3-Phase Currents & I0
    ax = nexttile(lay, 4 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Ia_A, '-', 'Color', cBlue, 'LineWidth', 1.1, 'DisplayName', 'i_a');
    plot(ax, Wz.Time_ms, Wz.Ib_A, '-', 'Color', cGold, 'LineWidth', 1.0, 'DisplayName', 'i_b');
    plot(ax, Wz.Time_ms, Wz.Ic_A, '-', 'Color', cTeal, 'LineWidth', 1.0, 'DisplayName', 'i_c');
    plot(ax, Wz.Time_ms, Wz.I0_A, '-k', 'LineWidth', 1.5, 'DisplayName', 'i_0');
    xlim(ax, [35 85]); grid(ax, 'on'); ylabel(ax, 'Current (A)');
    if cIdx == 1, legend(ax, 'Location', 'southwest', 'NumColumns', 4); end
    % Row 4: INV1 & INV2 DC currents
    ax = nexttile(lay, 6 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Idc1_A, '-', 'Color', cBlue, 'LineWidth', 1.1, 'DisplayName', 'I_{dc1}');
    plot(ax, Wz.Time_ms, Wz.Idc2_A, '-', 'Color', cCoral, 'LineWidth', 1.1, 'DisplayName', 'I_{dc2}');
    xlim(ax, [35 85]); grid(ax, 'on'); ylabel(ax, 'DC Current (A)'); xlabel(ax, 'Time (ms)');
    if cIdx == 1, legend(ax, 'Location', 'southwest'); end
end
title(lay, 'R2026a Simscape Switching-Level Waveforms: Phase 1 Bidirectional Electronic Soft-Switch');
save_fig(F, figDir, '05_phase1_bidirectional_waveforms');

%% Figure 6: Phase 1 Auto-Decision Accel/Decel & Hard-Bus Zero-Sequence Fault Proof
wAcc = readtable(fullfile(waveDir, 'p1_auto_accel_s2o.csv'));
wDec = readtable(fullfile(waveDir, 'p1_auto_decel_o2s.csv'));
wFlt = readtable(fullfile(waveDir, 'p1_hardbus_clamp_diag.csv'));
F = new_fig([40 40 1200 480]);
lay = tiledlayout(F, 1, 3, 'Padding', 'compact', 'TileSpacing', 'compact');

ax1 = nexttile(lay); hold(ax1, 'on');
yyaxis(ax1, 'left');
plot(ax1, wAcc.Time_ms, wAcc.Speed_rpm/1000, '-', 'Color', cBlue, 'LineWidth', 1.7, 'DisplayName', 'Speed (krpm)');
ylabel(ax1, 'Speed (krpm)'); ylim(ax1, [3.5 8.0]);
yyaxis(ax1, 'right');
plot(ax1, wAcc.Time_ms, wAcc.Alpha, '-', 'Color', cCoral, 'LineWidth', 1.6, 'DisplayName', '\alpha');
plot(ax1, wAcc.Time_ms, wAcc.Torque_Nm/200, '--', 'Color', cTeal, 'LineWidth', 1.2, 'DisplayName', 'T_e / 200');
ylabel(ax1, '\alpha  &  T_e / 200'); ylim(ax1, [0.3 1.4]);
xlabel(ax1, 'Time (ms)'); grid(ax1, 'on');
title(ax1, '(a) Auto Accel 3.8->7.5 krpm (Star->OEW)');
legend(ax1, 'Location', 'northwest', 'FontSize', 8);

ax2 = nexttile(lay); hold(ax2, 'on');
yyaxis(ax2, 'left');
plot(ax2, wDec.Time_ms, wDec.Speed_rpm/1000, '-', 'Color', cBlue, 'LineWidth', 1.7, 'DisplayName', 'Speed (krpm)');
ylabel(ax2, 'Speed (krpm)'); ylim(ax2, [3.2 7.6]);
yyaxis(ax2, 'right');
plot(ax2, wDec.Time_ms, wDec.Alpha, '-', 'Color', cCoral, 'LineWidth', 1.6, 'DisplayName', '\alpha');
plot(ax2, wDec.Time_ms, wDec.Torque_Nm/150, '--', 'Color', cTeal, 'LineWidth', 1.2, 'DisplayName', 'T_e / 150');
ylabel(ax2, '\alpha  &  T_e / 150'); ylim(ax2, [-0.5 1.2]);
xlabel(ax2, 'Time (ms)'); grid(ax2, 'on');
title(ax2, '(b) Auto Decel 7.2->3.6 krpm (OEW->Star)');
legend(ax2, 'Location', 'southwest', 'FontSize', 8);

ax3 = nexttile(lay); hold(ax3, 'on');
plot(ax3, wFlt.Time_ms, wFlt.I0_A, '-', 'Color', cCoral, 'LineWidth', 1.8, 'DisplayName', 'Naive Hard-Shared Bus Clamp (K_{dc}=1)');
plot(ax3, wS2O.Time_ms(wS2O.Time_ms <= 12), wS2O.I0_A(wS2O.Time_ms <= 12), '-', 'Color', cTeal, 'LineWidth', 1.8, 'DisplayName', 'Isolated Floating Clamp (K_{dc}=0)');
xlabel(ax3, 'Time (ms)'); ylabel(ax3, 'Zero-Sequence Current i_0 (A)');
grid(ax3, 'on'); legend(ax3, 'Location', 'northwest', 'FontSize', 8);
title(ax3, '(c) Physics Proof: Shared-Bus Clamp i_0 Runaway');
save_fig(F, figDir, '06_phase1_auto_dynamic_and_diag');

%% Figure 7: Phase 2 Mechanical Bypass ZCS/ZVS Soft-Switching Waveforms
w2O = readtable(fullfile(waveDir, 'p2_s2o_zcs_4000_150.csv'));
w2C = readtable(fullfile(waveDir, 'p2_o2s_zvs_4000_150.csv'));
F = new_fig([40 40 1200 840]);
lay = tiledlayout(F, 4, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
wP2 = {w2O, w2C};
t2Titles = {'Phase 2: MechStar -> OEW (Phase-by-Phase ZCS Opening)', 'Phase 2: OEW -> MechStar (ZVS Close & INV2 Gate Release)'};
for cIdx = 1:2
    W = wP2{cIdx};
    tZoom = (W.Time_ms >= 38) & (W.Time_ms <= 82);
    Wz = W(tZoom, :);
    % Row 1: Alpha, K_dc, K_bypass_a/b/c
    ax = nexttile(lay, cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Alpha, '-', 'Color', cBlue, 'LineWidth', 1.6, 'DisplayName', '\alpha');
    plot(ax, Wz.Time_ms, Wz.KbypA, '-', 'Color', cTeal, 'LineWidth', 1.5, 'DisplayName', 'K_{bp,a}');
    plot(ax, Wz.Time_ms, Wz.KbypB, '--', 'Color', cGold, 'LineWidth', 1.4, 'DisplayName', 'K_{bp,b}');
    plot(ax, Wz.Time_ms, Wz.KbypC, ':', 'Color', cPurple, 'LineWidth', 1.6, 'DisplayName', 'K_{bp,c}');
    plot(ax, Wz.Time_ms, Wz.Kdc, '-.', 'Color', cCoral, 'LineWidth', 1.3, 'DisplayName', 'K_{dc}');
    ylim(ax, [-0.1 1.15]); xlim(ax, [38 82]); grid(ax, 'on'); ylabel(ax, 'Commands');
    title(ax, t2Titles{cIdx}, 'FontWeight', 'bold');
    if cIdx == 1, legend(ax, 'Location', 'southwest', 'NumColumns', 3, 'FontSize', 7.5); end
    % Row 2: Electromagnetic Torque
    ax = nexttile(lay, 2 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.Torque_Nm, '-', 'Color', cTeal, 'LineWidth', 1.5, 'DisplayName', 'T_e (N m)');
    yline(ax, 150, ':k', 'LineWidth', 1.0, 'DisplayName', 'T_{ref}');
    ylim(ax, [130 170]); xlim(ax, [38 82]); grid(ax, 'on'); ylabel(ax, 'Torque (N m)');
    % Row 3: Bypass Contact Currents
    ax = nexttile(lay, 4 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.IbypA_A, '-', 'Color', cBlue, 'LineWidth', 1.2, 'DisplayName', 'i_{bp,a}');
    plot(ax, Wz.Time_ms, Wz.IbypB_A, '-', 'Color', cGold, 'LineWidth', 1.1, 'DisplayName', 'i_{bp,b}');
    plot(ax, Wz.Time_ms, Wz.IbypC_A, '-', 'Color', cTeal, 'LineWidth', 1.1, 'DisplayName', 'i_{bp,c}');
    xlim(ax, [38 82]); grid(ax, 'on'); ylabel(ax, 'Bypass I (A)');
    if cIdx == 1, legend(ax, 'Location', 'northeast', 'NumColumns', 3, 'FontSize', 8); end
    % Row 4: Bypass Contact Voltages (proving <2 V arc-free clamp during open/close!)
    ax = nexttile(lay, 6 + cIdx); hold(ax, 'on');
    plot(ax, Wz.Time_ms, Wz.VbypA_V, '-', 'Color', cBlue, 'LineWidth', 1.0, 'DisplayName', 'v_{bp,a}');
    plot(ax, Wz.Time_ms, Wz.VbypB_V, '-', 'Color', cGold, 'LineWidth', 1.0, 'DisplayName', 'v_{bp,b}');
    plot(ax, Wz.Time_ms, Wz.VbypC_V, '-', 'Color', cTeal, 'LineWidth', 1.0, 'DisplayName', 'v_{bp,c}');
    xlim(ax, [38 82]); grid(ax, 'on'); ylabel(ax, 'Bypass V (V)'); xlabel(ax, 'Time (ms)');
    if cIdx == 1, legend(ax, 'Location', 'northwest', 'NumColumns', 3, 'FontSize', 8); end
end
title(lay, 'R2026a Simscape Waveforms: Phase 2 Mechanical Neutral Bypass ZCS / ZVS Handoff (4000 rpm, 150 N m)');
save_fig(F, figDir, '07_phase2_zcs_handoff_waveforms');

%% Figure 8: Direct Simscape Gate-Edge Event Loss Verification vs Analytical Model (4000 rpm, 150 Nm)
r1 = p1(p1.Case == "p1_s2o_4000_150", :);
r2 = p2(p2.Case == "p2_s2o_zcs_4000_150", :);
anM = kp(kp.Speed_rpm == 4000 & kp.Torque_Nm == 150, :);
aMS = anM(anM.Mode == "MechBypassStar", :);
aES = anM(anM.Mode == "ElectronicStar", :);
aFO = anM(anM.Mode == "FixedOEW_S0", :); % carrier-based 6-leg switching matches inv2Mode=3

F = new_fig([50 50 1120 480]);
lay = tiledlayout(F, 1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

ax1 = nexttile(lay);
simBars = [ ...
    r2.PreInv1Cond_W,  r2.PreInv2Cond_W,  r2.PreBypass_W,  r2.PreInv1Sw_W,  r2.PreInv2Sw_W; ...
    r1.PreInv1Cond_W,  r1.PreInv2Cond_W,  r1.PreBypass_W,  r1.PreInv1Sw_W,  r1.PreInv2Sw_W; ...
    r1.PostInv1Cond_W, r1.PostInv2Cond_W, r1.PostBypass_W, r1.PostInv1Sw_W, r1.PostInv2Sw_W ...
];
b1 = bar(ax1, simBars, 'stacked');
pColors = [cBlue; cGold; [0.35 0.72 0.42]; cTeal; cCoral];
for k = 1:5, b1(k).FaceColor = pColors(k, :); end
ax1.XTick = 1:3; ax1.XTickLabel = {'MechBypass Star','Electronic Star','Open-End (Carrier)'};
ylabel(ax1, 'Power Electronics Loss (W)'); grid(ax1, 'on');
title(ax1, '(a) R2026a Simscape Gate-Edge Event Losses (4000 rpm, 150 N m)');
legend(ax1, {'INV1 Cond','INV2 Cond','Bypass R','INV1 Sw','INV2 Sw'}, 'Location', 'northwest', 'FontSize', 8);

ax2 = nexttile(lay);
anBars = [ ...
    aMS.Cond1_W, aMS.Cond2_W, aMS.Bypass_W, aMS.Sw1_W, aMS.Sw2_W; ...
    aES.Cond1_W, aES.Cond2_W, aES.Bypass_W, aES.Sw1_W, aES.Sw2_W; ...
    aFO.Cond1_W, aFO.Cond2_W, aFO.Bypass_W, aFO.Sw1_W, aFO.Sw2_W ...
];
b2 = bar(ax2, anBars, 'stacked');
for k = 1:5, b2(k).FaceColor = pColors(k, :); end
ax2.XTick = 1:3; ax2.XTickLabel = {'MechBypass Star','Electronic Star','Open-End (Carrier)'};
ylabel(ax2, 'Power Electronics Loss (W)'); grid(ax2, 'on');
title(ax2, '(b) P14 Analytical Loss Model Prediction (4000 rpm, 150 N m)');
yMax = 1.15 * max([sum(simBars, 2); sum(anBars, 2)]);
ylim(ax1, [0 yMax]); ylim(ax2, [0 yMax]);
title(lay, 'Cross-Verification: Simscape Logged Gate-Edge Losses vs Analytical P14 Model');
save_fig(F, figDir, '08_simscape_event_loss_validation');

fprintf('P19_PLOTS_OK: 8 PNG+SVG figures exported to %s\n', figDir);
end

function f = new_fig(pos)
f = figure('Visible', 'off', 'Color', 'white', 'Theme', 'light', 'Position', pos);
end

function save_fig(f, figDir, stem)
exportgraphics(f, fullfile(figDir, [stem '.png']), 'Resolution', 240);
svg = fullfile(figDir, [stem '.svg']);
exportgraphics(f, svg, 'ContentType', 'vector');
close(f);
end
