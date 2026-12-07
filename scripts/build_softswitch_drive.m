function model = build_softswitch_drive(model, hasBypass, P)
%BUILD_SOFTSWITCH_DRIVE Assemble a standalone Star <-> OEW dynamic soft-switch
%Simscape Electrical model reusing RM108 PMSM (openend) and detailed bridges.
if bdIsLoaded(model), close_system(model, 0); end
new_system(model);
ws = get_param(model, 'ModelWorkspace');
assignin(ws, 'P', P);

set_param(model, 'SolverType', 'Variable-step', 'Solver', 'ode23t', ...
    'MaxStep', 'P.Ts_sim', 'RelTol', '1e-4', 'AbsTol', '1e-7', ...
    'StopTime', 'P.t_stop', 'SaveOutput', 'off', 'SaveTime', 'off', ...
    'ReturnWorkspaceOutputs', 'on');

electrical = 'ee_lib/';
mechanical = 'fl_lib/Mechanical/';
controlledSource = 'fl_lib/Electrical/Electrical Sources/Controlled Voltage Source';
idealSwitch = 'fl_lib/Electrical/Electrical Elements/Switch';

%% 1. Main 844 V DC Source & Link
block([electrical 'Connectors & References/Electrical Reference'], 'DC_Reference', [90 210]);
block('nesl_utility/Solver Configuration', 'PhysicalSolver', [25 210]);
set_param(model, 'SimscapeLogType', 'none');
wire('DC_Reference/LConn1', 'PhysicalSolver/RConn1');

block(controlledSource, 'Battery', [90 100]);
block('nesl_utility/Simulink-PS Converter', 'BusCommand', [25 100], 'unit', 'V');
wire('BusCommand/RConn1', 'Battery/RConn1');
wire('Battery/RConn2', 'DC_Reference/LConn1');

block([electrical 'Passive/Resistor'], 'SourceResistance', [145 100], 'R', 'P.Rdc_ohm');
wire('Battery/LConn1', 'SourceResistance/LConn1');

block([electrical 'Passive/Capacitor'], 'DC_Link', [150 160], 'C', 'P.Cdc_F', ...
    'vc_specify', 'on', 'vc_priority', 'High', 'vc', 'P.Vdc', 'vc_unit', 'V');
wire('SourceResistance/RConn1', 'DC_Link/LConn1');
wire('Battery/RConn2', 'DC_Link/RConn1');

voltage('DCVoltage', 'SourceResistance/RConn1', 'Battery/RConn2', [155 215]);

%% 2. RM108 Open-End PMSM & Mechanical Shaft (100% reused from P0-P12)
block([electrical 'Electromechanical/Permanent Magnet/PMSM'], 'PMSM', [860 250], ...
    'nPolePairs', 'P.p', 'Rs', 'P.Rs', 'Ld', 'P.Ld', 'Lq', 'P.Lq', 'L0', 'P.L0', ...
    'pm_flux_linkage', 'P.psi_f', 'J', 'P.J', ...
    'stator_param', 'ee.enum.statorparam.LdLqL0', ...
    'pmflux_param', 'ee.enum.pmflux.fluxlinkage', ...
    'port_option', 'ee.enum.threePhasePort.expanded', ...
    'winding_type', 'ee.enum.electromech.statorconfiguration.openend', ...
    'machine_param', 'ee.enum.pmsm.parameterization.constant', ...
    'zero_sequence', 'ee.enum.park.zerosequence.include');

if P.start_rpm ~= 0
    set_param([model '/PMSM'], 'angular_velocity_specify', 'on', ...
        'angular_velocity', 'P.start_rpm', 'angular_velocity_unit', 'rpm', ...
        'angular_velocity_priority', 'High');
end
if isfinite(P.studyIqRef_A)
    set_param([model '/PMSM'], 'i_d_specify', 'on', 'i_d_priority', 'High', ...
        'i_d', 'P.studyIdRef_A', 'i_d_unit', 'A', ...
        'i_q_specify', 'on', 'i_q_priority', 'High', ...
        'i_q', 'P.studyIqRef_A', 'i_q_unit', 'A', ...
        'angular_position_specify', 'on', 'angular_position', '0', 'angular_position_unit', 'rad');
