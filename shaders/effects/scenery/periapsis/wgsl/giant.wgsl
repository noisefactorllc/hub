// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    inclination: f32,
    bank: f32,
    eclipse: f32,
    shear: f32,
    ice: f32,
    debris: f32,
    focus: f32,
    corona: f32,
    halo: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var flowTex: texture_2d<f32>;

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn turbulence(start: vec2f) -> f32 {
    var p: vec2f = start;
    var f: f32 = 0.0;
    var gain: f32 = 0.53;
    for (var i: i32 = 0; i < 6; i++) {
        f += gain*noise2(p);
        p = vec2f(1.61*p.x-1.27*p.y,1.27*p.x+1.61*p.y)+vec2f(16.7,35.8);
        gain *= 0.5;
    }
    return f;
}

// A luminous cloud of cold stars crosses the sun's line of sight.
fn starfield(p: vec2f, aa: f32, phase: f32) -> vec3f {
    var sky: vec2f = spin(p,-0.61)*vec2f(1.9,4.7);
    var drift: f32 = turbulence(sky);
    var nebula: f32 = turbulence(sky*1.74+2.2*vec2f(drift,1.6*drift));
    var lane: f32 = exp(-1.3*abs(sky.y+0.94-1.8*drift));
    var col: vec3f = vec3f(0.004,0.006,0.014)+vec3f(0.08,0.164,0.33)*lane*pow(nebula,2.6);
    col += vec3f(0.23,0.095,0.16)*pow(drift,4.5)*(0.3+lane);
    for (var i: i32 = 0; i < 3; i++) {
        var k: f32 = f32(i);
        var freq: f32 = 13.0*pow(3.1,k);
        var g: vec2f = p*freq;
        var cell: vec2f = floor(g);
        var h: f32 = hashCell(vec2i(cell));
        var v: vec2f = fract(g)-vec2f(0.18)-0.64*vec2f(hashCell(vec2i(cell+vec2f(12.0,31.0))),hashCell(vec2i(cell+vec2f(17.0,44.0))));
        var r: f32 = length(v)/(freq*(0.00036+0.44*aa+0.0004*(2.0-k)));
        var br: f32 = pow(h,7.0)*(0.86+0.14*cos(3.0*phase+42.0*h));
        var tint: vec3f = mix(vec3f(0.46,0.77,1.0),vec3f(1.0,0.62,0.36),hashCell(vec2i(cell+vec2f(77.0))));
        col += tint*br*(exp(-r*r)+0.047*exp(-0.65*r))*5.5/(1.0+4.0*k);
    }
    return col;
}


fn cell(pos: vec2i) -> vec4f {
    return textureLoad(flowTex,pos & vec2i(511,127),0);
}

fn velocity(p: vec2f) -> vec2f {
    var q: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    return mix(mix(cell(q).xy,cell(q+vec2i(1,0)).xy,f.x),
               mix(cell(q+vec2i(0,1)).xy,cell(q+vec2i(1,1)).xy,f.x),f.y);
}

fn gap(r: f32, position: f32, width: f32, aa: f32) -> f32 {
    return smoothstep(width,width+aa,abs(r-position));
}

// The same divisions determine extinction both on the projected ice
// and on rays traced from the moving cloud tops back toward the sun.
fn divisions(r: f32, width: f32) -> f32 {
    var veil: f32 = smoothstep(1.13,1.42,r)*(1.0-smoothstep(2.36,2.49,r));
    var fine: f32 = 1.0-smoothstep(0.006,0.031,width);
    var strata: f32 = gap(r,1.363,0.008,width)*gap(r,1.903,0.011,width)*gap(r,2.253,0.017,width);
    veil *= mix(1.0,strata,0.91*fine);
    return veil*gap(r,1.77,0.068,width)*gap(r,2.14,0.019,width)*gap(r,1.508,0.009,width);
}

// Magnetic curtains fold around a tilted dipole. Trace the visible
// hemisphere in magnetic coordinates to keep the footpoints on the globe.
fn curtains(n: vec3f, axis: vec3f, phase: f32, light: f32, facing: f32) -> vec3f {
    var pole: vec3f = normalize(axis + vec3f(0.115 * cos(phase), 0.0, 0.115 * sin(phase)));
    var lat: f32 = dot(n, pole);
    if (lat < 0.56 || lat > 0.996 || light > 0.48) { return vec3f(0.0); }
    var radial: vec3f = n - lat * pole;
    var band: vec2f = vec2f(radial.x, radial.z) / max(0.04, length(radial));
    var arc: vec2f = spin(band, phase);

    var kinkA: f32 = noise2(arc * 5.5 + vec2f(0.55 * cos(phase * 3.0), 0.78 * sin(phase)));
    var kinkB: f32 = noise2(arc * 13.0 - vec2f(0.45 * sin(phase * 2.0), 0.62 * cos(phase)) + vec2f(kinkA * 1.4));
    var drape: f32 = noise2(arc * 28.0 + vec2f(kinkA * 1.8));
    var fineRay: f32 = pow(noise2(arc * 78.0 + vec2f(kinkB * 2.2)), 2.6);

    var hA: f32 = lat - 0.775 - 0.093 * kinkA - 0.013 * drape;
    var hB: f32 = lat - 0.835 - 0.064 * kinkB + 0.015 * drape;
    var wA: f32 = 0.007 + 0.009 * kinkA;
    var wB: f32 = 0.009 + 0.012 * kinkB;
    var nightMask: f32 = 1.0 - smoothstep(0.06, 0.44, light);
    var limbVis: f32 = smoothstep(0.04, 0.28, facing);

    var rays: f32 = 0.19 + 0.69 * drape + 1.285 * fineRay;
    var ribA: f32 = exp(-abs(hA) / wA) * smoothstep(-0.045, 0.012, hA);
    var ribB: f32 = 0.47 * exp(-abs(hB) / wB) * smoothstep(-0.035, 0.010, hB);
    var curtain: f32 = (ribA + ribB) * rays * nightMask * limbVis;

    var emeraldLow: vec3f = vec3f(0.094, 1.41, 0.739);
    var tealMid: vec3f = vec3f(0.08, 0.88, 0.92);
    var violetTop: vec3f = vec3f(0.26, 0.18, 0.78);
    var plasma: vec3f = mix(emeraldLow, tealMid, smoothstep(0.0, 0.038, hA));
    plasma = mix(plasma, violetTop, smoothstep(0.035, 0.095, hA) * 0.55);
    // Field lines continue above the two folded lower edges. Attenuate
    // the crown as its line of sight crosses the illuminated side.
    var tip: f32 = exp(-abs(hA-0.032)*31.0)*smoothstep(0.003,0.047,hA);
    var comb: f32 = 0.25+0.91*fineRay+0.49*drape;
    var airglow: vec3f = mix(tealMid,violetTop,smoothstep(0.028,0.079,hA));
    return plasma*curtain*(0.37+0.49*kinkA)+airglow*tip*comb*nightMask*limbVis*0.297;
}

// Condensation grows in the cool upper deck. Its shorter advection
// time separates fast cloud tops from the deep stream underneath.
fn water(parcel: vec2f) -> f32 {
    var p: vec2f = parcel*vec2f(5.4,15.5);
    var wind: vec2f = vec2f(noise2(p+vec2f(6.13,2.1)),noise2(p-vec2f(1.4,7.1)));
    var uv: vec2f = p+1.42*(wind-vec2f(0.5));
    var billow: f32 = turbulence(uv);
    // Erode the borders of the cell into lobes carried by the upper wind.
    var billows: vec2f = uv*5.8+vec2f(1.8*billow,wind.y);
    var folds: f32 = abs(2.0*noise2(billows)-1.0);
    var curls: f32 = abs(2.0*noise2(2.37*billows+vec2f(folds))-1.0);
    return smoothstep(0.32,0.82,billow+0.22*(0.33-folds)+0.109*(0.34-curls));
}

