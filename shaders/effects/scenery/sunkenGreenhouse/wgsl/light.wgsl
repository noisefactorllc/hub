// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn bell(a: f32) -> f32 { return exp(-a*a); }

fn sunDir() -> vec3f { return normalize(vec3f(-0.047+0.143*(uniforms.daylight-0.5),0.547,1.0)); }
fn bark(q: vec2f) -> vec4f {
    var pos: vec2f = fract(q/3.0)*512.0-vec2f(0.5);
    var i: vec2i = (vec2i(floor(pos))+vec2i(512))%vec2i(512);
    var j: vec2i = (i+vec2i(1))%vec2i(512);
    var a: vec4f = mix(textureLoad(gardenTex,i,0),textureLoad(gardenTex,vec2i(j.x,i.y),0),fract(pos.x));
    var b: vec4f = mix(textureLoad(gardenTex,vec2i(i.x,j.y),0),textureLoad(gardenTex,j,0),fract(pos.x));
    return mix(a,b,fract(pos.y));
}
fn grid(x: f32, w: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(max(0.0,w-aa),w+aa,abs(fract(x+0.5)-0.5));
}
fn smoothBand(d: f32, w: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(w-aa,w+aa,abs(d));
}
fn exitRoof(eye: vec3f, ray: vec3f) -> f32 {
    var o: vec2f = eye.xy-vec2f(0.0,3.551);
    var a: f32 = max(0.000001,dot(ray.xy,ray.xy));
    var b: f32 = dot(ray.xy,o);
    var disc: f32 = b*b-a*(dot(o,o)-3.281*3.281);
    if (disc<0.0) { return 10000.0; }
    var t: f32 = (sqrt(disc)-b)/a;
    if (t<=0.0 || eye.y+t*ray.y<3.551) { return 10000.0; }
    return t;
}
// Each iron hoop spans a bay. Copper purlins separate the panes.
// Direct and reflected views and the sun projection use the same cells.
// Integrate a narrow line across a pixel with a smooth filter.
// Subpixel strands lose opacity in proportion to their projected area.
fn filament(x: f32, radius: f32, width: f32) -> f32 {
    var d: f32 = abs(fract(x+0.5)-0.5);
    var halfSpan: f32 = clamp(width,0.0001,0.49);
    var front: f32 = smoothstep(-halfSpan,halfSpan,d+radius);
    var back: f32 = smoothstep(-halfSpan,halfSpan,d-radius);
    return front-back;
}

