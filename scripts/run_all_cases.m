function report = run_all_cases(selection,outputDir)
%RUN_ALL_CASES Build/reopen the comparison model, run selected cases and export.
% selection accepts one case ID, a string vector, or 'all'. Every completed
% case is saved atomically as an independent evidence unit for safe retries.
root=fileparts(fileparts(mfilename('fullpath')));
if nargin<1, selection="main"; end
if nargin<2, outputDir=fullfile(root,'results'); end
if ~isfolder(outputDir), mkdir(outputDir); end
rawDir=fullfile(outputDir,'raw','comparison');
if ~isfolder(rawDir), mkdir(rawDir); end
originalFileGenConfig=Simulink.fileGenControl('getConfig');
restoreFileGenConfig=onCleanup(@() Simulink.fileGenControl('setConfig','config',originalFileGenConfig));
Simulink.fileGenControl('set','CacheFolder',fullfile(rawDir,'cache'), ...
    'CodeGenFolder',fullfile(rawDir,'codegen'),'createDir',true);
cases=study_cases();
allIds=string({cases.id});
selection=string(selection);
if isscalar(selection) && selection=="main"
    selection=["star_7k","oew_s0_7k","oew_s1_7k","oew_s2_7k","dual_7k"];
end
if ~isscalar(selection) || selection~="all"
    assert(all(ismember(selection,allIds)),'Unknown comparison case ID.');
    cases=cases(ismember(allIds,selection));
end
file=fullfile(root,'models','PMSM_Topology_Comparison_R2026a.slx');
if ~isfile(file), build_model(); end
[~,model]=fileparts(file);
load_system(file);
cleanup=onCleanup(@() close_system(model,0));
set_param(model,'SimscapeLogType','none');
variant=[model '/Topology'];
choices={'STAR','OPEN_END','DUAL_THREE_PHASE','DELTA'};
updated=false(1,numel(choices));
for k=1:numel(cases)
    scenario=cases(k);
    P=init_params(scenario.settings);
    target=model;
    clock=tic;
    try
        dedicated=P.supply>1 && scenario.topology>1 || P.start_rpm~=0 || isfield(P,'shutdown_s');
        if dedicated
            target='dedicated_comparison_case';
            build_switching_drive(target,scenario.topology,P);
            if isfield(P,'shutdown_s'), configure_bridge_shutdown(target); end
        else
            set_param(variant,'LabelModeActiveChoice',choices{scenario.topology});
        end
        ws=get_param(target,'ModelWorkspace');
        assignin(ws,'P',P);
        if ~strcmp(target,model) || ~updated(scenario.topology)
            set_param(target,'SimulationCommand','update');
            fprintf('CASE_UPDATE_OK %s\n',scenario.id);
            if strcmp(target,model), updated(scenario.topology)=true; end
        end
        fprintf('CASE_SIM_START %s\n',scenario.id);
        simulationOptions={'CaptureErrors','on'};
        if isfield(P,'adaptive_zc') && P.adaptive_zc
            simulationOptions=[simulationOptions {'ZeroCrossAlgorithm','Adaptive', ...
                'IgnoredZcDiagnostic','warning'}];
        end
        out=sim(target,simulationOptions{:});
        if ~isempty(out.ErrorMessage), error('run_all_cases:SolverError','%s',out.ErrorMessage); end
        fprintf('CASE_LOGS %s %s\n',scenario.id,strjoin(who(out),','));
        tmp=[tempname(rawDir) '.mat'];
        save(tmp,'out','scenario','P','-v7.3');
        targetFile=fullfile(rawDir,[scenario.id '.mat']);
        movefile(tmp,targetFile,'f');
        [m,trace]=calc_metrics(out,P,scenario.topology);
        row=header(scenario,P,"SIM_OK",toc(clock),"");
        row=[row struct2table(m,'AsArray',true)];
        save(targetFile,'trace','row','-append');
        fprintf('CASE_SIM_OK %s n=%.3f Te=%.4f i0=%.4f u0=%.4f seconds=%.2f\n', ...
            scenario.id,m.Speed_rpm,m.Torque_Nm,m.I0RMS_A,m.U0RMS_V,row.Runtime_s);
    catch err
        row=header(scenario,P,"FAIL",toc(clock),string(err.message));
        fprintf(2,'CASE_FAIL %s %s\n',scenario.id,getReport(err,'extended'));
    end
    if ~strcmp(target,model) && bdIsLoaded(target), close_system(target,0); end
    writetable(row,fullfile(rawDir,[scenario.id '.csv']));
