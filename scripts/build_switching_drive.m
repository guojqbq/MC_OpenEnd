function model = build_switching_drive(model,topology,P)
%BUILD_SWITCHING_DRIVE Create one fixed, independent Simscape drive.
assert(ismember(topology,1:4));
if bdIsLoaded(model), close_system(model,0); end
new_system(model);
ws = get_param(model,'ModelWorkspace');
assignin(ws,'P',P);
set_param(model,'SolverType','Variable-step','Solver','ode23t', ...
    'MaxStep','P.Ts_sim','RelTol','1e-4','AbsTol','1e-7', ...
    'StopTime','P.t_stop','SaveOutput','off','SaveTime','off', ...
    'ReturnWorkspaceOutputs','on');
openEnd = topology==2;
adaptive = openEnd && P.mode==3;
bypass = adaptive && isfield(P,'bypassRequest');
if adaptive
    assert(P.supply==1,'Dynamic allocation uses a common DC link.');
    assert(isfield(P,'starOewSchedule'),'Provide the time, request, alpha and star permit schedule.');
end
dual = topology==3;
delta = topology==4;
bridges = 1+double(openEnd || dual);
phases = 3+3*dual;
electrical = 'ee_lib/';
mechanical = 'fl_lib/Mechanical/';

block([electrical 'Connectors & References/Electrical Reference'],'DC_Reference',[90 205]);
block('nesl_utility/Solver Configuration','PhysicalSolver',[30 205]);
set_param(model,'SimscapeLogType','none');
wire('DC_Reference/LConn1','PhysicalSolver/RConn1');
controlledSource = 'fl_lib/Electrical/Electrical Sources/Controlled Voltage Source';
block(controlledSource,'Battery',[90 100]);
block('nesl_utility/Simulink-PS Converter','BusCommand',[30 100],'unit','V');
wire('BusCommand/RConn1','Battery/RConn1');
wire('Battery/RConn2','DC_Reference/LConn1');
source_resistance('Battery','SourceResistance',[145 100]);
cap('DC_Link','SourceResistance/RConn1','Battery/RConn2',[150 155]);
if isfinite(P.studyIqRef_A)
    set_param([model '/DC_Link'],'vc_specify','on','vc_priority','High','vc','P.Vdc','vc_unit','V');
end
voltage('DCVoltage','SourceResistance/RConn1','Battery/RConn2',[155 205]);

% Physical phase configuration and mechanical coupling.
common = {'nPolePairs','P.p','L0','P.L0', ...
    'pm_flux_linkage','P.psi_f','J','P.J', ...
    'stator_param','ee.enum.statorparam.LdLqL0','pmflux_param','ee.enum.pmflux.fluxlinkage'};
if dual
    block([electrical 'Electromechanical/Permanent Magnet/PMSM (Six-Phase)'], ...
        'PMSM',[820 245],common{:},'Rs','P.RsSix','Ld','2*P.Ld','Lq','2*P.Lq', ...
        'zero_sequence','ee.enum.park.zerosequence.include');
else
    winding = 'wye';
    if openEnd || delta, winding = 'openend'; end
    block([electrical 'Electromechanical/Permanent Magnet/PMSM'],'PMSM', ...
        [820 245],common{:},'Rs','P.Rs','Ld','P.Ld','Lq','P.Lq', ...
        'port_option','ee.enum.threePhasePort.expanded', ...
        'winding_type',['ee.enum.electromech.statorconfiguration.' winding], ...
        'machine_param','ee.enum.pmsm.parameterization.constant', ...
        'zero_sequence','ee.enum.park.zerosequence.include');
end
if P.start_rpm~=0
    set_param([model '/PMSM'],'angular_velocity_specify','on', ...
        'angular_velocity','P.start_rpm','angular_velocity_unit','rpm', ...
        'angular_velocity_priority','High');
end
if isfinite(P.studyIqRef_A)
    axisD='i_d'; axisQ='i_q'; scale='1';
    if dual, axisD='i_ds'; axisQ='i_qs'; scale='0.5'; end
    motor=[model '/PMSM'];
    set_param(motor,[axisD '_specify'],'on',[axisD '_priority'],'High',axisD,[scale '*P.studyIdRef_A'], ...
        [axisD '_unit'],'A',[axisQ '_specify'],'on',[axisQ '_priority'],'High',axisQ,[scale '*P.studyIqRef_A'], ...
        [axisQ '_unit'],'A','angular_position_specify','on','angular_position','0','angular_position_unit','rad');
