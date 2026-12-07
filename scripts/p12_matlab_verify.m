function p12_matlab_verify()
%P12_MATLAB_VERIFY Run R2026a verification for P12 uncapped envelopes and
%affected efficiency maps while preserving historical P0-P11 CSV files.
root = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(root, 'results', 'four_topology');
logDir = fullfile(root, 'results', 'raw', 'softswitch');
if ~isfolder(logDir), mkdir(logDir); end

fprintf('=== P12 R2026a Verification Start (%s) ===\n', version);
assert(strcmp(version('-release'), '2026a'), 'Expected MATLAB R2026a.');

% 1. Run updated study_controller via run_four_topology('P6') to generate
%    case02_envelope_unlimited.csv alongside preserved case02_envelope.csv.
run_four_topology('P6', outDir);
assert(isfile(fullfile(outDir, 'case02_envelope_unlimited.csv')), ...
    'Missing case02_envelope_unlimited.csv after P6 run.');

% 2. Cross-check MATLAB dq_operating_points against P12 JS reference CSV.
P = init_params();
ref = readtable(fullfile(outDir, 'p12_reference_envelope.csv'), 'TextType', 'string');
speed = (0:100:18000).';
names = ["Y", "Delta", "OEW", "DTP"];
checks = table;

for name = names
    M = study_machine(P, name, 844, 1, "S1", "shared");
    % Case 01 uncapped with 549.396 Nm application cap
    raw = dq_operating_points(M, speed, P.I_max_pk, inf, M.PeakCopperCurrent, ...
        nan(size(speed)), "current", 4801);
    above = raw.ShaftTorque_Nm > 549.396;
    if any(above)
        raw(above, :) = dq_operating_points(M, speed(above), P.I_max_pk, inf, ...
            M.PeakCopperCurrent, repmat(549.396, nnz(above), 1), "current", 4801);
    end
    refSub = ref(ref.Scenario == "case01_reference" & isinf(ref.MotorInputBudget_kW) & ...
        ref.Topology == name, :);
    assert(height(refSub) == numel(speed), 'Unexpected reference row count.');
    maxDiffT = max(abs(raw.ShaftTorque_Nm - refSub.ShaftTorque_Nm));
    maxDiffP = max(abs(raw.ShaftPower_kW - refSub.ShaftPower_kW));
    row = table("case01_uncapped", name, maxDiffT, maxDiffP, ...
        max(raw.ShaftTorque_Nm), max(raw.ShaftPower_kW), ...
        raw.ShaftTorque_Nm(speed == 10000), raw.ShaftTorque_Nm(speed == 15000), ...
        raw.ShaftTorque_Nm(speed == 18000), ...
        'VariableNames', {'Scenario', 'Topology', 'MaxTorqueDiffVsJS_Nm', ...
        'MaxPowerDiffVsJS_kW', 'PeakTorque_Nm', 'PeakPower_kW', ...
        'T10k_Nm', 'T15k_Nm', 'T18k_Nm'});
    checks = [checks; row]; %#ok<AGROW>
end

% Check Case 02 unlimited (six_leg_platform, peak) from MATLAB CSV
c2u = readtable(fullfile(outDir, 'case02_envelope_unlimited.csv'), 'TextType', 'string');
for name = names
    sub = c2u(c2u.ResourceCase == "six_leg_platform" & c2u.Duty == "peak" & ...
        c2u.Topology == name, :);
    refSub = ref(ref.Scenario == "case02_raw_upper_bound" & ref.Topology == name, :);
    maxDiffT = max(abs(sub.ShaftTorque_Nm - refSub.ShaftTorque_Nm));
    maxDiffP = max(abs(sub.ShaftPower_kW - refSub.ShaftPower_kW));
    row = table("case02_raw_unlimited", name, maxDiffT, maxDiffP, ...
        max(sub.ShaftTorque_Nm), max(sub.ShaftPower_kW), ...
        sub.ShaftTorque_Nm(sub.Speed_rpm == 10000), sub.ShaftTorque_Nm(sub.Speed_rpm == 15000), ...
        sub.ShaftTorque_Nm(sub.Speed_rpm == 18000), ...
        'VariableNames', {'Scenario', 'Topology', 'MaxTorqueDiffVsJS_Nm', ...
        'MaxPowerDiffVsJS_kW', 'PeakTorque_Nm', 'PeakPower_kW', ...
        'T10k_Nm', 'T15k_Nm', 'T18k_Nm'});
    checks = [checks; row]; %#ok<AGROW>
end
writetable(checks, fullfile(outDir, 'p12_matlab_crosscheck.csv'));
disp(checks);
assert(max(checks.MaxTorqueDiffVsJS_Nm) < 0.5, 'Unexpected MATLAB vs JS divergence.');

