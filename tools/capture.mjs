// Capture only from the checked package downloads, through the web client's resolver.
import {readFile} from 'node:fs/promises'
import {browserTest} from './browser.mjs'
import {captureMembers,capturePlan,previewParts} from './preview-parts.mjs'
import assert from 'node:assert/strict'

const bytes=await readFile('cdn/packages.json')
const index=JSON.parse(bytes)
const source=index.library.source
const releases=[...index.packages,index.library]
for(const release of releases)assert.equal(release.source,source)
const {packages,includes}=capturePlan(releases,process.argv.slice(2))
const parts=await previewParts(process.env.HUB_PREVIEW_PARTS,bytes)
for (const release of packages) {
  const entries=JSON.parse(await readFile('cdn/'+release.base+'manifest.json')).members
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
    await captureMembers({release,entries,includes,parts},async entry=>{
      const {image,backends}=await page.evaluate(entry=>window.capture(entry),entry).catch(error=>{throw Error(entry.id+' '+error.message.slice(0,600)+' '+errors.join(' ').slice(0,360))})
      assert.deepEqual(errors,[],entry.id+' '+errors.join(' '))
      return {image,backends}
    })
    assert.deepEqual(errors,[])
  })
}