end

block([mechanical 'Rotational Elements/Mechanical Rotational Reference'], 'Case', [1090 425]);
block([mechanical 'Mechanical Sensors/Ideal Rotational Motion Sensor'], 'Encoder', [1015 290]);
block([mechanical 'Mechanical Sources/Ideal Torque Source'], 'Load', [1015 405]);
block([mechanical 'Rotational Elements/Rotational Damper'], 'ViscousDrag', [1015 470], 'D', 'P.B');
wire('PMSM/RConn2', 'Case/LConn1');
wire('PMSM/RConn1', 'Encoder/LConn1');
wire('Encoder/RConn1', 'Case/LConn1');
wire('PMSM/RConn1', 'Load/LConn1');
wire('Load/RConn2', 'Case/LConn1');
wire('PMSM/RConn1', 'ViscousDrag/RConn1');
wire('ViscousDrag/LConn1', 'Case/LConn1');
ps_out('Encoder/RConn2', 'Speed', 'rad/s', [1100 275]);
ps_out('Encoder/RConn3', 'Angle', 'rad', [1100 315]);

%% 3. Bridge 1 (INV1, permanently connected to main DC bus)
converterLibrary = [electrical 'Semiconductors & Converters/Converters/'];
current('BridgeCurrent1', 'SourceResistance/RConn1', [230 80]);
block([converterLibrary 'Converter (Three-Phase)'], 'Bridge1', [385 125], ...
    'port_option', 'ee.enum.threePhasePort.expanded', ...
    'fidelity_option', 'ee.enum.converters.fidelity.detailed', ...
    'device_type', '3', 'diode_param', '2', 'Rds', 'P.Ron_sw', 'Vth', '0.5');
block([converterLibrary 'Six-Pulse Gate Multiplexer'], 'BridgeGates1', [315 125]);
wire('BridgeGates1/RConn1', 'Bridge1/LConn1');
wire('BridgeCurrent1/RConn2', 'Bridge1/RConn1');
wire('Bridge1/RConn2', 'Battery/RConn2');

gateOrder = [1 4 2 5 3 6];
for inp = 1:6
    gate('BridgeGates1', gateOrder(inp), inp, [260 108 + 24*inp]);
end
for leg = 1:3
    x = 460 + 110*(leg - 1);
    pole = sprintf('Bridge1/LConn%d', 1 + leg);
    voltage(sprintf('Pole%d', leg), pole, 'DC_Reference/LConn1', [x+45 95]);
    current(sprintf('Phase%d', leg), pole, [x+85 140]);
    wire(sprintf('Phase%d/RConn2', leg), sprintf('PMSM/LConn%d', leg));
end

%% 4. Bridge 2 (INV2) with 2-Pole DC-Rail ZCS Isolation Switch (K_dc_P / K_dc_N)
% When K_dc is OPEN, Bridge2's DC link floats cleanly (zero-sequence open circuit -> i0 = 0).
% When K_dc is CLOSED, Bridge2 shares the main 844 V DC bus with Bridge1.
block(idealSwitch, 'K_dc_P', [210 310], 'R_closed', 'P.R_kdc', 'G_open', 'P.G_open', 'Threshold', '0.5');
block(idealSwitch, 'K_dc_N', [210 390], 'R_closed', 'P.R_kdc', 'G_open', 'P.G_open', 'Threshold', '0.5');
block('nesl_utility/Simulink-PS Converter', 'KdcCmdP', [145 335], 'unit', '1');
block('nesl_utility/Simulink-PS Converter', 'KdcCmdN', [145 415], 'unit', '1');
wire('KdcCmdP/RConn1', 'K_dc_P/RConn1');
wire('KdcCmdN/RConn1', 'K_dc_N/RConn1');
wire('SourceResistance/RConn1', 'K_dc_P/LConn1');
wire('Battery/RConn2', 'K_dc_N/LConn1');

current('BridgeCurrent2', 'K_dc_P/RConn2', [265 310]);

