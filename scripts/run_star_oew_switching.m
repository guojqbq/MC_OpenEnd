function summary=run_star_oew_switching(selection,outDir)
%RUN_STAR_OEW_SWITCHING Replay the bidirectional electronic transition.
arguments
    selection (1,1) string = "all"
    outDir (1,1) string = fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','star_oew')
end
assert(strcmp(version('-release'),'2026a'));
points={"motor",2000,45,0,200,0.5,7000;
    "regen",4000,-70,0,200,0.65,7000;
    "motor_deadtime",2000,45,2e-6,200,0.5,7000;
    "motor_fine",2000,45,0,400,0.5,7000;
    "weak_field",10000,90,0,200,0.5,7000;
    "regen_14k",4000,-70,0,200,0.65,14000;
    "motor_deadtime_14k",2000,45,2e-6,200,0.5,14000;
    "motor_deadtime_comp",2000,45,2e-6,200,0.5,7000;
    "motor_deadtime_comp_14k",2000,45,2e-6,200,0.5,14000};
if selection=="sensitivity"
    points=points(6:7,:);
elseif selection=="compensation"
    points=points(8:9,:);
elseif selection~="all"
    points=points(cellfun(@(name) name==selection,points(:,1)),:);
end
assert(~isempty(points),'Unknown switching selection.');
raw=fullfile(outDir,'raw');
if ~isfolder(raw), mkdir(raw); end
config=Simulink.fileGenControl('getConfig');
restore=onCleanup(@() Simulink.fileGenControl('setConfig','config',config));
cache=tempname(raw);
Simulink.fileGenControl('set','CacheFolder',cache,'CodeGenFolder',cache,'createDir',true);
model='RM108_Star_OpenEnd_R2026a';
summary=table;
for k=1:size(points,1)
    [name,rpm,loadNm,dead,steps,alpha,fsw]=points{k,:};
    P=init_params(struct('start_rpm',rpm,'n_ref_rpm',rpm,'T_ref_Nm',loadNm, ...
        'studyInitialTorque_Nm',loadNm,'mode',3,'deadtime',dead,'nStepPerPwm',steps,'fsw',fsw));
    P.starOewDeadtimeCompGain=double(contains(name,"_comp"));
    M=study_machine(P,"Y");
    M.Vlimit=0.88*M.Vlimit;
    dq=dq_operating_points(M,rpm,P.I_trip,Inf,M.ContinuousCopperCurrent,loadNm);
    if ~dq.Feasible
        fprintf('STAROEW_ANALYTIC_INFEASIBLE %s\n',name);
        continue
    end
    P.studyIdRef_A=dq.Id_A;
    P.studyIqRef_A=dq.Iq_A;
    P.t_stop=0.105;
    P.t_meas=.015;
    P.starOewRamp_s=.004;
    P.starOewDwell_s=.008;
    P.starOewInitialOpen=0;
    events=[.030 .068];
    P.starOewSchedule=[0 0 alpha 1;events(1) 1 alpha 1;events(2) 0 alpha 1;P.t_stop 0 alpha 1];
    build_switching_drive(model,2,P);
    closeModel=onCleanup(@() close_system(model,0));
    set_param(model,'SimulationCommand','update');
    fprintf('STAROEW_SIM_START %s %s\n',name,version);
    out=sim(model,'CaptureErrors','on','ZeroCrossAlgorithm','Adaptive','IgnoredZcDiagnostic','warning');
    if ~isempty(out.ErrorMessage), error('%s',out.ErrorMessage); end
    [~,trace]=calc_metrics(out,P,2);
    dist=log_values(out.distribution);
    gates=logical(log_values(out.gates));
    duty=log_values(out.pole_command);
    data=table(trace.t,trace.speed,trace.torque,trace.i(:,1),trace.i(:,2),trace.i(:,3), ...
        trace.i0,trace.u0,trace.dcPower,dist(:,1),dist(:,2),dist(:,3),duty(:,4),duty(:,5),duty(:,6), ...
        'VariableNames',{'Time_s','Speed_rpm','Torque_Nm','Ia_A','Ib_A','Ic_A','I0_A','V0_V', ...
        'SimDC_W','Alpha','ModulationBlend','State','Inv2A_Duty','Inv2B_Duty','Inv2C_Duty'});
    writetable(data(1:max(1,steps/100):end,:),fullfile(raw,name+"_waveform.csv"));
    save(fullfile(raw,name+".mat"),'out','P','trace','-v7.3');
    if name=="motor", save_system(model,fullfile(outDir,model+".slx")); end
    for j=1:2
        t=trace.t;
        active=t>=events(j) & t<events(j)+.012;
        pre=t>=events(j)-.012 & t<events(j);
        base=mean(trace.torque(pre));
        % A two-carrier filter compares the response across each transition.
        % This avoids classifying established PWM ripple as a torque step.
        torque=movmean(trace.torque,max(3,round(2*P.Tpwm/P.Ts_sim)));
        peakTorque=max(abs(torque(active)-base));
        peakCurrent=max(abs(trace.i(active,:)),[],'all');
        peakI0=max(abs(trace.i0(active)));
        speedDeviation=max(abs(trace.speed(active)-rpm));
        overlap=nnz(gates(active,[1:3 7:9]) & gates(active,[4:6 10:12]));
        targetState=3-2*(j==2);
        ready=find(t>=events(j) & dist(:,3)==targetState,1);
        reachMs=Inf;
        if ~isempty(ready), reachMs=1000*(t(ready)-events(j)); end
        clamp=dist(:,3)==1;
        clampMismatch=nnz(abs(duty(clamp,4)-duty(clamp,5))>1e-10 | ...
            abs(duty(clamp,4)-duty(clamp,6))>1e-10);
        permitted=reachMs<=8 && peakTorque<=max(10,.10*abs(loadNm)) && peakI0<=20 && ...
            peakCurrent<=P.I_trip && speedDeviation<=20 && overlap==0 && clampMismatch==0;
        result=table(string(name),rpm,loadNm,dead,steps,j,reachMs,peakTorque,peakCurrent,peakI0, ...
            speedDeviation,overlap,clampMismatch,permitted,'VariableNames',{'Case','RPM','Load_Nm', ...
            'Deadtime_s','StepsPerPWM','Direction','Transition_ms','TorqueDeviation_Nm','PeakCurrent_A', ...
            'PeakI0_A','SpeedDeviation_rpm','GateOverlapSamples','ClampMismatchSamples','Pass'});
        result.PWM_Hz=fsw;
        summary=[summary;result]; %#ok<AGROW>
    end
    clear closeModel
    writetable(summary,fullfile(outDir,"switching_"+selection+".csv"));
    fprintf('STAROEW_SIM_OK %s, gates checked on logged grid\n',name);
end
end

function data=log_values(signal)
data=squeeze(double(signal.Data));
if size(data,1)~=numel(signal.Time), data=data.'; end
end
