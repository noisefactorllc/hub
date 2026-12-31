// Hub owns the shader inputs. Noisemaker supplies the compiler and runtime.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {existsSync,readFileSync,readdirSync,statSync,writeFileSync,mkdirSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {pathToFileURL} from 'node:url'
import {setTimeout as delay} from 'node:timers/promises'
import {buildLibrary} from './catalog.mjs'
import {guard,preparedInputs,prereleaseVersion} from './guard.mjs'
import {intake,checkNamespaces} from './intake.mjs'

export const collections=['abstract','clouds','flows','fractals','materials','nano','retro','scenery','tiles','vj','wacky']
export const sha256=bytes=>createHash('sha256').update(bytes).digest('hex')
export const describe=(file,bytes)=>({file,bytes:bytes.length,sha256:sha256(bytes)})
export const json=value=>Buffer.from(JSON.stringify(value)+'\n')
const parse=file=>JSON.parse(readFileSync(file))
// A cached miss can outlive the upload. Share one retry window across all
// readers. A published response must match the local file on the first try.
export function publishedReader(origin,{request=fetch,now=()=>performance.now(),wait=delay}={}) {
  const until=now()+90000
  return async (file,reference)=>{
    const url=new URL(file,origin)
    let timeout=30000
    for(;;) {
      const response=await request(url,{redirect:'error',signal:AbortSignal.timeout(timeout)})
      if(response.status===404 && until-now()>5000) {
        await response.body?.cancel()
        await wait(5000)
        timeout=Math.min(30000,Math.floor(until-now()))
        if(timeout>0)continue
      }
      assert.equal(response.status,200,file)
      const bytes=Buffer.from(await response.arrayBuffer())
      assert.equal(sha256(bytes),sha256(reference),file)
      return bytes
    }
  }
}

const stableVersion=/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/

export function checkRequest(source,version,names) {
  checkNamespaces(names)
  assert(names.length && names.every(ns=>collections.includes(ns)),'Unexpected collection')
  assert.match(source,/^[0-9a-f]{40}$/)
  if(!prereleaseVersion.test(version))assert.match(version,stableVersion)
}

export function verifyBundle(engine,ids) {
  const effects=join(engine,'shaders/effects')
  const out=join(engine,'dist/effects')
  const catalog=parse(join(effects,'manifest.json'))
  assert.deepEqual(Object.keys(catalog).sort(),ids.slice().sort(),'Manifest differs from Hub definitions')
  for(const entry of Object.values(catalog))delete entry.includes
  assert.deepEqual(parse(join(out,'manifest.json')),catalog,'Bundle manifest differs')
  const locales=readdirSync(effects).filter(file=>/^strings\.\w+\.json$/.test(file))
  assert(locales.includes('strings.en.json'),'Missing strings')
  for(const file of locales)assert(readFileSync(join(effects,file)).equals(readFileSync(join(out,file))),file)
  const files=readdirSync(out,{recursive:true,withFileTypes:true}).filter(entry=>!entry.isDirectory()).map(entry=>{
    const path=join(entry.parentPath,entry.name)
    assert(entry.isFile()&&statSync(path).size>0,'Expected nonempty bundle file '+path)
    return path.slice(out.length+1)
  })
  assert.deepEqual(files.sort(),['manifest.json',...locales,...ids.map(id=>id+'.js')].sort(),'Unexpected bundle inventory')
}

export async function buildRelease() {
  const inputs=guard()
  const {source,base,treeId}=preparedInputs(inputs)
  const cwd='.build/engine'
  assert(!existsSync(cwd+'/dist'),'Expected an empty build destination')
  const ids=execFileSync('git',['ls-tree','--name-only','-r',source,'--','effects'],{encoding:'utf8'})
    .split('\n').filter(file=>file.endsWith('/definition.json')).map(file=>file.split('/').slice(1,3).join('/'))
  const run=(...args)=>execFileSync(process.execPath,args,{cwd,stdio:'inherit'})
  run('shaders/tests/test-harness.js','--structure-only','--backend','webgl2')
  const assets=new Map()
  process.env.TZ='UTC'
  const {entries}=await intake(cwd,'.',source,(id,bytes)=>assets.set(id,bytes),collections)
  assert.deepEqual(entries.map(e=>e.slug).sort(),ids.filter(id=>collections.includes(id.split('/')[0])).sort())
  run('scripts/bundle-effects.js','--effects-root','shaders/effects','--effects-tree',treeId,
    '--shared-root','shaders','--out','dist/effects')
  verifyBundle(cwd,ids)
  await buildGallery(cwd,source,base,inputs.version,entries,assets)
  console.log('Verified Hub effects',source,'with compiler',base)
}

