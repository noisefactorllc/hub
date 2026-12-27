// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var mistTex: texture_2d<f32>;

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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn magView() -> f32 {
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.45,max(0.13*displacement,max(direction,0.66*roll)+lens));
}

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

fn atlasAngle() -> f32 {
    // Once a ray can cross a pole, sample the entire circumference.
    return mix(2.431,6.28318530718,magView());
}

fn shotEye() -> vec3f {
    var t: f32 = clockPhase();
    var x: f32 = 2.18*(uniforms.travel-0.5)+0.366*sin(2.0*t);
    var y: f32 = 1.614+0.761*(uniforms.altitude-0.5)+0.053*sin(t*3.0);
    var z: f32 = 2.99*(uniforms.approach-0.5);
    return vec3f(x,y,z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the rising basalt beyond the river with a smooth lower bound.
    var radius: f32 = length(eye.xz);
    if (radius>20.0) {
        var scale: f32 = (20.0+10.0*(radius-20.0)/(radius-10.0))/radius;
        eye.x *= scale;
        eye.z *= scale;
    }
    var bank: f32 = abs(eye.x)+2.1;
    var clearance: f32 = 1.15+0.93*smoothstep(2.1,14.0,length(eye.xz))*smoothstep(2.21,11.71,bank)
        +2.78*smoothstep(3.1,19.0,bank)*smoothstep(7.71,27.17,abs(eye.z));
    if (eye.y<clearance+0.16) {
        var floorY: f32 = clearance+0.0256/(clearance+0.32-eye.y);
        eye.y = mix(eye.y,floorY,smoothstep(0.0,0.11,length(eye-shotEye())));
    }
    if (eye.y>7.0) { eye.y = 7.0+5.0*(eye.y-7.0)/(eye.y-2.0); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var up: f32 = 1.0-smoothstep(0.62,1.55,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.188);
    p = turn(p,0.032*sin(2.0*t+0.451));
    var yz: vec2f = turn(vec2f(p.y,0.967-0.437*up-0.061*(uniforms.approach-0.5)),-0.003+0.064*(uniforms.altitude-0.5)+0.024*cos(t+0.17));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.127*(uniforms.travel-0.5)+0.079*up+0.056*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }

fn eclipseAxis(t: f32) -> vec3f {
    return normalize(vec3f(0.342+0.026*cos(t),0.332+0.019*sin(t),1.0));
}

fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*512.0-vec2f(0.5);
    var a: vec2i = (vec2i(floor(uv))+vec2i(512))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

fn arete(p: vec2f, summit: vec2f, span: vec2f, height: f32) -> f32 {
    var q: vec2f = (p-summit)/span;
    q.x += 0.113*q.y+0.071*sin(q.y*6.21);
    q.y += 0.089*sin(2.91*q.x);
    var cone: f32 = length(q)*0.47+(abs(q.x)+abs(q.y))*0.439+0.137*q.x+0.059*sin(q.x*7.41)*cos(q.y*8.31);
    return height*max(0.0,1.0-cone);
}
// Radial sections through the mountains in world metres. Store
// angular elevation along the ray, keeping occlusion in depth order.
fn rangeAuthored(pixel: vec2f) -> vec4f {
    var theta: f32 = (pixel.x/1536.0-0.5)*atlasAngle();
    var r: f32 = 22.0+pixel.y*0.57;
    var eye: vec3f = camera();
    var p: vec2f = eye.xz+r*vec2f(sin(theta),cos(theta));
    var warp: vec4f = clouds(p*0.0113);
    var q: vec2f = p+2.891*(warp.xy-vec2f(0.5));
    var summit: f32 = arete(q,vec2f(-55.1,71.0),vec2f(31.1,23.1),10.93);
    summit = max(summit,arete(q,vec2f(-34.1,76.7),vec2f(21.67,19.1),10.18));
    summit = max(summit,arete(q,vec2f(-21.911,113.3),vec2f(16.73,21.0),8.281));
    summit = max(summit,arete(q,vec2f(-2.019,71.3),vec2f(16.71,17.91),6.33));
    summit = max(summit,arete(q,vec2f(2.4,77.07),vec2f(16.11,13.97),12.91));
    summit = max(summit,arete(q,vec2f(32.77,81.7),vec2f(16.57,19.93),16.71));
    summit = max(summit,arete(q,vec2f(60.73,82.1),vec2f(30.11,24.3),23.317));
    summit = max(summit,arete(q,vec2f(-29.1,111.3),vec2f(11.113,17.0),6.833));
    summit = max(summit,arete(q,vec2f(-11.03,103.3),vec2f(11.11,15.0),7.783));
    var valley: f32 = 0.047*abs(p.x+0.213*p.y)+0.011*p.y;
    var ridge: f32 = 0.067*abs(q.x+0.173*q.y)+1.137*abs(sin(q.x*0.291));
    summit = max(summit,arete(q,vec2f(-45.1,69.3),vec2f(16.31,23.17),11.717));
    summit = max(summit,arete(q,vec2f(15.7,71.7),vec2f(13.71,17.1),11.21));
    summit = max(summit,arete(q,vec2f(38.1,72.1),vec2f(13.1,16.4),15.0));
    var slope: f32 = max(valley,0.297*abs(p.x+0.112*p.y)-0.137*p.y);
    slope += 0.387*ridge*smoothstep(19.0,36.0,r);
    var flanks: f32 = abs(p.x+0.153*p.y);
    var bank: f32 = max(0.0,flanks-5.17)*(0.111+0.031*cos(p.y*0.571)+0.069*(warp.x-0.5));
    var lip: f32 = smoothstep(22.0,33.71,r)*(1.0-smoothstep(41.717,53.177,r));
    var hill: f32 = bank*lip + smoothstep(22.0,38.0,r)*(0.377+0.371*ridge+0.327*sin(q.x*0.37));
    summit = max(summit,arete(q,vec2f(45.1,68.0),vec2f(19.3,15.4),13.717));
    summit = max(summit,arete(q,vec2f(11.3,52.77),vec2f(17.1,11.39),7.117));
    summit = max(summit,arete(q,vec2f(28.3,43.71),vec2f(16.91,13.91),8.73));
    var terrain: f32 = max(summit,max(hill,0.431*slope*smoothstep(21.0,41.0,r)));
    var rock: vec4f = clouds(q*0.0531+0.021*warp.xy);
    var crest: f32 = 1.0-abs(rock.x*2.0-1.0);
    var detail: f32 = 0.869*(warp.z-0.5)+0.53*(warp.w-0.5)+0.61*(crest-0.69)+0.373*(rock.z-0.5)+0.291*(rock.w-0.5);
    var snow: f32 = smoothstep(0.173,0.519,r/113.0)*smoothstep(0.0,0.217,summit/21.0);
    terrain += (0.371+sqrt(max(0.0,terrain))*0.471)*detail*(0.533+0.73*snow);
    return vec4f((terrain-eye.y)/r,terrain,snow,crest);
}

fn rangeRing(pixel: vec2f) -> vec4f {
    let theta = (pixel.x / 1536.0 - 0.5) * atlasAngle();
    let r = 22.0 + pixel.y * 0.57;
    let eye = camera();
    let p = eye.xz + r * vec2f(sin(theta), cos(theta));
    let warp = clouds(p * 0.0113);
    let q = p + 2.891 * (warp.xy - vec2f(0.5));
    var summit: f32 = arete(q, vec2f(-55.1, 71.0), vec2f(31.1, 23.1), 10.93);
    summit = max(summit, arete(q, vec2f(-34.1, 76.7), vec2f(21.67, 19.1), 10.18));
    summit = max(summit, arete(q, vec2f(-21.911, 113.3), vec2f(16.73, 21.0), 8.281));
    summit = max(summit, arete(q, vec2f(-2.019, 71.3), vec2f(16.71, 17.91), 6.33));
    summit = max(summit, arete(q, vec2f(2.4, 77.07), vec2f(16.11, 13.97), 12.91));
    summit = max(summit, arete(q, vec2f(32.77, 81.7), vec2f(16.57, 19.93), 16.71));
    summit = max(summit, arete(q, vec2f(60.73, 82.1), vec2f(30.11, 24.3), 23.317));
    summit = max(summit, arete(q, vec2f(-29.1, 111.3), vec2f(11.113, 17.0), 6.833));
    summit = max(summit, arete(q, vec2f(-11.03, 103.3), vec2f(11.11, 15.0), 7.783));
    summit = max(summit, arete(q, vec2f(-45.1, 69.3), vec2f(16.31, 23.17), 11.717));
    summit = max(summit, arete(q, vec2f(15.7, 71.7), vec2f(13.71, 17.1), 11.21));
    summit = max(summit, arete(q, vec2f(38.1, 72.1), vec2f(13.1, 16.4), 15.0));
    summit = max(summit, arete(q, vec2f(45.1, 68.0), vec2f(19.3, 15.4), 13.717));
    summit = max(summit, arete(q, vec2f(11.3, 52.77), vec2f(17.1, 11.39), 7.117));
    summit = max(summit, arete(q, vec2f(28.3, 43.71), vec2f(16.91, 13.91), 8.73));
    summit = max(summit, arete(q, vec2f(74.0, 34.0), vec2f(26.0, 22.0), 18.4));
    summit = max(summit, arete(q, vec2f(68.0, 4.0), vec2f(22.0, 24.0), 15.6));
    summit = max(summit, arete(q, vec2f(96.0, 12.0), vec2f(28.0, 25.0), 21.8));
    summit = max(summit, arete(q, vec2f(78.0, -24.0), vec2f(24.0, 21.0), 16.9));
    summit = max(summit, arete(q, vec2f(52.0, -14.0), vec2f(18.0, 16.0), 9.8));
    summit = max(summit, arete(q, vec2f(58.0, -64.0), vec2f(25.0, 23.0), 18.2));
    summit = max(summit, arete(q, vec2f(28.0, -82.0), vec2f(23.0, 21.0), 16.4));
    summit = max(summit, arete(q, vec2f(12.0, -56.0), vec2f(17.0, 16.0), 9.4));
    summit = max(summit, arete(q, vec2f(2.0, -96.0), vec2f(24.0, 22.0), 15.2));
    summit = max(summit, arete(q, vec2f(-26.0, -92.0), vec2f(22.0, 20.0), 13.8));
    summit = max(summit, arete(q, vec2f(-54.0, -76.0), vec2f(26.0, 23.0), 19.6));
    summit = max(summit, arete(q, vec2f(-38.0, -52.0), vec2f(18.0, 17.0), 10.6));
    summit = max(summit, arete(q, vec2f(-82.0, -34.0), vec2f(26.0, 24.0), 20.4));
    summit = max(summit, arete(q, vec2f(-64.0, -6.0), vec2f(21.0, 19.0), 13.7));
    summit = max(summit, arete(q, vec2f(-94.0, 6.0), vec2f(29.0, 25.0), 22.6));
    summit = max(summit, arete(q, vec2f(-72.0, 28.0), vec2f(24.0, 22.0), 16.8));
    summit = max(summit, arete(q, vec2f(-48.0, 16.0), vec2f(18.0, 16.0), 9.2));
    summit = max(summit, arete(q, vec2f(-86.0, 52.0), vec2f(27.0, 23.0), 18.9));
    let rock = clouds(q * 0.0531 + 0.021 * warp.xy);
    let crest = 1.0 - abs(rock.x * 2.0 - 1.0);
    // Bounded volcanic caldera foothills (eliminating the linear -p.y/|p.x| side/rear wall).
    let passMask = 1.0 - 0.58 * exp(-sq((p.x + 0.24 * p.y) * 0.045));
    let basinRise = smoothstep(24.0, 74.0, r) * (2.6 + 3.4 * warp.x + 1.85 * abs(sin(q.x * 0.11 + q.y * 0.085))) * passMask;
    let nearSwell = smoothstep(22.0, 44.0, r) * (0.95 + 1.15 * warp.y + 0.65 * crest);
    var terrain: f32 = max(summit, max(basinRise, nearSwell));
    let detail = 0.869 * (warp.z - 0.5) + 0.53 * (warp.w - 0.5) + 0.61 * (crest - 0.69) + 0.373 * (rock.z - 0.5) + 0.291 * (rock.w - 0.5);
    let snow = smoothstep(0.173, 0.519, r / 113.0) * smoothstep(0.0, 0.217, summit / 21.0);
    terrain += (0.371 + sqrt(max(0.0, terrain)) * 0.471) * detail * (0.533 + 0.73 * snow);
    return vec4f((terrain - eye.y) / r, terrain, snow, crest);
}

fn draw(pixel: vec2f) -> vec4f {
    if (!rigChanged()) {
        return rangeAuthored(pixel);
    }
    let spread = smoothstep(0.0, 0.45, length(viewMatrix[2].xyz - vec3f(0.0, 0.0, 1.0)) + max(0.0, viewTanHalfFov / 0.5773502691896258 - 1.0) + 0.08 * length(viewMatrix[3].xyz - vec3f(0.0, 0.0, -5.0)));
    let theta = (pixel.x / 1536.0 - 0.5) * atlasAngle();
    let r = 22.0 + pixel.y * 0.57;
    let eye = camera();
    let p = eye.xz + r * vec2f(sin(theta), cos(theta));
    let pDir = p / sqrt(max(1.0, dot(p, p)));
    let fwdCone = smoothstep(0.24, 0.62, pDir.y) * (1.0 - smoothstep(0.84, 1.32, abs(p.x) / max(1.0, p.y)));
    let w = mix(1.0, fwdCone, spread);
    if (w >= 0.9999) {
        return rangeAuthored(pixel);
    }
    if (w <= 0.0001) {
        return rangeRing(pixel);
    }
    return mix(rangeRing(pixel), rangeAuthored(pixel), w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
