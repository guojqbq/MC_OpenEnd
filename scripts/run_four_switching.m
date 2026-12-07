function rows=run_four_switching(selection,topologies,outDir,raw)
%RUN_FOUR_SWITCHING Actual independent R2026a switch-level comparisons.
arguments
    selection (1,1) string = "representative"
    topologies (1,:) string = ["Y","Delta","OEW","DTP"]
    outDir (1,1) string = fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','four_topology')
    raw (1,1) string = fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','raw','four_topology')
end
root=fileparts(fileparts(mfilename('fullpath')));
if ~isfolder(raw), mkdir(raw); end
if ~isfolder(outDir), mkdir(outDir); end
names=["Y","Delta","OEW","DTP"];
numbers=[1,4,2,3];
labels=["STAR","DELTA","OPEN_END","DUAL_THREE_PHASE"];
P0=init_params();
fprintf('SWITCH_VERSION %s, source %s\n',version,P0.srcCommit);
for feature=["Simulink","Simscape","Power_System_Blocks","Motor_Control_Blockset"]
    fprintf('LICENSE %s=%d\n',feature,license('test',char(feature)));
end
assert(strcmp(version('-release'),'2026a'));
assert(all(ismember(topologies,names)));
config=Simulink.fileGenControl('getConfig');
restore=onCleanup(@() Simulink.fileGenControl('setConfig','config',config));
cache=tempname(raw);
Simulink.fileGenControl('set','CacheFolder',cache,'CodeGenFolder',cache,'createDir',true);
if selection=="collect"
    rows=collect_switching(raw,outDir);
    return
end
if selection=="smoke"
    points={"smoke",2000,10,844,1,1,0,200,7000,0};
elseif selection=="representative"
    points={"low_heavy",600,200,844,1,1,0,200,7000,0;
        "base_band",4200,260,844,1,1,0,200,7000,0;
        "weak_field",10000,90,844,1,1,0,200,7000,0;
        "high_heavy",12000,130,844,1,1,0,200,7000,0;
        "regen",4000,-70,844,1,1,0,200,7000,0};
elseif selection=="replay"
    points={"replay_low",600,200,844,1,1,0,200,7000,0;
        "replay_base",4200,260,844,1,1,0,200,7000,0;
        "replay_weak",10000,90,844,1,1,0,200,7000,0;
        "replay_high",12000,130,844,1,1,0,200,7000,0};
elseif selection=="sensitivity"
    points={"s1_lowbus",8000,75,500,1,1,2e-6,200,7000,0;
        "s2_lowbus",8000,75,500,1,2,2e-6,200,7000,0;
        "s2_lowbus_fine",8000,75,500,1,2,2e-6,400,7000,0;
        "s2_lowbus_L0half",8000,75,500,1,2,2e-6,200,7000,0;
        "delta_triplen",4000,80,844,1,1,2e-6,200,7000,0.00161;
        "delta_no_triplen",4000,80,844,1,1,2e-6,200,7000,0};
elseif selection=="resolution"
    points={"replay_low_fine",600,200,844,1,1,0,400,7000,0};
elseif selection=="regen_check"
    points={"replay_regen",4000,-70,844,1,1,0,200,7000,0};
elseif selection=="zero_medium"
    points={"s1_midbus",4000,80,500,1,1,2e-6,200,7000,0;
        "s2_midbus",4000,80,500,1,2,2e-6,200,7000,0};
    assert(all(topologies=="OEW"),'This comparison exercises the paired OEW modes.');
elseif selection=="reserve_nominal"
    points={"reserve_nominal",10000,90,844,1,1,0,200,7000,0;
        "reserve_high",12000,130,844,1,1,0,200,7000,0};
