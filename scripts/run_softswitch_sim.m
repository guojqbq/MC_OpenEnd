function run_softswitch_sim(phase)
%RUN_SOFTSWITCH_SIM Execute real MATLAB/Simulink R2026a switching-level
%simulations for Phase 1 (P17 Electronic INV2 Clamping <-> OEW) and
%Phase 2 (P18 Mechanical Neutral Bypass ZCS/ZVS <-> OEW).
arguments
    phase (1,1) string = "all"
end
assert(any(phase == ["phase1", "phase2", "all"]));

root = fileparts(fileparts(mfilename('fullpath')));
outDir = fullfile(root, 'results', 'softswitch');
waveDir = fullfile(outDir, 'waveforms');
rawDir = fullfile(root, 'results', 'raw', 'softswitch');
if ~isfolder(outDir), mkdir(outDir); end
if ~isfolder(waveDir), mkdir(waveDir); end
if ~isfolder(rawDir), mkdir(rawDir); end

devices = study_devices();
D = devices(devices.Part == "CAB450M12XM3", :);

if phase == "phase1" || phase == "all"
    cases1 = build_phase1_cases();
    T1 = run_case_batch(cases1, false, D, waveDir, rawDir);
    writetable(T1, fullfile(outDir, 'p17_phase1_acceptance.csv'));
    fprintf('\n=== P17 PHASE 1 ACCEPTANCE SUMMARY ===\n');
    disp(T1(:, {'Case','Status','PreTorque_Nm','PostTorque_Nm','MaxTorqueDev_Nm','PeakPhaseI_A','PreI0RMS_A','PostI0RMS_A','PreInv2Sw_W','PostInv2Sw_W','PreInv2Cond_W','PostInv2Cond_W'}));
end

if phase == "phase2" || phase == "all"
    cases2 = build_phase2_cases();
    T2 = run_case_batch(cases2, true, D, waveDir, rawDir);
    writetable(T2, fullfile(outDir, 'p18_phase2_acceptance.csv'));
    fprintf('\n=== P18 PHASE 2 ACCEPTANCE SUMMARY ===\n');
    disp(T2(:, {'Case','Status','PreTorque_Nm','PostTorque_Nm','MaxTorqueDev_Nm','MaxBypassOpenI_A','MaxBypassOpenV_V','PreInv2Cond_W','PreBypass_W','PostInv2Cond_W'}));
end
end

function cases = build_phase1_cases()
% Helper to compute clean MTPA initial (Id, Iq) for fast settling
[id150, iq150] = mtpa_point(150);
[id140, iq140] = mtpa_point(140);
[id80,  iq80]  = mtpa_point(80);
[idm70, iqm70] = mtpa_point(-70);
[id50,  iq50]  = mtpa_point(50);

