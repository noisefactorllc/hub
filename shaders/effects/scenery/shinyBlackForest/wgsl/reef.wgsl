// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var shapeTex: texture_2d<f32>;
@group(0) @binding(2) var bedTex: texture_2d<f32>;
@group(0) @binding(3) var boundsTex: texture_2d<f32>;

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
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

fn spectrum(t: f32) -> vec3f {
    var a: f32 = 6.2831853*(t+uniforms.hue-0.5);
    var blue: f32 = 0.5+0.5*cos(a);
    var rose: f32 = pow(max(0.0,sin(a)),5.0);
    return mix(vec3f(0.32,0.018,1.0),vec3f(0.005,0.83,1.0),blue*blue)+rose*vec3f(0.93,0.008,0.07);
}

fn bedOrigin(eye: vec3f) -> vec2f {
    // Move the relief cache by whole texels so the bed, glass and
    // scattered light sample the same world positions as the view turns.
    var base: vec2f = eye.xz;
    if (rigChanged()) {
        var heading: vec3f = rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
        // Extend coverage beneath the lens before the near plates enter view.
        let rail = 2.1+4.8*uniforms.altitude;
        let lead = smoothstep(0.83,min(3.4,rail),eye.y);
        base += mix(vec2f(0.0,-256.0/12.0),vec2f(8.0*heading.x,20.0*(heading.z-1.0)),lead);
    }
    return floor(base*12.0)/12.0;
}

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. Keep the first touch continuous.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

fn sideWeight(ray: vec3f) -> f32 {
    var side: f32 = abs(ray.x)/max(0.0001,length(ray.xz));
    return rigBlend()*smoothstep(0.61,0.79,side);
}

fn meridian(v: vec3f, axis: vec2f) -> vec3f {
    return vec3f(dot(v.xz,vec2f(axis.y,-axis.x)),v.y,dot(v.xz,axis));
}

fn camera(phase: f32) -> vec3f {
    var eye: vec3f = vec3f(44.0*(uniforms.travel-0.5),2.1+4.8*uniforms.altitude,8.0*(uniforms.approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0); }
    return eye;
}

fn sight(uv: vec2f, phase: f32) -> vec3f {
    if (rigChanged()) {
        var film: vec2f = uv*rigFov();
        var local: vec3f = normalize(vec3f(film.x+0.105*sin(phase),film.y+0.062-0.11*uniforms.altitude,1.08));
        return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    }
    return normalize(vec3f(uv.x+0.105*sin(phase),uv.y+0.062-0.11*uniforms.altitude,1.08));
}
// A black crystal is the intersection of four pairs of diagonal planes.
// Defer the optical work until the nearest facet is known.
struct Hit { t: f32, index: i32, }
fn diagonals(p: vec3f) -> vec4f {
    return vec4f(p.x+p.y,p.x-p.y,-p.x+p.y,-p.x-p.y)+vec4f(p.z);
}

fn crystal(best: Hit, eye: vec3f, ray: vec3f, index: i32) -> Hit {
    var sphere: vec4f = textureLoad(shapeTex,vec2i(0,index),0);
    var delta: vec3f = eye-sphere.xyz;
    var along: f32 = clamp(-dot(delta,ray),0.0,best.t);
    var gap: vec3f = delta+ray*along;
    if (dot(gap,gap)>sphere.w) { return best; }
    var U: vec4f = textureLoad(shapeTex,vec2i(1,index),0);
    var V: vec4f = textureLoad(shapeTex,vec2i(2,index),0);
    var W: vec4f = textureLoad(shapeTex,vec2i(3,index),0);
    var o: vec3f = vec3f(dot(delta,U.xyz),dot(delta,V.xyz),dot(delta,W.xyz));
    var d: vec3f = vec3f(dot(ray,U.xyz),dot(ray,V.xyz),dot(ray,W.xyz));
    var a: vec4f = diagonals(o);
    var b: vec4f = diagonals(d);
    var side: vec4f = 2.0*step(vec4f(0.0),b)-vec4f(1.0);
    var ib: vec4f = side/max(abs(b),vec4f(0.0000001));
    var nearT: vec4f = (-side-a)*ib;
    var farT: vec4f = (side-a)*ib;
    var t: f32 = max(max(nearT.x,nearT.y),max(nearT.z,nearT.w));
    if (t<0.001 || t>=best.t || t>min(min(farT.x,farT.y),min(farT.z,farT.w))) { return best; }
    return Hit(t,index);
}

fn intersectsBranch(eye: vec3f, inv: vec3f, limit: f32, row: i32) -> bool {
    var a: vec3f = (textureLoad(boundsTex,vec2i(0,row),0).xyz-eye)*inv;
    var b: vec3f = (textureLoad(boundsTex,vec2i(1,row),0).xyz-eye)*inv;
    var lo: vec3f = min(a,b);
    var hi: vec3f = max(a,b);
    return max(0.0,max(lo.x,max(lo.y,lo.z))) <= min(limit,min(hi.x,min(hi.y,hi.z)));
}

fn garden(eye: vec3f, ray: vec3f, limit: f32) -> Hit {
    var best: Hit = Hit(limit,-1);
    var inv: vec3f = (2.0*step(vec3f(0.0),ray)-vec3f(1.0))/max(abs(ray),vec3f(0.0000001));
    // Each grove owns a hierarchy shared by primary and reflected rays.
    // Cull the opposite half-space before fetching any of its bounds.
    // Keep this loop. Two inlined calls hung the GPU on Apple hardware.
    for (var bank = 0; bank < 2; bank++) {
        if (bank == 1 && (!rigChanged() || min(eye.z,eye.z+ray.z*best.t) > -2.0)) { break; }
        if (bank == 0 && max(eye.z,eye.z+ray.z*best.t) < -2.0) { continue; }
        let branchBase = 213*bank;
        let shapeBase = 1486*bank;
        // Near root clusters can mask most of a crown. Resolve them first
        // so the remaining bounds tests can reject the occluded branches.
        for (var group: i32 = 0; group < 6; group++) {
            if (!intersectsBranch(eye,inv,best.t,branchBase+177+group)) { continue; }
            var last: i32 = min(group*4+4,22);
            for (var i: i32 = group*4; i < last; i++) {
                if (!intersectsBranch(eye,inv,best.t,branchBase+150+i)) { continue; }
                for (var j: i32 = 0; j < 13; j++) { best = crystal(best,eye,ray,shapeBase+1200+i*13+j); }
            }
        }
        for (var i: i32 = 0; i < 5; i++) {
            if (!intersectsBranch(eye,inv,best.t,branchBase+172+i)) { continue; }
            for (var j: i32 = 0; j < 6; j++) {
                var branch: i32 = i*6+j;
                if (!intersectsBranch(eye,inv,best.t,branchBase+183+branch)) { continue; }
                for (var leaf: i32 = 0; leaf < 5; leaf++) {
                    var row: i32 = branch*5+leaf;
                    if (!intersectsBranch(eye,inv,best.t,branchBase+row)) { continue; }
                    for (var m: i32 = 0; m < 8; m++) { best = crystal(best,eye,ray,shapeBase+row*8+m); }
                }
            }
        }
    }
    return best;
}

