function result = calc_envelope(outDir)
%CALC_ENVELOPE Conditional steady-state dq voltage/current bound, not a sim.
% Apply the same estimated DC input power budget and the same total current
% circle. The synthetic dual machine uses two equal-current winding sets.
if nargin==0, outDir=fullfile(fileparts(fileparts(mfilename('fullpath'))),'results'); end
if ~isfolder(outDir), mkdir(outDir); end
P=init_params();
rpm=(0:100:18000).';
[id,iq]=ndgrid(linspace(-P.I_max_pk,0,401),linspace(0,P.I_max_pk,401));
currentOk=id.^2+iq.^2<=P.I_max_pk^2;
id=id(currentOk);
iq=iq(currentOk);
torque=1.5*P.p*(P.psi_f+(P.Ld-P.Lq)*id).*iq;
copper=1.5*P.Rs*(id.^2+iq.^2);
powerLimit=250e3; % Common study assumption, not a measured pack rating.
torqueLimit=549.396; % Common mechanical demand ceiling from the RM108 study range.
configurations={
    'Star shared', P.Vdc/sqrt(3), P.Rs, powerLimit;
    'Open-End S0 shared', 2*P.Vdc/sqrt(3), P.Rs, powerLimit;
    'Open-End S1/S2 shared', P.Vdc, P.Rs, powerLimit;
    'Dual shared', P.Vdc/sqrt(3), P.Rs, powerLimit;
    'Open-End S0 isolated half link', P.Vdc/sqrt(3), P.Rs, powerLimit;
    'Dual isolated half link', P.Vdc/(2*sqrt(3)), P.Rs, powerLimit;
    'Open-End S0 isolated full link', 2*P.Vdc/sqrt(3), P.Rs, inf;
    'Dual isolated full link', P.Vdc/sqrt(3), P.Rs, inf};
result=table;
for k=1:size(configurations,1)
    label=configurations{k,1};
    vlim=P.m_max*configurations{k,2};
    rs=configurations{k,3};
    plim=configurations{k,4};
    te=zeros(size(rpm));
    for j=1:numel(rpm)
        wm=rpm(j)*pi/30;
        we=P.p*wm;
        vd=rs*id-we*P.Lq*iq;
        vq=rs*iq+we*(P.Ld*id+P.psi_f);
        feasible=hypot(vd,vq)<=vlim & torque*wm+copper<=plim & torque<=torqueLimit;
        if any(feasible), te(j)=max(torque(feasible)); else, te(j)=NaN; end
    end
    drop=find(te<0.99*te(1),1);
    knee=NaN;
    if ~isempty(drop), knee=rpm(max(1,drop-1)); end
    row=table(repmat(string(label),numel(rpm),1),rpm,te,te.*rpm*pi/30/1000, ...
        repmat(knee,numel(rpm),1),repmat(vlim,numel(rpm),1),repmat(plim,numel(rpm),1), ...
        'VariableNames',{'Boundary','Speed_rpm','TorqueBound_Nm','MechanicalBound_kW', ...
        'BaseSpeedGrid_rpm','VoltageLimit_Vpk','PowerBudget_W'});
    result=[result;row]; %#ok<AGROW>
end
writetable(result,fullfile(outDir,'dq_envelope_assumption.csv'));
figureDir=fullfile(outDir,'figures');
if ~isfolder(figureDir), mkdir(figureDir); end
fig=figure('Visible','off','Theme','light','Color','white','Position',[30 30 1000 680]);
cleanup=onCleanup(@() close(fig));
layout=tiledlayout(fig,2,1,'Padding','compact','TileSpacing','compact');
shared=nexttile(layout);
draw(shared,[1 2 3],{'Star and synthetic dual','Open-end S0','Open-end S1/S2'});
title(shared,'Shared 844 V bus and 250 kW assumed budget');
isolated=nexttile(layout);
draw(isolated,[5 6 7 8],{'Open-end, 422 V each','Dual, 422 V each', ...
    'Open-end, 844 V each','Dual, 844 V each'});
title(isolated,'Isolated links, separate electrical resources');
xlabel(isolated,'Mechanical speed (rpm)');
exportgraphics(fig,fullfile(figureDir,'dq_envelope_assumption.png'),'Resolution',140);

    function draw(ax,indices,labels)
        hold(ax,'on'); grid(ax,'on');
        for index=1:numel(indices)
            choice=result.Boundary==string(configurations{indices(index),1});
            plot(ax,result.Speed_rpm(choice),result.TorqueBound_Nm(choice), ...
                'LineWidth',1.5,'DisplayName',labels{index});
        end
        ylabel(ax,'Conditional torque bound (N m)');
        ylim(ax,[0 torqueLimit*1.10]);
        legend(ax,'Location','southwest');
    end
end