// A warm, persistent storm trapped between the zonal jets. Transport its
// outer folds with the projected wind, leaving the quiet core coherent.
fn cyclone(deck: vec3f, chart: vec2f, current: vec2f, phase: f32, sun: f32, occlusion: f32, veil: f32) -> vec3f {
    var q: vec2f = (chart+vec2f(0.063,-0.402))*vec2f(3.16,5.49);
    var radius2: f32 = dot(q,q);
    if (radius2>2.56) { return deck; }
    // Material at the core turns as a solid body. Outside the eyewall
    // the projected jet stretches the spiral into breaking cloud streets.
    var wrack: vec2f = current*smoothstep(0.013,0.52,radius2);
    var gust: vec2f = vec2f(sin(phase),cos(phase));
    var bow: f32 = noise2(q*3.1+gust+1.4*wrack);
    var wind: vec2f = q+0.20*wrack+vec2f(0.13,-0.16)*(bow-0.5);
    var winding: f32 = (3.51+1.74*uniforms.shear)/(0.68+dot(wind,wind));
    var curl: vec2f = spin(wind,winding+phase);
    var eddy: f32 = noise2(curl*4.1+wrack*2.4);
    var distanceToEye: f32 = length(wind)+0.15*(eddy-0.5);
    var storm: f32 = 1.0-smoothstep(0.47,1.40,distanceToEye);
    storm *= 1.0-smoothstep(1.85,2.56,radius2);
    // Unequal coils wind down into the eyewall. Shadow the inward-facing
    // sides and keep some translucent blue cloud above the copper deck.
    var filament: vec2f = curl+0.33*wrack+vec2f(0.11,0.18)*(eddy-0.5);
    var billow: f32 = turbulence(filament*vec2f(2.46,4.18)+vec2f(12.8,7.5));
    var vapor: f32 = noise2(filament*vec2f(6.5,11.3)+vec2f(billow));
    var crests: f32 = smoothstep(0.30,0.74,billow+0.18*(vapor-0.5));
    var wall: f32 = exp(-11.0*abs(distanceToEye-0.29));
    var umbra: f32 = smoothstep(0.095,0.245,distanceToEye);
    var rust: vec3f = mix(vec3f(0.063,0.008,0.013),vec3f(0.76,0.17,0.048),crests);
    var cap: vec3f = mix(vec3f(1.02,0.46,0.164),vec3f(1.36,0.94,0.68),vapor);
    var clouds: vec3f = mix(rust,cap,0.73*wall+0.26*crests);
    var anvil: f32 = smoothstep(0.41,0.82,bow+0.42*(vapor-0.5));
    clouds = mix(clouds,vec3f(0.52,0.49,0.47),anvil*0.66*crests);
    clouds *= 0.73+0.47*eddy;
    var ridge: f32 = smoothstep(-0.12,0.33,q.x+0.46*q.y);
    clouds *= (0.29+0.64*sun+0.19*ridge)*(1.0-0.68*occlusion);
    clouds += vec3f(0.18,0.45,0.77)*smoothstep(0.68,0.90,billow)*ridge;
    // The wall rises above the deck. Pick out sunward curls along each coil.
    var grain: vec2f = filament*vec2f(21.0,29.0)+vec2f(2.4*vapor,3.71*billow);
    var ridges: f32 = 1.0-abs(noise2(grain)*2.0-1.0);
    var rime: f32 = noise2(2.11*grain+vec2f(0.91*ridges));
    var foam: f32 = smoothstep(0.45,0.93,ridges*0.54+0.46*rime);
    var windward: f32 = clamp(0.5+(wind.x+0.42*wind.y)*0.46/max(distanceToEye,0.04),0.0,1.0);
    var plume: f32 = (0.22+0.78*windward)*(0.49+sun)*(1.0-occlusion);
    clouds *= 0.63+0.49*ridges+0.34*rime;
    clouds += vec3f(1.12,0.67,0.4)*plume*foam*(0.44*crests+0.78*wall);
    clouds += vec3f(0.62,0.39,0.18)*wall*windward*(1.0-occlusion)*(0.35+foam);
    clouds = mix(vec3f(0.004,0.004,0.018),clouds,umbra);
    return mix(deck,clouds,storm*(0.92-0.24*veil));
}

// Lofted condensation and lee shadow share a height field in the
// cloud chart. The shallow skirt catches light through its outer edge.
fn stormTop(q: vec2f, station: vec2f, seed: f32, phase: f32) -> f32 {
    var local: vec2f = vec2f(q.x+0.17*q.y,q.y-0.21*q.x)*vec2f(3.13,4.37);
    var r: f32 = dot(local,local);
    if (r>2.13) { return 0.0; }
    var advect: vec2f = vec2f(cos(phase+6.31*seed),sin(phase+6.31*seed));
    var a: vec2f = local*1.49+station*23.91+0.34*advect;
    var rise: f32 = noise2(a);
    var b: vec2f = vec2f(a.x-a.y,a.x+a.y)*1.61+vec2f(1.27*rise,-0.73*rise);
    var fold: f32 = noise2(b+0.31*advect);
    var c: vec2f = vec2f(1.79*b.x-1.11*b.y,1.11*b.x+1.79*b.y)+vec2f(0.77*fold);
    var edge: f32 = noise2(c+advect*0.29);
    var lobes: f32 = abs(0.51-noise2(c*2.19+vec2f(0.73*edge)));
    var body: f32 = 0.53*rise+0.31*fold+0.16*edge;
    return smoothstep(0.041,0.879,body+0.209-0.681*r-0.093*lobes)*(0.51+0.61*body);
}