cases = { ...
    % 1. Electronic Star -> Open-End bumpless step (4000 rpm, 150 Nm)
    struct('id','p1_s2o_4000_150', 'desc','Electronic Star -> OEW (4000 rpm, 150 Nm)', ...
        'expect','BUMPLESS', 't_stop',0.12, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.05, 'forceModeAfter',2, ...
        'initState',2, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.025 0.048], 'transWin',[0.049 0.068], 'postWin',[0.085 0.118]), ...

    % 2. Open-End -> Electronic Star bumpless step (4000 rpm, 150 Nm)
    struct('id','p1_o2s_4000_150', 'desc','OEW -> Electronic Star (4000 rpm, 150 Nm)', ...
        'expect','BUMPLESS', 't_stop',0.12, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'autoDecision',0, 'forceModeInit',2, 'forceSwitchTime_s',0.05, 'forceModeAfter',1, ...
        'initState',7, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.025 0.048], 'transWin',[0.049 0.068], 'postWin',[0.085 0.118]), ...

    % 3. Auto mode decision: speed acceleration 3800 -> 7500 rpm @ 140 Nm (Star -> OEW)
    struct('id','p1_auto_accel_s2o', 'desc','Auto Decision Accel 3800->7500 rpm @ 140 Nm', ...
        'expect','AUTO_S2O', 't_stop',0.16, 'start_rpm',3800, 'n_ref_rpm',7500, 'ramp_s',0.10, ...
        'T_ref_Nm',140, 'studyInitialTorque_Nm',140, 'studyIdRef_A',id140, 'studyIqRef_A',iq140, ...
        'autoDecision',1, 'forceModeInit',1, 'initState',2, 'alphaOEW',0.5, 'tRamp_s',6e-3, ...
        'vThreshUp',0.90, 'vThreshDown',0.82, 'minDwell_s',0.015, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.010 0.025], 'transWin',[0.025 0.120], 'postWin',[0.130 0.158]), ...

    % 4. Auto mode decision: speed deceleration 7200 -> 3600 rpm @ 80 Nm (OEW -> Star)
    struct('id','p1_auto_decel_o2s', 'desc','Auto Decision Decel 7200->3600 rpm @ 80 Nm', ...
        'expect','AUTO_O2S', 't_stop',0.16, 'start_rpm',7200, 'n_ref_rpm',3600, 'ramp_s',0.10, ...
        'T_ref_Nm',80, 'studyInitialTorque_Nm',80, 'studyIdRef_A',id80, 'studyIqRef_A',iq80, ...
        'autoDecision',1, 'forceModeInit',2, 'initState',7, 'alphaOEW',0.5, 'tRamp_s',6e-3, ...
        'vThreshUp',0.90, 'vThreshDown',0.82, 'minDwell_s',0.015, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.010 0.025], 'transWin',[0.025 0.120], 'postWin',[0.130 0.158]), ...

    % 5. Regenerative braking transition (4500 rpm, -70 Nm, Star -> OEW)
    struct('id','p1_regen_s2o_4500_m70', 'desc','Regen Braking Star -> OEW (4500 rpm, -70 Nm)', ...
        'expect','BUMPLESS', 't_stop',0.12, 'start_rpm',4500, 'n_ref_rpm',4500, ...
        'T_ref_Nm',-70, 'studyInitialTorque_Nm',-70, 'studyIdRef_A',idm70, 'studyIqRef_A',iqm70, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.05, 'forceModeAfter',2, ...
        'initState',2, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.025 0.048], 'transWin',[0.049 0.068], 'postWin',[0.085 0.118]), ...

    % 6. 2 us Deadtime + S1 Paired Steady OEW Handoff (4000 rpm, 150 Nm)
    struct('id','p1_s2o_dead2us_s1', 'desc','Deadtime 2 us + S1 Paired Handoff (4000 rpm, 150 Nm)', ...
        'expect','BUMPLESS', 't_stop',0.12, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.05, 'forceModeAfter',2, ...
        'initState',2, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',2e-6, 'oewUseS1',1, ...
        'preWin',[0.025 0.048], 'transWin',[0.049 0.068], 'postWin',[0.085 0.118]), ...

    % 7. Diagnostic proof: hard-shared bus naive INV2 clamping causes i0 runaway
    struct('id','p1_hardbus_clamp_diag', 'desc','Diagnostic: Hard-Shared Bus Clamping i0 Runaway Proof', ...
        'expect','DIAG_FAULT', 't_stop',0.012, 'start_rpm',2000, 'n_ref_rpm',2000, ...
        'T_ref_Nm',50, 'studyInitialTorque_Nm',50, 'studyIdRef_A',id50, 'studyIqRef_A',iq50, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',1.0, 'forceModeAfter',1, ...
        'initState',2, 'hardBusClampTest',1, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.001 0.004], 'transWin',[0.001 0.012], 'postWin',[0.008 0.012]) ...
};
end

function cases = build_phase2_cases()
[id150, iq150] = mtpa_point(150);
[id300, iq300] = mtpa_point(300);

