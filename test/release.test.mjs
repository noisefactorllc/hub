import assert from 'node:assert/strict'
import test from 'node:test'
import {existsSync,readFileSync,readdirSync} from 'node:fs'
import {publishedReader,checkRequest,collections,sha256,nextVersion,verifyEvolution} from '../tools/release-build.mjs'
import {verified} from '../public/js/packages.js'

test('the gallery accepts the exact paired prerelease version',()=>{
  const source='a'.repeat(40)
  checkRequest(source,'2.0.0-pre.28',collections)
  for(const version of ['2.0.0-pre.01','2.0.0-pre','2.x','latest']) {
    assert.throws(()=>checkRequest(source,version,collections))
  }
})

test('published downloads share a bounded retry for cached misses only',async()=>{
  const bytes=Buffer.from('package')
  let clock=0
  const calls=[]
  let status
  const read=publishedReader('https://example.invalid/',{
    now:()=>clock,
    wait:async ms=>{clock+=ms},
    request:async (url,{redirect,signal})=>{
      assert.equal(redirect,'error')
      assert.ok(signal instanceof AbortSignal)
      calls.push([url.pathname,clock])
      if(url.pathname==='/index')return new Response(bytes,{status:clock<60000?404:200})
      if(status instanceof Error)throw status
      return new Response(bytes,{status})
    }
  })
  for(status of [403,429,500,200,new Error('wrong response')]) {
    const previous=calls.length
    await assert.rejects(read('wrong',Buffer.from('different')),/wrong/)
    assert.equal(calls.length,previous+1)
    assert.equal(clock,0)
  }
  assert.deepEqual(await read('index',bytes),bytes)
  assert.ok(clock>=60000 && clock<90000)
  status=404
  await assert.rejects(read('missing',bytes),/missing/)
  assert.ok(calls.at(-1)[1]>60000 && clock<=90000)
  const count=calls.length
  await assert.rejects(read('another',bytes),/another/)
  assert.equal(calls.length,count+1)
})

if(existsSync('cdn/packages.json')) {
  const read=file=>readFileSync('cdn/'+file)
  const {packages,library}=JSON.parse(read('packages.json'))
  const request={source:library.source,base:library.engine,namespaces:collections}

  test('a reviewed source must identify its exact namespace selection and version',()=>{
    checkRequest(request.source,'2.0.0',request.namespaces)
    for(const names of [[],['user'],['clouds','clouds'],['other'],['../clouds']]) {
      assert.throws(()=>checkRequest(request.source,'2.0.0',names))
    }
    assert.throws(()=>checkRequest('2.x','2.0.0',['clouds']))
    assert.throws(()=>checkRequest(request.source,'latest',['clouds']))
    assert.deepEqual(packages.filter(p=>p.source===request.source).map(p=>p.id),request.namespaces)
  })

  test('collection archives contain their declared shared shaders byte for byte',async()=>{
    const {fileMapFromZip}=await import('../.build/engine/shaders/src/portable/package.js')
    const checked=new Set()
    for(const p of packages) {
      const {members}=JSON.parse(read(p.base+p.manifest.file))
      for(const entry of members) {
        const def=JSON.parse(readFileSync('shaders/effects/'+entry.id+'/definition.json'))
        if(!def.includes?.length)continue
        const {diagnostics,files}=await fileMapFromZip(read(p.base+entry.file))
        assert.deepEqual(diagnostics,[],entry.id)
        for(const file of def.includes) {
          assert(readFileSync('shaders/'+file).equals(files.get(file)),entry.id+' '+file)
        }
        checked.add(entry.id)
      }
    }
    assert(checked.has('scenery/alpineTarn'))
  })

  test('package downloads, names, dependencies, aliases and dual-render receipts stay bound',()=>{
    const seen=new Set()
    const verify=(base,item)=>{
      const bytes=read(base+item.file)
      assert.equal(bytes.length,item.bytes)
      assert.equal(sha256(bytes),item.sha256,item.file)
      return bytes
    }
    for(const p of packages) {
      checkRequest(p.source,p.version,[p.id])
      assert.equal(p.base,'assets/packages/'+p.id+'/'+p.version+'/')
      assert(!seen.has(p.base))
      seen.add(p.base)
      assert.equal(p.preview.file,'assets/preview/'+p.source+'/preview.js')
      verify('',p.preview)
      assert(!Object.hasOwn(p,'archive'))
      const m=JSON.parse(verify(p.base,p.manifest))
      assert.equal(m.package,p.id)
      assert.equal(m.source.tree,p.source)
      assert.equal(m.source.effectSources,'effects/')
      assert.equal(m.source.upstream,'https://github.com/noisefactorllc/hub')
      assert.equal(m.version,p.version)
      assert.equal(m.engine.commit,request.base)
      assert.equal(m.license,'MIT')
      assert(m.members.length && m.publisher && m.members.some(e=>e.id===p.id+'/'+p.cover))
      const stills=JSON.parse(read(p.base+'previews.json'))
      assert.equal(stills.length,m.members.length)
      assert.equal(readdirSync('cdn/'+p.base+'previews').length,m.members.length)
      const dependencies=new Set(m.dependencies.map(d=>d.id))
      for(const d of m.dependencies) {
        assert.equal(d.base,library.base)
        verify(d.base,d)
      }
      const names=new Set()
      for(const [i,entry] of m.members.entries()) {
        assert.equal(entry.id.split('/')[0],p.id)
        assert(!names.has(entry.id.toLowerCase()))
        names.add(entry.id.toLowerCase())
        assert(entry.description && entry.name)
        assert.equal(entry.file,'effects/'+entry.id.split('/')[1]+'.zip')
        verify(p.base,entry)
        for(const dep of entry.dependencies)assert(dependencies.has(dep),dep)
        const img=stills[i]
        assert.deepEqual(img.backends,['webgl2','webgpu'])
        assert.equal(img.zip,entry.sha256)
        assert.equal(img.client,p.preview.sha256)
        assert.equal(img.file,'previews/'+entry.id.split('/')[1]+'.webp')
        const frame=read(p.base+img.file)
        assert.equal(frame.toString('ascii',8,12),'WEBP')
        assert.equal(sha256(frame),img.sha256)
      }
    }
  })
}

test('client rejects a substituted member or a length mismatch',async()=>{
  const url='data:text/plain,hello'
  const asset={bytes:5,sha256:sha256('hello')}
  assert.equal((await verified(asset,url)).length,5)
  await assert.rejects(verified({...asset,sha256:sha256('other')},url),/Integrity/)
  await assert.rejects(verified({...asset,bytes:4},url),/Integrity/)
})

test('patch versions advance independently and do not change the existing effect bindings',()=>{
  const member={id:'vj/example',sha256:'original',dependencies:[]}
  const old={version:'2.0.0',members:[member],dependencies:[]}
  assert.equal(nextVersion([],'2.0'),'2.0.0')
  assert.equal(nextVersion([old],'2.0'),'2.0.1')
  assert.equal(nextVersion([old],'2.1'),'2.1.0')
  assert.throws(()=>nextVersion([{version:'2.2.0'}],'2.1'),/regression/)
  const addition={...old,members:[member,{...member,id:'vj/new'}]}
  assert.throws(()=>verifyEvolution(old,addition),/minor version/)
  verifyEvolution(old,{...addition,version:'2.1.0'})
  assert.throws(()=>verifyEvolution(old,{...old,members:[{...member,sha256:'changed'}]}),/visual/)
  assert.throws(()=>verifyEvolution(old,{...old,members:[{...member,paramAliases:{a:'b'}}]}),/aliases/)
})
