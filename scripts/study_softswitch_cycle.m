function study_softswitch_cycle()
%STUDY_SOFTSWITCH_CYCLE P15: Evaluate driving-cycle energy consumption,
%loss breakdown, switching frequency, and hysteresis anti-chatter behavior
%across PhysicalStar, ElectronicStar, MechBypassStar, FixedOEW_S1/S2,
%OptimizedOEW, DynSwitch_Electronic, and DynSwitch_MechBypass.
%
% Evaluates TWO explicit synthetic cycles on the exact P10 1950 kg vehicle:
%   1) Cycle_A_P10_Common  : Exact P10 480 s / 5.281 km urban-suburban cycle
%                            (0-105 km/h, 0-7398 rpm) for 1:1 historical traceability.
%   2) Cycle_B_Highway_Dyn : Explicit 600 s / 15.72 km mixed-highway & high-demand
%                            cycle (0-165 km/h, 0-11625 rpm, high-torque passing)
%                            that actively traverses the Star <-> OEW switching boundary.
root = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(root, 'results', 'softswitch');
maps = readtable(fullfile(outDir, 'p14_mode_efficiency_maps.csv'), 'TextType', 'string');
hyb  = readtable(fullfile(outDir, 'p14_hybrid_sic_igbt_map.csv'), 'TextType', 'string');
dec  = readtable(fullfile(outDir, 'p14_decision_and_alpha_map.csv'), 'TextType', 'string');

% Exact P10 vehicle parameters
veh.mass = 1950; veh.tyre = 0.32; veh.gear = 8.5;
veh.crr = 0.010; veh.cda = 0.65; veh.density = 1.20;
veh.etaGear = 0.97; veh.auxiliary = 700;

% Define the two explicit vehicle speed profiles
tkA = [0 15 35 65 80 100 125 145 165 180 200 235 280 305 325 340 365 395 420 450 480];
vkA = [0 0 35 35 0 0 55 55 0 0 70 105 105 70 35 0 0 55 55 0 0] / 3.6;

% Cycle B: Urban + Ramp-up + Highway cruise + 110->165 km/h passing + Decel
tkB = [0 10 28 50 70 90 120 145 165 200 225 250 285 315 340 370 395 430 460 500 540 570 600];
vkB = [0 0  45 45 0  0  80  80  130 130 165 165 120 120 160 160 110 110 70  70  35  0   0] / 3.6;

cycles = { ...
    "Cycle_A_P10_Common",  (0:480).', interp1(tkA, vkA, (0:480).', 'linear'); ...
    "Cycle_B_Highway_Dyn", (0:600).', interp1(tkB, vkB, (0:600).', 'linear') ...
};

modeList = ["PhysicalStar","ElectronicStar","MechBypassStar", ...
    "FixedOEW_S1","FixedOEW_S2","FixedOEW_S0", ...
    "OptimizedOEW","OptimizedOEW_DPWM","DynSwitch_Electronic","DynSwitch_MechBypass"];

summaryAll = table;
traceAll = table;
switchStats = table;