fn towers(deck: vec3f, cloud: vec2f, projection: vec2f, envelope: f32, sun: f32, occlusion: f32, phase: f32) -> vec3f {
    if (envelope<0.001) { return deck; }
    var scale: vec2f = vec2f(3.69,5.17);
    var lattice: vec2f = cloud*scale+vec2f(0.14*sin(phase),0.0);
    var index: vec2f = floor(lattice);
    var h: f32 = hashCell(vec2i(index));
    if (h<0.19) { return deck; }
    var seed: f32 = hashCell(vec2i(index+vec2f(13.0,29.0)));
    var q: vec2f = fract(lattice)-vec2f(0.5);
    var edge: f32 = max(abs(q.x),abs(q.y));
    var taper: f32 = 1.0-smoothstep(0.403,0.49,edge);
    var weight: f32 = smoothstep(0.19,0.61,h)*envelope*taper;
    var origin: vec2f = q-vec2f(0.071,0.0)+vec2f(0.091,0.27)*(seed-0.5);
    var sunRay: vec2f = projection*scale*3.79;
    var path: vec2f = sunRay/(1.0+1.79*length(sunRay));
    var top: f32 = stormTop(origin,index,seed,phase);
    var nearest: f32 = stormTop(origin+path*0.117,index,seed,phase);
    var middle: f32 = stormTop(origin+path*0.33,index,seed,phase);
    var farTop: f32 = stormTop(origin+path*0.79,index,seed,phase);
    var shade: f32 = max(nearest-0.039,max(middle-0.19,farTop-0.46));
    var shadow: f32 = smoothstep(0.0,0.24,shade-top);
    var below: vec3f = deck*exp(-vec3f(2.43,2.11,1.53)*sun*shadow*weight);
    var cover: f32 = smoothstep(0.177,0.59,top);
    var slope: f32 = clamp(3.71*(top-nearest)+0.957*(top-middle),-1.0,1.0);
    var key: f32 = smoothstep(-0.23,0.87,slope+0.371*top);
    var diffuse: f32 = (0.041+0.27*top+0.89*key)*(1.0-0.83*shadow);
    var rim: f32 = max(0.0,slope)*(1.0-smoothstep(0.37,0.77,top));
    var iceCap: vec3f = vec3f(1.93,1.51,1.13)*diffuse+vec3f(1.79,1.67,1.49)*rim;
    var fill: vec3f = vec3f(0.039,0.081,0.169)*(0.47+top+0.21*key);
    return mix(below,fill+iceCap*sun*(1.0-0.89*occlusion),weight*cover);
}
// Recover sub-texel filaments at the final pixel by following the projected
// wind upstream. Only the cloud coordinates move. Ring shadows remain fixed.
// Preserve the original winds on the central meridian. Continue past
// the limb with matching slope, then overlap independent advected charts.
fn meridian(n: vec3f, axis: vec3f) -> f32 {
    return atan2(n.x,dot(n,vec3f(0.0,-axis.z,axis.y))+0.0000001);
}
fn stormX(n: vec3f, axis: vec3f, angle: f32, cone: f32) -> f32 {
    if (abs(angle)<=1.0471975512) { return n.x; }
    var radial: f32 = length(vec2f(n.x,dot(n,vec3f(0.0,-axis.z,axis.y))));
    var x: f32 = radial*sign(angle)*(0.8660254038+0.5*(abs(angle)-1.0471975512));
    return mix(n.x,x,cone);
}