// Convolve each strip with the reflected pixel cone. A polished bevel
// can turn through an entire light source inside a single pixel.
fn stripLight(distanceToStrip: f32, width: f32, spread: f32) -> f32 {
    var filtered: f32 = width+spread;
    return exp(-abs(distanceToStrip)/filtered)*width/filtered;
}

fn studio(r: vec3f, phase: f32, spread: f32) -> vec3f {
    var az: f32 = r.x+0.43*r.z+0.28*sin(phase);
    var band: f32 = r.y+0.21*r.x-0.16*r.z;
    var soft: f32 = exp(-9.0*abs(band-0.54));
    var strip: f32 = stripLight(band-0.54,0.00465,spread)+0.62*stripLight(band-0.59,0.00313,spread);
    var blade: f32 = stripLight(az+0.21,0.0082,spread)*smoothstep(-0.3,0.5,r.y);
    // A broad, shaded source gives the facets a silver shoulder between glints.
    var panel: f32 = smoothstep(0.08,0.14+spread,band)*(1.0-smoothstep(0.14,0.47,band));
    var ribs: f32 = 0.67+0.33*cos(33.0*az)/(1.0+360.0*spread*spread);
    var pearl: vec3f = vec3f(0.46,0.67,0.98)*panel*ribs*(0.074+0.14*smoothstep(-0.38,0.1,az));
    return pearl+vec3f(0.61,0.76,1.0)*(0.043*soft+4.6*strip+5.8*blade)
        +spectrum(0.36+0.19*r.x)*(0.11*stripLight(r.y+0.32,0.0256,spread)+2.1*stripLight(az-0.53,0.00658,spread));
}

// Project the reflected ray onto the moving fracture field. The same
// height and radiance atlas lights the floor, its mist and its reflection.
fn reflectedBed(p: vec3f, r: vec3f, origin: vec2f, phase: f32) -> vec3f {
    if (r.y >= -0.015 || p.y < 0.0) { return vec3f(0.0); }
    var t: f32 = -p.y/r.y;
    var position: vec2f = p.xz+t*r.xz;
    var xy: vec2f = (position-origin)*12.0+vec2f(255.5,-0.5);
    var border: f32 = max(abs(xy.x-255.5),abs(xy.y-255.5));
    if (border >= 254.0) { return vec3f(0.0); }
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var a: f32 = mix(textureLoad(bedTex,i,0).g,textureLoad(bedTex,i+vec2i(1,0),0).g,f.x);
    var b: f32 = mix(textureLoad(bedTex,i+vec2i(0,1),0).g,textureLoad(bedTex,i+vec2i(1,1),0).g,f.x);
    var light: f32 = mix(a,b,f.y);
    var fade: f32 = (1.0-smoothstep(211.0,254.0,border))*smoothstep(0.015,0.21,-r.y);
    var tint: vec3f = spectrum(0.48+0.29*sin(position.x*0.21+phase));
    return tint*uniforms.power*fade*(0.14+0.92*uniforms.fissure)*light*(0.32+2.1*light);
}

// Evaluate a pair of opposing polished fractures in each facet's tangent
// frame. Their glints are convolved with the footprint before exposure.
fn fractureLight(q: vec3f, r: vec3f, face: vec3f, seed: f32, phase: f32, cone: f32, pulse: f32, tint: vec3f) -> vec3f {
    if (cone>=0.18) { return vec3f(0.0); }
    var st: vec2f = vec2f(q.x-0.69*q.z,q.y+0.27*q.x);
    var uv: vec2f = st*vec2f(4.31,5.41)+vec2f(seed*121.0);
    var stepA: f32 = noise2(uv*vec2f(1.71,0.349));
    var stepB: f32 = noise2(uv+vec2f(0.217*stepA));
    var fine: f32 = noise2(st*13.71+vec2f(0.19*stepB));
    var wave: f32 = st.y-0.171*st.x+0.063*stepA+0.041*stepB;
    var a: f32 = abs(fract(wave*1.71+seed*47.0)-0.5);
    var b: f32 = abs(fract(1.79*st.x-0.37*wave+0.071*stepB+seed*9.17)-0.5);
    var fault: f32 = stripLight(a,0.013,cone*1.97)+0.47*stripLight(b,0.009,cone*1.57);
    var spark: f32 = smoothstep(0.56,0.891,fine)*smoothstep(0.391,0.791,stepA);
    var incident: f32 = abs(r.y-0.34*face.x+0.61*r.z+0.37*sin(phase)-0.37*stepB);
    var light: f32 = 0.091+1.21*exp(-4.31*incident);
    var body: vec3f = mix(vec3f(0.041,0.271,1.11),tint,0.47);
    var scatter: vec3f = body*stepB*stepB*pulse*uniforms.power;
    scatter += (tint+vec3f(0.11,0.27,0.47))*fault*stepA;
    scatter += vec3f(0.26,0.37,0.71)*spark*uniforms.gloss*fault;
    return scatter*light*(1.0-smoothstep(0.019,0.18,cone));
}

// Integrate a confined vein along the transmitted chord. Its local scale
// follows the parent shard. A second, sheared lattice breaks the vein
// into slivers, fading back to the transmitted core in the distance.
fn coreLight(q: vec3f, exitPoint: vec3f, phase: f32, seed: f32, cone: f32, pulse: f32, tint: vec3f, absorption: vec3f) -> vec3f {
    var chord: vec3f = exitPoint-q;
    var len: f32 = length(chord);
    var stretch: vec3f = vec3f(1.14,0.71,1.23);
    var v: vec3f = stretch*chord;
    var delta: vec3f = stretch*(q-vec3f(0.051*sin(seed*7.1),-0.23,0.039*cos(phase+seed*11.0)));
    var u: f32 = clamp(-dot(delta,v)/max(0.000001,dot(v,v)),0.0,1.0);
    var mid: vec3f = q+u*chord;
    var offset: vec3f = delta+u*v;
    var falloff: f32 = exp(-10.31*dot(offset,offset));
    var transmission: f32 = exp(-1.91*len*u);
    var field: f32 = falloff*transmission*(1.0-exp(-2.91*len));
    var deep: vec3f = mix(tint,vec3f(0.017,0.161,1.41),0.62);
    var color: vec3f = deep*field*uniforms.power*(0.099+0.97*pulse*pulse);
    if (cone<0.37 && len>0.011) {
        var streak: f32 = mid.y+0.41*mid.z-0.27*mid.x;
        var plate: vec2f = vec2f(mid.x+0.73*mid.z,streak)*vec2f(3.17,4.73)+vec2f(seed*71.19);
        var growth: f32 = noise2(plate);
        var grain: f32 = noise2(plate*2.91+vec2f(growth));
        var fade: f32 = 1.0-smoothstep(0.073,0.37,cone);
        var seam: f32 = abs(fract(2.31*streak+0.29*growth+seed)-0.5);
        var hair: f32 = stripLight(seam,0.021,1.71*cone);
        var wet: vec3f = mix(deep,vec3f(0.041,0.611,1.31),smoothstep(0.331,0.79,growth));
        color += wet*(1.91+5.07*hair)*field*fade*uniforms.power*grain*grain;
    }
    return color*(vec3f(0.59)+0.41*absorption);
}

