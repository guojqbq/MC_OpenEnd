// P12 voltage matching reference: conditional capped 844 V Y envelope, no imposed motor-input budget.
// Not a switching, thermal or product validation. Run after p12_envelope_reference.mjs.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
function voltageMatch(envelopeText,resourceText){
function parse(s){const [h,...ls]=s.trim().split(/\r?\n/);const ks=h.split(",");return ls.map(l=>Object.fromEntries(l.split(",").map((v,i)=>[ks[i],v])));}
const E=parse(envelopeText),R=parse(resourceText),Y=E.filter(r=>r.Scenario==="case01_reference"&&r.Topology==="Y"&&r.MotorInputBudget_kW==="Inf");
if(Y.length!==181)throw Error("invalid target");
const out=[],details=[];
for(const resource of ["same_position","six_leg_platform"])for(const name of ["Y","Delta","OEW","DTP"])for(const turns of [1,.75,.5]){
 const rr=R.find(r=>r.ResourceCase==="six_leg_platform"&&r.Topology===name);const line=resource==="same_position"?735.4:+rr.RotatingLinePeak_A,standstill=resource==="same_position"?735.4:+rr.StandstillLinePeak_A;
 const f={Y:1,Delta:Math.sqrt(3),OEW:1,DTP:.5}[name],vf={Y:1/Math.sqrt(3),Delta:1,OEW:1,DTP:1/Math.sqrt(3)}[name],p=3,B=.001,Rw=.0289*turns**2,Ld=.000442*turns**2,Lq=.001931*turns**2,psi=.161*turns;
 function candidates(row,cb){let n=+row.Speed_rpm,w=n*Math.PI/30,we=p*w,t=+row.ShaftTorque_Nm,imax=Math.min(735.4/turns,(n===0?standstill:line)/f),dm=Math.min(.85*735.4/turns,imax);
 for(let j=0;j<=4800;j++){const id=-dm+j*dm/4800,k=1.5*p*(psi+(Ld-Lq)*id),iq=(t+B*w)/k,I=Math.hypot(id,iq);if(I>imax+1e-7)continue;const v=Math.hypot(Rw*id-we*Lq*iq,Rw*iq+we*(Ld*id+psi)),cu=1.5*Rw*I*I,input=(t*w+B*w*w+cu)/1000;cb({n,t,id,iq,I,v,cu,input});}}
 let bus=0,bind=null,failed=0;for(const row of Y){let best=null;candidates(row,x=>{if(!best||x.v<best.v)best=x;});if(!best){failed++;continue;}let need=best.v/(.95*vf);if(need>bus){bus=need;bind=best.n;}}
 let maxInput=0,maxDC=0,maxLine=0,at10=null;
 if(!failed){for(const row of Y){let best=null;candidates(row,x=>{if(x.v<=bus*.95*vf+1e-7&&(!best||x.I<best.I))best=x;});if(!best)throw Error("voltage match lost");maxInput=Math.max(maxInput,best.input);maxDC=Math.max(maxDC,best.input*1000/bus);maxLine=Math.max(maxLine,best.I*f);if(best.n===10000)at10=best;details.push({ResourceCase:resource,Topology:name,Turns:turns,MinBridgeBus_V:bus,Speed_rpm:best.n,TargetTorque_Nm:best.t,Id_A:best.id,Iq_A:best.iq,LinePeak_A:best.I*f,Copper_W:best.cu,MotorInput_kW:best.input,DCPreInverterCurrent_A:best.input*1000/bus});}}
 out.push({ResourceCase:resource,Topology:name,Turns:turns,Feasible:failed?0:1,FailedGridPoints:failed,MinimumBus_V:failed?NaN:bus,Reduction_vs844_pct:failed?NaN:100*(1-bus/844),BindingRPM:failed?NaN:bind,PeakMotorInput_kW:failed?NaN:maxInput,PeakDCPreInverterCurrent_A:failed?NaN:maxDC,PeakLineCurrent_A:failed?NaN:maxLine,CopperAt10k_W:at10?.cu??NaN});
}
function csv(data){const h=Object.keys(data[0]);return h.join(",")+"\n"+data.map(x=>h.map(k=>typeof x[k]==="number"?(Number.isFinite(x[k])?String(+x[k].toFixed(9)):"NaN"):x[k]).join(",")).join("\n")+"\n";}
return {summary:csv(out),detail:csv(details),out};
}
const dir=path.join(path.dirname(path.dirname(fileURLToPath(import.meta.url))),'results','four_topology');
const r=voltageMatch(fs.readFileSync(path.join(dir,'p12_reference_envelope.csv'),'utf8'),fs.readFileSync(path.join(dir,'case02_resources.csv'),'utf8'));
fs.writeFileSync(path.join(dir,'p12_voltage_reference_summary.csv'),r.summary);
fs.writeFileSync(path.join(dir,'p12_voltage_reference_detail.csv'),r.detail);
console.log('P12 voltage reference calculated; not R2026a validation');
