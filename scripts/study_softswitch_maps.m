function study_softswitch_maps()
%STUDY_SOFTSWITCH_MAPS P14: Compute efficiency maps, loss decomposition,
%optimal voltage allocation alpha*(n,T), optimal switching boundaries, and
%dynamic switching efficiency maps across all Star/OEW operating modes.
root = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(root, 'results', 'softswitch');
if ~isfolder(outDir), mkdir(outDir); end

P = init_params();
P_hot = P;
P_hot.Rs = P.Rs * (1 + 0.00393 * (100 - 20)); % 100 C hot winding (same as P7)

devices = study_devices();
D_sic = devices(devices.Part == "CAB450M12XM3", :);
D_sic.Vce0_V = 0;

% Explicitly documented ASSUMPTION sensitivity: 1200 V Si IGBT on INV2
% (inspired by EV9 SiC+IGBT hybrid dual-inverter architecture; labeled assumption).
D_igbt = D_sic;
D_igbt.Part = "ASSUMED_IGBT_1200V_450A";
D_igbt.Vce0_V = 0.95;        % V knee voltage @ 125 C (typical 1200V/450A IGBT)
D_igbt.Rds25_Ohm = 0.0022;   % r_ce @ 25 C
D_igbt.RdsHigh_Ohm = 0.0032; % r_ce @ 175 C
D_igbt.Eon_J = 0.055;        % ~2.3x SiC Eon @ 600V/450A
D_igbt.Eoff_J = 0.048;       % ~5.9x SiC Eoff @ 600V/450A
D_igbt.Erec_J = 0.025;       % diode reverse recovery @ 600V/450A
D_igbt.Diode_V = 2.0;
D_igbt.Qg_C = 3.2e-6;
D_igbt.RthJC_KperW = 0.085;

fsw = 7000;
deadtime = 2e-6;
Vdc = 844;
Iline_max = 700; % Same continuous/peak screening grid limit as P7

[nGrid, tGrid] = ndgrid(0:500:18000, -300:10:550);
rpm = nGrid(:);
torque = tGrid(:);
Npts = numel(rpm);

fprintf('=== P14 Soft-Switch Efficiency Maps & Optimal Allocation (%d grid points) ===\n', Npts);

% 1. Solve steady-state dq operating points for Star (Y) and Open-End (OEW S1)
M_Y   = study_machine(P_hot, "Y",   Vdc, 1, "S1", "shared");
M_OEW = study_machine(P_hot, "OEW", Vdc, 1, "S1", "shared");
M_S2  = study_machine(P_hot, "OEW", Vdc, 1, "S2", "shared");

S_Y   = dq_operating_points(M_Y,   rpm, Iline_max, inf, M_Y.PeakCopperCurrent,   torque, "current", 1201);
S_OEW = dq_operating_points(M_OEW, rpm, Iline_max, inf, M_OEW.PeakCopperCurrent, torque, "current", 1201);
S_S2  = dq_operating_points(M_S2,  rpm, Iline_max, inf, M_S2.PeakCopperCurrent,  torque, "current", 1201);

% 2. Evaluate the core modes (Homogeneous SiC+SiC baseline: CAB450M12XM3)
%    Keep SVPWM on INV1 across baseline modes (dpwm_enable = false) for pure
%    topology/clamping attribution, and evaluate DPWM-enhanced OptimizedOEW separately.
optsBase = struct('R_bypass', 0.5e-3, 'P_coil', 0, 's1_edge_factor', 4/6, 'dpwm_enable', false, 'Tc_C', 90, 'm_max', P.m_max);
optsDPWM = optsBase; optsDPWM.dpwm_enable = true;

modes = { ...
    "PhysicalStar",   S_Y,   M_Y,   D_sic, D_sic, optsBase; ...
    "ElectronicStar", S_Y,   M_Y,   D_sic, D_sic, optsBase; ...
    "MechBypassStar", S_Y,   M_Y,   D_sic, D_sic, optsBase; ...
    "FixedOEW_S1",    S_OEW, M_OEW, D_sic, D_sic, optsBase; ...
    "FixedOEW_S2",    S_S2,  M_S2,  D_sic, D_sic, optsBase; ...
    "FixedOEW_S0",    S_OEW, M_OEW, D_sic, D_sic, optsBase ...
};