// Follow the refracted ray to its first exit plane in the same octahedron.
// Its optical thickness sets absorption. The back facet returns a second,
// colour-separated image of the light strips when it reaches the critical angle.
fn glass(hit: Hit, ray: vec3f, p: vec3f, phase: f32, footprint: f32, secondary: bool) -> vec3f {
    var delta: vec3f = p-textureLoad(shapeTex,vec2i(0,hit.index),0).xyz;
    var U: vec4f = textureLoad(shapeTex,vec2i(1,hit.index),0);
    var V: vec4f = textureLoad(shapeTex,vec2i(2,hit.index),0);
    var W: vec4f = textureLoad(shapeTex,vec2i(3,hit.index),0);
    var q: vec3f = vec3f(dot(delta,U.xyz),dot(delta,V.xyz),dot(delta,W.xyz));
    var f: vec3f = abs(q)*vec3f(W.w,V.w,W.w*0.71);
    var bevel: f32 = max(0.026*W.w,0.48*footprint);
    var facets: vec3f = (2.0*step(vec3f(0.0),q)-vec3f(1.0))*smoothstep(vec3f(0.0),vec3f(bevel),f);
    var n: vec3f = normalize(U.xyz*facets.x+V.xyz*facets.y+W.xyz*facets.z);
    var cosine: f32 = clamp(-dot(ray,n),0.0,1.0);
    var fresnel: f32 = 0.051+0.949*pow(1.0-cosine,5.0);
    var edge: f32 = min(f.x,min(f.y,f.z))*max(0.16,cosine);
    var width: f32 = max(0.005,footprint*0.57);
    var line: f32 = exp(-edge/width)*min(1.0,0.016/width);
    var tint: vec3f = spectrum(0.35+0.31*sin(p.x*0.22+phase)+0.15*U.w);
    tint = mix(tint,vec3f(0.091,0.161,1.13),0.19+0.19*U.w);
    var pulse: f32 = 0.5+0.5*cos(phase*2.0-p.y*0.91+U.w*6.28);
    var r: vec3f = normalize(reflect(ray,n)+0.046*vec3f(3.1*sin(0.31*p.x),p.y-4.0,sin(p.z)));
    var origin: vec2f = bedOrigin(camera(phase));
    var facetDistance: f32 = min(f.x,min(f.y,f.z));
    var shoulder: f32 = 1.0-smoothstep(0.0,bevel+footprint,facetDistance);
    var spread: f32 = 0.105*shoulder*footprint/bevel+0.015*min(1.0,footprint/W.w);
    var environment: vec3f = studio(r,phase,spread)+reflectedBed(p,r,origin,phase);
    var col: vec3f = vec3f(0.0003,0.0003,0.0019)+environment*(0.22+uniforms.gloss*(0.72+2.1*fresnel));
    var rimLight: f32 = 0.42+0.58*smoothstep(-0.7,0.82,r.y-r.x*0.54);
    var coat: vec3f = vec3f(0.82)+0.18*cos(vec3f(17.1,20.3,24.5)*(0.8+0.2*U.w-0.32*cosine));
    col *= mix(vec3f(1.0),coat,fresnel);
    col += tint*(0.033*fresnel+uniforms.power*(0.067+1.54*pulse*pulse)*line*rimLight);
    var lobe: f32 = 1.0+145.0*spread*spread;
    col += vec3f(0.37,0.72,1.0)*pow(max(0.0,dot(r,normalize(vec3f(-0.3,0.72,-0.6)))),145.0/lobe)*6.0*uniforms.gloss/lobe;

    // The floor's broadened cone only resolves the outer bevel and the
    // area lights. Reserve internal reflection for the primary image.
    if (secondary) { return col+0.018*tint*uniforms.power; }
    var inside: vec3f = refract(ray,n,0.641);
    var d: vec3f = vec3f(dot(inside,U.xyz),dot(inside,V.xyz),dot(inside,W.xyz));
    var planes: vec4f = diagonals(d);
    var exitT: vec4f = (vec4f(1.0)-diagonals(q)*(2.0*step(vec4f(0.0),planes)-vec4f(1.0)))/max(abs(planes),vec4f(0.000001));
    var lengthInGlass: f32 = max(0.0,min(min(exitT.x,exitT.y),min(exitT.z,exitT.w)));
    var exitPoint: vec3f = q+lengthInGlass*d;
    var side: vec3f = 2.0*step(vec3f(0.0),exitPoint)-vec3f(1.0);
    var back: vec3f = normalize(U.xyz*side.x+V.xyz*side.y+W.xyz*side.z);
    var bounce: vec3f = reflect(inside,back);
    var critical: f32 = 1.0-smoothstep(0.735,0.80,dot(inside,back));
    var distanceInRadii: f32 = lengthInGlass/max(W.w,0.001);
    var throughput: vec3f = exp(-(vec3f(3.08)-1.68*tint)*distanceInRadii);
    var band: f32 = bounce.y+0.21*bounce.x-0.16*bounce.z-0.54;
    var split: vec3f = vec3f(band)+vec3f(-0.018,0.0,0.023)*(1.0-cosine);
    var innerLobe: f32 = 1.0+52.0*spread;
    var glint: vec3f = exp((-52.0/innerLobe)*abs(split))/innerLobe;
    var returnBand: f32 = bounce.x+0.43*bounce.z+0.28*sin(phase);
    glint += vec3f(0.22,0.71,1.0)*stripLight(returnBand+0.21,0.0256,spread);
    var internalEdge: f32 = min(abs(exitPoint.x),min(abs(exitPoint.y),abs(exitPoint.z)));
    var innerWidth: f32 = max(0.019,width/W.w);
    var filament: f32 = exp(-internalEdge/innerWidth)*min(1.0,0.034/innerWidth);
    var light: vec3f = uniforms.gloss*glint*(1.05+1.8*critical)+uniforms.power*tint*(0.018+1.59*filament);
    // At the exit, trace transmitted light and the internal return separately.
    // A ray cannot transmit above the critical angle.
    var exitPos: vec3f = p+inside*lengthInGlass;
    var through: vec3f = refract(inside,-back,1.56);
    var transmission: f32 = smoothstep(0.768,0.806,dot(inside,back));
    if (transmission > 0.0) {
        light += transmission*(1.64*reflectedBed(exitPos,through,origin,phase)
                 +0.48*uniforms.gloss*studio(through,phase,spread+0.012));
    }
    if (critical > 0.0) {
        light += 1.23*critical*reflectedBed(exitPos,bounce,origin,phase);
    }

    // Intersect a buried cleavage plane in the growing crystal's own frame.
    // The plane slides behind the polished face as the viewpoint changes.
    var axis: vec3f = vec3f(0.74,0.39+U.w*0.15,-0.58);
    var rate: f32 = dot(d,axis);
    var path: f32 = (0.29*U.w-0.145-dot(q,axis))*rate/(rate*rate+0.00001);
    var cone: f32 = footprint/max(W.w,0.001);
    if (path > 0.0 && path < lengthInGlass && cone < 0.22) {
        var layer: vec3f = q+path*d;
        var vein: f32 = layer.x*0.84+layer.y*1.91+layer.z*0.44;
        var fibre: f32 = layer.z-0.46*layer.x;
        var scale: f32 = cone*(1.0+0.38/max(0.09,abs(rate)*W.w));
        var growth: f32 = noise2(vec2f(fibre*5.2,vein*11.0)+U.w*38.0);
        var streak: f32 = abs(fract(vein*3.8+0.23*growth+U.w)-0.5);
        var needle: f32 = stripLight(streak,0.027,1.9*scale);
        var cut: f32 = smoothstep(0.0,footprint,min(path,lengthInGlass-path));
        var density: f32 = cut*(1.0-smoothstep(0.04,0.22,cone))*smoothstep(0.35,0.76,growth);
        var inclusion: vec3f = mix(tint,vec3f(0.57,0.88,1.0),smoothstep(-0.32,0.51,fibre));
        light += inclusion*uniforms.power*density*(0.23+3.41*needle)*(0.47+pulse);
    }
    col += (1.0-fresnel)*throughput*light;
    col += fractureLight(q,r,n,U.w,phase,cone,pulse,tint);
    col += (1.0-fresnel)*coreLight(q,exitPoint,phase,U.w,cone,pulse,tint,throughput);
    return col;
}