cases = { ...
    % 1. MechStar -> OEW with Phase-by-Phase Zero-Crossing ZCS Opening (4000 rpm, 150 Nm)
    struct('id','p2_s2o_zcs_4000_150', 'desc','MechStar -> OEW Phase-by-Phase ZCS (4000 rpm, 150 Nm)', ...
        'expect','ZCS_OPEN', 't_stop',0.13, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'hasMechBypass',1, 'zcsPhaseMode',1, 'iZcsThresh_A',8.0, 'tZcsTimeout_s',12e-3, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.045, 'forceModeAfter',2, ...
        'initState',1, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.020 0.043], 'transWin',[0.044 0.075], 'postWin',[0.095 0.128]), ...

    % 2. OEW -> MechStar with ZVS Contactor Closing & INV2 Gate Release (4000 rpm, 150 Nm)
    struct('id','p2_o2s_zvs_4000_150', 'desc','OEW -> MechStar ZVS Close & INV2 Release (4000 rpm, 150 Nm)', ...
        'expect','ZVS_CLOSE', 't_stop',0.13, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'hasMechBypass',1, 'zcsPhaseMode',1, 'iZcsThresh_A',8.0, ...
        'autoDecision',0, 'forceModeInit',2, 'forceSwitchTime_s',0.045, 'forceModeAfter',1, ...
        'initState',7, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.020 0.043], 'transWin',[0.044 0.075], 'postWin',[0.095 0.128]), ...

    % 3. MechStar -> OEW Simultaneous 3-Pole ZVS Clamped Opening (4000 rpm, 150 Nm)
    struct('id','p2_s2o_simul_zvs_4000_150', 'desc','MechStar -> OEW Simultaneous 3-Pole ZVS (4000 rpm, 150 Nm)', ...
        'expect','SIMUL_ZVS', 't_stop',0.12, 'start_rpm',4000, 'n_ref_rpm',4000, ...
        'T_ref_Nm',150, 'studyInitialTorque_Nm',150, 'studyIdRef_A',id150, 'studyIqRef_A',iq150, ...
        'hasMechBypass',1, 'zcsPhaseMode',0, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.045, 'forceModeAfter',2, ...
        'initState',1, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.020 0.043], 'transWin',[0.044 0.068], 'postWin',[0.088 0.118]), ...

    % 4. Heavy-Load MechStar -> OEW ZCS Transition (3500 rpm, 300 Nm)
    struct('id','p2_s2o_heavy_3500_300', 'desc','Heavy-Load MechStar -> OEW ZCS (3500 rpm, 300 Nm)', ...
        'expect','ZCS_OPEN', 't_stop',0.13, 'start_rpm',3500, 'n_ref_rpm',3500, ...
        'T_ref_Nm',300, 'studyInitialTorque_Nm',300, 'studyIdRef_A',id300, 'studyIqRef_A',iq300, ...
        'hasMechBypass',1, 'zcsPhaseMode',1, 'iZcsThresh_A',12.0, 'tZcsTimeout_s',14e-3, ...
        'autoDecision',0, 'forceModeInit',1, 'forceSwitchTime_s',0.045, 'forceModeAfter',2, ...
        'initState',1, 'alphaOEW',0.5, 'tRamp_s',6e-3, 'deadtime',0, 'oewUseS1',0, ...
        'preWin',[0.020 0.043], 'transWin',[0.044 0.075], 'postWin',[0.095 0.128]) ...
};
end

function [id, iq] = mtpa_point(T_req)
P = init_params();
M = study_machine(P, "Y", 844, 1, "S1", "shared");
if T_req == 0
    id = 0; iq = 0; return;
end
res = dq_operating_points(M, 3000, 700, inf, M.PeakCopperCurrent, T_req, "current", 1201);
id = res.Id_A;
iq = res.Iq_A;
end

