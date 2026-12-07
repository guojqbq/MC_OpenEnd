function audit_p12_replay(outDir)
%AUDIT_P12_REPLAY Compare isolated MATLAB regeneration and power-budget sensitivity.
if nargin==0, outDir=fullfile('results','p12_replay'); end
historical=fullfile('results','four_topology');
names=["Y","Delta","OEW","DTP"];
files=["case01_envelope","case02_envelope","case03_efficiency_map","cycle_energy"];
columns=["ShaftTorque_Nm","ShaftTorque_Nm","PartialEta_pct","Net_kWh_per_100km"];
limits=[.002,.002,.00002,.00002];
rows=table;
for k=1:numel(files)
    file=files(k)+".csv";
    a=readtable(fullfile(historical,file),'TextType','string');
    b=readtable(fullfile(outDir,file),'TextType','string');
    assert(height(a)==height(b) && isequal(a.Topology,b.Topology), ...
        'Replay did not retain historical ordering for %s.',file);
    if ismember('RequestedRPM',a.Properties.VariableNames)
        assert(isequal(a.RequestedRPM,b.RequestedRPM) && ...
            isequal(a.RequestedTorque_Nm,b.RequestedTorque_Nm));
    elseif ismember('Speed_rpm',a.Properties.VariableNames)
        assert(isequal(a.Speed_rpm,b.Speed_rpm));
    end
    x=a.(columns(k)); y=b.(columns(k));
    both=isfinite(x) & isfinite(y);
    delta=max(abs(x(both)-y(both)));
    masks=nnz(xor(isfinite(x),isfinite(y)));
    rows=[rows;table(files(k),columns(k),height(b),nnz(both),masks,delta, ...
        masks==0 && delta<=limits(k),'VariableNames', ...
        {'File','Metric','Rows','JointFinite','MaskChanges','MaxAbsDifference','Pass'})]; %#ok<AGROW>
end
writetable(rows,fullfile(outDir,'historical_replay_checks.csv'));

uncapped=fullfile(outDir,'no_power_budget');
if ~isfolder(uncapped), mkdir(uncapped); end
study_losses(init_params(),names,uncapped,Inf,Inf);
study_cycle(init_params(),names,uncapped);
a=readtable(fullfile(outDir,'case03_efficiency_map.csv'),'TextType','string');
b=readtable(fullfile(uncapped,'case03_efficiency_map.csv'),'TextType','string');
ca=readtable(fullfile(outDir,'cycle_energy.csv'),'TextType','string');
cb=readtable(fullfile(uncapped,'cycle_energy.csv'),'TextType','string');
rows=table;
for k=1:numel(names)
    take=a.Topology==names(k);
    common=take & isfinite(a.PartialEta_pct) & isfinite(b.PartialEta_pct);
    rows=[rows;table(names(k),nnz(take & a.EstimateFeasible),nnz(take & b.EstimateFeasible), ...
        max(abs(a.PartialEta_pct(common)-b.PartialEta_pct(common))), ...
        ca.Net_kWh_per_100km(k),cb.Net_kWh_per_100km(k), ...
        'VariableNames',{'Topology','BudgetedPoints','UnbudgetedPoints','CommonMaxEtaChange_pp', ...
        'BudgetedCycle_kWh_per_100km','UnbudgetedCycle_kWh_per_100km'})]; %#ok<AGROW>
end
writetable(rows,fullfile(outDir,'efficiency_budget_checks.csv'));

reference=readtable(fullfile(historical,'p12_reference_envelope.csv'),'TextType','string');
case01=readtable(fullfile(outDir,'case01_envelope.csv'),'TextType','string');
case02=readtable(fullfile(outDir,'case02_envelope_unlimited.csv'),'TextType','string');
case01=case01(case01.Mode=="S1" & case01.Supply=="shared" & case01.ApplicationTorqueCap_Nm==549.396,:);
case02=case02(case02.ResourceCase=="six_leg_platform" & case02.Duty=="peak",:);
groups=["Case01_250kW","Case01_unlimited","Case02_six_leg_peak"];
targets={reference.Scenario=="case01_reference" & reference.MotorInputBudget_kW==250, ...
    reference.Scenario=="case01_reference" & isinf(reference.MotorInputBudget_kW), ...
    reference.Scenario=="case02_raw_upper_bound"};
replays={case01(case01.DCBudget_kW==250,:),case01(isinf(case01.DCBudget_kW),:),case02};
tolerance=[0.01,0.10,0.35];
compare=table;
for k=1:3
    A=reference(targets{k},:);
    B=replays{k};
    fields={'Topology','Speed_rpm'};
    [found,j]=ismember(A(:,fields),B(:,fields),'rows');
    assert(all(found) && height(A)==height(B));
    B=B(j,:);
    fit=A.Feasible & B.Feasible;
    masks=nnz(xor(A.Feasible,B.Feasible));
    difference=max(abs(A.ShaftTorque_Nm(fit)-B.ShaftTorque_Nm(fit)));
    compare=[compare;table(groups(k),height(A),masks,difference,tolerance(k), ...
        masks==0 && difference<=tolerance(k),'VariableNames', ...
        {'Group','Rows','MaskChanges','MaxTorqueDelta_Nm','Tolerance_Nm','Pass'})]; %#ok<AGROW>
end
writetable(compare,fullfile(outDir,'independent_envelope_checks.csv'));
end