end
if dual
    for k = 1:2
        name = sprintf('Split%d',k);
        block([electrical 'Connectors & References/Phase Splitter'],name,[750 180+90*k]);
        wire([name '/LConn1'],sprintf('PMSM/LConn%d',k));
        neutral(sprintf('StarPoint%d',k),sprintf('PMSM/LConn%d',2+k),[825+70*(k-1) 370]);
    end
elseif ~openEnd && ~delta
    neutral('StarPoint1','PMSM/LConn4',[825 370]);
end
block([mechanical 'Rotational Elements/Mechanical Rotational Reference'], ...
    'Case',[1050 425]);
block([mechanical 'Mechanical Sensors/Ideal Rotational Motion Sensor'], ...
    'Encoder',[975 290]);
block([mechanical 'Mechanical Sources/Ideal Torque Source'],'Load',[975 405]);
block([mechanical 'Rotational Elements/Rotational Damper'],'ViscousDrag',[975 470], ...
    'D','P.B');
wire('PMSM/RConn2','Case/LConn1');
wire('PMSM/RConn1','Encoder/LConn1');
wire('Encoder/RConn1','Case/LConn1');
wire('PMSM/RConn1','Load/LConn1');
wire('Load/RConn2','Case/LConn1');
wire('PMSM/RConn1','ViscousDrag/RConn1');
wire('ViscousDrag/LConn1','Case/LConn1');
ps_out('Encoder/RConn2','Speed','rad/s',[1060 275]);
ps_out('Encoder/RConn3','Angle','rad',[1060 315]);

% A second isolated source is assembled only for a distinct study model.
separate = bridges==2 && P.supply~=1;
if separate
    block(controlledSource,'IsolatedBattery',[90 345]);
    block('nesl_utility/Simulink-PS Converter','IsoBusCommand',[25 345],'unit','V');
    wire('IsoBusCommand/RConn1','IsolatedBattery/RConn1');
    source_resistance('IsolatedBattery','IsoSourceResistance',[145 305]);
    cap('IsoLink','IsoSourceResistance/RConn1','IsolatedBattery/RConn2',[155 345]);
    neutral('IsolationReference','IsolatedBattery/RConn2',[155 400]);
    voltage('IsoVoltage','IsoSourceResistance/RConn1','IsolatedBattery/RConn2',[155 455]);
end

% Use the same detailed switching bridge and gate multiplexer as Star v0.3.
converterLibrary=[electrical 'Semiconductors & Converters/Converters/'];
for bridge = 1:bridges
    railP = 'SourceResistance/RConn1'; railN = 'Battery/RConn2';
    if bridge==2 && separate
        railP = 'IsoSourceResistance/RConn1'; railN = 'IsolatedBattery/RConn2';
    end
    idc = sprintf('BridgeCurrent%d',bridge);
    current(idc,railP,[230 80+240*(bridge-1)]);
    converter = sprintf('Bridge%d',bridge);
    gateMux = sprintf('BridgeGates%d',bridge);
    y = 80+240*(bridge-1);
    block([converterLibrary 'Converter (Three-Phase)'],converter,[385 y+45], ...
        'port_option','ee.enum.threePhasePort.expanded', ...
        'fidelity_option','ee.enum.converters.fidelity.detailed', ...
        'device_type','3','diode_param','2','Rds','P.Ron_sw','Vth','0.5');
    block([converterLibrary 'Six-Pulse Gate Multiplexer'],gateMux,[315 y+45]);
    wire([gateMux '/RConn1'],[converter '/LConn1']);
    wire([idc '/RConn2'],[converter '/RConn1']);
    wire([converter '/RConn2'],railN);
    % Multiplexer inputs are A-high, A-low, B-high, B-low, C-high, C-low.
    % The controller groups each bridge's three high and three low states.
    gateOrder = [1 4 2 5 3 6];
    for input=1:6
        k=6*(bridge-1)+gateOrder(input);
        gate(gateMux,k,input,[260 y+28+24*input]);
    end
    for leg = 1:3
        k = 3*(bridge-1)+leg;
        x = 450+107*(leg-1);
        pole=sprintf('%s/LConn%d',converter,1+leg);
        if P.Cs_F>0
            cap(sprintf('Snubber%d',k),pole,railN,[x+45 y+105],'P.Cs_F');
        end
        voltage(sprintf('Pole%d',k),pole,'DC_Reference/LConn1',[x+45 y+15]);
        mport = leg;
        if bridge==2, mport = leg+3; end
        pin = sprintf('PMSM/LConn%d',mport);
        if dual, pin = sprintf('Split%d/RConn%d',bridge,leg); end
        if delta
            line = sprintf('Line%d',leg);
            name = sprintf('Phase%d',leg);
            current(line,pole,[x+30 y+60]);
            node=[line '/RConn2'];
            current(name,node,[x+85 y+60]);
            wire([name '/RConn2'],pin);
            returnPin=sprintf('PMSM/LConn%d',3+mod(leg+1,3)+1);
            if P.deltaTriplenFlux_Wb~=0
                % Equal series EMF in all winding branches. This is a
                % zero-sequence electrical injection, not a torque model.
                emf=sprintf('DeltaEMF%d',leg);
                signal=sprintf('DeltaEMFCommand%d',leg);
                block(controlledSource,emf,[x+36 y+152]);
                block('nesl_utility/Simulink-PS Converter',signal,[x+10 y+182],'unit','V');
                wire([signal '/RConn1'],[emf '/RConn1']);
                wire([emf '/LConn1'],node);
                wire([emf '/RConn2'],returnPin);
            else
                wire(node,returnPin);
            end
        elseif openEnd && bridge==2
            wire(pole,pin);
        else
            name = sprintf('Phase%d',k);
            current(name,pole,[x+85 y+60]);
            wire([name '/RConn2'],pin);
        end
    end
