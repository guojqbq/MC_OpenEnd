function check_environment()
%CHECK_ENVIRONMENT Verify this build's products and physical library blocks.
fprintf('MATLAB %s\n', version);
assert(strcmp(version('-release'),'2026a'), 'The reference release is R2026a.');
for feature = ["Simulink", "Simscape", "Power_System_Blocks", "Motor_Control_Blockset"]
    fprintf('LICENSE %s=%d\n', feature, license('test', char(feature)));
end
for library = {'ee_lib','fl_lib','nesl_utility','simulink'}
    load_system(library{1});
end
model = 'openend_environment_probe';
new_system(model);
cleanup = onCleanup(@() close_system(model, 0));
blocks = {
    'ee_lib/Electromechanical/Permanent Magnet/PMSM', 'PMSM';
    'ee_lib/Electromechanical/Permanent Magnet/PMSM (Six-Phase)', 'SixPhase';
    'ee_lib/Semiconductors & Converters/MOSFET (Ideal, Switching)', 'Switch';
    'fl_lib/Electrical/Electrical Sources/Controlled Voltage Source', 'DC';
    'ee_lib/Connectors & References/Phase Splitter', 'Splitter';
    'ee_lib/Sensors & Transducers/Current Sensor', 'Current';
    'ee_lib/Sensors & Transducers/Voltage Sensor', 'Voltage';
    'fl_lib/Mechanical/Mechanical Sensors/Ideal Rotational Motion Sensor', 'Motion';
    'fl_lib/Mechanical/Mechanical Sensors/Ideal Torque Sensor', 'Torque';
    'fl_lib/Mechanical/Mechanical Sources/Ideal Torque Source', 'Load';
    'simulink/Ports & Subsystems/Variant Subsystem', 'Variant'};
for k = 1:size(blocks,1)
    block = add_block(blocks{k,1}, [model '/' blocks{k,2}]);
    ports = get_param(block,'PortHandles');
    fprintf('BLOCK %s L=%d R=%d\n', blocks{k,1}, ...
        numel(ports.LConn), numel(ports.RConn));
    for side = {'LConn','RConn'}
        for j = 1:numel(ports.(side{1}))
            fprintf('PORT %s %s%d %s\n',blocks{k,2},side{1},j, ...
                mat2str(get_param(ports.(side{1})(j),'Position')));
        end
    end
    names = fieldnames(get_param(block,'DialogParameters'));
    for name = intersect(names, {'port_option','lam','lam_unit','winding_type', ...
            'stator_param','pmflux_param','J','D','w','w_specify','torque','mechanical_model'})'
        fprintf('DEFAULT %s=%s\n',name{1},string(get_param(block,name{1})));
    end
end
end
