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

export const collections=['abstract','clouds','flows','fractals','materials','nano','retro','scenery','tiles','vj']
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

export function checkRequest(source,version,names) {
  checkNamespaces(names)
  assert(names.length && names.every(ns=>collections.includes(ns)),'Unexpected collection')
  assert.match(source,/^[0-9a-f]{40}$/)
  if(!prereleaseVersion.test(version))assert.match(version,/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/)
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
  const version=inputs.version||nextVersion([],parse(cwd+'/package.json').version)
  await buildGallery(cwd,source,base,version,entries,assets)
  console.log('Verified Hub effects',source,'with compiler',base)
}

const toModule=file=>import(pathToFileURL(file))
const save=(file,bytes)=>{
  mkdirSync(dirname(file),{recursive:true})
  writeFileSync(file,bytes,{flag:'wx'})
}
const fields=(id,d)=>({id,...(d.paramAliases?{paramAliases:d.paramAliases}:{})})

async function buildGallery(engine,source,engineCommit,version,entries,assets) {
  checkRequest(source,version,collections)
  const out='cdn'
  assert(!existsSync(out),'Expected an empty gallery destination')
  const root=resolve(engine)
  const license=readFileSync(join(root,'LICENSE'))
  const effects=join(root,'shaders/effects')
  const catalog=parse(join(effects,'manifest.json'))
  const {extractEffectNamesFromDsl,camelToSpaceCase}=await toModule(join(root,'demo/shaders/lib/demo-ui.js'))
  const ids=[...assets.keys()].sort()
  const covers={
    abstract:'colorDrift',clouds:'ashTraverse',flows:'filamentColumn',fractals:'axialDrift',
    materials:'abaloneLip',nano:'carbonUnderstory',retro:'afterTheGrid',scenery:'lavenderHills',tiles:'copperCross',vj:'chromaticHarp'
  }
  const library=await buildLibrary(engine,source,ids,out)
  const bindings=new Map(entries.map(e=>[e.slug,e]))
  const registry=describe('effects/manifest.json',json(catalog))
  save(join(out,registry.file),json(catalog))
  save(join(out,'LICENSE'),license)
  const releases=[]
  for (const namespace of collections) {
    const base='assets/packages/'+namespace+'/'+version+'/'
    const dir=join(out,base)
    const members=[],deps=new Map()
    function add(file,bytes) {
      const path=join(dir,file)
      save(path,bytes)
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
  save(join(out,app,'preview.js'),script)
  const preview=describe(app+'preview.js',script)
  const packages=releases.map(release=>({...release,preview}))
  save(join(out,'packages.json'),json({packages,library:library.finish(packages),registry}))
}

// Packages have independent histories. The first version on a new line starts at patch zero.
export function nextVersion(history,series) {
  assert.match(series,/^(0|[1-9]\d*)\.(0|[1-9]\d*)$/)
  if (!history.length)return series+'.0'
  const [major,minor,patch]=history.at(-1).version.split('.').map(Number)
  const [nextMajor,nextMinor]=series.split('.').map(Number)
  assert(nextMajor>major || nextMajor===major && nextMinor>=minor,'Version regression')
  return series+'.'+(nextMajor===major && nextMinor===minor?patch+1:0)
}

// Exact preservation is automatic. A changed program requires a new major line
// until the publisher can prove visual compatibility by replay on both backends.
export function verifyEvolution(previous,current) {
  if(!previous || previous.version.split('.')[0]!==current.version.split('.')[0])return
  const entries=new Map(current.members.map(e=>[e.id,e]))
  for(const old of previous.members) {
    const member=entries.get(old.id)
    assert(member && member.sha256===old.sha256,old.id+' needs visual compatibility review or a new major')
    assert.deepEqual(member.paramAliases,old.paramAliases,old.id+' aliases changed')
    assert.deepEqual(member.dependencies,old.dependencies,old.id+' dependencies changed')
  }
  for(const old of previous.dependencies) {
    assert.deepEqual(current.dependencies.find(d=>d.id===old.id),old,'Changed pinned dependency')
  }
  if(previous.version.split('.')[1]===current.version.split('.')[1]) {
    assert.equal(previous.members.length,current.members.length,'New exports require a minor version')
  }
}