end
if dual
    voltage('Neutral1','PMSM/LConn3','DC_Reference/LConn1',[890 405]);
    voltage('Neutral2','PMSM/LConn4','DC_Reference/LConn1',[890 465]);
elseif ~openEnd && ~delta
    voltage('Neutral1','PMSM/LConn4','DC_Reference/LConn1',[890 405]);
end

% Scenario and FOC signals. The current/angle samples are delayed one
% control tick, making the measurement-to-switch path explicitly causal.
block('simulink/Sources/Clock','Clock',[35 600]);
chart('Profile',scenario_code(),[115 580]);
set_rate('Profile','P.Ts_ctrl');
connect('Clock/1','Profile/1');
constant('Scenario','[P.n_ref_rpm P.ramp_s P.speed_step_s P.speed_after_rpm P.T_ref_Nm P.load_step_s P.load_after_Nm P.Vdc P.bus_step_s P.bus_scale P.supply P.start_rpm P.studyInitialTorque_Nm P.studyLoadRamp_s]',[35 650]);
connect('Scenario/1','Profile/2');
block('simulink/Math Operations/Gain','BusProfile',[195 585],'Gain','1');
connect('Profile/3','BusProfile/1');
connect('BusProfile/1','BusCommand/1');
if separate, connect('Profile/3','IsoBusCommand/1'); end
block('simulink/Math Operations/Gain','OpposingTorque',[195 640],'Gain','-1');
block('nesl_utility/Simulink-PS Converter','LoadCommand',[265 640],'unit','N*m');
connect('Profile/2','OpposingTorque/1');
connect('OpposingTorque/1','LoadCommand/1');
wire('LoadCommand/RConn1','Load/RConn1');
if delta && P.deltaTriplenFlux_Wb~=0
    chart('TriplenEMF',sprintf(['function e = triplen(w,theta,c)\n' ...
        'e = -3*c(1)*c(2)*w*sin(3*c(1)*theta);\nend\n']),[250 520]);
    set_rate('TriplenEMF','P.Ts_sim');
    constant('TriplenSettings','[P.p P.deltaTriplenFlux_Wb]',[150 520]);
    connect('Speed/1','TriplenEMF/1');
    connect('Angle/1','TriplenEMF/2');
    connect('TriplenSettings/1','TriplenEMF/3');
    for k=1:3, connect('TriplenEMF/1',sprintf('DeltaEMFCommand%d/1',k)); end
end

constant('Zero','0',[150 730]);
block('simulink/Signal Routing/Mux','PhaseCurrent',[275 730],'Inputs','6');
for k=1:6
    source='Zero/1';
    if k<=phases, source=sprintf('ReadPhase%d/1',k); end
    connect(source,sprintf('PhaseCurrent/%d',k));
end
if bypass
    [contactCurrent,contactVoltage]=build_bypass_network();
