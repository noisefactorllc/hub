// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    draft: f32,
    flame: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var riceTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 6; i++) {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f(0.774*(uniforms.travel-0.5),1.282+0.321*(uniforms.altitude-0.5)+0.066*sin(t),0.882*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    if (eye.y<0.99) { eye.y = 0.55+0.1936/(1.43-eye.y); }
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var portrait: f32 = 1.0-smoothstep(0.631,1.466,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.131),0.013*sin(t*2.0));
    var yz: vec2f = turn(vec2f(p.y,0.961+0.04*portrait),-0.009+0.018*cos(t+0.1)+0.051*portrait);
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.082*(uniforms.travel-0.5)+0.119*portrait);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
// Project a tight span of each parabolic leaf into a slope tile.
// The eye and its mirror each get exact 20-bit words per tile.
fn draw(pixel: vec2f) -> vec4f {
    var panel: i32 = i32(pixel.y)/96;
    var layer: i32 = panel%2;
    var eye: vec3f = camera();
    if (panel>=2) { eye.y = -eye.y; }
    var lo: vec2f = (floor(pixel)-vec2f(64.0,48.0+96.0*f32(panel)))/vec2f(32.0,48.0);
    var hi: vec2f = lo+vec2f(0.03125,0.020833334);
    var face: i32 = 0;
    if (rigChanged()) {
        var size: vec2f = vec2f(32.0,48.0);
        var tile: vec2f = floor(pixel-vec2f(0.0,96.0*f32(panel)));
        var block: vec2f = floor(tile/size);
        face = i32(block.x)+4*i32(block.y);
        if (face>=6) { return vec4f(0.0); }
        lo = 2.0*(tile-block*size)/size-vec2f(1.0);
        hi = lo+vec2f(2.0)/size;
    }
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var i: i32 = layer*80+lane*20+j;
            var a: vec4f = textureLoad(riceTex,vec2i(0,i),0);
            var b: vec4f = textureLoad(riceTex,vec2i(1,i),0);
            var p: vec3f = a.xyz-eye;
            if (rigChanged()) {
                // Include both ends and the apex of the world-space arc.
                var tip: vec3f = p+b.xyz-vec3f(0.0,b.w,0.0);
                var lowP: vec3f = min(p,tip);
                var highP: vec3f = max(p,tip);
                var apex: f32 = sat(0.5*b.y/b.w);
                highP.y = p.y+apex*(b.y-apex*b.w);
                var center: vec3f = 0.5*(lowP+highP);
                var halfSize: vec3f = 0.5*(highP-lowP);
                var guard: f32 = 1.39*(a.w+0.0039)+0.0001;
                // Reflected rays bend at the water. Bound that angular
                // spread relative to the virtual eye used for binning.
                if (panel>=2) { guard += 0.012*(length(abs(center)+halfSize)+guard); }
                halfSize += vec3f(guard);
                if (face>=4) { center = center.xzy; halfSize = halfSize.xzy; }
                else if (face>=2) { center = center.zyx; halfSize = halfSize.zyx; }
                if (face%2==1) { center.z = -center.z; }
                if (center.z< -halfSize.z) { continue; }
                var gap: vec2f = max(lo*center.z-center.xy,center.xy-hi*center.z);
                var pad: vec2f = halfSize.xy+max(abs(lo),abs(hi))*halfSize.z;
                if (gap.x<=pad.x && gap.y<=pad.y) { bits = bits | (1u<<u32(j)); }
                continue;
            }
            var r: f32 = a.w*1.29+0.004;
            var low: f32 = min(p.x-lo.x*p.z,p.x+b.x-lo.x*(p.z+b.z));
            var high: f32 = max(p.x-hi.x*p.z,p.x+b.x-hi.x*(p.z+b.z));
            if (low>r+0.03125*max(p.z,p.z+b.z) || high< -r-0.03125*max(p.z,p.z+b.z)) { continue; }
            var v: f32 = b.y-lo.y*b.z;
            var u: f32 = sat(0.5*v/b.w);
            var peak: f32 = p.y-lo.y*p.z+u*(v-u*b.w);
            var foot: f32 = p.y-hi.y*p.z+min(0.0,b.y-b.w-hi.y*b.z);
            if (peak>=-r && foot<=r) { bits = bits | (1u<<u32(j)); }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
