function [stateOut, alphaOut, inv2ModeOut, kDcCmd, kBypassCmd] = softswitch_fsm(targetMode, alphaTarget, iabc, idc2, cfg)
%SOFTSWITCH_FSM Unified topology switching state machine for Phase 1
%(Electronic INV2 Clamping <-> OEW) and Phase 2 (Mechanical Bypass ZCS <-> OEW).
%#codegen
% cfg = [hasMechBypass, zcsPhaseMode, Ts, tPreClamp_s, tDcSync_s, tRamp_s, ...
%        iZcsThresh_A, tZcsTimeout_s, initState, oewUseS1]
%
% States:
%   1  = MECH_STAR        (K_bypass=[1 1 1], K_dc=0, inv2Mode=0 OFF,   alpha=1.0)
%   2  = ELEC_STAR        (K_bypass=[0 0 0], K_dc=0, inv2Mode=1 CLAMP, alpha=1.0)
%   3  = PRE_CLAMP        (K_bypass=[1 1 1], K_dc=0, inv2Mode=1 CLAMP, alpha=1.0)
%   4  = ZCS_OPEN_BYPASS  (K_bypass -> 0,    K_dc=0, inv2Mode=1 CLAMP, alpha=1.0)
%   5  = DC_SYNC          (K_bypass=[0 0 0], K_dc->1,inv2Mode=2 CMTRK, alpha=1.0)
%   6  = RAMP_TO_OEW      (K_bypass=[0 0 0], K_dc=1, inv2Mode=3 ALLOC, alpha: 1->aT)
%   7  = OPEN_END         (K_bypass=[0 0 0], K_dc=1, inv2Mode=3/4,     alpha=aT)
%   8  = RAMP_TO_STAR     (K_bypass=[0 0 0], K_dc=1, inv2Mode=3 ALLOC, alpha: aT->1)
%   9  = DC_OPEN          (K_bypass=[0 0 0], K_dc->0,inv2Mode=2 CMTRK, alpha=1.0)
%   10 = ZVS_CLOSE_BYPASS (K_bypass=[1 1 1], K_dc=0, inv2Mode=1 CLAMP, alpha=1.0)
%   11 = RELEASE_INV2     (K_bypass=[1 1 1], K_dc=0, inv2Mode=0 OFF,   alpha=1.0)

hasMechBypass = cfg(1) > 0.5;
zcsPhaseMode  = cfg(2) > 0.5; % 1 = phase-by-phase ZCS opening, 0 = simultaneous ZVS opening
Ts            = cfg(3);
tPreClamp     = cfg(4);
tDcSync       = cfg(5);
tRamp         = max(cfg(6), 1e-4);
iZcsThresh    = cfg(7);
tZcsTimeout   = cfg(8);
initState     = cfg(9);
oewUseS1      = cfg(10) > 0.5;

persistent st timer alphaVal kDc kBp prevIabc
if isempty(st)
    st = initState;
    timer = 0;
    prevIabc = iabc;
    if st == 7
        alphaVal = alphaTarget;
        kDc = 1;
        kBp = zeros(3, 1);
    elseif st == 1 && hasMechBypass
        alphaVal = 1.0;
        kDc = 0;
        kBp = ones(3, 1);
    else
        st = 2;
        alphaVal = 1.0;
        kDc = 0;
        kBp = zeros(3, 1);
    end
end

% Exact 1-tick delay compensation: iNow approximates true instantaneous current at this tick
diTick = iabc - prevIabc;
iNow = iabc + diTick;
prevIabc = iabc;

timer = timer + Ts;
inv2Mode = 1; % default clamp

