// Capture only from the checked package downloads, through the web client's resolver.
import {readFile,writeFile,mkdir} from 'node:fs/promises'
import {browserTest} from './browser.mjs'
import {sha256,json} from './release-build.mjs'
import assert from 'node:assert/strict'

const index=JSON.parse(await readFile('cdn/packages.json'))
const source=JSON.parse(await readFile('release.json')).source
const selected=process.argv.slice(2)
const releases=[...index.packages,index.library]
for(const namespace of selected)assert(releases.some(p=>p.source===source && p.id===namespace))
for (const release of releases) {
  if (release.source!==source || selected.length && !selected.includes(release.id))continue
  const folder='cdn/'+release.base+'previews/'
  await mkdir(folder,{recursive:true})
  const entries=JSON.parse(await readFile('cdn/'+release.base+'manifest.json')).members
  const receipt='cdn/'+release.base+'previews.json'
  const results=[]
  let completed=[]
  try {completed=JSON.parse(await readFile(receipt))} catch(e){if(e.code!=='ENOENT')throw e}
  await browserTest(async(page,url)=>{
    const errors=[]
    page.on('pageerror',e=>errors.push(e.message))
    page.on('console',m=>{if(m.type()==='error') errors.push(m.text().slice(0,400))})
    await page.goto(url+'/fixture')
    await page.evaluate(async release=>{
      const {openPackage}=await import('/packages.js')
      const pkg=await openPackage(release)
      const previews=[]
      for(const gpu of [false,true]) {
        const canvas=document.createElement('canvas')
        canvas.width=480;canvas.height=300
        document.body.append(canvas)
        previews.push(await pkg.createPreview(canvas,gpu))
      }
      const out=document.createElement('canvas')
      out.width=480;out.height=300
      const ctx=out.getContext('2d',{willReadFrequently:true})
      window.capture=async entry=>{
        const {definition}=await pkg.resolveMember(entry.id)
        const backends=[]
        let image
        for(const p of previews) {
          const ids=await p.compile(entry.dsl||definition.defaultProgram)
          if(!ids.includes(entry.id))throw Error('Missing target '+entry.id)
          const renderer=p.renderer
          const backend=renderer.pipeline.backend.getName().toLowerCase()
          if(backend!==(backends.length?'webgpu':'webgl2'))throw Error('Backend changed to '+backend)
          const target=await renderer.loadEffect(entry.id)
          if(target.instance.namespace+'/'+target.instance.func!==entry.id)throw Error('Wrong member')
          const count=/points|roll\(|reactionDiffusion|navierStokes|Lenia|mnca|cellularAutomata|flows\//i.test(entry.dsl||entry.id)?36:4
          for(let i=0;i<count;i++) await renderer.render(.28+i/600)
          ctx.clearRect(0,0,out.width,out.height)
          ctx.drawImage(renderer.canvas,0,0)
          const rgba=new Uint32Array(ctx.getImageData(0,0,out.width,out.height).data.buffer)
          if(rgba.every(pixel=>pixel===rgba[0]) && !(entry.id==='synth/solid' && (rgba[0]&0xffffff)))throw Error('Blank '+backend+' '+entry.id)
          backends.push(backend)
          if(!image) {
            const blob=await new Promise(resolve=>out.toBlob(resolve,'image/webp',.87))
            image=Array.from(new Uint8Array(await blob.arrayBuffer()))
          }
        }
        return {image,backends}
      }
    },release)
    for(const entry of entries) {
      const file=(release.id==='library'?entry.id.replace('/','-'):entry.id.split('/')[1])+'.webp'
      try {
        const last=completed.find(r=>r.file==='previews/'+file)
        if(last?.zip===entry.sha256 && last.client===release.preview.sha256 && last.sha256===sha256(await readFile(folder+file))){
          results.push(last);continue
        }
      } catch(e) {if(e.code!=='ENOENT')throw e}
      const {image,backends}=await page.evaluate(entry=>window.capture(entry),entry).catch(error=>{throw Error(entry.id+' '+error.message.slice(0,600)+' '+errors.join(' ').slice(0,360))})
      assert.deepEqual(errors,[],entry.id+' '+errors.join(' '))
      const bytes=Buffer.from(image)
      const result={file:'previews/'+file,sha256:sha256(bytes),zip:entry.sha256,client:release.preview.sha256,backends}
      await writeFile(folder+file,bytes)
      results.push(result)
      await writeFile(receipt,json(results))
      if(results.length%25===0)console.log(release.id,results.length,new Date().toISOString())
    }
    assert.deepEqual(errors,[])
  })
}
