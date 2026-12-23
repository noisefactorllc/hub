// Local review on a GPU host for a trusted Scenery revision. No publication.
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {browserTest} from './browser.mjs'
import {intake} from './intake.mjs'

const [engine,source,revision,...slugs]=process.argv.slice(2)
assert(engine && source && revision,'Specify Noisemaker, Scenery and the exact commit')
const {fileMapFromZip,loadPortablePackage}=await import(pathToFileURL(resolve(engine,'shaders/src/portable/package.js')))
const {library}=JSON.parse(await readFile('cdn/packages.json'))
process.env.TZ='UTC'
const packages=new Map()
const result=await intake(engine,source,revision,async(slug,bytes)=>{
  if(slugs.length && !slugs.includes(slug)) return
  const {definition,shaders}=loadPortablePackage((await fileMapFromZip(bytes)).files)
  packages.set(slug,{...definition,shaders})
})
for(const slug of slugs)assert(packages.has(slug),slug)
console.log('Scenery',revision,'packager',result.engineSha,'runtime',library.source)

await browserTest(async(page,url)=>{
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.on('console',m=>{if(m.type()==='error')errors.push(m.text())})
  await page.goto(url+'/fixture')
  await page.evaluate(async library=>{
    const {openPackage}=await import('/js/packages.js')
    const pkg=await openPackage(library)
    const previews=[]
    for(const gpu of [false,true]) {
      const canvas=document.createElement('canvas')
      canvas.width=192
      canvas.height=108
      document.body.append(canvas)
      previews.push(await pkg.createPreview(canvas,gpu))
    }
    window.compare=async raw=>{
      const frames=[]
      for(const preview of previews) {
        const {renderer,compile}=preview
        if(!frames.length)await renderer.registerPortableEffect(raw)
        await compile(raw.defaultProgram)
        await renderer.render(.35)
        const pipeline=renderer.pipeline
        const target=pipeline.frameReadTextures?.get('o0') ?? pipeline.surfaces.get('o0').read
        const {data}=await pipeline.backend.readPixels(target)
        const backend=pipeline.backend.getName().toLowerCase()
        if(backend!==(frames.length?'webgpu':'webgl2'))throw Error('Unexpected backend '+backend)
        const rgb=[]
        for(let i=0;i<data.length;i+=4) {
          const row=Math.floor(i/(192*4))
          const index=backend==='webgl2'?(107-row)*192*4+i%(192*4):i
          for(let c=0;c<3;c++)rgb.push(data[index+c])
        }
        if(rgb.length!==192*108*3 || rgb.some(v=>!Number.isFinite(v)) || rgb.every((v,i)=>v===rgb[i%3]))throw Error(backend+' invalid frame')
        frames.push(rgb)
      }
      const [a,b]=frames
      const mae=a.reduce((sum,v,i)=>sum+Math.abs(v-b[i]),0)/a.length
      return {mae,range:frames.map(f=>[Math.min(...f),Math.max(...f)])}
    }
  },library)
  for(const [slug,raw] of packages) {
    const measurement=await page.evaluate(raw=>window.compare(raw),raw)
    assert.deepEqual(errors,[],slug+' '+errors.join(' ').slice(0,400))
    console.log(slug,JSON.stringify(measurement))
  }
})
