function [metrics,trace] = calc_metrics(out,P,topology)
%CALC_METRICS Evaluate machine and bridge signals on the logged uniform grid.
% Spectral indices follow the Star THD v0.3 definition when the case holds
% the commanded speed within 1 rpm over a coherent final 100 ms window.
out = logged_signals(out,topology);
t = out.iabc.Time(:);
i = values(out.iabc,t);
wm = values(out.wm,t);
speed = wm*30/pi;
reference = values(out.speed_ref,t);
theta = P.p*values(out.theta,t);
load = values(out.load_ref,t);
dq = values(out.dq,t);
bus = values(out.bus,t);
use = t>=P.t_stop-P.t_meas-0.1*P.Ts_sim & t<P.t_stop-0.1*P.Ts_sim;
assert(any(use) && all(isfinite(i),'all') && all(isfinite(speed)), ...
    'Missing or nonfinite signals in the measurement window.');
dual = topology==3;
openEnd = topology==2;
delta = topology==4;
phaseCount = 3+3*dual;
bridgeCount = 1+double(openEnd || dual);
i = i(:,1:phaseCount);

% Reconstruct electromagnetic torque from the electrical state and cross-check
% its mean against the independent shaft acceleration and applied load.
angles = theta+[0 -2*pi/3 2*pi/3];
id = (2/3)*sum(cos(angles).*i(:,1:3),2);
iq = -(2/3)*sum(sin(angles).*i(:,1:3),2);
tracking = dq(:,1:2)-dq(:,5:6);
if dual
    angles = angles-pi/6;
    id = id+(2/3)*sum(cos(angles).*i(:,4:6),2);
    iq = iq-(2/3)*sum(sin(angles).*i(:,4:6),2);
    tracking = [tracking dq(:,3:4)-dq(:,5:6)];
    if isfield(P,'shutdown_s'), tracking(t>=P.shutdown_s,3:4)=0; end
end
torque = 1.5*P.p*(P.psi_f+(P.Ld-P.Lq)*id).*iq;
iWin = i(use,:);
speedError = speed-reference;
metrics = struct;
metrics.Speed_rpm = mean(speed(use));
metrics.SpeedErrorRMS_rpm = rms(speedError(use));
metrics.Torque_Nm = mean(torque(use));
metrics.ShaftBalance_Nm = mean(load(use)+P.B*wm(use)) + ...
    P.J*(wm(find(use,1,'last'))-wm(find(use,1)))/(nnz(use)*P.Ts_sim);
metrics.TorqueRipplePP_Nm = max(torque(use))-min(torque(use));
metrics.TorqueRippleRMS_Nm = std(torque(use),1);
metrics.CurrentRMSMax_A = max(rms(iWin,1));
metrics.Group2CurrentRMSMax_A = NaN;
if dual, metrics.Group2CurrentRMSMax_A=max(rms(iWin(:,4:6),1)); end
metrics.CurrentPeak_A = max(abs(i),[],'all');
ordered = sort(abs(iWin),1);
metrics.CurrentP95_A = max(ordered(ceil(0.95*size(ordered,1)),:));
metrics.DQErrorRMS_A = max(rms(tracking(use,:),1));
metrics.IdMean_A = mean(id(use));
metrics.MarginMin = 1-max(dq(use,7));
metrics.Copper_W = (P.Rs*(~dual)+P.RsSix*dual)*mean(sum(iWin.^2,2));
metrics.ConductionProxy_W = (1+double(openEnd))*P.Ron_sw*mean(sum(iWin.^2,2));
metrics.Settle95_s = NaN;
metrics.Overshoot_rpm = NaN;
[metrics.LoadTorqueSettle95_s,metrics.LoadTorqueOvershoot_Nm]=calc_load_response(t,torque,speed,P);
eventTime = P.ramp_s;
if P.speed_step_s<P.t_stop, eventTime=P.speed_step_s; end
event = find(t>=eventTime,1);
if ~isempty(event)
    target = reference(end);
    change = target-reference(max(1,event-1));
    if P.speed_step_s>=P.t_stop, change = target; end
    if abs(change)>eps
        last = find(abs(speedError(event:end))>0.05*abs(change),1,'last');
        if isempty(last), metrics.Settle95_s=0;
        elseif event+last<=numel(t), metrics.Settle95_s=t(event+last)-eventTime; end
        metrics.Overshoot_rpm=max(0,max(sign(change)*(speed(event:end)-target)));
    end
end

pole = zeros(numel(t),3*bridgeCount);
for j = 1:size(pole,2), pole(:,j) = values(out.(sprintf('pole%d',j)),t); end
if openEnd
    windingVoltage = pole(:,1:3)-pole(:,4:6);
elseif delta
    windingVoltage = pole-pole(:,[2 3 1]);
else
    windingVoltage = pole(:,1:3)-values(out.neutral1,t);
end

u0 = mean(windingVoltage,2);
i0 = mean(i(:,1:3),2);
chassis = mean(pole,2); % All motor terminals, relative to ideal primary DC-.
metrics.U0RMS_V = rms(u0(use));
metrics.I0RMS_A = rms(i0(use));
metrics.CMRMS_V = rms(chassis(use));
metrics.CMPeak_V = max(abs(chassis(use)));
metrics.CMPP_V = max(chassis(use))-min(chassis(use));
metrics.CMdVdtProxy_V_per_us = max(abs(diff(chassis(use))))/P.Ts_sim/1e6;
metrics.PBridge1_W = mean(bus(use).*values(out.idc1,t,use));
metrics.PBridge2_W = NaN;
dcPower = bus.*values(out.idc1,t);
if bridgeCount==2
    secondBus = bus;
    if P.supply>1, secondBus=values(out.bus2,t); end
    bridge2 = secondBus.*values(out.idc2,t);
    metrics.PBridge2_W = mean(bridge2(use));
    dcPower = dcPower+bridge2;
