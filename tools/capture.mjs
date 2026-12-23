// Capture only from the checked package downloads, through the web client's resolver.
import {existsSync} from 'node:fs'
import {readFile} from 'node:fs/promises'
import {browserTest} from './browser.mjs'
import {captureMembers,capturePlan,capturePreview,previewParts} from './preview-parts.mjs'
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
  await browserTest(async(page,url)=>{
    const errors=[]
    page.on('pageerror',e=>errors.push(e.message))
    page.on('console',m=>{if(m.type()==='error') errors.push(m.text().slice(0,400))})
    await page.goto(url+'/fixture')
    await page.evaluate(async release=>{
      const {openPackage}=await import('/packages.js')
      const pkg=await openPackage(release)
      const previews=new Map()
      const create=gpu=>{
        const canvas=document.createElement('canvas')
        canvas.width=480;canvas.height=300
        document.body.append(canvas)
        return pkg.createPreview(canvas,gpu)
      }
      const out=document.createElement('canvas')
      out.width=480;out.height=300
      const ctx=out.getContext('2d',{willReadFrequently:true})
      window.capture=async({entry,expected})=>{
        const {definition}=await pkg.resolveMember(entry.id)
        if(!previews.has(expected))previews.set(expected,create(expected==='webgpu'))
        const p=await previews.get(expected)
        const ids=await p.compile(entry.dsl||definition.defaultProgram)
        if(!ids.includes(entry.id))throw Error('Missing target '+entry.id)
        const renderer=p.renderer
        const backend=renderer.pipeline.backend.getName().toLowerCase()
        if(backend!==expected)throw Error('Backend changed to '+backend)
        const target=await renderer.loadEffect(entry.id)
        if(target.instance.namespace+'/'+target.instance.func!==entry.id)throw Error('Wrong member')
        const count=/points|roll\(|reactionDiffusion|navierStokes|Lenia|mnca|cellularAutomata|flows\//i.test(entry.dsl||entry.id)?36:4
        for(let i=0;i<count;i++) await renderer.render(.28+i/600)
        ctx.clearRect(0,0,out.width,out.height)
        ctx.drawImage(renderer.canvas,0,0)
        const rgba=new Uint32Array(ctx.getImageData(0,0,out.width,out.height).data.buffer)
        if(rgba.every(pixel=>pixel===rgba[0]) && !(entry.id==='synth/solid' && (rgba[0]&0xffffff)))throw Error('Blank '+backend+' '+entry.id)
        if(backend==='webgl2') {
          const blob=await new Promise(resolve=>out.toBlob(resolve,'image/webp',.87))
          return Array.from(new Uint8Array(await blob.arrayBuffer()))
        }
      }
    },release)
    await captureMembers({release,entries,includes,parts},entry=>capturePreview(entry,async expected=>{
      try {
        const image=await page.evaluate(args=>window.capture(args),{entry,expected})
        assert.deepEqual(errors,[],entry.id+' '+errors.join(' '))
        return image
      } catch(error) {
        throw Error(entry.id+' '+expected+' '+error.message.slice(0,600)+' '+errors.join(' ').slice(0,360))
      } finally {
        errors.length=0
      }
    },prerelease))
    assert.deepEqual(errors,[])
  })
}
