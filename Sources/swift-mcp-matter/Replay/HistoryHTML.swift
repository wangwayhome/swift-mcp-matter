// Embedded so the CLI, the app and an unpacked ZIP all render the same offline file.
let historyHTML = #"""
<!doctype html>
<html lang="zh-Hans">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>HA 与 Matter 变化对照 · Matter Desk</title>
<style>
:root{color-scheme:light;--ink:#152e3b;--muted:#536a76;--line:#d9e4e7;--blue:#075ec6;--teal:#08766b;--orange:#b84e0d}
*{box-sizing:border-box}
body{margin:0;background:#f4f7f8;color:var(--ink);font:14px/1.55 -apple-system,BlinkMacSystemFont,"PingFang SC","Microsoft YaHei",sans-serif;font-variant-numeric:tabular-nums}
main{max-width:1130px;margin:auto;padding:24px 32px}
header,nav,.row,.controls,.brand,.key,.scrub{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
header,.row{justify-content:space-between}
.brand{font-size:17px;font-weight:700;letter-spacing:.01em}
.brand svg{background:var(--blue);border-radius:9px}
h1,h2,p{margin:0}
h1{font-size:clamp(24px,3.4vw,35px);letter-spacing:-.03em;line-height:1.3;margin-bottom:8px}
h2{font-size:17px}
p,.muted,small{color:var(--muted)}
.title{margin:26px 0 18px}
main>section,.block{background:white;border:1px solid var(--line);border-radius:16px;padding:20px 22px}
button,select,input{font:inherit;accent-color:var(--blue)}
button,select{cursor:pointer;border:1px solid #ccd9df;border-radius:8px;color:var(--ink);background:white;padding:7px 13px}
button:hover,select:hover{background:#eff6ff}
button:focus-visible,select:focus-visible,input:focus-visible,canvas:focus-visible{outline:3px solid #589be4;outline-offset:3px}
button[aria-pressed=true]{border-color:var(--blue);background:var(--blue);color:white}
button:disabled{opacity:.5;cursor:default}
nav{gap:7px}
.controls{justify-content:space-between;margin-bottom:14px}
select{margin-left:8px}
.metrics{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:1px;background:var(--line);border:1px solid var(--line);overflow:hidden;border-radius:13px;margin-bottom:14px}
.metrics>div{padding:16px 20px;background:white}
strong{font-size:29px;letter-spacing:-.025em;display:block;line-height:1.35;margin-top:4px}
.metrics>div:first-child strong{color:var(--teal)}
.metrics span,small,.key{font-size:13px;color:var(--muted)}
.key>span:before{content:"";display:inline-block;width:9px;height:9px;border-radius:100%;background:var(--blue);margin-right:6px}
.key>span:nth-child(2):before{background:var(--orange)}
.plot{position:relative;margin-top:10px}
canvas{display:block;width:100%;height:238px;touch-action:pan-y;cursor:crosshair}
.scrub{border-top:1px solid var(--line);padding-top:13px;gap:16px}
.scrub input{flex:1;min-width:70px;max-width:100%}
#sample{font-weight:600;min-width:192px}
#notice{display:none;background:#fff5e7;color:#8f400a;border-radius:9px;padding:9px 13px;margin-top:10px}
.bottom{display:grid;grid-template-columns:1.05fr 1fr;gap:14px;margin-top:14px}
table{width:100%;border-collapse:collapse;margin:13px 0 10px;text-align:right;font-size:13px}
td,th{border-bottom:1px solid #e4ebee;padding:7px 4px}
th{font-weight:500;color:var(--muted)}
td:first-child,th:first-child{text-align:left}
tr:last-child td{border-bottom:0}
tr.current{color:#004fae;background:#edf6ff;font-weight:650}
td>button{padding:1px 4px;font-size:13px;border:0;background:transparent;color:var(--blue);text-decoration:underline;text-underline-offset:3px}
.bar{display:inline-block;width:58px;height:6px;background:#e4edf3;border-radius:4px;margin-right:8px;text-align:left;overflow:hidden;vertical-align:middle}
.bar i{display:block;background:var(--teal);height:100%;border-radius:4px}
.help{padding:15px;margin:16px 0 8px;border-radius:10px;background:#f0f5f7}
footer{font-size:12px;color:var(--muted);padding:18px 0 6px}
@media(max-width:780px){
main{padding:16px}.metrics{grid-template-columns:1fr 1fr}.metrics>div{padding:12px 14px}
main>section,.block{padding:16px}.bottom{grid-template-columns:1fr}
strong{font-size:25px}.scrub{gap:10px}#sample{min-width:0;width:100%}canvas{height:210px}
}
@media(max-width:435px){.bar{display:none}td,th{font-size:12px}.key{font-size:11px}.metrics span,small{font-size:12px}}
@media print{body{background:white}main{padding:0}#print,.scrub button,input{display:none}.bottom{grid-template-columns:1fr 1fr}.block,section{break-inside:avoid}canvas{height:170px}*{print-color-adjust:exact}}
</style>
</head>
<body>
<main>
<header><div class="brand"><svg width="32" height="32" viewBox="0 0 32 32" aria-hidden="true"><path d="M5 17h5l3-10 5 18 3-10 2 2h4" stroke="white" fill="none" stroke-linecap="round" stroke-linejoin="round" stroke-width="2.4"/></svg>Matter Desk</div>
<button id="print">打印本页</button></header>
<div class="title"><h1>HA 与 Matter 变化对照</h1><p id="caption">请启用 JavaScript 打开此离线报告。</p></div>
<div class="controls">
<nav id="tabs" aria-label="测量项"></nav>
<label>匹配窗口<select id="window"></select></label>
</div>
<div class="metrics" aria-live="polite">
<div><span>唯一匹配</span><strong id="paired"></strong><small id="total"></small></div>
<div><span>未匹配 · 本机 / HA</span><strong id="apart"></strong><small>两侧分别计数</small></div>
<div><span>时间差中位数</span><strong id="median"></strong><small>HA 减去本机</small></div>
<div><span>绝对时间差 P95</span><strong id="p95"></strong><small id="peak"></small></div>
</div>
<section>
<div class="row"><h2>记录时间差 <small>ms</small></h2><div class="key"><span>唯一匹配的变化</span><span>当前选中</span></div></div>
<div class="plot"><canvas id="plot" tabindex="0" aria-label="时间差散点图。用左右方向键逐条查看。"></canvas></div>
<div class="scrub"><output id="sample" aria-live="polite"></output><input id="cursor" type="range" min="0" step="1" aria-label="按时间选择匹配记录"><button id="peakBtn">定位最大值</button></div>
<div id="notice"></div>
</section>
<div class="bottom">
<div class="block">
<h2>切换匹配窗口</h2>
<table><thead><tr><th>允许时间差</th><th>唯一匹配</th><th>本机未匹配</th><th>HA 未匹配</th></tr></thead><tbody id="bands"></tbody></table>
<p>每个窗口单独核算。放宽窗口可能引入多个候选，匹配数也可能下降。</p>
</div>
<div class="block">
<h2>未匹配记录</h2>
<table><thead><tr><th>原因</th><th>本机</th><th>HA</th></tr></thead><tbody id="causes"></tbody></table>
<p>同一次变化超出窗口时，两边可能各留一条记录。未匹配数量不能直接解释为丢包。</p>
<div class="help" id="note"></div>
<p>仅统计两端共同观测期间的变化。排除初始值，在窗口内按前后值、唯一性与先后顺序匹配。</p>
</div>
</div>
<footer>离线报告 · 使用相对时间，已省略设备名称、实体 ID、具体日期和原始读数。</footer>
</main>
<script>
"use strict";
const report=/*HISTORY_DATA*/;
const $=id=>document.getElementById(id);
const canvas=$("plot"),ctx=canvas.getContext("2d");
let active=0,width=report.window,selected=0,biggest=0,track,frame,points,x0=0,x1=0;
const text=(id,str)=>$(id).textContent=str;
function ms(v){return Number.isFinite(v)?v.toLocaleString("zh-CN",{maximumFractionDigits:1})+" ms":"—"}
function duration(v,precise=false){
 const t=Math.max(0,Math.floor(v)),pad=n=>String(n).padStart(2,"0");
 return (t>=3600000?pad(Math.floor(t/3600000))+":":"")+pad(Math.floor(t/60000)%60)+":"+pad(Math.floor(t/1000)%60)+(precise?"."+String(t%1000).padStart(3,"0"):"")
}
function cell(row,content){
 const c=row.insertCell();
 if(content instanceof Node)c.append(content);else c.textContent=content;
 return c
}
function button(label,fn){const b=document.createElement("button");b.textContent=label;b.addEventListener("click",fn);return b}
report.tracks.forEach((item,i)=>$("tabs").append(button(item.label,()=>{active=i;render()})));
for(const f of report.tracks[0].frames)$("window").add(new Option("± "+ms(f.window),String(f.window)));
$("window").onchange=()=>{width=Number($("window").value);render()};
$("print").onclick=()=>window.print();
$("cursor").oninput=e=>pick(Number(e.target.value));
$("peakBtn").onclick=()=>pick(biggest);
function render(){
 track=report.tracks[active];frame=track.frames.find(v=>v.window===width);points=frame.offsets;
 Array.from($("tabs").children).forEach((b,i)=>b.setAttribute("aria-pressed",i===active?"true":"false"));
 $("window").value=String(width);
 text("caption",[track.label,report.recording,"共同观测 "+duration(track.duration),"横轴从共同时间段起点计时"].filter(Boolean).join("　·　"));
 const n=points.length;
 text("paired",n.toLocaleString());text("total","区间内 本机 "+frame.local+" 次 · HA "+frame.remote+" 次");
 text("apart",(frame.local-n)+" / "+(frame.remote-n));
 text("median",ms(frame.median));text("p95",ms(frame.p95));
 biggest=0;
 for(let i=1;i<n;i++)if(Math.abs(points[i][1])>Math.abs(points[biggest][1]))biggest=i;
 text("peak",n?"最大绝对值 "+ms(Math.abs(points[biggest][1])):"没有可用样本");
 text("note","正值表示 HA 记录较晚。两端时钟、上报和处理都可能影响结果，不能据此确定网络延迟或控制来源。");
 const warnings=[];
 const c=track.coverage,localOutside=c.matterBefore+c.matterAfter,haOutside=c.haBefore+c.haAfter;
 if(localOutside+haOutside)warnings.push("共同区间之外，本机另有 "+localOutside+" 次、HA 另有 "+haOutside+" 次变化，未计入匹配。HA 的末行可能早于导出时间");
 if(track.evicted)warnings.push("订阅早期已覆盖 "+track.evicted+" 条记录");
 if(track.gaps)warnings.push("有 "+track.gaps+" 段不可用记录");
 if(!n)warnings.push("本窗口没有可唯一匹配的变化");
 $("notice").style.display=warnings.length?"block":"none";text("notice",warnings.join("。"));
 $("bands").replaceChildren();$("causes").replaceChildren();
 for(const m of track.frames){
  const r=$("bands").insertRow();if(m.window===width)r.className="current";
  cell(r,button("± "+ms(m.window),()=>{width=m.window;render()}));
  const count=m.offsets.length,bar=document.createElement("span"),part=document.createElement("i");
  bar.className="bar";part.style.width=(100*count/Math.max(1,m.local,m.remote))+"%";bar.append(part);
  cell(r,count).prepend(bar);cell(r,m.local-count);cell(r,m.remote-count)
 }
 frame.reasons.forEach((pair,i)=>{
  const r=$("causes").insertRow();
  cell(r,["窗口内无对应变化","重复候选或顺序冲突","共同时间段边界","不可用时段附近"][i]);cell(r,pair[0]);cell(r,pair[1]);
 });
 $("cursor").max=String(Math.max(0,n-1));$("cursor").disabled=n<2;$("peakBtn").disabled=!n;
 pick(n-1)
}
function pick(i){
 const n=points.length;
 selected=Math.max(0,Math.min(n-1,i));$("cursor").value=String(selected);
 text("sample",n?("#"+(selected+1)+"　+"+duration(points[selected][0],true)+"　"+(points[selected][1]>0?"+":"")+ms(points[selected][1])):"无匹配记录");
 draw()
}
function draw(){
 if(!points)return;
 const w=canvas.clientWidth,h=canvas.clientHeight,dpr=Math.min(3,window.devicePixelRatio||1);
 if(!w||!h)return;
 canvas.width=Math.round(w*dpr);canvas.height=Math.round(h*dpr);
 ctx.setTransform(dpr,0,0,dpr,0,0);ctx.font='12px -apple-system,system-ui,sans-serif';
 const b=h-30,top=15; x0=w<400?48:60;x1=w-26;
 const range=Math.max(1,track.duration);
 let low=0,high=0;
 for(const p of points){low=Math.min(low,p[1]);high=Math.max(high,p[1])}
 const stepRaw=Math.max(1,(high-low)/4),pow=Math.pow(10,Math.floor(Math.log10(stepRaw)));
 const step=([1,2,2.5,5,10].find(v=>v*pow>=stepRaw)||10)*pow;
 low=Math.floor(low/step)*step;high=Math.ceil(high/step)*step;
 if(low===high){low=-1;high=1}
 const x=t=>x0+(x1-x0)*t/range,y=v=>b-(b-top)*(v-low)/(high-low);
 function line(a,b,c,d,color){ctx.beginPath();ctx.moveTo(a,b);ctx.lineTo(c,d);ctx.strokeStyle=color;ctx.stroke()}
 ctx.fillStyle="#536a76";ctx.textAlign="right";ctx.textBaseline="middle";
 for(let j=low;j<=high;j+=step){
  line(x0,y(j),x1,y(j),j===0?"#a0b9c6":"#e2ebef");ctx.fillText(String(j),x0-9,y(j))
 }
 const ticks=w<535?2:5;
 for(let i=0;i<=ticks;i++){
  const t=range*i/ticks;ctx.textAlign=i===ticks?"right":(i===0?"left":"center");
  ctx.fillText(duration(t,range<10000),x(t),h-11)
 }
 if(!points.length){ctx.textAlign="center";ctx.fillText("无匹配记录",w/2,h/3);return}
 ctx.fillStyle=points.length>1000?"#075ec67a":"#075ec6ac";
 for(const p of points){ctx.beginPath();ctx.arc(x(p[0]),y(p[1]),points.length>1000?1.6:2.65,0,Math.PI*2);ctx.fill()}
 const item=points[selected],cx=x(item[0]),cy=y(item[1]);
 ctx.setLineDash([4,4]);line(cx,top,cx,b,"#b84e0d");ctx.setLineDash([]);
 ctx.fillStyle="#b84e0d";ctx.beginPath();ctx.arc(cx,cy,5,0,Math.PI*2);ctx.fill();ctx.strokeStyle="#fff";ctx.lineWidth=1.5;ctx.stroke();
}
function nearest(event){
 if(!points.length||x1<=x0)return;
 const at=(event.clientX-canvas.getBoundingClientRect().left-x0)*track.duration/(x1-x0);
 let a=0,b=points.length-1;
 while(a<b){const k=Math.floor((a+b)/2);if(points[k][0]<at)a=k+1;else b=k}
 if(a>0&&Math.abs(points[a-1][0]-at)<Math.abs(points[a][0]-at))a--;
 pick(a)
}
canvas.addEventListener("pointerdown",nearest);
canvas.addEventListener("pointermove",e=>{if(e.buttons===1)nearest(e)});
canvas.addEventListener("keydown",e=>{
 if(!points.length)return;
 const keys={ArrowLeft:selected-1,ArrowRight:selected+1,Home:0,End:points.length-1};
 if(Object.hasOwn(keys,e.key)){e.preventDefault();pick(keys[e.key])}
});
new ResizeObserver(draw).observe(canvas);
window.addEventListener("beforeprint",draw);render()
</script>
</body>
</html>
"""#
