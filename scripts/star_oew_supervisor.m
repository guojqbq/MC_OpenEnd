function command=star_oew_supervisor(request,alphaTarget,allowStar,c)
%STAR_OEW_SUPERVISOR Sampled topology commands with hold and slew limits.
% c = [carrier period, full ramp time, minimum dwell, initial mode].
% Modes 1 to 4 indicate STAR, releasing STAR, OEW and acquiring STAR.
%#codegen
persistent alpha blend state elapsed
if isempty(state)
    state=1+2*(c(4)>0);
    alpha=1+(alphaTarget-1)*(state==3);
    blend=double(state==3);
    elapsed=0;
end
elapsed=elapsed+c(1);
wantOpen=request>0 || ~allowStar;
if (state==1 && wantOpen && (elapsed>=c(3) || ~allowStar)) || (state==4 && wantOpen)
    state=2;
elseif (state==3 && ~wantOpen && elapsed>=c(3)) || (state==2 && ~wantOpen)
    state=4;
end
slew=c(1)/max(c(1),c(2));
if state==2 || state==3
    goal=min(1,max(0,alphaTarget));
    alpha=alpha+min(slew,max(-slew,goal-alpha));
    blend=min(1,blend+slew);
    if state==2 && blend==1 && abs(alpha-goal)<1e-12
        state=3;
        elapsed=0;
    end
elseif state==4
    alpha=min(1,alpha+slew);
    blend=max(0,blend-slew);
    if alpha==1 && blend==0
        state=1;
        elapsed=0;
    end
end
command=[alpha;blend;state];
end
