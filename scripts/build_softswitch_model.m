function model = build_softswitch_model(outDir, P)
%BUILD_SOFTSWITCH_MODEL Build standalone Star <-> Open-End dynamic soft-switch
%Simulink/Simscape R2026a model with two independent Variant configurations:
%   1) PHASE1_ELECTRONIC  : INV2 clamping + DC-rail ZCS isolation + voltage allocation
%   2) PHASE2_MECH_BYPASS : Mechanical neutral bypass + ZCS/ZVS handoff + INV2 high-Z
%
% Preserves models/PMSM_Topology_Comparison_R2026a.slx completely untouched.
root = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || isempty(outDir), outDir = fullfile(root, 'models'); end
if nargin < 2 || isempty(P), P = init_softswitch_params(); end
if ~isfolder(outDir), mkdir(outDir); end

model = 'PMSM_Star_OEW_SoftSwitch_R2026a';
if bdIsLoaded(model), close_system(model, 0); end
new_system(model);
ws = get_param(model, 'ModelWorkspace');
if isfield(P, 'srcDir'), P = rmfield(P, 'srcDir'); end
assignin(ws, 'P', P);

set_param(model, 'SolverType', 'Variable-step', 'Solver', 'ode23t', ...
    'MaxStep', 'P.Ts_sim', 'RelTol', '1e-4', 'AbsTol', '1e-7', ...
    'StopTime', 'P.t_stop', 'SaveTime', 'off', 'SaveOutput', 'off', ...
    'ReturnWorkspaceOutputs', 'on');

variant = [model '/SoftSwitchVariant'];
add_block('simulink/Ports & Subsystems/Variant Subsystem', variant, ...
    'Position', [130 85 410 215], 'VariantControlMode', 'label');
template = find_system(variant, 'SearchDepth', 1, 'MatchFilter', @Simulink.match.allVariants, 'Type', 'Block');
for k = 2:numel(template), delete_block(template{k}); end

choices = {'PHASE1_ELECTRONIC', 'PHASE2_MECH_BYPASS'};
for k = 1:numel(choices)
    target = [variant '/' choices{k}];
    add_block('built-in/SubSystem', target, 'Position', [100 75+115*k 330 135+115*k]);
    set_param(target, 'VariantControl', choices{k});
    tempModel = ['softswitch_build_' lower(choices{k})];
    Pk = P;
    Pk.hasMechBypass = double(k == 2);
    Pk.initState = 2 - double(k == 2); % 2=ELEC_STAR for P1, 1=MECH_STAR for P2
    build_softswitch_drive(tempModel, k == 2, Pk);
    sinks = find_system(tempModel, 'SearchDepth', 1, 'BlockType', 'ToWorkspace');
    for j = 1:numel(sinks)
        old = get_param(sinks{j}, 'VariableName');
        set_param(sinks{j}, 'VariableName', [lower(choices{k}) '_' old]);
    end
    Simulink.BlockDiagram.copyContentsToSubsystem(tempModel, target);
    close_system(tempModel, 0);
end

set_param(model, 'SimscapeLogType', 'none');
% Verify Update Diagram and 0.015 s smoke simulation for both variants
for k = 1:numel(choices)
    set_param(variant, 'LabelModeActiveChoice', choices{k});
    set_param(model, 'SimulationCommand', 'update');
    fprintf('SOFTSWITCH_VARIANT_UPDATE_OK %s\n', choices{k});
end
set_param(variant, 'LabelModeActiveChoice', 'PHASE1_ELECTRONIC');
save_system(model, fullfile(outDir, [model '.slx']));
fprintf('SOFTSWITCH_MODEL_SAVED %s\n', fullfile(outDir, [model '.slx']));

% Short smoke simulation check on both variants
for k = 1:numel(choices)
    set_param(variant, 'LabelModeActiveChoice', choices{k});
    Pk = P;
    Pk.t_stop = 0.015;
    Pk.start_rpm = 2000;
    Pk.n_ref_rpm = 2000;
    Pk.T_ref_Nm = 50;
    Pk.hasMechBypass = double(k == 2);
    Pk.initState = 2 - double(k == 2);
    Pk.forceSwitchTime_s = 0.006;
    Pk.tRamp_s = 0.004;
    assignin(ws, 'P', Pk);
    simOut = sim(model); %#ok<NASGU>
    fprintf('SOFTSWITCH_VARIANT_SMOKE_OK %s\n', choices{k});
end
assignin(ws, 'P', P);
set_param(variant, 'LabelModeActiveChoice', 'PHASE1_ELECTRONIC');
save_system(model, fullfile(outDir, [model '.slx']));
close_system(model, 0);
end
