import assert from 'node:assert/strict'
import test from 'node:test'
import {EventEmitter} from 'node:events'
import {mkdtemp,readFile,readdir,rm,writeFile} from 'node:fs/promises'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {captureMembers,capturePages,capturePlan,capturePreview,previewParts} from '../tools/preview-parts.mjs'
import {json,sha256} from '../tools/release-build.mjs'

const release={id:'flows',base:'assets/packages/flows/version/',preview:{sha256:'client'}}
const library={...release,id:'library',base:'assets/library/source/'}
const catalog=[release,library]
const entries=Array.from({length:11},(_,i)=>({id:'flows/a'+i,sha256:'zip'+i}))
const all=capturePlan(catalog,[]).includes

test('a split visits every member once and keeps package selection intact',()=>{
  assert.deepEqual(capturePlan(catalog,[]).packages,catalog)
  assert.deepEqual(capturePlan(catalog,['library','flows']).packages,catalog)
  for(const n of [2,4]) {
    const seen=[]
    for(let k=1;k<=n;k++) {
      const args=['flows',k+'/'+n]
      const {packages,includes}=capturePlan(catalog,args)
      assert.deepEqual(packages,[release])
      assert.deepEqual(args,['flows',k+'/'+n])
      const part=entries.filter((_,i)=>includes(i))
      assert.equal(part[0],entries[k-1])
      assert(Math.abs(part.length-entries.length/n)<1)
      seen.push(...part)
    }
    assert.equal(seen.length,entries.length)
    assert.deepEqual(new Set(seen),new Set(entries))
  }
  for(const args of [['missing'],['1/2'],['library','flows','1/2'],['flows','0/2'],
    ['flows','1/0'],['flows','3/2'],['flows','a/2'],['flows','1/2/3'],['flows','1/9007199254740992']]) {
    assert.throws(()=>capturePlan(catalog,args))
  }
})

test('assemble checked frames in manifest order and render only missing or stale entries',async t=>{
  const dir=await mkdtemp(join(tmpdir(),'hub-previews-'))
  t.after(()=>rm(dir,{recursive:true,force:true}))
  const index=json(catalog),parts=join(dir,'parts'),root=join(dir,'release')
  const captured=[]
  const render=async entry=>{
    captured.push(entry.id)
    return {image:Buffer.from('RIFF....WEBP'+entry.id),backends:['webgl2','webgpu']}
  }
  assert.deepEqual(await previewParts(parts,index),[])
  for(const k of [1,2]) {
    const folder=join(parts,'part'+k)
    const {includes}=capturePlan(catalog,['flows',k+'/2'])
    await captureMembers({release,entries,includes,root:folder},render)
    await writeFile(join(folder,'packages.sha256'),sha256(index)+'\n')
  }
  assert.deepEqual(await previewParts(parts,json([library])),[])
  const roots=await previewParts(parts,index)
  assert.equal(roots.length,2)
  const capture=()=>captureMembers({release,entries,includes:all,root,parts:roots},render)
  const output=join(root,release.base),receipt=join(output,'previews.json')
  const read=async()=>JSON.parse(await readFile(receipt))
  captured.length=0
  await capture()
  assert.deepEqual(captured,[])
  const wanted=await read()
  assert.deepEqual(wanted.map(x=>x.zip),entries.map(e=>e.sha256))
  assert.equal((await readdir(join(output,'previews'))).length,entries.length)
  const stale=structuredClone(wanted)
  stale[0].zip='wrong'
  stale[1].client='wrong'
  stale[2].backends=['webgl2']
  await writeFile(join(output,stale[3].file),'modified')
  await rm(join(output,stale[4].file))
  await writeFile(receipt,json([...stale.reverse(),{file:'../unrelated'}]))
  await capture()
  assert.deepEqual(captured,entries.slice(0,5).map(e=>e.id))
  assert.deepEqual(await read(),wanted)
  captured.length=0
  await writeFile(receipt,'[')
  await capture()
  assert.deepEqual(captured,[])
  assert.deepEqual(await read(),wanted)
  await captureMembers({release:library,entries:[{id:'synth/solid',sha256:'solid'}],includes:all,root},render)
  assert.deepEqual(await readdir(join(root,library.base,'previews')),['synth-solid.webp'])
})

