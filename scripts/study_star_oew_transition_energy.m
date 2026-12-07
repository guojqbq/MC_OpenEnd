function study_star_oew_transition_energy(outDir)
%STUDY_STAR_OEW_TRANSITION_ENERGY Electrical replay and device-event estimates.
if nargin==0, outDir=fullfile('results','star_oew'); end
D=study_devices();
D=D(D.Part=="CAB450M12XM3",:);
files=dir(fullfile(outDir,'raw','*.mat'));
rows=table;
for k=1:numel(files)
    name=erase(string(files(k).name),".mat");
    X=load(fullfile(files(k).folder,files(k).name),'P','out','trace');
    if ~isfield(X.P,'starOewSchedule'), continue; end
    P=X.P; S=X.trace; t=S.t;
    gate=signal_matrix(X.out.gates)>0.5;
    bus=signal_matrix(X.out.bus);
    rpm=S.speed*pi/30;
    angles=P.p*signal_matrix(X.out.theta)+[0 -2*pi/3 2*pi/3];
    id=2/3*sum(cos(angles).*S.i,2);
    iq=-2/3*sum(sin(angles).*S.i,2);
    for j=2:size(P.starOewSchedule,1)-1
        edge=P.starOewSchedule(j,1);
        tEnd=edge+P.starOewRamp_s+2*P.Tpwm;
        cut=[edge-.012 edge-.003 edge tEnd edge+.007 edge+.012];
        for window=1:3
            take=find(t>=cut(2*window-1) & t<cut(2*window));
            time=t(take); h=gate(take,[1:3 7:9]); l=gate(take,[4:6 10:12]);
            current=[S.i(take,:) -S.i(take,:)];
            [B1,B2]=bridge_energy(D,bus(take),current,h,l,time);
            copper=trapz(time,P.Rs*sum(S.i(take,:).^2,2));
            viscous=trapz(time,P.B*rpm(take).^2);
            shaft=P.T_ref_Nm*trapz(time,rpm(take));
            dc=trapz(time,S.dcPower(take));
            a=take(1); b=take(end);
            dRotor=.5*P.J*(rpm(b)^2-rpm(a)^2);
            dMagnetic=diff(.75*(P.Ld*id([a b]).^2+P.Lq*iq([a b]).^2+2*P.L0*S.i0([a b]).^2));
            modeled=B1(1)+B2(1)+shaft+viscous+copper+dRotor+dMagnetic;
            eta=NaN;
            if shaft>0 && modeled>0, eta=100*shaft/modeled; end
            if shaft<0 && modeled<0, eta=100*modeled/shaft; end
            row=table(name,P.n_ref_rpm,P.T_ref_Nm,j-1,window,time(end)-time(1), ...
                shaft,dc,copper,viscous,dRotor,dMagnetic,B1(1),B2(1),B1(2),B2(2), ...
                B1(3),B2(3),B1(4),B2(4),modeled,eta,rms(S.i0(take)), ...
                'VariableNames',{'Case','RPM','Load_Nm','Direction','Window','Duration_s','Load_J', ...
                'PlantDC_J','Copper_J','Viscous_J','RotorDelta_J','MagneticDelta_J', ...
                'Bridge1Loss_J','Bridge2Loss_J','Bridge1Channel_J','Bridge2Channel_J', ...
                'Bridge1Switch_J','Bridge2Switch_J','Bridge1GateTransitions','Bridge2GateTransitions', ...
                'ModelDC_J','ConditionalEta_pct','I0_RMS_A'});
            rows=[rows;row]; %#ok<AGROW>
        end
    end
end
if isempty(rows), return; end
writetable(rows,fullfile(outDir,'transition_energy.csv'));
T=rows(rows.Window==2,:);
T.AcceptedTransition=false(height(T),1);
T.RampExtraLoss_J=nan(height(T),1);
records=dir(fullfile(outDir,'switching_*.csv'));
for k=1:numel(records)
    A=readtable(fullfile(records(k).folder,records(k).name),'TextType','string');
    [found,index]=ismember(T(:,{'Case','Direction'}),A(:,{'Case','Direction'}),'rows');
    T.AcceptedTransition(found)=logical(A.Pass(index(found)));
end
for j=find(T.AcceptedTransition).'
    neighbors=rows(rows.Case==T.Case(j) & rows.Direction==T.Direction(j) & rows.Window~=2,:);
    sumLoss=neighbors.Bridge1Loss_J+neighbors.Bridge2Loss_J+neighbors.Copper_J+neighbors.Viscous_J;
    reference=mean(sumLoss./neighbors.Duration_s)*T.Duration_s(j);
    T.RampExtraLoss_J(j)=T.Bridge1Loss_J(j)+T.Bridge2Loss_J(j)+T.Copper_J(j)+T.Viscous_J(j)-reference;
end
writetable(T,fullfile(outDir,'dynamic_efficiency_map.csv'));
end

function [A,B]=bridge_energy(D,bus,i,high,low,t)
R=interp1([25 D.RdsHigh_C],[D.Rds25_Ohm D.RdsHigh_Ohm],125);
blank=~high & ~low;
channel=trapz(t,R*i.^2.*~blank);
diode=trapz(t,D.Diode_V*abs(i).*blank);
dh=diff(double(high)); dl=diff(double(low));
on=(dh>0 & i(2:end,:)>0) | (dl>0 & i(2:end,:)<0);
off=(dh<0 & i(1:end-1,:)>0) | (dl<0 & i(1:end-1,:)<0);
[eOn,~,eRec]=switching_energy(D,i(2:end,:),bus(2:end));
[~,eOff]=switching_energy(D,i(1:end-1,:),bus(1:end-1));
sw=sum(eOn.*on+eOff.*off+eRec.*on.*blank(1:end-1,:),1);
gate=sum((dh>0)+(dl>0),1);
total=channel+diode+sw+gate*D.Qg_C*D.GateSwing_V+8*(t(end)-t(1))/3;
A=[sum(total(1:3)),sum(channel(1:3)),sum(sw(1:3)),sum(gate(1:3))];
B=[sum(total(4:6)),sum(channel(4:6)),sum(sw(4:6)),sum(gate(4:6))];
end

function x=signal_matrix(s)
x=squeeze(double(s.Data));
if size(x,1)~=numel(s.Time), x=x.'; end
end
