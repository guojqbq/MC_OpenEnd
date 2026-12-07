function study_star_oew_cycle(outDir,cycleDir)
%STUDY_STAR_OEW_CYCLE Integrate existing vehicle requests without extrapolation.
if nargin<1, outDir=fullfile('results','star_oew'); end
if nargin<2, cycleDir=fullfile('results','four_topology'); end
C=readtable(fullfile(cycleDir,'cycle_trace.csv'),'TextType','string');
B=readtable(fullfile(cycleDir,'cycle_energy.csv'),'TextType','string');
C=C(C.Topology=="Y",:);
M=readtable(fullfile(outDir,'steady_efficiency_map.csv'),'TextType','string');
names=["PhysicalStar","ElectronicStar","FixedOEW_S1","OptimizedOEW","ElectronicSchedule"];
n=unique(M.RPM); q=unique(M.RequestedTorque_Nm);
time=C.Time_s; rpm=C.MotorRPM; torque=C.MotorTorque_Nm;
idle=rpm==0;
auxiliary=B.VehicleAux_kWh(1)*3.6e6/(time(end)-time(1));
loss=nan(numel(time),numel(names)); alpha=loss; reserve=loss;
for j=1:4
    A=M(M.Mode==names(j),:);
    fields=[A.TotalLoss_W,A.Alpha,A.VoltageReserve];
    fields(~A.Feasible,:)=NaN;
    for k=1:3
        F=griddedInterpolant({n,q},reshape(fields(:,k),numel(n),numel(q)), 'linear','none');
        switch k
            case 1, loss(:,j)=F(rpm,torque);
            case 2, alpha(:,j)=F(rpm,torque);
            case 3, reserve(:,j)=F(rpm,torque);
        end
    end
end
dispatch=zeros(size(time));
previous=0; lastChange=-Inf;
for k=find(~idle).'
    next=star_oew_decision(previous,loss(k,2),loss(k,4),reserve(k,2),time(k)-lastChange,2,15);
    if next~=previous, lastChange=time(k); end
    dispatch(k)=next;
    if next==1 || next==3
        loss(k,5)=loss(k,next+1);
        alpha(k,5)=alpha(k,next+1);
    end
    previous=next;
end
loss(idle,:)=0;
pack=C.Shaft_W+loss+auxiliary;
summary=table; traces=table;
for j=1:numel(names)
    invalid=nnz(~isfinite(pack(:,j)));
    draw=NaN; recovered=NaN;
    if invalid==0
        draw=trapz(time,max(pack(:,j),0))/3.6e6;
        recovered=trapz(time,max(-pack(:,j),0))/3.6e6;
    end
    switches=0;
    if j==5
        s=dispatch(dispatch>0);
        switches=nnz(diff(s)~=0);
    end
    row=table(names(j),B.Distance_km(1),invalid,switches,draw,recovered, ...
        100*(draw-recovered)/B.Distance_km(1),'VariableNames',{'Mode','Distance_km', ...
        'InvalidSamples','ModeTransitions','Draw_kWh','Recovered_kWh','Net_kWh_per_100km'});
    state=nan(size(time));
    if j==5, state=dispatch; end
    trace=table(repmat(names(j),numel(time),1),time,rpm,torque,C.Shaft_W,pack(:,j), ...
        alpha(:,j),state,'VariableNames',{'Mode','Time_s','RPM','Torque_Nm','Shaft_W','Pack_W','Alpha','PolicyMode'});
    summary=[summary;row]; %#ok<AGROW>
    traces=[traces;trace]; %#ok<AGROW>
end
summary.DeltaVsPhysicalStar_pct=100*(summary.Net_kWh_per_100km/summary.Net_kWh_per_100km(1)-1);
summary.DeltaVsFixedOEW_pct=100*(summary.Net_kWh_per_100km/summary.Net_kWh_per_100km(3)-1);
writetable(summary,fullfile(outDir,'cycle_energy.csv'));
writetable(traces,fullfile(outDir,'cycle_trace.csv'));
disp(summary);
end
