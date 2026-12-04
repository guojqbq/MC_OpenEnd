function study_platform(stage,P,names,speed,outDir)
%STUDY_PLATFORM Case 04 terminals and Case 05 device/BOM design space.
hot=P;
hot.Rs=P.Rs*(1+0.00393*(100-20));
base=study_machine(hot,"Y");
peak=dq_operating_points(base,speed,P.I_max_pk,245e3,base.PeakCopperCurrent);
continuous=dq_operating_points(base,speed,P.I_rated_pk,245e3,base.ContinuousCopperCurrent);
continuousDemand=549.396*P.I_rated_pk/P.I_max_pk; % application sensitivity, no measured rating
target=table([speed;speed],[min(549.396,peak.ShaftTorque_Nm);min(continuousDemand,continuous.ShaftTorque_Nm)], ...
    [repmat("peak",numel(speed),1);repmat("continuous",numel(speed),1)], ...
    'VariableNames',{'Speed_rpm','TargetShaftTorque_Nm','Duty'});
assert(all(isfinite(target.TargetShaftTorque_Nm)));
if stage=="cost"
    cost_search(hot,names,target,outDir);
    return
end
writetable(target,fullfile(outDir,'case04_y844_target.csv'));
grid=[350 400 422 450 487 500 550 600 650 750 844];
scan=table; minimum=table; points=table;
for name=names
    supplies="shared";
    if any(name==["OEW","DTP"]), supplies=[supplies "split"]; end
    for supply=supplies
        mode="S1";
        if name=="OEW" && supply=="split", mode="S0"; end
        for turns=[0.50 0.60 0.70 0.80 0.90 1.00 1.10 1.25 1.40]
            M=study_machine(hot,name,844,turns,mode,supply);
            state=match_points(M,target,P.I_max_pk,P.I_rated_pk,"voltage",2401);
            dcW=max(0,1e3*state.DCPreInverter_kW)+5000;
            if supply=="split", dcW=dcW/0.97; end % ideal two links, 97% conditioning sensitivity
            % Convert the winding voltage and traction DC-current constraints
            % into equivalent minimum aggregate terminal voltages at every point.
            requiredV=max(state.WindingVoltagePeak_V*(M.Bus_V/M.Vlimit),dcW/650);
            impossible=~isfinite(state.Id_A);
            requiredV(impossible)=inf;
            required=ceil(100*(max(requiredV)-1e-7))/100;
            for bus=grid
                row=table(name,supply,mode,turns,bus,nnz(requiredV<=bus),height(target), ...
                    nnz(impossible),nnz(~impossible & requiredV>bus), ...
                    'VariableNames',{'Topology','Supply','Mode','Turns','Bus_V','PointsMatched','PointsTotal', ...
                    'CurrentOrPowerLimitedPoints','VoltageOrPackLimitedPoints'});
                scan=[scan;row]; %#ok<AGROW>
            end
            feasible=isfinite(required) && required<=844;
            evaluationBus=844;
            if feasible, evaluationBus=max(required,350); end
            actual=study_machine(hot,name,evaluationBus,turns,mode,supply);
            dq=match_points(actual,target,P.I_max_pk,P.I_rated_pk,"current",2401);
            bridgeFactor=1+(supply=="split");
            dcAtMinimum=(max(0,1e3*dq.DCPreInverter_kW)+5000)/evaluationBus;
            if supply=="split", dcAtMinimum=dcAtMinimum/0.97; end
            capUpper=sqrt(max(0,(actual.Positions/6*dq.LinePeak_A).^2-(dcAtMinimum/bridgeFactor).^2));
            packV=evaluationBus+max(dcAtMinimum)*P.Rdc_ohm;
            [~,worst]=max(requiredV);
            lowerBoundary=required;
            if feasible && ~all(dq.Feasible), feasible=false; end
            gap=target_gap(actual,target,P.I_max_pk,P.I_rated_pk);
            row=table(name,supply,mode,turns,lowerBoundary,feasible,nnz(impossible),target.Speed_rpm(worst), ...
                100*(1-lowerBoundary/844),evaluationBus,actual.BridgeBus_V,max(dcAtMinimum), ...
                max(dq.LinePeak_A),max(dq.Copper_W),max(capUpper),max(dcAtMinimum.^2)*P.Rdc_ohm,packV,gap, ...
                'VariableNames',{'Topology','Supply','Mode','Turns','MinimumBus_V','AllGridFeasible', ...
                'CurrentOrPowerLimitedPoints','BindingSpeed_rpm','DropVs844_pct','EvaluatedBus_V','PerBridgeBus_V', ...
                'PeakPackDC_A','PeakLine_A','PeakWindingCopper_W','CapacitorRippleUpper_A', ...
                'PeakFeedLoss_W','SourceVoltageWithSag_V','WorstShortfall_Nm'});
            minimum=[minimum;row]; %#ok<AGROW>
            block=[target table(repmat(name,height(target),1),repmat(supply,height(target),1), ...
                repmat(mode,height(target),1),repmat(turns,height(target),1),requiredV,dq.Feasible, ...
                dq.ShaftTorque_Nm,dq.LinePeak_A,dcAtMinimum,capUpper, ...
                'VariableNames',{'Topology','Supply','Mode','Turns','RequiredBus_V','MatchedAtEvaluationBus', ...
                'MatchedShaft_Nm','LinePeak_A','PackDC_A','RippleUpper_A'})];
            points=[points;block]; %#ok<AGROW>
        end
    end
