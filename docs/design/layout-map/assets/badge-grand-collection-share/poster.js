// Synthetic awards. Each key references a different original enamel artwork in the app catalog.
const badgeKeys = `
running-15k recovery-50 strength-100kg sleep-95 wellness-95 readiness-95
annual-2026 composite-365 water-365 running-5k mindful-30 hiking
balance-4 condition-95 basketball vital-365 rest-100 running-50k cycling
sleep-goal-365 swimming caffeine-365 stairs-250 running-1k-time rowing
habit-1000 body-52 running-100k daynight-100 plank interval tennis
annual-2027 chuseok-event running-half mindful-10 water-30 stairs-10
korea-event balance-3 pushup composite-30 readiness-90 canada-event
rest-7 wellness-90 strength-120kg recovery-5 running-10k sleep-80 body-12
vital-30 caffeine-30 stairs-75 running-7k daynight-25 running-20k world-event
condition-80 strength-60kg running-full habit-100 sleep-goal-7 cumulative
strength-80kg running-1k running-1k-time-270 readiness-60 vital-1 stairs-125
sleep-goal-1 running-30k caffeine-1 balance-2 recovery-1 strength-180kg
running-2k mindful-1 stairs-50 running-1k-time-360 water-1 sleep-60
strength-40kg running-3k condition-60 stairs-500 habit-1 wellness-60
running-25k body-1 strength-20kg composite-1 rest-1 daynight-1
running-1k-time-420 strength-200kg`.trim().split(/\s+/)