fn atmosphere(n: vec3f, axis: vec3f, solar: vec3f, phase: f32, facing: f32, angle: f32, cone: f32) -> vec3f {
    var lat: f32 = dot(n,axis);
    var zonal: f32 = stormX(n,axis,angle,cone);
    var x: f32 = zonal/(0.57+0.43*sqrt(max(0.001,1.0-lat*lat)))+0.41*cos(phase);
    var polar: f32 = 1.0-smoothstep(0.54,0.96,abs(lat));
    var pos: vec2f = vec2f(255.5+77.0*x,63.5+53.0*lat);
    var path: vec2f = pos;
    var young: vec2f = pos;
    for (var i: i32 = 0;i<9;i++) {
        var stepV: vec2f = velocity(path);
        path -= 0.88*velocity(path-0.44*stepV);
        if (i==2) { young = path; }
    }
    // A shorter travel time for high cloud keeps the zonal belts legible.
    var jet: vec2f = mix(young,path,vec2f(0.76,0.41+0.30*polar));
    var parcel: vec2f = (jet-vec2f(255.5,63.5))/vec2f(77.0,53.0);
    parcel.y = mix(lat,parcel.y,0.17+0.83*polar);
    // Lift satellite vortices out of the advected belt. The upper cloud
    // parcel follows the shorter path and sweeps over the exposed eye.
    var eddyA: vec2f = vec2f(x-0.474-0.091*sin(phase),1.71*(lat-0.583));
    var eddyB: vec2f = vec2f(x+0.637-0.071*cos(phase),1.37*(lat+0.137));
    var lens: vec2f = eddyA;
    if (dot(eddyB,eddyB)<dot(eddyA,eddyA)) { lens = eddyB; }
    var lensRadius: f32 = length(lens);
    var funnel: f32 = exp(-41.0*lensRadius*lensRadius);
    var dragged: vec2f = spin(lens,(4.73+3.11*uniforms.shear)*funnel)-lens;
    parcel += dragged*vec2f(1.0,0.61);
    var vortex: vec2f = vec2f(parcel.x+0.063,1.77*(parcel.y-0.402));
    var swirl: f32 = exp(-11.5*dot(vortex,vortex));
    var uv: vec2f = spin(vortex,(4.5+3.1*uniforms.shear)*swirl)*vec2f(2.1,6.1);
    var eddy: vec2f = (path-young)*vec2f(0.034,0.069);
    var wave: f32 = turbulence(uv+eddy+vec2f(0.11*sin(phase),0.084*cos(phase)));
    var warp: vec2f = uv+vec2f(1.12,0.58)*(wave-0.5);
    var stripe: f32 = warp.y+0.19*turbulence(warp*vec2f(4.7,2.8));
    var whorl: f32 = turbulence(warp*vec2f(3.2,6.4)+1.57*eddy);
    var shade: f32 = 0.51+0.24*sin(4.8*stripe)+0.17*sin(14.6*stripe)+0.08*sin(47.0*stripe)+0.93*(whorl-0.5);
    var web: f32 = turbulence(8.11*warp+vec2f(whorl*1.77));
    var deepCobalt: vec3f = vec3f(0.022, 0.062, 0.22);
    var midSapphire: vec3f = vec3f(0.24, 0.56, 0.86);
    var warmOchre: vec3f = vec3f(1.08, 0.68, 0.30);
    var creamTop: vec3f = vec3f(1.26, 1.12, 0.94);

    var paint: vec3f = mix(deepCobalt, midSapphire, smoothstep(0.10, 0.62, shade));
    paint = mix(paint, warmOchre, smoothstep(0.46, 0.84, shade));
    paint = mix(paint, creamTop, smoothstep(0.76, 1.0, shade) * 0.78);
    paint += swirl * vec3f(1.42, 0.34, 0.075) * whorl;
    paint += vec3f(0.32, 0.085, 0.024) * smoothstep(0.56, 0.78, wave);
    paint *= 0.62 + 0.96 * web;
    paint += vec3f(0.085, 0.22, 0.36) * smoothstep(0.62, 0.88, web) * min(1.0, length(eddy) * 3.2);
    var coil: vec2f = spin(lens,(7.41+uniforms.shear*3.19)*funnel+phase);
    var steam: f32 = turbulence(17.7*coil+vec2f(0.17*wave)+0.18*eddy);
    var wake: f32 = smoothstep(0.31,0.81,steam+0.21*web);
    var hollow: f32 = exp(-79.7*lensRadius*lensRadius);
    var rimBand: f32 = exp(-48.1*abs(lensRadius-0.079+0.023*(steam-0.5)));
    var abyss: vec3f = mix(vec3f(0.013,0.027,0.143),vec3f(0.093,0.23,0.61),wake);
    paint = mix(paint,abyss,smoothstep(0.11,0.71,hollow));
    paint += vec3f(0.57,0.73,1.21)*rimBand*wake;
    var diffuse: f32 = dot(n,solar);
    var limb: f32 = max(0.0,1.0-facing);
    var day: f32 = smoothstep(-0.08,0.36,diffuse);
    var light: vec3f = vec3f(0.037,0.095,0.184)*(0.43+0.8*limb)+vec3f(1.75,1.18,0.92)*day*(0.24+max(0.0,diffuse));
    var sunlight: f32 = dot(axis,solar);
    var grazing: f32 = abs(sunlight);
    var ringShadow: f32 = -lat*sunlight/max(0.0009,sunlight*sunlight);
    var intercept: f32 = length(n+solar*ringShadow);
    var opacity: f32 = divisions(intercept,0.026)*smoothstep(0.0,0.11,ringShadow);
    var depth: f32 = 0.12+0.31*noise2(vec2f(intercept*16.0,3.7));
    var occlusion: f32 = (1.0-exp(-opacity*depth/(0.08+grazing)))*smoothstep(0.03,0.11,grazing);
    light *= vec3f(1.0)-occlusion*vec3f(0.86,0.78,0.62);
    // The compact upper parcel follows the numerical flow. Keep the
    // coordinates in the same projected chart as the deep pigments.
    var cloud: vec2f = (young-vec2f(255.5,63.5))/vec2f(77.0,53.0);
    cloud.x += 0.16*sin(7.0*cloud.y+phase);
    cloud += dragged*vec2f(0.671,0.411);
    var top: f32 = water(cloud);
    // Solve the intersection with a higher spherical shell toward the
    // light. Only condensed water in that path shades the lower deck.
    var elevation: f32 = max(0.0,diffuse);
    var t: f32 = sqrt(elevation*elevation+0.013)-elevation;
    var rise: vec3f = (n+solar*t)*0.99356-n;
    var driftX: f32 = rise.x;
    if (cone>0.0) {
        var nextAngle: f32 = meridian(n+rise,axis);
        nextAngle += 6.28318530718*floor(0.5+(angle-nextAngle)/6.28318530718);
        driftX = stormX(n+rise,axis,nextAngle,cone)-zonal;
    }
    var projection: vec2f = vec2f(driftX/(0.57+0.43*sqrt(max(0.001,1.0-lat*lat))),dot(rise,axis));
    // Trace from the deep deck to the cloud ceiling. Shear the shadow
    // through the same zonal displacement as the visible billows.
    projection.x += 0.16*(sin(7.0*(cloud.y+projection.y)+phase)-sin(7.0*cloud.y+phase));
    var nearby: f32 = water(cloud+projection*0.26);
    var middle: f32 = water(cloud+projection*0.58);
    var ceiling: f32 = water(cloud+projection);
    var column: f32 = 0.38*nearby+0.42*middle+0.20*ceiling;
    var cover: f32 = 1.0-exp(-column*(1.47+2.45*(1.0-elevation)));
    var slope: f32 = clamp((top-nearby)*2.8+(nearby-middle)*0.76,-0.83,1.0);
    var veil: f32 = (0.23+0.77*polar)*(0.34+0.66*smoothstep(0.22,0.72,wave));
    veil *= 1.0-0.83*hollow;
    var skylight: f32 = smoothstep(-0.34,0.13,diffuse);
    var silver: f32 = max(0.0,slope)*smoothstep(0.04,0.65,top);
    var upper: vec3f = mix(vec3f(0.21,0.47,0.86),vec3f(1.0,0.92,0.74),day);
    var lower: vec3f = paint*(0.56+0.87*whorl)*(1.0-0.86*veil*cover*(0.45+0.55*day));
    var color: vec3f = lower*light;
    color = cyclone(color,vec2f(x,lat),eddy,phase,day,occlusion,top*veil);
    var canopy: f32 = veil*top*(0.38+0.48*skylight);
    var litVapor: vec3f = upper*light*(0.64+0.37*top+0.77*slope);
    color = mix(color,litVapor,canopy);
    color += veil*silver*mix(vec3f(0.17,0.41,0.72),vec3f(1.19,0.87,0.57),day)
          *(0.054+skylight*0.42+0.25*day)*(1.0-0.85*occlusion);
    // High cloud towers break the contour of the upper shell. Trace
    // their lee shadows toward the sun in the same coordinates as water.
    var loft: f32 = smoothstep(0.53,0.87,top)*veil;
    var upwind: f32 = max(smoothstep(0.56,0.91,middle),smoothstep(0.56,0.91,ceiling));
    var coreShadow: f32 = smoothstep(0.33,0.89,nearby)*0.21+0.79*upwind;
    var shadeCloud: f32 = coreShadow*veil*(1.0-loft);
    var rake: f32 = smoothstep(-0.31,0.54,top-nearby+0.46*(top-middle));
    var head: vec3f = mix(vec3f(0.048,0.11,0.24),vec3f(1.57,1.29,1.03),day);
    var lightCone: f32 = (0.27+0.92*skylight)*(1.0-0.77*occlusion);
    var cells: f32 = noise2(cloud*vec2f(41.1,77.1)+vec2f(0.71*top));
    color *= 1.0-shadeCloud*skylight*(0.71-0.41*elevation);
    color += head*loft*lightCone*rake*(0.387+0.779*cells);
    color += vec3f(0.13,0.23,0.43)*wake*rimBand*(0.21+day);
    var activeBand: f32 = smoothstep(-0.094,0.19,diffuse)*(1.0-smoothstep(0.49,0.869,diffuse));
    activeBand *= (1.0-hollow)*(0.35+0.65*polar)*(0.81+0.19*top);
    var cellWind: vec2f = (young-pos)/vec2f(77.0,53.0);
    var lofted: vec2f = vec2f(x,lat)+0.19*cellWind+0.073*dragged;
    color = towers(color,lofted,projection,activeBand,skylight,occlusion,phase);
    // Near the equator, light from the lit inner ring reaches the dark
    // hemisphere. Keep the return strongest on the high cirrus.
    var equator: f32 = 1.0-smoothstep(0.04,0.61,abs(lat));
    color += vec3f(0.041,0.085,0.151)*equator*(1.0-day)*(0.33+uniforms.ice)*(0.33*paint+vec3f(top*veil));
    // Oblique rays cross more air. Preserve deep blue on the unlit limb
    // and scatter warm light above the evening terminator.
    // Seen through the tangent column, the upper haze loses contrast
    // before the denser cloud deck disappears over the limb.
    var airMass: vec3f = vec3f(0.39,0.64,1.08)*limb*limb;
    var scatter: vec3f = vec3f(1.0)-exp(-airMass);
    var haze: vec3f = mix(vec3f(0.021,0.099,0.31),vec3f(1.24,1.07,0.86),day);
    color = mix(color,haze,scatter*0.53);
    var twilight: f32 = exp(-7.6*abs(diffuse));
    color += vec3f(0.018,0.11,0.24)*pow(limb,3.0);
    var longPath: f32 = exp(-12.0*abs(diffuse-0.08));
    color *= exp(-vec3f(0.15,0.45,0.89)*longPath*(1.0-canopy));
    color += vec3f(0.026,0.053,0.097)*twilight*(0.25+0.72*whorl);
    color += vec3f(0.38,0.12,0.033)*longPath*(1.0-occlusion)*(0.11+canopy+silver*veil);
    color += vec3f(0.26,0.097,0.035)*day*limb*limb*(1.0-occlusion);
    // Buried storm light leaks through breaks in the cloud cover.
    var storm: vec2f = cloud*vec2f(3.6,8.0);
    var parcelID: vec2f = floor(storm);
    var birth: f32 = hashCell(vec2i(parcelID));
    var strikeTime: f32 = phase*4.0+41.0*birth;
    var pulse: f32 = pow(max(0.0,cos(strikeTime)),39.0);
    pulse += 0.67*pow(max(0.0,cos(strikeTime-0.53)),98.0);
    var center: vec2f = fract(storm)-vec2f(0.5);
    var charge: f32 = pulse*exp(-29.0*dot(center,center))*(1.0-day)*(1.0-top*0.81);
    var stormLight: f32 = smoothstep(0.61,0.89,birth)*charge;
    // A wider, attenuated return from the cloud base surrounds the fork.
    var backlight: f32 = exp(-13.0*dot(center,center))*pulse*(1.0-day)*smoothstep(0.68,0.94,birth);
    backlight *= 1.0-smoothstep(0.37,0.49,max(abs(center.x),abs(center.y)));
    color += vec3f(0.056,0.16,0.39)*backlight*(0.42+top)*(1.0-0.53*cover);
    if (stormLight>0.001) {
        // Trace pale, forked glimmers through the turbulent veil.
        var bend: f32 = center.x+0.93*center.y+0.18*(whorl-0.5);
        var fork: f32 = min(abs(bend),abs(bend-1.73*max(0.0,center.y)));
        var spark: f32 = exp(-24.0*fork)*smoothstep(0.35,0.70,web);
        color += vec3f(0.15,0.34,0.66)*stormLight*(0.82+6.6*spark);
    }
    return color+curtains(n,axis,phase,diffuse,facing);
}

