import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {browserTest} from './browser.mjs'

const {packages}=JSON.parse(await readFile('cdn/packages.json'))
const latest=[...new Map(packages.map(p=>[p.id,p])).values()]
await browserTest(async(page,local)=>{
  const url=process.argv[2] || local
  page.setDefaultTimeout(240000)
  const assets=process.argv[2]?'https://shaders.noisedeck.app/hub/'+(await (await fetch(url+'/deployment-meta.json')).json()).git_hash+'/':local+'/'
  const errors=[],downloads=new Set(),manifests=[]
  page.on('request',request=>{
    const path=request.url().replace(assets,'/')
    if(path.startsWith('/assets/packages/') && path.endsWith('/manifest.json'))manifests.push(path)
  })
  page.on('pageerror',error=>errors.push(error.message))
  page.on('console',m=>{if(m.type()==='error')errors.push(m.text().slice(0,170))})
  page.on('response',response=>{
    if(response.status()>=400)errors.push(response.status()+' '+response.url())
    if(response.url().endsWith('.zip'))downloads.add(response.url())
  })
  const ready=async()=>{
    await page.waitForSelector('#display #motion:visible')
    assert.equal(await page.textContent('#message'),'')
    assert.equal(await page.locator('canvas').count(),1)
    assert(await page.locator('#params label').count()>0)
  }
  await page.goto(url+'/#packages')
  await page.waitForSelector('.collection')
  assert.equal(await page.locator('.collection').count(),latest.length)
  assert.equal(downloads.size,0)
  assert.equal(await page.getAttribute('#browse','aria-current'),'page')
  await page.locator('#query').evaluate(input=>{
    for(const text of ['flo','flood','clouds/floodgates']){
      input.value=text
      input.dispatchEvent(new Event('input',{bubbles:true}))
    }
  })
  await page.waitForSelector('a.tile[href$="/floodgates"]')
  assert.deepEqual(manifests.sort(),latest.map(p=>'/'+p.base+p.manifest.file).sort())
  assert.equal(downloads.size,0)
  await page.fill('#query','')
  await page.waitForSelector('.collection')
  for(const p of latest) {
    const link='#packages/'+p.id+'/'+p.version
    const record=JSON.parse(await readFile('cdn/'+p.base+p.manifest.file))
    const entry=record.members.find(e=>e.id===p.id+'/'+p.cover)
    await page.locator('a[href="'+link+'"]').first().click()
    await page.waitForSelector('#manifest:visible')
    assert.equal(await page.getAttribute('#manifest','href'),assets+p.base+p.manifest.file)
    assert.equal(await page.locator('.tile').count(),record.members.length)
    downloads.clear()
    await page.locator('a[href="'+link+'/'+p.cover+'"]').click()
    await ready()
    assert.equal(await page.textContent('#title'),entry.name)
    assert.equal(await page.getAttribute('#source','href'),assets+p.base+entry.file)
    assert((await page.textContent('code')).includes(p.cover+'('))
    assert.equal(downloads.size,1+entry.dependencies.length)
    for(const key of ['GLSL','WGSL','DSL']) {
      await page.getByRole('button',{name:key,exact:true}).click()
      const text=await page.textContent('code')
      assert.match(text,key==='WGSL'?/fn /:key==='GLSL'?/#version/:/search /)
    }
    if(p.id==='clouds') {
      const input=page.locator('#params input[type=range]').first()
      const before=await input.inputValue()
      await input.press('ArrowLeft')
      assert.notEqual(await input.inputValue(),before)
      const dsl=await page.textContent('code')
      await page.selectOption('#backend','wgsl')
      await ready()
      assert.equal(await page.inputValue('#backend'),'wgsl')
      assert.equal(await page.textContent('code'),dsl)
      await page.click('#defaults')
      await ready()
      assert.equal(await input.inputValue(),before)
      await page.selectOption('#backend','glsl')
      await ready()
    }
    console.log('Opened',entry.id,'and',entry.dependencies.length,'dependencies')
    await page.click('#return')
    await page.waitForSelector('#manifest:visible')
    await page.click('#packagesBack')
    await page.waitForSelector('.collection')
  }
  await page.fill('#query','clouds/floodgates')
  await page.waitForSelector('a.tile[href$="/floodgates"]')
  assert.equal(await page.locator('.tile').count(),1)
  await page.click('.tile')
  await ready()
  await page.fill('#query','')
  await page.waitForSelector('#manifest:visible')
  await page.setViewportSize({width:375,height:812})
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
  await page.goto(url+'/#synth/perlin')
  await page.waitForFunction(()=>document.querySelector('#title').textContent==='Perlin')
  await ready()
  const iterations=page.locator('#params [name=warpIterations]')
  const intensity=page.locator('#params [name=warpIntensity]')
  const original=await intensity.inputValue()
  assert(await intensity.isDisabled())
  await iterations.press('ArrowRight')
  assert(await intensity.isEnabled())
  await iterations.press('ArrowLeft')
  assert(await intensity.isDisabled())
  assert.equal(await intensity.inputValue(),original)
  await page.click('#return')
  await page.waitForSelector('#feature #motion:visible')
  assert.equal(await page.getAttribute('#browse','aria-current'),null)
  await page.fill('#query','vj/endlessPrint')
  await page.waitForSelector('a.tile[href$="/endlessPrint"]')
  downloads.clear()
  await page.click('a.tile[href$="/endlessPrint"]')
  await ready()
  assert.deepEqual([...downloads].map(url=>new URL(url).pathname.split('/').pop()).sort(),['endlessPrint.zip','noise.zip'])
  assert.match(await page.textContent('code'),/endlessPrint\(/)
  await page.click('#browse')
  await page.waitForSelector('.collection')
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
  await page.setViewportSize({width:320,height:700})
  assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
  assert.deepEqual(errors,[])
  console.log('Passed package navigation, selective fetching, both backends, code, search, controls and standard library return')
})
