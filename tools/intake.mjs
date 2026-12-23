// Read committed inputs as data. Only the trusted engine supplies executable tools.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {mkdirSync,mkdtempSync,readFileSync,realpathSync,rmSync,utimesSync,writeFileSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {dirname,join,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {guard,preparedInputs} from './guard.mjs'

const git=(cwd,...args)=>execFileSync('git',['--no-replace-objects',...args],{cwd,maxBuffer:8*2**20})
const head=cwd=>git(cwd,'rev-parse','--verify','HEAD^{commit}').toString().trim()
const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
const license='e502d1baf14c5fde7a7476f8a860665352d31d26f75b7a6977943606c8b51259'
const catalogLicense='43a6f2220dbf51b83fdaf43cfa520e34fac2d64669b3403211bcb62f546afe7c'

export function checkNamespaces(namespaces) {
  assert(Array.isArray(namespaces),'Invalid namespaces')
  assert.equal(new Set(namespaces).size,namespaces.length,'Duplicate namespace')
  for(const ns of namespaces)assert(typeof ns==='string' && /^[a-z][a-z0-9]*$/.test(ns) && ns!=='user' && ns!=='swap','Invalid namespace')
}

export function sourceFiles(listing,namespaces=[]) {
  const catalog=namespaces.length>0
  const rows=listing.split('\0').slice(0,-1)
  assert(rows.length,'Missing effects')
  const files=[],found=new Set()
  let total=0
  for(const row of rows) {
    const match=catalog
      ? /^100644 blob ([a-f0-9]{40}) +(\d+)\teffects\/([a-z][a-z0-9]*\/[a-z][A-Za-z0-9]*)\/(definition\.json|glsl\/\w+\.glsl|wgsl\/\w+\.wgsl|parity-(?:attestation|case|near)\.json)$/.exec(row)
      : /^100644 blob ([a-f0-9]{40}) +(\d+)\teffects\/([a-z][a-z0-9-]*)\/(LICENSE|definition\.json|glsl\/\w+\.glsl|wgsl\/\w+\.wgsl)$/.exec(row)
    assert(match,'Unexpected entry under effects')
    const [,oid,size,slug,name]=match
    if(catalog) {
      const namespace=slug.split('/')[0]
      assert(namespaces.includes(namespace),'Unrequested namespace')
      if(name.startsWith('parity-'))continue
      found.add(namespace)
    }
    total+=Number(size)
    assert(+size>0 && +size<=2**20 && total<=64*2**20,'Input size')
    files.push({oid,size:Number(size),slug,name})
  }
  assert.deepEqual(found,new Set(namespaces),'Missing namespace')
  return files
}

export function checkEffect(slug,files,licenseBytes,definition,names,catalog=false) {
  assert.equal(sha(licenseBytes),catalog?catalogLicense:license,slug+' MIT license')
  const {func,passes,defaultProgram}=definition
  assert(typeof func==='string' && /^[a-z][A-Za-z0-9]*$/.test(func) && defaultProgram?.trim(),slug)
  if(catalog)assert.equal(definition.namespace+'/'+func,slug,'Catalog identity')
  const key=(catalog?slug:func).toLowerCase()
  assert(!names.has(key),'Duplicate '+func)
  names.add(key)
  const expected=new Set(['definition.json','LICENSE'])
  for(const {program} of passes) for(const lang of ['glsl','wgsl']) expected.add(lang+'/'+program+'.'+lang)
  assert.deepEqual(files,expected,slug)
  return func
}

// ZIPs omit the catalog-only alias map. Require that resolving the source binding
// restores the original declaration, including its DSL and camera requirements.
export function checkCatalogBinding(entry,original,archive) {
  const restored={...archive}
  if(entry.paramAliases)restored.paramAliases=entry.paramAliases
  assert.equal(entry.func,archive.func,'Catalog function')
  assert.equal(entry.slug,archive.namespace+'/'+archive.func,'Catalog identity')
  assert.deepEqual(restored,original,entry.slug)
}

