// Independent P12 constant-parameter reference, not a MATLAB or switching simulation.
// Run: node scripts/p12_envelope_reference.mjs
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
function calculateReference(resourceText) {
  const [header,...lines]=resourceText.trim().split(/\r?\n/);
  const cols=header.split(",");
  const resources=lines.map(l=>Object.fromEntries(l.split(",").map((v,i)=>[cols[i],v])));
  const names=["Y","Delta","OEW","DTP"], R0=.0289,Ld0=.000442,Lq0=.001931,psi0=.161,p=3,B=.001,I0=735.4,cap0=549.396;
  function curve(name,turns,line,standstill,budget,cap,grid,copperBase=I0) {
    const f={Y:1,Delta:Math.sqrt(3),OEW:1,DTP:.5}[name];
    const V=844*.95*({Y:1/Math.sqrt(3),Delta:1,OEW:1,DTP:1/Math.sqrt(3)}[name]);
    const R=R0*turns**2,Ld=Ld0*turns**2,Lq=Lq0*turns**2,psi=psi0*turns,Cu=copperBase/turns,dm=.85*I0/turns;
    let out=[];
    for(let n=0;n<=18000;n+=100) {
      const w=n*Math.PI/30,we=p*w,il=n===0?standstill:line,imax=Math.min(il/f,Cu),idmax=Math.min(dm,imax);
      const a=-we*Lq,d=R,A=a*a+d*d;
      let best=-Infinity,bestI=Infinity,point=null;
      for(let j=0;j<grid;j++){
        const id=-idmax+j*idmax/(grid-1), k=1.5*p*(psi+(Ld-Lq)*id),z=R*id,c=we*(Ld*id+psi),bb=z*a+c*d,cc=z*z+c*c-V*V,disc=bb*bb-A*cc;
        if(disc<0)continue;
        const hi=(-bb+Math.sqrt(disc))/A,lo=(-bb-Math.sqrt(disc))/A,ic=Math.sqrt(Math.max(0,imax*imax-id*id));
        let dcHi=Infinity;
        if(Number.isFinite(budget)){
          const pc=1.5*R*id*id-budget*1000;if(pc>0)continue;
          const pb=k*w,pa=1.5*R;
          dcHi=-2*pc/(pb+Math.sqrt(pb*pb-4*pa*pc));
        }
        const iq=Math.min(ic,hi,dcHi,(cap+B*w)/k);
        if(iq<Math.max(0,lo)-1e-9)continue;
        const t=k*iq-B*w,ii=Math.hypot(id,iq);
        if(t<-1e-8)continue;
        if(t>best+1e-7 || (Math.abs(t-best)<=1e-7&&ii<bestI)){
          best=t;bestI=ii;
          const v=Math.hypot(z+a*iq,c+d*iq),cu=1.5*R*ii*ii,mech=t*w/1000,dc=(k*iq*w+cu)/1000;
          const active=[];
          if(V-v<=.002*V)active.push("voltage");
          if(Cu-ii<=.002*Cu)active.push("copper_current_proxy");
          if(il-ii*f<=.002*il)active.push("line_current");
          if(dm+id<=.002*dm)active.push("assumed_demag");
          if(Number.isFinite(cap)&&cap-t<=.002*cap)active.push("application_cap");
          if(Number.isFinite(budget)&&budget-dc<=.002*budget)active.push("motor_input_budget");
          point={Speed_rpm:n,ShaftTorque_Nm:t,ShaftPower_kW:mech,Id_A:id,Iq_A:iq,EquivalentWindingPeak_A:ii,LinePeak_A:ii*f,WindingVoltagePeak_V:v,WindingLimit_V:V,Copper_W:cu,DCPreInverter_kW:dc,DCPreInverterCurrent_A:dc*1000/844,ActiveConstraints:active.join(";")||"none",Feasible:1};
        }
      }
      if(!point)throw Error("infeasible "+name+" "+n);
      if(point.WindingVoltagePeak_V>V+1e-6||point.EquivalentWindingPeak_A>Cu+1e-6||point.LinePeak_A>il+1e-6||point.Id_A<-dm-1e-6||point.ShaftTorque_Nm>cap+1e-6||point.DCPreInverter_kW>budget+1e-6)throw Error("constraint violation");
      out.push(point);
    }
    return out;
  }
  const all=[], summary=[];
  function run(name,scenario,resource,turns,line,standstill,budget,cap,copper=I0) {
    const a=curve(name,turns,line,standstill,budget,cap,2401,copper), b=curve(name,turns,line,standstill,budget,cap,4801,copper);
    const diff=Math.max(...a.map((x,i)=>Math.abs(x.ShaftTorque_Nm-b[i].ShaftTorque_Nm)));
    const tag={Scenario:scenario,ResourceCase:resource,Topology:name,Turns:turns,MotorInputBudget_kW:budget,ApplicationTorqueCap_Nm:cap};
    for(const row of b)all.push({...tag,...row});
    const peak=b.reduce((x,y)=>x.ShaftPower_kW>y.ShaftPower_kW?x:y), t10=b[100],t15=b[150],t18=b[180];
    summary.push({...tag,PeakTorque_Nm:Math.max(...b.map(x=>x.ShaftTorque_Nm)),PeakPower_kW:peak.ShaftPower_kW,PeakPowerRPM:peak.Speed_rpm,T10k_Nm:t10.ShaftTorque_Nm,T15k_Nm:t15.ShaftTorque_Nm,T18k_Nm:t18.ShaftTorque_Nm,InputAtPeakPower_kW:peak.DCPreInverter_kW,GridMaxDiff_Nm:diff});
    return b;
  }
  for(const budget of [250,Infinity]){
    const curves={};
    for(const name of names)curves[name]=run(name,"case01_reference","same_position",1,I0,I0,budget,cap0);
    if(curves.OEW.some((v,i)=>v.ShaftTorque_Nm+0.1<curves.Y[i].ShaftTorque_Nm))throw Error("OEW nesting violated");
    if(curves.DTP.some((v,i)=>Math.abs(v.ShaftTorque_Nm-curves.Y[i].ShaftTorque_Nm)>1e-7))throw Error("DTP baseline mismatch");
  }
  for(const row of resources.filter(r=>r.ResourceCase==="six_leg_platform")){
    run(row.Topology,"case02_reference",row.ResourceCase,1,+row.RotatingLinePeak_A,+row.StandstillLinePeak_A,Infinity,cap0);
    run(row.Topology,"case02_raw_upper_bound",row.ResourceCase,1,+row.RotatingLinePeak_A,+row.StandstillLinePeak_A,Infinity,Infinity);
    for(const turns of [.75,.5])run(row.Topology,"turns_sensitivity",row.ResourceCase,turns,+row.RotatingLinePeak_A,+row.StandstillLinePeak_A,Infinity,cap0);
  }
  function csv(data){const h=Object.keys(data[0]);return h.join(",")+"\n"+data.map(x=>h.map(k=>typeof x[k]==="number"?(Number.isFinite(x[k])?String(+x[k].toFixed(9)):"Inf"):x[k]).join(",")).join("\n")+"\n";}
  return {all:csv(all),summary:csv(summary),summaryObjects:summary};
}
const root=path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const dir=path.join(root,'results','four_topology');
const r=calculateReference(fs.readFileSync(path.join(dir,'case02_resources.csv'),'utf8'));
fs.writeFileSync(path.join(dir,'p12_reference_envelope.csv'),r.all);
fs.writeFileSync(path.join(dir,'p12_reference_summary.csv'),r.summary);
console.log('P12 reference computed; not R2026a validation');
