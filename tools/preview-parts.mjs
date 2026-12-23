import assert from 'node:assert/strict'
import {mkdir,readFile,readdir,writeFile} from 'node:fs/promises'
import {join} from 'node:path'
import {json,sha256} from './release-build.mjs'

// Positions are local to a package and follow the order in its manifest.
export function capturePlan(releases,args) {
  const selected=[...args]
  let part=1,total=1
  if(selected.at(-1)?.includes('/')) {
    const fraction=selected.pop()
    assert(selected.length===1 && /^[1-9]\d*\/[1-9]\d*$/.test(fraction),'Expected PACKAGE K/N')
    const [k,n]=fraction.split('/').map(Number)
    part=k
    total=n
    assert(Number.isSafeInteger(total) && part<=total,'Invalid preview part')
  }
  for(const id of selected)assert(releases.some(p=>p.id===id),'Unknown package '+id)
  return {packages:releases.filter(p=>!selected.length||selected.includes(p.id)),
    includes:index=>index%total===part-1}
}

// The catalog digest covers every dependency as well as the preview client.
export async function previewParts(parts,index) {
  if(!parts)return []
  let folders
  try {folders=await readdir(parts,{withFileTypes:true})}
  catch(e) {if(e.code==='ENOENT')return [];throw e}
  const expected=sha256(index)
  const roots=[]
  for(const dir of folders) {
    if(!dir.isDirectory())continue
    const root=join(parts,dir.name)
    try {
      if((await readFile(join(root,'packages.sha256'),'utf8')).trim()===expected) {
        roots.push(root)
        continue
      }
    } catch(e) {if(e.code!=='ENOENT')throw e}
    console.log('Ignoring previews for a different or missing catalog',dir.name)
  }
  return roots
}

// A lost device can report errors after its render call has returned.
// Keep the listeners on the page that owns the device, including during close.
export function capturePages(primary,prepare,prerelease,warn=console.warn) {
  const sessions=new Map()
  const discard=async backend=>{
    const session=sessions.get(backend)
    sessions.delete(backend)
    if(session && session.page!==primary)await session.page.close().catch(()=>{})
  }
  async function render(entry,backend) {
    let session=sessions.get(backend)
    try {
      if(!session) {
        const page=backend==='webgl2'?primary:await primary.context().browser().newPage({viewport:primary.viewportSize()})
        const errors=[]
        page.on('pageerror',error=>errors.push(error.message))
        page.on('console',message=>{if(message.type()==='error')errors.push(message.text().slice(0,400))})
        session={page,errors}
        sessions.set(backend,session)
        session.render=await prepare(page,backend)
      }
      const image=await session.render(entry)
      assert.deepEqual(session.errors,[],entry.id+' '+session.errors.join(' '))
      return image
    } catch(error) {
      await discard(backend)
      throw Error(entry.id+' '+backend+' '+error.message.slice(0,600)+' '+(session?.errors.join(' ').slice(0,360)||''))
    }
  }
  return {
    capture:entry=>capturePreview(entry,backend=>render(entry,backend),prerelease,warn),
    async close() {
      const gpu=sessions.get('webgpu')
      await discard('webgpu')
      assert.deepEqual(sessions.get('webgl2')?.errors||[],[])
      if(gpu?.errors.length) {
        if(!prerelease)assert.deepEqual(gpu.errors,[])
        warn('::warning::Late webgpu error: '+gpu.errors.join(' ').replace(/[\r\n]+/g,' ').slice(0,600))
      }
    }
  }
}

// Restore the required WebGPU result after the 2.0.0 release.
export async function capturePreview(entry,render,prerelease,warn=console.warn) {
  const image=await render('webgl2')
  assert.ok(image?.length,'Missing webgl2 preview for '+entry.id)
  try {
    await render('webgpu')
    return {image,backends:['webgl2','webgpu']}
  } catch(error) {
    if(!prerelease)throw error
    const webgpuError=String(error.message||error).replace(/[\r\n]+/g,' ').slice(0,600)
    warn('::warning::'+entry.id+' webgpu: '+webgpuError.replaceAll('%','%25'))
    return {image,backends:['webgl2'],webgpuError}
  }
}

export async function captureMembers({release,entries,includes,parts=[],root='cdn'},capture) {
  const output=join(root,release.base)
  await mkdir(join(output,'previews'),{recursive:true})
  const receipt=join(output,'previews.json')
  const completed=new Map(),results=[]
  for(const folder of [...parts,root]) {
    const base=join(folder,release.base)
    try {
      const frames=JSON.parse(await readFile(join(base,'previews.json')))
      if(Array.isArray(frames))for(const frame of frames) {
        if(typeof frame?.file==='string')completed.set(frame.file,{frame,base})
      }
    } catch(e) {if(e.code!=='ENOENT' && !(e instanceof SyntaxError))throw e}
  }
  for(const [i,entry] of entries.entries()) {
    if(!includes(i))continue
    const file='previews/'+(release.id==='library'?entry.id.replace('/','-'):entry.id.split('/')[1])+'.webp'
    const dest=join(output,file)
    const saved=completed.get(file)
    if(saved && saved.frame.zip===entry.sha256 && saved.frame.client===release.preview.sha256 &&
      Array.isArray(saved.frame.backends) && saved.frame.backends.length===2 && saved.frame.backends[0]==='webgl2' && saved.frame.backends[1]==='webgpu') {
      try {
        const bytes=await readFile(join(saved.base,file))
        if(saved.frame.sha256===sha256(bytes) && bytes.toString('ascii',8,12)==='WEBP'){
          if(saved.base!==output)await writeFile(dest,bytes)
          results.push(saved.frame)
          continue
        }
      } catch(e) {if(e.code!=='ENOENT')throw e}
    }
    const {image,backends,webgpuError}=await capture(entry)
    const bytes=Buffer.from(image)
    await writeFile(dest,bytes)
    results.push({file,sha256:sha256(bytes),zip:entry.sha256,client:release.preview.sha256,backends,webgpuError})
    await writeFile(receipt,json(results))
    if(results.length%25===0)console.log(release.id,results.length,new Date().toISOString())
  }
  // Even a complete cache can arrive in a different order from the manifest.
  await writeFile(receipt,json(results))
}
