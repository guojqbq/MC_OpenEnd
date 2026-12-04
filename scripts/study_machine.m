function M = study_machine(P,topology,bus,turns,mode,supply)
%STUDY_MACHINE Per-winding quantities on a common three-phase dq base.
% DTP dq currents are sums of both groups, whose line currents are half.
arguments
    P struct
    topology (1,1) string
    bus (1,1) double {mustBePositive} = 844
    turns (1,1) double {mustBePositive} = 1
    mode (1,1) string = "S1"
    supply (1,1) string = "shared"
end
names=["Y","Delta","OEW","DTP"];
index=find(names==topology);
assert(isscalar(index),'Unknown topology %s.',topology);
vFactors=[1/sqrt(3),1,1,1/sqrt(3)];
lineFactors=[1,sqrt(3),1,0.5];
positions=[6,6,12,12];
vFactor=vFactors(index);
bridgeBus=bus;
if supply=="split"
    assert(index>=3,'Only dual-bridge topologies can use split links.');
    bridgeBus=bus/2;
else
    assert(supply=="shared",'Unknown supply boundary.');
end
if topology=="OEW"
    if mode=="S0", vFactor=2/sqrt(3); end
    if mode=="S2", vFactor=0.95; end % additional 5% dwell reserve, sensitivity
end
M=struct('Topology',topology,'Bus_V',bus,'BridgeBus_V',bridgeBus,'Turns',turns, ...
    'Mode',mode,'Supply',supply,'R',P.Rs*turns^2,'Ld',P.Ld*turns^2, ...
    'Lq',P.Lq*turns^2,'L0',P.L0*turns^2,'Flux',P.psi_f*turns,'p',P.p, ...
    'B',P.B,'Vlimit',P.m_max*vFactor*bridgeBus,'LineFactor',lineFactors(index), ...
    'Positions',positions(index),'DemagLimit',0.85*P.I_max_pk/turns, ...
    'PeakCopperCurrent',P.I_max_pk/turns,'ContinuousCopperCurrent',P.I_rated_pk/turns);
end
