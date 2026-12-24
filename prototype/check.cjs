// EasyStep phase 6. Run with Node.js, Playwright and Chrome. Add --previews to regenerate both PNGs.
const {chromium}=require('playwright')
const url=require('url').pathToFileURL(require('path').join(__dirname,'index.html')).href
;(async()=>{
const b=await chromium.launch({channel:'chrome',headless:true})
try {
const p=await b.newPage({locale:'zh-CN'})
p.setDefaultTimeout(5000)
p.on('pageerror',e=>{throw e})
async function holdAssistant(){
 await p.locator('.tutor').hover()
 await p.mouse.down()
 try{await p.waitForFunction(()=>asking||modal==='help')}finally{await p.mouse.up()}
 await p.waitForSelector('#layer [role="dialog"]')
}
const a=x=>x==='hold'?holdAssistant():p.locator('[data-a="'+x+'"]:visible').first().click()
const size=(width,height)=>p.setViewportSize({width,height})
// Exercise the assistant fallback without asking for microphone access.
await p.addInitScript(()=>{window.SpeechRecognition=class UnsupportedRecognition{}})
await p.goto(url)
await size(390,844)
const wait=(ms=430)=>p.waitForTimeout(ms),seq=async(s)=>{for(const x of s.split(' '))if(x.startsWith('~'))await wait(+x.slice(1));else await a(x)}
let passes=0
async function check(label,exp){
 const state=await p.evaluate(()=>({page,modal,r,logs,mark:hint?.mark,help:hint?.text,waiting,source:scr.innerText,layer:layer.innerText,over:[...document.querySelectorAll('#phone *:not(svg)')].filter(e=>e.clientWidth>20&&e.scrollWidth>e.clientWidth+1).map(e=>String(e.className))}))
 if(!exp(state)){console.log('FAIL',label,state);throw Error(label)}
 console.log('PASS',++passes,label)}
const audioReady=()=>p.waitForSelector('.tutor.speaking')
await seq('t2 sample')
await audioReady()
const checkPlus=async()=>{
 const plus=p.locator('.callTop .callPlus')
 if(!await plus.isDisabled()||await p.locator('.callTop [data-a="help"],.callTop [data-a="cancelWait"]').count())throw Error('Unexpected assistant control in call header')
 const {x,y,width,height}=await plus.boundingBox()
 await p.mouse.click(x+width/2,y+height/2)
 if(!await p.evaluate(()=>!modal&&!asking))throw Error('Plus opened assistant')
}
await checkPlus()
await check('voice only',x=>x.r.high===3&&!x.source.includes('请点'))
await p.evaluate(()=>{window.beforeReplay=player})
await a('replay');await audioReady()
if(!await p.evaluate(()=>beforeReplay.paused&&player!==beforeReplay&&player.src.endsWith(voiceClips[guideLine()])&&!$('.tutor').innerText))throw Error('replay')
await p.evaluate(()=>{player.currentTime=player.duration-.08})
await p.waitForSelector('.tutor.speaking',{state:'detached'})
await a('video');await audioReady()
await check('voice step',x=>x.r.on&&!x.r.back)
await a('pause')
if(!await p.evaluate(()=>!speaking&&!player))throw Error('still playing')
await p.reload()
await seq('nav-history delete erase nav-home options')
if(await p.locator('[data-a="sound"]').count())throw Error('Unexpected narration toggle')
await a('hide')
await seq('t1 live deny');await check('deny',x=>x.modal==='deny'&&!x.logs.length)
await a('sample');await audioReady();await seq('mute hold level1');await audioReady();await check('mute',x=>x.help.includes('模拟声音')&&x.r.high===3&&x.r.mute)
await seq('hold level2 hold level3');await check('locate',x=>x.mark==='flip')
await seq('flip video');await check('off rear',x=>!x.r.on&&x.r.back&&x.r.mute&&!x.help)
await seq('~420 video');await check('reopen',x=>x.r.on&&x.r.back&&x.page==='sim')
await seq('flip');await check('assisted',x=>x.logs.length===1&&x.source.includes('辅助完成')&&x.r.high===3)
await seq('challenge c2 live allow hold hide video flip ~450 flip');await check('independent',x=>x.source.includes('独立恢复')&&x.r.high===0)
await seq('other nav-history');await check('self report',x=>x.logs[0].other&&x.source.includes('0 / 1'))
await seq('again-0 live allow hold level3 pause resume');await check('pause',x=>x.r.high===3&&!x.help&&x.r.on===false)
await seq('video flip ~430 flip nav-history');await check('assisted count',x=>x.source.includes('0 / 2'))
await seq('delete hide');await check('cancel delete',x=>x.logs.length===3)
await seq('delete erase');await p.reload();await check('clear',x=>x.logs.length===0)
await seq('challenge c2 sample hold ask ex-0 send video ~460 video ~1800');await check('stale A-B-A',x=>!x.r.on&&!x.help&&!x.waiting&&!x.r.high)
await seq('hold ask ex-1 send ~1830');await audioReady();await check('privacy clarify',x=>x.help.includes('关着')&&!x.r.on&&x.r.high===1)
await seq('hold keep hold level3');await check('keep closed',x=>x.help.includes('保持这样')&&!x.mark)
await seq('hold continue hold level2 hold level3');await check('resume teaching',x=>x.mark==='video')
await seq('hang');await check('hang',x=>x.r.end==='hang'&&x.logs.length===1)
await seq('nav-home options offline hide challenge c2 sample hold ask ex-0 send ~650');await check('offline',x=>x.modal==='fixed'&&!x.r.high)
await seq('item');await audioReady();await seq('video flip ~420 flip');await check('local fallback',x=>x.r.high===1&&x.r.end==='done')
await seq('nav-home options offline hide t2 live allow video flip hold motion move');await check('motion',x=>x.layer.includes('较小'))
await seq('hide video hold');await check('motion stops',x=>!x.layer.includes('较小')&&!x.r.on)
await seq('hide pause fault fallback');await audioReady();await check('sample restart',x=>x.logs[0].end==='limited'&&!x.r.live&&!x.r.seen&&!x.r.on)
await seq('hold ask');await p.fill('#question','138 0000 0000');await a('review');await check('sensitive blocked',x=>x.modal==='ask'&&!x.waiting)
await seq('voice listen spoken ask hide');await check('voice cancel',x=>x.r.high===3&&!x.waiting)
await seq('pause restart');await audioReady();await check('restart',x=>x.logs[0].end==='restart'&&x.r.high===3)
await seq('pause exit change');await check('goal changed',x=>x.page==='home'&&x.logs[0].end==='changed')
await size(320,640);await seq('options big hide');await check('big home',x=>!x.over.length)
await seq('challenge c2 sample hold level3');await check('big help',x=>!x.over.length)
await seq('video flip ~450 flip');await check('big outcome',x=>!x.over.length)
await seq('nav-history');await check('big records',x=>!x.over.length)
await p.reload();await check('persist',x=>x.logs[0].end==='done')

await size(390,844);await seq('challenge c2 sample hold ask')
await p.fill('#question','我的号码１３８－００００－００００');await a('review');await check('fullwidth number blocked',x=>x.modal==='ask')
await seq('ex-1 send');await checkPlus();await seq('cancelWait ~1800');await check('cancel wait',x=>!x.help&&!x.r.high)
await seq('hold ask ex-1 send ~1800');await check('privacy buttons fit',x=>!!x.help&&!x.over.length)
if(await p.evaluate(()=>document.querySelector('.footActions').getBoundingClientRect().bottom>844))throw Error('foot clipped')
await seq('hold item video flip ~450 flip nav-home options scene-rear');await check('rear scene',x=>x.r.live&&x.r.motion&&x.r.back&&x.page==='sim')
await seq('pause exit stop options scene-challenge hold hide video flip ~425 flip');await check('scene challenge',x=>x.page==='result'&&x.r.high===0&&x.r.c)

const version=await p.locator('meta[name="easystep-version"]').getAttribute('content')
const assert=require('node:assert/strict')
assert.equal(version,'1.1')
async function verify(label,test){
 assert.ok(await p.evaluate(test),label)
 console.log('PASS',++passes,label)
}
const orb=p.locator('.tutor')
const until=state=>p.waitForSelector('.tutor[data-state="'+state+'"]')
async function pressToAsk(){
 await orb.hover()
 await p.mouse.down()
 try{await until('preparing')}finally{await p.mouse.up()}
}
// Supply local recognition callbacks only. No microphone access.
async function mockSpeech(){
 await p.evaluate(()=>{
  window.SpeechRecognition=class LocalRecognition{
   static async available(opts){
    if(!opts.processLocally||opts.langs[0]!=='zh-CN')throw Error('Expected offline Mandarin')
    return 'available'
   }
   set processLocally(v){this.local=v}
   get processLocally(){return this.local}
   start(){
    if(!this.local||this.lang!=='zh-CN')throw Error('Expected local recognition')
    window.rec=this
   }
   abort(){this.aborted=true}
  }
 })
}
async function beginListening(){
 await p.waitForFunction(()=>window.rec===listener&&!!listener)
 await p.evaluate(()=>rec.onstart())
 await until('listening')
}
const answer=text=>p.evaluate(q=>rec.onresult({results:[[{transcript:q}]]}),text)
async function dragOrb(x,y){
 await orb.hover();await p.mouse.down()
 await p.mouse.move(x,y,{steps:8});await p.mouse.up()
}
await p.reload()
await mockSpeech()
await seq('t1 sample')
await until('speaking')
await verify('blue ring and one sentence',()=>{
 const t=$('.tutor')
 return getComputedStyle(t,'::after').outlineColor==='rgb(53, 157, 255)'&&!t.innerText&&
 !t.classList.contains('asking')&&t.querySelector('img').naturalWidth>0&&
 player.src.endsWith(voiceClips[guideLine()])&&/^[^。？！]+[。？！]$/.test(guideLine())
})
await checkPlus()
await verify('plus belongs to call',()=>!modal&&!asking&&!waiting&&!hint&&$('.callPlus').disabled)
await p.evaluate(()=>window.originalAudio=player)
await dragOrb(170,296)
await verify('drag without replay',()=>player===originalAudio&&!asking&&Math.abs($('.tutor').getBoundingClientRect().left+$('.tutor').offsetWidth/2-170)<2)
await dragOrb(388,830)
await verify('drag respects controls',()=>{
 const t=$('.tutor').getBoundingClientRect()
 return t.bottom<$('.footActions').getBoundingClientRect().top&&t.right<$('.callScreen').getBoundingClientRect().right
})
await a('replay');await until('speaking')
await pressToAsk()
await verify('green on hold, no premature mic badge',()=>!speaking&&!player&&asking&&!listening&&
 getComputedStyle($('.tutor'),'::after').outlineColor==='rgb(37, 232, 121)'&&getComputedStyle($('.micBadge')).display==='none')
await beginListening()
await verify('green while listening',()=>listening&&rec.local&&getComputedStyle($('.micBadge')).display==='grid'&&
 getComputedStyle($('.tutor'),'::after').outlineColor==='rgb(37, 232, 121)'&&!$('.tutor').innerText)
await answer('请告诉我点哪里');await until('speaking')
await verify('green to blue on answer',()=>rec.aborted&&!asking&&!listening&&hint.mark==='flip'&&
 !!$('.flip.lit')&&getComputedStyle($('.tutor'),'::after').outlineColor==='rgb(53, 157, 255)')
await p.evaluate(()=>window.instances=[player])
for(let i=0;i<2;i++){await a('replay');await until('speaking');await p.evaluate(()=>instances.push(player))}
await verify('repeated taps restart the same audio',()=>new Set(instances).size===3&&
 instances.every(a=>a.src===player.src)&&instances.slice(0,-1).every(a=>a.paused)&&!player.paused)
await p.evaluate(()=>{player.currentTime=player.duration-.1});await until('idle')
await verify('silent after playback',()=>!speaking&&!asking&&getComputedStyle($('.tutor'),'::after').content==='none')
await pressToAsk();await beginListening();await a('replay');await answer('下一步')
await verify('cancel ignores late transcript',()=>rec.aborted&&!asking&&!speaking&&hint.level===3)
await pressToAsk();await beginListening();await a('pause');await answer('下一步')
await verify('pause aborts listener',()=>rec.aborted&&!listener&&!player&&!hint&&modal==='pause')
await a('resume');await pressToAsk();await beginListening()
await p.evaluate(()=>rec.onerror({error:'not-allowed'}))
await verify('mic denied, offer local choices',()=>modal==='help'&&!asking&&!listener&&!!layer.querySelector('[data-a="fixed"]')&&!!layer.querySelector('[data-a="ask"]'))
await a('hide')
await p.emulateMedia({reducedMotion:'reduce'})
await a('replay');await until('speaking')
await verify('reduced motion keeps ring',()=>getComputedStyle($('.tutor'),'::after').animationName==='none'&&getComputedStyle($('.tutor')).outlineStyle==='solid')
await p.emulateMedia({reducedMotion:'no-preference'})
await seq('pause exit stop options scene-wait send')
await checkPlus()
await verify('cancel waits on avatar only',()=>waiting&&$('.tutor').dataset.a==='cancelWait'&&$('.tutor').dataset.state==='waiting'&&
 document.querySelectorAll('[data-a="cancelWait"]').length===1&&!$('.callTop [data-a="help"]'))
await seq('cancelWait video')
for(const [w,h] of [[320,640],[390,844],[430,932],[1280,900]]){
 await size(w,h)
 for(const pane of ['inset','wide']){
  await p.locator('.feed.'+pane).click()
  const fits=await p.evaluate(own=>{
   const rect=el=>el.getBoundingClientRect()
   const main=rect($('.feed.wide')),screen=rect($('.callScreen'))
   const controls=document.querySelectorAll('.callTop button,.tutor,.feed.inset,.callKey')
   return main.height>main.width&&['x','y','width','height'].every(k=>main[k]===screen[k])&&
    call.swap===own&&!!$('.feed.wide .art')===own&&!!$('.feed.inset .art')!==own&&
    [...controls].every(el=>{
     const b=rect(el)
     return el.contains(document.elementFromPoint(b.x+b.width/2,b.y+b.height/2))
    })
  },pane==='inset')
  assert.ok(fits,'swap/coverage '+w+' '+pane)
 }
 console.log('PASS',++passes,'portrait, swap and controls',w,h)
}
await size(390,844)
await seq('flip ~450 flip')
await p.waitForSelector('.result')
await p.waitForSelector('#stopRead:visible')
await verify('result audio leaves retry accessible',()=>{
 const retry=$('[data-a="retry"]'), box=retry.getBoundingClientRect()
 return box.bottom<=$('#stopRead').getBoundingClientRect().top&&
  retry.contains(document.elementFromPoint(box.x+box.width/2,box.y+box.height/2))
})
console.log('EasyStep v'+version,passes,'checks passed')
if(process.argv.includes('--previews')){
 // Fresh history for the two attempts. Capture actual rendered pages.
 await size(390,844)
 await p.goto('about:blank');await p.goto(url)
 await p.evaluate(()=>localStorage.removeItem(db))
 await p.reload();await mockSpeech()
 const brand=await p.locator('#rail .brand').innerHTML()
 const layout=await p.locator('style').innerText()
 const summary=[],examples=[]
 async function capture(list,label,state){
  if(state)await until(state)
  await p.mouse.move(2,2);await wait(150)
  if(state)assert.equal(await orb.getAttribute('data-state'),state)
  const shot=await p.screenshot()
  list.push({label,src:'data:image/png;base64,'+shot.toString('base64')})
 }
 await capture(summary,'练习首页')
 await seq('challenge c2 live allow hold level3')
 await capture(summary,'按钮定位','speaking')
 await seq('video flip ~450 flip')
 await p.waitForFunction(()=>player?.ended===true)
 await capture(summary,'练习结果')
 await seq('retry live allow video flip ~450 flip nav-history')
 await capture(summary,'我的练习')
 await seq('nav-home t1 sample swap')
 await until('speaking');await p.evaluate(()=>{player.currentTime=player.duration-.1})
 await capture(examples,'等待操作','idle')
 await pressToAsk();await beginListening()
 await capture(examples,'长按提问','listening')
 await answer('请告诉我点哪里')
 await capture(examples,'语音回答','speaking')
 await a('flip')
 await capture(examples,'切换镜头','speaking')
 const gallery=await b.newPage({viewport:{width:1780,height:1070}})
 for(const [name,frames] of [['界面总览',summary],['教学反馈',examples]]){
  await gallery.setContent(`<html lang="zh-CN"><meta charset="utf-8"><style>${layout}
   body{padding:44px 54px;background:linear-gradient(135deg,#eef4ed,#faf7ed)}
   .mast{display:flex;align-items:center;gap:24px;margin-bottom:38px}
   .mast .brand{font-size:30px}.mast b{border-left:1px solid #b9cdc3;padding-left:24px;font-size:30px}
   .mast small{margin-left:auto;font-size:19px;color:#526964}
   .grid{display:flex;justify-content:space-between}
   .grid h2{margin-bottom:16px;font-size:22px}
   .grid span{font-weight:600;font-size:17px;color:#006b57;letter-spacing:1px;margin-right:10px}
   .grid img{display:block;width:390px;height:844px;border-radius:32px;box-shadow:0 8px 38px #1c493c14,0 0 0 1px #d1e2d9}
   </style><header class="mast"><div class="brand">${brand}</div><b>${name}</b>
   <small>${name==='教学反馈'?'模拟语音识别　·　':''}v${version}</small></header>
   <div class="grid">${frames.map(({label,src},i)=>`<div><h2><span>0${i+1}</span>${label}</h2><img src="${src}" alt="${label}"></div>`).join('')}</div></html>`)
  assert.ok(await gallery.evaluate(()=>[...document.images].every(img=>img.naturalWidth===390&&img.getBoundingClientRect().bottom<=innerHeight)))
  await gallery.screenshot({path:require('path').join(__dirname,name+'.png')})
  console.log('Rendered',name)
 }
 await gallery.close()
}
}finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})