// A small shepherd in the central division folds a wake around the
// two edges at different angular speeds. It casts a long shadow at equinox.
fn rings(color: vec3f, p: vec2f, tilt: f32, solar: vec3f, shepherd: vec3f, aa: f32, sight: vec3f, freeView: bool) -> vec4f {
    var plane: vec2f = vec2f(p.x,p.y/tilt);
    var r: f32 = length(plane);
    if (r < 1.12 || r > 2.87 || (!freeView && p.y > 0.0 && length(p) < 1.0)) { return vec4f(color,0.0); }
    var patchPos: vec3f = vec3f(p.x,p.y,-plane.y*sqrt(1.0-tilt*tilt));
    var umbra: f32 = length(patchPos+solar*max(0.0,-dot(patchPos,solar)));
    var shadow: f32 = smoothstep(0.986-1.17*aa,1.013+1.17*aa,umbra);
    var penumbra: f32 = exp(-41.0*abs(umbra-1.009));
    var width: f32 = aa*(0.78+abs(plane.y)/(r*tilt));
    var pathTilt: f32 = tilt;
    if (freeView) {
        pathTilt = max(0.012,abs(dot(vec3f(0.0,sqrt(1.0-tilt*tilt),tilt),sight)));
        width = aa*(0.78+abs(dot(patchPos,sight))/(r*max(0.012,sqrt(max(0.0,1.0-pathTilt*pathTilt)))*pathTilt));
    }
    var radial: vec2f = plane/r;
    var toMoon: vec2f = vec2f(shepherd.x,shepherd.y/tilt)/1.77;
    var along: f32 = dot(radial,vec2f(-toMoon.y,toMoon.x));
    var gapDistance: f32 = abs(r-1.77);
    var envelope: f32 = smoothstep(0.48,0.98,dot(radial,toMoon))*exp(-5.3*abs(along)-9.2*gapDistance);
    var ridge: f32 = sin(37.0*along+64.0*(r-1.77));
    var fold: f32 = envelope*(0.054*ridge+0.13*along);
    var orbit: f32 = r+fold;
    var coarse: f32 = noise2(vec2f(orbit*16.0,3.7));
    var braid: f32 = noise2(vec2f(orbit*84.0,4.6));
    var fine: f32 = noise2(vec2f(orbit*258.0,11.3));
    // A pixel spans several fine divisions on the foreshortened axis.
    fine = mix(fine,0.5,smoothstep(0.0031,0.009,width));
    braid = mix(braid,0.5,smoothstep(0.010,0.024,width));
    var ripple: f32 = sin(orbit*670.0+coarse*17.0)*(1.0-smoothstep(0.002,0.006,width));
    // Average subpixel gaps into each ringlet before the long slant path.
    var narrow: f32 = 1.0-smoothstep(0.006,0.027,width);
    var ridges: f32 = sin(orbit*197.71+2.17*coarse+1.37*braid);
    var clumps: f32 = noise2(vec2f(orbit*53.0,1.7));
    var density: f32 = clamp(0.06+0.41*coarse+0.32*braid+0.24*fine+0.16*ripple,0.0,1.0);
    density *= 1.0+narrow*(0.25*ridges+0.46*(clumps-0.5));
    var veil: f32 = divisions(orbit,width);
    var caustic: f32 = exp(-abs(abs(orbit-1.77)-0.081)*87.0);
    veil += caustic*(0.23+0.71*envelope);
    veil += 0.5*exp(-abs(r-2.565)*76.0)+0.2*exp(-abs(r-2.73)*29.0);
    veil += 0.57*exp(-abs(r-1.768)*138.0);
    var delta: vec3f = patchPos-shepherd;
    var occult: f32 = length(delta+solar*max(0.0,-dot(delta,solar)));
    var pen: f32 = 0.009+0.019*length(delta);
    var lit: f32 = smoothstep(0.057-pen,0.057+pen,occult);
    lit = mix(lit,1.0,smoothstep(1.4,2.0,length(delta)));
    shadow *= lit;
    // Small radial waves comb the gap edges into arcs of compressed ice.
    var ridgePhase: f32 = 247.0*gapDistance+3.0*ridge;
    var waves: f32 = cos(ridgePhase)*exp(-7.0*gapDistance);
    density *= 1.0+0.36*waves*(1.0-smoothstep(0.005,0.019,width));
    // Two streams of magnetically lifted dust rotate through the rings.
    // Cartesian coordinates keep the spoke field continuous at the azimuth seam.
    var sweep: vec2f = spin(radial,6.28318530718*fract(uniforms.time));
    var streak: f32 = noise2(42.0*sweep+vec2f(2.81*orbit,3.21*orbit));
    var needles: f32 = noise2(138.0*sweep+vec2f(4.67*orbit));
    var spokes: f32 = smoothstep(0.53,0.88,0.76*streak+0.24*needles);
    spokes *= smoothstep(1.33,1.68,r)*(1.0-smoothstep(1.82,2.11,r));
    spokes *= 1.0-smoothstep(0.007,0.027,width);
    density *= 1.0-0.25*spokes*shadow;
    // Interleaved ice streams orbit on opposite sides of the resonances.
    // Filter the compressed axis so bright clumps survive camera banking.
    var drift: vec2f = spin(sweep,6.28318530718*fract(uniforms.time));
    var chain: f32 = mix(noise2(sweep*48.0+vec2f(196.0*orbit)),noise2(drift*29.0+vec2f(orbit*165.0)),smoothstep(1.76,1.8,r));
    var resolve: f32 = 1.0-smoothstep(0.004,0.019,width);
    density *= 1.0+resolve*0.69*(chain-0.5);
    var grain: f32 = noise2(sweep*88.0+vec2f(240.0*orbit));
    var tint: vec3f = mix(vec3f(0.26, 0.54, 0.82), vec3f(1.06, 0.82, 0.58), smoothstep(0.20, 0.78, coarse));
    var iceLight: vec3f = vec3f(0.006, 0.015, 0.034) + vec3f(2.05, 1.72, 1.32) * shadow * (0.50 + 0.34 * p.x / r);
    iceLight += vec3f(0.085, 0.16, 0.30) * shadow + vec3f(0.397, 0.154, 0.031) * penumbra;
    var forward: f32 = pow(max(0.0, dot(radial, normalize(solar.xy))), 7.0);
    var glints: f32 = smoothstep(0.74, 0.99, grain) * resolve;
    iceLight += vec3f(1.95, 1.62, 1.24) * shadow * glints * (0.52 + 2.4 * forward + caustic);
    iceLight += vec3f(0.068, 0.15, 0.34) * (1.0 - shadow) * (1.0 - smoothstep(1.18, 1.86, r));
    iceLight += vec3f(0.36, 0.17, 0.056) * shadow * forward * exp(-2.7 * density);
    iceLight += vec3f(0.036, 0.088, 0.18) * spokes * (1.0 - shadow);
    iceLight += shadow * vec3f(0.95, 0.72, 0.36) * caustic * (0.45 + 4.1 * envelope);
    // Increased path through the thin ice sheet at grazing angles.
    var tau: f32 = max(0.0,veil*density)*(0.31+0.63*uniforms.ice);
    var extinction: f32 = 1.0-exp(-tau/(0.093+pathTilt));
    iceLight *= 0.803+0.197*shadow;
    return vec4f(mix(color,tint*iceLight*(0.28+1.50*density),extinction),extinction);
}