function T = run_case_batch(cases, hasBypass, D, waveDir, rawDir)
T = table;
for idx = 1:numel(cases)
    C = cases{idx};
    fprintf('\n--- Running [%d/%d] %s (%s) ---\n', idx, numel(cases), C.id, C.desc);
    P = init_softswitch_params(C);
    P.hasMechBypass = double(hasBypass);
    mdl = ['ss_run_' C.id];
    tic;
    execStatus = "SIM_OK";
    errMsg = "";
    try
        build_softswitch_drive(mdl, hasBypass, P);
        out = sim(mdl);
        close_system(mdl, 0);
    catch ME
        if bdIsLoaded(mdl), close_system(mdl, 0); end
        execStatus = "SIM_ERROR";
        errMsg = string(ME.message);
        fprintf('ERROR in %s: %s\n', C.id, ME.message);
    end
    elapsed = toc;
    if execStatus ~= "SIM_OK"
        row = make_fail_row(C, hasBypass, execStatus, elapsed, errMsg);
        T = [T; row]; %#ok<AGROW>
        continue;
    end

    % Extract aligned signals
    t = out.wm.Time;
    speed_rpm = squeeze(double(out.wm.Data)) * 30 / pi;
    iabc = squeeze_mat(out.iabc.Data, numel(t));
    diagM = squeeze_mat(out.diag.Data, numel(t));
    gates = squeeze_mat(out.gates.Data, numel(t));
    bus = squeeze(double(out.bus.Data));
    bus2 = squeeze(double(out.bus2.Data));
    idc1 = squeeze(double(out.idc1.Data));
    idc2 = squeeze(double(out.idc2.Data));
    fsm = squeeze(double(out.fsm_state.Data));
    alpha = squeeze(double(out.alpha.Data));
    inv2m = squeeze(double(out.inv2_mode.Data));
    kdc = squeeze(double(out.k_dc.Data));
    tmode = squeeze(double(out.target_mode.Data));
    spRef = squeeze(double(out.speed_ref.Data));
    ldRef = squeeze(double(out.load_ref.Data));

    id_fb = diagM(:, 1); iq_fb = diagM(:, 2);
    te = 1.5 * P.p * (P.psi_f + (P.Ld - P.Lq) * id_fb) .* iq_fb;
    i0 = mean(iabc, 2);

    if hasBypass
        kbp = squeeze_mat(out.k_bypass.Data, numel(t));
        ibp = [squeeze(double(out.ibp1.Data)), squeeze(double(out.ibp2.Data)), squeeze(double(out.ibp3.Data))];
        vbp = [squeeze(double(out.vbp1.Data)), squeeze(double(out.vbp2.Data)), squeeze(double(out.vbp3.Data))];
    else
        kbp = zeros(numel(t), 3);
        ibp = zeros(numel(t), 3);
        vbp = zeros(numel(t), 3);
    end

    % Save raw MAT
    save(fullfile(rawDir, [C.id '.mat']), 'P', 'C', 't', 'speed_rpm', 'iabc', 'te', 'i0', ...
        'bus', 'bus2', 'idc1', 'idc2', 'fsm', 'alpha', 'inv2m', 'kdc', 'tmode', 'kbp', 'ibp', 'vbp', '-v7.3');

    % Export compact CSV waveform (~2000-3000 samples for clear plotting)
    decim = max(1, floor(numel(t) / 2500));
    keep = 1:decim:numel(t);
    wTab = table(t(keep)*1e3, speed_rpm(keep), spRef(keep), te(keep), ldRef(keep), ...
        id_fb(keep), iq_fb(keep), iabc(keep,1), iabc(keep,2), iabc(keep,3), i0(keep), ...
        bus(keep), bus2(keep), idc1(keep), idc2(keep), fsm(keep), alpha(keep), ...
        inv2m(keep), kdc(keep), tmode(keep), kbp(keep,1), kbp(keep,2), kbp(keep,3), ...
        ibp(keep,1), ibp(keep,2), ibp(keep,3), vbp(keep,1), vbp(keep,2), vbp(keep,3), ...
        'VariableNames', {'Time_ms','Speed_rpm','SpeedRef_rpm','Torque_Nm','LoadRef_Nm', ...
        'Id_A','Iq_A','Ia_A','Ib_A','Ic_A','I0_A','Bus1_V','Bus2_V','Idc1_A','Idc2_A', ...
        'FSMState','Alpha','Inv2Mode','Kdc','TargetMode','KbypA','KbypB','KbypC', ...
        'IbypA_A','IbypB_A','IbypC_A','VbypA_V','VbypB_V','VbypC_V'});
    writetable(wTab, fullfile(waveDir, [C.id '.csv']));

    % Compute window metrics
    preM   = (t >= C.preWin(1)) & (t <= C.preWin(2));
    transM = (t >= C.transWin(1)) & (t <= C.transWin(2));
    postM  = (t >= C.postWin(1)) & (t <= C.postWin(2));

    preSp = mean(speed_rpm(preM)); postSp = mean(speed_rpm(postM));
    preTq = mean(te(preM));        postTq = mean(te(postM));
    refTq = C.T_ref_Nm;
    maxTqDev = max(abs(te(transM) - refTq));
    if any(string(C.expect) == ["AUTO_S2O", "AUTO_O2S"])
        % During speed ramp, motor accelerates/decelerates J*dw/dt; measure deviation from smooth demand
        % around the actual FSM transition window (fsm == 5,6,8,9)
        swIdx = (fsm == 5 | fsm == 6 | fsm == 8 | fsm == 9);
        if any(swIdx)
            teSmooth = movmean(te, round(2e-3 / P.Ts_sim));
            maxTqDev = max(abs(te(swIdx) - teSmooth(swIdx)));
        end
    end
    peakI = max(abs(iabc(transM, :)), [], 'all');
    preI0 = rms(i0(preM));
    postI0 = rms(i0(postM));
    peakI0 = max(abs(i0(transM)));

    % K_dc switching current (at edge where kdc changes)
    dkdc = find(diff(kdc > 0.5) ~= 0);
    kdcSwI = 0;
    if ~isempty(dkdc)
        % Check Bridge2 DC current just before opening or just after closing
        kdcSwI = max(abs(idc2(max(1, dkdc - 5):min(numel(t), dkdc + 5))));
    end

    % Bypass contact opening current & voltage (Phase 2)
    maxBpOpenI = 0; maxBpOpenV = 0; maxBpCloseV = 0;
    if hasBypass
        for ph = 1:3
            opIdx = find(diff(kbp(:, ph) > 0.5) < 0);
            clIdx = find(diff(kbp(:, ph) > 0.5) > 0);
            if ~isempty(opIdx)
                % Current just BEFORE contact opens (opIdx) and voltage right AFTER (opIdx+1..opIdx+3)
                maxBpOpenI = max(maxBpOpenI, max(abs(ibp(max(1, opIdx - 1), ph))));
                maxBpOpenV = max(maxBpOpenV, max(abs(vbp(min(numel(t), opIdx + 2), ph))));
            end
            if ~isempty(clIdx)
                maxBpCloseV = max(maxBpCloseV, max(abs(vbp(max(1, clIdx - 1), ph))));
            end
        end
    end

    % Gate-edge switching & conduction loss directly from Simscape waveforms!
    Lpre  = simscape_event_losses(t, preM,  gates, iabc, bus, bus2, inv2m, ibp, P.R_bypass, D);
    Lpost = simscape_event_losses(t, postM, gates, iabc, bus, bus2, inv2m, ibp, P.R_bypass, D);

    % Evaluate strict engineering acceptance criteria
    initFsm = fsm(find(preM, 1, 'last'));
    finFsm  = fsm(find(postM, 1, 'last'));
    status = evaluate_acceptance(C, preSp, postSp, preTq, postTq, maxTqDev, peakI, ...
        preI0, postI0, peakI0, maxBpOpenI, maxBpOpenV, maxBpCloseV, initFsm, finFsm, Lpre, Lpost);

    fprintf('  -> %s | elapsed %.1fs | FSM %d->%d | Tq %.1f->%.1f (dev %.2f Nm) | I0 %.2f->%.2f A (pk %.1f A) | Inv2Sw %.1f->%.1f W | BpOpenI=%.2f A, V=%.2f V\n', ...
        status, elapsed, initFsm, finFsm, preTq, postTq, maxTqDev, preI0, postI0, peakI0, ...
        Lpre.Sw2_W, Lpost.Sw2_W, maxBpOpenI, maxBpOpenV);

    row = table(string(C.id), string(C.desc), string(C.expect), status, elapsed, ...
        initFsm, finFsm, preSp, postSp, preTq, postTq, maxTqDev, peakI, ...
        preI0, postI0, peakI0, kdcSwI, maxBpOpenI, maxBpOpenV, maxBpCloseV, ...
        Lpre.Sw1_W, Lpre.Sw2_W, Lpre.Cond1_W, Lpre.Cond2_W, Lpre.Bypass_W, ...
        Lpost.Sw1_W, Lpost.Sw2_W, Lpost.Cond1_W, Lpost.Cond2_W, Lpost.Bypass_W, ...
        'VariableNames', {'Case','Description','ExpectType','Status','Elapsed_s', ...
        'InitFSM','FinalFSM','PreSpeed_rpm','PostSpeed_rpm','PreTorque_Nm','PostTorque_Nm', ...
        'MaxTorqueDev_Nm','PeakPhaseI_A','PreI0RMS_A','PostI0RMS_A','PeakI0_A', ...
        'KdcSwitchI_A','MaxBypassOpenI_A','MaxBypassOpenV_V','MaxBypassCloseV_V', ...
        'PreInv1Sw_W','PreInv2Sw_W','PreInv1Cond_W','PreInv2Cond_W','PreBypass_W', ...
        'PostInv1Sw_W','PostInv2Sw_W','PostInv1Cond_W','PostInv2Cond_W','PostBypass_W'});
    T = [T; row]; %#ok<AGROW>
