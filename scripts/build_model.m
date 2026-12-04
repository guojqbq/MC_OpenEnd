function model = build_model(outDir,P)
%BUILD_MODEL Build and update each choice of the standalone comparison SLX.
root = fileparts(fileparts(mfilename('fullpath')));
if nargin<1, outDir=fullfile(root,'models'); end
if nargin<2, P=init_params(); end
if ~isfolder(outDir), mkdir(outDir); end
model='PMSM_Topology_Comparison_R2026a';
if bdIsLoaded(model), close_system(model,0); end
new_system(model);
ws=get_param(model,'ModelWorkspace');
if isfield(P,'srcDir'), P=rmfield(P,'srcDir'); end
assignin(ws,'P',P);
set_param(model,'SolverType','Variable-step','Solver','ode23t', ...
    'MaxStep','P.Ts_sim','RelTol','1e-4','AbsTol','1e-7','StopTime','P.t_stop', ...
    'SaveTime','off','SaveOutput','off','ReturnWorkspaceOutputs','on');

variant=[model '/Topology'];
add_block('simulink/Ports & Subsystems/Variant Subsystem',variant, ...
    'Position',[130 85 375 215],'VariantControlMode','label');
template=find_system(variant,'SearchDepth',1,'MatchFilter',@Simulink.match.allVariants,'Type','Block');
for k=2:numel(template), delete_block(template{k}); end
choices={'STAR','OPEN_END','DUAL_THREE_PHASE','DELTA'};
for k=1:numel(choices)
    target=[variant '/' choices{k}];
    add_block('built-in/SubSystem',target,'Position',[100 75+105*k 310 130+105*k]);
    set_param(target,'VariantControl',choices{k});
    tempModel=['openend_build_' lower(choices{k})];
    build_switching_drive(tempModel,k,P);
    sinks=find_system(tempModel,'SearchDepth',1,'BlockType','ToWorkspace');
    for j=1:numel(sinks)
        old=get_param(sinks{j},'VariableName');
        set_param(sinks{j},'VariableName',[lower(choices{k}) '_' old]);
    end
    Simulink.BlockDiagram.copyContentsToSubsystem(tempModel,target);
    close_system(tempModel,0);
end
set_param(model,'SimscapeLogType','none');
for k=1:numel(choices)
    set_param(variant,'LabelModeActiveChoice',choices{k});
    set_param(model,'SimulationCommand','update');
    fprintf('VARIANT_UPDATE_OK %s\n',choices{k});
end
set_param(variant,'LabelModeActiveChoice','STAR');
save_system(model,fullfile(outDir,[model '.slx']));
end