% Local Bridge2 DC capacitor (precharged to Vdc) & high-Z reference when floating
block([electrical 'Passive/Capacitor'], 'DC_Link2', [320 350], 'C', 'P.Cdc2_F', ...
    'vc_specify', 'on', 'vc_priority', 'High', 'vc', 'P.Vdc', 'vc_unit', 'V');
wire('BridgeCurrent2/RConn2', 'DC_Link2/LConn1');
wire('K_dc_N/RConn2', 'DC_Link2/RConn1');

block([electrical 'Passive/Resistor'], 'IsoRef2', [320 420], 'R', 'P.Riso2_ohm');
wire('K_dc_N/RConn2', 'IsoRef2/LConn1');
wire('DC_Reference/LConn1', 'IsoRef2/RConn1');

voltage('DCVoltage2', 'BridgeCurrent2/RConn2', 'K_dc_N/RConn2', [320 475]);

block([converterLibrary 'Converter (Three-Phase)'], 'Bridge2', [420 365], ...
    'port_option', 'ee.enum.threePhasePort.expanded', ...
    'fidelity_option', 'ee.enum.converters.fidelity.detailed', ...
    'device_type', '3', 'diode_param', '2', 'Rds', 'P.Ron_sw', 'Vth', '0.5');
block([converterLibrary 'Six-Pulse Gate Multiplexer'], 'BridgeGates2', [350 365]);
wire('BridgeGates2/RConn1', 'Bridge2/LConn1');
wire('BridgeCurrent2/RConn2', 'Bridge2/RConn1');
wire('Bridge2/RConn2', 'K_dc_N/RConn2');

for inp = 1:6
    gate('BridgeGates2', 6 + gateOrder(inp), inp, [260 348 + 24*inp]);
end
for leg = 1:3
    k = 3 + leg;
    x = 490 + 110*(leg - 1);
    pole = sprintf('Bridge2/LConn%d', 1 + leg);
    voltage(sprintf('Pole%d', k), pole, 'DC_Reference/LConn1', [x+45 335]);
    wire(pole, sprintf('PMSM/LConn%d', k));
end

%% 5. Phase 2 Mechanical Neutral Bypass (K_bypass_a/b/c + Contact Sensors)
if hasBypass
    % Common floating mechanical star neutral node referenced via 1 MOhm to INV2 floating rail
    % so open-contact recovery voltage reflects true contact stress rather than ground offset.
    block([electrical 'Passive/Resistor'], 'MechNeutralRef', [830 520], 'R', 'P.Riso2_ohm');
    wire('K_dc_N/RConn2', 'MechNeutralRef/RConn1');
    for leg = 1:3
        x = 640 + 65*(leg - 1);
        kName = sprintf('K_bypass_%d', leg);
        cmdName = sprintf('KbypassCmd%d', leg);
        curName = sprintf('BypassCur%d', leg);
        vltName = sprintf('BypassVolt%d', leg);
        block(idealSwitch, kName, [x 465], 'R_closed', 'P.R_bypass', 'G_open', 'P.G_open', 'Threshold', '0.5');
        block('nesl_utility/Simulink-PS Converter', cmdName, [x-30 500], 'unit', '1');
        wire([cmdName '/RConn1'], [kName '/RConn1']);
        current(curName, sprintf('Bridge2/LConn%d', 1 + leg), [x 420]);
        wire([curName '/RConn2'], [kName '/LConn1']);
        wire([kName '/RConn2'], 'MechNeutralRef/LConn1');
        voltage(vltName, [kName '/LConn1'], [kName '/RConn2'], [x+20 545]);
    end
end

%% 6. Scenario Profile & Unified Soft-Switch Control Architecture
block('simulink/Sources/Clock', 'Clock', [35 640]);
chart('Profile', scenario_code(), [115 620]);
set_rate('Profile', 'P.Ts_ctrl');
connect('Clock/1', 'Profile/1');
constant('Scenario', ['[P.n_ref_rpm P.ramp_s P.speed_step_s P.speed_after_rpm ' ...
    'P.T_ref_Nm P.load_step_s P.load_after_Nm P.Vdc P.bus_step_s P.bus_scale ' ...
    'P.start_rpm P.studyInitialTorque_Nm P.studyLoadRamp_s]'], [35 690]);