end
end

function L = simscape_event_losses(t, mask, gates, iabc, bus1, bus2, inv2m, ibp, R_bp, D)
dt = t(find(mask, 1, 'last')) - t(find(mask, 1, 'first'));
g = gates(mask, :);
i1 = iabc(mask, :);
i2 = -i1; % INV2 pole currents equal -iabc when bypass open
v1 = bus1(mask);
v2 = bus2(mask);
m2 = inv2m(mask);
ib = ibp(mask, :);

% INV1 legs: gates 1:3 high, 4:6 low
[L.Sw1_W, L.Cond1_W] = bridge_sim_loss(g(:, 1:3), g(:, 4:6), i1, v1, dt, D);
% INV2 legs: gates 7:9 high, 10:12 low; when inv2m==0 (OFF), INV2 carries 0 current!
i2_active = i2 - (-ib); % Exact current entering Bridge2 poles (KCL: i_bridge2 = -i_winding - i_bypass)
% Wait: BypassCur sensor is in series from Bridge2/pole to K_bypass -> MechNeutral.
% Since PMSM/LConn4..6 connects to Bridge2/pole, i_into_bridge2 = i_winding - i_bypass!
i2_eff = i1 - ib;
i2_eff(m2 < 0.5, :) = 0; % Gated OFF (high-Z)
[L.Sw2_W, L.Cond2_W] = bridge_sim_loss(g(:, 7:9), g(:, 10:12), i2_eff, v2, dt, D);
L.Bypass_W = mean(sum(R_bp * ib.^2, 2));
end