// Fine forks below the polished surface, anchored to the plate. Break
// the caustic up at the incision wall and filter it by the pixel cone.
fn mineral(p: vec3f, ray: vec3f, tile: vec4f, aa: f32, phase: f32, wave: f32, width: f32, tint: vec3f) -> vec3f {
    var s: vec2f = p.xz;
    var seed: f32 = tile.w;
    var u: vec2f = spin(s,seed*41.131);
    var locality: f32 = noise2(u*3.11+vec2f(seed*11.0));
    var flake: f32 = noise2(u*vec2f(8.71,6.49)+vec2f(locality));
    var chip: f32 = noise2(u*vec2f(12.31,21.13)+vec2f(0.72*flake));
    var line: f32 = abs(locality+0.27*flake+0.11*chip-0.671);
    var vein: f32 = stripLight(line,0.0067,aa*3.11);
    var prox: f32 = exp(-9.71*tile.z);
    var spark: f32 = smoothstep(0.61,0.841,chip)*smoothstep(0.31,0.611,flake);
    var glare: f32 = 0.5+0.5*sin(phase*2.0+7.39*p.x+9.71*p.z+seed*7.31);
    var gilt: vec3f = mix(vec3f(0.47,0.171,0.079),vec3f(0.39,0.61,1.13),flake);
    var slivers: vec3f = gilt*vein*(0.047+0.47*prox)*(0.21+0.71*glare);
    var wet: f32 = pow(chip,11.0)*uniforms.gloss;
    slivers += vec3f(0.37,0.57,0.93)*wet*vein*(0.11+0.83*glare);
    if (tile.z<0.131) {
        var across: vec2f = tile.xy;
        var incidence: f32 = dot(ray.xz,across);
        var depth: f32 = (width+tile.z)/max(0.071,abs(incidence)*0.43);
        var wall: vec2f = s+ray.xz*min(0.291,depth);
        var facet: f32 = noise2(wall*vec2f(23.01,19.17)+vec2f(seed*11.39));
        var cut: f32 = stripLight(tile.z-width*1.83+0.016*(facet-0.5),0.004,aa);
        var under: vec3f = mix(vec3f(0.17,0.045,0.79),tint,0.61);
        slivers += under*(0.31+0.93*uniforms.power)*wave*wave*cut*(0.23+1.51*facet);
        slivers += vec3f(1.71,0.919,0.37)*spark*prox*glare*wave*min(1.0,vein+cut);
    }
    return slivers*(1.0-smoothstep(0.038,0.117,aa));
}

// Intersect a descending ray with the far wall of a recessed joint.
// tile.xy points from the current slab to the other, so the ray travels
// across the full cut on the near half and only the remainder beyond it.
fn joint(top: vec3f, p: vec3f, ray: vec3f, tile: vec4f, aa: f32, width: f32, wave: f32, tint: vec3f) -> vec3f {
    var incidence: f32 = dot(tile.xy,ray.xz);
    var travelToWall: f32 = (width+tile.z*(2.0*step(0.0,incidence)-1.0))/max(0.001,abs(incidence));
    var depth: f32 = max(0.0,-ray.y*travelToWall);
    var wall: vec2f = p.xz+ray.xz*min(0.61,travelToWall);
    var rain: f32 = mix(noise2(wall*vec2f(9.1,13.9)),0.5,smoothstep(0.007,0.041,aa));
    var split: f32 = noise2(wall*4.7+vec2f(0.27*rain));
    var base: f32 = 0.023+0.039*split;
    var light: f32 = smoothstep(0.0,base,depth);
    var hot: f32 = exp(-abs(depth-base)*49.0);
    var lip: f32 = stripLight(tile.z-width,0.0027,0.53*aa);
    var ore: vec3f = mix(vec3f(0.061,0.004,0.47),tint,0.391);
    var glow: vec3f = ore*(0.311+0.57*rain)*(0.031+2.71*light*light*light+1.09*hot);
    glow += vec3f(0.69,0.27,1.47)*(0.091+0.71*split)*hot;
    var reveal: f32 = 1.0-smoothstep(width-aa,width+aa,tile.z);
    var pulse: f32 = (0.29+1.71*wave*wave)*uniforms.power;
    var cut: vec3f = mix(top,glow*pulse,reveal);
    return cut+vec3f(0.59,0.33,1.031)*lip*(0.671+0.93*split)*pulse;
}

// The two nearest nuclei define a bisector. Each plate has its own tilted
// mirror normal, with a bevel and a pulsing light source below the gap.
fn floorCell(p: vec2f, phase: f32) -> vec4f {
    var q: vec2f = p*0.43;
    var cell: vec2f = floor(q);
    var first: f32 = 100.0;
    var second: f32 = 100.0;
    var a: vec2f = vec2f(0.0);
    var b: vec2f = vec2f(0.0);
    var id: f32 = 0.0;
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var key: vec2f = cell+vec2f(f32(i),f32(j));
            var seed: f32 = hashCell(vec2i(key));
            var d: vec2f = key+vec2f(0.5)+0.34*vec2f(cos(seed*6.28+0.23*sin(phase)),sin(seed*6.28+0.23*sin(phase)))-q;
            var ds: f32 = dot(d,d);
            if (ds < first) { second = first; b = a; first = ds; a = d; id = seed; }
            else if (ds < second) { second = ds; b = d; }
        }
    }
    var edge: f32 = (second-first)/max(0.01,2.0*length(a-b));
    return vec4f(normalize(b-a),edge,id);
}