fn panes(p: vec3f, extent: vec2f) -> vec4f {
    var a: f32 = atan2(p.x,max(0.0001,p.y-3.551));
    var cell: vec2f = vec2f((p.z-1.611)*(7.0/3.71),a*5.729578+9.0);
    var aa: f32 = max(extent.x,extent.y);
    var major: f32 = filament(cell.x/7.0,0.025,extent.x/3.71);
    var rim: f32 = max(major,filament(cell.y/3.0,0.023,extent.y*0.5821));
    var rail: f32 = filament(cell.x,0.023,extent.x*1.887);
    var hoop: f32 = filament(cell.y,0.023,extent.y*1.7463);
    var sash: f32 = max(rim,max(rail,hoop));
    var key: f32 = hashCell(vec2i(floor(cell)));
    var keep: f32 = smoothstep(0.401,0.412,key);
    var chip: f32 = fract(cell.x)+fract(cell.y)*0.71;
    if (key>0.17 && key<0.34) { keep = smoothstep(1.09-aa,1.09+aa,chip); }
    var bead: f32 = filament(abs(fract(cell.x/7.0+0.5)-0.5)*2.0-0.037,0.004,0.5391*extent.x)*major;
    return vec4f(sash,rim,keep,bead);
}
// Rounded end of the nave. The wall and dome meet with a common
// tangent at the spring line and a continuous meridian at each mullion.
fn exitApse(eye: vec3f, ray: vec3f) -> f32 {
    var o: vec3f = eye-vec3f(0.0,3.551,16.451);
    var b: f32 = dot(o,ray);
    var h: f32 = b*b+sq(3.281)-dot(o,o);
    var t: f32 = -b+sqrt(max(0.0,h));
    if (h>0.0 && o.y+t*ray.y>=0.0 && o.z+t*ray.z>=0.0) { return t; }
    var a: f32 = max(0.000001,dot(ray.xz,ray.xz));
    b = dot(o.xz,ray.xz);
    h = b*b+a*(sq(3.281)-dot(o.xz,o.xz));
    return (sqrt(max(0.0,h))-b)/a;
}
fn lantern(p: vec3f, aa: f32) -> vec4f {
    var dp: vec3f = p-vec3f(0.0,3.551,16.451);
    var az: f32 = atan2(dp.x,max(0.0001,dp.z));
    var r: f32 = length(dp.xz);
    var bay: f32 = az*2.228169;
    var rib: f32 = grid(bay+0.5,0.059,aa);
    var web: f32 = grid((bay+0.5)*5.0,0.053,aa*3.397);
    var sill: f32 = smoothBand(dp.y,0.123,aa);
    if (dp.y>0.0) {
        var theta: f32 = atan2(dp.y,r);
        var hoop: f32 = max(grid(theta*5.72958,0.069,1.7*aa),smoothBand(r-0.617,0.117,aa));
        var crown: f32 = 1.0-smoothstep(0.491,0.531,r);
        var heavy: f32 = max(max(crown,rib),sill);
        var frame: f32 = max(heavy,max(hoop,web*0.81));
        return vec4f(frame,heavy,0.071,hoop*0.611);
    }
    var x: f32 = 1.471*(fract(bay+0.5)-0.5);
    var arc: f32 = length(vec2f(x,max(0.0,dp.y+0.947)))-0.597;
    var ring: f32 = 1.0-smoothstep(-0.031,0.043,-arc);
    var edge: f32 = max(sill,max(ring,1.0-smoothstep(0.43,0.53,p.y)));
    var thin: f32 = max(web,grid(p.y*2.239,0.039,aa*1.79));
    var gild: f32 = max(smoothBand(arc-0.039,0.017,aa),sill);
    return vec4f(max(edge,thin),edge,0.37,gild);
}
// Project the ironwork and broken panes onto the water plane.
// A shaft anywhere above it is addressed by following the sun ray back down.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = (pixel-vec2f(0.0,308.0))/vec2f(32.0,22.0)-vec2f(6.0,14.0);
    var start: vec3f = vec3f(q.x,0.0,q.y);
    var dir: vec3f = sunDir();
    var t: f32 = exitRoof(start,dir);
    var dome: bool = q.y+t*dir.z>=16.451;
    if (dome) { t = max(0.0,exitApse(start,dir)); }
    var p: vec3f = start+t*dir;
    var info: vec4f = panes(p,vec2f(0.027));
    if (dome) { info = lantern(p,0.027); }
    var aperture: f32 = (1.0-0.987*info.x)*(1.0-0.647*info.z);
    if (abs(p.x)>3.281 || p.y<3.551) { aperture = 0.617; }
    var u: vec2f = vec2f(q.x*0.263,q.y*0.169)+vec2f(0.071,0.63);
    var leaves: vec4f = bark(u+0.071*bark(u*0.517).xy);
    var clear: f32 = smoothstep(-0.133,0.091,leaves.z);
    var curtain: f32 = bell(1.53*(q.x-2.179))*bell(0.477*(q.y-8.17));
    var lateral: f32 = bell(1.27*(q.x+2.77))*bell(0.413*(q.y-1.53));
    var beam: f32 = max(lateral,curtain);
    var key: f32 = aperture*mix(0.091,1.0,max(clear,beam));
    return vec4f(0.047+key,key*(0.671+beam*5.73),leaves.x,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
