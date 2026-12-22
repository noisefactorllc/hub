// Verify the actual downloads, and the exact selective load path.
import assert from 'node:assert/strict'
import {existsSync,readFileSync,readdirSync} from 'node:fs'
import {resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {sha256} from './release-build.mjs'
const [engine,origin]=process.argv.slice(2)
assert(engine,'Provide the matching engine tree')
const {fileMapFromZip,loadPortablePackage}=await import(pathToFileURL(resolve(engine,'shaders/src/portable/package.js')))
const local=file=>readFileSync('cdn/'+file)
let fetched=0
async function read(file,asset) {
  const reference=local(file)
  let bytes=reference
  if(origin) {
    const response=await fetch(new URL(file,origin),{redirect:'error',signal:AbortSignal.timeout(30000)})
    assert.equal(response.status,200,file)
    bytes=Buffer.from(await response.arrayBuffer())
    assert.equal(sha256(bytes),sha256(reference),file)
    fetched++
  }
  if(asset) {
    assert.equal(bytes.length,asset.bytes,file)
    assert.equal(sha256(bytes),asset.sha256,file)
  }
  return bytes
}
const {packages,library,registry}=JSON.parse(await read('packages.json'))
const inputs=JSON.parse(readFileSync(resolve(engine,'inputs.json')))
const request=existsSync('release.json')?JSON.parse(readFileSync('release.json')):null
if(request)assert.equal(request.engine,inputs.base)
const catalog=JSON.parse(await read(registry.file,registry))
assert.deepEqual(catalog,JSON.parse(readFileSync(resolve(engine,'shaders/effects/manifest.json'))))
const members=new Map(),zips=new Set()
await read('LICENSE')
await read(library.preview.file,library.preview)
for (const release of [library,...packages]) {
  const {base,manifest,preview}=release
  assert.equal(release.source,inputs.source)
  assert.equal(release.engine,inputs.base)
  if(request && release!==library)assert.equal(release.version,request.version)
  assert.deepEqual(preview,library.preview)
  const record=JSON.parse(await read(base+manifest.file,manifest))
  assert.equal(record.package,release.id)
  assert.equal(record.version,release.version)
  assert.equal(record.engine.commit,inputs.base)
  assert.equal(record.engine.line,'2.x')
  assert.equal(record.source.tree,library.source)
  if(record.mesh)await read(base+record.mesh.file,record.mesh)
  const stills=JSON.parse(await read(base+'previews.json'))
  const bindings=new Map(record.dependencies.map(d=>[d.id,d]))
  for(const dependency of bindings.values()) {
    const standard=members.get(dependency.id)
    assert(standard && dependency.base===library.base,dependency.id)
    for(const key of ['file','bytes','sha256','paramAliases'])assert.deepEqual(standard[key],dependency[key])
  }
  assert.equal(stills.length,record.members.length)
  const pending=record.members.map((entry,i)=>[entry,stills[i]])
  await Promise.all(Array.from({length:6},async()=>{
    while(pending.length) {
      const [entry,frame]=pending.pop()
      assert(!members.has(entry.id)&&!zips.has(entry.sha256),entry.id)
      members.set(entry.id,entry)
      zips.add(entry.sha256)
      for(const dep of entry.dependencies)assert(release===library?Object.hasOwn(catalog,dep):bindings.has(dep),dep)
      const unpacked=await fileMapFromZip(await read(base+entry.file,entry))
      assert.deepEqual(unpacked.diagnostics,[],entry.id)
      for(const backend of ['webgl2','webgpu']) {
        const data=loadPortablePackage(unpacked.files,{backend})
        assert.deepEqual(data.diagnostics,[],entry.id)
        assert.equal(data.definition.namespace+'/'+data.definition.func,entry.id)
      }
      assert.equal(frame.zip,entry.sha256)
      assert.equal(frame.client,preview.sha256)
      assert.equal(sha256(await read(base+frame.file)),frame.sha256,entry.id)
    }
  }))
  console.log(release.id,record.version,manifest.sha256)
}
assert.deepEqual([...members.keys()].sort(),Object.keys(catalog).sort())
const stored=readdirSync('cdn',{recursive:true}).filter(file=>file.endsWith('.zip'))
assert.equal(stored.length,members.size,'Expected one portable package per effect')
console.log('Verified',members.size,'effects and their dependency closures.',fetched,'live files fetched.')
