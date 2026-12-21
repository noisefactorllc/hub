import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'

const git=(...args)=>execFileSync('git',args,{encoding:'utf8',maxBuffer:8*2**20}).trim()
const allowed=[
  /^(?:\.github\/workflows\/[\w-]+\.yml|\.gitignore|LICENSE|package\.json|release\.json)$/,
  /^(?:test|tools)\/[\w.-]+\.(?:mjs|js)$/,
  /^public\/(?:app\.js|library\.js|packages\.js|index\.html|site\.css)$/,
  /^shaders\/shared\/[\w.-]+\.(?:glsl|wgsl)$/,
  /^shaders\/tests\/fixtures\/portable\/render-cases\.json$/,
  /^shaders\/effects\/(?:strings\.\w+\.json|HELP_TEMPLATE\.md)$/,
  /^shaders\/effects\/\w+\/\w+\/(?:definition\.json|parity-(?:case|attestation|near)\.json|help\.md|(?:glsl|wgsl)\/[\w.-]+\.(?:glsl|wgsl|frag|vert))$/
]
const paths=new Set()
for(const row of git('ls-files','--stage','-z').split('\0').filter(Boolean)) {
  const path=row.slice(row.indexOf('\t')+1)
  paths.add(path)
  assert(row.startsWith('100644 ')&&allowed.some(pattern=>pattern.test(path)),'Expected regular Hub source: '+path)
}

export const hasRelease=paths.has('release.json')
assert.equal(hasRelease,[...paths].some(path=>path.startsWith('shaders/')),'Incomplete Hub release')
console.log('release='+hasRelease)
if(hasRelease) {
  const {source,base,series}=JSON.parse(readFileSync('release.json'))
  assert.match(series,/^2\.(0|[1-9]\d*)$/)
  assert.match(source,/^[a-f0-9]{40}$/)
  assert.match(base,/^[a-f0-9]{40}$/)
  assert.equal(git('write-tree','--prefix=shaders/'),source,'Unreviewed shader tree')
  assert.equal(git('diff','--name-only','--','shaders','LICENSE','release.json'),'','Dirty release inputs')
  console.log('base='+base)
  console.log('source='+source)
}
