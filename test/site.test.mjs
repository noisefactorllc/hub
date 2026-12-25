import test from 'node:test'
import assert from 'node:assert/strict'
import {readFile,readdir} from 'node:fs/promises'
import {sha256} from '../tools/release-build.mjs'
import {featured,packageRedirect,selectEffects,shaderSource} from '../public/js/library.js'
import {sourceFiles,checkEffect,checkCatalogBinding,checkNamespaces} from '../tools/intake.mjs'
import {existsSync} from 'node:fs'

test('the page loads scripts and styles from fresh addresses',async()=>{
  const html=await readFile('public/index.html','utf8')
  assert.doesNotMatch(html,/(?:src|href)=["']\/?(?:(?:app|packages|library)\.js|site\.css)["']/)
  for(const file of ['/js/app.js','/css/site.css']) {
    assert(html.includes('"'+file+'"'),file)
    assert(existsSync('public'+file),file)
  }
})

test('the 2.x notice precedes the header',async()=>{
  const html=await readFile('public/index.html','utf8')
  const start=html.indexOf('<div id="notice" role="note">')
  assert(start>0&&start<html.indexOf('<header>'))
  const text=html.slice(start,html.indexOf('</div>',start)).replace(/<[^>]*>/g,'').trim()
  assert.equal(text,"Unstable 2.x Prerelease: You're looking at Noisemaker 2.x. These effects and the underlying engine have not been finalized and are subject to change before release (ETA June 2027).")
})

const scenery={release:{id:'scenery',version:'2.0.0-pre.34'},entries:[
  {link:'packages/scenery/2.0.0-pre.34/dystopia'}
]}
const latest=new Map([['scenery',scenery]])

test('a retired collection link opens the current collection',()=>{
  assert.equal(packageRedirect('packages/scenery/2.0.0-pre.31',latest),'packages/scenery/2.0.0-pre.34')
})

test('a retired effect link keeps the same effect in the current collection',()=>{
  assert.equal(packageRedirect('packages/scenery/2.0.0-pre.31/dystopia',latest),scenery.entries[0].link)
})

test('a retired link to a removed effect falls back to its collection',()=>{
  assert.equal(packageRedirect('packages/scenery/2.0.0-pre.31/removed',latest),'packages/scenery/2.0.0-pre.34')
})

test('an unknown collection or malformed route remains an error',()=>{
  for(const hash of ['packages/unknown/2.0.0-pre.31','packages/scenery','packages/scenery/not-a-version',
    'packages/scenery/2.0.0-pre.31/dystopia/extra']) {
    assert.throws(()=>packageRedirect(hash,latest),/Unknown package/)
  }
})

if(existsSync('cdn/packages.json')) {
  const index=JSON.parse(await readFile('cdn/packages.json'))
  const read=path=>readFile('cdn/'+index.library.base+path)
  const library=JSON.parse(await read(index.library.manifest.file))
  const collections=await Promise.all(index.packages.map(async p=>{
    const record=JSON.parse(await readFile('cdn/'+p.base+p.manifest.file))
    return record.members.map(e=>({...e,namespace:record.namespace}))
  }))
  const entries=[...library.members,...collections.flat()]
  const ids=entries.map(e=>e.id)
  test('the complete 2.x library and collection bindings resolve exactly once',async()=>{
    assert.equal(library.engine.line,'2.x')
    assert.equal(library.source.tree,index.library.source)
    assert.equal(new Set(ids).size,entries.length)
    const registry=JSON.parse(await readFile('cdn/'+index.registry.file))
    assert.deepEqual(Object.keys(registry).sort(),[...ids].sort())
    const receipt=JSON.parse(await read('previews.json'))
    assert.equal(receipt.length,library.members.length)
    assert.equal((await readdir('cdn/'+index.library.base+'previews')).length,receipt.length)
    for(const id of featured)assert(ids.includes(id),id)
    for(const [i,e] of library.members.entries()) {
      assert(e.name&&e.namespace&&e.dsl.includes(e.id.split('/')[1]+'('),e.id)
      const frame=receipt[i]
      assert.equal(frame.file,'previews/'+e.id.replace('/','-')+'.webp')
      assert.equal(frame.zip,e.sha256)
      assert.equal(frame.client,index.library.preview.sha256)
      assert.deepEqual(frame.backends,['webgl2','webgpu'])
      assert.equal(sha256(await read(e.file)),e.sha256)
      assert.equal(sha256(await read(frame.file)),frame.sha256)
      for(const key of e.dependencies)assert(Object.hasOwn(registry,key),key)
    }
  })
  test('search, namespace and sort preserve canonical 2.x IDs',()=>{
    const search=(query='',namespace='',sort='featured')=>selectEffects(entries,query,namespace,sort).map(e=>e.id)
    assert.equal(search().length,entries.length)
    assert.deepEqual(search('  PERLIN   warpING ','synth'),['synth/perlin'])
    assert.deepEqual(search('synth/perlin','filter'),[])
    assert(search('kaleido').includes('filter/kaleido'))
    assert(search('composite').includes('mixer/composite'))
    assert(search('floodgates').includes('clouds/floodgates'))
    assert.deepEqual(search('nonexistent'),[])
    assert.deepEqual(search('','synth','alpha').reverse(),search('','synth','reverse'))
    assert.deepEqual(entries.map(e=>e.id),ids)
  })
}

test('source shows the requested language across all passes',()=>{
  const shaders={one:{glsl:'a(){}',wgsl:'fn a(){}'},two:{vertex:'v()',fragment:'f()'}}
  assert.match(shaderSource(shaders,'GLSL'),/a\(\).*v\(\).*f\(\)/s)
  assert.doesNotMatch(shaderSource(shaders,'GLSL'),/fn/)
  assert.match(shaderSource(shaders,'WGSL'),/fn a/)
  assert.equal(shaderSource({},'GLSL'),'')
})
test('read only ordinary bounded source inputs and require the reviewed license',()=>{
  const listing=(path,size=10,mode='100644')=>mode+' blob '+'a'.repeat(40)+' '+size+'\teffects/a/'+path+'\0'
  assert.equal(sourceFiles(listing('glsl/scene.glsl'))[0].slug,'a')
  for(const path of ['install.js','../script','glsl/foo.wgsl','glsl/main.glsl\n','definition.json.bak']) {
    assert.throws(()=>sourceFiles(listing(path)),/Unexpected/)
  }
  assert.throws(()=>sourceFiles(listing('LICENSE',4,'120000')),/Unexpected/)
  assert.throws(()=>sourceFiles(listing('LICENSE',2**21)),/Input size/)
  assert.throws(()=>checkEffect('scene',new Set(),'unknown',{},new Set()),/MIT license/)
})

test('shader intake bounds the collection and each file independently',()=>{
  const mib=2**20
  for(const namespaces of [[],['scenery']]) {
    const root=namespaces.length?'scenery/':''
    const row=(i,size)=>'100644 blob '+'a'.repeat(40)+' '+size+'\teffects/'+root+'scene'+i+'/glsl/world.glsl\0'
    const prefix=Array.from({length:63},(_,i)=>row(i,mib)).join('')
    assert.equal(sourceFiles(prefix+row(63,mib-1),namespaces).length,64)
    const full=prefix+row(63,mib)
    assert.equal(sourceFiles(full,namespaces).length,64)
    assert.throws(()=>sourceFiles(full+row(64,1),namespaces),/Input size/)
    assert.throws(()=>sourceFiles(row(0,mib+1),namespaces),/Input size/)
  }
})

test('catalog selection excludes scratch and reserved names, duplicates and path arguments',()=>{
  checkNamespaces(['vj','tiles','nano'])
  for(const selection of [['user'],['swap'],['vj','vj'],['VJ'],['../vj'],['vj/*'],[''],['vj','--all']]) {
    assert.throws(()=>checkNamespaces(selection))
  }
})

test('private catalog intake selects committed shader data under the original names',()=>{
  const row=(path,mode='100644')=>mode+' blob '+'c'.repeat(40)+' 16\teffects/'+path+'\0'
  const names=['clouds']
  const listing=row('clouds/ironSpire/definition.json')+
    row('clouds/ironSpire/glsl/main.glsl')+row('clouds/ironSpire/wgsl/main.wgsl')
  assert.deepEqual(sourceFiles(listing,names).map(f=>[f.slug,f.name]),[
    ['clouds/ironSpire','definition.json'],['clouds/ironSpire','glsl/main.glsl'],['clouds/ironSpire','wgsl/main.wgsl']
  ])
  assert.throws(()=>sourceFiles(listing))
  for(const path of ['user/foo/definition.json','clouds/ironSpire/definition.js','clouds/ironSpire/install.js','clouds/../definition.json','other/foo/definition.json']) {
    assert.throws(()=>sourceFiles(listing+row(path),names))
  }
  assert.throws(()=>sourceFiles(listing+row('clouds/ironSpire/glsl/other.glsl','120000'),names))
  assert.throws(()=>sourceFiles(listing,['clouds','vj']))
})

test('native submissions keep source identity, camera, aliases and the original program',()=>{
  const archive={namespace:'vj',func:'mirrorMoth',feature:'effects.spatialCamera',defaultProgram:'search vj\nmirrorMoth()'}
  const entry={slug:'vj/mirrorMoth',func:'mirrorMoth',paramAliases:{backdrop:'bgAlpha'}}
  const original={...archive,paramAliases:entry.paramAliases}
  checkCatalogBinding(entry,original,archive)
  for(const changed of [{namespace:'user'},{func:'vjMirrorMoth'},{feature:null},{defaultProgram:'search user\nvjMirrorMoth()'}]){
    assert.throws(()=>checkCatalogBinding(entry,original,{...archive,...changed}))
  }
  assert.throws(()=>checkCatalogBinding({slug:entry.slug,func:entry.func},original,archive))
  assert.throws(()=>checkCatalogBinding({...entry,slug:'user/mirrorMoth'},original,archive))
})
