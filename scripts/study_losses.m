function study_losses(P,names,outDir,motorBudget,dcBudget)
%STUDY_LOSSES Common shaft-point efficiency estimates with explicit masks.
arguments
    P struct
    names (1,:) string
    outDir
    motorBudget (1,1) double = 245e3
    dcBudget (1,1) double = 250e3
end
P.Rs=P.Rs*(1+0.00393*(100-20));
devices=study_devices(); D=devices(devices.Rating_V==1200,:);
[n,t]=ndgrid(0:500:18000,-300:10:550);
rpm=n(:); torque=t(:);
results=table; frequency=table;
for name=names
    M=study_machine(P,name);
    state=dq_operating_points(M,rpm,700,motorBudget,M.PeakCopperCurrent,torque,"current",1201);
    group=loss_table(M,D,state,7000,2e-6,dcBudget);
    for fsw=[5000 10000 20000]
        % Frequency sensitivity on selected points keeps the 7 kHz map fixed.
        keep=ismember(rpm,[500 2000 4000 10000 15000]) & ismember(torque,[-70 10 80 200]);
        trial=loss_table(M,D,state(keep,:),fsw,2e-6,dcBudget);
        trial=[table(rpm(keep),torque(keep),'VariableNames',{'RequestedRPM','RequestedTorque_Nm'}) trial];
        frequency=[frequency;trial]; %#ok<AGROW>
    end
    group=[table(rpm,torque,'VariableNames',{'RequestedRPM','RequestedTorque_Nm'}) group];
    results=[results;group]; %#ok<AGROW>
end
Y=results(results.Topology=="Y",:);
both=true(height(Y),1);
for name=names
    pick=results.Topology==name;
    both=both & results.EstimateFeasible(pick) & isfinite(results.PartialEta_pct(pick));
end
results.CommonFeasible=false(height(results),1);
results.DeltaEta_pp=nan(height(results),1);
for name=names
    pick=find(results.Topology==name);
    results.CommonFeasible(pick)=both;
    results.DeltaEta_pp(pick(both))=results.PartialEta_pct(pick(both))-Y.PartialEta_pct(both);
end
f=results.EstimateFeasible;
assert(max(abs(results.DQEnergyResidual_W(f)))<1e-7);
writetable(results,fullfile(outDir,'case03_efficiency_map.csv'));
writetable(frequency,fullfile(outDir,'case03_frequency_sensitivity.csv'));
fprintf('P7_MAP_OK %d rows, %d common operating points; dq balance %.3g W\n', ...
    height(results),nnz(both),max(abs(results.DQEnergyResidual_W(f))));
end

function T=loss_table(M,D,S,frequency,deadtime,dcBudget)
L=device_loss(M,D,S.LinePeak_A,1,frequency,deadtime);
n=height(S);
wm=S.Speed_rpm*pi/30;
shaft=S.ShaftPower_kW*1e3;
mechanical=M.B*wm.^2;
dc=shaft+mechanical+S.Copper_W+L.Inverter_W;
vd=M.R*S.Id_A-M.p*wm.*(M.Lq*S.Iq_A);
vq=M.R*S.Iq_A+M.p*wm.*(M.Ld*S.Id_A+M.Flux);
residual=1.5*(vd.*S.Id_A+vq.*S.Iq_A)-shaft-mechanical-S.Copper_W;
allowed=S.Feasible & abs(dc)<=dcBudget & L.Tj_C<=150 & ...
    S.LinePeak_A/sqrt(2)<=0.8*D.Continuous_A & S.LinePeak_A<=0.8*D.Pulse_A;
eta=nan(n,1);
motoring=allowed & shaft>0 & dc>0;
regen=allowed & shaft<0 & dc<0;
eta(motoring)=100*shaft(motoring)./dc(motoring);
eta(regen)=100*dc(regen)./shaft(regen);
T=[table(repmat(M.Topology,n,1),repmat(frequency,n,1),repmat(deadtime,n,1), ...
    'VariableNames',{'Topology','PWM_Hz','Deadtime_s'}) S ...
    table(mechanical,L.Conduction_W,L.Deadtime_W,L.On_W,L.Off_W,L.Recovery_W,L.Gate_W,L.Aux_W, ...
    L.Tj_C,L.EventCurrentAboveAnchor,dc,residual,allowed,eta,nan(n,1),nan(n,1), ...
    'VariableNames',{'Viscous_W','Channel_W','Deadtime_W','TurnOn_W','TurnOff_W','Recovery_W', ...
    'Gate_W','Aux_W','TjEstimate_C','EventCurrentAboveAnchor','PartialDC_W','DQEnergyResidual_W', ...
    'EstimateFeasible','PartialEta_pct','IronLoss_W','MagnetLoss_W'})];
end
