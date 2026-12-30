// Static resources are embedded so command line and desktop exports are identical.
let activityHTML = #"""
<!doctype html>
<html lang="zh-Hans">
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>订阅活动 · Matter Desk</title>
<style>
:root{color-scheme:light;--ink:#16343d;--slate:#4c6570;--fine:#dce6e8;--teal:#087969;--blue:#175cb8;--surface:#fff;--orange:#934715}
*{box-sizing:border-box}
body{margin:0;background:#f2f6f7;color:var(--ink);font:15px/1.55 -apple-system,BlinkMacSystemFont,"PingFang SC","Microsoft YaHei",sans-serif;font-variant-numeric:tabular-nums}
main{max-width:1120px;margin:auto;padding:18px 32px 26px}
header,.row,.brand,.links,.step,.scale{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
header,.row,.scale{justify-content:space-between}
header{padding-bottom:17px;border-bottom:1px solid var(--fine)}
.brand{font-size:18px;font-weight:650;letter-spacing:-.03em}
.brand svg{border-radius:10px;background:#104e5c}
h1,h2,strong,p{margin:0}
h1{font-size:31px;letter-spacing:-.03em}
h2{font-size:18px}
strong{display:block;font-size:29px;line-height:1.35;margin:4px 0}
p,small,.scale,footer{font-size:13px;color:var(--slate)}
#status{font-size:13px;font-weight:550;padding:4px 10px;border-radius:9px;background:#e3f3ee;color:#085f50}
.heading{margin:22px 0 18px}
button,select,input{font:inherit;color:var(--ink);accent-color:var(--blue);min-width:0}
button,select{border:1px solid #c6d4da;border-radius:8px;cursor:pointer;padding:6px 12px;background:white}
button:hover,select:hover{background:#f2f7fc}
button:disabled{cursor:default;opacity:.48}
button:focus-visible,input:focus-visible,select:focus-visible,#graph:focus-visible{outline:3px solid #589be4;outline-offset:3px}
.card,.stats{border-radius:15px;border:1px solid var(--fine);background:var(--surface);min-width:0}
.card{padding:18px 21px}
.stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));margin:0 0 15px;overflow:hidden}
.stats>div{padding:15px 20px;border-left:1px solid var(--fine)}
.stats>div:first-child{border-left:none}
.stats strong{color:var(--ink)}
.stats>div:first-child strong{color:var(--teal)}
.stats small{display:block}
.warning{color:var(--orange);background:#fff2e4;border-radius:8px;margin-top:10px;padding:8px 12px}
#graph{height:185px;position:relative;margin-top:15px;display:flex;gap:2px;align-items:end;background:repeating-linear-gradient(to top,#e3ecee 0 1px,transparent 1px 25%);cursor:crosshair;touch-action:pan-y}
#graph>span{display:flex;flex:1;align-items:end;height:100%;border-radius:4px 4px 0 0;min-width:0}
#graph i{display:block;width:100%;background:var(--teal);border-radius:3px 3px 0 0}
#graph .selected{background:#dceaff}
#graph .selected i{background:var(--blue)}
.scale{font-size:12px;margin:6px 0 10px}
#slice{font-size:14px;color:var(--blue);font-weight:600}
#readout{margin-top:5px}
#cursor{width:100%;margin:13px 0 0}
.lower{display:grid;grid-template-columns:1.35fr 1fr;gap:15px;align-items:start;margin-top:15px}
table{border-collapse:collapse;width:100%;font-size:13px;text-align:left;margin:9px 0}
td,th{padding:6px 3px;border-bottom:1px solid var(--fine);overflow-wrap:anywhere}
th{color:var(--slate);font-weight:500}
tr.highlight{background:#ecf4ff}
td button{color:var(--blue);font-weight:550;padding:1px 4px;border:0;background:transparent;text-decoration:underline;text-underline-offset:3px}
.step{font-size:13px;margin:12px 0 8px}
#breakdown{display:grid;gap:13px;margin:17px 0}
.bar{display:grid;grid-template-columns:80px 1fr 70px;align-items:center;gap:10px;font-size:14px}
.bar b{text-align:right}
.bar i{height:8px;border-radius:7px;background:#e7eef0;overflow:hidden}
.bar em{display:block;background:#357d87;height:100%;border-radius:7px}
hr{border:none;border-top:1px solid var(--fine);margin:17px 0}
footer{margin:17px 0 5px}
@media(max-width:800px){main{padding:17px 15px}.lower{grid-template-columns:1fr}.stats{grid-template-columns:1fr 1fr}.stats>div:nth-child(3){border-left:0}.stats>div:nth-child(n+3){border-top:1px solid var(--fine)}.stats>div{padding:12px 15px}.card{padding:15px}.links{gap:7px}h1{font-size:27px}}
@media(max-width:480px){body{font-size:14px}#graph{gap:1px;height:145px}.stats strong{font-size:24px}button,select{padding:6px 8px}.scale span:nth-child(2n){display:none}td button{padding:0;font-size:11px}.heading{gap:5px}.step{gap:8px}}
@media print{body{background:white}main{padding:0}button:not(td button),select,input{display:none}.card,.stats{break-inside:avoid}*{print-color-adjust:exact}}
</style>
<main>
<header><div class="brand"><svg width="33" height="33" viewBox="0 0 32 32" aria-hidden="true"><path d="M5 16h5l3-9 5 18 3-10 2 1h4" fill="none" stroke="white" stroke-width="2.3" stroke-linejoin="round" stroke-linecap="round"/></svg>Matter Desk</div><button id="print">打印本页</button></header>
<div class="row heading"><div><h1>订阅活动</h1><p id="period">请启用 JavaScript 打开本地报告。</p></div><span id="status"></span></div>
<div class="stats">
<div><small>记录总数</small><strong id="total"></strong><small id="range"></small></div>
<div><small>值变化</small><strong id="changes"></strong><small id="power"></small></div>
<div><small>重启计数增加</small><strong id="rises"></strong><small id="drops"></small></div>
<div><small>离线通知</small><strong id="offline"></strong><small id="recovery"></small></div>
</div>
<section class="card">
<div class="row"><h2>活动分布</h2><div class="links">
<select id="metric" aria-label="记录分类"><option value="total">全部记录</option><option value="changes">值变化</option><option value="power">开关变化</option><option value="rises">重启计数增加</option><option value="drops">运行时长回退</option><option value="offline">离线通知</option><option value="device">设备事件</option></select>
<select id="size" aria-label="分段数"></select><button id="peak">定位峰值</button></div></div>
<div id="graph" role="slider" tabindex="0" aria-label="活动分布，左右方向键选择区间" aria-valuemin="1"></div>
<div class="scale" id="scale"></div>
<div class="row"><output aria-live="polite" id="slice"></output><small id="frequency"></small></div>
<p id="readout"></p>
<input type="range" min="0" step="1" id="cursor" aria-label="精确选择区间">
<p id="notice" class="warning" hidden></p>
</section>
<div class="lower">
<section class="card">
<div class="row"><h2>连接与事件</h2><select id="filter" aria-label="事件分类"><option value="all">全部分类</option><option value="state">连接状态</option><option value="restart">重启与运行时长</option><option value="power">开关变化</option><option value="other">事件与读数失效</option></select></div>
<table><thead><tr><th id="when">相对时间</th><th>序号</th><th>类别</th><th>端点</th></tr></thead><tbody id="signals"></tbody></table>
<div class="step"><button id="prev">上一页</button><span id="page"></span><button id="next">下一页</button></div>
<p id="eventNote"></p></section>
<section class="card"><h2>记录构成</h2><div id="breakdown"></div><p>一次上报可能涉及多个属性。开关变化、计数变化都计入值变化。</p>
<hr><h2>如何解读</h2><p style="margin-top:10px">重启计数增加和运行时长回退分别统计，可能出现在同一次重启前后。未收到离线通知也可能发生重启。上报时间无法确定实际动作时刻或控制来源。</p><p id="fall" style="margin-top:8px"></p></section>
</div>
<footer>本地离线报告 · 仅包含统计与相对位置，已省略名称、实际日期、开关方向和原始读数。活动规律仍可能涉及隐私。</footer>
</main>
<script>
"use strict";
const activity=/*ACTIVITY_DATA*/;
const $=id=>document.getElementById(id),text=(id,v)=>$(id).textContent=v;
const nf=n=>n.toLocaleString("zh-CN"),bins=activity.bins,hasTime=activity.duration!=null,extent=hasTime?activity.duration+1:activity.records;
const pad=(v,n=2)=>String(v).padStart(n,"0");
function format(x,precise=false){
 if(!hasTime)return "第 "+nf(x+1)+" 条";
 return "+"+pad(Math.floor(x/3600000))+":"+pad(Math.floor(x/60000)%60)+":"+pad(Math.floor(x/1000)%60)+(precise?"."+pad(x%1000,3):"")
}
const sum=(k,list=bins)=>list.reduce((a,b)=>a+b[k],0);
text("status",activity.status);
text("period",hasTime?"以第一条可读记录为起点 · 时长 "+format(activity.duration,true).slice(1):"按归档中的原始顺序展示");
text("total",nf(activity.records));text("range","#"+bins[0].first+" – #"+[...bins].reverse().find(b=>b.last).last);
text("changes",nf(sum("changes")));text("power","开关变化 "+nf(sum("power"))+" 次");
text("rises",nf(sum("rises")));text("drops","运行时长回退 "+nf(sum("drops"))+" 次");
text("offline",nf(sum("offline")));text("recovery","恢复 "+nf(sum("recovery"))+" 次");
text("fall",sum("falls")?"重启计数下降 "+nf(sum("falls"))+" 次，单独记录。":"");
text("when",hasTime?"相对时间":"相对位置");
text("eventNote",activity.signalCount>activity.markers.length?"这里只列出最近 "+nf(activity.markers.length)+" 条相关记录，统计覆盖全部记录。":"点击相对位置可在图表中查看同期分布。");
const notes=[];
if(activity.missing)notes.push("较早的 "+nf(activity.missing)+" 条记录已被覆盖");
if(activity.clockWarning)notes.push("记录时间发生过倒退，横轴改用记录顺序");
if(notes.length){$("notice").hidden=false;text("notice",notes.join("。"))}
for(const [key,label] of [["initial","初始值"],["changes","值变化"],["invalid","读数失效"],["connections","连接状态"],["device","设备事件"]]){
 const outer=document.createElement("div"),bar=document.createElement("i"),fill=document.createElement("em"),value=document.createElement("b");
 outer.className="bar";outer.textContent=label;value.textContent=nf(sum(key));fill.style.width=sum(key)*100/activity.records+"%";bar.append(fill);outer.append(bar,value);$("breakdown").append(outer)
}
let groups=[],active=0,peak=0,page=0;
const groupSize=()=>Number($("size").value);
for(const size of [4,2,1]){
 const n=Math.ceil(bins.length/size);
 if(size!=1&&bins.length<24)continue;
 $("size").add(new Option(n+" 段",String(size)))
}
const groupIndex=offset=>Math.floor(Math.floor(offset*bins.length/extent)/groupSize());
function highlight(){
 for(const row of $("signals").children)row.classList.toggle("highlight",Number(row.dataset.group)===active)
}
function focusGroup(i){
 active=Math.max(0,Math.min(groups.length-1,i));
 const g=groups[active],graph=$("graph");
 Array.from(graph.children).forEach((bar,j)=>bar.classList.toggle("selected",j===active));
 const name=$("metric").selectedOptions[0].textContent,detail=format(g.from,true)+" – "+format(g.to,true)+" · "+name+" "+nf(g.value)+" 条";
 $("cursor").value=active;graph.setAttribute("aria-valuenow",active+1);graph.setAttribute("aria-valuetext",detail);
 text("slice",detail);text("frequency","区间 "+(active+1)+" / "+groups.length+" · 峰值 "+nf(groups[peak].value));
 text("readout",g.total?"#"+g.first+" – #"+g.last+"　共 "+nf(g.total)+" 条 · 值变化 "+nf(g.changes)+" 次 · 设备事件 "+nf(g.device)+" 条":"本区间没有记录");
 highlight()
}
function draw(at){
 const b=$("graph"),size=groupSize(),key=$("metric").value;
 groups=[];peak=0;
 for(let i=0;i<bins.length;i+=size){
  const items=bins.slice(i,i+size),lo=Math.ceil(i*extent/bins.length),hi=Math.ceil((i+items.length)*extent/bins.length)-1;
  groups.push({from:lo,to:hi,total:sum("total",items),value:sum(key,items),changes:sum("changes",items),device:sum("device",items),first:items.find(x=>x.first)?.first,last:[...items].reverse().find(x=>x.last)?.last});
  if(groups.at(-1).value>groups[peak].value)peak=groups.length-1
 }
 const high=groups[peak].value;
 b.replaceChildren();b.setAttribute("aria-valuemax",groups.length);
 $("cursor").max=groups.length-1;$("peak").disabled=high===0;
 for(const g of groups){
  const slot=document.createElement("span"),bar=document.createElement("i");
  bar.style.height=g.value?Math.max(1.5,g.value/high*100)+"%":"0";slot.append(bar);slot.setAttribute("aria-hidden","true");b.append(slot)
 }
 $("scale").replaceChildren();
 for(let i=0;i<=4;i++){
  const label=document.createElement("span");label.textContent=format(Math.round(i*(extent-1)/4),hasTime&&extent<4000);$("scale").append(label)
 }
 showPage();focusGroup(at==null?peak:groupIndex(at))
}
function showPage(){
 const all=activity.markers.filter(m=>$("filter").value==="all"||m.category===$("filter").value);
 const body=$("signals"),per=8;
 body.replaceChildren();
 const pages=Math.ceil(all.length/per);
 if(!all.length){const cell=body.insertRow().insertCell();cell.colSpan=4;cell.textContent="没有符合条件的记录"}
 for(const m of all.slice(page*per,page*per+per)){
  const r=body.insertRow(),button=document.createElement("button");
  r.dataset.group=groupIndex(m.offset);button.textContent=format(m.offset,true);
  button.onclick=()=>focusGroup(groupIndex(m.offset));
  r.insertCell().append(button);r.insertCell().textContent="#"+m.sequence;r.insertCell().textContent=m.label;
  r.insertCell().textContent=m.endpoint==null?"—":"EP "+m.endpoint
 }
 $("prev").disabled=page===0;$("next").disabled=page+1>=pages;
 text("page",all.length?(page+1)+" / "+pages+" · "+nf(all.length)+" 条":"共 0 条");highlight()
}
$("metric").onchange=()=>draw();$("size").onchange=()=>draw(groups[active].from);
$("cursor").oninput=()=>focusGroup(Number($("cursor").value));
$("peak").onclick=()=>focusGroup(peak);$("print").onclick=()=>window.print();
$("filter").onchange=()=>{page=0;showPage()};$("prev").onclick=()=>{page--;showPage()};$("next").onclick=()=>{page++;showPage()};
$("graph").onpointerdown=e=>{const r=$("graph").getBoundingClientRect();focusGroup(Math.floor((e.clientX-r.left)/r.width*groups.length))};
$("graph").onkeydown=e=>{
 const keys={ArrowLeft:active-1,ArrowDown:active-1,ArrowRight:active+1,ArrowUp:active+1,Home:0,End:groups.length-1};
 if(Object.hasOwn(keys,e.key)){e.preventDefault();focusGroup(keys[e.key])}
};
draw();
</script>
</html>
"""#
