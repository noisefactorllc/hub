// Hub owns the shader inputs. Noisemaker supplies the compiler and runtime.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {readFileSync,writeFileSync,utimesSync,mkdirSync} from 'node:fs'
import {join,dirname,resolve} from 'node:path'
import {buildLibrary} from './catalog.mjs'
import {pathToFileURL} from 'node:url'
import {intake,checkNamespaces} from './intake.mjs'

export const collections=['abstract','clouds','flows','fractals','materials','nano','retro','tiles','vj']
export const sha256=bytes=>createHash('sha256').update(bytes).digest('hex')
export const describe=(file,bytes)=>({file,bytes:bytes.length,sha256:sha256(bytes)})
export const json=value=>Buffer.from(JSON.stringify(value)+'\n')
const parse=file=>JSON.parse(readFileSync(file))
const toModule=file=>import(pathToFileURL(file))
const save=(file,bytes)=>{
  mkdirSync(dirname(file),{recursive:true})
  writeFileSync(file,bytes,{flag:'wx'})
  utimesSync(file,315532800,315532800)
}
const fields=(id,d)=>({id,...(d.paramAliases?{paramAliases:d.paramAliases}:{})})

export function checkRequest(source,version,names) {
  checkNamespaces(names)
  assert(names.length && names.every(ns=>collections.includes(ns)),'Unexpected collection')
  assert.match(source,/^[0-9a-f]{40}$/)
  assert.match(version,/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/)
}

export async function buildRelease(engine,source,versions,names,out,approval,publicBase) {
  process.env.TZ='UTC'
  for(const namespace of names)checkRequest(source,versions.get(namespace),names)
  const root=resolve(engine)
  assert.match(publicBase,/^[0-9a-f]{40}$/)
  const license=readFileSync(join(root,'LICENSE'))
  const effects=join(root,'shaders/effects')
  const catalog=parse(join(effects,'manifest.json'))
  const {extractEffectNamesFromDsl,camelToSpaceCase}=await toModule(join(root,'demo/shaders/lib/demo-ui.js'))
  const ids=Object.keys(catalog).filter(id=>names.includes(id.split('/')[0]))
  execFileSync(process.execPath,['scripts/verify-shader-parity-attestations.mjs'],{
    cwd:root,env:{...process.env,SHADER_PARITY_ALL:'1'},maxBuffer:8*2**20
  })
  const assets=new Map()
  const {entries}=await intake(root,'.',source,(id,bytes)=>assets.set(id,bytes),names)
  assert.equal(sha256(JSON.stringify(entries)),approval,'Intake differs from the reviewed source')
  console.log('Verified source members',source,assets.size,sha256(JSON.stringify(entries)))
  assert.deepEqual([...assets.keys()].sort(),ids.sort(),'Mismatched catalog exports')
  const library=await buildLibrary(engine,source,ids,out)
  const bindings=new Map(entries.map(e=>[e.slug,e]))
  const registry=describe('effects/manifest.json',json(catalog))
  save(join(out,registry.file),json(catalog))
  save(join(out,'LICENSE'),license)
  const releases=[]
  for (const namespace of names) {
    const version=versions.get(namespace)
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
        assert(['synth/gradient','synth/noise','render/pointsEmit','render/pointsBillboardRender'].includes(key),'Unpinned dependency '+key)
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
      engine:{line:'2.x',commit:publicBase},format:'noisemaker-portable-effect',formatVersion:2,
      dependencies:[...deps.values()],members
    }
    const metadata=add('manifest.json',json(record))
    releases.push({id:namespace,version,base,source,engine:publicBase,manifest:metadata})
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
  return {releases:releases.map(release=>({...release,preview})),standard:library,registry}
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
