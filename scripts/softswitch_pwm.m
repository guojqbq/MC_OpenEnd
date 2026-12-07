function g = softswitch_pwm(command, t, f, deadtime, step)
%SOFTSWITCH_PWM Unified dual-bridge gate generator supporting:
%   inv2Mode = 0 : INV1 SVPWM, INV2 ALL GATES OFF (high-Z, Mechanical Bypass Star)
%   inv2Mode = 1 : INV1 SVPWM, INV2 LOWER 3 SWITCHES CLAMPED ON (Electronic Star)
%   inv2Mode = 2 : INV1 SVPWM, INV2 CM-TRACKING CARRIER PWM (DC_SYNC / DC_OPEN)
%   inv2Mode = 3 : Dual-bridge voltage-allocated carrier PWM (RAMP / OptOEW)
%   inv2Mode = 4 : S1/S2 paired zero-sequence-free modulation (reused from drive_pwm)
%#codegen
phase = mod(t * f, 1);
inv2Mode = round(command(8));

persistent previous age
if isempty(previous)
    previous = false(6, 1);
    age = zeros(6, 1);
end

if inv2Mode == 4
    demand = command(1:3);
    [~, dominant] = max(abs(demand));
    others = zeros(2, 1);
    j = 0;
    for leg = 1:3
        if leg ~= dominant
            j = j + 1;
            others(j) = leg;
        end
    end
    a = abs(demand(others(1)));
    b = abs(demand(others(2)));
    z = min(abs(command(7)), max(0, 1 - a - b));
    now = paired_state(phase, a, b, z, dominant, others, demand, command(7));
else
    carrier = 1 - abs(2 * phase - 1);
    now = false(6, 1);
    now(1:3) = command(1:3) > carrier;
    if inv2Mode == 2 || inv2Mode == 3
        now(4:6) = command(4:6) > carrier;
    else
        % inv2Mode 0 (OFF) or 1 (CLAMP LOW): keep leg state false so transition to clamp is clean
        now(4:6) = false;
    end
end

age = age + step;
age(now ~= previous) = 0;
previous = now;
enabled = age + step * 1e-8 >= deadtime;
high = now & enabled;
low  = ~now & enabled;

% Override INV2 gates cleanly for high-Z (0) or lower-leg clamp (1)
if inv2Mode == 0
    high(4:6) = false;
    low(4:6)  = false;
elseif inv2Mode == 1
    high(4:6) = false;
    low(4:6)  = true; % Continuous lower-switch clamping (zero switching edges!)
end

g = double([high(1:3); low(1:3); high(4:6); low(4:6)]);
end

function state = paired_state(phase, a, b, z, dominant, others, demand, common)
x = 1 - abs(2 * phase - 1);
state = false(6, 1);
if x < a + b
    leg = others(1);
    if x >= a, leg = others(2); end
    if demand(dominant) > 0
        state(dominant) = true;
        state(leg + 3) = true;
    else
        state(dominant + 3) = true;
        state(leg) = true;
    end
elseif x < a + b + z
    if common > 0, state(1:3) = true; else, state(4:6) = true; end
end
end
