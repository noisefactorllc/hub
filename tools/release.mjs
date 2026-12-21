import assert from 'node:assert/strict'
import {readFileSync,writeFileSync,existsSync} from 'node:fs'
import {join} from 'node:path'
import {buildRelease,json,nextVersion,verifyEvolution} from './release-build.mjs'

const out='cdn'
const request=JSON.parse(readFileSync('release.json'))
const {source,series,namespaces,intake,base}=request
assert(!existsSync(out),'Expected an empty build destination')
const previous=request.previous
async function readPrevious(path) {
  assert.match(previous,/^[a-f0-9]{40}$/)
  const response=await fetch('https://shaders.noisedeck.app/hub/'+previous+'/'+path,{redirect:'error'})
  assert(response.ok,'Unavailable previous release '+path)
  return response.json()
}
const history=previous?(await readPrevious('packages.json')).packages:[]
const versions=new Map(namespaces.map(id=>[id,nextVersion(history.filter(p=>p.id===id),series)]))
const {releases,standard,registry}=await buildRelease('.build/engine',source,versions,namespaces,out,intake,base)
for(const item of releases) {
  const prior=history.find(p=>p.id===item.id)
  const manifest=JSON.parse(readFileSync(join(out,item.base,item.manifest.file)))
  if(prior)verifyEvolution(await readPrevious(prior.base+prior.manifest.file),manifest)
  item.cover=request.covers?.[item.id] || manifest.members[0].id.split('/')[1]
  assert(manifest.members.some(e=>e.id===item.id+'/'+item.cover),'Unknown cover')
}
const library=standard.finish(releases)
writeFileSync(join(out,'packages.json'),json({packages:releases,library,registry}),{flag:'wx'})
