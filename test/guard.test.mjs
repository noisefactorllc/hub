import assert from 'node:assert/strict'
import {execFileSync,spawnSync} from 'node:child_process'
import {mkdirSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {dirname,join,resolve} from 'node:path'
import test from 'node:test'
import {verifyReleaseSource} from '../tools/guard.mjs'
import {verifyBundle} from '../tools/release-build.mjs'

function directory(t) {
  const cwd=mkdtempSync(join(tmpdir(),'hub-test-'))
  t.after(()=>rmSync(cwd,{recursive:true,force:true}))
  return cwd
}

function inputs(t) {
  const cwd=directory(t)
  const git=(...args)=>execFileSync('git',args,{cwd,encoding:'utf8'}).trim()
  git('init','-q','-b','main')
  function put(path,data,track=true) {
    mkdirSync(dirname(join(cwd,path)),{recursive:true})
    writeFileSync(join(cwd,path),JSON.stringify(data))
    if(track)git('add','--',path)
  }
  const base='a'.repeat(40)
  put('engine.json',{commit:base})
  const guard=()=>{
    const {status,stdout,stderr}=spawnSync(process.execPath,[resolve('tools/guard.mjs')],{cwd,encoding:'utf8'})
    if(status!==0)throw Error(stderr)
    return Object.fromEntries(stdout.trim().split('\n').map(line=>line.split('=')))
  }
  function effects() {
    for(const file of ['definition','parity-case','parity-attestation'])put('shaders/effects/demo/a/'+file+'.json',{})
    return git('write-tree','--prefix=shaders/')
  }
  return {base,put,guard,effects}
}

test('a tracked shader tree runs the gates without dispatching a release',t=>{
  const {base,put,guard,effects}=inputs(t)
  put('release.json',{invalid:true},false)
  assert.deepEqual(guard(),{base,release:'false'})
  const source=effects()
  assert.deepEqual(guard(),{base,source,release:'false'})
  const workflow=readFileSync('.github/workflows/deploy.yml','utf8').split('  trigger-scaffold-release:')[1]
  assert.match(workflow,/needs: \[test, contracts, checks, render, effects, gpu-linux, gpu-pragma-p3, gpu-prerelease-w25, gpu-bundles\]/)
  assert.match(workflow,/if: github.ref == 'refs\/heads\/main' && needs.test.outputs.release == 'true'/)
  put('shaders/effects/demo/a/definition.json',{changed:true},false)
  assert.throws(guard,/Dirty Hub inputs/)
})

test('downstream receives just the effect and shared shader push range',()=>{
  const workflow=readFileSync('.github/workflows/downstream.yml','utf8')
  assert.match(workflow,/push:\n    branches: \[main\]/)
  assert.deepEqual([...workflow.matchAll(/^      - '([^']+)'$/gm)].map(match=>match[1]),
    ['shaders/effects/**','shaders/shared/**','!**.md'])
  for(const [field,value] of Object.entries({repo:'repository',ref:'ref',before:'event.before',after:'event.after',forced:'event.forced'})) {
    assert(workflow.includes('client_payload['+field+']=${{ github.'+value+' }}'))
  }
  assert.match(workflow,/event_type=push/)
  assert.doesNotMatch(workflow,/workflow_dispatch|workflow run|release\.json/)
})

test('release requires the tracked compiler, source tree and exact prerelease identity',t=>{
  const {base,put,guard,effects}=inputs(t)
  const version='2.0.0-pre.28'
  const valid={engine:base,version}
  put('release.json',valid)
  assert.throws(guard,/Missing release sources/)
  const source=effects()
  assert.deepEqual(guard(),{base,source,version,release:'true'})
  for(const invalid of [{source},{engine:'b'.repeat(40)},{version:'2.0.0'},{version:'2.0.0-pre.01'},{version:'v'+version}]) {
    put('release.json',{...valid,...invalid})
    assert.throws(guard)
  }
})

test('a release must use the exact shader tree consumed by the named engine',()=>{
  const git=(...args)=>execFileSync('git',args,{encoding:'utf8'}).trim()
  const pin={commit:git('rev-parse','HEAD')}
  const source=git('rev-parse','HEAD:shaders')
  verifyReleaseSource(pin,source)
  assert.throws(()=>verifyReleaseSource(pin,'0'.repeat(40)),/differs from the engine pin/)
  for(const bad of [{},{...pin,version:'extra'},{commit:'main'},{commit:pin.commit+'\n'}]) {
    assert.throws(()=>verifyReleaseSource(bad,source))
  }
})

test('incomplete parity inputs and unapproved file paths fail the source guard',t=>{
  const {guard,put,effects}=inputs(t)
  put('shaders/effects/demo/a/definition.json',{})
  assert.throws(guard,/missing parity-case/)
  effects()
  put('shaders/effects/demo/a/extra.json',{},false)
  assert.throws(guard,/Untracked shader inputs/)
  put('shaders/effects/demo/a/extra.json',{})
  assert.throws(guard,/Expected regular Hub source/)
})

test('the effects bundle contains only the exact modules, strings and stripped manifest',t=>{
  const root=directory(t)
  const src=join(root,'shaders/effects'),out=join(root,'dist/effects')
  mkdirSync(src,{recursive:true})
  mkdirSync(join(out,'demo'),{recursive:true})
  const verify=()=>verifyBundle(root,['demo/a'])
  for(const path of [src,out])writeFileSync(join(path,'strings.en.json'),'{}')
  writeFileSync(join(src,'manifest.json'),JSON.stringify({'demo/a':{includes:['hash']}}))
  writeFileSync(join(out,'manifest.json'),JSON.stringify({'demo/a':{}}))
  assert.throws(verify,/inventory/)
  writeFileSync(join(out,'demo/a.js'),'export default {}')
  verify()
  writeFileSync(join(out,'manifest.json'),readFileSync(join(src,'manifest.json')))
  assert.throws(verify,/Bundle manifest differs/)
  writeFileSync(join(out,'manifest.json'),JSON.stringify({'demo/a':{}}))
  writeFileSync(join(out,'extra.js'),'export default {}')
  assert.throws(verify,/inventory/)
})