end
metrics.Regen_J = trapz(t,max(0,-dcPower));
metrics.ShaftElectromagnetic_W = mean(torque(use).*wm(use));
metrics.DCMean_W = mean(dcPower(use));
metrics.PowerBalanceResidual_W = metrics.DCMean_W - metrics.ShaftElectromagnetic_W - metrics.Copper_W;
metrics.PowerBalanceValid = abs(metrics.PowerBalanceResidual_W) < ...
    max(35,0.08*max(abs(metrics.DCMean_W),abs(metrics.ShaftElectromagnetic_W)));
metrics.CurrentLimitExceeded = metrics.CurrentPeak_A > P.I_max_pk/(1+double(dual));
if delta
    line=[values(out.line1,t) values(out.line2,t) values(out.line3,t)];
    metrics.LineCurrentPeak_A=max(abs(line),[],'all');
    metrics.LineCurrentWindowPeak_A=max(abs(line(use,:)),[],'all');
    metrics.LineCurrentRMSMax_A=max(rms(line(use,:),1));
    metrics.DeltaKCLMaxError_A=max(abs(line-i+i(:,[3 1 2])),[],'all');
    metrics.ConductionProxy_W=P.Ron_sw*mean(sum(line(use,:).^2,2));
    metrics.CurrentLimitExceeded=metrics.LineCurrentPeak_A>P.I_max_pk;
end
gates = values(out.gates,t);
assert(~any(gates(:,1:3)+gates(:,4:6)>1,'all') && ...
    ~any(gates(:,7:9)+gates(:,10:12)>1,'all'), 'Gate overlap detected.');
metrics.GateTransitions_per_s = nnz(diff(gates(use,1:6*bridgeCount)))/P.t_meas;

analyzable = abs(mean(speedError(use)))<1 && metrics.SpeedErrorRMS_rpm<2 && ...
    all(reference(use)==reference(end));
fund = abs(reference(end))*P.p/60;
[thd, wide, hz, spectrum] = spectrum_metrics(iWin, P.Ts_sim, fund, analyzable);
metrics.THD5k_pct = thd;
metrics.Nonfundamental50k_pct = wide;
metrics.SpectralValid = isfinite(thd);
metrics.SteadyValid = metrics.SpeedErrorRMS_rpm<2 && ...
    abs(metrics.Torque_Nm-metrics.ShaftBalance_Nm)<max(0.25,0.02*abs(metrics.ShaftBalance_Nm));
n = nnz(use);
zeroSpectra = fft([i0(use) u0(use) chassis(use)])/n;
zeroSpectra = sqrt(2)*abs(zeroSpectra(1:numel(hz),:));
zeroSpectra(1,:)=zeroSpectra(1,:)/sqrt(2);
if mod(n,2)==0, zeroSpectra(end,:)=zeroSpectra(end,:)/sqrt(2); end
trace = struct('t',t,'i',i,'speed',speed,'reference',reference,'torque',torque, ...
    'i0',i0,'u0',u0,'chassis',chassis,'dcPower',dcPower,'hz',hz, ...
    'spectrum',spectrum,'zeroSpectra',zeroSpectra, 'sourceCommit',P.srcCommit);
end

function data = logged_signals(out,topology)
% Copying independent plants into one Variant renames duplicate To Workspace
% variables. The sink block name carries the physical measurement identity.
fields = who(out);
if ismember('iabc',fields)
    data=out;
    return;
end
choices={'STAR','OPEN_END','DUAL_THREE_PHASE','DELTA'};
model=char(out.SimulationMetadata.ModelInfo.ModelName);
subsystem=[model '/Topology/' choices{topology}];
names={'iabc','wm','theta','dq','gates','speed_ref','load_ref','bus','idc1', ...
    'pole1','pole2','pole3'};
if ismember(topology,[2 3]), names=[names {'idc2','pole4','pole5','pole6'}]; end
if ismember(topology,[1 3]), names{end+1}='neutral1'; end
if topology==3, names{end+1}='neutral2'; end
if topology==4, names=[names {'line1','line2','line3'}]; end
data=struct;
for k=1:numel(names)
    name=names{k};
    variable=get_param([subsystem '/Log_' name],'VariableName');
    assert(ismember(variable,fields),'Missing logged %s (%s).',name,variable);
    data.(name)=out.get(variable);
end
end

function x = values(series,t,mask)
x = squeeze(double(series.Data));
if size(x,1)~=numel(series.Time), x=x.'; end
if ~isequal(t,series.Time(:))
    [time,idx] = unique(series.Time(:),'last');
    x = interp1(time,x(idx,:),t,'linear');
end
if nargin>2, x=x(mask,:); end
end

function [low,wide,hz,power] = spectrum_metrics(x,dt,fe,valid)
n=size(x,1);
df=1/(n*dt);
ft=fft(x)/n;
power=2*abs(ft(1:floor(n/2)+1,:)).^2;
power(1,:)=power(1,:)/2;
if mod(n,2)==0, power(end,:)=power(end,:)/2; end
hz=(0:floor(n/2)).'*df;
low=NaN;
wide=NaN;
k=round(fe/df);
if ~valid || k<1 || abs(fe/df-k)>1e-5 || hz(end)<50000, return; end
denominator=power(k+1,:);
if any(denominator<=eps), return; end
harmonics=(2:floor(5000/fe))*k+1;
components=find(hz>0 & hz<=50000+eps(50000)*16);
components(components==k+1)=[];
low=max(100*sqrt(sum(power(harmonics,:),1)./denominator));
wide=max(100*sqrt(sum(power(components,:),1)./denominator));
end