mapTables = struct();
allRows = table;
summaryRows = table;

for m = 1:size(modes, 1)
    mName = modes{m, 1};
    S = modes{m, 2};
    M = modes{m, 3};
    D1 = modes{m, 4};
    D2 = modes{m, 5};
    op = modes{m, 6};
    L = softswitch_loss_model(mName, D1, D2, S.LinePeak_A, S.WindingVoltagePeak_V, Vdc, fsw, deadtime, op);
    T = build_mode_table(mName, "SiC_SiC", rpm, torque, S, M, L, D1);
    mapTables.(char(mName)) = T;
    allRows = [allRows; T]; %#ok<AGROW>
    summaryRows = [summaryRows; summarize_mode(T, "SiC_SiC")]; %#ok<AGROW>
end

% 3. Optimized OEW: search optimal voltage allocation alpha*(n,T) in [alpha_min, alpha_max]
%    minimizing total loss subject to linear bridge voltage & Tj <= 150 C constraints!
%    Use optsDPWM for OptimizedOEW's dual-bridge coordinated clamping/DPWM, while
%    comparing apples-to-apples SVPWM clamping at alpha=1 inside solve_optimized_oew.
Vy_lim = P.m_max * Vdc / sqrt(3);
[T_OptOEW, alphaOpt_SiC] = solve_optimized_oew("OptimizedOEW", "SiC_SiC", rpm, torque, S_Y, S_OEW, M_Y, M_OEW, D_sic, D_sic, Vdc, fsw, deadtime, optsBase, Vy_lim);
[T_OptOEW_DPWM, ~] = solve_optimized_oew("OptimizedOEW_DPWM", "SiC_SiC", rpm, torque, S_Y, S_OEW, M_Y, M_OEW, D_sic, D_sic, Vdc, fsw, deadtime, optsDPWM, Vy_lim);
mapTables.OptimizedOEW = T_OptOEW;
allRows = [allRows; T_OptOEW; T_OptOEW_DPWM];
summaryRows = [summaryRows; summarize_mode(T_OptOEW, "SiC_SiC"); summarize_mode(T_OptOEW_DPWM, "SiC_SiC")];

% 4. Dynamic Switching Modes (Phase 1 Electronic & Phase 2 Mechanical Bypass)
%    Phase 1 DynSwitch_Electronic: picks min total loss between ElectronicStar & OptimizedOEW
%    Phase 2 DynSwitch_MechBypass: picks min total loss between MechBypassStar & OptimizedOEW
[T_DynElec, decElec] = build_dynamic_mode("DynSwitch_Electronic", "SiC_SiC", mapTables.ElectronicStar, T_OptOEW, alphaOpt_SiC, Vy_lim);
[T_DynMech, decMech] = build_dynamic_mode("DynSwitch_MechBypass", "SiC_SiC", mapTables.MechBypassStar, T_OptOEW, alphaOpt_SiC, Vy_lim);
allRows = [allRows; T_DynElec; T_DynMech];
summaryRows = [summaryRows; summarize_mode(T_DynElec, "SiC_SiC"); summarize_mode(T_DynMech, "SiC_SiC")];

