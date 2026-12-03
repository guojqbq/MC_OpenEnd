function report = export_results(outputDir,rawDirs)
%EXPORT_RESULTS Assemble the latest per-case validation rows and evidence plots.
if nargin==0, outputDir=fullfile(fileparts(fileparts(mfilename('fullpath'))),'results'); end
if nargin<2, rawDirs={fullfile(outputDir,'raw','comparison')}; end
files=cellfun(@(dirName) dir(fullfile(dirName,'*.csv')),cellstr(string(rawDirs)), ...
    'UniformOutput',false);
files=vertcat(files{:});
assert(~isempty(files),'No case records found in the selected data directories.');
rows=cell(numel(files),1);
for k=1:numel(files)
    file=fullfile(files(k).folder,files(k).name);
    rows{k}=read_case_row(file);
end

variables=cellfun(@(x) x.Properties.VariableNames,rows,'UniformOutput',false);
names=unique([variables{:}],'stable');
for k=1:numel(rows)
    row=rows{k};
    for i=1:numel(names)
        label=names{i};
        if ~ismember(label,row.Properties.VariableNames), row.(label)=NaN; end
    end
    rows{k}=row(:,names);
end
report=vertcat(rows{:});
[~,latest]=unique(report.Case,'last');
report=report(latest,:);
files=files(latest);
report.LoadTorqueSettle95_s=nan(height(report),1);
report.LoadTorqueOvershoot_Nm=nan(height(report),1);
loadChange=endsWith(report.Case,'_load_step') | contains(report.Case,'_regen_') | ...
    report.Case=="dual_bridge_shutdown";
for k=find(loadChange & report.Status=="SIM_OK").'
    data=load(fullfile(files(k).folder,report.Case(k)+".mat"),'trace','P');
    x=data.trace;
    [report.LoadTorqueSettle95_s(k),report.LoadTorqueOvershoot_Nm(k)]= ...
        calc_load_response(x.t,x.torque,x.speed,data.P);
end
writetable(report,fullfile(outputDir,'metrics.csv'));

figDir=fullfile(outputDir,'figures');
if ~isfolder(figDir), mkdir(figDir); end
for id=["star_7k" "oew_s0_7k" "oew_s1_7k" "oew_s2_7k" "dual_7k"]
    index=find(report.Case==id & report.Status=="SIM_OK",1);
    if isempty(index), continue; end
    data=load(fullfile(files(index).folder,id+".mat"),'trace');
    x=data.trace;
    fig=figure('Visible','off','Theme','light','Color','white','Position',[30 30 870 650]);
    cleanup=onCleanup(@() close(fig));
    tiledlayout(3,1,'Padding','compact','TileSpacing','compact');
    nexttile;
    plot(x.t,x.speed,'LineWidth',1.2); hold on;
    plot(x.t,x.reference,'--','LineWidth',1); ylabel('Speed (rpm)'); grid on;
    title(strrep(id,'_',' ')); legend('Measured','Command','Location','southeast');
    nexttile;
    window=x.t>=x.t(end)-0.02;
    plot(x.t(window),x.i(window,:),'LineWidth',0.8); ylabel('Phase current (A)'); grid on;
    nexttile;
    plot(x.t(window),x.i0(window),'LineWidth',1); ylabel('i_0 (A)'); xlabel('Time (s)'); grid on;
    axesList=findall(fig,'Type','axes');
    for ax=axesList.'
        ax.Color=[1 1 1];
        ax.XColor=[0.15 0.21 0.26];
        ax.YColor=ax.XColor;
        ax.Title.Color=ax.XColor;
        ax.FontSize=11;
    end
    exportgraphics(fig,fullfile(figDir,id+".png"),'Resolution',140);
    clear cleanup;