fn bedHeight(p: vec2f, origin: vec2f) -> f32 {
    var xy: vec2f = (p-origin)*12.0+vec2f(255.5,-0.5);
    var i: vec2i = clamp(vec2i(floor(xy)),vec2i(0),vec2i(510));
    var f: vec2f = fract(xy);
    var a: f32 = textureLoad(bedTex,i,0).r;
    var b: f32 = textureLoad(bedTex,i+vec2i(1,0),0).r;
    var c: f32 = textureLoad(bedTex,i+vec2i(0,1),0).r;
    var d: f32 = textureLoad(bedTex,i+vec2i(1,1),0).r;
    var fade: f32 = 1.0-smoothstep(210.0,254.0,max(abs(xy.x-256.0),abs(xy.y-256.0)));
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y)*fade;
}

fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    // Below the tallest plate even a rising ray can strike the relief.
    if (eye.y > 0.83 && ray.y >= -0.001) { return limit; }
    var origin: vec2f = bedOrigin(eye);
    var t: f32 = max(0.0,(eye.y-0.83)/max(-ray.y,0.001));
    // Grazing rays need a longer search as the lens descends from the rail.
    let rail = 2.1+4.8*uniforms.altitude;
    let budget = 48+i32(144.0*clamp((rail-eye.y)/(rail-0.83),0.0,1.0));
    for (var i: i32 = 0; i < budget; i++) {
        if (t >= limit) { return limit; }
        var p: vec3f = eye+t*ray;
        var gap: f32 = p.y-bedHeight(p.xz,origin);
        if (gap < 0.006) { return t; }
        t += max(0.012,gap*0.64);
    }
    if (ray.y >= -0.001 || eye.y <= 0.0) { return limit; }
    return min(limit,-eye.y/ray.y);
}

// Integrate a shallow layer of light above the active fractures. The upper
// limit is the first surface so the light disappears behind passing shards.
fn underglow(eye: vec3f, ray: vec3f, dist: f32, phase: f32) -> vec3f {
    var origin: vec2f = bedOrigin(eye);
    var start: f32 = max(0.0,dist-4.2);
    var energy: f32 = 0.0;
    if (eye.y+dist*ray.y > 3.6 || dist > 40.0) { return vec3f(0.0); }
    for (var j: i32 = 0; j < 9; j++) {
        var f: f32 = (f32(j)+0.5)/9.0;
        var p: vec3f = eye+mix(start,dist,1.0-f*f)*ray;
        var xy: vec2f = (p.xz-origin)*12.0+vec2f(255.5,-0.5);
        var i: vec2i = clamp(vec2i(floor(xy)),vec2i(0),vec2i(510));
        var q: vec2f = fract(xy);
        var a: vec4f = mix(textureLoad(bedTex,i,0),textureLoad(bedTex,i+vec2i(1,0),0),q.x);
        var b: vec4f = mix(textureLoad(bedTex,i+vec2i(0,1),0),textureLoad(bedTex,i+vec2i(1,1),0),q.x);
        var field: vec4f = mix(a,b,q.y);
        var height: f32 = max(0.0,p.y-field.x);
        var beam: f32 = field.z*exp(-(0.92+0.66*field.w)*height);
        var mist: f32 = field.y*exp(-2.86*height);
        var border: f32 = max(abs(xy.x-256.0),abs(xy.y-256.0));
        energy += f*(0.74*mist+0.31*beam)*(1.0-smoothstep(215.0,253.0,border));
    }
    var endPoint: vec3f = eye+ray*dist;
    return spectrum(0.48+0.29*sin(endPoint.x*0.21+phase))*energy*uniforms.power*0.52*(1.0-smoothstep(26.0,40.0,dist));
}

// Linear knots keep the distant slopes cut like the foreground glass.
fn ridge(x: f32, seed: f32) -> f32 {
    var i: f32 = floor(x);
    return mix(hashCell(vec2i(vec2f(i,seed))),hashCell(vec2i(vec2f(i+1.0,seed))),fract(x));
}

// Box-filter the signed slope across a pixel footprint.
fn ridgeSlope(x: f32, seed: f32, spread: f32) -> f32 {
    var w: f32 = clamp(spread,0.001,0.62);
    return (ridge(x+w,seed)-ridge(x-w,seed))*(0.5/w)*(1.0-smoothstep(0.33,0.87,spread));
}

// Triangulated ridges. Each sample carries height and the two
// partial derivatives on its facet. Fold at a contour to cut a gully.
fn escarpment(p: vec2f, seed: f32, footprint: f32) -> vec3f {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var flip: f32 = step(1.0,f.x+f.y);
    var origin: vec2f = i+vec2f(flip,flip+seed);
    var face: f32 = 1.0-2.0*flip;
    var local: vec2f = (f-vec2f(flip))*face;
    var h: f32 = hashCell(vec2i(origin));
    var g: vec2f = vec2f(hashCell(vec2i(origin+vec2f(face,0.0))),hashCell(vec2i(origin+vec2f(0.0,face))))-vec2f(h);
    var altitudeHere: f32 = h+dot(g,local)-0.471;
    var signFade: f32 = 1.0-2.0*smoothstep(-footprint,footprint,altitudeHere);
    // Extend the adjacent plane across the nearest edge and blend
    // their gradients over the pixel footprint. Shared edges carry
    // the same lighting when approached from either triangle.
    var diag: f32 = 1.0-local.x-local.y;
    var boundary: f32 = min(min(local.x,local.y),diag);
    var slope: vec2f = g;
    if (boundary<footprint) {
        var opposite: vec2f = vec2f(1.0);
        if (boundary==local.x) { opposite.x = -1.0; }
        else if (boundary==local.y) { opposite.y = -1.0; }
        var adj: f32 = hashCell(vec2i(origin+face*opposite))-h;
        var neighbor: vec2f = vec2f(adj)-g.yx;
        if (opposite.x<0.0) { neighbor = vec2f(g.y-adj,g.y); }
        else if (opposite.y<0.0) { neighbor = vec2f(g.x,g.x-adj); }
        slope = mix(neighbor,g,0.5+0.5*smoothstep(0.0,footprint,boundary));
    }
    return vec3f(1.0-abs(altitudeHere)*1.91,slope*face*signFade);
}

