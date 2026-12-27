param([string]$Folder = "$PSScriptRoot/../qa_shots/atelier/fleet17/mobile")
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $Folder).Path
$ledger = Get-Content -LiteralPath (Join-Path $root 'results.json') -Encoding utf8 -Raw | ConvertFrom-Json
$rows = @($ledger.PSObject.Properties | Sort-Object Name | ForEach-Object { $_.Value })
if (!$rows.Count) { throw 'Empty QA ledger' }
$manifest = ConvertTo-Json -InputObject $rows -Depth 4 -Compress
$template = @'
<!doctype html>
<html lang="uk">
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Drone Workshop · Огляд парку</title>
<style>
*{box-sizing:border-box}body{margin:0;color:#ebeff8;background:#0b0e14;font:15px/1.5 system-ui}
header{background:#111620;position:sticky;top:0;border-bottom:1px solid #282f41;padding:14px 3%;display:flex;align-items:center;gap:12px;flex-wrap:wrap}
strong{font-size:18px;margin-right:auto}select,button{border:1px solid #3a445b;background:#1b2232;color:inherit;padding:.6em .9em;border-radius:7px;font:inherit;cursor:pointer}
main{padding:8px 3% 50px}section{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px}
h2{font-size:18px;letter-spacing:.06em;margin:28px 0 12px;text-transform:uppercase}
figure{margin:0;background:#151923;border-radius:8px;overflow:hidden}
img{display:block;width:100%;aspect-ratio:8/5;object-fit:contain}
figure img{cursor:zoom-in}figure:hover{outline:1px solid #97aeff}
figcaption{padding:9px 12px;display:flex;gap:8px;align-items:center}small,p,span{color:#a9b7cf}
a{color:#9ee6d1;margin-left:auto;text-decoration:none}a:hover{text-decoration:underline}
dialog{width:min(94vw,1320px);background:#121721;border:1px solid #3a445b;border-radius:10px;color:inherit;padding:12px}
dialog::backdrop{background:#03050aee}dialog img{max-height:74vh}nav{display:flex;align-items:center;gap:10px;flex-wrap:wrap}nav span{margin-right:auto}
@media(max-width:1050px){section{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:650px){section{grid-template-columns:1fr}header{position:static}select{max-width:100%}}
</style>
<header><strong>Drone Workshop</strong><span id="count"></span><select aria-label="Модель" id="model"><option value="">Усі моделі</option></select>
<select aria-label="Оформлення" id="preset"><option value="new">Чотири нові</option><option value="">Усі оформлення</option></select></header>
<main><p>Godot 4.8 · 1280 × 800 · Ігрові моделі. Відкрийте кадр для порівняння з Factory. PASS означає проходження технічних перевірок.</p><div id="grid"></div></main>
<dialog id="zoom"><img id="full" alt=""><nav><span id="caption"></span><button id="prev">←</button><button id="next">→</button><button id="compare">Factory</button><button id="close">Закрити</button></nav></dialog>
<script>
const rows=__MANIFEST__, fresh=['galaxy','abyss','violet_storm','crystal'];
const el=id=>document.getElementById(id), title=s=>s.replaceAll('_',' ').replace(/\b\w/g,c=>c.toUpperCase());
const models=[...new Set(rows.map(r=>r.model))], designs=[...new Set([...fresh,'factory',...rows.map(r=>r.preset)])];
for(const m of models) el('model').add(new Option(title(m),m));
for(const d of designs) el('preset').add(new Option(title(d),d));
let selected=[], index=0, comparing=false;
function show(i,stock=false){
  index=(i+selected.length)%selected.length;
  let r=selected[index], base=rows.find(x=>x.model===r.model && x.preset==='factory');
  comparing=stock && !!base;
  el('compare').disabled=!base||r.preset==='factory';
  el('compare').textContent=comparing?title(r.preset):'Factory';
  if(comparing) r=base;
  el('full').src=r.screenshot;
  el('caption').textContent=title(r.model)+'  /  '+title(r.preset)+'  ·  '+r.result+'  ·  '+r.version.slice(0,10);
  if(!el('zoom').open) el('zoom').showModal();
}
function refresh(){
  const m=el('model').value, d=el('preset').value;
  el('grid').replaceChildren(); selected=[];
  for(const name of models){
    if(m && m!==name) continue;
    const group=rows.filter(r=>r.model===name && (!d || (d==='new'?fresh.includes(r.preset):r.preset===d)))
      .sort((a,b)=>designs.indexOf(a.preset)-designs.indexOf(b.preset));
    if(!group.length) continue;
    const section=document.createElement('section'), h=document.createElement('h2');
    h.textContent=title(name);el('grid').append(h,section);
    for(const r of group){
      const i=selected.push(r)-1, card=document.createElement('figure');
      const link=document.createElement('a'), img=document.createElement('img'), label=document.createElement('figcaption');
      link.href=r.screenshot;img.src=r.screenshot;img.loading='lazy';img.alt=title(name)+' · '+title(r.preset);
      link.onclick=e=>{e.preventDefault();show(i)};link.append(img);
      const result=document.createElement('a');result.textContent=r.result;result.href=r.screenshot.replace(/\.png$/,'.tsv');
      result.title='Матеріали · '+r.version;if(r.result!=='PASS')result.style.color='#ff957e';
      label.append(title(r.preset),result);card.append(link,label);section.append(card);
    }
  }
  el('count').textContent=selected.length+' з '+rows.length;
}
el('model').onchange=el('preset').onchange=refresh;
el('close').onclick=()=>el('zoom').close();
el('prev').onclick=()=>show(index-1);el('next').onclick=()=>show(index+1);
el('compare').onclick=()=>show(index,!comparing);
el('zoom').onkeydown=e=>{if(e.key==='ArrowLeft')show(index-1);if(e.key==='ArrowRight')show(index+1)};
refresh();
</script>
</html>
'@
$output = Join-Path $root 'index.html'
$template.Replace('__MANIFEST__', $manifest.Replace('<', '\u003c')) | Set-Content -LiteralPath $output -Encoding utf8
Write-Output "$($rows.Count) rows -> $output"