% 5. Heterogeneous SiC (INV1) + Si IGBT (INV2) sensitivity (EV9-inspired)
L_eStar_hyb = softswitch_loss_model("ElectronicStar", D_sic, D_igbt, S_Y.LinePeak_A, S_Y.WindingVoltagePeak_V, Vdc, fsw, deadtime, optsBase);
T_eStar_hyb = build_mode_table("ElectronicStar", "SiC_IGBT_Sensitivity", rpm, torque, S_Y, M_Y, L_eStar_hyb, D_sic);
L_mStar_hyb = softswitch_loss_model("MechBypassStar", D_sic, D_igbt, S_Y.LinePeak_A, S_Y.WindingVoltagePeak_V, Vdc, fsw, deadtime, optsBase);
T_mStar_hyb = build_mode_table("MechBypassStar", "SiC_IGBT_Sensitivity", rpm, torque, S_Y, M_Y, L_mStar_hyb, D_sic);
L_fOEW_hyb  = softswitch_loss_model("FixedOEW_S1", D_sic, D_igbt, S_OEW.LinePeak_A, S_OEW.WindingVoltagePeak_V, Vdc, fsw, deadtime, optsBase);
T_fOEW_hyb  = build_mode_table("FixedOEW_S1", "SiC_IGBT_Sensitivity", rpm, torque, S_OEW, M_OEW, L_fOEW_hyb, D_sic);
[T_OptOEW_hyb, alphaOpt_hyb] = solve_optimized_oew("OptimizedOEW", "SiC_IGBT_Sensitivity", rpm, torque, S_Y, S_OEW, M_Y, M_OEW, D_sic, D_igbt, Vdc, fsw, deadtime, optsBase, Vy_lim);
[T_DynElec_hyb, ~] = build_dynamic_mode("DynSwitch_Electronic", "SiC_IGBT_Sensitivity", T_eStar_hyb, T_OptOEW_hyb, alphaOpt_hyb, Vy_lim);
[T_DynMech_hyb, ~] = build_dynamic_mode("DynSwitch_MechBypass", "SiC_IGBT_Sensitivity", T_mStar_hyb, T_OptOEW_hyb, alphaOpt_hyb, Vy_lim);

summaryRows = [summaryRows; ...
    summarize_mode(T_eStar_hyb, "SiC_IGBT_Sensitivity"); ...
    summarize_mode(T_mStar_hyb, "SiC_IGBT_Sensitivity"); ...
    summarize_mode(T_fOEW_hyb,  "SiC_IGBT_Sensitivity"); ...
    summarize_mode(T_OptOEW_hyb,"SiC_IGBT_Sensitivity"); ...
    summarize_mode(T_DynElec_hyb,"SiC_IGBT_Sensitivity"); ...
    summarize_mode(T_DynMech_hyb,"SiC_IGBT_Sensitivity")];

% 6. Bypass contact resistance sensitivity (0.2, 0.5, 1.0, 2.0 mOhm, plus 5 W coil)
bpSens = table;
for rbp = [0.2e-3, 0.5e-3, 1.0e-3, 2.0e-3]
    for pcoil = [0, 5]
        opS = optsBase; opS.R_bypass = rbp; opS.P_coil = pcoil;
        Ls = softswitch_loss_model("MechBypassStar", D_sic, D_sic, S_Y.LinePeak_A, S_Y.WindingVoltagePeak_V, Vdc, fsw, deadtime, opS);
        Ts = build_mode_table("MechBypassStar", "SiC_SiC", rpm, torque, S_Y, M_Y, Ls, D_sic);
        mot = Ts.Feasible & Ts.ShaftPower_kW > 0 & isfinite(Ts.Eta_pct);
        bpSens = [bpSens; table(rbp*1e3, pcoil, max(Ts.Eta_pct(mot)), mean(Ts.Eta_pct(mot)), ...
            mean(Ts.Bypass_W(mot)), max(Ts.Bypass_W(mot)), ...
            'VariableNames', {'R_bypass_mOhm', 'CoilPower_W', 'PeakEta_pct', 'MeanMotoringEta_pct', ...
            'MeanBypassLoss_W', 'MaxBypassLoss_W'})]; %#ok<AGROW>
    end
end