// Each range occupies a fixed world plane. Project from the moving eye
// so the nearer crest can slide across the distant citadels.
fn skyline(rgb: vec3f, depth: f32, eye: vec3f, ray: vec3f, phase: f32, px: f32) -> vec4f {
    var result: vec4f = vec4f(rgb,depth);
    for (var i: i32 = 2; i >= 0; i--) {
        var k: f32 = f32(i);
        var z: f32 = 44.0+25.0*k+6.0*k*k;
        var t: f32 = (z-eye.z)/max(0.001,ray.z);
        if (t <= 0.0 || ray.z < 0.001) { continue; }
        if (t >= depth && depth < 159.99) { continue; }
        var q: vec2f = (eye.xy+t*ray.xy)/z;
        // A translated eye can look up at the nearest range. Cull above
        // the highest possible crest and its mist in range coordinates.
        if (q.y > 0.430+0.019*k) { continue; }
        var x: f32 = q.x+2.73*k;
        var aa: f32 = px*t*ray.z/z;
        var mass: f32 = ridge(x*4.7,17.0);
        var shoulderLine: f32 = ridge(x*9.7,34.0);

        var crag: f32 = ridge(x*18.0,21.0);
        var crest: f32 = 0.027+0.019*k+0.13*mass*mass+0.033*shoulderLine+0.051*crag+0.017*ridge(x*73.0,32.0)+0.011*mix(ridge(x*187.0,131.0),0.5,smoothstep(0.29,0.89,aa*187.0));
        var h: f32 = q.y-crest;
        if (h > 0.16) { continue; }
        var tint: vec3f = spectrum(0.44+0.19*sin(4.1*x+phase)+0.12*k);
        // Broken crowns grow in families along the summit.
        var u: f32 = (x-h*(crag-0.5)*0.44)*104.0;
        var id: f32 = floor(u);
        var r: f32 = hashCell(vec2i(vec2f(id,73.0)));
        var family: f32 = ridge(x*12.0,41.0);
        var height: f32 = (0.009+0.13*family*family*family)*(0.12+0.88*r*r);
        var v: f32 = h/height;
        var side: f32 = fract(u)-0.5;
        var blade: f32 = max((abs(side)-0.35+0.25*max(v,0.0))/104.0,h-height+0.009*abs(side));
        // Broad split obelisks interrupt the smaller needles.
        var tower: f32 = x*5.3;
        var lot: f32 = floor(tower);
        var mark: f32 = hashCell(vec2i(vec2f(lot,121.0)));
        var axis: f32 = fract(tower)-0.5+(mark-0.5)*h*2.8;
        var rise: f32 = 0.105*smoothstep(0.46,0.96,mark);
        var split: f32 = abs(axis-0.022);
        var crown: f32 = max((abs(axis)-0.064+0.41*h)/5.3,h-rise+0.22*abs(axis+0.031));
        crown = max(crown,min((0.007-split)/5.3,h-0.36*rise));
        var edge: f32 = min(h,min(blade,crown));
        var cover: f32 = 1.0-smoothstep(-aa,aa,edge);
        var mist: f32 = exp(-23.0*max(0.0,h));
        var back: vec3f = result.rgb+tint*0.063*mist*(1.0-smoothstep(0.10,0.16,h));
        var base: f32 = smoothstep(0.0,0.035,q.y);
        if (cover<=0.0) {
            result = vec4f(mix(result.rgb,back,base),result.a);
            continue;
        }
        var veil: f32 = 0.0017+0.0041*k+0.013*exp(-32.0*abs(q.y-0.042));
        var rock: vec3f = tint*(veil+0.025*step(side,0.0));
        if (h<aa) {
            // Split each planar slope into smaller fans. The same signed
            // slopes that shape the crest separate lit and shaded faces.
            var flank: f32 = ridgeSlope(4.7*x,17.0,0.14);
            var aspect: f32 = ridgeSlope(18.0*x,21.0,0.19);
            var run: f32 = max(0.0,0.041+0.019*k+0.123*mass*mass+0.045*crag-q.y);
            var drainage: f32 = (0.47*flank+0.19*aspect+0.53*(shoulderLine-0.5))*run;
            var basin: vec2f = vec2f(x+drainage-0.311*q.y,q.y+0.423*x+0.007*crag);
            var ridgeA: vec3f = escarpment(basin*vec2f(35.0,21.0),14.0,aa*37.0);
            var ledge: vec2f = vec2f(x-0.611*q.y,q.y+0.739*x)+vec2f(0.017,-0.009)*ridgeA.x;
            var ridgeB: vec3f = escarpment(ledge*vec2f(51.0,39.0),73.0,aa*67.0);
            var axisB: vec2f = vec2f(x+0.49*q.y,q.y-0.613*x)+vec2f(0.0051,0.0073)*ridgeB.x;
            var ridgeC: vec3f = escarpment(axisB*vec2f(117.0,97.0),157.0,aa*143.0);
            var aaB: f32 = 1.0-smoothstep(0.217,0.711,aa*81.0);
            var aaC: f32 = 1.0-smoothstep(0.191,0.671,aa*177.0);
            var facet: f32 = ridgeA.y+0.67*ridgeA.z;
            var fold: f32 = (ridgeB.y+0.61*ridgeB.z)*aaB;
            var toe: f32 = (ridgeC.y-0.43*ridgeC.z)*aaC;
            var slope: f32 = 0.671*flank+0.31*aspect+0.79*facet+0.53*fold+0.413*toe;
            var bright: f32 = smoothstep(0.031,0.71,slope);
            var rib: f32 = 0.37*ridgeA.x+0.39*mix(0.51,ridgeB.x,aaB)+0.24*mix(0.51,ridgeC.x,aaC);
            var shoulder: f32 = exp(-max(0.0,-h)*(31.0-13.0*rib));
            var frost: f32 = smoothstep(0.57,0.901,0.621*shoulder*mass+0.647*rib+0.31*toe);
            var shelf: f32 = smoothstep(0.31,0.87,rib+0.31*fold);
            var valley: f32 = exp(-39.0*abs(q.y-0.053-0.019*mass));
            var ice: vec3f = mix(tint,vec3f(0.23,0.431,0.739),0.89);
            var shadow: vec3f = vec3f(0.0007,0.0011,0.0029)+ice*k*(0.0031+0.043*valley);
            var sun: f32 = bright*(0.029+0.071*shelf+0.209*frost)*(0.37+0.63*mass)*(0.197+0.803*shoulder);
            var edgeSnow: f32 = stripLight(h,0.0019,aa)*smoothstep(0.43,0.81,crag+0.47*fold);
            var flutes: vec3f = shadow+ice*(sun+0.227*edgeSnow)+tint*uniforms.power*0.053*exp(-abs(h)*191.0);
            rock = mix(rock,flutes,1.0-smoothstep(-aa,aa,h));
        }
        if (crown < blade && h > 0.0) {
            rock = tint*(veil+0.038*step(axis,-0.028)+0.32*uniforms.power*exp(-abs(axis+0.029)*190.0));
        }
        var beacon: f32 = exp(-abs(v-0.76)*16.0-abs(side)*6.0)*smoothstep(0.016,0.05,height);
        rock += tint*uniforms.power*(1.8*beacon*(0.65+0.35*sin(2.0*phase+id)));
        result = vec4f(mix(result.rgb,mix(back,rock,cover),base),mix(result.a,min(t,depth),step(0.5,cover*base)));
    }
    return result;
}

// A pulse lights each receiving star, including where branches reconnect.
// Distances accumulate along branches so a fork splits the pulse in time.
fn starLink(p: vec2f, a: vec2f, b: vec2f, path: f32, arrival: f32, beat: f32, aa: f32, tint: vec3f, weight: f32) -> vec3f {
    var ab: vec2f = b-a;
    var u: f32 = clamp(dot(p-a,ab)/max(dot(ab,ab),0.000001),0.0,1.0);
    var d: vec2f = p-a-u*ab;
    var rr: f32 = dot(d,d);
    if (rr > 0.095) { return vec3f(0.0); }
    var along: f32 = mix(path,arrival,u);
    var wave: f32 = 0.5+0.5*cos(beat-1.34*along);
    var flash: f32 = pow(wave,26.0);
    var width: f32 = max(0.009,0.56*aa);
    var wire: f32 = exp(-rr/(width*width))*0.014/width;
    return tint*weight*((0.29+0.91*flash)*wire+0.021*wave*exp(-rr*108.0));
}

