function L = softswitch_loss_model(modeName, D1, D2, Ipk, Vph, Vdc, fsw, deadtime, opts)
%SOFTSWITCH_LOSS_MODEL Explicit inverter & bypass loss decomposition across
%PhysicalStar, ElectronicStar, MechBypassStar, FixedOEW_S1, FixedOEW_S2,
%FixedOEW_S0, and OptimizedOEW (with continuous voltage allocation alpha).
%
%   D1, D2 : 1-row device tables (from study_devices() or explicit IGBT struct)
%   Ipk    : (N,1) phase current peak (A)
%   Vph    : (N,1) fundamental phase voltage peak (V)
%   Vdc    : scalar DC bus voltage (V)
%   fsw    : scalar PWM carrier frequency (Hz)
%   deadtime : scalar blanking time (s)
%   opts   : struct with optional fields:
%              .alpha      - voltage allocation to INV1 in [0,1] (vector or scalar)
%              .R_bypass   - mechanical bypass contact resistance per phase (Ohm, default 0.5e-3)
%              .P_coil     - mechanical contactor coil holding power (W, default 0 for latching; sensitivity 5 W)
%              .s1_edge_factor - commutating leg ratio per carrier for S1 (default 4/6 = 0.6667 actual carrier-centered; 0.5 ideal)
%              .dpwm_enable - enable 60-deg DPWM1 switching reduction on clamped/saturated bridge (default true for OptimizedOEW)
%              .Tc_C       - heatsink/case temperature (C, default 90)
%              .m_max      - linear modulation margin (default 0.95)
arguments
    modeName (1,1) string
    D1
    D2
    Ipk (:,1) double
    Vph (:,1) double
    Vdc (1,1) double {mustBePositive}
    fsw (1,1) double {mustBePositive}
    deadtime (1,1) double {mustBeNonnegative}
    opts struct = struct()
end

if ~isfield(opts, 'R_bypass'), opts.R_bypass = 0.5e-3; end
if ~isfield(opts, 'P_coil'), opts.P_coil = 0; end
if ~isfield(opts, 's1_edge_factor'), opts.s1_edge_factor = 4/6; end
if ~isfield(opts, 'dpwm_enable'), opts.dpwm_enable = true; end
if ~isfield(opts, 'Tc_C'), opts.Tc_C = 90; end
if ~isfield(opts, 'm_max'), opts.m_max = 0.95; end
if ~isfield(opts, 'alpha'), opts.alpha = 0.5; end

n = numel(Ipk);
theta = (0:47) * 2 * pi / 48;
wave = abs(Ipk) .* abs(sin(theta)); % (n x 48)
Irms2 = mean(wave.^2, 2);           % = 0.5 * Ipk.^2
Iavg = mean(wave, 2);               % = (2/pi) * Ipk
Vy_lim = opts.m_max * Vdc / sqrt(3);

% Base per-3-leg switching energies for INV1 and INV2 at full fsw (3 legs commutating)
[eOn1, eOff1, eRec1] = bridge_sw_energy(D1, wave, Vdc);
[eOn2, eOff2, eRec2] = bridge_sw_energy(D2, wave, Vdc);
eRec1(isnan(eRec1)) = 0;
eRec2(isnan(eRec2)) = 0;

Psw1_full = 3 * fsw * mean(eOn1 + eOff1 + eRec1, 2);
Pon1_full = 3 * fsw * mean(eOn1, 2);
Poff1_full = 3 * fsw * mean(eOff1, 2);
Prec1_full = 3 * fsw * mean(eRec1, 2);

Psw2_full = 3 * fsw * mean(eOn2 + eOff2 + eRec2, 2);
Pon2_full = 3 * fsw * mean(eOn2, 2);
Poff2_full = 3 * fsw * mean(eOff2, 2);
Prec2_full = 3 * fsw * mean(eRec2, 2);

% DPWM1 switching factor: clamping 60 deg around phase current peak (PF ~ 0.8-1.0)
% removes the highest-current 1/3 of carrier cycles: integral of |sin(theta)| over
% non-clamped 120 deg is (1 - 0.5) = 0.50 of full wave at PF=1, conservatively 0.62
% across realistic motor power factor angles.
dpwmFactor = 0.62;