% 7. Compute Delta-Eta relative to PhysicalStar and FixedOEW_S1 on common domains
T_ps = mapTables.PhysicalStar;
T_fo = mapTables.FixedOEW_S1;
allRows.DeltaEtaVsPhysStar_pp = nan(height(allRows), 1);
allRows.DeltaEtaVsFixedOEW_pp = nan(height(allRows), 1);
uModes = unique(allRows.Mode, 'stable');
for k = 1:numel(uModes)
    idx = find(allRows.Mode == uModes(k));
    sub = allRows(idx, :);
    bothPS = sub.Feasible & T_ps.Feasible & isfinite(sub.Eta_pct) & isfinite(T_ps.Eta_pct);
    bothFO = sub.Feasible & T_fo.Feasible & isfinite(sub.Eta_pct) & isfinite(T_fo.Eta_pct);
    allRows.DeltaEtaVsPhysStar_pp(idx(bothPS)) = sub.Eta_pct(bothPS) - T_ps.Eta_pct(bothPS);
    allRows.DeltaEtaVsFixedOEW_pp(idx(bothFO)) = sub.Eta_pct(bothFO) - T_fo.Eta_pct(bothFO);
end

% 8. Extract optimal switching boundaries vs speed (motoring & regen)
boundaryTable = extract_switching_boundary(rpm, torque, T_ps, mapTables.ElectronicStar, ...
    mapTables.MechBypassStar, T_fo, T_OptOEW, decElec, decMech, S_Y, Vy_lim);

% 9. Build representative operating-point loss breakdown table
repPoints = [2000 50; 2000 200; 4000 150; 4500 300; 6000 250; 8000 200; 10000 150; 12000 130; 4000 -70];
repTable = table;
for pIdx = 1:size(repPoints, 1)
    r0 = repPoints(pIdx, 1); t0 = repPoints(pIdx, 2);
    for k = 1:numel(uModes)
        sub = allRows(allRows.Mode == uModes(k) & allRows.Speed_rpm == r0 & allRows.Torque_Nm == t0, :);
        if ~isempty(sub)
            repTable = [repTable; sub(:, {'Mode','Speed_rpm','Torque_Nm','Feasible','Alpha', ...
                'PhasePeak_A','WindingVpk_V','Copper_W','Cond1_W','Cond2_W','Bypass_W', ...
                'Sw1_W','Sw2_W','Deadtime_W','GateAux_W','TotalLoss_W','Eta_pct', ...
                'DeltaEtaVsPhysStar_pp','DeltaEtaVsFixedOEW_pp','Tj1_C','Tj2_C'})]; %#ok<AGROW>
        end
    end
end

% Save all P14 outputs
writetable(allRows, fullfile(outDir, 'p14_mode_efficiency_maps.csv'));
writetable(summaryRows, fullfile(outDir, 'p14_mode_summary.csv'));
writetable(boundaryTable, fullfile(outDir, 'p14_optimal_switching_boundary.csv'));
writetable(repTable, fullfile(outDir, 'p14_loss_breakdown_key_points.csv'));
writetable(bpSens, fullfile(outDir, 'p14_bypass_resistance_sensitivity.csv'));

% Also export compact optimal alpha & decision map for plotting and controller LUT
decGrid = table(rpm, torque, S_Y.WindingVoltagePeak_V, S_OEW.WindingVoltagePeak_V, ...
    T_ps.Eta_pct, mapTables.ElectronicStar.Eta_pct, mapTables.MechBypassStar.Eta_pct, ...
    T_fo.Eta_pct, T_OptOEW.Eta_pct, T_DynElec.Eta_pct, T_DynMech.Eta_pct, ...
    T_OptOEW.Alpha, decElec.SelectedModeID, decMech.SelectedModeID, ...
    T_DynElec.TotalLoss_W, T_DynMech.TotalLoss_W, T_fo.TotalLoss_W, T_ps.TotalLoss_W, ...
    T_DynElec.Feasible, T_DynMech.Feasible, ...
    'VariableNames', {'Speed_rpm','Torque_Nm','Vph_Y_V','Vph_OEW_V', ...
    'Eta_PhysStar_pct','Eta_ElecStar_pct','Eta_MechStar_pct', ...
    'Eta_FixedOEW_S1_pct','Eta_OptOEW_pct','Eta_DynElec_pct','Eta_DynMech_pct', ...
    'AlphaOpt_SiC','ModeID_DynElec','ModeID_DynMech', ...
    'Loss_DynElec_W','Loss_DynMech_W','Loss_FixedOEW_W','Loss_PhysStar_W', ...
    'Feasible_DynElec','Feasible_DynMech'});