fn starNode(d: vec2f, path: f32, beat: f32, aa: f32, tint: vec3f, size: f32) -> vec3f {
    var rr: f32 = dot(d,d);
    if (rr > 0.18) { return vec3f(0.0); }
    var pulse: f32 = pow(0.5+0.5*cos(beat-1.34*path),12.0);
    var radius: f32 = 0.021*size;
    var w: f32 = radius*radius+0.38*aa*aa;
    var core: f32 = exp(-rr/w)*radius*radius/w;
    var glow: f32 = exp(-rr*100.0/(size*size));
    return (0.78+2.2*pulse)*((tint+vec3f(0.75))*3.6*core+tint*0.19*glow);
}

fn starGraph(q: vec2f, layer: f32, phase: f32, px: f32) -> vec3f {
    var span: f32 = 0.44-0.12*layer;
    var cell: f32 = floor(q.x/span+0.37*layer);
    var seed: f32 = hashCell(vec2i(vec2f(cell,231.0+layer)));
    var r: f32 = hashCell(vec2i(vec2f(cell,321.0+layer)));
    var origin: vec2f = vec2f((cell+0.5-0.37*layer)*span,0.229+0.155*r);
    var scale: f32 = span*(0.066+0.051*seed);
    var delta: vec2f = (q-origin)/scale;
    if (dot(delta,delta) > 17.5) { return vec3f(0.0); }
    var angle: f32 = 4.7*seed+2.4*r+0.14*sin(phase+cell);
    var p: vec2f = spin(delta,-angle);
    var aa: f32 = px/scale;
    var beat: f32 = 3.0*phase+17.0*r;
    var tint: vec3f = spectrum(0.12+0.39*seed+0.065*sin(phase+cell))+vec3f(0.09,0.12,0.19);
    var prev: vec2f = vec2f(-2.21,0.65*(r-0.5));
    var path: f32 = 0.0;
    var light: vec3f = starNode(p-prev,path,beat,aa,tint,1.1);
    for (var j: i32 = 1; j <= 5; j++) {
        var i: f32 = f32(j);
        var a: f32 = hashCell(vec2i(vec2f(cell,411.0+13.0*layer+i)));
        var b: f32 = hashCell(vec2i(vec2f(cell,531.0+13.0*layer+i)));
        var node: vec2f = vec2f(-2.24+0.87*i+0.37*(b-0.5),1.43*(a-0.5));
        node += 0.12*vec2f(cos(phase+7.0*b),sin(phase+9.0*a));
        var lastPath: f32 = path;
        path += length(node-prev);
        // Reject whole branches before shading individual wires and stars.
        if (p.x < node.x-2.0 || p.x > node.x+2.4) { prev = node; continue; }
        if (abs(p.y) < 1.27) {
            light += starLink(p,prev,node,lastPath,path,beat,aa,tint,1.0);
            light += starNode(p-node,path,beat,aa,tint,0.78+1.18*b*b);
        }
        if (j < 5 && (j == 2 || b > 0.56)) {
            var side: f32 = 2.0*step(0.5,a)-1.0;
            var leaf: vec2f = node+vec2f(0.91*(r-b),side*(0.54+0.83*b));
            var branch: f32 = path+length(leaf-node);
            light += starLink(p,node,leaf,path,branch,beat,aa,tint,0.78);
            light += starNode(p-leaf,branch,beat,aa,tint,0.85+0.42*a);
            if (b > 0.68) {
                light += starLink(p,prev,leaf,lastPath,branch,beat,aa,tint,0.45);
            } else {
                var tip: vec2f = leaf+vec2f(0.48+0.45*a,side*(r-0.28));
                tip *= min(1.0,3.48/max(0.01,length(tip)));
                light += starLink(p,leaf,tip,branch,branch+length(tip-leaf),beat,aa,tint,0.71);
                light += starNode(p-tip,branch+length(tip-leaf),beat,aa,tint,0.78);
            }
        }
        prev = node;
    }
    return light*(1.0-0.48*layer)*(0.48+0.66*uniforms.power);
}