connect('Scenario/1', 'Profile/2');
connect('Profile/3', 'BusCommand/1');

block('simulink/Math Operations/Gain', 'OpposingTorque', [195 660], 'Gain', '-1');
block('nesl_utility/Simulink-PS Converter', 'LoadCommand', [265 660], 'unit', 'N*m');
connect('Profile/2', 'OpposingTorque/1');
connect('OpposingTorque/1', 'LoadCommand/1');
wire('LoadCommand/RConn1', 'Load/RConn1');

% Mux measured 3-phase winding currents
block('simulink/Signal Routing/Mux', 'PhaseCurrent', [250 740], 'Inputs', '3');
for leg = 1:3
    connect(sprintf('ReadPhase%d/1', leg), sprintf('PhaseCurrent/%d', leg));
end

% Causal 1-tick control delays
feedbacks = {'PhaseCurrent', 'Speed', 'Angle', 'ReadDCVoltage', 'ReadBridgeCurrent2'};
for k = 1:numel(feedbacks)
    nm = feedbacks{k};
    block('simulink/Discrete/Unit Delay', ['Sample' nm], [330 700 + 38*k], 'SampleTime', 'P.Ts_ctrl');
    connect([nm '/1'], ['Sample' nm '/1']);
end
set_param([model '/SampleSpeed'], 'InitialCondition', 'P.start_rpm*pi/30');
set_param([model '/SampleReadDCVoltage'], 'InitialCondition', 'P.Vdc');
if isfinite(P.studyIqRef_A)
    initIabc = '[1;-0.5;-0.5]*P.studyIdRef_A-[0;-sqrt(3)/2;sqrt(3)/2]*P.studyIqRef_A';
    set_param([model '/SamplePhaseCurrent'], 'InitialCondition', initIabc);
end

% Feedback delay of FOC diagnostics (teEst, vMag) into ModeDecision to break algebraic loop
block('simulink/Discrete/Unit Delay', 'SampleDiag', [330 910], 'SampleTime', 'P.Ts_ctrl', ...
    'InitialCondition', 'zeros(9,1)');
block('simulink/Signal Routing/Selector', 'SelTeEst', [410 900], 'InputPortWidth', '9', 'Indices', '7');
block('simulink/Signal Routing/Selector', 'SelVMag',  [410 935], 'InputPortWidth', '9', 'Indices', '5');
connect('SampleDiag/1', 'SelTeEst/1');
connect('SampleDiag/1', 'SelVMag/1');

% Module A: ModeDecision
chart('ModeDecision', fileread(which('softswitch_decision')), [480 885]);
set_rate('ModeDecision', 'P.Ts_ctrl');
constant('DecisionCfg', ['[P.autoDecision P.forceModeInit P.forceSwitchTime_s P.forceModeAfter ' ...
    'P.m_max P.vThreshUp P.vThreshDown P.minDwell_s P.alphaOEW P.Ts_ctrl]'], [390 985]);
connect('SampleSpeed/1', 'ModeDecision/1');
connect('SelTeEst/1', 'ModeDecision/2');
connect('SelVMag/1', 'ModeDecision/3');
connect('SampleReadDCVoltage/1', 'ModeDecision/4');
connect('Clock/1', 'ModeDecision/5');
connect('DecisionCfg/1', 'ModeDecision/6');

% Module B: TopologyFSM
chart('TopologyFSM', fileread(which('softswitch_fsm')), [600 885]);
set_rate('TopologyFSM', 'P.Ts_ctrl');
constant('FsmCfg', ['[P.hasMechBypass P.zcsPhaseMode P.Ts_ctrl P.tPreClamp_s P.tDcSync_s ' ...
    'P.tRamp_s P.iZcsThresh_A P.tZcsTimeout_s P.initState P.oewUseS1]'], [510 985]);
