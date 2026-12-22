// The workflow checks out a clean compiler separately from Hub. Only that
// disposable checkout receives the Hub suites and the candidate source binding.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {existsSync,readFileSync,realpathSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {guard,verifyReleaseSource} from './guard.mjs'

const git=(cwd,...args)=>execFileSync('git',['--no-replace-objects',...args],{cwd,encoding:'utf8',maxBuffer:32*2**20}).trimEnd()
const {base,source,release}=guard()
const engine=resolve('engine')
const head=git('.','rev-parse','HEAD')
assert.equal(head,process.env.GITHUB_SHA,'Check out the requested Hub revision')
assert.equal(git('.','rev-parse','HEAD:shaders'),source)
assert.equal(git('.','write-tree'),git('.','rev-parse','HEAD^{tree}'))
assert.equal(realpathSync(engine),engine)
assert.equal(git(engine,'rev-parse','--show-toplevel'),engine)
assert.equal(git(engine,'rev-parse','HEAD'),base)
assert.equal(git(engine,'status','--porcelain'),'')
assert.equal(git(engine,'rev-parse','--is-shallow-repository'),'false')
assert.equal(realpathSync(process.env.NOISEMAKER_HUB_REPO),realpathSync('.'))
const binding=resolve(engine,'hub.json')
const pin=JSON.parse(readFileSync(binding))
if(release)verifyReleaseSource(pin,source)
else writeFileSync(binding,JSON.stringify({commit:head})+'\n')

const suites=git('.','ls-tree','-r','--name-only',head,'--','shaders/tests','scripts','test')
  .split('\n').filter(file=>file.startsWith('shaders/tests/')||file.startsWith('scripts/')||file.endsWith('.test.js'))
assert(suites.includes('shaders/tests/test_effect_orientation.mjs'))
for(const file of suites)assert(!existsSync(resolve(engine,file)),'Duplicate harness input: '+file)
const archive=execFileSync('git',['--no-replace-objects','archive',head,'--',...suites],{maxBuffer:128*2**20})
execFileSync('tar',['-xf','-'],{cwd:engine,input:archive})
const photo='shaders/tests/fixtures/wide-gamut/display-p3-photo.png'
assert.equal(git(engine,'hash-object',photo),'2f38cf5675d7f3d9a466671c82a888df2d385c76')
execFileSync(process.execPath,['scripts/prepare-hub-effects.mjs'],{cwd:engine,stdio:'inherit'})
console.log('Verified Hub suites at',head,'with engine',base)
