// Render the project's own SVG assets at iPhone resolution and copy its Chinese prompt clips.
const fs=require('fs'),path=require('path'),{chromium}=require('playwright')
process.chdir(path.resolve(__dirname,'..'))
const src=fs.readFileSync('prototype/index.html','utf8'),out='EasyStep/Resources/'
const clips=JSON.parse(src.split('const voiceClips=')[1].split('\n')[0])
const map={}
// These voice lines have native wording and recordings that differ from the web prototype.
const nativeClips=new Set(['line13','line27','line30','line31','line32'])
const unused=new Set(['请自己把书展示给家人，再切回自己。','请自己恢复画面，给家人看杯子，再切回自己。','辅助完成','独立恢复','独立切换','无提示完成'])
for(const [i,[key,v]] of Object.entries(clips).entries()){
 if(unused.has(key))continue
 const name='line'+i
 if(nativeClips.has(name))continue
 fs.writeFileSync(out+name+'.m4a',Buffer.from(v,'base64'))
 map[key]=name
}
const existing=JSON.parse(fs.readFileSync(out+'lines.json','utf8'))
for(const [line,name] of Object.entries(existing)) if(name.startsWith('chat')||nativeClips.has(name)) map[line]=name
fs.writeFileSync(out+'lines.json',JSON.stringify(map,null,2))
;(async()=>{
const browser=await chromium.launch({channel:'chrome',headless:true})
try{
const p=await browser.newPage()
await p.goto(require('url').pathToFileURL(path.resolve('prototype/index.html')).href)
const arts=await p.evaluate(()=>{
const data={Flowers:flowers,Restore:offArt,Medal:medal}
for(const blur of [true,false])for(const [name,t,c,back] of [['Self',1,false,false],['Flower',1,false,true]]){
 call={blur};r={t,c,back};data[name+(blur?'Clean':'')+'Frame']=localFrame()
}
return data})
for(const [key,source] of Object.entries(arts)){
 const [,w,h]=source.match(/viewBox="0 0 (\d+) (\d+)"/)
 const size=+w*3
 const data=await p.evaluate(async({source,w,h,size})=>{
 const im=new Image()
 im.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(source.replace(/ width="35" height="35"/,'').replace('<svg ',`<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" `))
 await im.decode()
 const c=document.createElement('canvas');c.width=size;c.height=size*h/w
 const ctx=c.getContext('2d')
 ctx.drawImage(im,0,0,c.width,c.height)
 return c.toDataURL().split(',')[1]
 },{source,w,h,size})
 fs.writeFileSync('EasyStep/Assets.xcassets/'+key+'.imageset/'+key+'.png',Buffer.from(data,'base64'))
}
}finally{await browser.close()}
})()