elseif any(selection==["lowbus","pilot_lowbus","reserve_lowbus"])
    options=readtable(fullfile(outDir,'case04_minimum.csv'),'TextType','string');
    points=cell(0,10);
    for k=1:numel(names)
        available=options(options.Topology==names(k) & options.Supply=="shared" & options.AllGridFeasible,:);
        if isempty(available), continue; end
        [~,j]=min(available.MinimumBus_V);
        option=available(j,:);
        n=10000; tq=90;
        if selection=="pilot_lowbus", n=4000; tq=80; end
        points(end+1,:)={selection+"_"+names(k),n,tq,ceil(option.MinimumBus_V+10),option.Turns,1,2e-6,200,7000,0}; %#ok<AGROW>
    end
else
    error('Unknown switching selection %s.',selection);
end
rows=table;
for name=topologies
    index=find(names==name);
    top=numbers(index);
    for k=1:size(points,1)
        point=points(k,:); kind=point{1};
        if selection=="sensitivity" && ((startsWith(kind,"s") && name~="OEW") || ...
                (startsWith(kind,"delta") && name~="Delta")), continue; end
        if any(selection==["lowbus","pilot_lowbus","reserve_lowbus"]) && kind~=selection+"_"+name, continue; end
        id=kind+"_"+name;
        rpm=point{2}; targetTorque=point{3}; bus=point{4}; turns=point{5};
        mode=point{6}; dead=point{7}; steps=point{8}; fsw=point{9}; triplen=point{10};
        M=study_machine(P0,name,bus,turns,"S"+mode);
        if startsWith(selection,"reserve")
            % Leave 14% plant/controller reserve in the initial dq target.
            % The sampled controller, simulation and acceptance limits stay identical.
            M.Vlimit=0.86*M.Vlimit;
        end
        dq=dq_operating_points(M,rpm,P0.I_max_pk,250e3,M.PeakCopperCurrent,targetTorque);
        data=table(id,name,rpm,targetTorque,bus,turns,mode,dead,steps,fsw,triplen, ...
            dq.Id_A,dq.LinePeak_A,dq.Feasible,"NOT_RUN",string(version),0,"", ...
            'VariableNames',{'Case','Topology','Reference_rpm','Load_Nm','Bus_V','Turns','Mode', ...
            'Deadtime_s','StepsPerPWM','PWM_Hz','TriplenFlux_Wb','AnalyticId_A','AnalyticLinePeak_A', ...
            'AnalyticFeasible','Execution','MATLAB','Runtime_s','Error'});
        clock=tic;
        if ~dq.Feasible
            data.Execution="ANALYTIC_INFEASIBLE";
        else
            P=init_params(struct('n_ref_rpm',rpm,'T_ref_Nm',targetTorque,'Vdc',bus, ...
                'mode',mode,'deadtime',dead,'nStepPerPwm',steps,'fsw',fsw, ...
                'Rs',M.R,'RsSix',2*M.R,'Ld',M.Ld,'Lq',M.Lq,'L0',M.L0,'psi_f',M.Flux, ...
                'deltaTriplenFlux_Wb',triplen));
            if endsWith(kind,"L0half"), P.L0=P.L0/2; end
            if selection=="smoke"
                P.t_stop=0.015; P.t_meas=0.01;
                file=fullfile(root,'models','PMSM_Topology_Comparison_R2026a.slx');
                [~,model]=fileparts(file);
            else
                P.start_rpm=rpm; P.studyLoadRamp_s=0.035;
                P.t_stop=0.16; P.t_meas=0.1; P.studyIdRef_A=dq.Id_A;
                P.weaken_gain=15;
                if selection~="representative"
                    P.studyIqRef_A=dq.Iq_A;
                    P.studyInitialTorque_Nm=targetTorque;
                    P.t_stop=0.24;
                end
                model='four_topology_switching_case';
            end
            try
                if selection=="smoke"
                    load_system(file);
                    set_param([model '/Topology'],'LabelModeActiveChoice',char(labels(index)));
                    assignin(get_param(model,'ModelWorkspace'),'P',P);
                else
                    build_switching_drive(model,top,P);
                end
                set_param(model,'SimulationCommand','update');
                fprintf('SWITCH_UPDATE_OK %s\nSWITCH_SIM_START %s\n',id,id);
                out=sim(model,'CaptureErrors','on','ZeroCrossAlgorithm','Adaptive','IgnoredZcDiagnostic','warning');
                assert(isempty(out.ErrorMessage),'%s',out.ErrorMessage);
                [m,trace]=calc_metrics(out,P,top);
                data.Execution="SIM_OK";
                data=[data struct2table(m,'AsArray',true)];
                window=trace.t>=P.t_stop-min(0.02,P.t_meas);
                samples=find(window);
                samples=samples(1:max(1,round(2e-6/P.Ts_sim)):end);
                if selection~="smoke"
                    waveform=table(trace.t(samples),trace.speed(samples),trace.torque(samples), ...
                        trace.i(samples,1),trace.i0(samples),trace.u0(samples),trace.dcPower(samples), ...
                        'VariableNames',{'Time_s','Speed_rpm','Torque_Nm','WindingA_A','I0_A','U0_V','DCPower_W'});
                    writetable(waveform,fullfile(raw,id+"_waveform.csv"));
                    save(fullfile(raw,id+".mat"),'out','P','trace','-v7.3');
                end
                fprintf('SWITCH_SIM_OK %s n=%.3f Te=%.3f i0=%.4f steady=%d balance=%d\n', ...
                    id,m.Speed_rpm,m.Torque_Nm,m.I0RMS_A,m.SteadyValid,m.PowerBalanceValid);
            catch err
                data.Execution="FAIL";
                data.Error=string(err.message);
                fprintf(2,'SWITCH_FAIL %s %s\n',id,getReport(err,'extended'));
            end
            if bdIsLoaded(model), close_system(model,0); end
        end
        data.Runtime_s=toc(clock);
        writetable(data,fullfile(raw,"result_"+id+".csv"));
    end
