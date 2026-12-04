function result = dq_operating_points(M,speed,linePeak,dcLimit,copperCurrent,shaftTorque,objective,gridPoints)
%DQ_OPERATING_POINTS Max shaft torque, or fixed torque with minimum I or V.
% Eliminate iq analytically at fixed id and use a converged 1-D id grid.
arguments
    M struct
    speed (:,1) double
    linePeak (1,1) double {mustBePositive}
    dcLimit (1,1) double {mustBePositive}
    copperCurrent (1,1) double {mustBePositive}
    shaftTorque (:,1) double = nan(size(speed))
    objective (1,1) string = "current"
    gridPoints (1,1) double {mustBeInteger,mustBeGreaterThan(gridPoints,1)} = 2401
end
assert(numel(shaftTorque)==numel(speed));
assert(any(objective==["current","voltage"]));
assert(all(isnan(shaftTorque)) || all(isfinite(shaftTorque)),'Use envelope or fixed torque per call.');
Imax=min(linePeak/M.LineFactor,copperCurrent);
idGrid=linspace(-min(M.DemagLimit,Imax),0,gridPoints);
id=nan(size(speed)); iq=id;
envelope=all(isnan(shaftTorque));
for k=1:numel(speed)
    wm=speed(k)*pi/30;
    we=M.p*wm;
    K=1.5*M.p*(M.Flux+(M.Ld-M.Lq)*idGrid);
    iqCircle=sqrt(max(0,Imax^2-idGrid.^2));
    a=M.R*idGrid; b=-we*M.Lq; c=we*(M.Ld*idGrid+M.Flux); d=M.R;
    if envelope
        assert(wm>=0,'Use fixed torque for the reverse quadrants.');
        % Voltage ellipse: A iq² + 2 B iq + C <= 0.
        A=b^2+d^2; B=a*b+c*d; C=a.^2+c.^2-M.Vlimit^2;
        determinant=B.^2-A*C;
        upperV=(-B+sqrt(max(0,determinant)))/A;
        lowerV=(-B-sqrt(max(0,determinant)))/A;
        % DC power includes electromagnetic mechanical power plus copper.
        ac=1.5*M.R; bc=K*wm; cc=ac*idGrid.^2-dcLimit;
        upperDC=-2*cc./(bc+sqrt(bc.^2-4*ac*cc));
        if isinf(dcLimit), upperDC(:)=inf; end
        request=min(min(iqCircle,upperV),upperDC);
        tx=K.*request-M.B*wm;
        tx(determinant<0 | request<max(0,lowerV) | tx<0)=-inf;
        [best,j]=max(tx);
        if ~isfinite(best), continue; end
    else
        request=(shaftTorque(k)+M.B*wm)./K;
        voltage=hypot(a+b*request,c+d*request);
        current=hypot(idGrid,request);
        dcPower=(shaftTorque(k)+M.B*wm)*wm+1.5*M.R*current.^2;
        valid=abs(request)<=iqCircle+1e-9 & abs(dcPower)<=dcLimit+1e-6;
        if objective=="current"
            score=current;
            valid=valid & voltage<=M.Vlimit+1e-8;
        else
            score=voltage;
        end
        score(~valid)=inf;
        [best,j]=min(score);
        if ~isfinite(best), continue; end
    end
    id(k)=idGrid(j);
    iq(k)=request(j);
end
wm=speed*pi/30; we=M.p*wm;
te=1.5*M.p*(M.Flux+(M.Ld-M.Lq)*id).*iq;
shaft=te-M.B*wm;
v=hypot(M.R*id-we.*(M.Lq*iq),M.R*iq+we.*(M.Ld*id+M.Flux));
current=hypot(id,iq);
copper=1.5*M.R*current.^2;
result=table(speed,shaft,shaft.*wm/1000,id,iq,current,current*M.LineFactor,v, ...
    1-v/M.Vlimit,copper,(te.*wm+copper)/1000,isfinite(iq) & v<=M.Vlimit+1e-7, ...
    'VariableNames',{'Speed_rpm','ShaftTorque_Nm','ShaftPower_kW','Id_A','Iq_A', ...
    'EquivalentWindingPeak_A','LinePeak_A','WindingVoltagePeak_V','VoltageHeadroom', ...
    'Copper_W','DCPreInverter_kW','Feasible'});
end
