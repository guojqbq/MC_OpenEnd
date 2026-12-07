function study_star_oew_efficiency(outDir)
%STUDY_STAR_OEW_EFFICIENCY Steady and conditional dynamic maps on one DC bus.
if nargin==0, outDir=fullfile('results','star_oew'); end
if ~isfolder(outDir), mkdir(outDir); end
P=init_params();
P.Rs=P.Rs*(1+0.00393*(100-20));
D=study_devices();
D=D(D.Part=="CAB450M12XM3",:);
[rpm,torque]=ndgrid(0:500:18000,-550:10:550);
rpm=rpm(:); torque=torque(:);
M=study_machine(P,"Y");
physical=map_candidate(P,M,D,rpm,torque,"PhysicalStar",1,0);
electronic=map_candidate(P,M,D,rpm,torque,"ElectronicStar",1,0);
M=study_machine(P,"OEW");
fixed=map_candidate(P,M,D,rpm,torque,"FixedOEW_S1",0.5,0);
best=map_candidate(P,M,D,rpm,torque,"OptimizedOEW",0.5,1);
scan=best(:,["RPM","RequestedTorque_Nm","Alpha","Feasible","TotalLoss_W","I0_RMS_A"]);
for alpha=.55:.05:.95
    probe=map_candidate(P,M,D,rpm,torque,"OptimizedOEW",alpha,1);
    update=probe.Feasible & (~best.Feasible | probe.TotalLoss_W<best.TotalLoss_W-1e-8);
    best(update,:)=probe(update,:);
    scan=[scan;probe(:,scan.Properties.VariableNames)]; %#ok<AGROW>
end
steady=[physical;electronic;fixed;best];
writetable(steady,fullfile(outDir,'steady_efficiency_map.csv'));
writetable(scan,fullfile(outDir,'voltage_allocation_scan.csv'));
score=[electronic.TotalLoss_W best.TotalLoss_W];
score(~[electronic.Feasible best.Feasible])=Inf;
[~,order]=min(score,[],2);
pick=table(rpm,torque,electronic.Feasible,best.Feasible,order,best.Alpha, ...
    electronic.TotalLoss_W-best.TotalLoss_W,'VariableNames',{'RPM','Torque_Nm','StarFeasible', ...
    'OpenFeasible','TargetMode','OptimalAlpha','StarMinusOpenLoss_W'});
pick.TargetMode=2*order-1;
pick.TargetMode(all(isinf(score),2))=0;
pick.OptimalAlpha(~best.Feasible)=NaN;
pick.StarMinusOpenLoss_W(~electronic.Feasible | ~best.Feasible)=NaN;
boundary=reshape(pick.TargetMode,size(unique(rpm),1),[]);
[i,j]=find(diff(boundary,1,2)~=0);
[k,l]=find(diff(boundary,1,1)~=0);
n=unique(rpm); tq=unique(torque);
edges=table([n(i);n(k)],[tq(j);tq(l)],[n(i);n(k+1)],[tq(j+1);tq(l)], ...
    [boundary(sub2ind(size(boundary),i,j));boundary(sub2ind(size(boundary),k,l))], ...
    [boundary(sub2ind(size(boundary),i,j+1));boundary(sub2ind(size(boundary),k+1,l))], ...
    'VariableNames',{'RPM1','Torque1_Nm','RPM2','Torque2_Nm','Mode1','Mode2'});
writetable(pick,fullfile(outDir,'strategy_map.csv'));
writetable(edges,fullfile(outDir,'strategy_boundaries.csv'));
fprintf('STAROEW_MAP_OK %d grid points, feasible modes %d/%d/%d/%d, optimum electronic %d, optimum open %d\n', ...
    numel(rpm),nnz(physical.Feasible),nnz(electronic.Feasible),nnz(fixed.Feasible),nnz(best.Feasible), ...
    nnz(pick.TargetMode==1),nnz(pick.TargetMode==3));
end

function T=map_candidate(P,M,D,rpm,tq,mode,alpha,blend)
fs=P.fsw; dead=2e-6; bus=P.Vdc;
if mode=="OptimizedOEW"
    M.Vlimit=0.95*M.Vlimit/max(1,sqrt(3)*max(alpha,1-alpha));
elseif mode=="ElectronicStar"
    M.Vlimit=.95*M.Vlimit;
