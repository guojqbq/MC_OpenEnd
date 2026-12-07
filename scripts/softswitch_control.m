function [pwmCmd, diagOut] = softswitch_control(iabc, wm, theta, speedRef, loadRef, bus, alpha, inv2Mode, kDc, c)
%SOFTSWITCH_CONTROL Unified dq0 FOC + MTPA/FW + Voltage Allocation + Zero-Sequence Control.
% Keeps speed and dq current integrators 100% continuous across all topology transitions!
%#codegen
% c = [Ts, poles, Rs, Ld, Lq, flux, L0, Imax, wc, J, B, margin, speedGain, ...
%      lead, weakenGain, initId, initIq, mtpaEnable, zeroCtrlGain]
Ts         = c(1);
poles      = c(2);
Rs         = c(3);
Ld         = c(4);
Lq         = c(5);
flux       = c(6);
L0         = c(7);
Imax       = c(8);
wc         = c(9);
J          = c(10);
B          = c(11);
margin     = c(12);
speedGain  = c(13);
lead       = c(14);
weakenGain = c(15);
initId     = c(16);
initIq     = c(17);
mtpaEnable = c(18);
zeroGain   = c(19);

persistent speedI currentI fieldI zeroI
if isempty(speedI)
    speedI = 0;
    currentI = zeros(2, 1);
    if isfinite(initId) && isfinite(initIq)
        currentI = Rs * [initId; initIq];
    end
    fieldI = 0;
    zeroI = 0;
end

we = poles * wm;
thetaE = poles * theta;
axis = [0; -2*pi/3; 2*pi/3];
angle = thetaE + axis;
dq = (2/3) * [cos(angle).'; -sin(angle).'] * iabc(1:3);
i0 = (iabc(1) + iabc(2) + iabc(3)) / 3;

bus = max(bus, 1);
Vy_lim = margin * bus / sqrt(3);

% Continuous effective voltage ceiling as a function of active mode & alpha:
%   - When K_dc == 0 (Star): Vy_lim = margin*bus/sqrt(3)
%   - When inv2Mode == 4 (S1 paired): margin*bus
%   - When K_dc == 1 & carrier allocation alpha: min(Vy_lim/max(alpha,1e-3), Vy_lim/max(1-alpha,1e-3))
%     capped at margin*bus (shared-bus zero-sequence-aligned linear envelope)
if kDc < 0.5
    vLimit = Vy_lim;
elseif inv2Mode == 4
    vLimit = margin * bus;
else
    aMaxDom = max(alpha, 1 - alpha);
    vLimit = min(margin * bus, Vy_lim / max(aMaxDom, 0.5));
end

% Speed loop -> torque command
errorW = speedRef * pi / 30 - wm;
torqueCmd = loadRef + B * wm + 1.6 * J * speedGain * errorW + speedI;

% MTPA + closed-loop Field Weakening id reference
idBias = 0;
if isfinite(initId) && mtpaEnable < 0.5
    idBias = initId;
elseif mtpaEnable >= 0.5
    % Analytical IPMSM MTPA estimate for current iq
    iqEst = max(-Imax, min(Imax, torqueCmd / max(1.5 * poles * flux, 1e-3)));
    dL = Ld - Lq; % negative for IPMSM
    if abs(dL) > 1e-9
        idMtpa = (flux - sqrt(flux^2 + 8 * (dL^2) * (iqEst^2))) / (4 * (-dL));
        idBias = max(-0.65 * Imax, min(0, idMtpa));
    end
end

idRef = max(-0.95 * Imax, min(0, idBias + fieldI));
torquePerAmp = 1.5 * poles * (flux + (Ld - Lq) * idRef);
iqMax = sqrt(max(0, Imax^2 - idRef^2));
iqRef = min(max(torqueCmd / torquePerAmp, -iqMax), iqMax);
speedI = speedI + Ts * (J * speedGain^2 * errorW + speedGain * (torquePerAmp * iqRef - torqueCmd));

% Unified dq current PI + decoupling feedforward (continuous across topology switch!)
req = [idRef; iqRef];
errI = req - dq;
prop = wc * [Ld; Lq] .* errI;
ff = we * [-Lq * dq(2); Ld * dq(1) + flux];
desired = prop + currentI + ff;
vMag = norm(desired);
clipped = desired * min(1, vLimit / max(vMag, eps));
currentI = currentI + Ts * (wc * Rs * errI + wc * (clipped - desired));

% Field-weakening outer integrator
headroom = vLimit - vMag;
fieldI = min(0, max(min(0, -0.85 * Imax - idBias), fieldI + Ts * weakenGain * headroom));

% Inverse Park with digital delay angle lead
phase = angle + lead * we;
v_abc = cos(phase) * clipped(1) - sin(phase) * clipped(2);

% Zero-sequence closed-loop controller (active whenever shared DC bus K_dc == 1)
if kDc > 0.5
    v0Limit = 0.25 * bus;
    v0Req = -zeroGain * wc * L0 * i0 + zeroI;
    v0 = min(max(v0Req, -v0Limit), v0Limit);
    zeroI = zeroI + Ts * (-zeroGain * wc * Rs * i0 + wc * (v0 - v0Req));
else
    v0 = 0;
    zeroI = 0;
end

% Voltage allocation module:
%   u1 - u2 = v_abc (EXACTLY INVARIANT to alpha!)
pwmCmd = zeros(8, 1);
pwmCmd(8) = inv2Mode;

if inv2Mode == 4
    % S1 paired zero-sequence-free modulation (reused from drive_control.m)
    pwmCmd(1:3) = v_abc / bus;
    pwmCmd(7) = v0 / bus;
else
    u1 = alpha * v_abc;
    u2 = -(1 - alpha) * v_abc;
    if kDc < 0.5
        % Isolated / floating neutral (Star modes): INV1 runs standard centered SVPWM
        pwmCmd(1:3) = svm_duty(u1, bus);
        pwmCmd(4:6) = [0; 0; 0];
    else
        % Shared DC bus active (DC_SYNC, RAMP_TO_OEW, OPEN_END, RAMP_TO_STAR, DC_OPEN):
        % Apply IDENTICAL common-mode centering offset to BOTH bridges so average
        % zero-sequence voltage (mean(d1) - mean(d2))*bus = v0 identically for ANY alpha!
        if alpha >= 0.5
            vcm = -(max(u1) + min(u1)) / 2;
        else
            vcm = -(max(u2) + min(u2)) / 2;
        end
        d1 = 0.5 + (u1 + vcm + 0.5 * v0) / bus;
        d2 = 0.5 + (u2 + vcm - 0.5 * v0) / bus;
        pwmCmd(1:3) = min(1, max(0, d1));
        pwmCmd(4:6) = min(1, max(0, d2));
    end
    pwmCmd(7) = v0 / bus;
end

teEst = 1.5 * poles * (flux + (Ld - Lq) * dq(1)) * dq(2);
diagOut = [dq(1); dq(2); idRef; iqRef; vMag; vLimit; teEst; i0; v0];
end

function duty = svm_duty(voltage, bus)
offset = (max(voltage) + min(voltage)) / 2;
duty = min(1, max(0, 0.5 + (voltage - offset) / bus));
end
