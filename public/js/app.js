import {assetRoot,openPackage} from './packages.js'
import {featured,packageLink,packageRedirect,selectEffects,shaderSource} from './library.js'

const $ = selector=>document.querySelector(selector)
const el = (tag,text,cls)=>{
  const node=document.createElement(tag)
  if(text!=null) node.textContent=text
  if(cls) node.className=cls
  return node
}
const query=$('#query'), order=$('#order'), player=$('#player'), backend=$('#backend')
const feature=$('#feature'), gallery=$('#gallery'), params=$('#params')
let entries, byId, namespace='', slide=0, selected, galleryY=0
let engine, session, queued=Promise.resolve(), generation=0
let paused=matchMedia('(prefers-reduced-motion: reduce)').matches, tab='DSL'

function tile(entry,index) {
  const link=el('a',null,'tile')
  link.href='#'+(entry.link||entry.id)
  const frame=el('span',null,'frame')
  const img=el('img')
  img.alt=''
  img.loading=index<8?'eager':'lazy'
  img.src=origin+entry.preview
  frame.append(img)
  const caption=el('span',null,'caption')
  caption.append(el('strong',entry.name),el('span',entry.namespace,'ns'))
  link.append(frame,caption)
  return link
}
function packageTitle(id) {
  return id==='vj'?'VJ':id[0].toUpperCase()+id.slice(1)
}
function packageTile(p,index) {
  const link=tile({
    id:packageLink(p),name:packageTitle(p.id),namespace:'v'+p.version,
    preview:p.base+'previews/'+p.cover+'.webp'
  },index)
  link.classList.add('collection')
  return link
}
let origin, directory, latest, activePackage, collectionEntries, route=0
async function openCollection(p) {
  const pkg=await openPackage(p)
  const standard=p.id==='library'
  const key=packageLink(p)
  pkg.entries=pkg.manifest.members.map(member=>({
    ...member,namespace:member.namespace||pkg.manifest.namespace,package:pkg,
    link:standard?member.id:key+'/'+member.id.split('/')[1],
    preview:p.base+'previews/'+(standard?member.id.replace('/','-'):member.id.split('/')[1])+'.webp'
  }))
  return pkg
}
const packages=new Map()
function trouble(error) {
  console.error(error)
  $('#status').hidden=false
  $('#status').textContent='Could not load packages. Refresh and try again.'
}
function filter(event) {
  if(selected) {
    galleryY=0
    history.replaceState(null,'',activePackage?'#'+packageLink(activePackage.release):location.pathname)
    navigate()
    return
  }
  const listing=location.hash==='#packages'
  const show=entries=>{
    const matches=selectEffects(entries,query.value,activePackage||listing?'':namespace,order.value)
    $('#empty').hidden=matches.length>0
    gallery.replaceChildren(...matches.map(tile))
  }
  $('#gallery').classList.toggle('packages',listing&&!query.value.trim())
  if(listing&&!query.value.trim()) {
    $('#empty').hidden=true
    gallery.replaceChildren(...Array.from(latest.values(),(pkg,index)=>packageTile(pkg.release,index)))
  } else show(activePackage?.entries||(listing?collectionEntries:entries))
  for(const button of $('#filters').children) button.setAttribute('aria-pressed',button.value===namespace)
  feature.hidden=!!(activePackage||listing||namespace||query.value.trim())
  if(event && !feature.hidden&&!feature.contains(player))showcase()
  else playback()
}
function showcase(delta=0) {
  slide=(slide+delta+featured.length)%featured.length
  const entry=byId.get(featured[slide])
  $('#headline').textContent=entry.name
  $('#summary').textContent=entry.description
  $('#explore').href='#'+entry.link
  preview(entry,feature)
}
function navigate() {
  const ticket=++route
  generation++
  engine?.renderer.stop()
  session=null
  player.hidden=true
  $('#status').hidden=true
  const hash=location.hash.slice(1)
  const isPackage=hash==='packages'||hash.startsWith('packages/')
  const wasDetail=!!selected
  const previous=activePackage
  if(!wasDetail)galleryY=scrollY
  async function render() {
    let pkg, entry
    if(isPackage) {
      $('#status').textContent='Loading packages…'
      $('#status').hidden=false
      const all=directory
      if(ticket!==route)return
      if(hash!=='packages') {
        const record=all.find(p=>hash===packageLink(p)||hash.startsWith(packageLink(p)+'/'))
        if(!record)return location.replace('#'+packageRedirect(hash,latest))
        pkg=packages.get(packageLink(record))
        if(ticket!==route)return
        if(hash!==packageLink(record)) {
          entry=pkg.entries.find(item=>item.link===hash)
          if(!entry)throw Error('Unknown effect')
        }
      }
      $('#status').hidden=true
    } else entry=byId.get(hash)
    $('#library').hidden=!!entry
    selected=entry
    activePackage=pkg
    const p=pkg?.release
    const label=p?packageTitle(p.id):isPackage?'Shader packages':'Effect library'
    const back=p?'#'+packageLink(p):'#'
    $('#detail').hidden=!selected
    if(isPackage)$('#browse').setAttribute('aria-current','page')
    else $('#browse').removeAttribute('aria-current')
    $('#filters').hidden=isPackage
    $('#packagesBack').hidden=!isPackage
    $('#packagesBack span').textContent=p?'All packages':'Effect library'
    $('#packagesBack').href=p?'#packages':'#'
    $('#libraryTitle').textContent=label
    $('#packageActions').hidden=!p
    $('#version').hidden=isPackage
    $('.sort').hidden=isPackage&&!p
    $('#series').hidden=!isPackage
    $('#series').textContent=p?'v'+p.version:'Noisemaker 2.x'
    query.placeholder=p?'Search '+label+'…':'Search effects, tags, namespaces…'
    if(p) {
      $('#manifest').href=origin+p.base+p.manifest.file
      $('#packageCredit').textContent=pkg.manifest.publisher+' · '+pkg.manifest.license+' · Noisemaker 2.x'
    }
    document.title=(selected?selected.name+' · ':isPackage?label+' · ':'')+'Noisemaker Hub'
    if(selected) {
      $('#return').href=back
      $('#return span').textContent=label
      $('#title').textContent=selected.name
      $('#description').textContent=selected.description
      $('#namespace').textContent=selected.namespace+' · '+(p?'v'+p.version:'2.x')
      const base=origin+selected.package.release.base
      $('#license').href=origin+'LICENSE'
      $('#source').href=base+selected.file
      $('#source').download=selected.file.split('/').pop()
      $('#sample').textContent=p?'Noisemaker 2.x':selected.tags?.some(tag=>['audio','midi'].includes(tag)) || selected.id==='synth/media'
        ?'Simulated input':selected.id.startsWith('render/mesh')?'Sample mesh':''
      tab='DSL'
      preview(selected,$('#display'))
      scrollTo(0,0)
    } else {
      if(!wasDetail && previous!==pkg)query.value=''
      filter()
      if(!feature.hidden)showcase()
      scrollTo(0,wasDetail&&previous===pkg&&hash!=='packages'?galleryY:0)
    }
  }
  render().catch(error=>{if(ticket===route)trouble(error)})
}

