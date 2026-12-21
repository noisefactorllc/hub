// Hub owns the shader inputs. Noisemaker supplies the compiler and runtime.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {existsSync,readFileSync,readdirSync,statSync} from 'node:fs'
import {join} from 'node:path'
import {guard,preparedInputs} from './guard.mjs'
import {intake,checkNamespaces} from './intake.mjs'

export const collections=['abstract','clouds','flows','fractals','materials','nano','retro','tiles','vj']
export const sha256=bytes=>createHash('sha256').update(bytes).digest('hex')
export const describe=(file,bytes)=>({file,bytes:bytes.length,sha256:sha256(bytes)})
export const json=value=>Buffer.from(JSON.stringify(value)+'\n')
const parse=file=>JSON.parse(readFileSync(file))
export function checkRequest(source,version,names) {
  checkNamespaces(names)
  assert(names.length && names.every(ns=>collections.includes(ns)),'Unexpected collection')
  assert.match(source,/^[0-9a-f]{40}$/)
  assert.match(version,/^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/)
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
  const {source,base,treeId}=preparedInputs(guard())
  const cwd='.build/engine'
  assert(!existsSync(cwd+'/dist'),'Expected an empty build destination')
  const ids=execFileSync('git',['ls-tree','--name-only','-r',source,'--','effects'],{encoding:'utf8'})
    .split('\n').filter(file=>file.endsWith('/definition.json')).map(file=>file.split('/').slice(1,3).join('/'))
  const run=(...args)=>execFileSync(process.execPath,args,{cwd,stdio:'inherit'})
  run('shaders/tests/test-harness.js','--structure-only','--backend','webgl2')
  run('shaders/tests/test_effect_help_params.mjs')
  run('shaders/tests/test_effect_strings.mjs')
  execFileSync(process.execPath,['scripts/verify-shader-parity-attestations.mjs'],{
    cwd,env:{...process.env,SHADER_PARITY_ALL:'1'},stdio:'inherit'
  })
  // Exercise the existing portable intake without publishing its temporary packages.
  process.env.TZ='UTC'
  const {entries}=await intake(cwd,'.',source,undefined,collections)
  assert.deepEqual(entries.map(e=>e.slug).sort(),ids.filter(id=>collections.includes(id.split('/')[0])).sort())
  run('scripts/bundle-effects.js','--effects-root','shaders/effects','--effects-tree',treeId,
    '--shared-root','shaders','--out','dist/effects')
  verifyBundle(cwd,ids)
  console.log('Verified Hub effects',source,'with compiler',base)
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
