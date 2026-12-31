let groupHTML = #"""
<!doctype html>
<html lang="zh-Hans">
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<title>多设备活动 · Matter Desk</title>
<style>
:root{color-scheme:light;--ink:#133541;--dim:#516974;--edge:#d8e4e7;--teal:#087765;--blue:#145eba;--bg:#f3f7f8;--paper:white;--idle:#e5eded;--outside:#849ba44d;--hint:#e4f2f0;--warn:#954816}
*{box-sizing:border-box}
body{background:var(--bg);color:var(--ink);margin:0;font:15px/1.5 -apple-system,BlinkMacSystemFont,"PingFang SC","Microsoft YaHei",sans-serif;font-variant-numeric:tabular-nums}
main{max-width:1150px;margin:auto;padding:19px 30px 32px}
header,.row,.actions,.brand,.legend,.key{display:flex;align-items:center;gap:10px;flex-wrap:wrap}
header,.row{justify-content:space-between}
header{padding-bottom:17px;border-bottom:1px solid var(--edge)}
.brand{font-size:18px;font-weight:650;letter-spacing:-.03em}
.brand svg{border-radius:10px;background:#104e5c}
h1,h2,p{margin:0} h1{font-size:30px;letter-spacing:-.035em} h2{font-size:18px}
p,small,footer,.legend,#dates{color:var(--dim);font-size:13px}
.heading{margin:20px 0 17px}
#badge{background:var(--hint);color:var(--teal);padding:5px 11px;border-radius:8px;font-size:13px;font-weight:600}
button,select{font:inherit;color:inherit;cursor:pointer;border:1px solid #899ea988;border-radius:8px;padding:6px 12px;background:var(--paper)}
button:hover,select:hover{border-color:var(--blue)}
button:focus-visible,input:focus-visible,select:focus-visible{outline:3px solid var(--blue);outline-offset:3px}
input{accent-color:var(--blue)}
.card,.stats{border:1px solid var(--edge);border-radius:16px;background:var(--paper);margin-bottom:15px}
.stats{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));overflow:hidden}
.stats div{padding:14px 21px}
.stats div+div{border-left:1px solid var(--edge)}
.stats strong{display:block;font-size:28px;line-height:1.4}
.stats div:first-child strong{color:var(--teal)}
.card{padding:17px 20px}
#grid{margin:18px 0 8px;display:grid;gap:6px}
.track,#dates{display:grid;grid-template-columns:81px minmax(0,1fr) 77px;align-items:center;gap:9px}
.track b{font-weight:550;white-space:nowrap}
.track>span{text-align:right;color:var(--dim)}
.strip{display:grid;gap:2px;cursor:crosshair;height:33px;border-radius:5px;touch-action:pan-y}
.strip i{min-width:0;background:var(--idle);border-radius:2px}
.strip .out,.key .out{background:repeating-linear-gradient(-45deg,transparent 0 3px,var(--outside) 3px 5px)}
.strip .current{outline:2px solid var(--blue);outline-offset:0;position:relative;z-index:1}
#dates div{display:flex;justify-content:space-between;grid-column:2}
.legend{justify-content:space-between;margin-top:12px;gap:8px}
.key{gap:6px}.key i{height:12px;width:17px;border-radius:3px}
#cursor{width:100%;margin:14px 0 5px}
#selected{font-weight:600;color:var(--blue);font-size:15px}
#notice{color:var(--warn);margin:9px 0 0}
.scroller{overflow-x:auto}
table{width:100%;border-collapse:collapse;text-align:right;font-size:14px;margin:9px 0 1px;white-space:nowrap}
th,td{border-bottom:1px solid var(--edge);padding:9px 9px}
th{font-size:13px;color:var(--dim);font-weight:500}th:first-child,td:first-child{text-align:left;padding-left:0}
td:last-child,th:last-child{padding-right:0}
tbody tr:last-child td{border-bottom:none}
em{font-style:normal;color:var(--warn)}
footer{margin:12px 2px}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--ink:#e4eff2;--dim:#a3b9c3;--edge:#334855;--paper:#182d37;--bg:#10232c;--teal:#77ddbf;--blue:#8bbfff;--idle:#304854;--outside:#95afbc40;--hint:#19463d;--warn:#ffbd86}}
@media(max-width:720px){main{padding:12px}h1{font-size:24px}.card{padding:15px}.stats{grid-template-columns:1fr 1fr}.stats div{padding:12px}.stats div:nth-child(3){border-left:none}.stats strong{font-size:23px}.track,#dates{grid-template-columns:56px minmax(0,1fr) 55px;gap:4px;font-size:12px}.strip{gap:1px;height:30px}.actions{gap:6px}select,button{padding:6px;font-size:13px}.key{gap:3px}}
@media print{body{background:white;print-color-adjust:exact;-webkit-print-color-adjust:exact}.actions,#cursor,header button{display:none}.card{break-inside:avoid}main{padding:0}table{font-size:11px}th,td{padding:6px 3px}}
</style>
<main>
<header><div class="brand"><svg width="33" height="33" viewBox="0 0 32 32" aria-hidden="true"><path d="M5 16h5l3-9 5 18 3-10 2 1h4" fill="none" stroke="white" stroke-width="2.3" stroke-linejoin="round" stroke-linecap="round"/></svg>Matter Desk</div><button id="print">打印本页</button></header>
<div class="row heading"><div><h1>多设备活动</h1><p id="period">请启用 JavaScript 查看本地报告。</p></div><span id="badge"></span></div>
<div class="stats">
<div><small>已绘制记录</small><strong id="records"></strong></div>
<div><small>值变化</small><strong id="changes"></strong></div>
<div><small>开关变化</small><strong id="switches"></strong></div>
<div><small>离线通知</small><strong id="offline"></strong></div>
</div>
<section class="card">
<div class="row"><h2>活动时间轴</h2><div class="actions">
<select id="metric" aria-label="活动分类"></select>
<select id="size" aria-label="分段数"></select>
<select id="scale" aria-label="颜色比例"><option value="row">按各台峰值</option><option value="all">统一比例</option></select>
<button id="peak">定位峰值</button></div></div>
<div id="grid"></div>
<div id="dates"><div><span>起点</span><span id="mid"></span><span id="last"></span></div></div>
<div class="legend"><span id="key" class="key"></span><span class="key"><i class="out"></i>无记录覆盖</span><span>右侧为各台所选分类合计</span></div>
<input id="cursor" type="range" min="0" step="1" value="0" aria-label="选择所有设备的共同查看时段">
<div class="row"><output id="selected" aria-live="polite"></output><span id="quantity"></span></div>
<p id="notice" hidden></p>
</section>
<section class="card">
<div class="row"><h2>所选时段</h2><small>点击色块或用滑杆和方向键切换</small></div>
<div class="scroller"><table>
<thead><tr><th>设备</th><th>原始序号</th><th>记录</th><th>变化</th><th>开关</th><th>离线 / 恢复</th><th>事件</th><th>失效</th></tr></thead>
<tbody id="details"></tbody></table></div>
</section>
<section class="card">
<h2>各台归档范围</h2>
<div class="scroller"><table>
<thead><tr><th>设备</th><th>相对起止</th><th>分卷</th><th>早期缺失</th><th>重启计数增加</th><th>运行时长回退</th><th>状态</th></tr></thead>
<tbody id="ranges"></tbody></table></div>
</section>
<footer>时间从最早一条可绘制记录算起。色块统计本机实际收到的记录。空白时段可能没有变化，无法据此判断设备离线。重启计数增加和运行时长回退可能指向同一次重启，请分开解读。报告不含设备名、节点号和读数。</footer>
</main>
<script>
"use strict";
const data=/*GROUP_DATA*/;
const $=id=>document.getElementById(id),fmt=n=>n.toLocaleString("zh-CN"),width=data.width;
const choices={records:"全部记录",changes:"值变化",switches:"开关变化",offline:"离线通知",recoveries:"恢复在线",events:"设备事件",invalid:"读数失效",rises:"重启计数增加",drops:"运行时长回退"};
const colors=["var(--idle)","#b5dfd7","#6fc5b1","#36a58f","#158574","#07594f"];
const active=data.lines.filter(r=>r.bins.length),sum=(bins,k)=>bins.reduce((a,b)=>a+b[k],0);
function time(ms){
 const num=(n,k=2)=>String(n).padStart(k,"0");
 const stamp=[Math.floor(ms/3600000),Math.floor(ms/60000)%60,Math.floor(ms/1000)%60].map(n=>num(n)).join(":");
 return data.duration<96000?stamp+"."+num(ms%1000,3):stamp;
}
function addRow(id,cells){
 const row=$(id).insertRow();
 for(const text of cells)row.insertCell().textContent=text;
}
function element(tag,text){const item=document.createElement(tag);item.textContent=text;return item}
const nameOf=r=>"设备 "+r.sample;
$("print").onclick=()=>window.print();
$("badge").textContent=active.length+" / "+data.lines.length+" 台已绘制";
$("period").textContent="跨度 "+time(data.duration)+" · 从各自首条记录到采集截止";
$("mid").textContent=time(Math.floor(data.duration/2));
$("last").textContent=time(data.duration);
for(const k of ["records","changes","switches","offline"])$(k).textContent=fmt(active.reduce((t,r)=>t+sum(r.bins,k),0));
for(const [key,label] of Object.entries(choices))$("metric").add(new Option(label,key));
const compact=matchMedia("(max-width:720px)").matches;
for(const n of [...new Set([12,24,48,96].map(n=>Math.min(n,width)))])$("size").add(new Option(n+" 段",n));
$("size").value=String(Math.min(compact?12:48,width));
$("key").append("低");
for(const color of colors){const block=element("i","");block.style.background=color;$("key").append(block)}
$("key").append("高");
for(const r of data.lines){
 const has=r.bins.length;
 addRow("ranges",[nameOf(r),has?time(r.start)+" – "+time(r.end):"—",r.parts||"—",r.missing,has?fmt(sum(r.bins,"rises")):"—",has?fmt(sum(r.bins,"drops")):"—",r.status]);
}
const issues=data.lines.filter(r=>!r.bins.length||!["已手动停止","已到设定时长"].includes(r.status));
if(issues.length){$("notice").hidden=false;$("notice").textContent=issues.map(r=>nameOf(r)+" "+r.status).join(" · ")+"。未封存的设备仅计入已写完的批次。无法读取或时钟倒退的设备不参与统计。"}
let count=width,metric="records",matrix=[],totals=[],column=0;
const rawCol=i=>Math.floor(i*width/count);
function edge(i){
 const n=rawCol(i),length=data.duration+1;
 return Math.floor(length/width)*n+Math.ceil((length%width)*n/width);
}
function group(r,i){
 const start=edge(i),end=edge(i+1)-1;
 if(start>r.end||end<r.start)return null;
 const bins=r.bins.slice(rawCol(i),rawCol(i+1)),values={};
 for(const k of Object.keys(choices))values[k]=sum(bins,k);
 const used=bins.filter(b=>b.records);
 values.range=used.length?"#"+used[0].first+" – #"+used[used.length-1].last:"—";
 return values;
}
function select(index){
 column=Math.max(0,Math.min(index,count-1));
 $("cursor").value=String(column);
 $("selected").textContent="第 "+(column+1)+" 段 · "+time(edge(column))+" – "+time(edge(column+1)-1);
 $("quantity").textContent=choices[metric]+" "+fmt(totals[column]);
 $("details").replaceChildren();
 matrix.forEach(({line,values,strip})=>{
  const cell=values[column];
  for(let i=0;i<count;i++)strip.children[i].classList.toggle("current",i===column);
  addRow("details",cell?[nameOf(line),cell.range,fmt(cell.records),fmt(cell.changes),fmt(cell.switches),cell.offline+" / "+cell.recoveries,fmt(cell.events),fmt(cell.invalid)]:[nameOf(line),"不在范围","—","—","—","—","—","—"]);
 });
}
function peak(){select(totals.indexOf(Math.max(...totals)))}
function draw(reset=false){
 column=Math.floor(column*Number($("size").value)/count);
 count=Number($("size").value);metric=$("metric").value;
 $("cursor").max=String(count-1);
 $("grid").replaceChildren();
 totals=Array(count).fill(0);
 matrix=active.map(line=>{
  const values=totals.map((_,i)=>group(line,i));
  values.forEach((v,i)=>{if(v)totals[i]+=v[metric]});
  return {line,values,top:Math.max(...values.map(v=>v?v[metric]:0)),strip:element("div","")};
 });
 const maximum=Math.max(...matrix.map(r=>r.top));
 for(const {line,values,top,strip} of matrix){
  const track=element("div","");track.className="track";strip.className="strip";
  strip.style.gridTemplateColumns="repeat("+count+",minmax(0,1fr))";
  const cap=$("scale").value==="all"?maximum:top;
  values.forEach((cell,i)=>{
   const tile=element("i","");
   if(!cell)tile.className="out";
   else tile.style.background=colors[cell[metric]?Math.max(1,Math.ceil(5*cell[metric]/cap)):0];
   tile.title=nameOf(line)+" · "+time(edge(i))+" · "+(cell?choices[metric]+" "+fmt(cell[metric]):"不在范围");
   strip.append(tile);
  });
  strip.onclick=event=>{const box=strip.getBoundingClientRect();select(Math.floor((event.clientX-box.left)*count/box.width))};
  track.append(element("b",nameOf(line)),strip,element("span",fmt(sum(line.bins,metric))));
  $("grid").append(track);
 }
 if(reset)peak();else select(column);
}
$("cursor").oninput=()=>select(Number($("cursor").value));
$("peak").onclick=peak;
$("metric").onchange=()=>draw(true);
$("size").onchange=()=>draw();
$("scale").onchange=()=>draw();
document.addEventListener("keydown",e=>{
 if(["SELECT","INPUT"].includes(e.target.tagName)||e.altKey||e.metaKey||e.ctrlKey)return;
 if(["ArrowLeft","ArrowRight"].includes(e.key)){e.preventDefault();select(column+(e.key==="ArrowLeft"?-1:1))}
});
draw(true);
</script>
</html>
"""#