function playback() {
  const running=!paused && !document.hidden && (selected || (!feature.hidden && feature.getBoundingClientRect().bottom>0))
  if (session?.state) {
    const r=engine.renderer
    if(running) r.start()
    else r.stop()
  }
  $('#motion use').setAttribute('href',paused?'#play':'#pause')
  $('#motion').setAttribute('aria-label',paused?'Play preview':'Pause preview')
}
function preview(entry,stage,dsl=entry.dsl) {
  const ticket=++generation
  session={dsl,shaders:{}}
  if(selected)showCode()
  engine?.renderer.stop()
  stage.style.backgroundImage='url("'+origin+entry.preview+'")'
  stage.append(player)
  player.hidden=false
  player.querySelector('canvas').hidden=true
  $('#message').textContent=''
  $('#motion').hidden=backend.disabled=true
  params.replaceChildren()
  const targetBackend=backend.value
  queued=queued.then(async()=>{
    if(ticket!==generation) return
    if(engine && engine.package!==entry.package) {
      await engine.renderer.dispose()
      engine=null
      const clean=player.querySelector('canvas').cloneNode(false)
      player.querySelector('canvas').replaceWith(clean)
    }
    if(ticket!==generation)return
    const canvas=player.querySelector('canvas')
    if(!engine) {
      engine=await entry.package.createPreview(canvas)
      engine.package=entry.package
    }
    if(ticket!==generation)return
    if(!dsl) {
      const {definition}=await entry.package.resolveMember(entry.id)
      if(ticket!==generation)return
      session.dsl=dsl=definition.defaultProgram
    }
    const {renderer,api,compile}=engine
    const effect=await renderer.loadEffect(entry.id)
    if(ticket!==generation) return
    session.shaders=effect.instance.shaders || {}
    if(selected)showCode()
    if(renderer.backend!==targetBackend) await renderer.switchBackend(targetBackend)
    if(ticket!==generation) return
    const ratio=stage.clientWidth/Math.max(1,stage.clientHeight)
    const width=Math.max(480,Math.min(1600,Math.round(stage.clientWidth*devicePixelRatio)))
    renderer.canvas.width=width
    renderer.canvas.height=Math.min(1000,Math.round(width/ratio))
    renderer.resize(renderer.canvas.width,renderer.canvas.height)
    renderer.setLoopDuration(entry.id==='synth/perlin' ? 50 : 10)
    if(ticket!==generation) return
    await compile(dsl)
    await renderer.render(.35)
    if(ticket!==generation) return
    const state=new api.ProgramState({renderer})
    state.fromDsl(dsl)
    session.state=state
    renderer.canvas.hidden=false
    backend.value=renderer.backend
    backend.disabled=$('#motion').hidden=false
    if(renderer.backend!==targetBackend) $('#message').textContent='WebGPU unavailable. Using WebGL 2.'
    if(selected) {
      controls(state,entry)
      showCode()
      state.on('recompileNeeded',()=>{if(session?.state===state)preview(entry,stage,state.toDsl())})
    }
    playback()
  }).catch(error=>{
    if(ticket!==generation)return
    console.error(error)
    engine?.renderer.stop()
    $('#message').textContent='Live preview unavailable. Showing a still.'
    backend.disabled=false
    session.state=null
    player.querySelector('canvas').hidden=true
    if(engine)backend.value=engine.renderer.backend
    params.textContent='Preview unavailable'
  })
}

