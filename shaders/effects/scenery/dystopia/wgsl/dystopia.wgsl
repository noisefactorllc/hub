// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var fieldTex: texture_2d<f32>;
@group(0) @binding(2) var blockTex: texture_2d<f32>;
@group(0) @binding(3) var boundsTex: texture_2d<f32>;
@group(0) @binding(4) var rangeTex: texture_2d<f32>;
@group(0) @binding(5) var peakTex: texture_2d<f32>;
@group(0) @binding(6) var cellTex: texture_2d<f32>;

@group(0) @binding(7) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(8) var<uniform> viewTanHalfFov: f32;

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

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

// Explicit interpolation keeps the world grid continuous on nearest-sampled surfaces.
fn fields(uv: vec2f) -> vec3f {
    var xy: vec2f = clamp(uv*768.0-vec2f(0.5),vec2f(0.0),vec2f(766.999));
    var i: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var a: vec3f = textureLoad(fieldTex,i,0).rgb;
    var b: vec3f = textureLoad(fieldTex,i+vec2i(1,0),0).rgb;
    var c: vec3f = textureLoad(fieldTex,i+vec2i(0,1),0).rgb;
    var d: vec3f = textureLoad(fieldTex,i+vec2i(1,1),0).rgb;
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}

fn cachedHeight(uv: vec2f) -> f32 {
    // Each cell already holds the four neighbouring height samples.
    var xy: vec2f = clamp(uv*768.0-vec2f(0.5),vec2f(0.0),vec2f(766.999));
    var f: vec2f = fract(xy);
    var h: vec4f = textureLoad(cellTex,vec2i(floor(xy)),0);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

// Integer avalanche keeps the same masonry and rock field on both backends.
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    let cell = vec2u(vec2i(floor(p))) * vec2u(1597334677u,3812015801u);
    let next = cell + vec2u(1597334677u,3812015801u);
    var h = vec4u(cell.x,next.x,cell.x,next.x) ^ vec4u(cell.y,cell.y,next.y,next.y);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    let r = vec4f(h ^ (h >> vec4u(16u)))*2.32830643654e-10;
    var f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(r.x,r.y,f.x),mix(r.z,r.w,f.x),f.y);
}

fn strata(origin: vec2f) -> f32 {
    var p: vec2f = origin;
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

// A single pair of neighbouring cell distances controls both the
// displaced salt lip in the height field and its glancing highlights.
fn mineral(p: vec2f) -> vec4f {
    var base: vec2f = floor(p);
    var f: vec2f = fract(p);
    var nearest: f32 = 8.0;
    var second: f32 = 8.0;
    var pore: vec2f = vec2f(0.0);
    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            var g: vec2f = vec2f(f32(i),f32(j));
            var cell: vec2f = base+g;
            var seed: vec2f = vec2f(hashCell(vec2i(cell+vec2f(13.0,29.0))),hashCell(vec2i(cell+vec2f(57.0,83.0))));
            var r: vec2f = f-g-vec2f(0.19)-0.62*seed;
            var d: f32 = dot(r,r);
            if (d < nearest) {
                second = nearest;
                nearest = d;
                pore = r;
            } else { second = min(second,d); }
        }
    }
    return vec4f(sqrt(nearest),sqrt(second)-sqrt(nearest),pore);
}

fn saltJoint(p: vec2f) -> f32 {
    var warp: vec2f = vec2f(noise2(p*2.77),noise2(p*7.13));
    return mineral(p*vec2f(0.504,0.604)+warp*vec2f(0.073,0.028)).y;
}

fn basin(p: vec2f) -> f32 {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var wave: f32 = sin(0.61*p.x+0.36*p.y-2.0*phase+1.6*sin(p.y*0.28+phase));
    var channel: f32 = abs(7.2*sin((p.x-1.85*sin(p.y*0.34)-0.055*p.y)*0.14));
    var heave: f32 = uniforms.upheaval*pow(0.5+0.5*wave,4.0);
    var bed: f32 = smoothstep(0.92,6.4,channel+1.9*noise2(p*0.65));
    var q: vec2f = p*vec2f(0.34,0.56);
    var ridge: f32 = strata(q+vec2f(noise2(q*1.7),0.0));
    var rock: f32 = 0.035*ridge+bed*((1.42+2.0*heave)*ridge*ridge-0.085+0.47*heave);
    var joint: f32 = saltJoint(p);
    var lip: f32 = smoothstep(0.0,0.093,joint)*(1.0-smoothstep(0.098,0.31,joint));
    var uplift: f32 = 0.064*lip-0.017*(1.0-smoothstep(0.0,0.075,joint));
    // Crags rise in ledges along an inclined bedding plane.
    var layer: f32 = 3.52*rock+0.17*p.x-0.063*p.y+0.29*noise2(p*1.34);
    var face: f32 = rock+0.087*(smoothstep(0.39,0.61,fract(layer))-fract(layer));
    var shelf: f32 = smoothstep(0.17,0.59,rock)*(0.37+0.57*noise2(p*vec2f(4.6,2.1)));
    return mix(rock,face,shelf)+uplift*(0.47+0.69*ridge)*(1.0-smoothstep(0.12,0.43,rock));
}