end
writetable(scan,fullfile(outDir,'case04_voltage_scan.csv'));
writetable(minimum,fullfile(outDir,'case04_minimum.csv'));
writetable(points,fullfile(outDir,'case04_pointwise.csv'));
fprintf('P8_VOLTAGE_OK %d scan rows, %d full-envelope matches across winding/supply assumptions\n', ...
    height(scan),nnz(minimum.AllGridFeasible));
end

function data=match_points(M,target,peak,continuous,objective,grid)
data=table;
for duty=["peak","continuous"]
    pick=target.Duty==duty;
    line=peak; copper=M.PeakCopperCurrent;
    if duty=="continuous", line=continuous; copper=M.ContinuousCopperCurrent; end
    rows=dq_operating_points(M,target.Speed_rpm(pick),line,245e3,copper, ...
        target.TargetShaftTorque_Nm(pick),objective,grid);
    data=[data;rows]; %#ok<AGROW>
end
end

function gap=target_gap(M,target,peak,continuous)
half=height(target)/2;
a=dq_operating_points(M,target.Speed_rpm(1:half),peak,245e3,M.PeakCopperCurrent);
b=dq_operating_points(M,target.Speed_rpm(half+1:end),continuous,245e3,M.ContinuousCopperCurrent);
t=[a.ShaftTorque_Nm;b.ShaftTorque_Nm];
t(~isfinite(t))=0;
gap=max(max(0,target.TargetShaftTorque_Nm-t));
end

