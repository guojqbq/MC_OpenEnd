function next=star_oew_decision(previous,starLoss,openLoss,starReserve,elapsed,minDwell,minGain)
%STAR_OEW_DECISION Prefer feasible modes and suppress small loss crossovers.
% Modes 0, 1, 3 mean no feasible candidate, electronic STAR, optimized OEW.
if ~isfinite(starLoss) || starReserve<0
    next=3*isfinite(openLoss);
elseif ~isfinite(openLoss)
    next=1;
elseif previous==0
    next=1+2*(openLoss<starLoss);
else
    next=previous;
    if elapsed>=minDwell
        if previous==1 && starLoss-openLoss>minGain, next=3; end
        if previous==3 && openLoss-starLoss>minGain && starReserve>=.10, next=1; end
    end
end
end
