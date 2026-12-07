function P = init_params(varargin)
%INIT_PARAMS Load RM108 parameters from the read-only source repository.
%   P = init_params() returns a struct with everything the models need.
%   Source of record: MC_RM108_Softswitch main @ e4da21c (parameters/motor).
%   Nothing here overwrites the source; every value is traced in
%   config/parameter_provenance.csv.
%
%   Units: SI everywhere (H, Ohm, Wb, kg*m^2, N*m*s/rad, V, A, Hz, s, rad/s).
%   Currents are PEAK phase currents, matching the source document.

root = fileparts(fileparts(mfilename('fullpath')));
srcDir = fullfile(root, '.refs', 'MC_RM108_Softswitch', 'parameters', 'motor');
assert(isfile(fullfile(srcDir,'load_rm108_motor_parameters.m')), ...
    'Install the pinned read-only RM108 parameter checkout at %s.',srcDir);
oldPath = path;
cleanup = onCleanup(@() path(oldPath));
addpath(srcDir,'-begin');
[pmsm, inverter] = load_rm108_motor_parameters();

%% Motor (source: load_rm108_motor_parameters.m + motor_parameter.md)
P.name        = 'RM108_IPMSM';
P.p           = pmsm.p;                 % pole pairs = 3
P.Rs          = pmsm.Rs;                % 0.0289 Ohm @20C
P.Ld          = pmsm.Ld;                % 0.442e-3 H
P.Lq          = pmsm.Lq;                % 1.931e-3 H
P.L0          = pmsm.L0;                % 0.221e-3 H  (ASSUMPTION: 0.5*Ld, not measured)
P.psi_f       = pmsm.FluxPM;            % 0.161 Wb
P.J           = pmsm.J;                 % 0.035 kg m^2
P.B           = pmsm.B;                 % 1e-3 N m s/rad
P.I_rated_pk  = pmsm.I_rated;           % 500 A peak
P.I_max_pk    = pmsm.I_max_pk;          % 735.4 A peak
P.I_max_rms   = pmsm.I_max_rms;         % 520 Arms
P.N_max_rpm   = pmsm.N_max;

%% Supply and switching (source: inverter struct in load_rm108_motor_parameters.m)
P.Vdc         = inverter.V_dc;          % 844 V
P.I_trip      = inverter.I_trip;        % 700 A hardware trip (definition unverified)
P.fsw         = 7e3;                    % 20 kHz is a separate frequency scan.
P.nStepPerPwm = 200;                    % 1000 for dedicated resolution check.
P.deadtime    = 0;                      % Nominal no-blanking case.
P.m_max       = inverter.modulation_max;% 0.95

%% Control tuning (v0.3 bandwidth scaling, recomputed from RM108 Ld/Lq)
P.wc_i        = 1500;                   % current-loop bandwidth rad/s
P.w_speed     = 55;                     % Speed-loop natural frequency (rad/s).
P.iq_max      = P.I_max_pk;
P.id_weaken   = -P.I_max_pk;            % field-weakening lower bound

%% Operating points and study windows
P.w0          = 0;                      % initial mechanical speed (rad/s)
P.t_stop      = 0.45;
P.t_meas      = 0.1;                    % steady-state window at the end
P.n_fft_dec   = 20;
P.w_base      = 2*pi*4500/60;           % base speed 4500 rpm (source spec)
P.id_fw       = 150;                    % field-weakening id magnitude limit (A)
P.Vmax        = 0.95*P.Vdc/sqrt(3);     % linear SVPWM phase-voltage limit (V peak)
P.dmin        = 0.02;                   % duty clamp low (linear-region guard)
P.dmax        = 0.98;                   % duty clamp high
P.Cdc_F       = 2e-3;                   % DC-link capacitance (ASSUMPTION, not from source)
P.Ron_sw      = 1e-3;                   % ideal-switch Rds on-state value
P.Riso_ohm    = 1e6;                    % High-impedance reference for floating ports.
P.Cs_F        = 0;                      % Optional numerical phase-node capacitance disabled.
P.n_ref_rpm   = 2000;
P.T_ref_Nm    = 10;

%% Provenance strings used in reports
P.srcRepo     = 'guojqbq/MC_RM108_Softswitch';
P.srcCommit   = 'e4da21c294b4165d707ba2a1a44b4823b8e70725';
P.srcDir      = srcDir;

% Model and scenario controls. The six-phase case uses two winding sets
% with the same turns and half conductor area per phase.
P.RsSix       = 2*P.Rs;
P.Rdc_ohm     = 0.01;  % Provisional pack/internal DC link resistance.
P.ramp_s      = 0.12;
P.start_rpm   = 0;
P.weaken_gain = 4;
P.speed_step_s = 1e3;
P.speed_after_rpm = P.n_ref_rpm;
P.load_step_s = 1e3;
P.load_after_Nm = P.T_ref_Nm;
P.bus_step_s  = 1e3;
P.bus_scale   = 1;
P.supply      = 1;  % 1 = shared; 2 = split/isolated; 3 = isolated full link
P.mode        = 1;  % Open-End S0, S1 or S2
P.angle_lead_cycles = 0.75;
P.deltaTriplenFlux_Wb = 0; % Unmeasured; used only in explicit sensitivity cases.
P.studyIdRef_A = NaN;     % Optional steady dq reference for study fixtures.
P.studyIqRef_A = NaN;
P.studyInitialTorque_Nm = 0;
P.studyLoadRamp_s = 0;
P.starOewDeadtimeCompGain = 0; % Keep the uncompensated reference case.

if nargin > 0 && isstruct(varargin{1})
    f = fieldnames(varargin{1});
    for k = 1:numel(f), P.(f{k}) = varargin{1}.(f{k}); end
end
assert(P.nStepPerPwm >= 20 && mod(P.nStepPerPwm,2)==0, ...
    'Use an even number of switching steps per PWM period.');
P.Tpwm = 1/P.fsw;
P.Ts_ctrl = P.Tpwm/2;
P.Ts_sim = P.Tpwm/P.nStepPerPwm;
P.lam_deg = 30;  % Fixed by R2026a PMSM (Six-Phase).
P.Kp_id = P.wc_i*P.Ld;
P.Ki_id = P.wc_i*P.Rs;
P.Kp_iq = P.wc_i*P.Lq;
P.Ki_iq = P.wc_i*P.Rs;
P.Kp_w = 1.6*P.J*P.w_speed;
P.Ki_w = P.J*P.w_speed^2;
end
