function P = init_softswitch_params(overrides)
%INIT_SOFTSWITCH_PARAMS Extend RM108 init_params() with Star <-> OEW
%dynamic soft-switching parameters (Phase 1 Electronic & Phase 2 MechBypass).
P = init_params();

% Soft-switching electrical hardware parameters
P.R_bypass    = 0.5e-3;   % Mechanical neutral bypass contact resistance per phase (Ohm)
P.G_open      = 1e-8;     % Open-switch conductance (S, 100 MOhm)
P.R_kdc       = 0.5e-3;   % INV2 DC-rail isolation switch on-resistance (Ohm)
P.Cdc2_F      = 0.2e-3;   % Local INV2 DC-link snubber/filter capacitance (F)
P.Riso2_ohm   = 1e6;      % High-impedance reference resistor when INV2 DC-link floats (Ohm)

% Mode decision & FSM parameters
P.hasMechBypass     = 0;      % 0 = Phase 1 Electronic, 1 = Phase 2 Mechanical Bypass
P.zcsPhaseMode      = 1;      % 1 = Phase-by-phase ZCS zero-crossing opening, 0 = Simultaneous ZVS
P.autoDecision      = 0;      % 0 = Deterministic scripted step, 1 = Auto efficiency/voltage decision
P.forceModeInit     = 1;      % 1 = Star, 2 = Open-End
P.forceSwitchTime_s = 0.08;   % Scripted mode switch trigger time (s)
P.forceModeAfter    = 2;      % Target mode after forceSwitchTime_s
P.vThreshUp         = 0.92;   % Star -> OEW voltage ratio trigger (fraction of Vy_lim)
P.vThreshDown       = 0.84;   % OEW -> Star voltage ratio hysteresis threshold
P.minDwell_s        = 0.02;   % Minimum mode dwell time in switching-level sim (s)
P.alphaOEW          = 0.5;    % Target voltage allocation in OEW (0.5 symmetric; 0 = auto)
P.tPreClamp_s       = 1.5e-3; % Phase 2: INV2 clamp overlap before bypass open / after close (s)
P.tDcSync_s         = 1.5e-3; % DC-rail ZCS sync / release dwell (s)
P.tRamp_s           = 6.0e-3; % Smooth cosine-eased alpha ramp duration (s)
P.iZcsThresh_A      = 8.0;    % Phase current ZCS opening window (A)
P.tZcsTimeout_s     = 12e-3;  % Max wait for zero-crossing before ZVS clamped opening (s)
P.initState         = 2;      % 1 = MECH_STAR, 2 = ELEC_STAR, 7 = OPEN_END
P.oewUseS1          = 0;      % 0 = Carrier CM-aligned S2, 1 = S1 paired in steady OPEN_END
P.mtpaEnable        = 1;      % 1 = Analytical IPMSM MTPA enabled in unified FOC
P.zeroCtrlGain      = 1.0;    % Zero-sequence current PI loop gain multiplier
P.hardBusClampTest  = 0;      % Diagnostic flag: 1 = force K_dc=1 during INV2 clamp to prove i0 fault

% Faster default simulation horizon for clean dynamic transition studies
P.t_stop            = 0.16;
P.t_meas            = 0.04;
P.deadtime          = 0;
P.ramp_s            = 0.01;

if nargin > 0 && isstruct(overrides)
    f = fieldnames(overrides);
    for k = 1:numel(f)
        P.(f{k}) = overrides.(f{k});
    end
end
P.Tpwm    = 1 / P.fsw;
P.Ts_ctrl = P.Tpwm / 2;
P.Ts_sim  = P.Tpwm / P.nStepPerPwm;
P.Kp_id   = P.wc_i * P.Ld;
P.Ki_id   = P.wc_i * P.Rs;
P.Kp_iq   = P.wc_i * P.Lq;
P.Ki_iq   = P.wc_i * P.Rs;
P.Kp_w    = 1.6 * P.J * P.w_speed;
P.Ki_w    = P.J * P.w_speed^2;
end