% 3. Recompute affected efficiency map under P12 uncapped DC input budget
%    (preserving historical case03_efficiency_map.csv untouched).
P_hot = P;
P_hot.Rs = P.Rs * (1 + 0.00393 * (100 - 20));
devices = study_devices();
D = devices(devices.Rating_V == 1200, :);
[nGrid, tGrid] = ndgrid(0:500:18000, -300:10:550);
rpm = nGrid(:);
torque = tGrid(:);
uncappedMap = table;
summaryEff = table;

for name = names
    M = study_machine(P_hot, name, 844, 1, "S1", "shared");
    state = dq_operating_points(M, rpm, 700, inf, M.PeakCopperCurrent, torque, "current", 1201);
    L = device_loss(M, D, state.LinePeak_A, 1, 7000, 2e-6);
    wm = state.Speed_rpm * pi / 30;
    shaft = state.ShaftPower_kW * 1e3;
    mech = M.B * wm.^2;
    dc = shaft + mech + state.Copper_W + L.Inverter_W;
    vd = M.R * state.Id_A - M.p * wm .* (M.Lq * state.Iq_A);
    vq = M.R * state.Iq_A + M.p * wm .* (M.Ld * state.Id_A + M.Flux);
    residual = 1.5 * (vd .* state.Id_A + vq .* state.Iq_A) - shaft - mech - state.Copper_W;
    allowed = state.Feasible & L.Tj_C <= 150 & ...
        state.LinePeak_A / sqrt(2) <= 0.8 * D.Continuous_A & ...
        state.LinePeak_A <= 0.8 * D.Pulse_A;
    eta = nan(height(state), 1);
    mot = allowed & shaft > 0 & dc > 0;
    reg = allowed & shaft < 0 & dc < 0;
    eta(mot) = 100 * shaft(mot) ./ dc(mot);
    eta(reg) = 100 * dc(reg) ./ shaft(reg);
    grp = [table(repmat(name, height(state), 1), rpm, torque, ...
        'VariableNames', {'Topology', 'RequestedRPM', 'RequestedTorque_Nm'}) ...
        state ...
        table(mech, L.Conduction_W, L.Deadtime_W, L.On_W, L.Off_W, L.Recovery_W, ...
        L.Gate_W, L.Aux_W, L.Tj_C, dc, residual, allowed, eta, ...
        'VariableNames', {'Viscous_W', 'Channel_W', 'Deadtime_W', 'TurnOn_W', ...
        'TurnOff_W', 'Recovery_W', 'Gate_W', 'Aux_W', 'TjEstimate_C', ...
        'PartialDC_W', 'DQEnergyResidual_W', 'EstimateFeasible', 'PartialEta_pct'})];
    uncappedMap = [uncappedMap; grp]; %#ok<AGROW>
    sRow = table(name, nnz(allowed), nnz(mot), max(shaft(allowed)) / 1e3, ...
        max(eta(mot)), mean(eta(mot), 'omitnan'), max(abs(residual(allowed))), ...
        'VariableNames', {'Topology', 'FeasiblePoints', 'MotoringPoints', ...
        'MaxFeasibleShaftPower_kW', 'PeakMotoringEta_pct', 'MeanMotoringEta_pct', ...
        'MaxDQResidual_W'});
    summaryEff = [summaryEff; sRow]; %#ok<AGROW>
end

% Common feasible domain across all four topologies (uncapped)
Ysub = uncappedMap(uncappedMap.Topology == "Y", :);
both = true(height(Ysub), 1);
for name = names
    pick = uncappedMap.Topology == name;
    both = both & uncappedMap.EstimateFeasible(pick) & isfinite(uncappedMap.PartialEta_pct(pick));
end
uncappedMap.CommonFeasible = false(height(uncappedMap), 1);
uncappedMap.DeltaEta_pp = nan(height(uncappedMap), 1);
for name = names
    pick = find(uncappedMap.Topology == name);
    uncappedMap.CommonFeasible(pick) = both;
    uncappedMap.DeltaEta_pp(pick(both)) = uncappedMap.PartialEta_pct(pick(both)) - Ysub.PartialEta_pct(both);
end
f = uncappedMap.EstimateFeasible;
assert(max(abs(uncappedMap.DQEnergyResidual_W(f))) < 1e-7);

writetable(uncappedMap, fullfile(outDir, 'p12_efficiency_map_uncapped.csv'));
writetable(summaryEff, fullfile(outDir, 'p12_efficiency_summary_uncapped.csv'));
fprintf('P12_EFF_UNCAPPED_OK %d rows, %d common feasible points (vs 1826 in 250kW-capped P7)\n', ...
    height(uncappedMap), nnz(both));
disp(summaryEff);

% 4. Regenerate P12 figures in R2026a using plot_four_topology
plot_four_topology(outDir);
fprintf('P12_MATLAB_VERIFY_COMPLETE\n');
end
