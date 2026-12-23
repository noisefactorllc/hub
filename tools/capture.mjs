// Capture only from the checked package downloads, through the web client's resolver.
import {existsSync} from 'node:fs'
import {readFile} from 'node:fs/promises'
import {launchPreview,withPreviewServer} from './browser.mjs'
import {captureMembers,capturePlan,capturePages,previewParts} from './preview-parts.mjs'
import assert from 'node:assert/strict'

const prerelease=existsSync('release.json') && /^2\.0\.0-pre\.\d+$/.test(JSON.parse(await readFile('release.json')).version)
const bytes=await readFile('cdn/packages.json')
const index=JSON.parse(bytes)
const source=index.library.source
const releases=[...index.packages,index.library]
for(const release of releases)assert.equal(release.source,source)
const {packages,includes}=capturePlan(releases,process.argv.slice(2))
const parts=await previewParts(process.env.HUB_PREVIEW_PARTS,bytes)
for (const release of packages) {
  const entries=JSON.parse(await readFile('cdn/'+release.base+'manifest.json')).members
  await withPreviewServer(async url=>{
    const pages=capturePages(launchPreview,async(page,expected)=>{
      await page.goto(url+'/fixture')
      await page.evaluate(async({release,expected})=>{
        const {openPackage}=await import('/js/packages.js')
        const pkg=await openPackage(release)
        const canvas=document.createElement('canvas')
        canvas.width=480;canvas.height=300
        document.body.append(canvas)
        const p=await pkg.createPreview(canvas,expected==='webgpu')
        const out=document.createElement('canvas')
        out.width=480;out.height=300
        const ctx=out.getContext('2d',{willReadFrequently:true})
        window.capture=async entry=>{
          const {definition}=await pkg.resolveMember(entry.id)
          const ids=await p.compile(entry.dsl||definition.defaultProgram)
          if(!ids.includes(entry.id))throw Error('Missing target '+entry.id)
          const renderer=p.renderer
          const driver=renderer.pipeline.backend
          const backend=driver.getName().toLowerCase()
          if(backend!==expected)throw Error('Backend changed to '+backend)
          const target=await renderer.loadEffect(entry.id)
          if(target.instance.namespace+'/'+target.instance.func!==entry.id)throw Error('Wrong member')
          const count=/points|roll\(|reactionDiffusion|navierStokes|Lenia|mnca|cellularAutomata|flows\//i.test(entry.dsl||entry.id)?36:4
          for(let i=0;i<count;i++) await renderer.render(.28+i/600)
          ctx.clearRect(0,0,out.width,out.height)
          ctx.drawImage(renderer.canvas,0,0)
          const rgba=new Uint32Array(ctx.getImageData(0,0,out.width,out.height).data.buffer)
          if(rgba.every(pixel=>pixel===rgba[0]) && !(entry.id==='synth/solid' && (rgba[0]&0xffffff))) {
            const loss=backend==='webgl2' ? 'isContextLost='+driver.gl.isContextLost() : await Promise.race([
              driver.device.lost.then(info=>'device.lost='+info.reason+' '+info.message),
              new Promise(resolve=>setTimeout(()=>resolve('device.lost pending'),250))
            ])
            throw Error('Blank '+backend+' '+entry.id+' '+loss)
          }
          if(backend==='webgl2') {
            const blob=await new Promise(resolve=>out.toBlob(resolve,'image/webp',.87))
            return Array.from(new Uint8Array(await blob.arrayBuffer()))
          }
        }
      },{release,expected})
      return entry=>page.evaluate(member=>window.capture(member),entry)
    },prerelease)
    try {
      await captureMembers({release,entries,includes,parts},pages.capture)
    } finally {
      await pages.close()
    }
  })
}