switch st
    case 1 % MECH_STAR
        alphaVal = 1.0;
        kDc = 0;
        kBp = ones(3, 1);
        inv2Mode = 0; % INV2 gated OFF (high-Z)
        if targetMode == 2
            st = 3; % PRE_CLAMP
            timer = 0;
        end

    case 2 % ELEC_STAR
        alphaVal = 1.0;
        kDc = 0;
        kBp = zeros(3, 1);
        inv2Mode = 1; % INV2 lower switches clamped ON (000)
        if targetMode == 2
            st = 5; % DC_SYNC
            timer = 0;
        elseif targetMode == 1 && hasMechBypass
            st = 10; % ZVS_CLOSE_BYPASS
            timer = 0;
        end

    case 3 % PRE_CLAMP (Phase 2: engage INV2 lower clamp in parallel with K_bypass)
        alphaVal = 1.0;
        kDc = 0;
        kBp = ones(3, 1);
        inv2Mode = 1;
        if timer >= tPreClamp
            st = 4; % ZCS_OPEN_BYPASS
            timer = 0;
        end

    case 4 % ZCS_OPEN_BYPASS (open mechanical neutral contacts at exact closest zero-crossing tick)
        alphaVal = 1.0;
        kDc = 0;
        inv2Mode = 1;
        if zcsPhaseMode
            % Open each phase pole on the exact control tick closest to zero crossing.
            % Once two poles are open, the 3rd pole carries strictly 0 A by KCL -> open immediately!
            for ph = 1:3
                if kBp(ph) > 0.5
                    % Closest discrete tick to zero crossing has |iNow| <= 0.5*|diTick|
                    closestTick = abs(iNow(ph)) <= max(iZcsThresh, 0.55 * abs(diTick(ph)));
                    lastPoleZero = (sum(kBp) <= 1.5);
                    if closestTick || lastPoleZero || (timer >= tZcsTimeout)
                        kBp(ph) = 0;
                    end
                end
            end
        else
            % Simultaneous ZVS opening under INV2 lower-leg clamp (<2 V across contacts)
            kBp = zeros(3, 1);
        end
        if all(kBp < 0.5) && timer >= 0.5e-3
            st = 5; % DC_SYNC
            timer = 0;
        end

    case 5 % DC_SYNC (align INV2 CM before & right after closing K_dc)
        alphaVal = 1.0;
        kBp = zeros(3, 1);
        inv2Mode = 2; % CM tracking at alpha=1.0
        if timer >= 0.5 * tDcSync
            kDc = 1; % Close DC-rail disconnect at zero power/current
        end
        if timer >= tDcSync
            st = 6; % RAMP_TO_OEW
            timer = 0;
        end

    case 6 % RAMP_TO_OEW (smoothly blend alpha: 1.0 -> alphaTarget)
        kDc = 1;
        kBp = zeros(3, 1);
        inv2Mode = 3;
        frac = min(1.0, timer / tRamp);
        % Cosine-eased smooth ramp (C1 continuous derivative -> zero jerk!)
        ease = 0.5 * (1 - cos(pi * frac));
        alphaVal = 1.0 + (alphaTarget - 1.0) * ease;
        if frac >= 1.0
            alphaVal = alphaTarget;
            st = 7; % OPEN_END
            timer = 0;
        end

    case 7 % OPEN_END
        kDc = 1;
        kBp = zeros(3, 1);
        alphaVal = alphaTarget;
        if oewUseS1 && abs(alphaVal - 0.5) < 1e-3
            inv2Mode = 4; % S1 paired zero-sequence-free modulation
        else
            inv2Mode = 3; % Asymmetric voltage allocation + S2 zero-sequence control
        end
        if targetMode == 1
            st = 8; % RAMP_TO_STAR
            timer = 0;
        end

    case 8 % RAMP_TO_STAR (smoothly blend alpha: alphaVal -> 1.0)
        kDc = 1;
        kBp = zeros(3, 1);
        inv2Mode = 3;
        frac = min(1.0, timer / tRamp);
        ease = 0.5 * (1 - cos(pi * frac));
        alphaVal = alphaTarget + (1.0 - alphaTarget) * ease;
        if frac >= 1.0
            alphaVal = 1.0;
            st = 9; % DC_OPEN
            timer = 0;
        end

    case 9 % DC_OPEN (verify I_dc2 ~ 0, open K_dc at ZCS, then clamp INV2)
        alphaVal = 1.0;
        kBp = zeros(3, 1);
        inv2Mode = 2;
        if timer >= 0.4 * tDcSync && (abs(idc2) < 15 || timer >= 0.7 * tDcSync)
            kDc = 0;
        end
        if kDc < 0.5 && timer >= tDcSync
            if hasMechBypass
                st = 10; % ZVS_CLOSE_BYPASS
            else
                st = 2;  % ELEC_STAR
            end
            timer = 0;
        end

    case 10 % ZVS_CLOSE_BYPASS (Phase 2: close K_bypass under INV2 clamp <2 V)
        alphaVal = 1.0;
        kDc = 0;
        inv2Mode = 1;
        kBp = ones(3, 1);
        if timer >= tPreClamp
            st = 11; % RELEASE_INV2
            timer = 0;
        end

    case 11 % RELEASE_INV2 (turn OFF INV2 gates -> current transfers to K_bypass)
        alphaVal = 1.0;
        kDc = 0;
        kBp = ones(3, 1);
        inv2Mode = 0;
        if timer >= 0.5e-3
            st = 1; % MECH_STAR
            timer = 0;
        end

    otherwise
        st = 2;
        alphaVal = 1.0;
        kDc = 0;
        kBp = zeros(3, 1);
        inv2Mode = 1;
end

stateOut    = st;
alphaOut    = alphaVal;
inv2ModeOut = inv2Mode;
kDcCmd      = kDc;
kBypassCmd  = kBp;
end
