const $ = selector => document.querySelector(selector)
const island = $('main'), chat = $('aside')
const agents = [
  ['Codex','#a4caff','<path d="M7 19a6 6 0 0 1-1-11 7 7 0 0 1 13 2 5 5 0 0 1-1 9Z M7 11l3 3-3 2m6 0h4" fill="none" stroke="currentColor" stroke-width="2"/>'],
  ['Claude Code','#ff996e',Array.from({length:13},(_,i)=>'<path transform="rotate('+i*27.69+' 12 12)" d="M10 13L11 1h2l1 12Z"/>').join('')],
  ['Cursor','#f4f4f5','<path d="M12 1L22 7 12 13 2 7ZM2 8l9 6v9l-9-6ZM13 14l9-6v9l-9 6Z"/>']
]
const sample = [
  [0,'修复登录模块的单元测试','web-app','wait','需要确认','测试需要更新 3 个快照，是否继续？','已更新快照，登录模块的 24 项测试全部通过。'],
  [1,'实现文件拖拽上传','dashboard','run','2 分 18 秒','正在处理拖拽事件，补充文件类型校验。','已支持批量拖拽，并为不支持的格式添加提示。'],
  [0,'重构用户认证模块','api-server','run','48 秒','正在合并重复的会话校验逻辑。','已统一会话校验逻辑，原有接口保持兼容。'],
  [2,'优化侧边栏动画','desktop','done','刚刚','','已缩短展开动画，并适配减少动态效果设置。'],
  [1,'完成数据库迁移','api-server','done','3 分钟前','','已完成本地迁移，索引和记录数校验通过。'],
  [0,'生成 API 文档','docs','done','8 分钟前','','接口文档已生成，共覆盖 18 个接口。']
]
let tasks, active, timer
const inState = state => tasks.filter(t=>prefs.sources[t.agent] && t.state===state)
const titleFor = t => prefs.private ? agents[t.agent][0]+' 会话 '+(t.id+1) : t.title
function icon(t){
  const [,color,shape]=agents[t.agent]
  return `<span class="badge" style="--brand:${color}"><svg viewBox="0 0 24 24" aria-hidden="true">${shape}</svg></span>`
}
function expand(show){
  clearTimeout(timer)
  island.classList.toggle('open',show)
  $('#toggle').textContent=show?'⌃ 收起刘海':'⌄ 展开刘海'
  $('#notch').setAttribute('aria-expanded',show)
}
function layoutIcons(){
  const nav = $('nav')
  const available = Math.min(innerWidth,354)/2
  for(const [side,group] of [['left',nav.firstElementChild],['right',nav.lastElementChild]]){
    island.style.setProperty('--'+side,group.offsetWidth+'px')
    const icons=Array.from(group.children)
    if(!icons.length) continue
    const left=side==='left'
    if(!left) icons.reverse()
    // 与下方任务行对齐，任务较多时压缩间距，给中心摄像头留空间。
    const step=Math.min(left?32:26,(available-48)/Math.max(1,icons.length-1))
    icons.forEach((button,index)=>{
      const center=button.offsetLeft+button.offsetWidth/2
      const inset=28+index*step
      const target=left?inset:group.offsetWidth-inset
      button.style.setProperty('--shift',(target-center)+'px')
    })
  }
}
window.addEventListener('resize',layoutIcons)
function draw(){
  const chip = t=>`<button class="${t.state}" data-id="${t.id}" aria-label="${titleFor(t)}">${icon(t)}</button>`
  $('nav').innerHTML='<div>'+[...inState('wait'),...inState('run')].map(chip).join('')+
    '</div><button id="notch" aria-label="任务列表" aria-controls="panel"></button><div>'+
    inState('done').map(chip).join('')+'</div>'
  layoutIcons()
  const groups = [['wait','等待输入'],['run','运行中'],['done','已完成 · 未读']]
  $('#panel').innerHTML=groups.map(([state,label])=>{
      const rows=inState(state)
      if(!rows.length)return ''
      return `<section class="${state}">${label}${state==='done'?'<button id="clear">全部已读</button>':''}</section>`+
      rows.map(t=>`<button class="task ${state}" data-id="${t.id}">${icon(t)}<span>${titleFor(t)}<small>${prefs.private?'内容已隐藏':agents[t.agent][0]+' · '+t.project}</small></span><em>${t.time}</em></button>`).join('')
    }).join('') || '<div class="empty">暂无进行中或未读的任务</div>'
  $('#simulate').disabled=!inState('run').length
  $('#simulate').style.opacity=$('#simulate').disabled?.45:1
  expand(island.classList.contains('open'))
}
function session(t){
  active=t
  const finished=['done','read'].includes(t.state)
  chat.innerHTML=`<div class="line"><b>${agents[t.agent][0]}　<small>${t.project} · 模拟会话 #0${t.id+1}</small></b><button id="close" aria-label="关闭会话">✕</button></div>
    <p>${t.title}</p><div class="${t.state}">${icon(t)}</div><article>${finished?t.result:t.message}</article>
    ${finished?'<small>✓ 已完成</small>':`<button id="action">${t.state==='wait'?'确认并继续':'模拟完成此任务'}</button>`}`
  chat.hidden=false
  if(t.state==='done') t.state='read'
  draw()
  expand(false)
  $('#close').focus({preventScroll:true})
}
function finish(t){
  t.state='done'
  t.time='刚刚'
  tasks=[t,...tasks.filter(item=>item!==t)]
  if(!chat.hidden && active===t) return session(t)
  draw()
  expand(true)
}
function reset(){
  tasks=sample.map(([agent,title,project,state,time,message,result],id)=>({agent,title,project,state,time,message,result,id}))
  chat.hidden=true
  draw()
  expand(true)
}
island.onpointerenter=e=>{if(prefs.hover && e.pointerType==='mouse')expand(true)}
island.onpointerleave=e=>{if(e.pointerType==='mouse')timer=setTimeout(()=>expand(false),240)}
document.onclick=e=>{
  if(dialog.contains(e.target))return
  const btn=e.target.closest('button')
  if(btn?.dataset.id)return session(tasks.find(t=>t.id===Number(btn.dataset.id)))
  switch(btn?.id){
    case 'about':about();break
    case 'settings':settings();break
    case 'clear':inState('done').forEach(t=>t.state='read');draw();break
    case 'toggle':case 'notch':expand(!island.classList.contains('open'));break
    case 'reset':reset();break
    case 'simulate':finish(inState('run')[0]);break
    case 'action':
      if(active.state==='wait'){
        Object.assign(active,{state:'run',time:'刚刚',message:'正在更新快照并重新运行测试…'})
        session(active)
      }else finish(active)
      break
    case 'close':chat.hidden=true;expand(true);break
    default:if(!island.contains(e.target))expand(false)
  }
}
document.onkeydown=e=>{
  if(dialog.open)return
  if((e.metaKey||e.ctrlKey)&&e.key===','){e.preventDefault();settings();return}
  if(e.key==='Escape'){
    if(island.classList.contains('open'))expand(false)
    else chat.hidden=true
  }
  if(['ArrowDown','ArrowUp'].includes(e.key)){
    e.preventDefault()
    expand(true)
    const rows=Array.from(document.querySelectorAll('.task'))
    const index=rows.indexOf(document.activeElement)
    rows[(index+(e.key==='ArrowDown'?1:index<0?0:-1)+rows.length)%rows.length]?.focus()
  }
}
function clock(){
  $('#clock').textContent=new Date().toLocaleString('zh-CN',{month:'numeric',day:'numeric',weekday:'short',hour:'2-digit',minute:'2-digit'})
}
clock()
setInterval(clock,10000)
