function result=run_star_oew_bypass(outDir)
%RUN_STAR_OEW_BYPASS R2026a physical bypass with close/open and veto cases.
if nargin==0, outDir=fullfile('results','star_oew'); end
assert(strcmp(version('-release'),'2026a'));
raw=fullfile(outDir,'raw');
if ~isfolder(raw), mkdir(raw); end
result=table;
points={"stationary",0,0;"loaded_veto",2000,45};
model='RM108_Star_OpenEnd_Bypass_R2026a';
for k=1:size(points,1)
    [name,n,T]=points{k,:};
    P=init_params(struct('start_rpm',n,'n_ref_rpm',n,'T_ref_Nm',T,'studyInitialTorque_Nm',T,'mode',3));
    M=study_machine(P,"Y");
    Q=dq_operating_points(M,n,P.I_trip,Inf,M.ContinuousCopperCurrent,T);
    assert(Q.Feasible);
    P.studyIdRef_A=Q.Id_A;
    P.studyIqRef_A=Q.Iq_A;
    P.t_stop=.055;
    P.t_meas=.01;
    P.starOewSchedule=[0 0 .5 1;P.t_stop 0 .5 1];
    P.starOewRamp_s=.004;
    P.starOewDwell_s=.008;
    P.starOewInitialOpen=0;
    P.bypassResistance_Ohm=1e-3;
    P.bypassRequest=[0 0;.018 1;.036 0;P.t_stop 0];
    build_switching_drive(model,2,P);
    cleanup=onCleanup(@() close_system(model,0));
    set_param(model,'SimulationCommand','update');
    fprintf('STAROEW_BYPASS_START %s %s\n',name,version);
    out=sim(model,'CaptureErrors','on','ZeroCrossAlgorithm','Adaptive','IgnoredZcDiagnostic','warning');
    if ~isempty(out.ErrorMessage), error('%s',out.ErrorMessage); end
    [~,trace]=calc_metrics(out,P,2);
    i=matrix(out.bypass_i); v=matrix(out.bypass_v); state=matrix(out.bypass_state);
    contact=matrix(out.bypass_closed)>0.5;
    gates=matrix(out.gates);
    edges=find(diff(contact)~=0)+1;
    overlap=nnz(any(gates(contact,7:12)>0.5,2));
    edgeI=max(abs(i(max(1,edges-1),:)),[],'all');
    edgeV=max(abs(v(max(1,edges-1),:)),[],'all');
    if isempty(edgeI), edgeI=NaN; edgeV=NaN; end
    pass=(k==1 && numel(edges)==2 && edgeI<=5 && edgeV<=5 && overlap==0) || ...
        (k==2 && isempty(edges) && ~any(contact));
    row=table(name,n,T,numel(edges),edgeI,edgeV,overlap,pass, ...
        'VariableNames',{'Case','RPM','Load_Nm','ContactEdges','MaxPreEdgeCurrent_A', ...
        'MaxPreEdgeVoltage_V','INV2OverlapSamples','Pass'});
    result=[result;row]; %#ok<AGROW>
    save(fullfile(raw,"bypass_"+name+".mat"),'out','P','trace','-v7.3');
    take=1:10:numel(trace.t);
    data=array2table([trace.t(take),state(take),double(contact(take)),trace.i(take,:),i(take,:),v(take,:)], ...
        'VariableNames',{'Time_s','State','ContactClosed','WindingA_A','WindingB_A','WindingC_A', ...
        'ContactA_A','ContactB_A','ContactC_A','GapA_V','GapB_V','GapC_V'});
    writetable(data,fullfile(outDir,"bypass_"+name+"_waveform.csv"));
    if k==1, save_system(model,fullfile(outDir,model+".slx")); end
    clear cleanup
end
writetable(result,fullfile(outDir,'bypass_checks.csv'));
disp(result);
end

function x=matrix(s)
x=squeeze(double(s.Data));
if size(x,1)~=numel(s.Time), x=x.'; end
end
