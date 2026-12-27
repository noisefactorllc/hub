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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var grassTex: texture_2d<f32>;
@group(0) @binding(2) var poseTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }


@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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
    var t: f32 = loopTime();
    return vec3f(-0.27+1.713*(uniforms.travel-0.5),1.113+0.484*(uniforms.altitude-0.5)+0.051*sin(t),-2.01+1.71*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    var front: f32 = max(0.0,eye.z);
    var side: f32 = max(0.0,abs(eye.x)-4.77-1.13*front);
    var reach: f32 = front+length(vec2f(max(0.0,-eye.z-2.9),0.88*side));
    var clearance: f32 = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.711,1.493,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    var yz: vec2f = turn(vec2f(film.y,1.011-0.061*portrait),-0.191+0.027*(uniforms.altitude-0.5)-0.039*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.072*(uniforms.travel-0.5)+0.317*portrait);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// Conservative angular bounds for both eyes. A tile contains all
// station and marsh rows visible anywhere inside its footprint.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var local: vec2f = floor(pixel);
    if (pixel.y>=96.0) {
        eye.y = -eye.y;
        local.y -= 96.0;
    }
    var lo: vec2f = local/80.0-vec2f(1.2,0.4);
    var hi: vec2f = lo+vec2f(0.012503);
    var fac: vec2f = max(abs(lo),abs(hi));
    var expand: vec2f = sqrt(vec2f(1.0)+fac*fac);
    var antennas: u32 = 0u;
    for (var d: i32 = 0; d<6; d++) {
        var base: vec4f = textureLoad(poseTex,vec2i(3,d),0);
        var size: f32 = base.w/0.316;
        var center: vec3f = base.xyz+vec3f(0.0,size,0.0)-eye;
        var gap: vec2f = max(lo*center.z-center.xy,center.xy-hi*center.z);
        var e: vec2f = expand*(1.472*size);
        if (gap.x<e.x && gap.y<e.y) { antennas = antennas | (1u<<u32(d)); }
    }
    var rows: u32 = 0u;
    for (var j: i32 = 0; j<32; j++) {
        var z: f32 = 0.577+0.439*f32(j);
        var mid: f32 = (eye.x+(z+0.171-eye.z)*(lo.x+0.00625))/0.719+24.0;
        var ix: i32 = i32(floor(mid));
        for (var s: i32 = -2; s<=2; s++) {
            var i: i32 = ix+s;
            if (i<0 || i>=48) { continue; }
            var root: vec4f = textureLoad(grassTex,vec2i(i,j),0);
            if (root.w<0.077) { continue; }
            var q: vec3f = root.xyz-eye;
            var gap: vec2f = max(lo*q.z-q.xy-vec2f(0.0,root.w),q.xy-hi*q.z);
            if (gap.x<root.w*1.531+0.0001 && gap.y<root.w*1.442*fac.y+0.0001) {
                rows = rows | (1u<<u32(j));
                break;
            }
        }
    }
    return vec4f(f32(rows & 65535u),f32(rows>>16u),f32(antennas),0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
