function [contact,inv2Permit,state]=star_oew_bypass(request,winding,contactI,contactV)
%STAR_OEW_BYPASS Low-current mechanical transfer with electrical isolation.
%#codegen
persistent mode good ticks
if isempty(mode), mode=0; good=0; ticks=0; end
lowI=max(abs(winding))<=5;
lowContactI=max(abs(contactI))<=5;
lowContactV=max(abs(contactV))<=5;
ticks=ticks+1;
qualify=lowI && lowContactI && lowContactV;
if mode==0
    % The pre-transfer arm permits an unloaded ripple current. The actual
    % contact motion still requires all three currents below the ZCS limit.
    qualify=max(abs(winding))<=15 && lowContactI;
end
if qualify, good=good+1; else, good=0; end
if mode==0 && request>0.5 && good>=4
    mode=1; ticks=0; good=0;
elseif mode==1 && (request<=0.5 || max(abs(winding))>15 || ticks>=35)
    mode=3; ticks=0;
elseif mode==1 && good>=2
    mode=2; ticks=0;
elseif mode==2 && request<=0.5 && lowI && lowContactI
    mode=3; ticks=0;
elseif mode==3 && ticks>=2
    mode=0; ticks=0;
end
contact=double(mode==2);
inv2Permit=mode==0;
state=mode;
end
