function [duty,zeroApplied]=star_oew_duties(u,zero,alpha,blend,current)
%STAR_OEW_DUTIES Common-carrier allocation for a shared DC link.
% u and zero are normalized winding voltages. At alpha=1, INV2
% has three identical duties. At blend=1, one pole can be clamped.
%#codegen
u=u-mean(u,1);
left=alpha*u;
right=-(1-alpha)*u;
zero=min(max(zero,max(right,[],1)-min(left,[],1)-1),1-max(left,[],1)+min(right,[],1));
zeroApplied=zero;
poles=[left+zero/2;right-zero/2];
[lo,j]=min(poles,[],1);
[hi,k]=max(poles,[],1);
center=(1-hi-lo)/2;
bridgeCurrent=[current;-current];
columns=1:size(poles,2);
top=abs(bridgeCurrent(sub2ind(size(poles),k,columns)));
bottom=abs(bridgeCurrent(sub2ind(size(poles),j,columns)));
useTop=top>bottom | (top==bottom & u(1,:)<0);
edge=-lo;
edge(useTop)=1-hi(useTop);
duty=min(1,max(0,poles+center+blend*(edge-center)));
end