% Conduction loss per 3-leg bridge (100% duty conducting through channel/CE)
Pcond1_base = bridge_cond_loss(D1, Irms2, Iavg);
Pcond2_base = bridge_cond_loss(D2, Irms2, Iavg);

% Gate charge loss per 3-leg bridge (6 switches) at full fsw
Pgate1_full = 6 * D1.Qg_C * D1.GateSwing_V * fsw;
Pgate2_full = 6 * D2.Qg_C * D2.GateSwing_V * fsw;

% Deadtime conduction duty at full fsw
duty_full = min(0.5, 2 * deadtime * fsw);
Pdead1_full = 3 * D1.Diode_V * Iavg * duty_full;
Pdead2_full = 3 * D2.Diode_V * Iavg * duty_full;

% Initialize all output components
z = zeros(n, 1);
f1 = z; f2 = z;              % Effective switching activity multiplier per bridge (0..1)
cond1_en = ones(n, 1);       % Whether INV1 conducts phase current
cond2_en = z;                % Whether INV2 conducts phase current
bypass_en = z;               % Whether mechanical neutral bypass carries current
aux_W = z;
alpha_used = ones(n, 1);

switch modeName
    case "PhysicalStar"
        f1(:) = 1.0;
        f2(:) = 0.0;
        cond2_en(:) = 0.0;
        aux_W(:) = 13.0; % 10 W controller + 3 W INV1 driver bias (matches device_loss.m)
        alpha_used(:) = 1.0;

    case "ElectronicStar"
        % INV1 runs standard 7 kHz SVPWM; INV2 lower 3 switches clamped ON (floating neutral).
        % INV2 switching = 0, deadtime = 0, gate = 0, BUT INV2 conduction = 100% of phase current!
        f1(:) = 1.0;
        f2(:) = 0.0;
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0; % Both bridge gate-driver supplies energized for fast handoff
        alpha_used(:) = 1.0;

    case "ElectronicStar_DPWM"
        % INV1 runs 60-deg DPWM1; INV2 clamped ON (floating neutral).
        f1(:) = dpwmFactor;
        f2(:) = 0.0;
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0;
        alpha_used(:) = 1.0;

    case "MechBypassStar"
        % Mechanical neutral contactor closed, INV2 all 6 gates OFF (high-Z).
        f1(:) = 1.0;
        f2(:) = 0.0;
        cond2_en(:) = 0.0;
        bypass_en(:) = 1.0;
        aux_W(:) = 13.0 + opts.P_coil; % INV2 driver idle/low-power, optional coil power
        alpha_used(:) = 1.0;

    case "FixedOEW_S0"
        % Independent symmetric dual-bridge SVPWM (alpha = 0.5), both bridges switch 100%.
        f1(:) = 1.0;
        f2(:) = 1.0;
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0;
        alpha_used(:) = 0.5;

    case "FixedOEW_S1"
        % Symmetric paired-vector zero-sequence-free modulation (alpha = 0.5).
        % Default s1_edge_factor = 4/6 reflects actual carrier-centered drive_pwm.m
        % (4 leg cycles per carrier across 6 legs); pass 0.5 for P7 ideal baseline.
        f1(:) = opts.s1_edge_factor;
        f2(:) = opts.s1_edge_factor;
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0;
        alpha_used(:) = 0.5;

    case "FixedOEW_S2"
        % Symmetric closed-loop zero-sequence control with dwell reserve (P7 factor = 0.75).
        f1(:) = 0.75;
        f2(:) = 0.75;
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0;
        alpha_used(:) = 0.5;

    case "OptimizedOEW"
        % Continuous voltage allocation alpha in [alpha_min, alpha_max]:
        %   u1 = alpha * u_ref, u2 = -(1 - alpha) * u_ref.
        % For Vph <= Vy_lim and alpha >= 0.999: INV2 clamps (f2 = 0, ElectronicStar/DPWM).
        % For Vph > Vy_lim: INV1 and INV2 share voltage within each bridge's linear limit
        %   alpha_max = min(1, Vy_lim / Vph), alpha_min = max(0, 1 - Vy_lim / Vph).
        % With coordinated discontinuous clamping on the higher-modulation bridge:
        %   - At alpha = alpha_max (INV1 at M1 = m_max), INV1 applies DPWM clamping (f1 = dpwmFactor)
        %     while INV2 supplies only the residual voltage (1 - alpha) * Vph with reduced
        %     modulation-proportional zero-sequence-aligned switching activity.
        %   - At alpha = 0.5, reverts to balanced S1 paired switching (thermal balanced).
        if isscalar(opts.alpha)
            alpha_used(:) = opts.alpha;
        else
            alpha_used = opts.alpha(:);
        end
        clamped2 = (alpha_used >= 0.999) & (Vph <= Vy_lim + 1e-6);
        clamped1 = (alpha_used <= 0.001) & (Vph <= Vy_lim + 1e-6);
        bothActive = ~clamped1 & ~clamped2;

        % When INV2 clamped (alpha = 1): INV1 switches (DPWM if enabled, else SVPWM), INV2 = 0
        if opts.dpwm_enable
            f1(clamped2) = dpwmFactor;
            f2(clamped1) = dpwmFactor;
        else
            f1(clamped2) = 1.0;
            f2(clamped1) = 1.0;
        end
        f2(clamped2) = 0.0;
        f1(clamped1) = 0.0;

        % When both active: smooth physics-grounded transition between balanced S1 (alpha=0.5)
        % and asymmetric DPWM-clamped allocation (alpha -> alpha_max or alpha_min).
        % Let s = |2*alpha - 1| in [0, 1] measure asymmetry.
        % Base S1 total switching effort = 2 * s1_edge_factor (in 3-leg units, e.g. 4/3 = 1.333).
        % Under coordinated asymmetric DPWM (dominant bridge clamped 60 deg, auxiliary bridge
        % supplies residual modulation M_aux = (1-alpha)*Vph/Vy_lim using low-switch clamping
        % / 120-deg clamping when M_aux < 0.5):
        if any(bothActive)
            aB = alpha_used(bothActive);
            vB = Vph(bothActive);
            m1 = min(1.0, aB .* vB / Vy_lim);
            m2 = min(1.0, (1 - aB) .* vB / Vy_lim);
            s = abs(2 * aB - 1); % 0 at symmetric 0.5, -> 1 near single-bridge clamp
            if opts.dpwm_enable
                % Dominant bridge gets DPWM1 clamping at high modulation;
                % auxiliary bridge switching scales smoothly from S1 share down toward
                % low-modulation/quasi-6-step clamping (floor 0.35 when M_aux is small).
                f1_asym = dpwmFactor + 0.15 * (1 - m1);
                f2_asym = 0.35 + 0.35 * m2;
                % Swap roles if alpha < 0.5
                inv2Dom = aB < 0.5;
                tmp1 = f1_asym; tmp2 = f2_asym;
                f1_asym(inv2Dom) = tmp2(inv2Dom);
                f2_asym(inv2Dom) = tmp1(inv2Dom);
                % Blend smoothly with symmetric S1 at s = 0
                f1(bothActive) = (1 - s) * opts.s1_edge_factor + s .* f1_asym;
                f2(bothActive) = (1 - s) * opts.s1_edge_factor + s .* f2_asym;
            else
                f1(bothActive) = opts.s1_edge_factor * (0.5 + aB);
                f2(bothActive) = opts.s1_edge_factor * (1.5 - aB);
            end
        end
        cond2_en(:) = 1.0;
        aux_W(:) = 16.0;

    otherwise
        error('Unknown modeName: %s', modeName);
