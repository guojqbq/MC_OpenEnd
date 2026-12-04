function study_cycle(~,names,outDir)
%STUDY_CYCLE Integrate one explicitly synthetic common vehicle speed trace.
M=readtable(fullfile(outDir,'case03_efficiency_map.csv'),'TextType','string');
tk=[0 15 35 65 80 100 125 145 165 180 200 235 280 305 325 340 365 395 420 450 480];
vk=[0 0 35 35 0 0 55 55 0 0 70 105 105 70 35 0 0 55 55 0 0]/3.6;
time=(0:480).';
v=interp1(tk,vk,time,'linear');
acceleration=gradient(v);
mass=1950; tyre=.32; gear=8.5; crr=.010; cda=.65; density=1.20;
etaGear=.97; auxiliary=700;
force=mass*acceleration+mass*9.81*crr*(v>0)+0.5*density*cda*v.^2;
speed=v/tyre*gear*30/pi;
omega=speed*pi/30;
torque=force*tyre/gear;
torque(torque>=0)=torque(torque>=0)/etaGear;
torque(torque<0)=torque(torque<0)*etaGear;
regen=max(torque,-min(85,55e3./max(omega,eps)));
regen(v<2 & torque<0)=0;
brake=max(0,(regen-torque).*omega);
idle=v==0;
regen(idle)=0;
distance=trapz(time,v)/1000;
summary=table; detail=table;
for name=names
    A=M(M.Topology==name,:);
    n=unique(A.RequestedRPM); t=unique(A.RequestedTorque_Nm);
    modeled=[A.PartialDC_W A.Copper_W A.Channel_W+A.Deadtime_W ...
        A.TurnOn_W+A.TurnOff_W+A.Recovery_W A.Gate_W+A.Aux_W A.Viscous_W];
    modeled(~logical(A.EstimateFeasible),:)=NaN;
    trace=nan(numel(time),size(modeled,2));
    for k=1:size(modeled,2)
        value=reshape(modeled(:,k),numel(n),numel(t));
        F=griddedInterpolant({n,t},value,'linear','none');
        trace(:,k)=F(speed,regen);
    end
    trace(idle,:)=0;
    valid=all(isfinite(trace),2);
    DC=trace(:,1)+auxiliary;
    kWh=nan(1,9);
    if all(valid)
        values=[max(0,DC) max(0,-DC) trace(:,2:6) repmat(auxiliary,numel(time),1) brake];
        kWh=trapz(time,values)/3.6e6;
    end
    shaft=omega.*regen;
    efficiency=trapz(time,max(0,shaft))/max(eps,trapz(time,max(0,trace(:,1))));
    series=table(repmat(name,numel(time),1),time,v*3.6,speed,torque,regen,shaft,DC,valid, ...
        'VariableNames',{'Topology','Time_s','Vehicle_kmh','MotorRPM','UnclippedTorque_Nm', ...
        'MotorTorque_Nm','Shaft_W','Pack_W','MapValid'});
    detail=[detail;series]; %#ok<AGROW>
    row=table(name,distance,nnz(~valid),kWh(1),kWh(2),100*(kWh(1)-kWh(2))/distance, ...
        100*efficiency,kWh(3),kWh(4),kWh(5),kWh(6),kWh(7),kWh(8),kWh(9), ...
        'VariableNames',{'Topology','Distance_km','InvalidSamples','Draw_kWh','Regen_kWh', ...
        'Net_kWh_per_100km','TractionPartialEta_pct','Copper_kWh','ChannelAndDeadtime_kWh', ...
        'Switching_kWh','InverterAuxAndGate_kWh','Viscous_kWh','VehicleAux_kWh','FrictionBrakeShaftEquivalent_kWh'});
    summary=[summary;row]; %#ok<AGROW>
end
summary.DeltaVsY_pct=100*(summary.Net_kWh_per_100km/summary.Net_kWh_per_100km(1)-1);
writetable(detail,fullfile(outDir,'cycle_trace.csv'));
writetable(summary,fullfile(outDir,'cycle_energy.csv'));
fprintf('P10_CYCLE_OK %.3f km, %d invalid samples across four topologies\n',distance,sum(summary.InvalidSamples));
end