function controls(state,entry) {
  const step=state.getStructure().find(s=>s.effectKey===entry.id.replace('/','.'))
  const key='step_'+step?.stepIndex
  const globals=state.getEffectDef(key)?.globals || {}
  const fields=[]
  const evaluate=engine.api.evaluateEnableCondition
  function refresh() {
    // Earlier preview clients do not expose control conditions.
    if(!evaluate || !state.getControlValues)return
    const values=state.getControlValues(key)
    for(const field of fields) {
      field.disabled=state.isControlActiveInChain?.(key,field.name)===false ||
        !evaluate(globals[field.name].ui?.enabledBy,values)
    }
  }
  for(const [name,spec] of Object.entries(globals)) {
    const value=state.getValue(key,name)
    if(name.startsWith('_') || spec.ui?.hidden || spec.ui?.control===false || spec.ui?.control==='button' || value==null)continue
    const label=el('label',spec.ui?.label||name)
    const field=el(spec.choices?'select':'input')
    let parse
    if(spec.choices) {
      const choices=Object.entries(spec.choices)
      for(const [name,v] of choices)field.add(new Option(name,String(v),false,v===value))
      parse=()=>choices[field.selectedIndex][1]
    } else if(spec.type==='boolean') {
      field.type='checkbox'
      field.checked=!!value
      parse=()=>field.checked
    } else if(spec.type==='color' && Array.isArray(value)) {
      field.type='color'
      field.value='#'+value.slice(0,3).map(v=>Math.round(v*255).toString(16).padStart(2,'0')).join('')
      parse=()=>field.value.slice(1).match(/../g).map(hex=>parseInt(hex,16)/255).concat(value.slice(3))
    } else if(typeof value==='number' && Number.isFinite(spec.min)&&Number.isFinite(spec.max)) {
      const output=el('output',value)
      label.append(output)
      field.type='range'
      field.min=spec.min
      field.max=spec.max
      field.step=spec.step || (spec.type==='int'?1:'any')
      field.value=value
      parse=()=>Number((+field.value).toFixed(4))
      field.addEventListener('input',()=>{output.textContent=parse()})
    } else continue
    field.name=name
    fields.push(field)
    field.setAttribute('aria-label',spec.ui?.label||name)
    field.addEventListener('input',()=>{
      if(field.disabled || session?.state!==state)return
      state.setValue(key,name,parse())
      if(session?.state!==state)return
      refresh()
      session.dsl=state.toDsl()
      if(tab==='DSL')showCode()
      if(paused)engine.renderer.render(engine.renderer.lastTime)
    })
    label.append(field)
    params.append(label)
  }
  refresh()
  if(!params.children.length)params.textContent='No adjustable parameters'
}
function showCode() {
  if(!session)return
  for(const button of $('#tabs').children)button.setAttribute('aria-pressed',button.textContent===tab)
  $('code').textContent=tab==='DSL'?(session.dsl||''):shaderSource(session.shaders,tab)
  $('#clipboard').disabled=!$('code').textContent
  if(!$('code').textContent)$('code').textContent='No separate '+tab+' program. See source for the effect definition.'
}

