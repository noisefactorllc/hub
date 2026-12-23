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

test('a delayed WebGPU device loss cannot invalidate the next WebGL2 picture',async t=>{
  const root=await mkdtemp(join(tmpdir(),'preview-pages-'))
  t.after(()=>rm(root,{recursive:true,force:true}))
  const created=[],closed=[],warnings=[]
  const image=Buffer.from('RIFF....WEBPpicture')
  const mock=()=>Object.assign(new EventEmitter(),{
    close:async function(){closed.push(this)},
    context:()=>({browser:()=>({newPage:async()=>{
      const gpu=mock()
      created.push(gpu)
      return gpu
    }})}),
    viewportSize:()=>({width:480,height:300})
  })
  const primary=mock()
  const pages=capturePages(primary,async(page,backend)=>{
    if(backend==='webgl2')assert.equal(page,primary)
    else assert.notEqual(page,primary)
    return async entry=>{
      if(page===created[0])throw Error('Blank webgpu '+entry.id)
      if(page===primary && entry===entries[1]) {
        await new Promise(resolve=>setImmediate(resolve))
        created[0].emit('pageerror',Error('WebGPU device lost'))
      }
      return image
    }
  },true,line=>warnings.push(line))
  await captureMembers({release,entries:entries.slice(0,2),includes:()=>true,root},pages.capture)
  await pages.close()
  const frames=JSON.parse(await readFile(join(root,release.base,'previews.json')))
  assert.deepEqual(frames.map(f=>f.backends),[['webgl2'],['webgl2','webgpu']])
  assert.equal(created.length,2)
  assert.deepEqual(closed,created)
  assert.equal(warnings.length,1)
  assert.match(warnings[0],/Blank webgpu/)
  const failed=capturePages(primary,async page=>async()=>{
    page.emit('pageerror',Error('Broken WebGL2 image'))
    return image
  },true)
  await assert.rejects(failed.capture(entries[0]),/Broken WebGL2 image/)
})