for cIdx = 1:size(cycles, 1)
    cName = cycles{cIdx, 1};
    tVec = cycles{cIdx, 2};
    vVec = cycles{cIdx, 3};
    [speed, unclippedT, motorT, shaft, brake, idle, dist_km] = vehicle_kinematics(tVec, vVec, veh);

    % Build switching-mode decision traces with & without hysteresis (for Cycle B & A)
    [swRowE, modeTraceE] = simulate_mode_hysteresis(cName, "DynSwitch_Electronic", tVec, speed, motorT, idle, dec, 1);
    [swRowM, modeTraceM] = simulate_mode_hysteresis(cName, "DynSwitch_MechBypass", tVec, speed, motorT, idle, dec, 2);
    switchStats = [switchStats; swRowE; swRowM]; %#ok<AGROW>

    % Evaluate SiC+SiC modes from P14 maps
    baseNet = NaN;
    oewNet = NaN;
    cSummary = table;
    for m = 1:numel(modeList)
        mName = modeList(m);
        A = maps(maps.Mode == mName & maps.DeviceSet == "SiC_SiC", :);
        [row, series] = integrate_cycle_mode(cName, "SiC_SiC", mName, A, tVec, vVec, speed, unclippedT, motorT, shaft, brake, idle, dist_km, veh.auxiliary);
        if mName == "PhysicalStar", baseNet = row.Net_kWh_per_100km; end
        if mName == "FixedOEW_S1", oewNet = row.Net_kWh_per_100km; end
        if mName == "DynSwitch_Electronic", series.ActiveModeID = modeTraceE;
        elseif mName == "DynSwitch_MechBypass", series.ActiveModeID = modeTraceM;
        else, series.ActiveModeID = zeros(numel(tVec), 1); end
        cSummary = [cSummary; row]; %#ok<AGROW>
        if any(mName == ["PhysicalStar","ElectronicStar","MechBypassStar","FixedOEW_S1","DynSwitch_Electronic","DynSwitch_MechBypass"])
            traceAll = [traceAll; series]; %#ok<AGROW>
        end
    end
    cSummary.DeltaVsPhysStar_pct = 100 * (cSummary.Net_kWh_per_100km / baseNet - 1);
    cSummary.DeltaVsFixedOEW_pct = 100 * (cSummary.Net_kWh_per_100km / oewNet - 1);
    summaryAll = [summaryAll; cSummary]; %#ok<AGROW>

    % Evaluate Hybrid SiC+IGBT sensitivity on the same cycle
    hybModes = {"ElectronicStar","Loss_ElecStar_W","Feasible_Star"; ...
                "MechBypassStar","Loss_MechStar_W","Feasible_Star"; ...
                "FixedOEW_S1",   "Loss_FixedOEW_W","Feasible_DynElec"; ...
                "DynSwitch_Electronic","Loss_DynElec_W","Feasible_DynElec"; ...
                "DynSwitch_MechBypass","Loss_DynMech_W","Feasible_DynMech"};
    hSummary = table;
    oewHybNet = NaN;
    for hm = 1:size(hybModes, 1)
        mName = string(hybModes{hm, 1});
        lCol = hybModes{hm, 2};
        fCol = hybModes{hm, 3};
        row = integrate_hybrid_cycle(cName, mName, hyb, lCol, fCol, tVec, speed, motorT, shaft, brake, idle, dist_km, veh.auxiliary);
        if mName == "FixedOEW_S1", oewHybNet = row.Net_kWh_per_100km; end
        hSummary = [hSummary; row]; %#ok<AGROW>
    end
    hSummary.DeltaVsPhysStar_pct = nan(height(hSummary), 1);
    hSummary.DeltaVsFixedOEW_pct = 100 * (hSummary.Net_kWh_per_100km / oewHybNet - 1);
    summaryAll = [summaryAll; hSummary]; %#ok<AGROW>
end

writetable(summaryAll, fullfile(outDir, 'p15_cycle_energy_summary.csv'));
writetable(traceAll, fullfile(outDir, 'p15_cycle_traces.csv'));
writetable(switchStats, fullfile(outDir, 'p15_cycle_switching_events.csv'));

fprintf('P15_CYCLE_OK: %d summary rows, %d switching-stat rows.\n', height(summaryAll), height(switchStats));
disp(summaryAll(:, {'Cycle','DeviceSet','Mode','InvalidSamples','Net_kWh_per_100km','TractionEta_pct','DeltaVsPhysStar_pct','DeltaVsFixedOEW_pct'}));
disp(switchStats);
end

function [speed, torque, regen, shaft, brake, idle, distance] = vehicle_kinematics(time, v, veh)
acceleration = gradient(v);
force = veh.mass * acceleration + veh.mass * 9.81 * veh.crr * (v > 0) + 0.5 * veh.density * veh.cda * v.^2;
speed = v / veh.tyre * veh.gear * 30 / pi;
omega = speed * pi / 30;
torque = force * veh.tyre / veh.gear;
torque(torque >= 0) = torque(torque >= 0) / veh.etaGear;
torque(torque < 0) = torque(torque < 0) * veh.etaGear;
regen = max(torque, -min(85, 55e3 ./ max(omega, eps)));
regen(v < 2 & torque < 0) = 0;
brake = max(0, (regen - torque) .* omega);
idle = v == 0;
regen(idle) = 0;
shaft = omega .* regen;
distance = trapz(time, v) / 1000;
end

