// Assemble the compiler outside either checkout. Effects and shared inputs come only from Hub.
import './guard.mjs'
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {mkdirSync,readFileSync,rmSync} from 'node:fs'

const engine=process.argv[2]
assert(engine,'Expected the Noisemaker compiler checkout')
const {base,source}=JSON.parse(readFileSync('release.json'))
const cwd='.build/engine'
function unpack(repo,revision,directory,paths) {
  const input=execFileSync('git',['-C',repo,'archive',revision,'--',...paths],{maxBuffer:128*2**20})
  execFileSync('tar',['-xf','-'],{cwd:directory,input})
}
rmSync(cwd,{recursive:true,force:true})
mkdirSync(cwd,{recursive:true})
unpack(engine,base,cwd,['scripts','shaders/src','shaders/scripts','shaders/tests/definition-schema.js','shaders/tests/fixtures/portable/catalog-baseline.json','demo/shaders/lib','vendor/shade-mcp/harness','share','package.json','package-lock.json','LICENSE'])
assert(readFileSync(cwd+'/LICENSE').equals(readFileSync('LICENSE')),'Engine license mismatch')
unpack('.',source,cwd+'/shaders',['effects','shared','tests/fixtures/portable/render-cases.json'])
execFileSync('npm',['ci','--ignore-scripts','--no-bin-links'],{cwd,stdio:'inherit'})
execFileSync(process.execPath,['scripts/migrate-portable-effects.mjs'],{cwd})
execFileSync(process.execPath,['shaders/scripts/generate-shader-manifest.mjs'],{cwd,stdio:'inherit'})