function [Psw, Pcond] = bridge_sim_loss(gH, gL, iLeg, vBus, dt, D)
high = gH > 0.5;
low  = gL > 0.5;
dh = diff(double(high));
dl = diff(double(low));
rise = (dh > 0 & iLeg(2:end, :) > 0) | (dl > 0 & iLeg(2:end, :) < 0);
fall = (dh < 0 & iLeg(1:end-1, :) > 0) | (dl < 0 & iLeg(1:end-1, :) < 0);
[eOn, ~, eRec] = switching_energy(D, iLeg(2:end, :), vBus(2:end));
[~, eOff] = switching_energy(D, iLeg(1:end-1, :), vBus(1:end-1));
eRec(isnan(eRec)) = 0;
blank = ~high & ~low;
rec = rise & blank(1:end-1, :);
Psw = (sum(eOn(rise)) + sum(eOff(fall)) + sum(eRec(rec))) / max(dt, 1e-6);
R125 = interp1([25 D.RdsHigh_C], [D.Rds25_Ohm D.RdsHigh_Ohm], 125);
Pcond = mean(sum(R125 * (iLeg.^2) .* (~blank), 2));
end

function st = evaluate_acceptance(C, preSp, postSp, preTq, postTq, maxTqDev, peakI, ...
        preI0, postI0, peakI0, maxBpOpenI, maxBpOpenV, maxBpCloseV, initFsm, finFsm, Lpre, Lpost)