export async function intake(engine,source,sourceSha,inspect,namespaces=[]) {
  assert.match(sourceSha,/^[a-f0-9]{40}$/)
  const catalog=namespaces.length>0
  const inputs=guard()
  const engineSha=inputs.base
  if(catalog) {
    assert.equal(realpathSync(source),realpathSync('.'),'Catalog requires the Hub checkout')
    assert.equal(realpathSync(engine),realpathSync('.build/engine'),'Unexpected compiler')
    assert.equal(sourceSha,preparedInputs(inputs).source,'Unexpected Hub shader tree')
  } else {
    assert.equal(git(source,'rev-parse',sourceSha+'^{commit}').toString().trim(),sourceSha)
    assert.equal(head(engine),engineSha,'Unexpected tooling commit')
    assert(!git(engine,'status','--porcelain','--','scripts','shaders/src').length,'Dirty tooling')
  }
  const tools=pathToFileURL(resolve(engine,'scripts')+'/')
  const {packageEntries,packagePortable}=await import(new URL('package-portable.mjs',tools))
  const {validatePortable}=await import(new URL('validate-portable.mjs',tools))
  const effects=new Map(),names=new Set(),entries=[]
  checkNamespaces(namespaces)
  let readDefinitionJson,rootLicense,fileMapFromZip
  if(catalog) {
    // Only our own catalog may use its reserved namespaces and compatibility aliases.
    rootLicense=git(source,'show',':LICENSE')
    assert.equal(sha(rootLicense),catalogLicense,'Catalog MIT license')
    readDefinitionJson=(await import(new URL('lib/portable-catalog.mjs',tools))).readDefinitionJson
    fileMapFromZip=(await import(new URL('../shaders/src/portable/package.js',tools))).fileMapFromZip
  }
  const roots=catalog?namespaces.map(ns=>'effects/'+ns):['effects']
  const blobs=sourceFiles(git(source,'ls-tree','-rzl',sourceSha,'--',...roots).toString(),namespaces)
  const data=execFileSync('git',['--no-replace-objects','cat-file','--batch'],{
    cwd:source,input:blobs.map(b=>b.oid+'\n').join(''),maxBuffer:blobs.reduce((n,b)=>n+b.size+80,0)
  })
  const temp=mkdtempSync(join(tmpdir(),'hub-'))
  try {
    let pos=0
    for(const {oid,size,slug,name} of blobs) {
      const header=oid+' blob '+size+'\n'
      assert.equal(data.toString('ascii',pos,pos+header.length),header)
      pos+=header.length
      const bytes=data.subarray(pos,pos+size)
      pos+=size
      assert.equal(data[pos++],10)
      new TextDecoder('utf8',{fatal:true}).decode(bytes)
      assert(!bytes.includes(0),slug)
      if(!effects.has(slug)) effects.set(slug,new Set())
      const files=effects.get(slug)
      assert(!files.has(name),slug+' duplicate file')
      files.add(name)
      const file=join(temp,slug,name)
      mkdirSync(dirname(file),{recursive:true})
      writeFileSync(file,bytes,{flag:'wx'})
      // The Portable packager records the input timestamp in each ZIP entry.
      utimesSync(file,315532800,315532800)
    }
    for(const [slug,files] of effects) {
      const dir=join(temp,slug),zip=dir+'.zip'
      const original=JSON.parse(readFileSync(join(dir,'definition.json')))
      let definition=original
      if(catalog) {
        const loaded=readDefinitionJson(dir,{catalog:true})
        assert.deepEqual(loaded.diagnostics,[],slug)
        definition=loaded.definition
        const file=join(dir,'LICENSE')
        writeFileSync(file,rootLicense,{flag:'wx'})
        utimesSync(file,315532800,315532800)
        files.add('LICENSE')
      }
      const func=checkEffect(slug,files,readFileSync(join(dir,'LICENSE')),definition,names,catalog)
      // Staging is outside the catalog, so the packager cannot add shared files there.
      if(catalog && original.includes?.length) {
        const paths=new Map(packageEntries(join(engine,'shaders/effects',slug)))
        for(const name of original.includes) {
          assert(name.startsWith('shared/') && paths.has(name),slug+' missing '+name)
          const file=join(dir,name)
          mkdirSync(dirname(file),{recursive:true})
          writeFileSync(file,readFileSync(paths.get(name)),{flag:'wx'})
          utimesSync(file,315532800,315532800)
        }
      }
      packagePortable(dir,zip)
      for(const backend of ['webgl2','webgpu']) {
        const errors=await validatePortable(zip,{backend})
        if(errors.length) throw Error(slug+' '+backend+' '+JSON.stringify(errors))
      }
      const bytes=readFileSync(zip)
      const entry={slug,func,sha256:sha(bytes)}
      if(catalog) {
        const packed=await fileMapFromZip(bytes)
        assert.deepEqual(packed.diagnostics,[],slug)
        if(definition.paramAliases)entry.paramAliases=definition.paramAliases
        checkCatalogBinding(entry,original,JSON.parse(new TextDecoder().decode(packed.files.get('definition.json'))))
      }
      entries.push(entry)
      if(inspect)await inspect(slug,bytes)
    }
    return {engineSha,sourceSha,entries}
  } finally {
    rmSync(temp,{recursive:true,force:true})
  }
}

if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const [engine,source,requested,...namespaces]=process.argv.slice(2)
  assert(engine && source && requested,'Usage: node tools/intake.mjs NOISEMAKER_2_X SOURCE SHA [NAMESPACE ...]')
  if(!namespaces.length)assert.equal(head(source),requested,'Unexpected checkout')
  process.env.TZ='UTC'
  const result=await intake(engine,source,requested,undefined,namespaces)
  console.log(result.entries.length+' packages validated for WebGL 2 and WebGPU from '+result.sourceSha)
  console.log('Tooling '+result.engineSha)
  console.log('Candidate manifest SHA-256 '+sha(JSON.stringify(result.entries)))
  for(const entry of result.entries)console.log(entry.sha256,entry.slug)
}