end
openCases=["oew_s0_7k","oew_s1_7k","oew_s2_7k"];
[present,indices]=ismember(openCases,report.Case);
if all(present) && all(report.Status(indices)=="SIM_OK")
    fig=figure('Visible','off','Theme','light','Color','white', ...
        'Position',[30 30 1040 680]);
    cleanup=onCleanup(@() close(fig));
    layout=tiledlayout(fig,2,1,'Padding','compact','TileSpacing','compact');
    voltage=nexttile(layout);
    current=nexttile(layout);
    hold(voltage,'on'); hold(current,'on');
    for k=1:numel(openCases)
        data=load(fullfile(files(indices(k)).folder,openCases(k)+".mat"),'trace');
        x=data.trace;
        keep=x.hz>0 & x.hz<=50000;
        semilogy(voltage,x.hz(keep)/1000,max(1e-7,x.zeroSpectra(keep,2)), ...
            'DisplayName',sprintf('S%d',k-1));
        semilogy(current,x.hz(keep)/1000,max(1e-7,x.zeroSpectra(keep,1)), ...
            'DisplayName',sprintf('S%d',k-1));
    end
    for ax=[voltage current]
        ax.YScale='log';
        ax.FontSize=11;
        grid(ax,'on');
        legend(ax,'Location','northeast');
        xlim(ax,[0 50]);
    end
    ylabel(voltage,'u_0 RMS per bin (V)');
    ylabel(current,'i_0 RMS per bin (A)');
    xlabel(current,'Frequency (kHz)');
    exportgraphics(fig,fullfile(figDir,'open_end_zero_sequence_spectrum.png'),'Resolution',140);
    clear cleanup;
end
fault=find(report.Case=="dual_bridge_shutdown" & report.Status=="SIM_OK",1);
if ~isempty(fault)
    data=load(fullfile(files(fault).folder,'dual_bridge_shutdown.mat'),'trace','P');
    x=data.trace;
    P=data.P;
    fig=figure('Visible','off','Theme','light','Color','white', ...
        'Position',[30 30 920 700]);
    cleanup=onCleanup(@() close(fig));
    layout=tiledlayout(fig,3,1,'Padding','compact','TileSpacing','compact');
    faultAxes=gobjects(1,3);
    faultAxes(1)=nexttile(layout);
    plot(faultAxes(1),x.t,x.speed); hold(faultAxes(1),'on');
    plot(faultAxes(1),x.t,x.reference,'--');
    ylabel(faultAxes(1),'Speed (rpm)');
    faultAxes(2)=nexttile(layout);
    plot(faultAxes(2),x.t,movmean(x.torque,P.nStepPerPwm));
    ylabel(faultAxes(2),'Torque (N m)');
    faultAxes(3)=nexttile(layout);
    groupCurrent=sqrt(movmean(mean(x.i(:,4:6).^2,2),P.nStepPerPwm));
    plot(faultAxes(3),x.t,groupCurrent);
    ylabel(faultAxes(3),'XYZ current RMS (A)'); xlabel(faultAxes(3),'Time (s)');
    for ax=faultAxes
        grid(ax,'on');
        xline(ax,P.shutdown_s,'--','Gate-driver shutdown');
        xline(ax,P.load_step_s,':','Load step');
        xlim(ax,[0 P.t_stop]);
    end
    exportgraphics(fig,fullfile(figDir,'dual_bridge_shutdown.png'),'Resolution',140);
end
end

function row=read_case_row(file)
% Each case CSV contains one record. Quoted diagnostics can include newlines.
contents=fileread(file);
lineEnd=find(contents==newline,1);
assert(~isempty(lineEnd),'Missing CSV header in %s.',file);
names=strsplit(strtrim(contents(1:lineEnd-1)),',');
record=strtrim(contents(lineEnd+1:end));
tokens=regexp([record ','],'("(?:[^"]|"")*"|[^,\r\n]*),','tokens');
assert(numel(tokens)==numel(names),'Incomplete case CSV record in %s.',file);
textNames={'Case','Status','MATLAB','SourceCommit','Error'};
row=table;
for j=1:numel(names)
    value=char([tokens{j}{:}]);
    if startsWith(value,'"'), value=strrep(value(2:end-1),'""','"'); end
    if ismember(names{j},textNames)
        row.(names{j})=string(value);
    else
        row.(names{j})=str2double(value);
    end
end
end
