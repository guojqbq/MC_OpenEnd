function plot_four_topology(outDir)
%PLOT_FOUR_TOPOLOGY Eight source-linked engineering figures in PNG and SVG.
if nargin==0
    outDir=fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','four_topology');
end
figureDir=fullfile(outDir,'figures');
if ~isfolder(figureDir), mkdir(figureDir); end
names=["Y","Delta","OEW","DTP"];
colors=[.11 .37 .66; .75 .48 .09; .02 .49 .45; .43 .38 .59];

% P12: do not confuse imposed motor-input budgets with topology capability.
% The reference CSV is independently calculated and is NOT switching validation.
R=load_csv('p12_reference_envelope');
C=R(R.Scenario=="case01_reference" & isinf(R.MotorInputBudget_kW),:);
draw_envelope(C,'01_case01_envelope','844 V, same position current / no input cap / application torque cap 549.396 N m');
C=R(R.Scenario=="case01_reference" & R.MotorInputBudget_kW==250,:);
draw_envelope(C,'01_case01_budget250','844 V / imposed 250 kW motor input / application torque cap');
C=R(R.Scenario=="case02_reference" & R.ResourceCase=="six_leg_platform",:);
draw_envelope(C,'02_case02_envelope','844 V / equal six-leg resources / no input cap / application torque cap');
C=load_csv('case02_envelope');
C=C(C.ResourceCase=="six_leg_platform" & C.Duty=="peak",:);
draw_envelope(C,'02_case02_budget245','Equal six-leg resources / imposed 245 kW motor input / raw constant-parameter bound');
C=R(R.Scenario=="case02_raw_upper_bound",:);
draw_envelope(C,'02_case02_raw_bound','Raw constant-parameter bound / NOT validated motor capability');

A=load_csv('case03_efficiency_map');
F=new_figure();
layout=tiledlayout(F,1,2,'Padding','compact','TileSpacing','compact');
for k=1:2
    rpm=[4000 10000]; tq=[150 80];
    B=A(A.RequestedRPM==rpm(k) & A.RequestedTorque_Nm==tq(k),:);
    ax=nexttile(layout);
    loss=[B.Copper_W B.Channel_W+B.Deadtime_W B.TurnOn_W+B.TurnOff_W+B.Recovery_W B.Gate_W+B.Aux_W B.Viscous_W];
    bars=bar(ax,loss/1000,'stacked');
    palette=[.72 .47 .22;.22 .42 .66;.07 .58 .54;.72 .72 .76;.47 .41 .58];
    for j=1:numel(bars), bars(j).FaceColor=palette(j,:); end
    title(ax,sprintf('%d rpm / %d N m',rpm(k),tq(k))); grid(ax,'on');
    axis_names(ax); ylabel(ax,'Modeled losses (kW)');
    if k==2, legend(ax,{'Copper','Channel + dead time','Switching + recovery','Gate + control','Viscous'},'Location','northwest'); end
end
title(layout,'844 V / 7 kHz / 100 C winding resistance / partial losses');
save_figure(F,'03_loss_breakdown');

F=new_figure(); layout=tiledlayout(F,1,3,'Padding','compact','TileSpacing','compact');
for k=2:4
    ax=nexttile(layout);
    B=A(A.Topology==names(k),:);
    n=unique(B.RequestedRPM); tq=unique(B.RequestedTorque_Nm);
    z=reshape(B.DeltaEta_pp,numel(n),numel(tq)).';
    image=imagesc(ax,n/1000,tq,z,'AlphaData',isfinite(z));
    image.Parent.Color=[.93 .93 .93]; ax.YDir='normal';
    c=linspace(0,1,128).'; colormap(ax,[c c ones(128,1);ones(128,1) flipud(c) flipud(c)]);
    clim(ax,[-3 3]); title(ax,names(k)); xlabel(ax,'Speed (krpm)');
    if k==2, ylabel(ax,'Shaft torque (N m)'); end
    if k==4, cb=colorbar(ax); cb.Label.String='Delta eta vs Y (pp)'; end
end
title(layout,'Common feasible domain / 844 V / 7 kHz / gray = masked');
save_figure(F,'04_efficiency_delta_map');

V=load_csv('case04_minimum');
fixed=nan(4,1); best=fixed; turns=fixed;
for k=1:4
    group=V(V.Topology==names(k) & V.Supply=="shared" & logical(V.AllGridFeasible),:);
    fixed(k)=min(group.MinimumBus_V(group.Turns==1));
    [best(k),j]=min(group.MinimumBus_V); turns(k)=group.Turns(j);
end
F=new_figure(); ax=axes(F); B=bar(ax,[fixed best]);
B(1).FaceColor=[.17 .35 .57]; B(2).FaceColor=[.27 .60 .58];
axis_names(ax); ylabel(ax,'Minimum terminal voltage (V)');
yline(ax,844,':','844 V reference'); ylim(ax,[0 960]); grid(ax,'on');
for k=1:4
    text(ax,B(1).XEndPoints(k),fixed(k)+18,sprintf('%.1f',fixed(k)),'HorizontalAlignment','center');
    text(ax,B(2).XEndPoints(k),best(k)+18,sprintf('%.1f',best(k)),'HorizontalAlignment','center');
    text(ax,B(2).XEndPoints(k),best(k)-40,sprintf('%.2f turns',turns(k)), ...
        'HorizontalAlignment','center','Color','white');
end
legend(ax,{'Fixed winding','Turn / conductor sensitivity'},'Location','southwest');
title(ax,'Case 04 full-envelope match / shared terminal bus / conditional');
save_figure(F,'05_minimum_bus');