fn moon(sky: vec3f, q: vec2f, size: f32, sun: vec3f, aa: f32, offset: vec3f, sight: vec3f) -> vec4f {
    var xy: vec2f = q/size;
    var r: f32 = length(xy);
    if (rigChanged()) { r = length(offset)/size; }
    if (r > 1.1) { return vec4f(sky,0.0); }
    var n: vec3f = vec3f(xy,sqrt(max(0.0,1.0-r*r)));
    if (rigChanged()) {
        n = offset/size-sight*sqrt(max(0.0,1.0-r*r));
        xy = n.xy;
    }
    var s: vec2f = n.xy*4.9+vec2f(1.0,0.3)*n.z;
    var crater: f32 = turbulence(s);
    var relief: f32 = crater-turbulence(s+sun.xy*0.16);
    // A depression's far wall catches the sun while its near wall faces
    // inward. Reverse that slope on the raised ejecta lip.
    var cells: f32 = 2.6+smoothstep(0.08,0.21,size);
    var tile: vec2f = (xy+0.26*n.z*vec2f(1.0,0.6))*cells;
    var index: vec2f = floor(tile);
    var seed: f32 = hashCell(vec2i(index+vec2f(24.0,17.0)));
    var off: vec2f = fract(tile)-vec2f(0.5)-0.22*(vec2f(seed,hashCell(vec2i(index)))-vec2f(0.5));
    var bowl: f32 = length(off)/(0.084+0.207*seed);
    var footprint: f32 = aa*cells/size;
    var lip: f32 = 1.0-smoothstep(0.78,1.18+0.21*footprint,bowl);
    var floorLight: f32 = 1.0-smoothstep(0.38,0.91,bowl);
    var scarp: f32 = smoothstep(0.23,0.74,bowl)*lip;
    var rim: f32 = (1.0-lip)*(1.0-smoothstep(1.02,1.29,bowl));
    var attenuation: f32 = 1.0-smoothstep(0.055,0.23,footprint);
    var slope: f32 = dot(off,sun.xy)/max(length(off),0.002);
    relief += 0.57*attenuation*slope*(rim-scarp);
    crater *= 1.0+attenuation*(0.26*rim-0.21*floorLight);
    var beam: f32 = max(dot(n,sun)+0.94*relief,0.0);
    var color: vec3f = (vec3f(0.023,0.058,0.097)+vec3f(2.3,1.57,0.93)*beam)*(0.2+crater*crater);
    color += vec3f(0.11,0.27,0.38)*exp(-56.0*abs(1.0-r));
    var opacity: f32 = 1.0-smoothstep(1.0-aa/size,1.0+aa/size,r);
    return vec4f(mix(sky,color,opacity),opacity);
}

