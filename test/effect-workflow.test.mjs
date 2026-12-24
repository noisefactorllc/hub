import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import test from 'node:test'
import {assertPresentedSource,catalogPartition,mergeCatalogPartitions} from '../shaders/tests/portable-presented-catalog.mjs'

const workflow=readFileSync('.github/workflows/deploy.yml','utf8')
const scripts=JSON.parse(readFileSync('package.json','utf8')).scripts
const job=name=>{
  const body=workflow.split('\n  '+name+':\n')[1]?.split(/\n  [a-z0-9-]+:\n/)[0]
  assert.ok(body,name)
  return body
}
const step=(jobName,name)=>{
  const entry=job(jobName).split(/\n {6}- /).find(s=>s.startsWith('name: '+name+'\n'))
  assert.ok(entry,name)
  return entry
}
const release="needs.test.outputs.release == 'true'"
const apple='noisemaker-gpu'
const linux='noisemaker-linux-gpu'
const base='${{ needs.test.outputs.base }}'

test('the source guard binds publication while the effect checks report independently',()=>{
  assert.doesNotMatch(workflow,/continue-on-error:/)
  const publish=job('trigger-scaffold-release')
  const gates=['contracts','checks','render','effects','gpu-linux','gpu-pragma-p3','gpu-prerelease-w25','gpu-bundles']
  assert.match(publish,/^    needs: test$/m)
  const source=job('test')
  assert.ok(source.includes('fetch-depth: 0'))
  assert.match(source,/node tools\/guard\.mjs >> "\$GITHUB_OUTPUT"/)
  assert.match(source,/compare\/\$BASE\.\.\.2\.x/)
  assert.match(source,/if: steps\.source\.outputs\.release == 'true'/)
  assert.ok(source.includes('contents/hub.json?ref=$BASE'))
  assert.ok(source.includes('verifyReleaseSource(JSON.parse(readFileSync(0)),process.env.SOURCE)'))
  assert.doesNotMatch(source,/npm test/)
  assert.match(job('tooling'),/^        run: npm test$/m)
  assert.doesNotMatch(job('tooling'),/^    needs:/m)
  assert.ok(publish.includes("if: github.ref == 'refs/heads/main' && "+release))
  assert.match(job('test'),/actions\/runs\/.*created_at \| fromdateiso8601/)
  for(const name of gates) {
    const body=job(name)
    if(name==='checks') {
      assert.match(body,/^    env: \*contract-env$/m)
      assert.match(body,/^    if: github\.ref == 'refs\/heads\/main'$/m)
      const anchors=[...job('contracts').matchAll(/^      - &([\w-]+)/gm)].map(m=>m[1])
      assert.ok(anchors.length>0)
      assert.deepEqual([...body.matchAll(/^      - \*([\w-]+)/gm)].map(m=>m[1]),anchors)
      continue
    }
    assert.ok(body.includes('ref: '+base+'\n          path: engine\n          fetch-depth: 0\n          persist-credentials: false'))
    assert.ok(body.includes('NOISEMAKER_SOURCE_SHA: '+base))
    assert.ok(body.includes('NOISEMAKER_RUN_CREATED_AT: ${{ needs.test.outputs.created_at }}'))
    assert.match(body,/run: node tools\/prepare-tests\.mjs/)
    if(['gpu-pragma-p3','gpu-prerelease-w25'].includes(name))assert.ok(body.includes("if: github.ref == 'refs/heads/main' && "+release))
    else assert.match(body,/^    if: github\.ref == 'refs\/heads\/main'$/m)
    if(name==='gpu-prerelease-w25') {
      assert.equal(body.match(/^ {8}if:/gm)?.length,4)
    } else if(name!=='gpu-bundles')assert.doesNotMatch(body,/^ {8}if:/m)
    if(['contracts','render'].includes(name))continue
    const group=['effects','gpu-bundles'].includes(name)?apple:linux
    assert.ok(body.includes('group: '+group+'\n      labels: ['+group+']'))
    if(group===linux)assert.match(body,/NOISEMAKER_TEST_GPU: nvidia/)
  }
})