function poster(canvas, images, {design, light, format, count, page, dated, qr}) {
  const long = format === 'long', story = format === 'story'
  const n = long || page ? 32 : count
  const H = story ? 1920 : 1350
  const C = 540, T = Math.PI * 2, ctx = canvas.getContext('2d')
  const yMid = story ? 904 : 663
  canvas.width = 1080
  canvas.height = H * (long ? count / n : 1)
  const ink = light ? '#45210e' : '#ffe2a6'
  const base = light ? '#ffeecd' : '#0e1320'
  const warm = light ? '#995321' : '#ffc56e'
  const stops = (gradient, colors) => {
    colors.forEach((color,i) => gradient.addColorStop(i/(colors.length-1),color))
    return gradient
  }
  const linear = (x,y,u,v,...colors) => stops(ctx.createLinearGradient(x,y,u,v),colors)
  const gold = linear(20,352,1040,738,...(light ?
    ['#572711','#a96a23','#713013','#d09b51','#743815','#c99846','#682c0d'] :
    ['#975424','#ffdc82','#884b22','#ffe4a6','#fff3be','#b26c25','#fddd93','#8e4d23']))
  const words = (text,x,y,size,spacing=0,color=ink,family='Arial',weight=500) => {
    ctx.font = weight+' '+size+'px '+family
    ctx.textAlign='center'
    ctx.fillStyle=color
    const widths=[...text].map(c=>ctx.measureText(c).width)
    let pos=x-(widths.reduce((a,b)=>a+b,0)+(widths.length-1)*spacing)/2
    ;[...text].forEach((c,i)=>{ctx.fillText(c,pos+widths[i]/2,y); pos+=widths[i]+spacing})
  }
  const saved = fn => {ctx.save(); fn(); ctx.restore()}
  const turn = (x,y,angle,fn) => saved(()=>{ctx.translate(x,y);ctx.rotate(angle);fn()})
  function paint(color, width=1, alpha=1, fill=false) {
    ctx.globalAlpha=alpha
    if(fill){ctx.fillStyle=color;ctx.fill()}
    else {ctx.lineWidth=width;ctx.strokeStyle=color;ctx.stroke()}
    ctx.globalAlpha=1
  }
  function path(points,color=gold,w=1,a=1,fill=false) {
    ctx.beginPath()
    for(let i=0;i<points.length;i+=2)ctx.lineTo(points[i],points[i+1])
    paint(color,w,a,fill)
  }
  function circle(x,y,r,color=gold,w=1,a=1,fill=false) {
    ctx.beginPath();ctx.arc(x,y,r,0,T);paint(color,w,a,fill)
  }
  function glow(x,y,r,saturation=1,color='#ff9f32') {
    const gradient=ctx.createRadialGradient(x,y,0,x,y,r)
    gradient.addColorStop(0,color);gradient.addColorStop(1,color+'00')
    circle(x,y,r,gradient,0,saturation,true)
  }
  function star(x,y,r,color=ink,a=1) {
    path([x,y-r*1.45,x+r*.15,y-r*.15,x+r,y,x+r*.15,y+r*.15,x,y+r*1.45,x-r*.15,y+r*.15,x-r,y,x-r*.15,y-r*.15],color,0,a,true)
  }
  function gleam(x,y,r) {
    glow(x,y,r*2.3,.45);glow(x,y,r*.55,.92,'#ffeba4')
    star(x,y,r,'#fffce1')
    turn(x,y,.785,()=>star(0,0,r*.65,'#fffce1',.78))
  }
  let seed=603652
  const random=()=>((seed=seed*16807%2147483647)/2147483647)

  function sky() {
    ctx.fillStyle=light ? linear(0,0,0,H,'#e8b777','#fff0ce','#fff6dd','#ffe9bd','#e6ac64') :
      linear(0,0,0,H,'#080a18','#142535','#091727','#162432','#3f2020')
    ctx.fillRect(0,0,1080,H)
    glow(C,yMid,725,.55,light?'#ffffff':'#006274')
    for(let i=0;i<540;i++) {
      const x=random()*1080
      const y=yMid-375+.37*x+200*(Math.sin(x/300))+(random()+random()-1)*550
      glow(x,y,random()*100,.035,i%2?'#ff9065':'#fee49d')
    }
    for(let i=0;i<5100;i++) {
      const x=random()*1080,y=random()*H
      if(i%63===0)star(x,y,1+random()*6,ink,random())
      else circle(x,y,.22+random()*1.6,i%2?ink:warm,1,.07+Math.pow(random(),3)*.85,true)
    }
    // Repeated contour lines follow the crests of the Dune backdrop.
    const height=story?408:184
    glow(C,H-height*.57,height*1.55,light?.36:.29,'#ff920a')
    for(let j=0;j<5;j++) {
      const y=H-height*(.80-.142*j)
      const ridge=x=>y+height*(.17*Math.sin(x/280+2.45*j-.85)+.08*Math.sin(x/127+j*.75))
      const points=[]
      for(let x=-10;x<=1090;x+=5)points.push(x,ridge(x))
      const tint=light ? ['#efbd76','#e5ab66','#df9c58','#f1c680','#f6d597'] :
        ['#9d542f','#663725','#462332','#13212d','#080f1c']
      path(points.concat([1090,H,-10,H]),linear(0,y-.2*height,0,H,tint[j],base),0,1,true)
      for(let k=0;k<18;k++) {
        const lines=[]
        for(let x=-10;x<=1090;x+=5)lines.push(x,ridge(x)+k*(3+2*Math.sin(j+x/350)))
        path(lines,gold,k===0?2:.85,k===0?.93:.4)
      }
    }
  }

  function border() {
    for(let k of [24,31,44]) {
      let R=78-(k-24)
      path([k,R+k,R+k,k,1080-k-R,k,1080-k,k+R,1080-k,H-R-k,1080-k-R,H-k,k+R,H-k,k,H-k-R,k,R+k],gold,k===31?3:1.2,k===44?.6:1)
    }
    for(let x of [0,1080])for(let y of [0,H])saved(()=>{
      ctx.translate(x,y);ctx.scale(x?-1:1,y?-1:1)
      path([24,210,24,24,210,24],gold,1.7)
      path([36,160,36,36,160,36],gold,1.1)
      for(let k=0;k<7;k++)path([49+k*8,37,37,49+k*8],gold,.8,.85)
      circle(98,98,24,gold,1.5)
      circle(98,98,16,gold,1)
      star(98,98,26,gold)
      star(98,98,11,base)
      for(let d of [133,156,205]){star(d,32,6);star(32,d,6)}
    })
  }
  function emblem(index) {
    const y=story?177:110
    words('DUNE',540,y,story?65:54,18,ink,'Times New Roman',600)
    const left=story?364:387
    for(let a of [1,-1])saved(()=>{
      ctx.translate(C,y-20); ctx.scale(a,1)
      path([C-left,0,361,0],gold,2)
      path([C-left+40,7,320,7],gold,1)
      star(365,0,10,gold)
    })
    if(story) {
      words('B A D G E   C O L L E C T I O N',C,240,24,2.5,ink)
      star(C,295,12,gold)
    }
    const foot=H-(story?220:102)
    const title=story?'DUNE':'BADGE  COLLECTION'
    const label=page || long ? (index*32+1)+' – '+((index+1)*32)+'   /   '+count : dated ? '2026. 12. 22.' : ''
    if(story) {
      const line = foot - 45
      const sun = light ? '#bf6a20' : '#ffd28b'
      glow(C,line-12,138,.35)
      for(let j=0;j<25;j++)turn(C,line,-T*.25+T*j/48,()=>path([0,-42,0,-(j%2?51:61)],sun,2))
      ctx.beginPath();ctx.arc(C,line,32,Math.PI,T);paint(sun,0,1,true)
      for(let j=0;j<3;j++)path([C-85+j*17,line+j*7,C+85-j*17,line+j*7],sun,2)
      words('BADGES  EARNED',C,foot+18,28,6,ink,'Arial',600)
    } else words(title,C,foot-(label?13:0),29,7,ink,'Arial',600)
    if(label) words(label+(dated && (page||long)?'    ·    2026. 12. 22.':''),C,foot+(story?62:30),26,3,ink)
    if(qr) {
      ctx.fillStyle='white'
      ctx.fillRect(814,foot-65,110,110)
      saved(()=>{ctx.imageSmoothingEnabled=false;ctx.drawImage(images.qr,819,foot-60,100,100)})
    }
  }

  function medal(key,x,y,size) {
    glow(x,y,size*.64,.75,'#140d0b')
    ctx.drawImage(images[key],x-size/2,y-size/2,size,size)
  }
  function sun(keys) {
    turn(C,yMid,0,()=>{
      const gold = linear(-410,-290,400,280,...(light ?
        ['#6a2c0f','#c0782a','#693412','#cd8a39','#672408'] :
        ['#c57522','#ffe5a3','#ba6824','#ffeab1','#da9135','#ffedb4','#a95e20']))
      const ringSet = n===8 ? [[8,320,214]] : n===32 ? [[12,234,120],[20,399,124]] :
        [[12,144,71],[20,239,72],[28,334,70],[36,429,70]]
      const heart=n===8?183:n===32?151:93
      glow(0,0,562,.72,light?'#fff3ce':'#130d12')
      for(let i=0;i<180;i++)turn(0,0,T*i/180,()=>{
        path([0,heart+5,0,470+(i%5===0?21:i%2*9)],gold,i%5===0?2:1,i%5===0?.65:.27)
      })
      for(let i=0;i<36;i++)turn(0,0,T*i/36,()=>{
        path([0,493,-55,415,0,256,55,415,0,493],gold,1.4,.68)
        path([0,473,-76,408,0,heart,76,408,0,473],gold,1,.5)
        if(i%3===0)star(0,493,11,gold)
      })
      for(let r of [heart-4,heart+3,heart+17,311,320,459,470,488])circle(0,0,r,gold,r===470?3:1.7,.84)
      for(let i=0;i<360;i++)turn(0,0,T*i/360,()=>{
        path([0,474,0,i%5===0?487:480],gold,i%5?1.4:2)
      })
      for(let i=0;i<4;i++)turn(0,0,T*i/4,()=>{
        path([0,524,-14,487,0,459,14,487,0,524],gold,2)
        star(0,490,20,ink)
      })
      circle(0,0,heart,base,0,.98,true)
      glow(0,0,heart,.53,light?'#ffdf80':'#77441e')
      for(let r of [heart-14,heart-7,heart])circle(0,0,r,gold,r===heart?4:1.5)
      for(let i=0;i<60;i++)turn(0,0,T*i/60,()=>{
        circle(0,heart-10.5,1.6,gold,0,1,true)
      })
      const s=heart/151
      saved(()=>{
        ctx.scale(s,s)
        for(let j=-1;j<=1;j++)star(42*j,-85+Math.abs(j)*8,j?7:14,ink)
        words(String(count),0,44,count===8?148:134,-2,light?ink:linear(0,-47,0,53,'#ffe5a0','#fff8ce','#f8ab34','#fff8ce'),'Times New Roman',600)
        words('BADGES',0,88,23,5,ink,'Arial',600)
      })
      let k=0
      for(let [m,r,d] of ringSet) {
        for(let i=0;i<m;i++){
          const angle=T*(i+(m===12||m===8?0:.5))/m
          const x=r*Math.sin(angle),y=-r*Math.cos(angle)
          medal(keys[k++],x,y,d)
          if(i%5===0)gleam(x+d*.23,y-d*.36,Math.max(9,d*.095))
        }
      }
      for(let i=0;i<12;i++)turn(0,0,T*(i+.5)/12,()=>gleam(0,473,i%3===0?21:9))
    })
  }

  function hall(keys) {
    const rows = n===8 ? [1,3,4] : n===32 ? [3,5,7,8,9] : [6,8,10,12,12,12,12,12,12]
    const top = story?504:300, step=(H-top-(story?333:198))/rows.length
    const crest=top-(story?141:103)
    for(let j=0;j<4;j++){
      ctx.beginPath()
      ctx.moveTo(83+j*7,H-202)
      ctx.lineTo(83+j*7,top+133)
      ctx.bezierCurveTo(83+j*7,top-72,C-198,top-122+j*8,C-119,top-111+j*8)
      ctx.strokeStyle=gold;ctx.lineWidth=j===1?4:1.5;ctx.stroke()
      ctx.beginPath()
      ctx.moveTo(997-j*7,H-202)
      ctx.lineTo(997-j*7,top+133)
      ctx.bezierCurveTo(997-j*7,top-72,C+198,top-122+j*8,C+119,top-111+j*8)
      ctx.stroke()
    }
    glow(C,crest,180,.65,light?'#fff1c1':'#97491c')
    words(String(count),C,crest+24,92,-3,ink,'Times New Roman',600)
    words('BADGES',C,crest+59,22,5,ink,'Arial',600)
    for(let x of [439,641])star(x,crest+4,17,gold)
    let key=0
    rows.forEach((m,j)=>{
      const y=top+(j+.5)*step
      const pitch=Math.min(818/m,step*1.15)
      const size=Math.min(step*.83,pitch*.96)
      const span=Math.max(410,m*pitch)
      for(let q of [0,5])path([C-span*.5,y-step*.49+q,C+span*.5,y-step*.49+q],gold,q?1:3)
      for(let side of [-1,1])star(C+side*(span*.5+4),y-step*.49,10,gold)
      for(let i=0;i<m;i++){
        const x=C+pitch*(i-(m-1)/2),w=size*.24,rail=y-step*.49+5
        const color=['#173963','#962934','#0f5651','#512868'][j%4]
        path([x-w,rail,x+w,rail,x+w,y,x,y+size*.22,x-w,y],
          linear(x-w,0,x+w,0,color,'#c38157',color,color,color,'#c38157',color),0,1,true)
        for(let k of [-.94,.94])path([x+w*k,rail,x+w*k,y],gold,1.5)
        medal(keys[key++],x,y+size*.08,size)
        if(i===j%m)gleam(x+size*.26,y-size*.25,size*.12)
      }
    })
  }

  for(let panel=0;panel<canvas.height/H;panel++)saved(()=>{
    const index=page?page-1:panel
    ctx.translate(0,panel*H)
    ctx.beginPath();ctx.rect(0,0,1080,H);ctx.clip()
    sky();border()
    const keys=badgeKeys.slice(index*n,(index+1)*n)
    if(design==='sun')sun(keys)
    else hall(keys)
    emblem(index)
  })
}