end
line=min([P.I_trip D.Continuous_A*.8*sqrt(2) D.Pulse_A*.8]);
S=dq_operating_points(M,rpm,line,Inf,M.ContinuousCopperCurrent,tq,"current",1201);
ang=(0:47)*2*pi/48+[0;-2*pi/3;2*pi/3];
C=cos(ang); Q=-sin(ang);
N=numel(rpm); losses=nan(N,11); check=false(N,1);
R=interp1([25 D.RdsHigh_C],[D.Rds25_Ohm D.RdsHigh_Ohm],125);
for k=find(S.Feasible).'
    wm=rpm(k)*pi/30; we=M.p*wm;
    i=S.Id_A(k)*C+S.Iq_A(k)*Q;
    v=(M.R*S.Id_A(k)-we*M.Lq*S.Iq_A(k))*C+ ...
        (M.R*S.Iq_A(k)+we*(M.Ld*S.Id_A(k)+M.Flux))*Q;
    i0sq=0;
    if mode=="PhysicalStar"
        channelCurrent=i;
        active=true(size(i));
    elseif mode=="FixedOEW_S1"
        channelCurrent=[i;-i];
        % The dominant active pole and its two opposite-bridge partners
        % commutate during the active paired dwells of one carrier.
        demand=v/bus;
        [~,dominant]=max(abs(demand),[],1);
        col=1:size(demand,2);
        dom=sub2ind(size(demand),dominant,col);
        positive=demand(dom)>0;
        active=[demand>1e-12 & ~positive;demand<-1e-12 & positive];
        active(sub2ind(size(active),dominant+3*(~positive),col))=abs(demand(dom))>1e-12;
    else
        channelCurrent=[i;-i];
        duty=star_oew_duties(v/bus,zeros(1,size(i,2)),alpha,blend,i);
        active=duty>1e-9 & duty<1-1e-9;
        i0sq=mean(ripple_i0(duty,bus,fs,M.L0));
    end
    i2=channelCurrent.^2+i0sq;
    blank=active*(2*fs*dead);
    channel=sum(mean(R*i2.*(1-blank),2));
    diode=sum(mean(D.Diode_V*abs(channelCurrent).*blank,2));
    [on,off,rr]=switching_energy(D,channelCurrent,bus);
    edge=fs*[sum(mean(on.*active,2)),sum(mean(off.*active,2)),sum(mean(rr.*active,2))];
    gate=2*D.Qg_C*D.GateSwing_V*fs*sum(mean(active,2));
    aux=10+size(channelCurrent,1);
    % Conservative hottest-position screen, with separate clamp conduction.
    perLeg=mean(R*i2.*(1-blank)+D.Diode_V*abs(channelCurrent).*blank+ ...
        fs*(on+off+rr).*active,2);
    tj=90+D.RthJC_KperW*max(perLeg);
    copper=S.Copper_W(k)+3*M.R*i0sq;
    viscous=M.B*wm^2;
    losses(k,:)=[copper,viscous,channel,diode,edge,gate,aux,tj,sqrt(i0sq)];
    check(k)=tj<=150 && sqrt(i0sq)<=10 && ...
        (rpm(k)>0 || S.LinePeak_A(k)<=D.Continuous_A*.8);
end
total=sum(losses(:,1:9),2);
shaft=S.ShaftPower_kW*1e3;
dc=shaft+total;
eta=nan(N,1);
drive=check & shaft>0 & dc>0;
regen=check & shaft<0 & dc<0;
eta(drive)=100*shaft(drive)./dc(drive);
eta(regen)=100*dc(regen)./shaft(regen);
T=[table(repmat(mode,N,1),rpm,tq,repmat(alpha,N,1), ...
    S.Id_A,S.Iq_A,S.LinePeak_A,S.VoltageHeadroom,S.Feasible,check,shaft,dc,total,eta, ...
    'VariableNames',{'Mode','RPM','RequestedTorque_Nm','Alpha','Id_A','Iq_A','LinePeak_A', ...
    'VoltageReserve','DQFeasible','Feasible','Shaft_W','PartialDC_W','TotalLoss_W','PartialEta_pct'}), ...
    array2table(losses,'VariableNames',{'Copper_W','Viscous_W','Channel_W','Deadtime_W', ...
    'TurnOn_W','TurnOff_W','Recovery_W','Gate_W','Aux_W','TjScreen_C','I0_RMS_A'})];
end

function variance=ripple_i0(duty,bus,fs,L0)
% Exact piecewise integration of the ideal triangular-carrier zero-axis
% ripple with frozen dq demand. The falling half mirrors the rising half.
edges=sort([zeros(1,size(duty,2));duty;ones(1,size(duty,2))],1);
current=zeros(1,size(duty,2));
variance=current;
meanVoltage=mean(duty(1:3,:)-duty(4:6,:),1)*bus;
for n=1:7
    width=edges(n+1,:)-edges(n,:);
    mid=(edges(n+1,:)+edges(n,:))/2;
    state=duty>mid;
    v0=mean(double(state(1:3,:))-double(state(4:6,:)),1)*bus;
    next=current+(v0-meanVoltage).*width/(2*fs*L0);
    variance=variance+width.*(current.^2+current.*next+next.^2)/3;
    current=next;
end
end