test('build the clean engine before adding Hub suites and bundle the selected effects afterwards',()=>{
  for(const name of ['contracts','render','effects','gpu-linux','gpu-pragma-p3']) {
    const body=job(name)
    const install=body.indexOf('run: npm ci --ignore-scripts --no-bin-links\n')
    const core=body.indexOf('working-directory: engine\n        run: npm run bundle:shaders:engine\n')
    const prepare=body.indexOf('run: node tools/prepare-tests.mjs\n')
    const effects=body.indexOf('working-directory: engine\n        run: npm run bundle:effects\n')
    assert.ok(install>=0 && install<core && core<prepare && prepare<effects,name)
    assert.doesNotMatch(body.slice(prepare),/npm run bundle:shaders/)
  }
})

test('effect source, GPU, and release checks retain their original commands',()=>{
  const suites={
    checks:['parity-attestations','lang','runtime','portable'],
    render:['render:webgl2'],
    effects:['render:webgpu','visual','pins','portable:gpu','alpha','orientation','classic-effects','particles'],
    'gpu-linux':['landscape','pragma:gpu:push'],
    'gpu-pragma-p3':['pragma:gpu']
  }
  for(const [name,commands] of Object.entries(suites)) {
    const body=job(name)
    for(const suite of commands) {
      assert.ok(body.split('\n').includes('        run: npm run test:shaders:'+suite),suite)
      assert.ok(scripts['test:shaders:'+suite],suite)
    }
  }
  const checks=job('checks')
  assert.match(checks,/fail-fast: false/)
  assert.deepEqual([...checks.matchAll(/- \{suite: javascript, shard: (\d+)\}/g)].map(m=>m[1]),['0','1'])
  const js=step('checks','Run effect JavaScript tests')
  assert.ok(js.includes("if: matrix.suite == 'javascript'"))
  assert.ok(js.includes('NM_CHANGED_FILES: scripts/run-js-tests.js'))
  assert.ok(js.includes("NM_SHARD_COUNT: '2'"))
  assert.ok(js.includes("NM_SHARD_INDEX: ${{ matrix.shard }}"))
  assert.ok(js.includes('run: npm run test:js -- --skip-parity --skip-docs'))
  for(const suite of ['portable','source']) assert.ok(checks.includes('- {suite: '+suite+'}'))
  for(const suite of suites.checks) {
    const part=checks.split('      - name: ').find(block=>block.includes('run: npm run test:shaders:'+suite+'\n'))
    assert.ok(part.includes("if: matrix.suite == '"+(suite==='portable'?'portable':'source')+"'"),suite)
  }
  const probe='node shaders/tests/test-harness.js --effects synth/noise --backend webgl2'
  assert.ok(scripts['test:shaders:render:webgl2'].includes(probe))
  assert.ok(!workflow.includes(probe))
  assert.match(job('contracts'),/run: node --test shaders\/tests\/test_portable_bundle_compat\.mjs/)
  assert.match(job('effects'),/run: node tools\/release\.mjs/)
  const build=readFileSync('tools/release-build.mjs','utf8')
  assert.ok(build.includes("run('shaders/tests/test-harness.js'"))
  for(const file of ['test_effect_help_params.mjs','test_effect_strings.mjs']) {
    assert.ok(!build.includes(file))
    assert.ok(checks.includes('run: node shaders/tests/'+file))
  }
  assert.ok(!build.includes('verify-shader-parity-attestations.mjs'))
  assert.ok(scripts['test:shaders:parity-attestations'].includes('prepare-hub-effects.mjs --parity'))
  assert.ok(checks.includes("SHADER_PARITY_ALL: 'true'"))
  for(const name of ['effects','gpu-bundles']) {
    const group=name==='effects'?'hub-mac-effects':'hub-mac-bundles'
    assert.ok(job(name).includes('concurrency:'))
    assert.ok(job(name).includes("needs.test.outputs.release == 'true' && format('"+group+"-{0}', github.sha) || '"+group+"-push'"))
    assert.ok(job(name).includes('cancel-in-progress: false'))
  }
  assert.match(job('gpu-pragma-p3'),/timeout-minutes: 90\n/)
  assert.equal(scripts['test:shaders:pragma:gpu'],'cd engine && node shaders/tests/test_shaders_pragma_p3_render.mjs')
  assert.equal(scripts['test:shaders:pragma:gpu:push'],'npm run test:shaders:pragma:gpu -- --subset push')
  assert.match(job('gpu-prerelease-w25'),/timeout-minutes: 30\n/)
  const gate='gpu-prerelease-w25'
  const afterBrowser="if: ${{ !cancelled() && steps.browser.outcome == 'success' }}"
  assert.ok(step(gate,'Install Playwright browsers').includes('id: browser\n'))
  for(const suite of ['cell','shape']) {
    assert.ok(step(gate,'Verify synth/'+suite+' on both GPU backends').includes(afterBrowser))
  }
  const buildLoops=step(gate,'Build the effects for the loop probes')
  assert.ok(buildLoops.includes('id: loop_effects\n'))
  assert.ok(buildLoops.includes(afterBrowser))
  const loops=step(gate,'Verify W25 loop checks on both GPU backends')
  assert.ok(loops.includes("if: ${{ !cancelled() && steps.loop_effects.outcome == 'success' }}"))
  assert.ok(loops.includes('SHADE_EFFECTS_DIR: ${{ github.workspace }}/engine/dist/effects'))
  assert.match(job('gpu-prerelease-w25'),/working-directory: engine\n +run: npm run bundle:effects\n[\s\S]*run: node shaders\/tests\/test_w25_loop_check_render\.mjs/)
  for(const suite of ['noise_render','cell_render','shape_render','loop_check_render']) {
    assert.ok(job('gpu-prerelease-w25').includes('run: node shaders/tests/test_w25_'+suite+'.mjs\n'))
  }
  const simulation='node shaders/tests/test_simulation_reproducibility_render.mjs --backend webgl2'
  assert.ok(job('gpu-linux').includes('run: '+simulation))
  assert.ok(scripts['test:shaders:render'].includes(simulation))
  assert.doesNotMatch(scripts['test:shaders:render:webgl2'],/test_simulation_reproducibility_render/)
})

