function [settled,overshoot] = calc_load_response(t,torque,speedRpm,P)
%CALC_LOAD_RESPONSE Settling and overshoot of carrier-averaged torque.
settled=NaN;
overshoot=NaN;
event=find(t>=P.load_step_s,1);
delta=P.load_after_Nm-P.T_ref_Nm;
if isempty(event) || abs(delta)<eps, return; end
averageTorque=movmean(torque,[P.nStepPerPwm-1 0]);
final=t>=t(end)-P.t_meas;
target=P.load_after_Nm+P.B*mean(speedRpm(final))*pi/30;
after=averageTorque(event:end);
unsatisfied=find(abs(after-target)>0.05*abs(delta),1,'last');
if isempty(unsatisfied)
    settled=0;
elseif event+unsatisfied<=numel(t)
    settled=t(event+unsatisfied)-P.load_step_s;
end
overshoot=max(0,max(sign(delta)*(after-target)));
end
