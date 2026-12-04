function study_switch_events(outDir)
%STUDY_SWITCH_EVENTS Apply vendor switching energies to logged gate edges.
if nargin==0
    outDir=fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','four_topology');
end
root=fileparts(fileparts(mfilename('fullpath')));
raw=fullfile(root,'results','raw','four_topology');
files=dir(fullfile(raw,'*.mat'));
names=readtable(fullfile(outDir,'switching_checks.csv'),'TextType','string');
devices=study_devices(); D=devices(devices.Rating_V==1200,:);
rows=table; wave=table;
for k=1:numel(files)
    [~,id]=fileparts(files(k).name);
    take=names.Case==string(id) & names.Execution=="SIM_OK";
    if ~any(take), continue; end
    C=names(take,:);
    A=load(fullfile(raw,files(k).name),'out','P','trace');
    P=A.P; S=A.trace;
    mask=S.t>=P.t_stop-P.t_meas-0.1*P.Ts_sim & S.t<P.t_stop-0.1*P.Ts_sim;
    t=S.t(mask);
    gates=samples(A.out.gates,mask);
    bus=samples(A.out.bus,mask);
    phase=S.i(mask,:);
    line=phase;
    if C.Topology=="Delta"
        line=[samples(A.out.line1,mask) samples(A.out.line2,mask) samples(A.out.line3,mask)];
    elseif C.Topology=="OEW"
        line=[phase -phase];
    end
    index=[1:3 7:9];
    high=gates(:,index(1:size(line,2)))>0.5;
    low=gates(:,index(1:size(line,2))+3)>0.5;
    dh=diff(double(high)); dl=diff(double(low));
    rise=(dh>0 & line(2:end,:)>0) | (dl>0 & line(2:end,:)<0);
    fall=(dh<0 & line(1:end-1,:)>0) | (dl<0 & line(1:end-1,:)<0);
    [energyOn,~,energyRec]=switching_energy(D,line(2:end,:),bus(2:end));
    [~,energyOff]=switching_energy(D,line(1:end-1,:),bus(1:end-1));
    blank=~high & ~low;
    recovery=rise & blank(1:end-1,:);
    dt=P.t_meas;
    Pon=sum(energyOn(rise))/dt;
    Poff=sum(energyOff(fall))/dt;
    Prec=sum(energyRec(recovery))/dt;
    resist=interp1([25 D.RdsHigh_C],[D.Rds25_Ohm D.RdsHigh_Ohm],125);
    channel_W=mean(sum(resist*line.^2.*~blank,2));
    diode_W=mean(sum(D.Diode_V*abs(line).*blank,2));
    hotCopper=C.Copper_W*(1+0.00393*(100-20));
    dEnergy=.5*P.J*((S.speed(find(mask,1,'last'))*pi/30)^2- ...
        (S.speed(find(mask,1))*pi/30)^2);
    outside=nnz((rise & abs(line(2:end,:))>D.Test_A) | (fall & abs(line(1:end-1,:))>D.Test_A));
    row=table(string(id),C.Topology,t(1),dt,nnz(rise),nnz(fall),nnz(recovery),outside, ...
        Pon,Poff,Prec,channel_W,diode_W,hotCopper,trapz(t,S.dcPower(mask)), ...
        C.Load_Nm*trapz(t,S.speed(mask)*pi/30),dEnergy,C.PowerBalanceResidual_W,C.SteadyValid, ...
        'VariableNames',{'Case','Topology','WindowStart_s','WindowDuration_s','HardTurnOnEvents', ...
        'HardTurnOffEvents','BlankingRecoveryEvents','EventsAboveCurrentAnchor','TurnOnEstimated_W', ...
        'TurnOffEstimated_W','RecoveryEstimated_W','ChannelEstimated_W','DiodeEstimated_W', ...
        'HotCopperWithRipple_W','SimDCEnergy_J','SimLoadEnergy_J','RotorDeltaEnergy_J', ...
        'OriginalPowerResidual_W','OriginalSteadyValid'});
    rows=[rows;row]; %#ok<AGROW>
    if startsWith(string(id),["replay_low","pilot_lowbus","reserve_lowbus","reserve_high", ...
            "delta_triplen","s1_lowbus","s2_lowbus"])
        keep=find(S.t>=P.t_stop-0.003 & S.t<P.t_stop);
        keep=keep(1:4:end);
        fragment=table(repmat(string(id),numel(keep),1),(S.t(keep)-P.t_stop)*1000, ...
            S.speed(keep),S.torque(keep),S.i(keep,1),S.i0(keep),S.u0(keep), ...
            'VariableNames',{'Case','TimeFromStop_ms','Speed_rpm','Torque_Nm','WindingA_A','I0_A','U0_V'});
        wave=[wave;fragment]; %#ok<AGROW>
    end
end
writetable(rows,fullfile(outDir,'switch_event_losses.csv'));
writetable(wave,fullfile(outDir,'switch_key_waveforms.csv'));
fprintf('P11_EVENT_OK %d simulations processed\n',height(rows));
end

function x=samples(series,mask)
x=squeeze(double(series.Data));
if size(x,1)~=numel(mask), x=x.'; end
x=x(mask,:);
end