test('the bundle artifact reaches both backends and the release evidence gates',()=>{
  const bundles=job('gpu-bundles')
  assert.match(bundles,/needs: \[test, contracts, effects\]/)
  assert.match(bundles,/name: noisemaker-shaders/)
  assert.ok(step('gpu-bundles','Unpack the shader bundle').includes('id: bundles\n'))
  assert.ok(bundles.includes("timeout-minutes: ${{ "+release+" && 120 || 20 }}"))
  for(const backend of ['webgl2','webgpu']) {
    const command=step('gpu-bundles','Render the bundles on '+(backend==='webgl2'?'WebGL2':'WebGPU')+' against the pins')
    assert.ok(command.includes('run: node shaders/tests/test_portable_bundle_render.mjs --bundles "$RUNNER_TEMP/bundles" --backend '+backend))
    assert.doesNotMatch(command,/^ +if:/m)
  }
  const command=step('gpu-bundles','Check presented-frame bundle evidence')
  assert.ok(command.includes('run: node --test --test-concurrency=1 shaders/tests/test_portable_catalog_bundle_render.mjs'))
  assert.ok(command.includes('NOISEMAKER_BUNDLES: ${{ runner.temp }}/bundles'))
  assert.doesNotMatch(command,/^ +if:/m)
  assert.doesNotMatch(bundles,/test_portable_(full_catalog|delivery_matrix)|portable-evidence|portable-rendering-evidence/)
  const named='a'.repeat(40),head='b'.repeat(40)
  const dispatch={NOISEMAKER_SOURCE_SHA:named,GITHUB_SHA:head}
  assertPresentedSource(named,dispatch)
  assert.throws(()=>assertPresentedSource(head,dispatch),/same CI source/)
  assertPresentedSource(head,{GITHUB_SHA:head})
  assert.throws(()=>assertPresentedSource(named,{GITHUB_SHA:head}),/same CI source/)
})