end
code=fileread(which('drive_control'));
if adaptive, code=[code newline fileread(which('star_oew_duties'))]; end
chart('FOC',code,[445 630]);
set_rate('FOC','P.Ts_ctrl');
feedbacks = {'PhaseCurrent','Speed','Angle','ReadDCVoltage'};
for k = 1:numel(feedbacks)
    name=feedbacks{k};
    block('simulink/Discrete/Unit Delay',['Sample' name],[355 675+35*k], ...
        'SampleTime','P.Ts_ctrl');
    connect([name '/1'],['Sample' name '/1']);
end
set_param([model '/SampleSpeed'],'InitialCondition','P.start_rpm*pi/30');
if P.start_rpm~=0
    set_param([model '/SampleReadDCVoltage'],'InitialCondition','P.Vdc');
end
if isfinite(P.studyIqRef_A)
    group1='[1;-0.5;-0.5]*P.studyIdRef_A-[0;-sqrt(3)/2;sqrt(3)/2]*P.studyIqRef_A';
    group2='zeros(3,1)';
    if dual
        group1=['0.5*(' group1 ')'];
        group2='0.5*(cos([-pi/6;-5*pi/6;pi/2])*P.studyIdRef_A-sin([-pi/6;-5*pi/6;pi/2])*P.studyIqRef_A)';
    end
    set_param([model '/SamplePhaseCurrent'],'InitialCondition',['[' group1 ';' group2 ']']);
end
connect('SamplePhaseCurrent/1','FOC/1');
connect('SampleSpeed/1','FOC/2');
connect('SampleAngle/1','FOC/3');
connect('Profile/1','FOC/4');
connect('Profile/2','FOC/5');
connect('SampleReadDCVoltage/1','FOC/6');
controlPeriod='P.Ts_ctrl';
if adaptive, controlPeriod='P.Tpwm'; end
constant('ControlSettings',sprintf(['[%d P.mode %s P.p P.Rs P.Ld P.Lq P.psi_f ' ...
    'P.L0 P.I_max_pk P.wc_i P.J P.B pi/6 P.m_max P.w_speed P.angle_lead_cycles/P.fsw P.weaken_gain P.studyIdRef_A P.studyIqRef_A ' ...
    'ceil(P.deadtime/P.Ts_sim)*P.Ts_sim P.starOewDeadtimeCompGain]'], ...
    topology,controlPeriod),[355 835]);
connect('ControlSettings/1','FOC/7');
if adaptive
    block('simulink/Sources/From Workspace','TopologyRequest',[115 920], ...
        'VariableName','P.starOewSchedule','Interpolate','off', ...
        'OutputAfterFinalValue','Holding final value','SampleTime','P.Tpwm');
    block('simulink/Signal Routing/Demux','TopologyInputs',[245 900],'Outputs','3');
    connect('TopologyRequest/1','TopologyInputs/1');
    chart('TopologySupervisor',fileread(which('star_oew_supervisor')),[350 960]);
    set_rate('TopologySupervisor','P.Tpwm');
    constant('TopologySettings','[P.Tpwm P.starOewRamp_s P.starOewDwell_s P.starOewInitialOpen]',[245 970]);
    for k=1:3
        connect(sprintf('TopologyInputs/%d',k),sprintf('TopologySupervisor/%d',k));
    end
    connect('TopologySettings/1','TopologySupervisor/4');
    connect('TopologySupervisor/1','FOC/8');
    set_rate('FOC','P.Tpwm');
    for k=1:numel(feedbacks)
        set_param([model '/Sample' feedbacks{k}],'SampleTime','P.Tpwm');
    end
else
    constant('VoltageDistribution','[0.5;0;3]',[355 870]);
    connect('VoltageDistribution/1','FOC/8');
end

chart('PWM',fileread(which('drive_pwm')),[575 620]);
set_rate('PWM','P.Ts_sim');
connect('FOC/1','PWM/1');
connect('Clock/1','PWM/2');
constant('CarrierFrequency','P.fsw',[455 800]);
constant('DeadTime','P.deadtime',[455 845]);
constant('PairedStates',sprintf('%d && (P.mode==1 || P.mode==2)',openEnd),[455 890]);
constant('SwitchingStep','P.Ts_sim',[455 935]);
connect('CarrierFrequency/1','PWM/3');
connect('DeadTime/1','PWM/4');
connect('PairedStates/1','PWM/5');
connect('SwitchingStep/1','PWM/6');
block('simulink/Signal Routing/Demux','GateVector',[670 590],'Outputs','12');
gateSignal='PWM/1';
if bypass
    chart('BypassGates',sprintf(['function g=interlock(pwm,permission,state)\n' ...
        'g=pwm;\nif ~permission, g(7:12)=0; end\n' ...
        'if state==1 || state==3, g(1:6)=0; end\nend\n']),[630 740]);
    set_rate('BypassGates','P.Ts_sim');
    connect('PWM/1','BypassGates/1');
    connect('ContactPermission/2','BypassGates/2');
    connect('ContactPermission/3','BypassGates/3');
    gateSignal='BypassGates/1';