end
report=export_results(outputDir);
end

function row=header(c,P,status,elapsed,message)
row=table(string(c.id),c.topology,P.mode,P.supply,P.fsw,P.deadtime,P.nStepPerPwm, ...
    P.n_ref_rpm,P.T_ref_Nm,P.L0,P.RsSix,status,elapsed,string(version),string(P.srcCommit),message, ...
    'VariableNames',{'Case','Topology','Mode','Supply','PWM_Hz','DeadTime_s','StepsPerPWM', ...
    'Reference_rpm','Load_Nm','L0_H','RsSix_Ohm','Status','Runtime_s','MATLAB','SourceCommit','Error'});
end

function cases=study_cases()
cases=struct('id',{},'topology',{},'settings',{});
add('star_7k',1,struct);
add('oew_s0_7k',2,struct('mode',0));
add('oew_s1_7k',2,struct('mode',1));
add('oew_s2_7k',2,struct('mode',2));
add('dual_7k',3,struct);
add('delta_7k',4,struct);
add('iso_oew_split',2,struct('supply',2,'mode',0));
add('iso_oew_full',2,struct('supply',3,'mode',0));
add('iso_dual_split',3,struct('supply',2));
add('iso_dual_full',3,struct('supply',3));
add('oew_l0_low',2,struct('mode',0,'L0',0.25*0.442e-3));
add('oew_l0_high',2,struct('mode',0,'L0',0.442e-3));
add('dual_r_low',3,struct('RsSix',1.6*0.0289));
add('dual_r_high',3,struct('RsSix',2.4*0.0289));
nominal=init_params();
for factor=[0.8 1.2]
    % Perturb the linked dq modal inductance while holding the leakage
    % parameter and spatial angle fixed in the same physical machine block.
    Ld=(nominal.L0+factor*(2*nominal.Ld-nominal.L0))/2;
    Lq=(nominal.L0+factor*(2*nominal.Lq-nominal.L0))/2;
    add(sprintf('dual_mag_%03d',round(100*factor)),3,struct('Ld',Ld,'Lq',Lq));
end
names={'star','oew','dual'};
for top=1:3
    name=names{top};
    add([name '_low'],top,struct('n_ref_rpm',600));
    add([name '_load_step'],top,struct('load_step_s',0.25,'load_after_Nm',30));
    add([name '_speed_step'],top,struct('speed_step_s',0.22,'speed_after_rpm',3000));
    add([name '_fw'],top,struct('n_ref_rpm',12000,'ramp_s',0.24,'t_stop',0.6));
    add([name '_fw_initialized'],top,struct('start_rpm',8400,'n_ref_rpm',10000, ...
        'ramp_s',0.24,'t_stop',0.62,'weaken_gain',110,'adaptive_zc',true));
    add([name '_regen_pos'],top,struct('load_step_s',0.23,'load_after_Nm',-15));
    add([name '_regen_neg'],top,struct('n_ref_rpm',-2000,'T_ref_Nm',-10, ...
        'load_step_s',0.23,'load_after_Nm',15,'adaptive_zc',top==3));
    add([name '_drop'],top,struct('bus_step_s',0.25,'bus_scale',0.75));
    add([name '_20k'],top,struct('fsw',20000));
    add([name '_dead_2us'],top,struct('deadtime',2e-6));
end
for mode=0:2
    add(sprintf('oew_s%d_dead_5us',mode),2,struct('mode',mode,'deadtime',5e-6, ...
        'adaptive_zc',mode==0));
end
add('oew_s2_dead_10us',2,struct('mode',2,'deadtime',10e-6));
add('star_7k_fine',1,struct('nStepPerPwm',1000));
add('oew_s1_7k_fine',2,struct('nStepPerPwm',1000,'mode',1));
add('dual_7k_fine',3,struct('nStepPerPwm',1000,'adaptive_zc',true));
add('dual_bridge_shutdown',3,struct('shutdown_s',0.22,'load_step_s',0.32, ...
    'load_after_Nm',120,'t_stop',0.6,'adaptive_zc',true));

    function add(id,topology,settings)
        cases(end+1)=struct('id',id,'topology',topology,'settings',settings);
    end
end