test('a release builds the gallery independently and sends its immutable artifact after verification',()=>{
  const early=job('trigger-scaffold-release')
  const gallery=job('hub-gallery')
  const submit=job('publish-gallery')
  for(const body of [early,gallery]){
    assert.ok(body.includes("github.event_name == 'push'"))
    assert.ok(body.includes("github.ref == 'refs/heads/main'"))
    assert.ok(body.includes(release))
    assert.match(body,/^    needs: test$/m)
  }
  assert.match(early,/-f hub_gallery=effects/)
  assert.match(gallery,/runs-on: macos-latest/)
  assert.doesNotMatch(gallery,/secrets\.|release-token|workflow run/)
  assert.match(gallery,/node tools\/prepare\.mjs engine\n +node tools\/release\.mjs\n +node tools\/capture\.mjs\n +node tools\/verify-packages\.mjs \.build\/engine\n/)
  assert.match(gallery,/name: hub-gallery\n +path: cdn\n +overwrite: true\n +if-no-files-found: error/)
  assert.ok(gallery.includes('artifact: ${{ steps.gallery.outputs.artifact-id }}'))
  assert.match(submit,/needs: \[trigger-scaffold-release, hub-gallery\]/)
  assert.doesNotMatch(submit,/always\(|!cancelled|actions\/checkout/)
  assert.ok(submit.includes('GALLERY_ID: ${{ needs.hub-gallery.outputs.artifact }}'))
  assert.ok(submit.includes('-f hub_gallery="$GALLERY_ID"'))
  for(const body of [early,submit])assert.ok(body.includes('-f sha=${{ github.sha }}'))
})

test('each hosted trial follows the gallery and validates independently of the other trial',()=>{
  assert.doesNotMatch(job('test'),/pilot/)
  for(const [name,kind,join,command,suite,count] of [
    ['portable-trial','catalog','portable-coverage','Render the complete Portable catalog','full_catalog',4],
    ['portable-pairings','pairings','portable-pairing-coverage','Qualify every supported Portable delivery pairing','delivery_matrix',6]
  ]){
    const trial=job(name)
    assert.match(trial,/needs: \[test, contracts, hub-gallery\]/)
    assert.ok(trial.includes("if: needs.test.outputs.release == 'true'"))
    assert.match(trial,/runs-on: macos-latest/)
    assert.match(trial,/fail-fast: false/)
    assert.match(trial,/max-parallel: 2$/m)
    const indices=Array.from({length:count},(_,index)=>index)
    assert.ok(trial.includes('shard: ['+indices.join(', ')+']'))
    assert.doesNotMatch(trial,/secrets\.|release-token|workflow run|against the pins/)
    const render=step(name,command)
    assert.ok(render.includes("NM_SHARD_COUNT: '"+count+"'"))
    assert.ok(render.includes('NM_SHARD_INDEX: ${{ matrix.shard }}'))
    assert.ok(render.includes('NOISEMAKER_BUNDLE_SHA256: ${{ steps.bundles.outputs.sha256 }}'))
    if(kind==='pairings')assert.ok(render.includes('NOISEMAKER_RUN_CREATED_AT: ${{ needs.test.outputs.created_at }}'))
    const file='shaders/tests/test_portable_'+suite+'.mjs'
    assert.equal(render.split('run: ')[1].trim(),'node --test --test-concurrency=1 '+file)
    assert.ok(render.includes('NOISEMAKER_BUNDLES: ${{ runner.temp }}/bundles'))
    assert.ok(render.includes('NOISEMAKER_SOURCE_SHA: '+base))
    assert.ok(render.includes('NOISEMAKER_PORTABLE_REPORT_DIR: ${{ runner.temp }}/portable-evidence'))
    const script=readFileSync(file,'utf8')
    assert.match(script,/const source = execFileSync\('git', \['rev-parse', 'HEAD'\].*\n +assertPresentedSource\(source\)/)
    if(suite==='delivery_matrix'){
      const cases=readFileSync('shaders/tests/portable-delivery-cases.mjs','utf8')
      assert.match(cases,/mergedDeliveryReference\(root, 'HEAD', process\.env\.NOISEMAKER_RUN_CREATED_AT\)/)
      assert.match(script,/reference: pinned, .* = await prepareDeliveryCases\(root, cases\)/)
      assert.match(script,/fetchDeliveryReference\(referenceDirectory, \{ expectedIds: referenceIds, \.\.\.pinned \}\)/)
    }
    const upload=step(name,'Upload Portable rendering evidence')
    assert.ok(upload.includes('name: portable-trial-'+kind+'-${{ matrix.shard }}'))
    assert.match(upload,/if: always\(\)/)
    assert.ok(upload.includes('path: ${{ runner.temp }}/portable-evidence'))
    assert.match(upload,/if-no-files-found: error/)
    assert.match(upload,/overwrite: true/)
    const coverage=job(join)
    assert.ok(coverage.includes('needs: [test, '+name+']'))
    assert.ok(coverage.includes('pattern: portable-trial-'+kind+'-*'))
    assert.ok(coverage.includes('run: node shaders/tests/portable-catalog-coverage.mjs '+kind))
    assert.doesNotMatch(coverage,/always\(|!cancelled/)
  }
  assert.doesNotMatch(job('gpu-bundles'),/NM_SHARD|NOISEMAKER_BUNDLE_SHA256/)
})

test('the hosted trial keeps every loading mode for each effect on the same device',()=>{
  const {ids,backends,modes,source,reports}=renderedTrial()
  assert.deepEqual(reports.map(r=>r.observations.length),[6,3,6,3])
  assert.deepEqual(catalogPartition(ids,backends,null),{ids,backends})
  assert.throws(()=>catalogPartition(ids,backends,{index:0,count:3}))
  assert.throws(()=>catalogPartition(ids,backends,{index:4,count:4}))
  const merge=()=>mergeCatalogPartitions(reports,ids,backends,modes,source)
  assert.equal(merge().observations.length,18)
  const [a,b]=reports
  ;[a.observations[0],b.observations[0]]=[b.observations[0],a.observations[0]]
  assert.throws(merge,/assignment/)
})

function renderedTrial(kind='catalog'){
  const ids=['a','b','c'],backends=['webgl2','webgpu'],modes=['native','modules','bundles']
  const source='a'.repeat(40)
  const count=kind==='pairings'?6:4
  const reports=Array.from({length:count},(_,index)=>{
    const shard={count,index}
    const part=catalogPartition(ids,backends,shard,kind)
    const observations=part.ids.flatMap(effectId=>modes.map(mode=>({effectId,mode,backend:part.backends[0]})))
    return {source,expectedEffectIds:ids.slice(),browser:'130',bundle:'f'.repeat(64),shard,observations,
      skipped:[],failed:[],shardComplete:true}
  })
  return {ids,backends,modes,source,reports}
}

test('the hosted trial rejects incomplete or incompatible evidence before full coverage validation',()=>{
  for(const breakInput of [
    r=>r.pop(), r=>r.push(r[0]), r=>r[1]=r[0], r=>delete r[0].shardComplete, r=>r[1].failed.push('failed'),
    r=>r[1].skipped.push('skipped'), r=>r[2].error='timeout', r=>r[3].observations.pop(),
    r=>r[2].source='b'.repeat(40), r=>r[3].browser='120', r=>r[0].bundle='0'.repeat(64),
    r=>r.forEach(x=>x.expectedEffectIds[0]='z'), r=>r[1].observations[0].backend='webgpu',
    r=>r[0].observations[0]=r[0].observations[1]
  ]){
    const {ids,backends,modes,source,reports}=renderedTrial()
    breakInput(reports)
    assert.throws(()=>mergeCatalogPartitions(reports,ids,backends,modes,source),undefined,breakInput.toString())
  }
})

test('the delivery split partitions each effect line after excluding new IDs from the reference',()=>{
  const {backends,source,reports}=renderedTrial('pairings')
  const ids=['a','b','c','d','e'],lines=['reference','candidate']
  const cases={reference:['a','b','d','e'],candidate:ids}
  const thirds={reference:[['a','e'],['b'],['d']],candidate:[['a','d'],['b','e'],['c']]}
  assert.throws(()=>catalogPartition(ids,backends,{count:4,index:0},'pairings'))
  assert.throws(()=>catalogPartition(ids,backends,{count:6,index:0}))
  for(const [index,report] of reports.entries()){
    report.expectedEffectIds=ids
    report.casePolicy={introducedEffectIds:['c']}
    report.deliveries={reference:{coreSha256:'f'.repeat(64)}}
    const backend=backends[Math.floor(index/3)]
    report.observations=lines.flatMap(effectLine=>thirds[effectLine][index%3].flatMap(effectId=>
      lines.map(coreLine=>({effectId,backend,effectLine,coreLine}))))
  }
  const merge=()=>mergeCatalogPartitions(reports,ids,backends,lines,source,cases)
  assert.equal(merge().observations.length,36)
  const last=reports.pop()
  assert.throws(merge)
  reports.push(reports[0])
  assert.throws(merge)
  reports[5]=last
  reports[2].deliveries.reference.coreSha256='b'.repeat(64)
  assert.throws(merge)
  reports[2].deliveries=reports[0].deliveries
  reports[1].observations[0].coreLine='candidate'
  assert.throws(merge,/assignment/)
})