writetable(decGrid, fullfile(outDir, 'p14_decision_and_alpha_map.csv'));

% Save hybrid SiC+IGBT maps for cycle comparison as well
hybGrid = table(rpm, torque, T_eStar_hyb.TotalLoss_W, T_mStar_hyb.TotalLoss_W, ...
    T_fOEW_hyb.TotalLoss_W, T_DynElec_hyb.TotalLoss_W, T_DynMech_hyb.TotalLoss_W, ...
    T_eStar_hyb.Eta_pct, T_mStar_hyb.Eta_pct, T_fOEW_hyb.Eta_pct, ...
    T_DynElec_hyb.Eta_pct, T_DynMech_hyb.Eta_pct, alphaOpt_hyb, ...
    T_eStar_hyb.Feasible, T_DynElec_hyb.Feasible, T_DynMech_hyb.Feasible, ...
    'VariableNames', {'Speed_rpm','Torque_Nm','Loss_ElecStar_W','Loss_MechStar_W', ...
    'Loss_FixedOEW_W','Loss_DynElec_W','Loss_DynMech_W', ...
    'Eta_ElecStar_pct','Eta_MechStar_pct','Eta_FixedOEW_pct', ...
    'Eta_DynElec_pct','Eta_DynMech_pct','AlphaOpt_Hyb', ...
    'Feasible_Star','Feasible_DynElec','Feasible_DynMech'});
writetable(hybGrid, fullfile(outDir, 'p14_hybrid_sic_igbt_map.csv'));

fprintf('P14_MAPS_OK: %d total rows across %d modes.\n', height(allRows), numel(uModes));
disp(summaryRows);
disp(bpSens);
end

function T = build_mode_table(modeName, deviceSet, rpm, torque, S, M, L, Dref)
wm = rpm * pi / 30;
shaft = S.ShaftPower_kW * 1e3;
visc = M.B * wm.^2;
totalLoss = visc + S.Copper_W + L.TotalPowerElectronics_W;
dc = shaft + totalLoss;

vd = M.R * S.Id_A - M.p * wm .* (M.Lq * S.Iq_A);
vq = M.R * S.Iq_A + M.p * wm .* (M.Ld * S.Id_A + M.Flux);
dqRes = 1.5 * (vd .* S.Id_A + vq .* S.Iq_A) - shaft - visc - S.Copper_W;

feasible = S.Feasible & L.TjMax_C <= 150 & ...
    S.LinePeak_A / sqrt(2) <= 0.8 * Dref.Continuous_A & ...
    S.LinePeak_A <= 0.8 * Dref.Pulse_A;

eta = nan(numel(rpm), 1);
mot = feasible & shaft > 0 & dc > 0;
reg = feasible & shaft < 0 & dc < 0;
eta(mot) = 100 * shaft(mot) ./ dc(mot);
eta(reg) = 100 * dc(reg) ./ shaft(reg);

T = table(repmat(modeName, numel(rpm), 1), repmat(deviceSet, numel(rpm), 1), ...
    rpm, torque, S.ShaftPower_kW, S.Id_A, S.Iq_A, S.LinePeak_A, S.WindingVoltagePeak_V, ...
    L.Alpha, L.SwFactor1, L.SwFactor2, S.Copper_W, visc, ...
    L.Cond1_W, L.Cond2_W, L.Bypass_W, L.Sw1_W, L.Sw2_W, L.Deadtime_W, L.GateAux_W, ...
    L.TotalPowerElectronics_W, totalLoss, dc, dqRes, L.Tj1_C, L.Tj2_C, feasible, eta, ...
    'VariableNames', {'Mode','DeviceSet','Speed_rpm','Torque_Nm','ShaftPower_kW', ...
    'Id_A','Iq_A','PhasePeak_A','WindingVpk_V','Alpha','SwFactor1','SwFactor2', ...
    'Copper_W','Viscous_W','Cond1_W','Cond2_W','Bypass_W','Sw1_W','Sw2_W', ...
    'Deadtime_W','GateAux_W','PowerElecLoss_W','TotalLoss_W','DC_W','DQResidual_W', ...
    'Tj1_C','Tj2_C','Feasible','Eta_pct'});