test('a prerelease keeps a verified WebGL2 image if WebGPU fails and retries that member',async t=>{
  const root=await mkdtemp(join(tmpdir(),'preview-backend-'))
  t.after(()=>rm(root,{recursive:true,force:true}))
  const image=Buffer.from('RIFF....WEBPdata'), warnings=[]
  const entry=entries[0]
  const render=async backend=>{
    if(backend==='webgpu')throw Error('Blank webgpu '+entry.id)
    return image
  }
  await assert.rejects(capturePreview(entry,render,false),/Blank webgpu/)
  await assert.rejects(capturePreview(entry,async()=>{throw Error('Blank webgl2')},true),/Blank webgl2/)
  const options={release,entries:[entry],root,includes:()=>true}
  const receipt=async()=>JSON.parse(await readFile(join(root,release.base,'previews.json')))[0]
  await captureMembers(options,member=>capturePreview(member,render,true,message=>warnings.push(message)))
  const first=await receipt()
  assert.deepEqual(first.backends,['webgl2'])
  assert.equal(first.sha256,sha256(image))
  assert.match(first.webgpuError,/Blank webgpu/)
  assert.equal(warnings.length,1)
  assert.ok(warnings[0].startsWith('::warning::') && warnings[0].includes(entry.id) && warnings[0].includes('webgpu'))
  const retried=[]
  await captureMembers(options,member=>capturePreview(member,async backend=>{retried.push(backend);return image},true))
  assert.deepEqual(retried,['webgl2','webgpu'])
  const next=await receipt()
  assert.deepEqual(next.backends,['webgl2','webgpu'])
  assert.ok(!('webgpuError' in next))
})

test('each backend owns a browser and a failed preview gets one fresh browser',async t=>{
  const root=await mkdtemp(join(tmpdir(),'preview-browsers-'))
  t.after(()=>rm(root,{recursive:true,force:true}))
  const created=[],closed=[],warnings=[]
  const launch=async()=>{
    const page=new EventEmitter()
    const browser={close:async()=>{closed.push(page)}}
    created.push(page)
    return {page,browser}
  }
  const passes={webgl2:[],webgpu:[]}
  const pages=capturePages(launch,async(page,backend)=>async entry=>{
    passes[backend].push(page)
    if(backend==='webgpu' && entry===entries[0])throw Error('Blank webgpu: device lost')
    if(backend==='webgl2' && entry===entries[1]){
      created[1].emit('pageerror',Error('Late device loss'))
      if(page===created[0])page.emit('pageerror',Error('WebGL2 context lost'))
    }
    return Buffer.from('RIFF....WEBPpicture')
  },true,line=>warnings.push(line))
  await captureMembers({release,entries:entries.slice(0,2),includes:()=>true,root},pages.capture)
  await pages.close()
  const frames=JSON.parse(await readFile(join(root,release.base,'previews.json')))
  assert.deepEqual(frames.map(f=>f.backends),[['webgl2'],['webgl2','webgpu']])
  assert.equal(created.length,5)
  assert.equal(passes.webgl2[0],passes.webgl2[1])
  assert.notEqual(passes.webgl2[1],passes.webgl2[2])
  assert.equal(new Set([...passes.webgpu,passes.webgl2[0],passes.webgl2[2]]).size,5)
  assert.equal(closed.length,5)
  for(const page of created)assert.ok(closed.includes(page))
  assert.equal(warnings.length,3)
  assert.ok(warnings[0].includes(entries[0].id) && warnings[0].includes('Blank webgpu'))
  assert.ok(warnings[2].includes(entries[1].id) && warnings[2].includes('WebGL2 context lost'))
})

test('a second primary failure is fatal and a stable gallery requires both backends',async()=>{
  for(const [prerelease,failed] of [[true,'webgl2'],[false,'webgpu']]) {
    let launched=0,closed=0
    const pages=capturePages(async()=>{
      launched++
      return {page:new EventEmitter(),browser:{close:async()=>{closed++}}}
    },async(page,backend)=>async()=>{
      if(backend===failed)throw Error('Device unavailable')
      return [42]
    },prerelease,()=>{})
    await assert.rejects(pages.capture(entries[0]),/Device unavailable/)
    await pages.close()
    assert.equal(launched,prerelease?2:3)
    assert.equal(closed,launched)
  }
})

test('a stalled preview times out during preparation or capture and retires its browser',async()=>{
  const created=[],closed=[],warnings=[]
  const launch=async()=>{
    const page=new EventEmitter()
    created.push(page)
    return {page,browser:{close:async()=>{closed.push(page)}}}
  }
  const stalled=new Promise(()=>{})
  const pages=capturePages(launch,async(page,backend)=>{
    if(backend==='webgpu' && page===created[1])return stalled
    return async()=>backend==='webgpu' && page===created[2]?stalled:[42]
  },true,message=>warnings.push(message),20)
  const first=await pages.capture(entries[0])
  assert.deepEqual(first.backends,['webgl2'])
  assert.match(first.webgpuError,/timed out/)
  assert.deepEqual(closed,created.slice(1))
  assert.equal(warnings.length,2)
  assert.match(warnings[0],/timed out/)
  assert.deepEqual((await pages.capture(entries[1])).backends,['webgl2','webgpu'])
  await pages.close()
  assert.equal(created.length,4)
  assert.equal(closed.length,4)
})