function [row, series] = integrate_cycle_mode(cName, devSet, mName, A, time, v, speed, torque, regen, shaft, brake, idle, distance, auxiliary)
n = unique(A.Speed_rpm);
t = unique(A.Torque_Nm);
modeled = [A.DC_W, A.Copper_W, A.Cond1_W, A.Cond2_W, A.Bypass_W, ...
    A.Sw1_W + A.Sw2_W, A.Deadtime_W, A.GateAux_W, A.Viscous_W];
modeled(~logical(A.Feasible), :) = NaN;
trace = nan(numel(time), size(modeled, 2));
for k = 1:size(modeled, 2)
    val = reshape(modeled(:, k), numel(n), numel(t));
    F = griddedInterpolant({n, t}, val, 'linear', 'none');
    trace(:, k) = F(speed, regen);
end
trace(idle, :) = 0;
valid = all(isfinite(trace), 2);
DC = trace(:, 1) + auxiliary;
kWh = nan(1, 12);
if all(valid)
    vals = [max(0, DC), max(0, -DC), trace(:, 2:9), repmat(auxiliary, numel(time), 1), brake];
    kWh = trapz(time, vals) / 3.6e6;
    net100 = 100 * (kWh(1) - kWh(2)) / distance;
    eff = 100 * trapz(time, max(0, shaft)) / max(eps, trapz(time, max(0, trace(:, 1))));
else
    net100 = NaN;
    eff = NaN;
end
row = table(cName, devSet, mName, distance, nnz(~valid), kWh(1), kWh(2), net100, eff, ...
    kWh(3), kWh(4), kWh(5), kWh(6), kWh(7), kWh(8), kWh(9), kWh(10), kWh(11), kWh(12), ...
    'VariableNames', {'Cycle','DeviceSet','Mode','Distance_km','InvalidSamples', ...
    'Draw_kWh','Regen_kWh','Net_kWh_per_100km','TractionEta_pct', ...
    'Copper_kWh','Cond1_kWh','Cond2_kWh','Bypass_kWh','Switching_kWh', ...
    'Deadtime_kWh','GateAux_kWh','Viscous_kWh','VehicleAux_kWh','FrictionBrake_kWh'});
series = table(repmat(cName, numel(time), 1), repmat(mName, numel(time), 1), ...
    time, v * 3.6, speed, torque, regen, shaft, DC, valid, ...
    'VariableNames', {'Cycle','Mode','Time_s','Vehicle_kmh','MotorRPM', ...
    'UnclippedTorque_Nm','MotorTorque_Nm','Shaft_W','Pack_W','MapValid'});
end

function row = integrate_hybrid_cycle(cName, mName, hyb, lCol, fCol, time, speed, regen, shaft, brake, idle, distance, auxiliary)
n = unique(hyb.Speed_rpm);
t = unique(hyb.Torque_Nm);
lossVal = hyb.(lCol);
feas = logical(hyb.(fCol));
lossVal(~feas) = NaN;
F = griddedInterpolant({n, t}, reshape(lossVal, numel(n), numel(t)), 'linear', 'none');
lossTrace = F(speed, regen);
lossTrace(idle) = 0;
valid = isfinite(lossTrace);
dcMotor = shaft + lossTrace;
DC = dcMotor + auxiliary;
if all(valid)
    draw = trapz(time, max(0, DC)) / 3.6e6;
    regE = trapz(time, max(0, -DC)) / 3.6e6;
    net100 = 100 * (draw - regE) / distance;
    eff = 100 * trapz(time, max(0, shaft)) / max(eps, trapz(time, max(0, dcMotor)));
    totLoss = trapz(time, lossTrace) / 3.6e6;
else
    draw = NaN; regE = NaN; net100 = NaN; eff = NaN; totLoss = NaN;