end

% Compute actual per-bridge losses
duty1 = min(0.5, 2 * deadtime * fsw * f1);
duty2 = min(0.5, 2 * deadtime * fsw * f2);

L.Mode = modeName;
L.Alpha = alpha_used;
L.SwFactor1 = f1;
L.SwFactor2 = f2;

L.Cond1_W = cond1_en .* Pcond1_base .* (1 - duty1);
L.Dead1_W = cond1_en .* (3 * D1.Diode_V * Iavg .* duty1);
L.Sw1_W   = f1 .* Psw1_full;
L.On1_W   = f1 .* Pon1_full;
L.Off1_W  = f1 .* Poff1_full;
L.Rec1_W  = f1 .* Prec1_full;
L.Gate1_W = f1 .* Pgate1_full;

L.Cond2_W = cond2_en .* Pcond2_base .* (1 - duty2);
L.Dead2_W = cond2_en .* (3 * D2.Diode_V * Iavg .* duty2);
L.Sw2_W   = f2 .* Psw2_full;
L.On2_W   = f2 .* Pon2_full;
L.Off2_W  = f2 .* Poff2_full;
L.Rec2_W  = f2 .* Prec2_full;
L.Gate2_W = f2 .* Pgate2_full;

L.Bypass_W = bypass_en .* (3 * opts.R_bypass * Irms2);
L.Aux_W = aux_W;

