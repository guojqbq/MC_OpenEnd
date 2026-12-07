function g = drive_pwm(command, t, f, deadtime, paired, step)
%DRIVE_PWM Two-level bridge switching states with non-overlapping gates.
%#codegen
phase = mod(t*f,1);
if paired
    % Dwell for two differential active states (+1,-1,0 and permutations).
    % Each active state has a matching number of high poles on the two
    % bridges. The triangular carrier centers the active and zero dwells.
    demand = command(1:3);
    [~, dominant] = max(abs(demand));
    others = zeros(2,1);
    j = 0;
    for leg = 1:3
        if leg ~= dominant
            j = j+1;
            others(j) = leg;
        end
    end
    a = abs(demand(others(1)));
    b = abs(demand(others(2)));
    z = min(abs(command(7)),max(0,1-a-b));
    now = paired_state(phase,a,b,z,dominant,others,demand,command(7));
else
    carrier = 1-abs(2*phase-1);
    now = command(1:6) > carrier | command(1:6) >= 1;
end

% At each actual commanded transition, turn off the old device immediately.
% A second transition during blanking restarts the wait on that leg.
persistent previous age
if isempty(previous)
    previous = false(6,1);
    age = zeros(6,1);
end
age = age+step;
age(now~=previous) = 0;
previous = now;
enabled = age+step*1e-8>=deadtime;
high = now & enabled;
low = ~now & enabled;
g = double([high(1:3); low(1:3); high(4:6); low(4:6)]);
end

function state = paired_state(phase,a,b,z,dominant,others,demand,common)
x = 1-abs(2*phase-1);
state = false(6,1);
if x < a+b
    leg = others(1);
    if x >= a, leg = others(2); end
    if demand(dominant) > 0
        state(dominant) = true;
        state(leg+3) = true;
    else
        state(dominant+3) = true;
        state(leg) = true;
    end
elseif x < a+b+z
    if common > 0, state(1:3) = true; else, state(4:6) = true; end
end
end
