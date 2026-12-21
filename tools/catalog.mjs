// Build the standard library from the same 2.x catalog as the reviewed collections.
import assert from 'node:assert/strict'
import {readFileSync,writeFileSync,utimesSync,mkdirSync,mkdtempSync,rmSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {tmpdir} from 'node:os'
import {json,describe} from './release-build.mjs'

export async function buildLibrary(engine,source,collectionIds,out) {
  const root=resolve(engine)
  const read=path=>readFileSync(join(root,path))
  const load=file=>import(pathToFileURL(join(root,file)))
  const {packageEntries,zipEntries}=await load('scripts/package-portable.mjs')
  const {UIController,camelToSpaceCase,extractEffectNamesFromDsl}=await load('demo/shaders/lib/demo-ui.js')
  const {fileMapFromZip,loadPortablePackage,instantiatePortableEffect,normalizePortableDefinition}=await load('shaders/src/index.js')
  const {CATALOG_CONTEXT}=await load('shaders/src/portable/instantiate.js')
  const full=JSON.parse(read('shaders/effects/manifest.json'))
  const ids=new Set(collectionIds)
  const catalog=Object.fromEntries(Object.entries(full).filter(([id])=>!ids.has(id)))
  const ui=new UIController({manifest:catalog})
  const members=[]
  const base='assets/library/'+source+'/'
  const save=(file,bytes)=>{
    const dest=join(out,base,file)
    mkdirSync(dirname(dest),{recursive:true})
    writeFileSync(dest,bytes,{flag:'wx'})
    return describe(file,bytes)
  }
  const license=read('LICENSE')
  const mesh=save('share/meshes/torus.obj',read('share/meshes/torus.obj'))
  const temp=mkdtempSync(join(tmpdir(),'hub-library-'))
  try {
    for(const [id,metadata] of Object.entries(catalog)) {
      const [namespace,name]=id.split('/')
      const files=packageEntries(join(root,'shaders/effects',id)).filter(([k])=>
        k==='definition.json'||/^(glsl|wgsl|shared)\//.test(k))
      const paths=[...files,['LICENSE',join(root,'LICENSE')]].map(([file,path])=>{
        const copy=join(temp,id,file)
        mkdirSync(dirname(copy),{recursive:true})
        let content=readFileSync(path)
        if(file==='definition.json') {
          const def=JSON.parse(content)
          if(def.namespace===undefined)content=json({...def,namespace})
        }
        writeFileSync(copy,content,{flag:'wx'})
        utimesSync(copy,315532800,315532800)
        return [file,copy]
      })
      const bytes=zipEntries(paths)
      const packed=await fileMapFromZip(bytes)
      assert.deepEqual(packed.diagnostics,[],id)
      const data=loadPortablePackage(packed.files)
      assert.deepEqual(data.diagnostics,[],id)
      const normalized=normalizePortableDefinition(data.definition,{loadedShaders:false})
      assert.deepEqual(normalized.diagnostics,[],id)
      data.definition=normalized.definition
      const {paramAliases}=JSON.parse(read('shaders/effects/'+id+'/definition.json'))
      if(paramAliases)data.definition.paramAliases=paramAliases
      const instance=instantiatePortableEffect(data,{registrationContext:CATALOG_CONTEXT})
      assert.equal(instance.namespace+'/'+instance.func,id)
      const effect={namespace,name,instance}
      ui.initParameterValues(effect)
      const dsl=ui.buildDslSource(effect).replace('solid()','solid(color: #ff6533)')
      const needed=extractEffectNamesFromDsl(dsl,catalog).map(e=>e.effectId)
      assert(needed.includes(id)&&needed.every(key=>Object.hasOwn(catalog,key)),id)
      members.push({id,name:instance.name,namespace:camelToSpaceCase(namespace),description:metadata.description,
        tags:metadata.tags||[],dsl,dependencies:[...new Set(needed.filter(key=>key!==id))],
        ...(paramAliases?{paramAliases}:{}),...save('effects/'+id+'.zip',bytes)})
    }
  } finally {rmSync(temp,{recursive:true,force:true})}
  assert.deepEqual([...ids,...members.map(m=>m.id)].sort(),Object.keys(full).sort())
  return {base, members:new Map(members.map(entry=>[entry.id,entry])), finish(releases) {
    const first=releases[0]
    const sample=first.base+'previews/'+first.cover+'.webp'
    const record={sample,package:'library',version:'2.x',license:'MIT',publisher:'Noise Factor LLC',
      source:{tree:source,upstream:'https://github.com/noisefactorllc/hub'},engine:{line:'2.x',commit:first.engine},members,dependencies:[],mesh}
    return {id:record.package,version:record.version,base,source,engine:first.engine,preview:first.preview,
      manifest:save('manifest.json',json(record))}
  }}
}