connect('ModeDecision/1', 'TopologyFSM/1');
connect('ModeDecision/2', 'TopologyFSM/2');
connect('SamplePhaseCurrent/1', 'TopologyFSM/3');
connect('SampleReadBridgeCurrent2/1', 'TopologyFSM/4');
connect('FsmCfg/1', 'TopologyFSM/5');

% Optional hard-bus clamp diagnostic override for K_dc
block('simulink/Math Operations/MinMax', 'KdcFinal', [700 940], 'Function', 'max', 'Inputs', '2');
constant('HardBusTest', 'P.hardBusClampTest', [640 975]);
connect('TopologyFSM/4', 'KdcFinal/1');
connect('HardBusTest/1', 'KdcFinal/2');
connect('KdcFinal/1', 'KdcCmdP/1');
connect('KdcFinal/1', 'KdcCmdN/1');

if hasBypass
    block('simulink/Signal Routing/Demux', 'BypassDemux', [700 985], 'Outputs', '3');
    connect('TopologyFSM/5', 'BypassDemux/1');
    for leg = 1:3
        connect(sprintf('BypassDemux/%d', leg), sprintf('KbypassCmd%d/1', leg));
    end
else
    block('simulink/Sinks/Terminator', 'UnusedBypass', [700 985]);
    connect('TopologyFSM/5', 'UnusedBypass/1');
end

% Module C: UnifiedFOC + Voltage Allocation
chart('UnifiedFOC', fileread(which('softswitch_control')), [560 660]);
set_rate('UnifiedFOC', 'P.Ts_ctrl');
constant('ControlCfg', ['[P.Ts_ctrl P.p P.Rs P.Ld P.Lq P.psi_f P.L0 P.I_max_pk ' ...
    'P.wc_i P.J P.B P.m_max P.w_speed P.angle_lead_cycles/P.fsw P.weaken_gain ' ...
    'P.studyIdRef_A P.studyIqRef_A P.mtpaEnable P.zeroCtrlGain]'], [460 800]);
connect('SamplePhaseCurrent/1', 'UnifiedFOC/1');
connect('SampleSpeed/1', 'UnifiedFOC/2');
connect('SampleAngle/1', 'UnifiedFOC/3');
connect('Profile/1', 'UnifiedFOC/4');
connect('Profile/2', 'UnifiedFOC/5');
connect('SampleReadDCVoltage/1', 'UnifiedFOC/6');
connect('TopologyFSM/2', 'UnifiedFOC/7');
connect('TopologyFSM/3', 'UnifiedFOC/8');
connect('KdcFinal/1', 'UnifiedFOC/9');
connect('ControlCfg/1', 'UnifiedFOC/10');
connect('UnifiedFOC/2', 'SampleDiag/1');

% Module D: Unified Dual-Bridge PWM
chart('UnifiedPWM', fileread(which('softswitch_pwm')), [720 660]);
set_rate('UnifiedPWM', 'P.Ts_sim');
constant('CarrierFreq', 'P.fsw', [630 780]);
constant('DeadTime', 'P.deadtime', [630 820]);
constant('SimStep', 'P.Ts_sim', [630 860]);
connect('UnifiedFOC/1', 'UnifiedPWM/1');
connect('Clock/1', 'UnifiedPWM/2');
connect('CarrierFreq/1', 'UnifiedPWM/3');
connect('DeadTime/1', 'UnifiedPWM/4');
connect('SimStep/1', 'UnifiedPWM/5');

block('simulink/Signal Routing/Demux', 'GateVector', [820 650], 'Outputs', '12');
connect('UnifiedPWM/1', 'GateVector/1');
for k = 1:12
    connect(sprintf('GateVector/%d', k), sprintf('Gate%d/1', k));
end