expT = string(C.expect);
if expT == "DIAG_FAULT"
    if peakI0 > 100
        st = "DIAG_CONFIRMED";
    else
        st = "DIAG_UNEXPECTED";
    end
    return;
end
tqTol = max(12, 0.12 * abs(C.T_ref_Nm));
ok = (peakI < 735.4) && (abs(postTq - C.T_ref_Nm) < max(5, 0.05 * abs(C.T_ref_Nm)));
if expT == "BUMPLESS"
    ok = ok && (maxTqDev < tqTol) && (abs(postSp - C.n_ref_rpm) < 50) && (postI0 < 12) && (initFsm ~= finFsm);
elseif expT == "AUTO_S2O"
    ok = ok && (initFsm == 2) && (finFsm == 7) && (abs(postSp - C.n_ref_rpm) < 120) && (postI0 < 15);
elseif expT == "AUTO_O2S"
    ok = ok && (initFsm == 7) && (finFsm == 2) && (abs(postSp - C.n_ref_rpm) < 120) && (postI0 < 0.5) && (Lpost.Sw2_W < 1);
elseif expT == "ZCS_OPEN"
    ok = ok && (initFsm == 1) && (finFsm == 7) && (maxBpOpenI < C.iZcsThresh_A + 5) && (maxBpOpenV < 5.0) && (maxTqDev < tqTol) && (Lpre.Sw2_W < 1) && (Lpre.Cond2_W < 1);
elseif expT == "ZVS_CLOSE"
    ok = ok && (initFsm == 7) && (finFsm == 1) && (maxBpCloseV < 5.0) && (maxTqDev < tqTol) && (Lpost.Sw2_W < 1) && (Lpost.Cond2_W < 1);
elseif expT == "SIMUL_ZVS"
    ok = ok && (initFsm == 1) && (finFsm == 7) && (maxBpOpenV < 5.0) && (maxTqDev < tqTol);
end
if ok, st = "PASS"; else, st = "CHECK"; end
end

function M = squeeze_mat(raw, nT)
x = squeeze(double(raw));
if size(x, 1) ~= nT, x = x.'; end
M = x;
end

function row = make_fail_row(C, ~, execStatus, elapsed, ~)
row = table(string(C.id), string(C.desc), string(C.expect), execStatus, elapsed, ...
    NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, ...
    NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, NaN, ...
    'VariableNames', {'Case','Description','ExpectType','Status','Elapsed_s', ...
    'InitFSM','FinalFSM','PreSpeed_rpm','PostSpeed_rpm','PreTorque_Nm','PostTorque_Nm', ...
    'MaxTorqueDev_Nm','PeakPhaseI_A','PreI0RMS_A','PostI0RMS_A','PeakI0_A', ...
    'KdcSwitchI_A','MaxBypassOpenI_A','MaxBypassOpenV_V','MaxBypassCloseV_V', ...
    'PreInv1Sw_W','PreInv2Sw_W','PreInv1Cond_W','PreInv2Cond_W','PreBypass_W', ...
    'PostInv1Sw_W','PostInv2Sw_W','PostInv1Cond_W','PostInv2Cond_W','PostBypass_W'});
end
