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
end
