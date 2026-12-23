// Resolve the deployed revision once, including when the user changes effects.
let root
export async function assetRoot() {
  if(location.hostname!=='hub.noisemaker.graphics')return location.origin+'/'
  return root??=readAsset('/deployment-meta.json').then(bytes=>{
    const {git_hash}=JSON.parse(new TextDecoder().decode(bytes))
    if(!/^[a-f0-9]{40}$/.test(git_hash))throw Error('Invalid Hub revision')
    return 'https://shaders.noisedeck.app/hub/'+git_hash+'/'
  })
}
export async function readAsset(url) {
  const response=await fetch(url)
  if(!response.ok)throw Error('Unable to load '+url)
  return new Uint8Array(await response.arrayBuffer())
}
export async function verified(asset,url) {
  const bytes=await readAsset(url)
  const digest=new Uint8Array(await crypto.subtle.digest('SHA-256',bytes))
  const hex=Array.from(digest,b=>b.toString(16).padStart(2,'0')).join('')
  if(bytes.length!==asset.bytes || hex!==asset.sha256)throw Error('Integrity check failed for '+url)
  return bytes
}
export async function openPackage(release) {
  const origin=await assetRoot()
  const base=new URL(release.base,origin)
  const data=await verified(release.manifest,new URL(release.manifest.file,base))
  const manifest=JSON.parse(new TextDecoder().decode(data))
  if(manifest.package!==release.id || manifest.version!==release.version ||
    manifest.source.tree!==release.source || manifest.engine.line!=='2.x' || manifest.engine.commit!==release.engine)throw Error('Wrong package revision')
  for(const dep of manifest.dependencies) {
    if(dep.base!=='assets/library/'+release.source+'/' || dep.file!=='effects/'+dep.id+'.zip')throw Error('Wrong dependency source')
  }
  const files=new Map([...manifest.members,...manifest.dependencies].map(member=>[member.id,member]))
  const app=new URL(release.preview.file,origin)
  if(release.preview.file!=='assets/preview/'+release.source+'/preview.js' || !app.href.startsWith(origin) || !/^[a-f0-9]{40}$/.test(release.source)) {
    throw Error('Untrusted preview client')
  }
  // Only import the reviewed site module. Package ZIPs supply data exclusively.
  let module
  const client=()=>module??=verified(release.preview,app).then(async bytes=>{
    const url=URL.createObjectURL(new Blob([bytes],{type:'text/javascript'}))
    try {return await import(url)} finally {URL.revokeObjectURL(url)}
  })
  const cache=new Map()
  const resolveMember=async id=>{
    if(cache.has(id))return cache.get(id)
    const entry=files.get(id)
    if(!entry)throw Error('Undeclared dependency '+id)
    const bytes=await verified(entry,new URL(entry.file,entry.base?new URL(entry.base,origin):base))
    const data=await (await client()).decode(bytes,entry)
    cache.set(id,data)
    return data
  }
  async function createPreview(canvas,gpu=false) {
    const library=release.id==='library'
    const preview=await (await client()).createPreview(canvas,origin.slice(0,-1),resolveMember,gpu)
    if(!library)return preview
    const {renderer,compile}=preview
    return {...preview,async compile(dsl) {
      const ids=await compile(dsl)
      if(ids.includes('render/meshLoader')) {
        const mesh=await renderer.loadOBJFromURL(new URL(manifest.mesh.file,base).href)
        if(!mesh.success)throw Error(mesh.error)
      }
      for(const {textureId} of renderer.getMediaSteps()) {
        const image=new Image()
        image.crossOrigin='anonymous'
        image.src=new URL(manifest.sample,origin).href
        await image.decode()
        await renderer.updateTextureFromSource(textureId,image,{flipY:false})
      }
      if(ids.includes('synth/roll')) {
        const midi=renderer.setMidiState()
        Object.values(midi.channels).forEach((channel,i)=>channel.noteOn(43+i*5%31,70+i*3))
      }
      if(ids.includes('synth/scope') || ids.includes('synth/spectrum')) {
        const audio=renderer.setAudioState()
        for(let i=0;i<audio.waveform.length;i++)audio.waveform[i]=.5+.3*Math.sin(i/4)+.11*Math.sin(i/1.8)
        for(let i=0;i<audio.spectrum.length;i++)audio.spectrum[i]=Math.abs(Math.cos(i/9)*Math.sin(i/5.5))*(1-i/audio.spectrum.length)
      }
      return ids
    }}
  }
  return {release,base,manifest,resolveMember,createPreview}
}
