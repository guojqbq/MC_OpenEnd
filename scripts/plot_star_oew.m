function plot_star_oew(outDir)
%PLOT_STAR_OEW Render figures from the reviewed data, with masked infeasible cells.
if nargin==0, outDir=fullfile('results','star_oew'); end
figDir=fullfile(outDir,'figures');
if ~isfolder(figDir), mkdir(figDir); end
M=readtable(fullfile(outDir,'steady_efficiency_map.csv'),'TextType','string');
D=readtable(fullfile(outDir,'strategy_map.csv'));
names=unique(M.Mode,'stable');
n=unique(M.RPM);
q=unique(M.RequestedTorque_Nm);
labels=["Physical star","Electronic star","Fixed OEW S1","Optimized allocation"];
f=figure('Visible','off','Theme','light','Color','w','Position',[20 30 1280 800]);
tiledlayout(f,2,2,'TileSpacing','compact');
for j=1:4
    a=nexttile;
    S=M(M.Mode==names(j),:);
    z=reshape(S.PartialEta_pct,numel(n),numel(q)).';
    heat(a,n,q,z,[85 100],parula(64));
    title(a,labels(j));
    c=colorbar(a); c.Label.String='Partial efficiency (%)';
end
exportgraphics(f,fullfile(figDir,'steady_efficiency.png'),'Resolution',150);
close(f);
f=figure('Visible','off','Theme','light','Color','w','Position',[20 30 1260 480]);
tiledlayout(f,1,2,'TileSpacing','compact');
a=nexttile;
z=reshape(D.TargetMode,numel(n),numel(q)).';
z(z==3)=2;
heat(a,n,q,z,[0 2],[.88 .90 .92;.28 .46 .72;.00 .49 .46]);
c=colorbar(a,'Ticks',[0 1 2],'TickLabels',{'Neither','Electronic star','Optimized OEW'});
c.Label.String='Least modeled loss';
title(a,'Selectable mode');
a=nexttile;
z=reshape(D.OptimalAlpha,numel(n),numel(q)).';
heat(a,n,q,z,[.5 .7],parula(64));
c=colorbar(a); c.Label.String='INV1 allocation coefficient';
title(a,'Optimized OEW allocation');
exportgraphics(f,fullfile(figDir,'dispatch_and_alpha.png'),'Resolution',150);
close(f);
f=figure('Visible','off','Theme','light','Color','w','Position',[20 30 1200 650]);
tiledlayout(f,2,1,'TileSpacing','compact');
for name=["motor","motor_deadtime"]
    S=readtable(fullfile(outDir,'raw',name+"_waveform.csv"));
    a=nexttile;
    t=S.Time_s*1e3;
    yyaxis(a,'left');
    plot(t,S.I0_A,'Color',[.08 .39 .62]);
    yline(20,'--'); yline(-20,'--');
    ylabel('Zero-sequence current (A)');
    yyaxis(a,'right');
    plot(t,S.Alpha,'Color',[.75 .35 .10],'LineWidth',1.5);
    ylim([.4 1.08]);
    ylabel('INV1 allocation');
    xline(30,':'); xline(68,':');
    xlim([18 86]);
    xlabel('Time (ms)');
    if name=="motor", title('2,000 rpm, 45 N m, no dead time');
    else, title('2,000 rpm, 45 N m, 2 mus dead time'); end
    grid on;
end
exportgraphics(f,fullfile(figDir,'bidirectional_waveforms.png'),'Resolution',150);
close(f);
end

function heat(a,rpm,torque,Z,limits,map)
h=imagesc(a,rpm,torque,Z,limits);
h.AlphaData=isfinite(Z);
set(a,'YDir','normal','Color',[.95 .95 .95],'FontSize',10);
colormap(a,map);
xlabel(a,'Speed (rpm)');
ylabel(a,'Shaft torque (N m)');
end