end
if selection=="smoke", rows=collect_switching(raw,outDir); end
end

function T=collect_switching(raw,destination)
files=dir(fullfile(raw,'result_*.csv'));
if isempty(files), T=table; return; end
records=cell(1,numel(files));
fields={};
words={'Case','Topology','Execution','MATLAB','Error'};
for k=1:numel(files)
    file=fullfile(raw,files(k).name);
    headers=split(extractBefore(string(fileread(file)),newline),",");
    headers=cellstr(strtrim(headers(:).'));
    opts=delimitedTextImportOptions('NumVariables',numel(headers),'Delimiter',',', ...
        'VariableNames',headers,'DataLines',[2 inf]);
    types=repmat("double",1,numel(headers));
    types(ismember(headers,words))="string";
    opts.VariableTypes=types;
    records{k}=readtable(file,opts);
    fields=union(fields,headers,'stable');
end
for k=1:numel(files)
    missing=setdiff(fields,records{k}.Properties.VariableNames);
    for j=1:numel(missing), records{k}.(missing{j})=NaN; end
    records{k}=records{k}(:,fields);
end
T=vertcat(records{:});
T.Acceptance=repmat("FAIL_EXECUTION",height(T),1);
simulated=T.Execution=="SIM_OK";
smoke=startsWith(T.Case,"smoke_");
T.Acceptance(T.Execution=="ANALYTIC_INFEASIBLE")="NOT_RUN_INFEASIBLE";
T.Acceptance(simulated & smoke)="PASS_SMOKE";
T.Acceptance(simulated & ~smoke)="FAIL_STEADY_SPECTRUM_POWER_OR_CURRENT";
required={'SteadyValid','SpectralValid','PowerBalanceValid','CurrentLimitExceeded'};
if all(ismember(required,T.Properties.VariableNames))
    pass=T.SteadyValid==1 & T.SpectralValid==1 & T.PowerBalanceValid==1 & T.CurrentLimitExceeded==0;
    T.Acceptance(simulated & ~smoke & pass)="PASS_STEADY";
end
writetable(T,fullfile(destination,'switching_checks.csv'));
end
