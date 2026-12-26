// Import only the artwork. The iOS tutor has its own voice and prompt list.
const fs=require('fs'),path=require('path'),{chromium}=require('playwright')
process.chdir(path.resolve(__dirname,'..'))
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
