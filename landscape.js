function landscape(){
  const canvas=document.querySelector('canvas')
  const w=canvas.width=innerWidth*devicePixelRatio,h=canvas.height=innerHeight*devicePixelRatio
  const c=canvas.getContext('2d')
  let seed=281
  const random=()=> (seed=seed*16807%2147483647)/2147483647
  function gradient(colors){
    const g=c.createLinearGradient(0,0,0,h)
    colors.forEach((color,i)=>g.addColorStop(i/(colors.length-1),color))
    return g
  }
  c.fillStyle=gradient(['#939ec9','#efbdba','#ffdaae','#f59b81','#504567'])
  c.fillRect(0,0,w,h)
  const x=w*.786,y=h*.39
  const glow=c.createRadialGradient(x,y,0,x,y,h*.45)
  glow.addColorStop(0,'#ffecafaa')
  glow.addColorStop(1,'#ffbb8800')
  c.fillStyle=glow
  c.fillRect(0,0,w,h)
  c.fillStyle='#fff4cd'
  c.beginPath()
  c.arc(x,y,h*.049,0,Math.PI*2)
  c.fill()
  function pine(x,y,size){
    c.moveTo(x,y-size)
    for(const side of [1,-1]){
      c.moveTo(x,y-size)
      for(let i=1;i<=18;i++){
        const dx=size*i*.008*side
        c.lineTo(x+dx*(.6+random()),y-size+i*size/18)
        c.lineTo(x+dx*.4,y-size+i*size/18-size*.035)
      }
      c.lineTo(x,y+size*.12)
    }
  }
  const layers=[
    ['#d99287',[38,45,47,43,51,49,45,51,48,41,35]],
    ['#b97980',[45,48,55,54,58,55,53,56,50,47,43]],
    ['#906682',[47,51,54,61,64,63,62,58,56,55,51]],
    ['#64547a',[52,55,59,64,69,72,69,65,62,57,57]],
    ['#464368',[59,64,65,70,75,80,77,72,68,65,60]],
    ['#282f50',[68,72,76,79,84,88,83,79,77,72,66]],
    ['#141d34',[76,81,85,91,96,99,94,90,84,80,74]]
  ]
  layers.forEach(([color,points],i)=>{
    c.fillStyle=color
    c.beginPath()
    c.moveTo(0,h)
    const ridge=[]
    function segment(a,b,l,r,noise){
      if(b-a<2){ridge.push([a,l]);return}
      const mid=(l+r)/2+(random()-.5)*noise
      segment(a,(a+b)/2,l,mid,noise*.63)
      segment((a+b)/2,b,mid,r,noise*.63)
    }
    for(let j=0;j<10;j++)segment(j*w/10,(j+1)*w/10,h*points[j]/100,h*points[j+1]/100,h*.05)
    ridge.forEach(p=>c.lineTo(...p))
    c.lineTo(w+2,h*points[10]/100)
    c.lineTo(w+2,h)
    c.fill()
    if(i>=3){
      c.beginPath()
      for(const [a,l] of ridge)if(random()<.4)pine(a,l,h*.004*(2**(i-3))*(.25+random()**4*3))
      c.fill()
    }
    const mist=c.createLinearGradient(0,h*(.4+i*.075),0,h*(.67+i*.075))
    mist.addColorStop(0,'#ffb49b00')
    mist.addColorStop(1,'#ffb49b50')
    c.fillStyle=mist
    c.fillRect(0,0,w,h)
  })
  const pixels=c.getImageData(0,0,w,h)
  for(let i=0;i<pixels.data.length;i+=4){
    const d=random()*9-4
    for(let j=i;j<i+3;j++)pixels.data[j]+=d
  }
  c.putImageData(pixels,0,0)
}
let resizeTimer
window.onresize=()=>{clearTimeout(resizeTimer);resizeTimer=setTimeout(landscape,100)}
landscape()