const toModule=file=>import(pathToFileURL(file))
const save=(file,bytes)=>{
  mkdirSync(dirname(file),{recursive:true})
  writeFileSync(file,bytes,{flag:'wx'})
}
const fields=(id,d)=>({id,...(d.paramAliases?{paramAliases:d.paramAliases}:{})})

function* releaseHistory() {
  const git=(...args)=>execFileSync('git',['--no-replace-objects',...args],{encoding:'utf8'}).trim()
  const commits=git('log','--first-parent','--diff-filter=AM','--format=%H','HEAD~1','--','release.json')
  for(const commit of commits.split('\n').filter(Boolean)) {
    const {version}=JSON.parse(git('show',commit+':release.json'))
    yield {commit,version}
  }
}

export async function previousGallery(version,{history=releaseHistory,request=fetch}={}) {
  const records=new Map()
  if(version===undefined || prereleaseVersion.test(version))return records
  assert.match(version,stableVersion)
  for(const prior of history()) {
    if(prereleaseVersion.test(prior.version))continue
    assert.match(prior.version,stableVersion)
    assert.match(prior.commit,/^[0-9a-f]{40}$/)
    const origin='https://shaders.noisedeck.app/hub/'+prior.commit+'/'
    const get=file=>request(new URL(file,origin),{redirect:'error',signal:AbortSignal.timeout(30000)})
    const index=await get('packages.json')
    if(index.status===404) {
      await index.body?.cancel()
      console.log('Skipping unpublished gallery',prior.commit)
      continue
    }
    assert.equal(index.status,200,origin+'packages.json HTTP '+index.status)
    const {packages}=await index.json()
    assert.deepEqual(packages.map(p=>p.id).sort(),collections.slice().sort(),'Incomplete previous gallery')
    for(const {id,version,base,manifest} of packages) {
      assert.equal(version,prior.version)
      assert.equal(base,'assets/packages/'+id+'/'+version+'/')
      assert.equal(manifest.file,'manifest.json')
      const file=base+manifest.file
      const response=await get(file)
      assert.equal(response.status,200,file+' HTTP '+response.status)
      const bytes=Buffer.from(await response.arrayBuffer())
      assert.equal(bytes.length,manifest.bytes,file+' length')
      assert.equal(sha256(bytes),manifest.sha256,file+' sha256')
      const record=JSON.parse(bytes)
      assert.equal(record.package,id)
      assert.equal(record.version,version)
      records.set(id,record)
    }
    break
  }
  return records
}

