// Export only tooling and harness inputs from the reviewed compiler.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {mkdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs'
import {guard,verifyReleaseSource} from './guard.mjs'

const engine=process.argv[2]
assert(engine,'Expected the Noisemaker compiler checkout')
const {base,source,release}=guard()
if(release) {
  const pin=execFileSync('git',['--no-replace-objects','-C',engine,'show',base+':hub.json'])
  verifyReleaseSource(JSON.parse(pin),source)
}
const cwd='.build/engine'
function unpack(repo,revision,directory,paths) {
  const input=execFileSync('git',['--no-replace-objects','-C',repo,'archive',revision,'--',...paths],{maxBuffer:128*2**20})
  execFileSync('tar',['-xf','-'],{cwd:directory,input})
}
const tools=[
  'package.json','package-lock.json','LICENSE','scripts','vendor/shade-mcp/harness','shaders/src','shaders/scripts','share',
  'shaders/tests/definition-schema.js','shaders/tests/blank.html','shaders/tests/test_portable_presented_canvas.mjs',
  'shaders/tests/portable-presented-canvas.js','shaders/tests/portable-presented-frames.mjs',
  'shaders/tests/portable-delivery-reference.mjs'
]
if(source)tools.push(
  'shaders/tests/frame-metrics.js',
  'shaders/tests/portable-presented-finite.js','shaders/tests/fixtures/portable/providers','demo/shaders/lib'
)
rmSync(cwd,{recursive:true,force:true})
mkdirSync(cwd,{recursive:true})
unpack(engine,base,cwd,tools)
assert.match(JSON.parse(readFileSync(cwd+'/package.json')).version,/^2\./,'Expected a 2.x engine')
assert(readFileSync(cwd+'/LICENSE').equals(readFileSync('LICENSE')),'Engine license mismatch')
execFileSync('npm',['ci','--ignore-scripts','--no-bin-links'],{cwd,stdio:'inherit'})
if(source) {
  unpack('.',source,cwd+'/shaders',['effects','shared','tests'])
  const {computeDirectoryGitTreeId,verifyEffectsTree}=await import('../.build/engine/scripts/lib/effects-tree.mjs')
  const effects=cwd+'/shaders/effects'
  const tracked=execFileSync('git',['write-tree','--prefix=shaders/effects/'],{encoding:'utf8'}).trim()
  verifyEffectsTree('shaders/effects',tracked)
  verifyEffectsTree(effects,tracked)
  execFileSync(process.execPath,['scripts/migrate-portable-effects.mjs'],{cwd,stdio:'inherit'})
  execFileSync(process.execPath,['shaders/scripts/generate-shader-manifest.mjs'],{cwd,stdio:'inherit'})
  // The engine keeps no copy of the shared light shaders. Its archive lacks their module.
  execFileSync(process.execPath,['shaders/scripts/generate-light-kernel.mjs'],{cwd,stdio:'inherit'})
  // Only the isolated build tree includes generated wrappers and manifest.
  const {treeId}=computeDirectoryGitTreeId(effects)
  writeFileSync(cwd+'/inputs.json',JSON.stringify({base,source,treeId}),{flag:'wx'})
}
