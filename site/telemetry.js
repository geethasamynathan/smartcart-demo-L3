// Only the local monitoring reverse proxy accepts browser telemetry.
const labTelemetry = location.hostname === 'localhost' && location.port === '8080';
const hex = n => Array.from(crypto.getRandomValues(new Uint8Array(n)),x=>x.toString(16).padStart(2,'0')).join('');
const ns = ms => String(BigInt(Math.round(ms))*1000000n);
const resource = {attributes:[{key:'service.name',value:{stringValue:'smartcart-browser'}},{key:'service.version',value:{stringValue:'1.0.0'}}]};
function sendTelemetry(path,body){if(labTelemetry)fetch('/otlp/v1/'+path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body),keepalive:true}).catch(()=>{});}
function reportOperation(name,result,start=Date.now()){
 const traceId=hex(16),spanId=hex(8), end=Date.now();
 const attributes=[{key:'result',value:{stringValue:result}}];
 sendTelemetry('traces',{resourceSpans:[{resource,scopeSpans:[{scope:{name:'smartcart'},spans:[{traceId,spanId,name,kind:1,startTimeUnixNano:ns(start),endTimeUnixNano:ns(end),attributes,status:{code:result==='failure'?2:1}}]}]}]});
 sendTelemetry('logs',{resourceLogs:[{resource,scopeLogs:[{scope:{name:'smartcart'},logRecords:[{timeUnixNano:ns(end),severityNumber:result==='failure'?17:9,body:{stringValue:name+' '+result},traceId,spanId,attributes}]}]}]});
}
window.addEventListener('error',()=>reportOperation('javascript.exception','failure'));
window.addEventListener('unhandledrejection',()=>reportOperation('javascript.rejection','failure'));
window.addEventListener('load',()=>reportOperation('page.load','success',performance.timeOrigin));