// Telecentric at rest. Open the cone gradually and compensate the
// projected limb at the focus plane while the lens changes.
fn orbitBlend() -> f32 {
    var turn: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var offset: vec3f = -viewMatrix[3].xyz;
    var position: vec3f = vec3f(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    var shift: f32 = length(position-vec3f(0.0,0.0,5.0));
    return smoothstep(0.0,1.0,max(turn,shift*0.5));
}
fn orbitalVector(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}
fn orbitEye(focal: f32) -> vec3f {
    return orbitalVector(-viewMatrix[3].xyz)*(focal/5.0);
}
fn frameVector(p: vec3f, bankAngle: f32) -> vec3f {
    return vec3f(spin(p.xy,-bankAngle),p.z);
}
fn toFilm(v: vec3f) -> vec3f {
    return viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y+viewMatrix[2].xyz*v.z;
}

// Test the silhouettes before shading. The depth pair stores the
// nearest intersection and its moon radius, or the previous hit.
fn satelliteHit(prev: vec2f, rel: vec3f, ray: vec3f, r: f32, nearT: f32, scale: f32) -> vec2f {
    var along: f32 = -dot(rel,ray);
    var offset: vec3f = rel+along*ray;
    var d2: f32 = dot(offset,offset);
    var radius: f32 = r*scale;
    if (d2>1.21*radius*radius) { return prev; }
    var hit: f32 = along-sqrt(max(0.0,radius*radius-d2));
    if (hit<nearT || hit>=prev.x) { return prev; }
    return vec2f(hit,r);
}

// The three sky charts share a world direction. Fade each one before
// it turns edge on, keeping the original field across the front view.
fn canopy(direction: vec3f, drift: vec2f, footprint: f32, phase: f32, focal: f32) -> vec3f {
    var weight: vec3f = smoothstep(vec3f(0.45),vec3f(0.84),abs(direction));
    weight /= max(0.001,weight.x+weight.y+weight.z);
    weight = mix(vec3f(0.0,0.0,1.0),weight,orbitBlend());
    var result: vec3f = vec3f(0.0);
    if (weight.z>0.0) {
        var stars: vec2f = direction.xy*(focal/max(0.0001,abs(direction.z)))-drift;
        if (direction.z>0.0) { stars += vec2f(3.5,-5.7); }
        result += weight.z*starfield(stars,footprint,phase);
    }
    if (weight.x>0.0) {
        var stars: vec2f = direction.zy*(focal/abs(direction.x))+vec2f(1.9*sign(direction.x),0.77)-drift;
        result += weight.x*starfield(stars,footprint,phase);
    }
    if (weight.y>0.0) {
        var stars: vec2f = direction.xz*(focal/abs(direction.y))+vec2f(-2.3,4.1*sign(direction.y))-drift;
        result += weight.y*starfield(stars,footprint,phase);
    }
    return result;
}
fn draw(pixel: vec2f) -> vec4f {
    var phase: f32 = fract(uniforms.time)*6.28318530718;
    var px: f32 = max(1.0,1.19*uniforms.resolution.y/uniforms.resolution.x)/uniforms.resolution.y;
    var uv: vec2f = (pixel-0.5*uniforms.resolution)*px;
    var center: vec2f = vec2f(-0.12+0.43*(uniforms.travel-0.5),0.04+0.046*sin(2.0*phase));
    var size: f32 = 0.306+0.174*uniforms.approach;
    var roll: f32 = 0.16+0.26*uniforms.bank;
    var tilt: f32 = 0.142+0.162*uniforms.inclination;
    var p: vec2f = spin((uv-center)/size,-roll);
    var focal: f32 = 1.6;
    var cone: f32 = orbitBlend();
    var scaleLens: f32 = rigFov()*focal/sqrt(focal*focal-cone*cone*size*size);
    var forward: vec3f = orbitalVector(vec3f(0.0,0.0,-1.0));
    var film: vec3f = orbitalVector(vec3f(uv*scaleLens,0.0));
    var focalPoint: vec3f = orbitEye(focal)+forward*focal+film;
    var eye: vec3f = orbitEye(focal);
    var aim: vec3f = forward;
    if (dot(eye,eye)>0.0001) { aim = normalize(-eye); }
    var way: vec3f = mix(aim,forward+film/focal,cone);
    var worldRay: vec3f = normalize(way);
    var bodyRay: vec3f = frameVector(worldRay,roll);
    var planePoint: vec3f = frameVector(focalPoint-vec3f(center,0.0),roll);
    var spread: f32 = cone/(focal*max(0.0001,length(way)));
    var startT: f32 = -1.0/max(0.0001,spread);
    var q: vec3f = planePoint/size;
    var nearest: f32 = -dot(q,bodyRay);
    var impact: vec3f = q+bodyRay*nearest;
    var radius: f32 = length(p);
    if (rigChanged()) {
        radius = length(impact);
    }
    var nearT: f32 = startT/size;
    var divergence: f32 = spread*size;
    var front: f32 = nearest-sqrt(max(0.0,1.0-radius*radius));
    // Close to the cloud tops the eye can cross the near intersection.
    // The visible path through the cloud shrinks to zero on the way out.
    var cloudCover: f32 = 1.0;
    var localLayer: f32 = 0.0;
    if (rigChanged() && nearest-nearT<1.25) {
        var exitT: f32 = 2.0*nearest-front;
        var pathLength: f32 = max(0.0,exitT-max(nearT,front));
        // Fade the tangent sample on both sides of the limb. Narrow
        // the transition before the eye reaches the inner ring edge.
        cloudCover = mix(smoothstep(0.0,0.12,pathLength),1.0,smoothstep(0.3,0.48,nearest-nearT));
        if (front<nearT && exitT>=nearT) {
            localLayer = smoothstep(0.78,0.91,length(q+nearT*bodyRay));
        }
    }
    if (front<nearT) {
        // An eye inside the sphere sees the exit. Outside, both hits
        // can be behind the lens and must leave the sky and ice clear.
        front = 2.0*nearest-front;
        if (front<nearT) { radius = 100.0; }
    }
    var solid: f32 = 10000.0;
    if (radius<1.0 && cloudCover>=1.0) { solid = front; }
    var aa: f32 = px/size;
    var baseAA: f32 = aa;
    if (rigChanged()) {
        baseAA *= scaleLens;
        aa = baseAA*max(0.005,1.0+nearest*divergence);
    }
    var axis: vec3f = vec3f(0.0,sqrt(1.0-tilt*tilt),tilt);
    var direction: vec2f = spin(vec2f(1.0,0.0),0.29+0.17*sin(phase));
    var solar: vec3f = normalize(vec3f(direction,-0.47));
    var source: vec2f = direction*(0.90+0.23*uniforms.eclipse);
    var flare: vec2f = p-source;
    var transit: f32 = length(source);
    var visible: f32 = 1.0;
    if (rigChanged()) {
        var sun: vec2f = center+spin(size*source,roll);
        var sunView: vec3f = toFilm(vec3f(sun,-focal));
        visible = smoothstep(0.0,0.1,-sunView.z);
        var spot: vec2f = sunView.xy*(focal/max(0.001,-sunView.z));
        flare = spin((uv*rigFov()-spot)/size,-roll);
        var filmSun: vec3f = orbitalVector(vec3f(spot*(scaleLens/rigFov()),0.0));
        var offset: vec3f = frameVector(orbitEye(focal)+forward*focal+filmSun-vec3f(center,0.0),roll)/size;
        var lightRay: vec3f = frameVector(normalize(mix(aim,forward+filmSun/focal,cone)),roll);
        transit = length(offset-lightRay*dot(offset,lightRay));
        if (dot(offset,lightRay)>-nearT) { transit = 2.0; }
    }
    var d: f32 = length(flare);
    var shine: f32 = (0.34+1.55*uniforms.corona)*visible*smoothstep(0.95,1.044,transit);
    var reveal: f32 = smoothstep(0.907,1.022,transit);
    var scatter: f32 = visible*exp(-5.1*d);
    var color: vec3f = vec3f(0.0);
    var orbit: vec2f = 1.77*spin(vec2f(1.0,0.0),2.0*phase-0.97);
    var shepherd: vec3f = vec3f(orbit.x,orbit.y*tilt,-orbit.y*axis.y);
    var hitMoon: vec2f = vec2f(solid,0.0);
    var rock: vec3f = vec3f(0.0);
    var rockLight: vec3f = solar;
    var rockAA: f32 = aa;
    var distant: bool = false;
    if (rigChanged()) {
        // Open the cone about the focus plane. Scale each outer orbit
        // with its projected footprint, retaining its relative parallax.
        var farZ: f32 = -6.0;
        var farScale: f32 = (1.0-cone*farZ*size/focal)*scaleLens/rigFov();
        var pivot: vec2f = spin(center,-roll)/size;
        var a: vec2f = vec2f(1.45+0.53*sin(phase),0.61+0.18*cos(phase));
        var b: vec2f = vec2f(-1.53+0.52*cos(phase),0.45+0.09*sin(phase));
        var minor: vec3f = q-vec3f((a+pivot)*farScale-pivot,farZ);
        var major: vec3f = q-vec3f((b+pivot)*farScale-pivot,farZ);
        // The transit moon clears even the near side of the shepherd orbit.
        var inner: vec3f = q-vec3f(0.75*cos(phase),0.58*sin(phase)-0.28,1.91);
        hitMoon = satelliteHit(hitMoon,minor,bodyRay,0.096,nearT,farScale);
        hitMoon = satelliteHit(hitMoon,major,bodyRay,0.22,nearT,farScale);
        hitMoon = satelliteHit(hitMoon,inner,bodyRay,0.077,nearT,1.0);
        hitMoon = satelliteHit(hitMoon,q-shepherd,bodyRay,0.057,nearT,1.0);
        if (hitMoon.y>0.0) {
            rock = minor;
            if (hitMoon.y==0.22) { rock = major; }
            if (hitMoon.y==0.077) { rock = inner; }
            if (hitMoon.y==0.057) {
                rock = q-shepherd;
                var umbra: f32 = length(shepherd+solar*max(0.0,-dot(shepherd,solar)));
                rockLight = solar*mix(0.19,1.0,smoothstep(0.92,1.08,umbra));
            }
            var along: f32 = -dot(rock,bodyRay);
            rock += along*bodyRay;
            rockAA = baseAA*max(0.005,1.0+along*divergence);
            if (hitMoon.y>=0.096) {
                rock /= farScale;
                rockAA /= farScale;
                distant = bodyRay.z<0.0;
            }
        }
    }
    if (radius > 1.0-aa || cloudCover<1.0) {
        if (rigChanged()) {
            var skyRay: vec3f = normalize(forward*focal+orbitalVector(vec3f(uv*rigFov(),0.0)));
            color = canopy(skyRay,0.19*center,px*rigFov(),phase,focal);
            if (distant) { color = moon(color,rock.xy,hitMoon.y,rockLight,rockAA,rock,bodyRay).rgb; }
        } else {
            color = starfield(uv-0.19*center,px,phase);
            color = moon(color,p-vec2f(1.45+0.53*sin(phase),0.61+0.18*cos(phase)),0.096,solar,aa,vec3f(0.0),bodyRay).rgb;
            color = moon(color,p-vec2f(-1.53+0.52*cos(phase),0.45+0.09*sin(phase)),0.22,solar,aa,vec3f(0.0),bodyRay).rgb;
        }
        color += vec3f(1.0,0.56,0.25)*shine*(0.036/(0.003+d*d)+22.0*exp(-520.0*d));
        // Radial filaments surround the eclipsed photosphere.
        var radial: vec2f = flare/max(0.0001,d);
        var rays: f32 = turbulence(radial*12.0+vec2f(cos(phase),sin(phase))*0.55);
        var core: f32 = exp(-44.0*max(0.0,d-0.049));
        color += vec3f(1.0,0.61,0.22)*(18.0*core*shine+1.17*scatter);
        color += vec3f(1.0,0.52,0.13)*exp(-4.6*d)*pow(rays,4.7)*(2.2+12.0*reveal)*visible;
        color += vec3f(0.69,0.22,0.062)*exp(-1.78*d)*pow(rays,9.0)*1.8*visible;
    }
    if (radius < 1.0+aa) {
        var n: vec3f = vec3f(p,sqrt(max(0.0,1.0-dot(p,p))));
        var facing: f32 = n.z;
        var angle: f32 = 0.0;
        if (rigChanged()) {
            n = normalize(q+front*bodyRay);
            if (localLayer>=1.0) { n = normalize(q+nearT*bodyRay); }
            facing = abs(dot(n,bodyRay));
            angle = meridian(n,axis);
        }
        // A ray facing into the planet still sees the local cloud,
        // not the far side of the sphere when the lens first dips inside.
        // Both fade over the seam at the back. All of them take one call.
        // Direct3D would write out a loop whose length it knows.
        var local: bool = localLayer>0.0 && localLayer<1.0;
        var surface: vec3f = vec3f(0.0);
        var bank: vec3f = vec3f(0.0);
        for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
            if (i==2) {
                if (!local) { break; }
                n = normalize(q+nearT*bodyRay);
                facing = abs(dot(n,bodyRay));
                angle = meridian(n,axis);
            }
            var seam: bool = i%2==1;
            if (!seam || abs(angle)>2.70526034) {
                var bearing: f32 = angle;
                if (seam) { bearing = angle-sign(angle)*6.28318530718; }
                var cloud: vec3f = atmosphere(n,axis,solar,phase,facing,bearing,cone);
                if (seam) { cloud = mix(bank,cloud,0.5*smoothstep(2.70526034,3.14159265,abs(angle))); }
                bank = cloud;
            }
            if (i==1) { surface = bank; }
            if (i==3) { surface = mix(surface,bank,localLayer); }
        }
        color = mix(color,surface,cloudCover*(1.0-smoothstep(1.0-aa,1.0+aa,radius)));
    }
    var grazing: f32 = max(0.0,dot(p/max(0.001,radius),direction));
    // Near the cloud tops only part of the atmospheric column is in
    // front of the eye. Integrate a Gaussian about the tangent point.
    // For outward rays use density at the eye and the scaled erfc tail.
    var airRadius: f32 = radius;
    var column: vec3f = vec3f(1.0);
    if (rigChanged()) {
        let along: f32 = nearest-nearT;
        if (along < 1.25) {
            let x: vec3f = abs(along)*sqrt(vec3f(54.0,192.0,33.0));
            let tail: vec3f = vec3f(0.5)/(0.79788456*x+sqrt(vec3f(1.0)+0.2074161*x*x));
            if (along < 0.0) {
                impact -= bodyRay*along;
                airRadius = length(impact);
                column = tail;
            } else {
                column -= tail*exp(-0.5*x*x);
            }
        }
        grazing = max(0.0,dot(impact.xy/max(0.001,airRadius),direction));
    }
    var rim: f32 = abs(1.0-airRadius);
    var altitude: f32 = max(0.0,airRadius-1.0);
    var tangent: f32 = column.x*exp(-54.0*altitude)*smoothstep(0.986,1.002,airRadius);
    var scatterDepth: vec3f = vec3f(0.32,0.77,1.59)*tangent;
    color *= exp(-scatterDepth);
    color += vec3f(0.09,0.47,1.0)*(vec3f(1.0)-exp(-scatterDepth))*(0.11+0.94*grazing);
    color += vec3f(0.22,0.63,1.0)*(column.y*exp(-rim*192.0))*(0.079+1.01*grazing);
    color += vec3f(3.1,1.2,0.53)*(column.z*exp(-rim*33.0))*scatter*(1.52+shine);
    if (rigChanged()) {
        // Filter in the projected direction normal to the rings. Offset
        // both the origin and slope so each subpixel has its own plane hit.
        var disk: vec4f = vec4f(0.0);
        if (hitMoon.y>0.0 && !distant) {
            disk = moon(vec3f(0.0),rock.xy,hitMoon.y,rockLight,rockAA,rock,bodyRay);
        }
        var slant: f32 = dot(axis,bodyRay);
        var height: f32 = dot(axis,q);
        var blend: f32 = 1.0-smoothstep(0.055,0.10,abs(slant));
        var span: f32 = baseAA*blend*sqrt(max(0.0,1.0-slant*slant));
        var under: vec3f = color;
        color = vec3f(0.0);
        var weight: f32 = 1.0;
        if (blend>0.0) { weight = 0.25; }
        for (var j: f32 = 0.5; j<4.0; j+=1.0) {
            var shift: f32 = span*(j*0.25-0.5);
            var slope: f32 = slant+shift*divergence;
            var band: vec4f = vec4f(under,0.0);
            var cover: f32 = 0.0;
            if (abs(slope)>0.000001) {
                var distanceToRing: f32 = -(height+shift)/slope;
                if (distanceToRing>=nearT && distanceToRing<solid) {
                    var aperture: f32 = max(0.005,1.0+distanceToRing*divergence);
                    var patchPoint: vec3f = q+distanceToRing*bodyRay+axis*(shift*aperture);
                    band = rings(under,patchPoint.xy,tilt,solar,shepherd,baseAA*aperture,bodyRay,true);
                    if (distanceToRing<hitMoon.x) { cover = cone; }
                }
            }
            var overIce: vec3f = disk.rgb+(1.0-disk.a)*band.rgb;
            var underIce: vec3f = band.rgb+(disk.rgb-disk.a*under)*(1.0-band.a);
            color += weight*mix(overIce,underIce,cover);
            if (blend<=0.0) { break; }
        }
        if (radius<1.0 && cloudCover<1.0) { color = mix(color,under,cloudCover); }
    } else {
        color = rings(color,p,tilt,solar,shepherd,aa,bodyRay,false).rgb;
        if (shepherd.z > 0.0 || radius > 1.0-aa) {
            var umbra: f32 = length(shepherd+solar*max(0.0,-dot(shepherd,solar)));
            var lightDir: vec3f = solar*mix(0.19,1.0,smoothstep(0.92,1.08,umbra));
            var satellite: vec3f = moon(color,p-shepherd.xy,0.057,lightDir,aa,vec3f(0.0),bodyRay).rgb;
            var exposed: f32 = max(smoothstep(1.0-aa,1.0+aa,radius),smoothstep(-0.1,0.0,shepherd.z));
            color = mix(color,satellite,exposed);
        }
        color = moon(color,p-vec2f(0.75*cos(phase),0.58*sin(phase)-0.28),0.077,solar,aa,vec3f(0.0),bodyRay).rgb;
    }
    var lens: vec2f = spin(flare,roll);
    color += vec3f(0.97,0.46,0.26)*shine*(0.32*exp(-196.0*abs(lens.y)-1.42*abs(lens.x))+0.58*exp(-d*13.1));
    // A partial path at the lens has no opaque stop. Hand its coverage
    // to drift in a separate half-float exponent above all scene depths.
    if (radius<1.0 && cloudCover<1.0) {
        return vec4f(color,8192.0*(1.0+cloudCover));
    }
    if (rigChanged()) { return vec4f(color,solid*size); }
    return vec4f(color,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