// Intersect tight group bounds before projecting a ray into each solid.
// Return the entry distance and block index. A negative index means sky.
fn city(eye: vec3f, ray: vec3f, limit: f32) -> vec2f {
    var best: vec2f = vec2f(limit,-1.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(0.0000001));
    for (var g: i32 = 0; g < 16; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var a: vec3f = (lo.xyz-eye)*inv;
        var b: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(a,b);
        var leave: vec3f = max(a,b);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(leave.x,min(leave.y,leave.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var p: vec3f = eye-textureLoad(blockTex,vec2i(0,i),0).xyz;
            var u: vec4f = textureLoad(blockTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(blockTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(blockTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,p),dot(v.xyz,p),dot(w.xyz,p));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var size: vec3f = vec3f(u.w,v.w,w.w);
            var reciprocal: vec3f = vec3f(1.0)/(d+vec3f(0.0000001));
            var front: vec3f = -o*reciprocal-size*abs(reciprocal);
            var back: vec3f = -o*reciprocal+size*abs(reciprocal);
            var t: f32 = max(front.x,max(front.y,front.z));
            if (t > 0.001 && t < best.x && t <= min(back.x,min(back.y,back.z))) {
                best = vec2f(t,f32(i));
            }
        }
    }
    return best;
}

// Project world positions onto the sun's orthographic depth grid. Compare
// depth before filtering so light leaks do not follow hard silhouettes.
fn visibility(p: vec3f, solar: vec2f, originX: f32) -> f32 {
    var plane: vec2f = p.xy-p.z*solar-vec2f(originX,0.0);
    var pos: vec2f = plane*8.0+vec2f(255.5,127.5);
    var i: vec2i = clamp(vec2i(floor(pos)),vec2i(0),vec2i(510,254));
    var f: vec2f = fract(pos);
    var z: vec4f = textureLoad(cellTex,i+vec2i(0,768),0);
    var occluded: vec4f = smoothstep(vec4f(0.13),vec4f(0.54),z-vec4f(p.z));
    var shade: f32 = mix(mix(occluded.x,occluded.y,f.x),mix(occluded.z,occluded.w,f.x),f.y);
    return 1.0-shade*(1.0-smoothstep(14.0,15.8,max(abs(plane.x)*0.5,abs(plane.y))));
}

fn stone(hit: vec2f, world: vec3f, ray: vec3f, light: vec3f, sun: f32, px: f32) -> vec3f {
    var i: i32 = i32(hit.y);
    var center: vec4f = textureLoad(blockTex,vec2i(0,i),0);
    var u: vec4f = textureLoad(blockTex,vec2i(1,i),0);
    var v: vec4f = textureLoad(blockTex,vec2i(2,i),0);
    var w: vec4f = textureLoad(blockTex,vec2i(3,i),0);
    var point: vec3f = world-center.xyz;
    var local: vec3f = vec3f(dot(u.xyz,point),dot(v.xyz,point),dot(w.xyz,point));
    var edge: vec3f = vec3f(u.w,v.w,w.w)-abs(local);
    var bevel: f32 = min(0.042+0.4*px,0.38*min(u.w,min(v.w,w.w)));
    var weight: vec3f = sign(local)*(vec3f(1.0)-smoothstep(vec3f(0.0),vec3f(bevel),edge));
    var n: vec3f = normalize(weight.x*u.xyz+weight.y*v.xyz+weight.z*w.xyz);
    var p: vec2f = local.xy;
    var circuit: f32 = center.w;
    if (edge.x < min(edge.y,edge.z)) { p = local.zy; circuit = 0.0; }
    if (edge.y < min(edge.x,edge.z)) { p = local.xz; circuit = 0.0; }
    if (i < 50) { p.y += center.y; }
    if (circuit > 0.0) { p.y += v.w-circuit; }
    var patina: vec2f = p+vec2f(7.3,2.16)*f32(i);
    var streak: f32 = strata(patina*vec2f(10.0,0.39));
    var panel: vec2f = floor(patina*vec2f(6.0,1.9));
    var plate: f32 = hashCell(vec2i(panel));
    var rib: f32 = smoothstep(0.38,0.49,abs(fract(patina.x*6.0)-0.5));
    var cut: f32 = smoothstep(0.43,0.49,abs(fract(patina.y*1.9)-0.5));
    // Suppress subpixel ribs and indicators along grazing faces.
    var width: f32 = px/max(0.18,abs(dot(ray,n)));
    var detail: f32 = 1.0-smoothstep(0.026,0.124,width);
    var material: f32 = (0.18+1.76*streak*streak)*max(0.05,1.0+detail*(0.73*plate-0.65*rib-0.45*cut));
    // Edge wear catches the low, hot light reflected by the salt basin.
    var wear: f32 = exp(-abs(fract(patina.x*1.8)-0.19-0.014*plate)*31.0)*detail;
    material += wear*(0.1+0.55*plate);
    // Look past the chipped lip into recessed metal bays. Project the
    // view into each block's tangent frame, including the rotating gates.
    var tangent: vec3f = u.xyz;
    var vertical: vec3f = v.xyz;
    if (edge.x < min(edge.y,edge.z)) { tangent = w.xyz; }
    if (edge.y < min(edge.x,edge.z)) { vertical = w.xyz; }
    var facing: f32 = max(0.16,-dot(ray,n));
    var parallax: vec2f = vec2f(dot(tangent,ray),dot(vertical,ray))/facing;
    var bay: vec2f = patina*vec2f(1.87,0.76);
    var inlay: vec2f = (fract(bay)-vec2f(0.5))*vec2f(0.535,1.316);
    var id: f32 = hashCell(vec2i(floor(bay)));
    var gutter: vec2f = vec2f(0.233,0.595)-abs(inlay);
    var reveal: f32 = min(gutter.x,gutter.y);
    var resolve: f32 = 1.0-smoothstep(0.047,0.174,width);
    var recess: f32 = smoothstep(0.29,0.7,id)*smoothstep(-width,width,reveal)*resolve;
    var well: vec2f = inlay+parallax*(0.019+0.034*id);
    var slat: f32 = abs(fract(9.4*well.y)-0.5);
    var louver: f32 = smoothstep(0.08,0.37,slat)*(1.0-smoothstep(0.014,0.064,width));
    var trim: f32 = exp(-abs(reveal+0.011)/max(0.005,width*0.55))*min(1.0,0.014/width);
    var abrasion: f32 = noise2(patina*vec2f(74.0,15.0));
    material *= 1.0-recess*(0.31+0.53*louver);
    material *= 1.0+detail*0.47*(abrasion-0.5);
    // Vesicles in the basalt retain a broken, glassy lip on the side
    // facing the light. Resolve pits in the moving local tangent frame.
    var pores: vec4f = mineral(patina*vec2f(4.4,3.6)+vec2f(0.275*streak,0.171*abrasion));
    var pit: f32 = 1.0-smoothstep(0.055,0.215,pores.x);
    var crust: f32 = smoothstep(0.09,0.19,pores.x)*(1.0-smoothstep(0.19,0.25,pores.x));
    var erode: f32 = smoothstep(0.19,0.67,streak+0.19*(plate-0.5))*detail;
    var wall: vec3f = tangent*pores.z+vertical*pores.w;
    n = normalize(n+wall*(3.76*crust-6.31*pit)*erode+detail*(0.19*abrasion-0.095)*tangent);
    material *= 1.0-0.87*pit*erode;
    material += 0.95*crust*erode*(0.27+0.73*plate);
    var poreFacing: f32 = clamp(dot(normalize(wall+vec3f(0.00001)),light),-1.0,1.0);
    var lipShadow: f32 = smoothstep(0.03,0.158,pores.x)*(1.0-smoothstep(0.158,0.249,pores.x));
    material *= 1.0-0.73*erode*lipShadow*max(poreFacing,0.0);
    var diffuse: f32 = max(0.0,dot(n,light))*sun;
    var rim: f32 = pow(1.0-clamp(-dot(ray,n),0.0,1.0),4.0);
    var fill: f32 = max(0.0,dot(n,vec3f(0.965,0.15,0.19)));
    var bounce: f32 = fill*(0.57+0.43*smoothstep(0.05,2.1,world.y));
    if (i >= 50) { bounce *= 0.38; }
    var col: vec3f = (vec3f(0.012,0.006,0.009)+vec3f(0.95,0.237,0.039)*diffuse+vec3f(0.56,0.127,0.024)*bounce)*material;
    var flutes: f32 = smoothstep(0.36,0.5,abs(fract(patina.x*1.8)-0.5));
    col *= 1.0-0.65*mix(0.14,flutes,1.0-smoothstep(0.06,0.29,width));
    col += vec3f(1.3,0.39,0.10)*rim*(0.045+diffuse+0.23*bounce);
    // Broad reflected skylight separates oxidized plates even in full shade.
    var bounceRay: vec3f = reflect(ray,n);
    var skyBand: f32 = exp(-5.7*abs(bounceRay.y-0.11));
    var edgeSun: f32 = pow(max(0.0,dot(bounceRay,light)),42.0);
    var sheen: f32 = (0.25+0.75*plate)*(0.38+0.61*streak);
    var enamel: f32 = (0.048+0.19*skyBand)*sheen*(1.0-0.75*recess);
    col += vec3f(0.56,0.294,0.195)*enamel*(0.29+0.71*material);
    col += vec3f(1.41,0.67,0.22)*(0.025+0.15*bounce+0.41*diffuse)*trim*resolve*(0.39+id);
    col += vec3f(3.8,1.34,0.32)*edgeSun*sun*(0.16+0.9*sheen);
    // The stepped slabs throw red spill onto the darker undersides.
    if (i>100 && i<120) {
        var radial: f32 = max(abs(local.x)/u.w,abs(local.z)/w.w);
        var cavity: f32 = exp(-11.0*abs(radial-0.73))*max(0.0,-n.y);
        var strips: f32 = 0.49+0.51*cos(12.5663706*fract(uniforms.time)+f32(i)*0.74+13.0*radial);
        col += vec3f(0.78,0.081,0.01)*cavity*(0.04+0.49*strips)*(0.24+0.76*plate);
    }
    var shelf: f32 = abs(well.y-0.277+0.093*plate);
    var dial: f32 = exp(-shelf/max(0.007,width))*min(1.0,0.014/width);
    var slots: f32 = smoothstep(0.06,0.31,abs(fract(well.x*13.0)-0.5));
    var stream: f32 = 0.58+0.42*cos(18.84955592*fract(uniforms.time)+id*71.0+4.0*well.x);
    col += vec3f(3.87,0.89,0.102)*recess*stream*dial*slots*smoothstep(0.71,0.94,id)*detail;
    var beacon: f32 = 0.0;
    if (circuit < 0.0) {
        beacon = exp(-abs(p.x+0.19)/max(0.005,px*0.57))*smoothstep(4.0,4.1,p.y)*(1.0-smoothstep(8.8,8.81,p.y));
        beacon *= (0.34+0.66*smoothstep(0.05,0.10,fract(p.y*3.2)));
    }
    var lights: f32 = step(0.934,plate)*exp(-abs(fract(patina.y*1.9)-0.51)/max(0.018,width*0.67));
    if (circuit > 0.0) {
        var scan: f32 = 0.55+0.45*cos(12.5663706*fract(uniforms.time)+p.x*3.0);
        var line: f32 = exp(-abs(p.y)/max(0.009,px*0.6))*min(1.0,0.022/max(px,0.001));
        col += vec3f(5.3,0.46,0.022)*scan*(line+0.08*exp(-abs(p.y)*14.0));
    }
    if ((i < 50 || i >= 130) && world.y < 2.18) {
        var saltLine: f32 = 0.7+0.41*streak+0.25*abrasion;
        var height: f32 = world.y-saltLine;
        var clump: f32 = smoothstep(0.41,0.72,strata(patina*vec2f(4.8,3.2)+vec2f(2.3,1.1)));
        var deposit: f32 = clump*(1.0-smoothstep(-0.67,0.23,height));
        var rimSalt: f32 = exp(-14.0*abs(height))*(0.18+0.82*abrasion);
        var crystal: vec3f = vec3f(1.61,1.06,0.664)*(0.236+1.02*diffuse+0.56*bounce);
        col = mix(col,crystal,clamp(0.77*deposit+0.6*rimSalt,0.0,0.88));
    }
    if (i >= 50 && i < 100 && i != 96) {
        // One distance vanishes on every panel. The second closest plane
        // measures proximity to a fracture along its perimeter.
        var seam: f32 = min(max(edge.x,edge.y),max(min(edge.x,edge.y),edge.z));
        var ember: f32 = 0.53+0.47*sin(12.5663706*fract(uniforms.time)+f32(i)*1.17);
        var fracture: f32 = noise2(patina*vec2f(4.56,6.19)+vec2f(0.63*streak,0.47*abrasion));
        var burn: f32 = 1.0-smoothstep(0.002,0.036+0.029*id,seam+0.149*(0.53-fracture));
        var interior: f32 = 1.0-smoothstep(-0.42,0.68,local.y/v.w);
        var broad: f32 = exp(-10.0*max(0.0,seam));
        col += vec3f(3.37,1.17,0.237)*(0.77*burn+0.15*broad)*ember*(0.39+0.61*streak)*(0.18+0.82*interior)*smoothstep(0.44,0.81,fracture);
    }
    return col+vec3f(4.3,0.14,0.009)*(beacon+lights*detail*min(1.0,0.028/max(width,0.001)));
}

fn scene(pixel: vec2f) -> vec4f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var orbit: vec2f = vec2f(cos(phase),sin(phase));
    var aspect: f32 = uniforms.resolution.x/uniforms.resolution.y;
    var scale: f32 = max(1.0,1.37/aspect);
    var uv: vec2f = (pixel-vec2f(0.5))*vec2f(aspect,1.0)*scale;
    var footprint: f32 = abs(dpdy(uv.y));
    var eye: vec3f = vec3f((uniforms.travel-0.5)*72.0,1.9+3.9*uniforms.altitude,(uniforms.approach-0.5)*10.0);
    var ray: vec3f = normalize(vec3f(uv.x-0.002*eye.x+0.09*orbit.y,uv.y+0.144,1.13));
    if (rigChanged()) {
        var film: vec2f = uv*rigFov();
        ray = normalize(vec3f(film.x-0.002*eye.x+0.09*orbit.y,film.y+0.144,1.13));
        ray = rigDirection(ray,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
        eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
        footprint *= rigFov();
    }
    var view: vec2f = ray.xy/max(0.00001,ray.z);
    if (rigChanged()) {
        // Keep the front sky projection. Continue it around the sides
        // without a second sun or a singularity at the zenith.
        var wrap: f32 = rigBlend()*(1.0-smoothstep(0.075,0.57,ray.z));
        var denom: f32 = mix(max(0.0,ray.z),0.57+0.36*max(ray.y,0.0),wrap);
        view.x = ray.x/denom;
        view.y = ray.y/mix(max(0.0,ray.z),0.68+0.32*length(ray.xz),wrap);
    }
    var solar: vec2f = vec2f(0.201,0.113+0.30*uniforms.sunHeight);
    var light: vec3f = normalize(vec3f(solar,1.0));
    var radius: f32 = length(view-solar);
    if (rigChanged()) {
        radius = mix(radius,1.07*length(ray-light),rigBlend()*(1.0-smoothstep(0.25,0.57,ray.z)*(1.0-smoothstep(0.5,0.79,ray.y))));
    }
    var drift: vec2f = vec2f(0.62*uniforms.wind,0.09*orbit.y);
    var hit: vec2f = city(eye,ray,150.0);
    var originX: f32 = floor(eye.x*8.0)*0.125;
    var limit: f32 = min(50.0,hit.x);
    var t: f32 = 0.2;
    var raised: f32 = smoothstep(0.0,2.0,eye.y-(1.9+3.9*uniforms.altitude));
    var floorT: f32 = (eye.y-0.19)/max(-ray.y,0.000001);
    var ceiling: f32 = 1.62+2.58*uniforms.upheaval;
    // A high ridge can be closer than the plain behind it. Skip the
    // search only when even the top of the relief is beyond the fade.
    var reliefT: f32 = (eye.y-ceiling)/max(-ray.y,0.000001);
    let flatOnly = raised >= 1.0 && reliefT >= 47.0 && floorT <= 120.0 && floorT < hit.x;
    var ground: bool = false;
    var origin: vec2f = floor(vec2f((uniforms.travel-0.5)*72.0,(uniforms.approach-0.5)*10.0)*16.0)/16.0;
    if (rigChanged()) {
        // Shift the height cache toward the look direction, snapped to the world grid.
        var lead: vec2f = 18.0*(rigDirection(vec3f(0.0,0.0,1.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0)).xz-vec2f(0.0,1.0));
        origin = floor((rigOrigin(vec3f((uniforms.travel-0.5)*72.0,1.9+3.9*uniforms.altitude,(uniforms.approach-0.5)*10.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0).xz+lead)*16.0)/16.0;
    }
    // The original shot caps the horizon search. A lowered view can see relief above it.
    if (!flatOnly && (ray.y < 0.0 || eye.y <= ceiling)) {
        if (ray.y < -0.001) { t = max(t,(ceiling-eye.y)/ray.y); }
        var inv: vec2f = vec2f(1.0)/max(abs(ray.xz),vec2f(0.000001));
        var signX: f32 = step(0.0,ray.x);
        var stride: f32 = min(inv.x,inv.y);
        var slope: f32 = min(0.0,ray.y)*stride;
        for (var i: i32 = 0; i < 320; i++) {
            if (t >= limit) { break; }
            var q: vec3f = eye+t*ray;
            if (ray.y >= 0.0 && q.y > ceiling) { break; }
            var grid: vec2f = (q.xz-origin)*16.0+vec2f(383.5,-0.5);
            if (min(grid.x,grid.y) < 0.0 || max(grid.x,grid.y) >= 767.0) {
                var clearance: f32 = q.y-basin(q.xz);
                if (clearance < 0.001+t*0.00017) { ground = true; break; }
                t += max(0.014+t*0.004,clearance*0.59);
                continue;
            }
            var cap: vec4f = textureLoad(peakTex,vec2i(grid*0.125),0);
            if (q.y+slope > cap.z) { t += stride; continue; }
            if (q.y+0.5*slope > cap.y) { t += 0.5*stride; continue; }
            var ring: vec2f = abs(vec2f(signX,step(0.0,ray.z))-fract(grid*0.125))*inv;
            var escape: f32 = 0.5*min(ring.x,ring.y);
            if (q.y+min(0.0,ray.y)*escape > cap.x) {
                t += escape+0.000009;
                continue;
            }
            // Solve the ray's height above the bilinear patch between
            // consecutive grid crossings, including both tangency roots.
            var f: vec2f = fract(grid);
            var edge: vec2f = abs(vec2f(signX,step(0.0,ray.z))-f)*inv;
            var span: f32 = min(edge.x,edge.y)*0.0625;
            var h: vec4f = textureLoad(cellTex,vec2i(grid),0);
            var v: vec2f = ray.xz*16.0;
            var delta: vec2f = vec2f(h.y-h.x,h.z-h.x);
            var twist: f32 = h.w-h.y-h.z+h.x;
            var c: f32 = q.y-h.x-dot(delta,f)-twist*f.x*f.y;
            if (c <= 0.0) { ground = true; break; }
            var b: f32 = ray.y-dot(delta,v)-twist*(v.x*f.y+v.y*f.x);
            var disc: f32 = b*b+4.0*twist*v.x*v.y*c;
            if (disc >= 0.0) {
                var divisor: f32 = sqrt(disc)-b;
                if (span*divisor >= 2.0*c) {
                    t += 2.0*c/max(0.0000001,divisor);
                    ground = t < limit;
                    break;
                }
            }
            t += span+0.000009;
        }
    }
    var glow: f32 = exp(-4.7*radius);
    var haze: vec3f = vec3f(1.46,0.32,0.065)+vec3f(1.9,0.95,0.24)*glow;
    var col: vec3f = haze;
    if ((!ground && hit.y < 0.0 && !flatOnly) || (raised < 1.0 && ground && t > 21.0 && hit.x > 28.0)) {
        var sky: vec2f = view*vec2f(2.8,6.4);
        // Continue the clouds over the horizon with a wind-sheared deck.
        // Crossfade densities while both projections are well conditioned.
        // The first ridge completely hides the sky below this elevation.
        if (view.y > -0.055-(eye.y-1.9-3.9*uniforms.altitude)/165.0) {
            var overhead: f32 = rigBlend()*(1.0-smoothstep(0.58,0.86,ray.z)*(1.0-smoothstep(0.37,0.81,ray.y)));
            var deck: vec2f = vec2f(0.91*ray.x+0.414*ray.z,0.91*ray.z-0.414*ray.x);
            deck = 1.48*deck/max(0.52,0.64+ray.y)+vec2f(0.41,-0.47);
            var capUV: vec2f = deck*vec2f(2.8,5.0);
            var cloud: f32 = 0.0;
            var veil: f32 = 0.0;
            var cirrus: f32 = 0.0;
            var filaments: f32 = 0.0;
            var high: f32 = 0.0;
            var facing: f32 = 0.0;
            // Only the overlap needs both cloud projections.
            let layers = select(1,2,overhead > 0.0 && overhead < 1.0);
            for (var layer = 0; layer < layers; layer++) {
                var base: vec2f = sky;
                var silk: vec2f = view*vec2f(7.0,58.0);
                var gust: vec2f = view*vec2f(52.0,274.0);
                var stretch: f32 = 3.8;
                if (overhead >= 1.0 || layer == 1) {
                    base = capUV;
                    silk = deck*vec2f(7.0,18.0)+vec2f(3.1,0.0);
                    gust = deck*vec2f(40.0,90.0);
                    stretch = 2.4;
                }
                var low: f32 = strata(base-drift*0.25+vec2f(3.0,1.4));
                var hazeLayer: f32 = strata(base*vec2f(1.6,stretch)+vec2f(low*1.3,low)-drift);
                var streak: f32 = strata(silk-drift+vec2f(0.0,low*3.1+0.95*hazeLayer));
                var fibers: f32 = noise2(gust+vec2f(4.7*hazeLayer,1.16*low)-drift*2.4);
                // Take the second sample toward the light to reveal the curls.
                var shelfUV: vec2f = base*vec2f(1.11,0.71)-drift*0.78+vec2f(0.7*hazeLayer,0.48*low);
                var shear: vec2f = vec2f(0.27*orbit.y,0.18*orbit.x);
                var point: vec2f = shelfUV+shear+vec2f(0.23*streak,0.0);
                var lidHeight: f32 = strata(point);
                var lit: f32 = strata(point+vec2f(0.09,-0.14));
                if (layer == 0) {
                    cloud = low;
                    veil = hazeLayer;
                    cirrus = streak;
                    filaments = fibers;
                    high = lidHeight;
                    facing = lit;
                } else {
                    cloud = mix(cloud,low,overhead);
                    veil = mix(veil,hazeLayer,overhead);
                    cirrus = mix(cirrus,streak,overhead);
                    filaments = mix(filaments,fibers,overhead);
                    high = mix(high,lidHeight,overhead);
                    facing = mix(facing,lit,overhead);
                }
            }
            col = mix(haze,vec3f(0.29,0.035,0.016),smoothstep(0.02,0.65,view.y+0.32*(cloud-0.5)));
            col *= exp((veil-0.5)*1.65+(cloud-0.5)*1.1);
            col += vec3f(2.4,1.06,0.25)*glow*glow;
            var disc: f32 = 1.0-smoothstep(0.074,0.076+footprint,radius);
            disc *= 0.29+0.71*smoothstep(0.23,0.65,cirrus);
            col *= 0.72+0.47*cirrus;
            // Turbulent extinction across the sun and silver lining at the
            // edges of high cloud. Both move on the same orbit as the dust.
            var obscurity: f32 = veil+0.39*(cirrus-0.5)+0.12*(filaments-0.5);
            var silver: f32 = exp(-8.0*abs(obscurity-0.48))*exp(-6.3*radius);
            col += vec3f(1.32,0.652,0.19)*silver;
            var limb: f32 = sqrt(max(0.0,1.0-177.78*radius*radius));
            var transmit: f32 = 0.34+0.66*smoothstep(0.23,0.67,obscurity+view.y*0.27);
            col += vec3f(11.7,8.6,4.65)*disc*transmit*(0.41+0.73*limb);
            col *= 0.87+0.22*filaments+0.062*silver;
            var thickness: f32 = smoothstep(0.37,0.73,high+0.18*veil+0.12*filaments);
            var edgeLit: f32 = smoothstep(0.018,0.207,high-facing+0.082*(cirrus-0.5));
            var lid: f32 = smoothstep(0.071,0.48,view.y)*(1.0-smoothstep(0.83,1.65,view.y));
            lid = mix(lid,0.93*smoothstep(0.071,0.48,ray.y),overhead);
            col *= 1.0-0.74*thickness*lid;
            col += vec3f(3.02,0.978,0.211)*edgeLit*lid*exp(-3.06*radius)*(0.41+0.69*filaments);
            col += vec3f(0.58,0.193,0.027)*lid*pow(smoothstep(0.26,0.66,cirrus),3.0)*exp(-2.8*radius);
        }
        // Receding escarpments and the fine, irregular line of the buried city.
        for (var i: i32 = 0; i < 3; i++) {
            var k: f32 = f32(i);
            if (view.y > 0.27) { break; }
            var rangeInfo: vec4f = textureLoad(rangeTex,vec2i(i32(pixel.x*uniforms.resolution.x),i),0);
            if (rigChanged()) {
                var azimuth: f32 = atan2(ray.x,ray.z)/6.28318530718+0.5;
                let rowWidth = i32(textureDimensions(rangeTex).x);
                let count = 4*rowWidth;
                let column = azimuth*f32(count)-0.5;
                let left = (i32(floor(column))+count)%count;
                rangeInfo = mix(textureLoad(rangeTex,vec2i(left%rowWidth,i+3+3*(left/rowWidth)),0),textureLoad(rangeTex,vec2i((left+1)%rowWidth,i+3+3*(((left+1)%count)/rowWidth)),0),fract(column));
                // Invert the authored projection. Keep every ridge attached
                // to its world bearing through the first degree of a turn.
                if (ray.z > 0.1) {
                    var railX: f32 = (uniforms.travel-0.5)*72.0;
                    var shiftX: f32 = (eye.x-railX)/(165.0-32.0*k);
                    var filmX: f32 = 1.13*(ray.x/ray.z+shiftX)+0.002*railX-0.09*orbit.y;
                    var u: f32 = (filmX/max(aspect,1.37)+0.5)*uniforms.resolution.x;
                    var margin: f32 = min(u,uniforms.resolution.x-u);
                    if (margin > -0.5) {
                        var slotX: f32 = clamp(u-0.5,0.0,uniforms.resolution.x-1.0);
                        let a = i32(slotX);
                        let b = min(a+1,rowWidth-1);
                        let ridge = mix(textureLoad(rangeTex,vec2i(a,i),0),textureLoad(rangeTex,vec2i(b,i),0),fract(slotX));
                        rangeInfo = mix(rangeInfo,ridge,smoothstep(-0.5,0.5,margin));
                    }
                }
            }
            var x: f32 = rangeInfo.x;
            var edge: f32 = rangeInfo.y;
            var tower: f32 = rangeInfo.z;
            var shelf: f32 = rangeInfo.w;
            var h: f32 = edge-view.y;
            if (rigChanged()) { h -= (eye.y-1.9-3.9*uniforms.altitude)/(165.0-32.0*k); }
            if (h < -0.006) { continue; }
            var ledge: f32 = noise2(vec2f(x*163.0+k,view.y*45.0));
            var furrow: f32 = noise2(vec2f(89.0*x+11.0*h,17.0*h+k));
            var tilt: f32 = view.y+0.074*x+0.037*shelf;
            var gullies: f32 = noise2(vec2f(x*12.0,tilt*94.0+0.38*ledge));
            var bed: f32 = noise2(vec2f(16.1*x,185.0*tilt+0.21*furrow+1.3*gullies));
            var pylon: f32 = exp(-210.0*abs(h))*tower;
            var wall: f32 = (0.59-0.165*k)*(0.44+0.176*furrow+0.43*gullies+0.49*bed+0.077*ledge);
            wall *= 1.0-0.47*tower*exp(-57.0*abs(h));
            var rimRock: f32 = exp(-124.0*abs(h))*(0.24+0.68*bed);
            var face: vec3f = haze*wall+vec3f(0.46,0.131,0.042)*(rimRock+pylon);
            var mist: f32 = smoothstep(0.012,0.146,h+0.03*(ledge-0.5));
            var ridgeColor: vec3f = mix(face,haze*0.78,mist*(0.73-0.11*k));
            col = mix(col,ridgeColor,smoothstep(-0.002,0.0,h+0.005*(ledge-0.5)));
        }
    }
    var background: vec3f = col;
    var dist: f32 = min(hit.x,150.0);
    var apron: f32 = 0.0;
    if (!ground && hit.y >= 0.0) {
        var world: vec3f = eye+hit.x*ray;
        col = stone(hit,world,ray,light,visibility(world,solar,originX),hit.x*footprint);
    }
    if (ground) {
        dist = t;
        var q: vec3f = eye+t*ray;
        var p: vec2f = q.xz;
        var e: f32 = max(0.036,t*footprint);
        var dx: vec2f = vec2f(e,0.0);
        var dz: vec2f = dx.yx;
        var grit: f32 = strata(p*17.0);
        // Sample the height cache for both the shading normal and low-angle
        // horizon occlusion. Spread the taps as their projected footprint grows.
        var terrainUV: vec2f = (p-origin)/48.0+vec2f(0.5,0.0);
        var nx: f32 = cachedHeight(terrainUV-dx/48.0)-cachedHeight(terrainUV+dx/48.0);
        var nz: f32 = cachedHeight(terrainUV-dz/48.0)-cachedHeight(terrainUV+dz/48.0);
        var n: vec3f = normalize(vec3f(nx,2.0*e,nz)+e*0.83*(grit-0.5)*vec3f(1.0,0.0,-1.0));
        var shadow: f32 = visibility(q,solar,originX);
        var valley: f32 = 0.0;
        var relief: f32 = 0.0;
        var span: f32 = 0.17;
        for (var j: i32 = 0; j < 5; j++) {
            var offset: vec2f = span*light.xz/48.0;
            var rise: f32 = (cachedHeight(terrainUV+offset)-q.y)/span;
            valley = max(valley,rise-light.y);
            relief += max(0.0,rise+(cachedHeight(terrainUV-offset)-q.y)/span);
            span *= 2.15;
        }
        var inside: f32 = 1.0-smoothstep(0.38,0.49,max(abs(terrainUV.x-0.5),terrainUV.y-0.5));
        if (rigChanged()) {
            inside *= 1.0-smoothstep(0.38,0.49,0.5-terrainUV.y)*smoothstep(7.0,20.0,t);
        }
        var ao: f32 = 1.0-inside*0.58*smoothstep(0.06,1.15,relief);
        shadow *= 1.0-inside*0.87*smoothstep(0.0,0.24,valley);
        // Wind ripples run obliquely across the dune faces. Fade the
        // high frequencies by their grazing-angle footprint.
        var spanPx: f32 = t*footprint/max(0.16,abs(dot(n,ray)));
        var resolve: f32 = 1.0-smoothstep(0.032,0.137,spanPx);
        var scarp: f32 = noise2(p*vec2f(3.2,1.3));
        var ripples: f32 = dot(p,vec2f(24.0,41.0))+5.1*scarp+0.78*sin(phase*2.0+4.0*p.x);
        var flute: f32 = 0.77*cos(ripples)+0.23*sin(2.0*ripples);
        var reliefMask: f32 = resolve*(0.34+0.66*smoothstep(0.038,0.22,q.y));
        n = normalize(n+vec3f(0.101,0.0,0.178)*flute*reliefMask);
        var diffuse: f32 = max(0.0,dot(n,light))*shadow;
        var sand: f32 = strata(p*vec2f(1.8,4.2)+vec2f(grit));
        var bright: f32 = smoothstep(0.31,0.69,sand+0.53*(grit-0.5));
        col = vec3f(0.009,0.006,0.008)+vec3f(1.14,0.24,0.042)*ao*(0.065+diffuse)*(0.09+bright*1.6);
        var salt: f32 = 1.0-smoothstep(0.023,0.048,cachedHeight(terrainUV)+0.055*(grit-0.5));
        // A rough reflective film pools on the salt flats. Trace the
        // skyline only here, keeping reflected silhouettes in world space.
        var reflected: vec3f = reflect(ray,n);
        var highlight: f32 = pow(max(0.0,dot(reflected,light)),135.0);
        col += vec3f(0.61,0.23,0.065)*shadow*highlight*bright;
        if (salt > 0.01) {
            var surface: vec3f = normalize(vec3f(0.0,1.0,0.0)+n*0.17+vec3f(0.0,0.0,0.12)*(sand-0.5));
            var bounce: vec3f = reflect(ray,surface);
            var mirror: vec2f = city(q+0.05*bounce,bounce,56.0);
            var opening: f32 = 0.075+0.925*smoothstep(0.0,58.0,mirror.x);
            var glint: f32 = exp(-9.0*abs(bounce.x-solar.x));
            if (rigChanged()) { glint *= smoothstep(0.0,0.5,bounce.z); }
            var gleam: f32 = smoothstep(0.988,0.999,dot(bounce,light));
            var sheen: vec3f = vec3f(1.9,0.65,0.14)*(0.27+glint*1.68)+vec3f(5.6,2.3,0.63)*gleam;
            col += salt*opening*sheen*bright*(0.29+0.71*shadow);
        }
        // Evaporation leaves a pale crust around the low basins and
        // catches airborne sand just above the advancing lip.
        var crust: f32 = exp(-abs(q.y-0.061-0.056*scarp)*42.0);
        var driftSand: f32 = noise2(p*vec2f(0.52,3.87)+vec2f(2.61*uniforms.wind,orbit.x*0.62+0.62*grit));
        var spume: f32 = smoothstep(0.46,0.86,driftSand)*exp(-3.3*max(q.y,0.0));
        col += vec3f(0.62,0.246,0.075)*(0.45*crust*bright+0.34*spume*uniforms.dust)*(0.17+0.83*shadow);
        var joint: f32 = saltJoint(p);
        var flatSalt: f32 = smoothstep(0.61,0.879,n.y)*(1.0-smoothstep(0.119,0.47,q.y));
        var fissure: f32 = (1.0-smoothstep(0.008,0.049+0.4*spanPx,joint))*resolve;
        var lip: f32 = smoothstep(0.035,0.093,joint)*(1.0-smoothstep(0.099,0.24,joint));
        var halite: f32 = flatSalt*resolve;
        var glaze: f32 = halite*(0.58+0.42*bright)*lip;
        var crystals: vec3f = vec3f(1.75,1.19,0.718)*(0.28+1.09*diffuse+0.23*shadow);
        col = mix(col,crystals,glaze*(0.73+0.26*grit));
        var spark: f32 = pow(max(0.0,dot(reflected,light)),26.0);
        col *= 1.0-0.78*fissure*flatSalt;
        col += vec3f(2.46,0.74,0.14)*fissure*halite*(0.08+1.46*spark)*(0.24+0.76*shadow);
        var stone: f32 = smoothstep(0.04,0.59,q.y);
        var rockDust: f32 = strata(vec2f(p.x+0.61*p.y,q.y)*vec2f(7.3,26.7)+vec2f(0.32*scarp,0.17*grit));
        var band: f32 = exp(-29.0*abs(q.y-0.21-0.22*scarp+0.18*rockDust));
        var shell: f32 = smoothstep(0.43,0.79,0.71*grit+0.44*rockDust);
        var chalk: vec3f = vec3f(1.34,0.86,0.44)*(0.19+diffuse+0.15*shadow);
        col = mix(col,chalk,resolve*stone*shell*(0.26+0.68*band));
        col += vec3f(0.418,0.143,0.058)*resolve*ao*(0.52+0.68*diffuse)*rockDust;
        var sharp: f32 = noise2(p*vec2f(84.0,97.0));
        var quartz: f32 = smoothstep(0.822,0.98,sharp)*resolve*shadow;
        var facets: f32 = pow(max(0.0,dot(reflected,light)),17.0);
        col += vec3f(3.19,1.45,0.48)*quartz*(0.17+1.56*facets);
        col *= 1.0+reliefMask*(0.23*flute+0.21*(sharp-0.5));
        var fault: f32 = abs(sin(0.61*p.x+0.36*p.y-2.0*phase+1.6*sin(p.y*0.28+phase))+0.34*(sand-0.5));
        col += vec3f(2.3,0.12,0.005)*uniforms.upheaval*exp(-fault*28.0)*smoothstep(0.37,0.67,grit);
    }
    // Elevated views expose the floor beyond the relief cache. Intersect
    // the receding salt flat before the next solid and keep its depth for
    // the dust integral. Shed fine detail as the footprint grows.
    if (raised > 0.0 && ray.y < -0.001) {
        if (floorT < 150.0 && (ground || floorT < hit.x)) {
            var plain: vec2f = eye.xz+floorT*ray.xz;
            var channel: f32 = sin((plain.x-1.85*sin(plain.y*0.34)-0.055*plain.y)*0.14);
            var ridge: f32 = strata(plain*vec2f(0.34,0.56));
            var dune: f32 = noise2(plain*vec2f(1.17,2.31)+vec2f(ridge,channel));
            var height: f32 = 0.035+1.42*ridge*ridge*smoothstep(0.1,0.8,abs(channel));
            var farT: f32 = (height-eye.y)/ray.y;
            var floorP: vec3f = eye+farT*ray;
            var sun: f32 = visibility(floorP,solar,originX);
            var grain: f32 = noise2(floorP.xz*vec2f(3.1,5.4));
            var toe: f32 = smoothstep(0.0,2.4,hit.x-farT);
            var salt: vec3f = vec3f(0.009,0.006,0.008)+vec3f(1.14,0.24,0.042)
                *(0.054+0.30*sun)*(0.19+0.88*dune*dune+0.34*grain+0.56*ridge)*mix(0.28,1.0,toe);
            var overlap: f32 = 1.0-smoothstep(120.0,150.0,floorT);
            var weight: f32 = smoothstep(18.0,47.0,t);
            if (ground) {
                var tile: vec2f = (eye.xz+t*ray.xz-origin)/48.0+vec2f(0.5,0.0);
                weight = max(weight,smoothstep(0.28,0.49,max(abs(tile.x-0.5),abs(tile.y-0.5))));
            } else { weight = 1.0; }
            apron = raised*weight*overlap;
            col = mix(col,salt,apron);
            dist = mix(dist,min(hit.x,farT),apron);
        }
    }
    // Integrate windblown sheets only up to the first visible surface.
    var optical: f32 = 0.0;
    var sunlit: f32 = 0.0;
    var mass: f32 = 0.0;
    // Limit integration to the dust volume covered by the cache.
    var path: f32 = min(dist,59.0);
    if (ray.y > 0.0) { path = min(path,max(12.0-eye.y,2.0)/ray.y); }
    if (ray.y < 0.0) { path = min(path,(-0.2-eye.y)/ray.y); }
    path = max(0.0,path);
    for (var i: i32 = 0; i < 16; i++) {
        var f: f32 = (f32(i)+0.5)/16.0;
        var q: vec3f = eye+ray*path*f*f;
        var layer: f32 = exp(-max(q.y,0.0)*0.73);
        var p: vec2f = vec2f(q.x*0.084+q.z*0.033,q.y*0.69+q.z*0.047)-drift*1.7;
        var atlas: vec2f = (p+vec2f(10.0,3.0))/vec2f(24.0,16.0);
        var weather: vec3f = fields(atlas);
        var billow: f32 = weather.g;
        var gale: f32 = smoothstep(0.53,1.23,weather.b);
        var density: f32 = smoothstep(0.32,0.78,billow+0.24*(gale-0.29));
        layer *= 0.67+1.33*gale;
        var thickness: f32 = path*2.0*f/16.0;
        optical += thickness*layer*density;
        var scattering: f32 = thickness*(0.142+0.76*density)*exp(-max(0.0,q.y)*0.22);
        mass += scattering;
        if (raised>0.0) {
            // Four midpoints in physical distance along this segment.
            // Collapse to the authored sample as the camera descends.
            let center = f*f+raised/1024.0;
            let stepT = f*raised/64.0;
            let base = eye+ray*path*center;
            let delta = ray*path*stepT;
            let inner = visibility(base-delta,solar,originX)+visibility(base+delta,solar,originX);
            let outer = visibility(base-3.0*delta,solar,originX)+visibility(base+3.0*delta,solar,originX);
            sunlit += scattering*(0.25*(inner+outer));
        } else {
            sunlit += scattering*visibility(q,solar,originX);
        }
    }
    var fog: f32 = dist*(0.0001+0.0006*uniforms.dust+0.009*smoothstep(23.0,85.0,dist))+optical*(0.021+0.115*uniforms.dust);
    if (ground) {
        col *= 0.77+0.23*smoothstep(3.0,17.0,dist);
        var farFade: f32 = smoothstep(21.0,49.0,dist);
        if (hit.x < 100.0) { farFade *= smoothstep(28.0,70.0,hit.x); }
        farFade *= 1.0-raised;
        col = mix(col,background,farFade);
        fog = mix(fog,optical*0.13,farFade);
    }
    if (!ground && hit.y < 0.0) { fog = mix(optical*0.13,fog,apron); }
    // A shallow bank of suspended sand obscures the far edge of the plain.
    var bank: f32 = exp(-abs(view.y+0.027)*27.0)*smoothstep(12.0,45.0,dist);
    var exposure: f32 = sunlit/max(0.001,mass);
    var extinction: f32 = fog+bank*(0.58+1.41*uniforms.dust);
    var suspended: vec3f = haze*(0.33+0.74*exposure);
    col = mix(col,suspended,1.0-exp(-extinction));
    // Dust is strongly forward scattering near the disc. Integrate only
    // illuminated segments, fading the beams into the far extinction.
    var forward: f32 = 1.0/(1.0+22.0*radius*radius);
    var shaft: f32 = (sunlit-0.38*mass)*exp(-0.49*extinction);
    col += vec3f(0.233,0.119,0.038)*max(0.0,shaft)*uniforms.dust*forward*forward;
    var source: f32 = uniforms.dust*forward*exp(-0.79*extinction);
    col += vec3f(1.34,0.55,0.14)*source*sunlit*0.129;
    col *= exp(-0.13*source*(mass-sunlit));
    col *= max(0.0,1.0-0.29*dot(uv,uv)/(scale*scale));
    return vec4f(col,dist);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return scene(vec2f(uv.x,1.0-uv.y));
}
