function check_gate_ports()
%CHECK_GATE_PORTS Verify the detailed bridge's physical input ordering.
m='gate_probe'; new_system(m);
ee='ee_lib/'; conv=[ee 'Semiconductors & Converters/Converters/'];
block([ee 'Sources/Voltage Source'],'Full',[40 30],'dc_voltage','10');
block([ee 'Sources/Voltage Source'],'Half',[40 90],'dc_voltage','5');
block([ee 'Connectors & References/Electrical Reference'],'Ref',[40 150]);
block('nesl_utility/Solver Configuration','Solver',[40 210]);
wire('Full/RConn1','Ref/LConn1'); wire('Half/RConn1','Ref/LConn1');
wire('Ref/LConn1','Solver/RConn1');
block([conv 'Converter (Three-Phase)'],'Bridge',[500 155], ...
    'port_option','ee.enum.threePhasePort.expanded','device_type','3','diode_param','2','Vth','0.5');
block([conv 'Six-Pulse Gate Multiplexer'],'Gate',[370 155]);
wire('Full/LConn1','Bridge/RConn1'); wire('Full/RConn1','Bridge/RConn2');
wire('Gate/RConn1','Bridge/LConn1');
for j=1:6
    in=sprintf('Sig%d',j); pub=sprintf('PS%d',j);
    name=sprintf('gate_pattern_%d',j);
    t=reshape([(0:6)*1e-3;(0:6)*1e-3+0.00099],[],1);
    v=repelem(double((1:7).'==j),2);
    ws=get_param(m,'ModelWorkspace'); assignin(ws,name,[t v]);
    block('simulink/Sources/From Workspace',in,[90 25+38*j], ...
        'VariableName',name,'SampleTime','1e-4','Interpolate','on');
    block('nesl_utility/Simulink-PS Converter',pub,[225 25+38*j],'unit','V');
    wire([in '/1'],[pub '/1']); wire([pub '/RConn1'],sprintf('Gate/LConn%d',j));
end
for j=1:3
    pole=sprintf('Bridge/LConn%d',j+1); r=sprintf('R%d',j); s=sprintf('V%d',j);
    p=sprintf('Read%d',j); f=sprintf('Vlog%d',j);
    block([ee 'Passive/Resistor'],r,[610 60+90*j],'R','1000');
    wire('Half/LConn1',[r '/LConn1']); wire(pole,[r '/RConn1']);
    block([ee 'Sensors & Transducers/Voltage Sensor'],s,[675 60+90*j]);
    block('nesl_utility/PS-Simulink Converter',p,[745 60+90*j],'unit','V');
    wire(pole,[s '/LConn1']); wire('Ref/LConn1',[s '/RConn2']);
    wire([s '/RConn1'],[p '/LConn1']);
    block('simulink/Sinks/To Workspace',f,[803 60+90*j],'VariableName',f,'SaveFormat','Timeseries');
    wire([p '/1'],[f '/1']);
end
set_param(m,'Solver','ode23t','StopTime','0.006','MaxStep','1e-5');
o=sim(m);
for k=1:6
    volt=zeros(1,3);
    for j=1:3
        z=o.get(sprintf('Vlog%d',j));
        k0=find(z.Time>=(k-0.5)*1e-3,1);
        volt(j)=z.Data(k0);
    end
    leg=ceil(k/2);
    assert(all(abs(volt(setdiff(1:3,leg))-5)<0.01), ...
        'Gate input %d changed a second phase.',k);
    assert((mod(k,2)==1 && volt(leg)>8) || (mod(k,2)==0 && volt(leg)<2), ...
        'Gate input %d did not select its expected rail.',k);
    fprintf('MUX_PORT %d railsA_B_C=%.3f %.3f %.3f\n',k,volt);
end
close_system(m,0);
    function block(lib,n,xy,varargin)
        add_block(lib,[m '/' n],'Position',[xy xy+[34 25]],varargin{:});
    end
    function wire(a,b), add_line(m,a,b,'autorouting','on'); end
end