%% 7. Fixed-Rate Logging for Waveforms, Event Losses & Acceptance
signals = { ...
    'PhaseCurrent/1', 'iabc'; ...
    'Speed/1', 'wm'; ...
    'Angle/1', 'theta'; ...
    'UnifiedFOC/2', 'diag'; ...
    'UnifiedPWM/1', 'gates'; ...
    'Profile/1', 'speed_ref'; ...
    'Profile/2', 'load_ref'; ...
    'ReadDCVoltage/1', 'bus'; ...
    'ReadDCVoltage2/1', 'bus2'; ...
    'ReadBridgeCurrent1/1', 'idc1'; ...
    'ReadBridgeCurrent2/1', 'idc2'; ...
    'TopologyFSM/1', 'fsm_state'; ...
    'TopologyFSM/2', 'alpha'; ...
    'TopologyFSM/3', 'inv2_mode'; ...
    'KdcFinal/1', 'k_dc'; ...
    'ModeDecision/1', 'target_mode'; ...
    'ModeDecision/3', 'v_margin' ...
};
for k = 1:6
    signals(end+1, :) = {sprintf('ReadPole%d/1', k), sprintf('pole%d', k)}; %#ok<AGROW>
end
if hasBypass
    signals(end+1, :) = {'TopologyFSM/5', 'k_bypass'};
    for leg = 1:3
        signals(end+1, :) = {sprintf('ReadBypassCur%d/1', leg), sprintf('ibp%d', leg)}; %#ok<AGROW>
        signals(end+1, :) = {sprintf('ReadBypassVolt%d/1', leg), sprintf('vbp%d', leg)}; %#ok<AGROW>
    end
end

for k = 1:size(signals, 1)
    var = signals{k, 2};
    block('simulink/Sinks/To Workspace', ['Log_' var], [1220 40 + 34*k], ...
        'VariableName', var, 'SaveFormat', 'Timeseries', 'SampleTime', 'P.Ts_sim');
    connect(signals{k, 1}, ['Log_' var '/1']);
end

    function block(lib, name, xy, varargin)
        add_block(lib, [model '/' name], 'Position', [xy xy + [35 27]], varargin{:});
    end
    function wire(a, b)
        add_line(model, a, b, 'autorouting', 'on');
    end
    function connect(a, b)
        add_line(model, a, b, 'autorouting', 'on');
    end
    function constant(name, value, xy)
        block('simulink/Sources/Constant', name, xy, 'Value', value);
    end
    function chart(name, code, xy)
        block('simulink/User-Defined Functions/MATLAB Function', name, xy);
        rt = sfroot;
        ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', [model '/' name]);
        ch.Script = code;
    end
    function set_rate(name, rate)
        rt = sfroot;
        ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', [model '/' name]);
        ch.ChartUpdate = 'DISCRETE';
        ch.SampleTime = rate;
    end
    function ps_out(port, name, unit, xy)
        block('nesl_utility/PS-Simulink Converter', name, xy, 'unit', unit);
        wire(port, [name '/LConn1']);
    end
    function current(name, p, xy)
        block([electrical 'Sensors & Transducers/Current Sensor'], name, xy);
        wire(p, [name '/LConn1']);
        ps_out([name '/RConn1'], ['Read' name], 'A', xy + [42 -20]);
    end
    function voltage(name, p, n, xy)
        block([electrical 'Sensors & Transducers/Voltage Sensor'], name, xy);
        wire(p, [name '/LConn1']); wire(n, [name '/RConn2']);
        ps_out([name '/RConn1'], ['Read' name], 'V', xy + [42 -20]);
    end
    function gate(mux, index, port, xy)
        nm = sprintf('Gate%d', index);
        block('nesl_utility/Simulink-PS Converter', nm, xy, 'unit', 'V');
        wire([nm '/RConn1'], sprintf('%s/LConn%d', mux, port));
    end
end

function code = scenario_code()
code = sprintf([ ...
    'function [rpm,load,bus] = profile(t,c)\n' ...
    'rpm=c(11)+(c(1)-c(11))*min(t/max(c(2),eps),1);\n' ...
    'if t>=c(3), rpm=c(4); end\n' ...
    'load=c(12)+(c(5)-c(12))*min(t/max(c(13),eps),1); if t>=c(6), load=c(7); end\n' ...
    'bus=c(8); if t>=c(9), bus=bus*c(10); end\n' ...
    'end\n']);
end
