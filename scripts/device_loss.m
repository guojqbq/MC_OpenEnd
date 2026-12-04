function loss=device_loss(M,D,peak,parallel,fsw,deadtime,unbalance)
%DEVICE_LOSS Sinusoidal-current inverter estimate and conservative Tj screen.
% Hard switching per commutating leg per carrier. S1 coordinates three out
% of six legs in a carrier, excluding inter-sector edge changes.
arguments
    M struct
    D table
    peak (:,1) double
    parallel (1,1) double {mustBePositive}
    fsw (1,1) double {mustBePositive}
    deadtime (1,1) double {mustBeNonnegative}
    unbalance (1,1) double {mustBeNonnegative} = 0
end
assert(height(D)==1);
theta=(0:47)*2*pi/48;
wave=peak.*abs(sin(theta))/parallel;
factor=1;
if M.Topology=="OEW" && M.Mode=="S1", factor=0.5; end
if M.Topology=="OEW" && M.Mode=="S2", factor=0.75; end
legs=M.Positions/2;
R=interp1([25 D.RdsHigh_C],[D.Rds25_Ohm D.RdsHigh_Ohm],min(125,D.RdsHigh_C));
[eOn,eOff,eRec]=switching_energy(D,wave,M.BridgeBus_V);
loss.On_W=legs*parallel*fsw*factor*mean(eOn,2);
loss.Off_W=legs*parallel*fsw*factor*mean(eOff,2);
loss.Recovery_W=legs*parallel*fsw*factor*mean(eRec,2);
chargeRecovery=loss.Recovery_W;
chargeRecovery(isnan(chargeRecovery))=0;
duty=min(0.5,2*deadtime*fsw*factor);
loss.Conduction_W=legs*parallel*R*mean(wave.^2,2)*(1-duty);
loss.Deadtime_W=legs*parallel*D.Diode_V*mean(wave,2)*duty;
loss.Gate_W=repmat(M.Positions*parallel*D.Qg_C*D.GateSwing_V*fsw*factor,size(peak));
loss.Aux_W=repmat(10+legs,size(peak));
loss.Inverter_W=loss.Conduction_W+loss.Deadtime_W+loss.On_W+loss.Off_W+ ...
    chargeRecovery+loss.Gate_W+loss.Aux_W;
position=(loss.Inverter_W-loss.Gate_W-loss.Aux_W)/(M.Positions*parallel);
loss.Tj_C=90+D.RthJC_KperW*position*(1+unbalance)^2;
loss.EffectiveRds_Ohm=R/parallel;
loss.EventCurrentAboveAnchor=peak*(1+unbalance)/parallel>D.Test_A;
loss.VoltageScaled=M.BridgeBus_V~=D.Test_V;
loss.HardSwitchPairs_per_s=repmat(legs*fsw*factor,size(peak));
end