end

function [T_best, alphaOpt] = solve_optimized_oew(modeName, deviceSet, rpm, torque, S_Y, S_OEW, M_Y, M_OEW, D1, D2, Vdc, fsw, deadtime, optsBase, Vy_lim)
n = numel(rpm);
alphaGrid = linspace(0.5, 1.0, 21); % INV1 dominant or balanced (symmetric INV1>=INV2)
bestLoss = inf(n, 1);
alphaOpt = nan(n, 1);
bestIdx = zeros(n, 1);

% Pre-evaluate candidate alphas on OEW dq state (and Y dq state when alpha==1)
candT = cell(numel(alphaGrid), 1);
for k = 1:numel(alphaGrid)
    a = alphaGrid(k);
    op = optsBase;
    op.alpha = a;
    if abs(a - 1.0) < 1e-6
        % At alpha = 1.0, INV2 is clamped (ElectronicStar_DPWM) -> must obey Star voltage limit!
        L = softswitch_loss_model("OptimizedOEW", D1, D2, S_Y.LinePeak_A, S_Y.WindingVoltagePeak_V, Vdc, fsw, deadtime, op);
        Tk = build_mode_table(modeName, deviceSet, rpm, torque, S_Y, M_Y, L, D1);
        Tk.Feasible = Tk.Feasible & (S_Y.WindingVoltagePeak_V <= Vy_lim + 1e-6);
    else
        % Both bridges active: check individual bridge linear voltage limits
        L = softswitch_loss_model("OptimizedOEW", D1, D2, S_OEW.LinePeak_A, S_OEW.WindingVoltagePeak_V, Vdc, fsw, deadtime, op);
        Tk = build_mode_table(modeName, deviceSet, rpm, torque, S_OEW, M_OEW, L, D1);
        vOK = (a * S_OEW.WindingVoltagePeak_V <= Vy_lim + 1e-6) & ...
              ((1 - a) * S_OEW.WindingVoltagePeak_V <= Vy_lim + 1e-6);
        Tk.Feasible = Tk.Feasible & vOK;
    end
    candT{k} = Tk;
    better = Tk.Feasible & (Tk.TotalLoss_W < bestLoss);
    bestLoss(better) = Tk.TotalLoss_W(better);
    alphaOpt(better) = a;
    bestIdx(better) = k;
end

% Assemble optimal table point-by-point
T_best = candT{1};
T_best.Feasible(:) = false;
T_best.Eta_pct(:) = NaN;
T_best.Alpha(:) = NaN;
for k = 1:numel(alphaGrid)
    pick = (bestIdx == k);
    if any(pick)
        T_best(pick, :) = candT{k}(pick, :);
    end
end
end

function [T_dyn, dec] = build_dynamic_mode(modeName, deviceSet, T_star, T_oew, alphaOpt, Vy_lim)
n = height(T_star);
% ModeID: 0 = Infeasible, 1 = Star (Elec or MechBypass), 2 = Optimized OEW (dual-bridge active)
modeID = zeros(n, 1);
useStar = T_star.Feasible & (~T_oew.Feasible | T_star.TotalLoss_W <= T_oew.TotalLoss_W + 1e-6);
useOEW  = T_oew.Feasible & ~useStar;
modeID(useStar) = 1;
modeID(useOEW) = 2;
% Note: if OptimizedOEW itself chose alpha == 1 (INV2 clamped), it IS Star!
oewClamped = useOEW & (alphaOpt >= 0.999);
if modeName == "DynSwitch_Electronic"
    % Keep modeID = 1 when INV2 is clamped
    modeID(oewClamped) = 1;
end