async function openLibrary() {
  origin=await assetRoot()
  const result=await fetch(origin+'packages.json',{cache:'no-cache'})
  if(!result.ok)throw Error(result.status)
  const index=await result.json()
  directory=index.packages
  const [standard,...collections]=await Promise.all([index.library,...directory].map(openCollection))
  for(const pkg of collections)packages.set(packageLink(pkg.release),pkg)
  latest=new Map(collections.map(pkg=>[pkg.release.id,pkg]))
  collectionEntries=Array.from(latest.values()).flatMap(pkg=>pkg.entries)
  entries=[...collectionEntries,...standard.entries]
  byId=new Map(entries.map(e=>[e.id,e]))
  for(const name of ['',...new Set(entries.map(e=>e.namespace))]) {
    const button=el('button',name||'All')
    button.value=name
    button.onclick=()=>{namespace=name;filter()}
    $('#filters').append(button)
  }
  $('#status').hidden=true
  history.scrollRestoration='manual'
  navigate()
  window.onhashchange=navigate
  query.oninput=order.onchange=filter
  $('#browse').onclick=()=>{query.value='';if(location.hash==='#packages')filter(true)}
  $('#prev').onclick=()=>showcase(-1)
  $('#next').onclick=()=>showcase(1)
  $('#clear').onclick=()=>{query.value=namespace='';filter(true)}
  $('#motion').onclick=()=>{paused=!paused;playback()}
  $('#defaults').onclick=()=>preview(selected,$('#display'))
  backend.onchange=()=>preview(selected,$('#display'),session?.dsl)
  for(const button of $('#tabs').children)button.onclick=()=>{tab=button.textContent;showCode()}
  $('#clipboard').onclick=async()=>{
    const label=$('#clipboard span')
    try {await navigator.clipboard.writeText($('code').textContent);label.textContent='Copied'}
    catch {label.textContent='Select code to copy'}
    setTimeout(()=>label.textContent='Copy',2000)
  }
  document.onkeydown=event=>{
    if(event.key==='/' && !event.metaKey&&!event.ctrlKey&&event.target!==query){
      event.preventDefault()
      query.focus()
    }
  }
  document.onvisibilitychange=playback
  new IntersectionObserver(playback).observe(feature)
}
openLibrary().catch(error=>{
  console.error(error)
  $('#status').hidden=false
  $('#status').textContent='The library could not load. Reload to try again.'
})
