function run_four_topology(stage,outDir)
%RUN_FOUR_TOPOLOGY Reproduce the P5–P10 calculations without overwriting P4.
arguments
    stage (1,1) string = "all"
    outDir (1,1) string = fullfile(fileparts(fileparts(mfilename('fullpath'))),'results','four_topology')
end
if ~isfolder(outDir), mkdir(outDir); end
P=init_params();
names=["Y","Delta","OEW","DTP"];
speed=(0:100:18000).';
assert(any(stage==["P5","P6","P7","P8","P9","P10","all"]));
if stage=="P5" || stage=="all", case01(P,names,speed,outDir); end
if stage=="P6" || stage=="all", study_controller(P,names,speed,outDir); end
if stage=="P7" || stage=="all", study_losses(P,names,outDir); end
if stage=="P8" || stage=="all", study_platform("voltage",P,names,speed,outDir); end
if stage=="P9" || stage=="all", study_platform("cost",P,names,speed,outDir); end
if stage=="P10" || stage=="all", study_cycle(P,names,outDir); end
end

function case01(P,names,speed,outDir)
data=table; summary=table; convergence=table;
variants=[names,"OEW","OEW","OEW","DTP"];
modes=[repmat("S1",1,4),"S0","S2","S0","S1"];
supplies=[repmat("shared",1,6),"split","split"];
for j=1:numel(variants)
    M=study_machine(P,variants(j),844,1,modes(j),supplies(j));
    limit=P.I_max_pk;
    raw=dq_operating_points(M,speed,limit,inf,M.PeakCopperCurrent);
    drop=knee(raw);
    for power=[inf 200e3 250e3 300e3]
        envelope=dq_operating_points(M,speed,limit,power,M.PeakCopperCurrent);
        if power==250e3
            fine=dq_operating_points(M,speed,limit,power,M.PeakCopperCurrent, ...
                nan(size(speed)),"current",4801);
            on=envelope.Feasible & fine.Feasible;
            row=table(M.Topology,M.Mode,M.Supply,max(abs(fine.ShaftTorque_Nm(on)-envelope.ShaftTorque_Nm(on))), ...
                nnz(xor(envelope.Feasible,fine.Feasible)), ...
                'VariableNames',{'Topology','Mode','Supply','MaxGridDifference_Nm','MaskDifferencePoints'});
            convergence=[convergence;row]; %#ok<AGROW>
        end
        for cap=[inf 549.396]
            row=envelope;
            above=row.ShaftTorque_Nm>cap;
            if any(above)
                row(above,:)=dq_operating_points(M,speed(above),limit,power,M.PeakCopperCurrent, ...
                    repmat(cap,nnz(above),1));
            end
            row=addvars(row,repmat(M.Topology,height(row),1),repmat(M.Mode,height(row),1), ...
                repmat(M.Supply,height(row),1),repmat(power/1000,height(row),1), ...
                repmat(cap,height(row),1),repmat(M.Vlimit,height(row),1), ...
                'Before',1,'NewVariableNames',{'Topology','Mode','Supply','DCBudget_kW', ...
                'ApplicationTorqueCap_Nm','WindingLimit_V'});
            data=[data;row]; %#ok<AGROW>
            to=max(row.ShaftTorque_Nm,[],'omitnan');
            pk=max(row.ShaftPower_kW,[],'omitnan');
            highest=max(speed(row.Feasible),[],'omitnan');
            tq=row.ShaftTorque_Nm(ismember(speed,[10000 15000 18000]));
            fw=find(row.Feasible & row.VoltageHeadroom<=0.002,1);
            weakening=NaN; if ~isempty(fw), weakening=speed(fw); end
            entry=table(M.Topology,M.Mode,M.Supply,power/1000,cap,to,pk,drop,knee(row),weakening,highest,tq(1),tq(2),tq(3), ...
                'VariableNames',{'Topology','Mode','Supply','DCBudget_kW','ApplicationTorqueCap_Nm', ...
                'PeakShaftTorque_Nm','PeakShaftPower_kW','VoltageOnlyKnee_rpm','LoadedKnee_rpm', ...
                'FirstVoltageBinding_rpm','HighestFeasibleTested_rpm','T10k_Nm','T15k_Nm','T18k_Nm'});
            summary=[summary;entry]; %#ok<AGROW>
        end
    end
end
write_six_phase(P,outDir);
writetable(data,fullfile(outDir,'case01_envelope.csv'));
writetable(summary,fullfile(outDir,'case01_summary.csv'));
writetable(convergence,fullfile(outDir,'case01_grid_check.csv'));
fprintf('P5_DQ_OK %d envelope rows, %d summary rows; max grid change %.4f Nm\n', ...
    height(data),height(summary),max(convergence.MaxGridDifference_Nm));
end

function rpm=knee(rows)
% End of the region within 1% of standstill shaft torque.
first=find(~rows.Feasible | rows.ShaftTorque_Nm<0.99*rows.ShaftTorque_Nm(1),1);
if isempty(first), first=height(rows)+1; end
rpm=rows.Speed_rpm(max(1,first-1));
end

function write_six_phase(P,outDir)
% Physical phase inductance matrix of the stated linear, reciprocal model.
alpha=[0 -2*pi/3 2*pi/3 -pi/6 -5*pi/6 pi/2];
theta=(0:15:345).';
M=table;
for a=theta.'
    c=cos(a*pi/180+alpha).'; s=sin(a*pi/180+alpha).';
    L=P.L0*eye(6)+((2*P.Ld-P.L0)*(c*c.')+(2*P.Lq-P.L0)*(s*s.'))/3;
    assert(min(eig(L))>0);
    [i,j]=ndgrid(1:6,1:6);
    rows=table(repmat(a,36,1),i(:),j(:),L(:), ...
        'VariableNames',{'RotorElectrical_deg','WindingI','WindingJ','Inductance_H'});
    M=[M;rows]; %#ok<AGROW>
end
writetable(M,fullfile(outDir,'dtp_phase_inductance.csv'));
end
