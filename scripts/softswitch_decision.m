function [targetMode, alphaTarget, vMarginRatio] = softswitch_decision(wm, teEst, vMagEst, bus, t, cfg)
%SOFTSWITCH_DECISION Efficiency-optimal Star <-> Open-End mode decision module.
%#codegen
% cfg = [autoEnable, forceModeInit, forceSwitchTime_s, forceModeAfter, ...
%        mMax, vThreshUp, vThreshDown, minDwell_s, alphaOEW, tStep]
% targetMode: 1 = Star (Elec or MechBypass), 2 = Open-End
autoEnable      = cfg(1);
forceModeInit   = cfg(2);
forceSwitchTime = cfg(3);
forceModeAfter  = cfg(4);
mMax            = cfg(5);
vThreshUp       = cfg(6); % e.g. 0.92 of Vy_lim to trigger Star -> OEW
vThreshDown     = cfg(7); % e.g. 0.84 of Vy_lim to allow OEW -> Star
minDwell_s      = cfg(8);
alphaOEW        = cfg(9);
Ts              = cfg(10);

persistent modeState dwellTimer
if isempty(modeState)
    modeState = forceModeInit;
    dwellTimer = minDwell_s;
end

bus = max(bus, 1);
Vy_lim = mMax * bus / sqrt(3);
vMarginRatio = vMagEst / max(Vy_lim, 1);

if autoEnable < 0.5
    % Deterministic scripted mode transition for switching-level acceptance tests
    if t >= forceSwitchTime
        modeState = forceModeAfter;
    else
        modeState = forceModeInit;
    end
else
    % Automatic efficiency-optimal & voltage-boundary decision with hysteresis
    dwellTimer = dwellTimer + Ts;
    rpm = abs(wm) * 30 / pi;
    % Efficiency crossover proxy from P14 map: above ~5200 rpm at high torque or
    % whenever fundamental voltage reaches vThreshUp * Vy_lim, Star enters FW
    % and OEW has strictly lower total loss + wider torque capability.
    highSpeedNeed = (vMarginRatio >= vThreshUp) || (rpm >= 6200 && abs(teEst) >= 120);
    lowSpeedSafe  = (vMarginRatio <= vThreshDown) && (rpm <= 5400 || abs(teEst) <= 95);

    if modeState == 1
        if vMarginRatio >= 0.96 || (highSpeedNeed && dwellTimer >= minDwell_s)
            modeState = 2;
            dwellTimer = 0;
        end
    else
        if lowSpeedSafe && dwellTimer >= minDwell_s
            modeState = 1;
            dwellTimer = 0;
        end
    end
end

targetMode = modeState;
if targetMode == 1
    alphaTarget = 1.0;
else
    % Clamp optimal alpha within feasible [1 - Vy_lim/vMag, Vy_lim/vMag]
    if alphaOEW > 0
        alphaTarget = alphaOEW;
    else
        % Auto optimal alpha: maximize INV1 share up to Vy_lim/vMag, min 0.5
        aMax = min(1.0, Vy_lim / max(vMagEst, 1));
        alphaTarget = max(0.5, min(0.85, aMax));
    end
end
end