end
row = table(cName, "SiC_IGBT_Sensitivity", mName, distance, nnz(~valid), draw, regE, net100, eff, ...
    NaN, NaN, NaN, NaN, NaN, NaN, NaN, totLoss, trapz(time, repmat(auxiliary, numel(time), 1))/3.6e6, trapz(time, brake)/3.6e6, ...
    'VariableNames', {'Cycle','DeviceSet','Mode','Distance_km','InvalidSamples', ...
    'Draw_kWh','Regen_kWh','Net_kWh_per_100km','TractionEta_pct', ...
    'Copper_kWh','Cond1_kWh','Cond2_kWh','Bypass_kWh','Switching_kWh', ...
    'Deadtime_kWh','GateAux_kWh','Viscous_kWh','VehicleAux_kWh','FrictionBrake_kWh'});
end

function [swRow, modeTrace] = simulate_mode_hysteresis(cName, modeName, time, speed, torque, idle, dec, variant)
n = unique(dec.Speed_rpm);
t = unique(dec.Torque_Nm);
Vy_lim = 0.95 * 844 / sqrt(3);
Fv = griddedInterpolant({n, t}, reshape(dec.Vph_Y_V, numel(n), numel(t)), 'linear', 'nearest');
if variant == 1
    FlossStar = griddedInterpolant({n, t}, reshape(dec.Loss_DynElec_W, numel(n), numel(t)), 'linear', 'none');
    Fm = griddedInterpolant({n, t}, reshape(double(dec.ModeID_DynElec), numel(n), numel(t)), 'nearest', 'nearest');
else
    FlossStar = griddedInterpolant({n, t}, reshape(dec.Loss_DynMech_W, numel(n), numel(t)), 'linear', 'none');
    Fm = griddedInterpolant({n, t}, reshape(double(dec.ModeID_DynMech), numel(n), numel(t)), 'nearest', 'nearest');
end
FlossOEW = griddedInterpolant({n, t}, reshape(dec.Loss_FixedOEW_W, numel(n), numel(t)), 'linear', 'none');

% Simulate instantaneous (no hysteresis) vs hysteresis + 3 s minimum dwell
rawMode = ones(numel(time), 1);
hystMode = ones(numel(time), 1);
state = 1; % 1 = Star, 2 = OEW
dwell = 10; % s since last switch
minDwell_s = 3.0;
hystLoss_W = 25.0; % loss margin hysteresis (W)

for k = 1:numel(time)
    if idle(k)
        rawMode(k) = 1;
        hystMode(k) = state;
        dwell = dwell + 1;
        continue;
    end
    vEst = Fv(speed(k), torque(k));
    mRaw = Fm(speed(k), torque(k));
    if ~isfinite(mRaw) || mRaw == 0 || ~isfinite(vEst) || vEst > 0.96 * Vy_lim
        mRaw = 2;
    end
    rawMode(k) = mRaw;

    % Hysteresis logic: switch Star -> OEW immediately if voltage approaches limit (>94% Vy_lim)
    % or if OEW beats Star by > hystLoss_W after minDwell_s.
    % Switch OEW -> Star only if Vph < 88% Vy_lim AND Star beats OEW after minDwell_s.
    lS = FlossStar(speed(k), torque(k));
    lO = FlossOEW(speed(k), torque(k));
    if state == 1
        if (~isfinite(vEst) || vEst >= 0.94 * Vy_lim) || (mRaw == 2 && dwell >= minDwell_s && (lS - lO) > hystLoss_W)
            state = 2;
            dwell = 0;
        else
            dwell = dwell + 1;
        end
    else
        if isfinite(vEst) && vEst <= 0.88 * Vy_lim && mRaw == 1 && dwell >= minDwell_s
            state = 1;
            dwell = 0;
        else
            dwell = dwell + 1;
        end
    end
    hystMode(k) = state;
end

rawSwitches = nnz(diff(rawMode) ~= 0);
hystSwitches = nnz(diff(hystMode) ~= 0);
starPct = 100 * mean(hystMode == 1);
oewPct = 100 * mean(hystMode == 2);
maxRpm = max(speed);
maxTq = max(torque);

swRow = table(cName, modeName, maxRpm, maxTq, rawSwitches, hystSwitches, starPct, oewPct, ...
    'VariableNames', {'Cycle','Mode','MaxCycleRPM','MaxCycleTorque_Nm', ...
    'RawSwitchCount','HysteresisSwitchCount','StarTimeShare_pct','OEWTimeShare_pct'});
modeTrace = hystMode;
end
