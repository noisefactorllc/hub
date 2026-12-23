import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {pathToFileURL} from 'node:url'

const git=(...args)=>execFileSync('git',['--no-replace-objects',...args],{encoding:'utf8',maxBuffer:8*2**20}).trim()
const allowed=[
  /^(?:\.github\/workflows\/[\w-]+\.yml|\.gitignore|LICENSE|package\.json|engine\.json|release\.json)$/,
  /^scripts\/record-portable-performance-reference\.mjs$/,
  /^(?:test|tools)\/[\w.-]+\.(?:mjs|js)$/,
  /^public\/(?:js\/(?:app|library|packages)\.js|index\.html|css\/site\.css)$/,
  /^shaders\/shared\/[\w.-]+\.(?:glsl|wgsl)$/,
  /^shaders\/tests\/(?:helpers\/)?[\w-]+\.(?:js|mjs)$/,
  /^shaders\/tests\/pin-(?:cases|baselines)\/[\w.-]+\.json$/,
  /^shaders\/tests\/fixtures\/(?:portable|w25|wide-gamut)\/(?:[\w-]+\/)*[\w.-]+\.json$/,
  /^shaders\/effects\/(?:strings\.\w+\.json|HELP_TEMPLATE\.md)$/,
  /^shaders\/effects\/\w+\/\w+\/(?:definition\.json|parity-(?:case|attestation|near)\.json|help\.md|(?:glsl|wgsl)\/[\w.-]+\.(?:glsl|wgsl|frag|vert))$/
]

export const prereleaseVersion=/^2\.(0|[1-9]\d*)\.(0|[1-9]\d*)-pre\.(0|[1-9]\d*)$/

export function guard() {
  const paths=new Set()
  for(const row of git('ls-files','--stage','-z').split('\0').filter(Boolean)) {
    const path=row.slice(row.indexOf('\t')+1)
    const mode=path==='shaders/tests/run_scene_composition_playwright.mjs'?'100755':'100644'
    assert(row.startsWith(mode+' ')&&/^\d+ [a-f0-9]{40} 0\t/.test(row)&&allowed.some(pattern=>pattern.test(path)),'Expected regular Hub source: '+path)
    paths.add(path)
  }
  assert.equal(git('diff','--name-only','--','shaders','scripts','test','LICENSE','engine.json','release.json'),'','Dirty Hub inputs')
  const engine=JSON.parse(git('show',':engine.json'))
  assert.deepEqual(Object.keys(engine),['commit'])
  assert.match(engine.commit,/^[a-f0-9]{40}$/)
  const result={release:paths.has('release.json'),base:engine.commit}
  if([...paths].some(path=>path.startsWith('shaders/'))) {
    assert.equal(git('ls-files','--others','-z','--','shaders'),'','Untracked shader inputs')
    const definitions=[...paths].filter(path=>path.endsWith('/definition.json')&&path.startsWith('shaders/effects/'))
    assert(definitions.length,'Missing effect definitions')
    for(const path of definitions) {
      for(const file of ['parity-case.json','parity-attestation.json']) {
        assert(paths.has(path.replace('definition.json',file)),path+' missing '+file)
      }
    }
    result.source=git('write-tree','--prefix=shaders/')
  }
  if(result.release) {
    assert(result.source,'Missing release sources')
    const request=JSON.parse(git('show',':release.json'))
    assert.deepEqual(Object.keys(request).sort(),['engine','version'])
    assert.equal(request.engine,result.base,'Release engine mismatch')
    assert.match(request.version,prereleaseVersion)
    result.version=request.version
  }
  return result
}

export function verifyReleaseSource(pin,source) {
  assert.deepEqual(Object.keys(pin),['commit'])
  assert.match(pin.commit,/^[a-f0-9]{40}$/)
  git('merge-base','--is-ancestor',pin.commit,'HEAD')
  assert.equal(git('rev-parse','--verify',pin.commit+':shaders'),source,'Release catalog differs from the engine pin')
}

export function preparedInputs({base,source}) {
  assert(source,'No Hub effects to build')
  const prepared=JSON.parse(readFileSync('.build/engine/inputs.json'))
  assert.equal(prepared.base,base,'Stale compiler')
  assert.equal(prepared.source,source,'Stale Hub inputs')
  assert.match(prepared.treeId,/^[a-f0-9]{40}$/)
  return prepared
}

if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  for(const [key,value] of Object.entries(guard()))console.log(key+'='+value)
}