T_dyn = T_oew;
T_dyn.Mode(:) = modeName;
T_dyn.DeviceSet(:) = deviceSet;
T_dyn(useStar, :) = T_star(useStar, :);
T_dyn.Mode(:) = modeName;
T_dyn.DeviceSet(:) = deviceSet;

dec.SelectedModeID = modeID;
dec.Vy_lim = Vy_lim;
end

function s = summarize_mode(T, devSet)
mot = T.Feasible & T.ShaftPower_kW > 0 & isfinite(T.Eta_pct);
reg = T.Feasible & T.ShaftPower_kW < 0 & isfinite(T.Eta_pct);
eta95 = nnz(mot & T.Eta_pct >= 95);
eta97 = nnz(mot & T.Eta_pct >= 97);
s = table(T.Mode(1), devSet, nnz(T.Feasible), nnz(mot), nnz(reg), ...
    max(T.ShaftPower_kW(T.Feasible)), max(T.Eta_pct(mot)), mean(T.Eta_pct(mot)), ...
    100 * eta95 / max(1, nnz(mot)), 100 * eta97 / max(1, nnz(mot)), ...
    mean(T.Cond1_W(mot)), mean(T.Cond2_W(mot)), mean(T.Bypass_W(mot)), ...
    mean(T.Sw1_W(mot)), mean(T.Sw2_W(mot)), max(abs(T.DQResidual_W(T.Feasible))), ...
    'VariableNames', {'Mode','DeviceSet','FeasiblePoints','MotoringPoints','RegenPoints', ...
    'MaxShaftPower_kW','PeakMotoringEta_pct','MeanMotoringEta_pct', ...
    'ShareGe95pct_pct','ShareGe97pct_pct','MeanCond1_W','MeanCond2_W','MeanBypass_W', ...
    'MeanSw1_W','MeanSw2_W','MaxDQResidual_W'});
end

function B = extract_switching_boundary(rpm, torque, T_ps, T_es, T_ms, T_fo, T_opt, decElec, decMech, S_Y, Vy_lim)
speeds = unique(rpm);
B = table;
for k = 1:numel(speeds)
    sp = speeds(k);
    idx = (rpm == sp) & (torque > 0);
    tq = torque(idx);
    vy = S_Y.WindingVoltagePeak_V(idx);
    feasY = T_ps.Feasible(idx);
    feasOEW = T_opt.Feasible(idx);
    mE = decElec.SelectedModeID(idx);
    mM = decMech.SelectedModeID(idx);
    % Star voltage limit boundary (highest torque where Y stays below 98% Vy_lim without deep FW)
    vUnclipped = find(feasY & vy < 0.98 * Vy_lim, 1, 'last');
    tStarNoFW = NaN; if ~isempty(vUnclipped), tStarNoFW = tq(vUnclipped); end
    tStarMax = NaN;
    if any(feasY), tStarMax = max(tq(feasY)); end
    tOEWMax = NaN;
    if any(feasOEW), tOEWMax = max(tq(feasOEW)); end
    % Efficiency crossover torque: first motoring torque where OEW beats Star
    tCrossElec = NaN;
    jE = find(mE == 2, 1, 'first');
    if ~isempty(jE), tCrossElec = tq(jE); end
    tCrossMech = NaN;
    jM = find(mM == 2, 1, 'first');
    if ~isempty(jM), tCrossMech = tq(jM); end
    % Hysteresis band suggestion: +/- 5% torque or +/- 200 rpm
    tUpMech = tCrossMech;
    tDownMech = NaN;
    if isfinite(tCrossMech), tDownMech = max(0, tCrossMech - 15); end
    B = [B; table(sp, tStarNoFW, tStarMax, tOEWMax, tCrossElec, tCrossMech, tUpMech, tDownMech, ...
        'VariableNames', {'Speed_rpm','StarLinearNoFW_Nm','StarFeasibleMax_Nm','OEWFeasibleMax_Nm', ...
        'OptSwitchTorque_Elec_Nm','OptSwitchTorque_Mech_Nm','Hyst_StarToOEW_Nm','Hyst_OEWToStar_Nm'})]; %#ok<AGROW>
end
end
