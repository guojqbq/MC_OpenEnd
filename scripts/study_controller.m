function study_controller(P,names,speed,outDir)
%STUDY_CONTROLLER Fixed positions vs equal half-bridge/die-count budgets.
devices=study_devices();
D=devices(devices.Part=="CAB450M12XM3",:);
data=table; unlimited=table; resources=table;
for name=names
    M=study_machine(P,name);
    legs=M.Positions/2;
    for boundary=["fixed_position","six_leg_platform","equal_area_independent"]
        parallel=1; unbalance=0; physicalLegs=legs;
        if boundary~="fixed_position"
            parallel=6/legs;
            physicalLegs=6;
            if parallel==2, unbalance=0.10; end
        end
        equalAllocation=(boundary=="equal_area_independent");
        gateChannels=2*physicalLegs;
        commandChannels=M.Positions;
        if equalAllocation && parallel==2, gateChannels=M.Positions; end
        candidates=(1:1700).';
        probe=device_loss(M,D,candidates,parallel,7000,2e-6,unbalance);
        unitPeak=candidates*(1+unbalance)/parallel;
        pulseOk=unitPeak<=0.8*D.Pulse_A & probe.Tj_C<=150;
        currentOk=pulseOk & unitPeak/sqrt(2)<=0.8*D.Continuous_A;
        maxPeak=max(candidates(pulseOk));
        maxCont=max(candidates(currentOk));
        % With stationary current angle a single switch can carry conduction
        % for much longer than assumed by the rotating-wave thermal check.
        zeroSpeedLimit=min(maxCont,0.8*D.Continuous_A*parallel/(1+unbalance));
        for duty=["peak","continuous"]
            line=maxPeak; copper=M.PeakCopperCurrent;
            if duty=="continuous", line=maxCont; copper=M.ContinuousCopperCurrent; end
            for budget=[245e3 inf]
            rows=dq_operating_points(M,speed,line,budget,copper);
            rows(1,:)=dq_operating_points(M,speed(1),zeroSpeedLimit,budget,copper);
            loss=device_loss(M,D,rows.LinePeak_A,parallel,7000,2e-6,unbalance);
            dies=M.Positions*parallel*D.DiePerPosition;
            areaUnits=dies/(2*D.DiePerPosition);
            rows=addvars(rows,repmat(name,height(rows),1),repmat(boundary,height(rows),1), ...
                repmat(duty,height(rows),1),loss.Tj_C,rows.LinePeak_A/line, ...
                rows.ShaftPower_kW/areaUnits,loss.EventCurrentAboveAnchor, ...
                'Before',1,'NewVariableNames',{'Topology','ResourceCase','Duty','TjEstimate_C', ...
                'LineCurrentUtilization','kW_per_HalfBridgeAreaUnit','AboveSwitchingAnchor'});
            rows=addvars(rows,repmat(budget/1000,height(rows),1), ...
                'Before',1,'NewVariableNames',{'DCPreInverterBudget_kW'});
            if isfinite(budget)
                data=[data;rows]; %#ok<AGROW>
            else
                unlimited=[unlimited;rows]; %#ok<AGROW>
            end
            end
        end
        sensors=3+3*(name=="DTP")+3*(name=="Delta");
        terminals=3+3*any(name==["OEW","DTP"]);
        legSensors=physicalLegs*(parallel>1); % extra branch monitoring for sharing trials
        row=table(name,boundary,D.Part,legs,physicalLegs,M.Positions,parallel,physicalLegs,dies,areaUnits,NaN, ...
            gateChannels,commandChannels,sensors,legSensors,M.Positions/6,terminals,2,90, ...
            loss.EffectiveRds_Ohm,unbalance,maxPeak,maxCont,zeroSpeedLimit,parallel==1, ...
            'VariableNames',{'Topology','ResourceCase','Part','FunctionalLegs','PhysicalLegs', ...
            'FunctionalSwitchPositions','ParallelPerPosition','HalfBridgePackages','DieCount', ...
            'HalfBridgeAreaUnits','ActiveSiliconArea_mm2','DriverOutputs','PWMCommands', ...
            'MachineCurrentSensors','SharingSensors','BridgeDCCurrentSensors','MotorTerminals', ...
            'AssumedLinkCap_mF','CaseTemperature_C','EffectiveRds125_Ohm','SharingErrorAssumption', ...
            'RotatingLinePeak_A','ContinuousLinePeak_A','StandstillLinePeak_A','SharingNoParallelRequired'});
        resources=[resources;row]; %#ok<AGROW>
    end
end
writetable(data,fullfile(outDir,'case02_envelope.csv'));
writetable(unlimited,fullfile(outDir,'case02_envelope_unlimited.csv'));
writetable(resources,fullfile(outDir,'case02_resources.csv'));
fprintf('P6_RESOURCE_OK %d envelope rows and %d resource rows\n',height(data),height(resources));
end