R=load_csv('case02_resources'); P=load_csv('case05_candidates');
F=new_figure(); layout=tiledlayout(F,1,2,'Padding','compact','TileSpacing','compact');
ax=nexttile(layout);
B=bar(ax,[R.DieCount(R.ResourceCase=="fixed_position") R.DieCount(R.ResourceCase=="six_leg_platform")]);
B(1).FaceColor=[.17 .35 .57]; B(2).FaceColor=[.27 .60 .58]; axis_names(ax);
title(ax,'Same 1200 V module technology'); ylabel(ax,'Nominal SiC dies');
legend(ax,{'One device per position','Six half-bridge resources'},'Location','northwest'); grid(ax,'on');
ax=nexttile(layout); hold(ax,'on');
for k=1:4
    v=P.Rating_V(P.Topology==names(k) & logical(P.Feasible));
    scatter(ax,k*ones(size(v)),v,48,colors(k,:),'filled');
end
axis_names(ax); ylabel(ax,'Screened device blocking class (V)');
ylim(ax,[600 1250]); grid(ax,'on'); title(ax,'Case 05 passing modeled candidates');
title(layout,'Switch positions 6 / 6 / 12 / 12; effective chip area proprietary');
save_figure(F,'06_device_resources');

P=P(logical(P.Feasible) & P.PWM_Hz==7000,:);
options=P([], :);
for k=1:4
    v=P(P.Topology==names(k),:);
    [~,j]=min(v.EqualPerformanceBOM_Y100);
    if ~isempty(j), options=[options;v(j,:)]; end %#ok<AGROW>
end
F=new_figure(); layout=tiledlayout(F,1,2,'Padding','compact','TileSpacing','compact');
ax=nexttile(layout);
b=bar(ax,options.EqualPerformanceBOM_Y100,'FaceColor','flat');
b.CData=colors(ismember(names,options.Topology),:);
hold(ax,'on'); errorbar(ax,1:height(options),options.EqualPerformanceBOM_Y100, ...
    options.EqualPerformanceBOM_Y100-options.EqualPerformanceLow_Y100, ...
    options.EqualPerformanceHigh_Y100-options.EqualPerformanceBOM_Y100,'k.','LineWidth',1.1);
ax.XTick=1:height(options); ax.XTickLabel=options.Topology;
yline(ax,100,':','Matched Y = 100'); grid(ax,'on'); ylabel(ax,'Drive BOM index');
title(ax,'Low / high: power-device cost +/-40%');
ax=nexttile(layout); hold(ax,'on');
for k=1:height(options)
    f=.6:.05:1.4;
    center=options.EqualPerformanceBOM_Y100(k);
    span=(options.EqualPerformanceHigh_Y100(k)-center)/.4;
    color=colors(names==options.Topology(k),:);
    plot(ax,f,center+(f-1)*span,'LineWidth',2,'Color',color,'DisplayName',options.Topology(k));
end
yline(ax,100,':'); grid(ax,'on'); legend(ax,'Location','northwest');
xlabel(ax,'Power-device price multiplier'); ylabel(ax,'Drive BOM index');
title(ax,'Unit-cost break-even sensitivity');
title(layout,'Case 05 / 7 kHz / normalized planning assumptions');
save_figure(F,'07_bom_sensitivity');

F=new_figure(); ax=axes(F); hold(ax,'on');
Q=load_csv('case05_pareto');
for k=1:4
    v=Q(Q.Topology==names(k),:);
    scatter(ax,v.EqualPerformanceBOM_Y100,v.PartialEtaAt6krpm_pct, ...
        35+v.Bus_V/7,colors(k,:),'filled','MarkerFaceAlpha',.58,'DisplayName',names(k));
end
grid(ax,'on'); legend(ax,'Location','southeast');
xlabel(ax,'Drive BOM index (matched Y = 100)'); ylabel(ax,'Modeled partial eta at 6 krpm (%)');
title(ax,'Case 05 Pareto / common power target / marker size tracks bus voltage');
save_figure(F,'08_pareto');

    function data=load_csv(stem)
        data=readtable(fullfile(outDir,[stem '.csv']),'TextType','string');
    end
    function axis_names(ax)
        ax.XTick=1:4; ax.XTickLabel=names;
    end
    function f=new_figure()
        f=figure('Visible','off','Color','white','Theme','light','Position',[50 70 1050 490]);
    end
    function save_figure(f,stem)
        exportgraphics(f,fullfile(figureDir,[stem '.png']),'Resolution',220);
        svg=fullfile(figureDir,[stem '.svg']);
        exportgraphics(f,svg,'ContentType','vector');
        svgText=regexprep(fileread(svg),'[ \t]+(?=\r?\n|$)','');
        handle=fopen(svg,'w','n','UTF-8');
        assert(handle>=0,'Cannot write %s.',svg);
        release=onCleanup(@() fclose(handle));
        fprintf(handle,'%s',svgText);
        close(f);
    end
    function draw_envelope(T,stem,heading)
        f=new_figure(); lay=tiledlayout(f,1,2,'Padding','compact','TileSpacing','compact');
        columns={'ShaftTorque_Nm','ShaftPower_kW'};
        for j=1:2
            ax=nexttile(lay); hold(ax,'on'); grid(ax,'on');
            for i=1:4
                B=T(T.Topology==names(i),:);
                plot(ax,B.Speed_rpm/1000,B.(columns{j}),'Color',colors(i,:), ...
                    'LineWidth',2,'DisplayName',names(i));
            end
            xlabel(ax,'Mechanical speed (krpm)'); xlim(ax,[0 18]);
            if j==1, ylabel(ax,'Shaft torque (N m)'); else, ylabel(ax,'Shaft power (kW)'); end
            legend(ax,'Location','best');
        end
        title(lay,heading);
        save_figure(f,stem);
    end
end