end
connect(gateSignal,'GateVector/1');
for k=1:6*bridges
    connect(sprintf('GateVector/%d',k),sprintf('Gate%d/1',k));
end
for k=6*bridges+1:12
    block('simulink/Sinks/Terminator',sprintf('UnusedGate%d',k),[730 510+15*k]);
    connect(sprintf('GateVector/%d',k),sprintf('UnusedGate%d/1',k));
end

% A fixed-rate sampling grid is used by both the FFT and all time averages.
signals = {'PhaseCurrent/1','iabc'; 'Speed/1','wm'; 'Angle/1','theta'; ...
    'FOC/2','dq'; gateSignal,'gates'; 'Profile/1','speed_ref'; ...
    'Profile/2','load_ref'; 'ReadDCVoltage/1','bus'};
if adaptive
    signals(end+1:end+2,:)={'TopologySupervisor/1','distribution';'FOC/1','pole_command'};
end
if bypass
    signals(end+1:end+4,:)={contactCurrent,'bypass_i';contactVoltage,'bypass_v'; ...
        'ContactPermission/1','bypass_closed';'ContactPermission/3','bypass_state'};
end
if separate, signals(end+1,:)={'ReadIsoVoltage/1','bus2'}; end
for k=1:3*bridges
    signals(end+1,:) = {sprintf('ReadPole%d/1',k),sprintf('pole%d',k)}; %#ok<AGROW>
end
for k=1:bridges
    signals(end+1,:) = {sprintf('ReadBridgeCurrent%d/1',k),sprintf('idc%d',k)}; %#ok<AGROW>
end
for k=1:(~openEnd && ~delta)*(1+dual)
    signals(end+1,:) = {sprintf('ReadNeutral%d/1',k),sprintf('neutral%d',k)}; %#ok<AGROW>
end
if delta
    for k=1:3
        signals(end+1,:)={sprintf('ReadLine%d/1',k),sprintf('line%d',k)}; %#ok<AGROW>
    end
end
for k=1:size(signals,1)
    var=signals{k,2};
    block('simulink/Sinks/To Workspace',['Log_' var],[1175 55+38*k], ...
        'VariableName',var,'SaveFormat','Timeseries','SampleTime','P.Ts_sim');
    connect(signals{k,1},['Log_' var '/1']);
