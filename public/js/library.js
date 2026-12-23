export const featured = ['synth/perlin','points/heightGrid','filter/kaleido','filter/octaveWarp']
const picks = [
  'points/heightGrid','filter/octaveWarp','filter/crt','filter/kaleido',
  'filter/warp','filter/craquelure','filter/tunnel','filter/lighting',
  'synth/mandala','filter/lensWarp','synth/perlin','synth/julia',
  'synth3d/heightmap3d','synth/cell','filter/emboss'
]
export function selectEffects(entries, query, namespace, sort) {
  const words = query.trim().toLowerCase().split(/\s+/)
  const matches = entries.filter(e=>{
    if (namespace && e.namespace!==namespace) return false
    const haystack=[e.name,e.id,e.namespace,e.description,...(e.tags||[])].join(' ').toLowerCase()
    return words.every(word=>haystack.includes(word))
  })
  if (sort==='featured') {
    const rank = id => picks.includes(id) ? picks.indexOf(id) : picks.length
    return matches.sort((a,b)=>rank(a.id)-rank(b.id))
  }
  return matches.sort((a,b)=>a.name.localeCompare(b.name)*(sort==='reverse'?-1:1))
}

export function shaderSource(shaders, lang) {
  const keys=lang==='GLSL'?['glsl','vertex','fragment']:['wgsl']
  return Object.entries(shaders).flatMap(([program,sources])=>
    keys.filter(key=>typeof sources[key]==='string').map(key=>
      '// '+program+' · '+key+'\n'+sources[key].trim()
    )
  ).join('\n\n')
}

export function packageLink(p) {
  return 'packages/'+p.id+'/'+p.version
}
export function packageRedirect(hash,latest) {
  const match=/^packages\/([^/]+)\/\d+\.\d+\.\d+(?:-pre\.\d+)?(?:\/([^/]+))?$/.exec(hash)
  const pkg=match&&latest.get(match[1])
  if(!pkg)throw Error('Unknown package')
  const link=packageLink(pkg.release)
  const name=match[2]
  return name&&pkg.entries.find(entry=>entry.link===link+'/'+name)?.link||link
}