fn scene(uv: vec2f, px: f32) -> vec4f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = camera(phase);
    var ray: vec3f = sight(uv,phase);
    var hit: Hit = garden(eye,ray,160.0);
    var plane: f32 = terrain(eye,ray,hit.t);
    var dist: f32 = min(plane,hit.t);
    // Keep the authored frontal projection and overlap neighbouring
    // skyline sectors. Stars and ridge lights stay at a fixed bearing.
    var col: vec3f = vec3f(0.0);
    var air: vec3f = vec3f(0.0);
    var haze: f32 = 0.0;
    var pole: f32 = rigBlend()*smoothstep(0.56,0.86,ray.y);
    var sideMix: f32 = sideWeight(ray);
    for (var panel = 0; panel < 2; panel++) {
        var axis: vec2f = vec2f(0.0,1.0);
        if (ray.z < 0.0) { axis.y = -1.0; }
        if (sideMix >= 1.0 || panel == 1) { axis = vec2f(sign(ray.x),0.0); }
        var localRay: vec3f = meridian(ray,axis);
        var localEye: vec3f = meridian(eye,axis);
        var sky: vec2f = localRay.xy/max(0.10,localRay.z);
        var offset: vec2f = localEye.xy-localEye.z*sky;
        sky.x += axis.x*3.37+max(0.0,-axis.y)*7.8;
        var falloff: f32 = exp(-5.8*abs(sky.y-0.027));
        var curtains: f32 = noise2(vec2f(14.0*sky.x+0.63*sky.y+sin(phase),sky.y*0.6+cos(phase)));
        var scatter: vec3f = spectrum(0.48+0.26*sin(3.1*sky.x+phase))*(0.013+0.073*curtains*curtains);
        var chart: vec3f = scatter*falloff+vec3f(0.001,0.001,0.004);
        if (dist >= 160.0 && sky.y > 0.045 && pole < 1.0) {
            chart += starGraph(sky+offset/174.0,0.0,phase,px/1.08);
            chart += starGraph(sky+offset/315.0,1.0,phase,px/1.08);
        }
        if (panel == 0) { col = chart; air = scatter; haze = falloff; }
        else {
            col = mix(col,chart,sideMix);
            air = mix(air,scatter,sideMix);
            haze = mix(haze,falloff,sideMix);
        }
        if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
    }
    if (pole > 0.0 && dist >= 160.0) {
        var cap: vec2f = ray.xz*0.74+eye.xz/245.0;
        var stars: vec3f = starGraph(cap+vec2f(2.7,0.23),0.0,phase,px*0.74);
        stars += starGraph(cap+vec2f(0.51,0.56),1.0,phase,px*0.74);
        col = mix(col,vec3f(0.001,0.001,0.004)+stars,pole);
    }
    if (hit.t < 160.0 && hit.t <= plane) {
        col = glass(hit,ray,eye+dist*ray,phase,px*dist,false);
        col = mix(col,air*(0.39+haze),1.0-exp(-0.00013*dist*dist));
    } else if (plane < 160.0) {
        var p: vec3f = eye+plane*ray;
        var tile: vec4f = floorCell(p.xz,phase);
        var wave: f32 = 0.5+0.5*sin(0.82*p.x+0.41*p.z-3.0*phase+1.3*sin(p.z*0.45+phase));
        var width: f32 = 0.003+0.036*uniforms.fissure*(0.71+wave);
        var aa: f32 = max(0.001,plane*px*0.42/max(0.24,-ray.y));
        var core: f32 = stripLight(tile.z,0.43*width,0.69*aa);
        var light: f32 = (core*2.07+0.097*exp(-tile.z*25.0))*(0.171+1.79*wave*wave);
        var lift: f32 = 0.5+0.5*sin(phase*2.0+tile.w*19.0);
        // A narrow polished lip catches a second reflection outside the hot seam.
        var rim: f32 = exp(-abs(tile.z-width-0.012)*49.0);
        // Centre the polished bevel on the height field's actual break.
        // In the interior of each plate the mirror settles onto its flat face.
        var bevelEnd: f32 = (0.13+0.23*lift)/(0.36+1.8*lift);
        var roll: f32 = 1.0-smoothstep(bevelEnd-0.065-aa,bevelEnd+0.065+aa,tile.z);
        var slope: f32 = (0.16+0.69*lift)*roll+0.35*rim;
        var tilt: vec2f = tile.xy*slope+0.064*vec2f(sin(tile.w*91.0+phase),cos(tile.w*67.0-phase));
        var polish: f32 = noise2(p.xz*vec2f(1.8,8.3)+tile.w*31.0)-0.5;
        tilt += 0.009*polish*tile.xy;
        var n: vec3f = normalize(vec3f(tilt.x,1.0,tilt.y));
        var r: vec3f = reflect(ray,n);
        var fresnel: f32 = pow(1.0-clamp(-dot(n,ray),0.0,1.0),5.0);
        var reflectance: f32 = uniforms.gloss*(0.27+0.61*fresnel)*(1.0-0.19*roll);
        var tint: vec3f = mix(spectrum(0.42+0.29*sin(p.x*0.21+phase)+0.12*tile.w),vec3f(0.091,0.061,0.79),0.297);
        // Widen the secondary ray cone where a pixel straddles the bevel.
        var roughness: f32 = (0.16+3.2*roll*(1.0-roll)+1.72*rim)*aa;
        var reflected: vec3f = studio(r,phase,min(0.17,roughness));
        if (r.y > 0.02 && plane < 34.0 && roughness < 0.15 && uniforms.gloss > 0.0) {
            var origin: vec3f = p+0.04*r;
            var mirror: Hit = garden(origin,r,48.0);
            if (mirror.index >= 0) {
                var footprint: f32 = (plane+mirror.t)*px+min(0.18,roughness*mirror.t*0.18);
                var reflection: vec3f = glass(mirror,r,origin+r*mirror.t,phase,footprint,true);
                var visibility: f32 = (1.0-smoothstep(23.0,34.0,plane))*(1.0-smoothstep(0.045,0.15,roughness))/(1.0+22.0*roughness);
                if (mirror.index >= 1486) { visibility *= rigBlend(); }
                reflected = mix(reflected,reflection,visibility);
            }
        }
        // Attenuate the light leaking through the ground beneath each rooted cluster.
        var contact: f32 = 0.0;
        for (var row: i32 = 0; row < 3; row++) {
            var j: f32 = f32(row);
            var column: f32 = clamp(floor((p.x-4.1*j)/11.0+4.0),0.0,7.0);
            var k: f32 = column+8.0*j;
            if (p.z < -2.0) {
                column = clamp(floor((p.x+3.1*j)/11.0+3.75),0.0,7.0);
                k = column+8.0*j+24.0;
            }
            var base: vec2f = vec2f((column-3.5)*11.0+4.1*j,10.0+15.0*j+5.2*sin(k*4.7));
            if (p.z < -2.0) {
                base = vec2f((column-3.25)*11.0-3.1*j,-10.0-15.0*j+3.4*sin(k*4.7));
            }
            var h: f32 = (1.0+2.3*hashCell(vec2i(vec2f(k,11.0))))*(1.0+0.72*j);
            var offset: vec2f = (p.xz-base)/h;
            if (k < 22.0 || (k >= 24.0 && k < 46.0)) { contact += exp(-6.0*dot(offset,offset)); }
        }
        var opening: f32 = 1.0-0.85*min(1.0,contact);
        var bevelLight: f32 = roll*wave*(0.023+0.052*polish);
        var caustic: f32 = stripLight(tile.z-bevelEnd,0.006,0.75*aa)*wave*wave;
        col = reflected*reflectance*(0.53+0.47*opening)
            +tint*(light+0.049*rim*wave+bevelLight+0.51*caustic)*uniforms.power*opening;
        if (aa<0.117) {
            if (tile.z<width+6.0*aa+0.031) {
                var cut: vec3f = joint(col,p,ray,tile,aa,width,wave,tint);
                col = mix(col,cut,opening*(1.0-smoothstep(0.033,0.117,aa)));
            }
            col += mineral(p,ray,tile,aa,phase,wave,width,tint)*opening;
        }
        var plasma: f32 = stripLight(tile.z,0.0043+0.006*uniforms.fissure,0.47*aa);
        col += (0.91*tint+vec3f(0.091,0.031,0.17))*plasma*uniforms.power*(0.271+1.491*wave*wave)*opening;
        col += air*0.223*pow(1.0+ray.y,4.0);
        col = mix(col,air,1.0-exp(-0.00071*plane*plane));
    }
    col += underglow(eye,ray,dist,phase);
    var ranges: vec4f = vec4f(col,dist);
    if (dist >= 39.0 && (ray.y <= 0.36 || rigChanged())) {
        for (var panel = 0; panel < 2; panel++) {
            var axis: vec2f = vec2f(0.0,1.0);
            if (ray.z < 0.0) { axis.y = -1.0; }
            if (sideMix >= 1.0 || panel == 1) { axis = vec2f(sign(ray.x),0.0); }
            var localRay: vec3f = meridian(ray,axis);
            var localEye: vec3f = meridian(eye,axis);
            localEye.x += 119.0*axis.x+214.0*max(0.0,-axis.y);
            var band: vec4f = skyline(col,dist,localEye,localRay,phase,px);
            if (panel == 0) { ranges = band; }
            else { ranges = mix(ranges,band,sideMix); }
            if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
        }
    }
    col = ranges.rgb;
    dist = ranges.a;
    return vec4f(col,dist);
}

fn draw(pixel: vec2f) -> vec4f {
    var dims: vec2f = max(vec2f(1.0),floor(uniforms.resolution*1.0));
    var px: f32 = max(1.0,1.28*uniforms.resolution.y/uniforms.resolution.x)/dims.y;
    return scene((pixel-0.5*dims)*px,px*rigFov());
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