end

    function [iSignal,vSignal]=build_bypass_network()
        block('simulink/Signal Routing/Mux','ContactCurrent',[330 1050],'Inputs','3');
        block('simulink/Signal Routing/Mux','ContactVoltage',[330 1120],'Inputs','3');
        block('nesl_utility/Simulink-PS Converter','ContactActuator',[420 1040]);
        for phase=1:3
            relay=sprintf('Contact%d',phase);
            sensor=sprintf('ContactCurrent%d',phase);
            vSensor=sprintf('ContactVoltage%d',phase);
            block('fl_lib/Electrical/Electrical Elements/Switch',relay,[820 550+55*phase], ...
                'R_closed','P.bypassResistance_Ohm','G_open','1e-8');
            current(sensor,sprintf('Bridge2/LConn%d',phase+1),[735 560+55*phase]);
            wire([sensor '/RConn2'],[relay '/LConn1']);
            wire('ContactActuator/RConn1',[relay '/RConn1']);
            if phase>1, wire([relay '/RConn2'],'Contact1/RConn2'); end
            voltage(vSensor,[relay '/LConn1'],[relay '/RConn2'],[905 560+55*phase]);
            connect(['Read' sensor '/1'],sprintf('ContactCurrent/%d',phase));
            connect(['Read' vSensor '/1'],sprintf('ContactVoltage/%d',phase));
        end
        block([electrical 'Passive/Resistor'],'FloatingBypassNeutral',[890 805],'R','1e10');
        wire('Contact1/RConn2','FloatingBypassNeutral/LConn1');
        wire('DC_Reference/LConn1','FloatingBypassNeutral/RConn1');
        block('simulink/Sources/From Workspace','BypassRequest',[170 1040], ...
            'VariableName','P.bypassRequest','Interpolate','off', ...
            'OutputAfterFinalValue','Holding final value','SampleTime','P.Tpwm');
        chart('ContactPermission',fileread(which('star_oew_bypass')), [465 1110]);
        set_rate('ContactPermission','P.Tpwm');
        connect('BypassRequest/1','ContactPermission/1');
        iSignal='ContactCurrent/1'; vSignal='ContactVoltage/1';
        measurements={'PhaseCurrent/1',iSignal,vSignal};
        for index=1:numel(measurements)
            delay=sprintf('BypassFeedback%d',index);
            block('simulink/Discrete/Unit Delay',delay,[385 1060+35*index], ...
                'SampleTime','P.Tpwm');
            connect(measurements{index},[delay '/1']);
            connect([delay '/1'],sprintf('ContactPermission/%d',index+1));
        end
        connect('ContactPermission/1','ContactActuator/1');
    end

    function block(lib,name,xy,varargin)
        add_block(lib,[model '/' name],'Position',[xy xy+[35 27]],varargin{:});
    end
    function wire(a,b)
        add_line(model,a,b,'autorouting','on');
    end
    function connect(a,b)
        add_line(model,a,b,'autorouting','on');
    end
    function constant(name,value,xy)
        block('simulink/Sources/Constant',name,xy,'Value',value);
    end
    function chart(name,code,xy)
        block('simulink/User-Defined Functions/MATLAB Function',name,xy);
        rt=sfroot;
        c=rt.find('-isa','Stateflow.EMChart','Path',[model '/' name]);
        c.Script=code;
    end
    function set_rate(name,rate)
        rt=sfroot;
        c=rt.find('-isa','Stateflow.EMChart','Path',[model '/' name]);
        c.ChartUpdate='DISCRETE';
        c.SampleTime=rate;
    end
    function cap(name,p,n,xy,value)
        if nargin<5, value='P.Cdc_F'; end
        block([electrical 'Passive/Capacitor'],name,xy,'C',value);
        wire(p,[name '/LConn1']); wire(n,[name '/RConn1']);
    end
    function neutral(name,p,xy)
        block([electrical 'Passive/Resistor'],name,xy,'R','P.Riso_ohm');
        wire(p,[name '/LConn1']); wire('DC_Reference/LConn1',[name '/RConn1']);
    end
    function source_resistance(source,name,xy)
        block([electrical 'Passive/Resistor'],name,xy,'R','P.Rdc_ohm');
        wire([source '/LConn1'],[name '/LConn1']);
    end
    function ps_out(port,name,unit,xy)
        block('nesl_utility/PS-Simulink Converter',name,xy,'unit',unit);
        wire(port,[name '/LConn1']);
    end
    function current(name,p,xy)
        block([electrical 'Sensors & Transducers/Current Sensor'],name,xy);
        wire(p,[name '/LConn1']);
        ps_out([name '/RConn1'],['Read' name],'A',xy+[42 -20]);
    end
    function voltage(name,p,n,xy)
        block([electrical 'Sensors & Transducers/Voltage Sensor'],name,xy);
        wire(p,[name '/LConn1']); wire(n,[name '/RConn2']);
        ps_out([name '/RConn1'],['Read' name],'V',xy+[42 -20]);
    end
    function gate(mux,index,port,xy)
        name=sprintf('Gate%d',index);
        block('nesl_utility/Simulink-PS Converter',name,xy,'unit','V');
        wire([name '/RConn1'],sprintf('%s/LConn%d',mux,port));
    end
end

function code = scenario_code()
code = sprintf([ ...
    'function [rpm,load,bus] = profile(t,c)\n' ...
    'rpm=c(12)+(c(1)-c(12))*min(t/max(c(2),eps),1);\n' ...
    'if t>=c(3), rpm=c(4); end\n' ...
    'load=c(13)+(c(5)-c(13))*min(t/max(c(14),eps),1); if t>=c(6), load=c(7); end\n' ...
    'bus=c(8); if c(11)==2, bus=bus/2; end\n' ...
    'if t>=c(9), bus=bus*c(10); end\n' ...
    'end\n']);
end
