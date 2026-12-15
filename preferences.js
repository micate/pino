const dialog=$('dialog')
const defaults={sources:[true,true,true],hover:true,private:false,motion:true,ready:false}
const key='pino.prototype.v1'
let prefs={...defaults,sources:[...defaults.sources]}, draft
try{
  const saved=localStorage.getItem(key) ?? localStorage.getItem('pip.prototype.v1')
  if(saved){
    const values=JSON.parse(saved)
    for(const name of Object.keys(defaults)) if(name in values)prefs[name]=values[name]
    if(!localStorage.getItem(key))localStorage.setItem(key,saved)
  }
}catch{}
function save(){
  try{localStorage.setItem(key,JSON.stringify(prefs))}catch{}
  document.body.classList.toggle('still',!prefs.motion)
  draw()
}
function show(content){
  chat.hidden=true
  expand(false)
  dialog.innerHTML=content
  if(!dialog.open) dialog.showModal()
  $('#heading').focus({preventScroll:true})
}
function toggle(name,label,help,value,badge=''){
  return `<label>${badge}<span>${label}<small>${help}</small></span><input type="checkbox" role="switch" aria-label="${label}" name="${name}" ${value?'checked':''}></label>`
}
function sources(values){
  return agents.map(([name],i)=>toggle(i,name,'示例会话 · '+sample.filter(t=>t[0]===i).length+' 个',values[i],icon({agent:i}))).join('')
}
const closeButton='<button data-do="close" class="x" aria-label="关闭">×</button>'
function demo(agent,done){
  const pino=`<span class="${done?'done':'run'}">${icon({agent})}</span>`
  return `<div class="sky"><div class="mini"><div>${done?'Pino':pino}</div><i></i><div>${done?pino:''}</div></div>
    <div class="caption">${agents[agent][0]}　·　${done?'已完成，等待查看':'正在运行'}</div></div>`
}
function welcome(step=0,done=false){
  if(!step) draft=[...prefs.sources]
  const agent=draft.indexOf(true)
  const heading=['欢迎使用 Pino','选择要显示的 Agent','试试任务完成时的变化'][step]
  const note=['把 Agent 的进度放在刘海两侧。悬停查看任务，点击回到对应会话。','这里使用模拟数据，不读取本机文件。之后可以在设置中更改。',done?'任务已移到右侧。打开对应会话后，未读图标就会消失。':'运行中和待确认的任务都在左侧。试着完成这个示例任务。'][step]
  const action=step===2?(done?'start':'complete'):'next'
  const label=step===2?(done?'开始使用 Pino':'模拟完成任务'):step?'继续':'开始设置'
  show(`<div class="guide" data-step="${step}">
    ${step===0?'<div class="sky"><div class="logo"><i></i><i></i><i></i></div></div>':''}
    ${step===2?demo(agent,done):''}
    <div class="copy"><h2 id="heading" tabindex="-1">${heading}</h2><p>${note}</p>
    ${step===1?'<div class="box">'+sources(draft)+'</div><small id="hint" role="status"></small>':''}</div>
    <div class="actions"><button data-do="${step?'back':'skip'}">${step?'上一步':'跳过引导'}</button>
    <div class="dots" aria-label="第 ${step+1} 步，共 3 步">${[0,1,2].map(i=>'<i class="'+(step===i?'lit':'')+'"></i>').join('')}</div>
    <button class="primary" data-do="${action}">${label}</button></div></div>`)
  if(step===1) validate()
}
function validate(){
  const empty=!draft.some(Boolean)
  $('.primary').disabled=empty
  $('#hint').textContent=empty?'请选择至少一个 Agent 来体验示例任务。':''
}
function about(){
  show(`<div class="copy"><div class="bar">${closeButton}<h2 id="heading" tabindex="-1">关于 Pino</h2></div>
    <div class="about"><img src="Resources/Pino.png" width="88" height="88" alt=""><h3>Pino</h3><p>交互原型 · 0.1</p></div></div>`)
}
function settings(tab=0){
  const pages=['通用','Agent']
  const sections=[
    toggle('hover','悬停展开','关闭后点击刘海中央展开。',prefs.hover)+
    toggle('motion','动态效果','图标旋转和刘海伸缩动画。',prefs.motion)+
    toggle('private','隐藏任务内容','在刘海中隐藏标题与项目名。',prefs.private),
    sources(prefs.sources)
  ]
  const notes=['右键点击刘海或按 ⌘ , 打开设置。','仅筛选示例会话，关闭后保留任务状态。']
  const pane=`<div class="box">${sections[tab]}</div><p>${notes[tab]}</p>`
  show(`<div class="prefs"><div class="bar">${closeButton}<h2 id="heading" tabindex="-1">设置</h2></div>
    <div class="tabs">${pages.map((x,i)=>`<button data-tab="${i}" aria-pressed="${i===tab}">${x}</button>`).join('')}</div>
    <div class="pane">${pane}</div>
    </div>`)
}
function start(skip){
  if(!skip)prefs.sources=[...draft]
  prefs.ready=true
  save()
  dialog.close()
  expand(true)
}
dialog.oncancel=e=>{
  if(!prefs.ready){e.preventDefault();start(true)}
}
dialog.onchange=e=>{
  const {name,checked}=e.target
  if($('.guide')){
    draft[Number(name)]=checked
    validate()
    return
  }
  if(name in prefs)prefs[name]=checked
  else prefs.sources[Number(name)]=checked
  save()
}
dialog.onclick=e=>{
  e.stopPropagation()
  const btn=e.target.closest('button')
  if(!btn)return
  const step=Number($('.guide')?.dataset.step)
  if(btn.dataset.tab!==undefined)return settings(Number(btn.dataset.tab))
  switch(btn.dataset.do){
    case 'next':welcome(step+1);break
    case 'back':welcome(step-1);break
    case 'complete':welcome(2,true);break
    case 'start':start(false);break
    case 'skip':start(true);break
    case 'close':dialog.close();break
  }
}
island.oncontextmenu=e=>{e.preventDefault();settings()}
reset()
document.body.classList.toggle('still',!prefs.motion)
if(!prefs.ready)welcome()
else expand(false)
