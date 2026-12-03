function configure_bridge_shutdown(model)
%CONFIGURE_BRIDGE_SHUTDOWN Add a dual-three-phase gate-driver fault fixture.
% Open-circuit protection diodes remain in the stalled bridge. The fixture
% supplies an explicit detection signal and closes FOC on the healthy group.
add_block('simulink/Sources/Step',[model '/DetectedBridgeShutdown'], ...
    'Time','P.shutdown_s','SampleTime','P.Ts_ctrl','Position',[350 1010 390 1038]);
add_block('simulink/User-Defined Functions/MATLAB Function',[model '/DegradedFOC'], ...
    'Position',[445 997 490 1038]);
rt=sfroot;
ctrl=rt.find('-isa','Stateflow.EMChart','Path',[model '/DegradedFOC']);
ctrl.Script=fileread(which('drive_control'));
ctrl.ChartUpdate='DISCRETE';
ctrl.SampleTime='P.Ts_ctrl';
sources={'SamplePhaseCurrent/1','SampleSpeed/1','SampleAngle/1','Profile/1', ...
    'Profile/2','SampleReadDCVoltage/1','SingleGroupSettings/1'};
config=get_param([model '/ControlSettings'],'Value');
config=strrep(config,'[3 P.mode','[1 P.mode');
config=strrep(config,'P.Rs P.Ld P.Lq','P.RsSix (P.Ld+P.L0/2) (P.Lq+P.L0/2)');
config=strrep(config,'P.I_max_pk','(P.I_max_pk/2)');
add_block('simulink/Sources/Constant',[model '/SingleGroupSettings'], ...
    'Value',config,'Position',[350 1058 400 1085]);
for k=1:numel(sources), wire(sources{k},sprintf('DegradedFOC/%d',k)); end
select('SelectedControl','FOC/1','DegradedFOC/1','PWM/1',535);
select('SelectedFeedback','FOC/2','DegradedFOC/2','Log_dq/1',605);

add_block('simulink/User-Defined Functions/MATLAB Function',[model '/ShutdownMask'], ...
    'Position',[635 1010 700 1050]);
mask=rt.find('-isa','Stateflow.EMChart','Path',[model '/ShutdownMask']);
mask.Script=sprintf('function g = mask(command,shutdown)\ng=command;\nif shutdown>=0.5, g(7:12)=0; end\nend\n');
delete_line(model,'PWM/1','GateVector/1');
delete_line(model,'PWM/1','Log_gates/1');
wire('PWM/1','ShutdownMask/1');
wire('DetectedBridgeShutdown/1','ShutdownMask/2');
wire('ShutdownMask/1','GateVector/1');
wire('ShutdownMask/1','Log_gates/1');

    function select(name,normal,fault,destination,x)
        add_block('simulink/Signal Routing/Switch',[model '/' name], ...
            'Threshold','0.5','Position',[x 940 x+40 975]);
        delete_line(model,normal,destination);
        wire(fault,[name '/1']);
        wire('DetectedBridgeShutdown/1',[name '/2']);
        wire(normal,[name '/3']);
        wire([name '/1'],destination);
    end
    function wire(source,destination)
        add_line(model,source,destination,'autorouting','on');
    end
end