function cost_search(P,names,target,outDir)
devices=study_devices();
results=table;
N=height(target);
peak=target.Duty=="peak";
probe=find(peak & target.Speed_rpm==6000);
maximumPower=max(target.TargetShaftTorque_Nm.*target.Speed_rpm*pi/30)/1000;
for name=names
    for bus=[350 400 422 487 500 550 650 750 844]
        for turns=[0.5 0.6 0.7 0.8 0.9 1 1.1 1.25]
            M=study_machine(P,name,bus,turns);
            for j=1:height(devices)
                D=devices(j,:);
                voltageStress=1.10*M.BridgeBus_V+60;
                allowed=D.Rating_V*D.Derate;
                parallels=[3 4 6 8];
                if D.Rating_V==1200, parallels=1:2; end
                for units=parallels
                    sharing=0.10*(units>1);
                    linePeak=0.8*D.Pulse_A*units/(1+sharing);
                    lineContinuous=0.8*sqrt(2)*D.Continuous_A*units/(1+sharing);
                    standstill=0.8*D.Continuous_A*units/(1+sharing);
                    if voltageStress>allowed
                        state=table; reason="blocking_voltage";
                    else
                        state=match_points(M,target,linePeak,lineContinuous,"current",2401);
                        atZero=target.Speed_rpm==0;
                        state.Feasible(atZero)=state.Feasible(atZero) & state.LinePeak_A(atZero)<=standstill;
                        reason="dq_or_standstill";
                    end
                    for fsw=[5000 7000 10000]
                        matched=0; full=false; current=NaN; eta=NaN; temperature=NaN;
                        scaleOutside=NaN; dcAmp=NaN; status=reason;
                        if ~isempty(state)
                            loss=device_loss(M,D,state.LinePeak_A,units,fsw,2e-6,sharing);
                            shaft=state.ShaftPower_kW*1000;
                            dc=state.DCPreInverter_kW*1000+loss.Inverter_W;
                            allowedTj=min(150,D.TjMax_C-15);
                            valid=state.Feasible & loss.Tj_C<=allowedTj & dc<=250e3 & dc<=650*bus;
                            matched=nnz(valid);
                            full=matched==N;
                            current=max(state.LinePeak_A,[],'omitnan');
                            dcAmp=max(dc,[],'omitnan')/bus;
                            temperature=max(loss.Tj_C,[],'omitnan');
                            scaleOutside=nnz(loss.EventCurrentAboveAnchor & state.Feasible);
                            if valid(probe), eta=100*shaft(probe)/dc(probe); end
                            if all(state.Feasible), status="thermal_or_pack"; end
                            if full, status="model_candidate"; end
                        end
                        nPositions=M.Positions;
                        factor=1;
                        if D.Rating_V~=1200, factor=0.16; end % sensitivity coefficient, not price
                        semi=34*(nPositions/6)*units*factor;
                        controls=8+7*(nPositions/6)+2*(name=="Delta");
                        links=9+3*(nPositions==12)+3*(844/bus-1);
                        cooling=8+2*(nPositions==12)+max(0,units-1)*0.4;
                        motor=28+4*(name=="DTP")+2*(name=="OEW")+5*abs(1-turns);
                        assembly=6+2*(nPositions==12)+0.5*(units-1);
                        inverter=semi+controls+links+cooling+assembly;
                        total=inverter+motor;
                        platform=-8*(1-bus/844)+4*max(0,844/bus-1);
                        parityFactor=(100-(total-semi))/(34*(nPositions/6)*units);
                        moduleArea=NaN;
                        if D.Rating_V==1200, moduleArea=nPositions*units/2; end
                        row=table(name,bus,turns,D.Part,D.Rating_V,voltageStress,allowed,units, ...
                            nPositions,nPositions*units/D.UnitsPerPackage,nPositions*units*D.DiePerPosition, ...
                            moduleArea,fsw,status,matched,N,full,eta,temperature,current,dcAmp,scaleOutside, ...
                            semi,controls,links,cooling,motor,assembly,inverter,total,platform, ...
                            total-0.4*semi,total+0.4*semi,parityFactor,100*total/maximumPower,maximumPower, ...
                            'VariableNames',{'Topology','Bus_V','Turns','Part','Rating_V','MaxStress_V','AllowedStress_V', ...
                            'Parallel','Positions','Packages','DiesNominal','HalfBridgeAreaUnits','PWM_Hz','Status', ...
                            'MatchedPoints','TotalPoints','Feasible','PartialEtaAt6krpm_pct','MaxTjEstimate_C', ...
                            'MaxLine_A','MaxPack_A','PointsAboveEnergyAnchor','PowerSemiIndex','ControlAndSensingIndex', ...
                            'LinkBusbarConnectorIndex','CoolingIndex','MotorWindingAndManufactureIndex','AssemblyIndex', ...
                            'InverterIndex','DriveBOMIndex','PlatformIncrementIndex','DriveBOMLowIndex', ...
                            'DriveBOMHighIndex','BreakEvenUnitCostFactor','IndexUnits_per_100kW','MatchedTargetPeak_kW'});
                        results=[results;row]; %#ok<AGROW>
                    end
                end
            end
        end
    end
end
valid=results.Feasible & isfinite(results.PartialEtaAt6krpm_pct);
reference=valid & results.Topology=="Y" & results.Bus_V==844 & results.Turns==1 & ...
    results.Rating_V==1200 & results.PWM_Hz==7000;
assert(any(reference),'An equal-performance Y reference is required for BOM normalization.');
indices=find(reference);
[basis,j]=min(results.DriveBOMIndex(indices));
refIndex=indices(j);
base=results(refIndex,:);
results.EqualPerformanceBOM_Y100=100*results.DriveBOMIndex/basis;
results.EqualPerformanceLow_Y100=100*results.DriveBOMLowIndex/basis;
results.EqualPerformanceHigh_Y100=100*results.DriveBOMHighIndex/basis;
results.BreakEvenUnitCostFactor=(basis-(results.DriveBOMIndex-results.PowerSemiIndex))./ ...
    (34*(results.Positions/6).*results.Parallel);
results.Target_kW_per_HalfBridgeAreaUnit=results.MatchedTargetPeak_kW./results.HalfBridgeAreaUnits;
pool=results(valid,:);
score=[pool.DriveBOMIndex -pool.PartialEtaAt6krpm_pct pool.MaxTjEstimate_C pool.Bus_V];
front=true(height(pool),1);
for j=1:height(pool)
    front(j)=~any(all(score<=score(j,:),2) & any(score<score(j,:),2));
end
writetable(results,fullfile(outDir,'case05_candidates.csv'));
writetable(pool(front,:),fullfile(outDir,'case05_pareto.csv'));
writetable(results(refIndex,:),fullfile(outDir,'case05_y_reference.csv'));
fprintf('P9_COST_OK %d candidates, %d conditional matches and %d nondominated\n', ...
    height(results),height(pool),nnz(front));
fprintf('P9_BOM_BASE %s, %d parallel per location, raw index %.2f\n',base.Part,base.Parallel,basis);
end