async function buildGallery(engine,source,engineCommit,requested,entries,assets) {
  const version=requested||nextVersion([],parse(join(engine,'package.json')).version)
  checkRequest(source,version,collections)
  const out='cdn'
  assert(!existsSync(out),'Expected an empty gallery destination')
  const previous=await previousGallery(requested)
  // Keep stable gallery writes pending until every collection passes comparison.
  const pending=[]
  const write=previous.size?(path,bytes)=>pending.push([path,bytes]):save
  const root=resolve(engine)
  const license=readFileSync(join(root,'LICENSE'))
  const effects=join(root,'shaders/effects')
  const catalog=parse(join(effects,'manifest.json'))
  const {extractEffectNamesFromDsl,camelToSpaceCase}=await toModule(join(root,'demo/shaders/lib/demo-ui.js'))
  const ids=[...assets.keys()].sort()
  const covers={
    abstract:'colorDrift',clouds:'ashTraverse',flows:'filamentColumn',fractals:'axialDrift',
    materials:'abaloneLip',nano:'carbonUnderstory',retro:'afterTheGrid',scenery:'lavenderHills',tiles:'copperCross',vj:'chromaticHarp',
    wacky:'rainbowRun'
  }
  const library=await buildLibrary(engine,source,ids,out,write)
  const bindings=new Map(entries.map(e=>[e.slug,e]))
  const registry=describe('effects/manifest.json',json(catalog))
  write(join(out,registry.file),json(catalog))
  write(join(out,'LICENSE'),license)
  const releases=[]
  for (const namespace of collections) {
    const base='assets/packages/'+namespace+'/'+version+'/'
    const dir=join(out,base)
    const members=[],deps=new Map()
    function add(file,bytes) {
      const path=join(dir,file)
      write(path,bytes)
      return describe(file,bytes)
    }
    for (const id of ids.filter(key=>key.startsWith(namespace+'/'))) {
      const entry=bindings.get(id)
      const d=parse(join(effects,id,'definition.json'))
      const required=extractEffectNamesFromDsl(d.defaultProgram,catalog).map(e=>e.effectId)
      assert(required.includes(id),id+' missing from default program')
      const dependencies=[...new Set(required.filter(key=>key!==id))]
      for(const key of dependencies) {
        if(deps.has(key))continue
        const asset=library.members.get(key)
        assert(asset,'Missing standard library dependency '+key)
        const {file,sha256,bytes}=asset
        deps.set(key,{...fields(key,asset),base:library.base,file,sha256,bytes})
      }
      const bytes=assets.get(id)
      const asset=add('effects/'+entry.func+'.zip',bytes)
      assert.equal(asset.sha256,entry.sha256)
      assert.equal(entry.func,d.func)
      const {name,tags,description}=d
      assert(name && description && Array.isArray(tags),id)
      const parity=parse(join(effects,id,'parity-attestation.json'))
      members.push({...fields(id,entry),...asset,name,tags,description,dependencies,sourceHash:parity.sourceHash})
    }
    const record={
      package:namespace,namespace:camelToSpaceCase(namespace),version,
      publisher:'Noise Factor LLC',license:'MIT',
      source:{upstream:'https://github.com/noisefactorllc/hub',tree:source,effectSources:'effects/'},
      engine:{line:'2.x',commit:engineCommit},format:'noisemaker-portable-effect',formatVersion:2,
      dependencies:[...deps.values()],members
    }
    verifyEvolution(previous.get(namespace),record)
    const metadata=add('manifest.json',json(record))
    const cover=covers[namespace]
    assert(members.some(e=>e.id===namespace+'/'+cover),'Unknown cover for '+namespace)
    releases.push({id:namespace,version,base,source,engine:engineCommit,manifest:metadata,cover})
  }
  const app='assets/preview/'+source+'/'
  const {build}=await toModule(join(root,'node_modules/esbuild/lib/main.js'))
  const client=await build({
    stdin:{contents:readFileSync('tools/preview-client.js','utf8'),resolveDir:root},
    write:false,bundle:true,platform:'browser',format:'esm',target:'es2022',minify:true,legalComments:'none'
  })
  const script=client.outputFiles[0].contents
  write(join(out,app,'preview.js'),script)
  const preview=describe(app+'preview.js',script)
  const packages=releases.map(release=>({...release,preview}))
  write(join(out,'packages.json'),json({packages,library:library.finish(packages),registry}))
  for(const [path,bytes] of pending)save(path,bytes)
}

// Packages have independent histories. The first version on a new line starts at patch zero.
export function nextVersion(history,series) {
  assert.match(series,/^(0|[1-9]\d*)\.(0|[1-9]\d*)$/)
  if (!history.length)return series+'.0'
  const {version}=history.at(-1)
  const prerelease=prereleaseVersion.test(version)
  if(!prerelease)assert.match(version,stableVersion)
  const [major,minor,patch]=version.split('-')[0].split('.').map(Number)
  const [nextMajor,nextMinor]=series.split('.').map(Number)
  assert(nextMajor>major || nextMajor===major && nextMinor>=minor,'Version regression')
  return series+'.'+(nextMajor===major && nextMinor===minor?patch+(prerelease?0:1):0)
}

// Exact preservation is automatic. A changed program requires a new major line
// until the publisher can prove visual compatibility by replay on both backends.
export function verifyEvolution(previous,current) {
  if(!previous || prereleaseVersion.test(previous.version) || prereleaseVersion.test(current.version))return
  assert.match(previous.version,stableVersion)
  assert.match(current.version,stableVersion)
  const [major,minor,patch]=previous.version.split('.').map(Number)
  const [nextMajor,nextMinor,nextPatch]=current.version.split('.').map(Number)
  assert(nextMajor>major || nextMajor===major && (nextMinor>minor || nextMinor===minor && nextPatch>=patch),'Version regression')
  if(major!==nextMajor)return
  const entries=new Map(current.members.map(e=>[e.id,e]))
  for(const old of previous.members) {
    const member=entries.get(old.id)
    assert(member && member.sha256===old.sha256,old.id+' needs visual compatibility review or a new major')
    assert.deepEqual(member.paramAliases,old.paramAliases,old.id+' aliases changed')
    assert.deepEqual(member.dependencies,old.dependencies,old.id+' dependencies changed')
  }
  const pin=({base,...binding})=>binding
  for(const old of previous.dependencies) {
    const dependency=current.dependencies.find(d=>d.id===old.id)
    assert.deepEqual(dependency && pin(dependency),pin(old),'Changed pinned dependency')
  }
  if(minor===nextMinor) {
    assert.equal(previous.members.length,current.members.length,'New exports require a minor version')
  }
}