L.Conduction_W = L.Cond1_W + L.Cond2_W + L.Bypass_W;
L.Deadtime_W   = L.Dead1_W + L.Dead2_W;
L.Switching_W  = L.Sw1_W + L.Sw2_W;
L.GateAux_W    = L.Gate1_W + L.Gate2_W + L.Aux_W;
L.Inverter1_W  = L.Cond1_W + L.Dead1_W + L.Sw1_W + L.Gate1_W;
L.Inverter2_W  = L.Cond2_W + L.Dead2_W + L.Sw2_W + L.Gate2_W;
L.TotalPowerElectronics_W = L.Inverter1_W + L.Inverter2_W + L.Bypass_W + L.Aux_W;

% Junction temperature estimate per bridge (6 switch positions per bridge;
% in clamped ElectronicStar, lower 3 switches carry 100% of INV2 conduction!)
posLoss1 = (L.Cond1_W + L.Dead1_W + L.Sw1_W) / 6;
if modeName == "ElectronicStar" || modeName == "ElectronicStar_DPWM"
    % All INV2 conduction concentrated in 3 lower clamped switches (not 6!)
    posLoss2 = L.Cond2_W / 3;
elseif modeName == "OptimizedOEW"
    clampedMask = (alpha_used >= 0.999) & (f2 == 0);
    posLoss2 = (L.Cond2_W + L.Dead2_W + L.Sw2_W) / 6;
    posLoss2(clampedMask) = L.Cond2_W(clampedMask) / 3;
else
    posLoss2 = (L.Cond2_W + L.Dead2_W + L.Sw2_W) / 6;
end
L.Tj1_C = opts.Tc_C + D1.RthJC_KperW * posLoss1;
L.Tj2_C = opts.Tc_C + D2.RthJC_KperW * posLoss2;
L.TjMax_C = max(L.Tj1_C, L.Tj2_C);
end

function [eOn, eOff, eRec] = bridge_sw_energy(D, wave, Vdc)
ratio = abs(wave) / D.Test_A;
vRatio = abs(Vdc) / D.Test_V;
eOn = D.Eon_J .* ratio .* vRatio;
eOff = D.Eoff_J .* ratio .* vRatio;
eRec = D.Erec_J .* ratio .* vRatio;
end

function Pcond = bridge_cond_loss(D, Irms2, Iavg)
if ismember('Vce0_V', D.Properties.VariableNames) && isfinite(D.Vce0_V) && D.Vce0_V > 0
    % IGBT conduction model: Vce0 * Iavg + r_ce * Irms^2 per phase
    R = interp1([25 D.RdsHigh_C], [D.Rds25_Ohm D.RdsHigh_Ohm], min(125, D.RdsHigh_C));
    Pcond = 3 * (D.Vce0_V * Iavg + R * Irms2);
else
    % SiC MOSFET bidirectional channel conduction: Rds(125C) * Irms^2 per phase
    R = interp1([25 D.RdsHigh_C], [D.Rds25_Ohm D.RdsHigh_Ohm], min(125, D.RdsHigh_C));
    Pcond = 3 * R * Irms2;
end
end
