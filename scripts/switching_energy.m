function [on,off,recovery]=switching_energy(D,current,bus)
%SWITCHING_ENERGY Double-pulse data scaled to the applied commutation point.
% Single-anchor current/voltage scaling for sensitivity, not a device fit.
% Report out-of-anchor use separately and never infer a missing Erec value.
ratio=abs(current)/D.Test_A;
voltageRatio=abs(bus)/D.Test_V;
on=D.Eon_J.*ratio.*voltageRatio;
off=D.Eoff_J.*ratio.*voltageRatio;
recovery=D.Erec_J.*ratio.*voltageRatio;
end
