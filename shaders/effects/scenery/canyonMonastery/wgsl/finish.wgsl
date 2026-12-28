// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    lamps: f32,
    sunlight: f32,
    haze: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var ledgeTex: texture_2d<f32>;
@group(0) @binding(3) var tileTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(6) var<uniform> alpha: f32;
@group(0) @binding(7) var inputTex: texture_2d<f32>;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn authoredEye() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.931*uniforms.approach-2.661;
    return vec3f(-1.691+0.601*(uniforms.travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*uniforms.altitude+0.056*sin(8.0*t),z);
}
fn faceX(z: f32) -> f32 { return 3.917-0.307*z; }
fn lip(z: f32) -> f32 {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
fn bench(z: f32) -> f32 {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
fn camera() -> vec3f {
    var eye: vec3f = authoredEye();
    if (!rigChanged()) { return eye; }
    var place: vec3f = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.5);
    var dz: f32 = place.z-eye.z;
    var bend: f32 = bench(place.z);
    var side: f32 = max(0.0,place.x-eye.x-2.11);
    var lift: f32 = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    var floorY: f32 = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    var gap: f32 = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.241);
    var focal: f32 = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    var yz: vec2f = turn(vec2f(p.y,focal),0.011+0.061*(0.5-uniforms.altitude)+0.026*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.202-0.098*(uniforms.travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


fn keyLight() -> vec3f { return normalize(vec3f(-1.131,0.417,1.0)); }
fn meander(z: f32) -> f32 {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}


// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    // A sheet seen edge-on is subpixel. Fade before its intersections diverge.
    var sheet: f32 = smoothstep(0.01,0.19,abs(ray.z));
    if (sheet == 0.0) { return light; }
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth || dist >= 63.0) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.47+0.027*z;
        var flow: vec2f = (p-(vec2f(0.73*sin(t+z),0.39*cos(2.0*t+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.65;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.00089*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        if (r>127.0) { continue; }
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        fade *= sheet*(1.0-smoothstep(39.0,63.0,dist));
        light += vec3f(1.783,0.591,0.071)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes;
}


fn kernel(f: f32) -> vec4f {
    var g: f32 = 1.0-f;
    return vec4f(-0.5*f*g*g, g*(1.0+f*(1.0-1.5*f)), f*(1.0+g*(1.0-1.5*g)), -0.5*g*f*f);
}
fn reconstruct(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var p: vec2f = uv*vec2f(size)-vec2f(0.5);
    var base: vec2i = vec2i(floor(p));
    var wx: vec4f = kernel(fract(p.x));
    var wy: vec4f = kernel(fract(p.y));
    var v: vec3f = vec3f(0.0);
    var hi: vec3f = vec3f(0.0);
    var lo: vec3f = vec3f(100.0);
    for (var j: i32 = 0; j < 4; j++) {
        for (var i: i32 = 0; i < 4; i++) {
            var pos: vec2i = clamp(base+vec2i(i-1,j-1),vec2i(0),size-vec2i(1));
            var c: vec3f = textureLoad(worldTex,pos,0).rgb;
            if (i > 0 && i < 3 && j > 0 && j < 3) {
                lo = min(lo,c);
                hi = max(hi,c);
            }
            v += c*wx[i]*wy[j];
        }
    }
    var z: f32 = textureLoad(worldTex,clamp(vec2i(p+vec2f(0.5)),vec2i(0),size-vec2i(1)),0).a;
    return vec4f(clamp(v,lo,hi),z);
}


fn scree(eye: vec3f, ray: vec3f, background: vec4f, t: f32, uvTile: vec2f) -> vec4f {
    var result: vec4f = background;
    var ground: vec3f = eye+ray*background.a;
    var occlusion: f32 = 1.0;
    var visible: f32 = 1.0;
    var mask: vec3f = textureLoad(tileTex,clamp(vec2i(uvTile*vec2f(128.0,72.0)),vec2i(0),vec2i(127,71)),0).xyz;
    var stones: u32 = u32(mask.x);
    var geometry: u32 = u32(mask.z);
    if (stones==0u && mask.y<0.5) { return background; }
    for (var jRock: i32 = 0; jRock<23; jRock++) {
        if (stones==0u) { break; }
        var low: u32 = stones&(0u-stones);
        var i: i32 = i32(bitcast<u32>(f32(low))>>23u)-127;
        stones = stones&(stones-1u);
        var place: vec4f = textureLoad(ledgeTex,vec2i(i,0),0);
        var data: vec4f = textureLoad(ledgeTex,vec2i(i,1),0);
        var seed: f32 = data.x;
        var rand: f32 = data.y;
        var h: f32 = data.z;
        var z: f32 = place.z;
        var r: f32 = place.w;
        var center: vec3f = place.xyz;
        var rel: vec3f = ground-center;
        var radial: vec3f = rel-dot(rel,keyLight())*keyLight();
        var shadeMask: f32 = smoothstep(-0.17,0.13,-dot(rel,keyLight()));
        var castShade: f32 = (1.0-smoothstep(0.513,1.36,dot(radial,radial)/(r*r)))*shadeMask;
        castShade *= 1.0-smoothstep(6.31,14.44,dot(rel,rel)/(r*r));
        occlusion = min(occlusion,1.0-0.631*castShade);
        if ((geometry&low)==0u) { continue; }
        var nearZ: f32 = center.z-eye.z;
        if (nearZ < min(0.0,result.a*ray.z)-1.31*r || nearZ > max(0.0,result.a*ray.z)+1.31*r) { continue; }
        var origin: vec3f = eye-center;
        var a: f32 = (rand-0.5)*0.79;
        var q: vec3f = vec3f(turn(origin.xy,a),origin.z);
        var v: vec3f = vec3f(turn(ray.xy,a),ray.z);
        var width: vec3f = vec3f(1.231,0.549+0.351*rand,1.31)*r;
        // Chamfered blocks, split at a second oblique fracture plane.
        var inv: vec3f = mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),v))/max(abs(v),vec3f(0.000001));
        var b: vec3f = -q*inv;
        var e: vec3f = abs(inv)*width;
        var f: vec3f = b-e;
        var g: vec3f = b+e;
        var lo: f32 = max(f.x,max(f.y,f.z));
        var hi: f32 = min(g.x,min(g.y,g.z));
        if (hi >= max(lo,0.0) && lo < result.a) {
            // The eye may be inside the slab, even when outside the stone.
            var farNormal: vec3f = sign(v)*step(g,vec3f(hi));
            var norm: vec3f = vec3f(0.0,0.0,-sign(v.z));
            if (lo == f.x) { norm = vec3f(-sign(v.x),0.0,0.0); }
            else if (lo == f.y) { norm = vec3f(0.0,-sign(v.y),0.0); }
            for (var j: i32 = 0; j < 4; j++) {
                var l: f32 = 1.571*f32(j)+seed+0.417*rand;
                var axis: vec3f = normalize(vec3f(cos(l),0.811+rand*0.671,sin(l)));
                var den: f32 = dot(axis,v);
                var gap: f32 = r*(0.541+0.257*rand)-dot(axis,q);
                if (den == 0.0 && gap < 0.0) { hi = -1.0; break; }
                var cut: f32 = gap/max(abs(den),0.0000001)*sign(den);
                if (den < 0.0 && cut > lo) { lo = cut; norm = axis; }
                if (den > 0.0 && cut < hi) { hi = cut; farNormal = axis; }
            }
            // Round the broken lower corners with an ellipsoid inscribed in
            // the slab bounds. Keep the split planes on the exposed crown.
            var axes: vec3f = vec3f(0.913+0.081*rand,1.093,0.893+0.103*seed)*width;
            var w: vec3f = q/axes;
            var dir: vec3f = v/axes;
            var av: f32 = dot(dir,dir);
            var peak: f32 = -dot(w,dir)/av;
            var closest: vec3f = w+peak*dir;
            var chord: f32 = (1.0-dot(closest,closest))/av;
            if (chord<0.0) { continue; }
            var reach: f32 = sqrt(chord);
            hi = min(hi,peak+reach);
            lo = max(lo,peak-reach);
            if (hi < lo || hi <= 0.0 || lo > result.a) { continue; }
            var inside: bool = lo <= 0.0;
            if (inside) { lo = hi; norm = farNormal; }
            var pos: vec3f = q+v*lo;
            var bevel: vec3f = normalize(pos/(axes*axes));
            var blend: f32 = smoothstep(0.709,0.999,dot(pos/axes,pos/axes));
            norm = normalize(mix(norm,bevel,blend));
            if (inside) { norm = -norm; }
            if (hi >= lo && lo < result.a) {
                var p: vec3f = eye+ray*lo;
                var normal: vec3f = vec3f(turn(norm.xy,-a),norm.z);
                var uv: vec2f = vec2f(p.x+0.71*p.z,p.y+0.41*p.z-0.23*p.x);
                var chip: f32 = fbm(uv*vec2f(3.631,5.791));
                var k: f32 = 0.46*chip+0.54*fbm(uv*vec2f(12.91,16.13)+vec2f(1.91*chip));
                // Filter detail below one pixel as the lens or viewpoint departs
                // from the authored shot. Oblique surfaces span a wider footprint.
                var pixel: f32 = rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.241);
                var footprint: f32 = lo*pixel/max(0.13,abs(dot(ray,normal)));
                var motion: f32 = length(eye-authoredEye())+abs(rigFov()-1.0)+length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
                var weight: f32 = smoothstep(0.0,0.39,motion);
                var du: f32 = mix(noise2(uv*84.71),0.5,weight*smoothstep(0.5,1.8,84.71*footprint));
                k = 0.77*k+0.23*noise2(vec2f(p.z+0.57*p.x,p.y+0.131*chip)*vec2f(13.0,43.0));
                var strataY: f32 = p.y+0.11*p.x+0.039*chip+0.011*du;
                var bands: f32 = noise2(vec2f(3.71*p.z,51.07*strataY));
                var facets: f32 = noise2(139.71*uv+vec2f(0.037*strataY));
                bands = mix(bands,0.5,weight*smoothstep(0.5,1.8,51.07*footprint));
                facets = mix(facets,0.5,weight*smoothstep(0.5,1.8,139.71*footprint));
                k += 0.227*(bands-0.5)+0.19*(facets-0.5);
                var crack: f32 = 1.0-smoothstep(0.013,0.063,abs(chip-0.391));
                var n: vec3f = normalize(normal+vec3f(k-0.5,du-0.5,chip-0.43)*0.69);
                n = normalize(n+vec3f(0.13,0.26,-0.076)*crack);
                var ao: f32 = smoothstep(-0.217,0.21,p.y-h);
                var lit: f32 = sat(dot(n,keyLight())+0.11);
                var albedo: vec3f = mix(vec3f(0.091,0.021,0.013),vec3f(0.83,0.451,0.291),smoothstep(0.19,0.816,k+0.219*(du-0.5)));
                var col: vec3f = albedo*(vec3f(0.719,0.461,0.527)+vec3f(2.16,1.13,0.611)*lit*uniforms.sunlight)*(0.62+0.38*ao);
                col *= (1.0-0.39*crack)*(0.697+0.23*du+0.221*facets+0.169*bands);
                col += vec3f(0.34,0.191,0.109)*pow(sat(1.0+dot(n,ray)),4.0);
                result = vec4f(col,lo);
                visible = 0.0;
            }
        }
    }
    var solid: vec3f = result.rgb-visible*(1.0-occlusion)*background.rgb;
    // Back to front, after all opaque intersections are known.
    var turf: u32 = u32(mask.y);
    var facing: f32 = smoothstep(0.01,0.15,abs(ray.z));
    if (turf == 0u || facing == 0.0) { return vec4f(solid,result.a); }
    for (var order: i32 = 14; order >= 0; order--) {
        var i: i32 = order;
        if (ray.z < 0.0) { i = 14-order; }
        if ((turf & (1u << u32(i)))==0u) { continue; }
        var id: f32 = f32(i);
        var place: vec4f = textureLoad(ledgeTex,vec2i(i,0),0);
        var data: vec4f = textureLoad(ledgeTex,vec2i(i,1),0);
        var seed: f32 = data.x;
        var rand: f32 = data.y;
        var h: f32 = data.z;
        var z: f32 = place.z;
        var r: f32 = place.w;
        var center: vec3f = place.xyz;
        var nearZ: f32 = center.z-eye.z;
        if (nearZ*ray.z <= 0.0 || abs(nearZ) >= result.a*abs(ray.z)) { continue; }
        var delta: vec3f = eye+ray*nearZ/rigDivide(ray.z)-center;
        if (abs(delta.x) > 0.931+0.711*r || abs(delta.y) > 0.97+1.69*r) { continue; }
        var stalk: f32 = nearZ/rigDivide(ray.z);
        if (stalk > 0.071 && stalk < result.a && delta.y > 0.051 && delta.y < 0.881) {
            var root: vec2f = delta.xy-vec2f(0.651*r+0.071,0.051);
            var s: f32 = root.x/max(0.091,root.y)-0.171*root.y*sin(t*2.0+id);
            var stem: f32 = floor(14.0*s);
            var lengthY: f32 = (0.191+0.291*hashCell(vec2i(vec2f(stem,id))))*bell(0.981*s);
            var d: f32 = abs(fract(14.0*s)-0.5)*max(0.091,root.y);
            var blade: f32 = (1.0-smoothstep(0.014,0.037+0.009*stalk,d))*(1.0-smoothstep(lengthY-0.041,lengthY,root.y));
            var hay: vec3f = mix(vec3f(0.119,0.039,0.007),vec3f(1.31,0.671,0.237),sat(root.y*1.43));
            solid = mix(solid,hay,0.89*blade*facing*smoothstep(0.071,0.23,stalk));
        }
    }
    return vec4f(solid,result.a);
}
// Swifts bank on different thermals. Project each pair of tapered,
// articulated wings through the same ray as the terrain.
fn swift(k: f32, t: f32) -> vec4f {
    var id: f32 = hashCell(vec2i(vec2f(k,34.0)));
    var phase: f32 = t+1.93*id+0.097*k;
    var z: f32 = 26.13+6.11*sin(phase)+9.031*id;
    var pos: vec3f = vec3f(-13.17+4.73*cos(phase)+2.631*cos(3.61*k),9.51+2.31*sin(2.0*phase+1.21*k)+1.71*cos(0.71*k),z);
    return vec4f(pos,id);
}
fn flock(eye: vec3f, ray: vec3f, scene: vec4f, t: f32, lanes: u32) -> vec3f {
    if (lanes == 0u || abs(ray.z) <= 0.01) { return scene.rgb; }
    var m: f32 = 0.0;
    var birds: u32 = lanes;
    for (var j: i32 = 0; j<23; j++) {
        if (birds==0u) { break; }
        var bit: u32 = birds&(0u-birds);
        var k: f32 = f32(i32(bitcast<u32>(f32(bit))>>23u)-127);
        birds = birds&(birds-1u);
        var bird: vec4f = swift(k,t);
        var id: f32 = bird.w;
        var phase: f32 = t+1.93*id+0.097*k;
        var pos: vec3f = bird.xyz;
        var d: f32 = (pos.z-eye.z)/rigDivide(ray.z);
        if (d <= 0.0 || d > scene.a) { continue; }
        var q: vec2f = (eye+ray*d-pos).xy;
        if (dot(q,q) > 0.751) { continue; }
        q = turn(q,sin(phase+k)*0.941)/(0.69+0.371*id);
        var u: f32 = abs(q.x)*2.137;
        var flap: f32 = 0.19*sin(8.0*t+6.21*id);
        var wing: f32 = abs(q.y-u*(flap+0.24-0.24*u))-0.057*(1.0-u);
        var hull: f32 = length(vec2f(q.x*1.87,q.y))-0.096;
        var aa: f32 = clamp(d*rigFov()/max(uniforms.resolution.y,120.0),0.00001,0.39);
        var body: f32 = min(hull,max(wing,u-1.0));
        m = max(m,(1.0-smoothstep(-aa,aa,body))*smoothstep(0.0,0.25,d)*smoothstep(0.01,0.15,abs(ray.z)));
    }
    return mix(scene.rgb,vec3f(0.059,0.031,0.049),m);
}
fn draw(uv: vec2f) -> vec4f {
    var field: vec4f = reconstruct(uv);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var t: f32 = tau();
    var layer: vec4f = scree(eye,ray,field,t,uv);
    var tile: vec2i = clamp(vec2i(uv*vec2f(128.0,72.0)),vec2i(0),vec2i(127,71));
    var birds: u32 = u32(textureLoad(tileTex,tile,0).w);
    var c: vec3f = flock(eye,ray,layer,t,birds);
    var radiance: vec3f = c+scatter(eye,ray,layer.a,t);
    var grain: f32 = (hashCell(vec2i(floor(uv*uniforms.resolution)))-0.5)*0.016;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
