const nmExtendedColor: bool = false;

// Extend the highlight shoulder smoothly above diffuse white.
fn nmHighlight(light: vec3f) -> vec3f {
    var excess: vec3f = max(light - vec3f(1.0), vec3f(0.0));
    return sqrt(vec3f(1.0) + excess * (excess / (vec3f(1.0) + excess))) - vec3f(1.0);
}

@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> phase: f32;
@group(0) @binding(5) var<uniform> motion: f32;
@group(0) @binding(6) var<uniform> form: f32;
@group(0) @binding(7) var<uniform> spread: f32;
@group(0) @binding(8) var<uniform> detail: f32;
@group(0) @binding(9) var<uniform> lighting: f32;
@group(0) @binding(10) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(11) var<uniform> viewTanHalfFov: f32;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn abRotate(u: vec2f, a: f32) -> vec2f {
    return cos(a)*u+sin(a)*vec2f(-u.y,u.x);
}
#include "shared/hash.wgsl"
#include "shared/abstractField.wgsl"
fn abCurl(p: vec2f, a: f32) -> vec2f {
    var flow: vec2f = vec2f(0.65*sin(a+1.3*p.y),0.32*cos(2.0*a-1.73*p.x));
    var x: f32 = abCloud(p+flow*0.54+vec2f(11.4,3.7));
    var y: f32 = abCloud(abRotate(p,1.81)-flow*0.46);
    return vec2f(y-0.5,0.5-x);
}
fn abVelvet(h: f32, widthV: f32) -> f32 {
    var v: f32 = h/max(0.00001,widthV);
    return exp(-v*v);
}
fn abPulse(p: vec2f) -> f32 {
    return exp(-dot(p,p));
}
fn abShade(d: f32, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    var mid: vec3f = mix(a,b,smoothstep(0.04,0.62,d));
    return mix(mid,c,smoothstep(0.58,1.0,d));
}
fn abOver(under: vec4f, tint: vec3f, alpha: f32, z: f32) -> vec4f {
    var w: f32 = clamp(alpha,0.0,1.0);
    return mix(under,vec4f(tint,z),w);
}
fn abGlow(under: vec4f, tint: vec3f, amount: f32, z: f32) -> vec4f {
    var intensity: f32 = max(0.0,amount);
    return vec4f(under.rgb+tint*intensity,mix(under.w,z,1.0-exp(-intensity)));
}
fn scene(p: vec2f, cyclePhase: f32) -> vec4f {
    var A: vec3f = vec3f(0.01024,0.00280,0.02986);
    var B: vec3f = vec3f(0.13100,0.06071,0.29191);
    var C: vec3f = vec3f(0.47886,0.22925,0.60553);
    var D: vec3f = vec3f(0.94214,0.54322,0.43307);
    var E: vec3f = vec3f(1.00000,0.94928,0.71423);
    let t = cyclePhase - (2.21*p.y+0.55*p.x*p.x)*0.670;
    var l: vec2f = vec2f(0.65*sin(t+1.3*p.y),0.32*cos(2.0*t-1.73*p.x));
    var gain: f32 = 0.54+0.92*form;
    var soft: f32 = 0.58+0.84*spread;
    var q: vec2f = p*(0.82+0.36*form);
    var ink: vec4f = vec4f(A,0.8);
    q = abRotate(p-vec2f(-0.42000,-0.11000),0.79000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += gain*vec2f(0.08*sin(5.0*q.y+t),0.13*cos(3.1*q.x-t));
    {
        for(var j: i32 =0;j<6;j++){
            var k: f32 = f32(j)/5.00000-0.5;
            var field: f32 = q.y-0.84*k+0.26*q.x*q.x-0.16*cos(t+k*4.2);
            var widthV: f32 = 0.17300*soft;
            var edge: f32 = abVelvet(field,widthV*0.21);
            var dense: f32 = abVelvet(field+0.54*widthV,widthV);
            var dye: vec3f = abShade(k+0.5,C,B,D);
            ink = abOver(ink,dye,dense*0.79000,0.45-0.41*k);
            ink = abGlow(ink,mix(E,dye,0.36),edge*0.28*detail,0.45-0.41*k);
        }
    }
    q = abRotate(p-vec2f(0.61000,0.04000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        var rel: vec2f = abRotate(q-vec2f(0.36000,0.09000),0.00000)/(vec2f(0.74000,0.82000)*soft);
        var energy: f32 = 0.88000*abPulse(rel);
        ink = abOver(ink,A,energy,0.52000);
    }
    {
        var smoke: f32 = abFog(q*3.72000+vec2f(0.14*cos(2.0*t+q.y),0.43*sin(1.9*q.x-t)),-t);
        var amountV: f32 = smoothstep(0.22,0.82,smoke)*0.57000*(abVelvet(q.y,0.43));
        ink = abOver(ink,B,amountV,0.55000);
    }
    {
        var u: vec2f = q*1.71000+0.22*l;
        var h: f32 = abCloud(u+gain*abCurl(u,t));
        var w: f32 = 0.83+0.17*sin(11.2*q.x+4.7*q.y-t);
        var lineV: f32 = abVelvet(h-0.48000-0.053*cos(t),0.01800*w*soft);
        ink = abOver(ink,E,lineV*0.46000*(abVelvet(q.x,0.35)),0.31);
    }
    var luminanceV: f32 = (1.0605+0.77*(lighting-0.65)) * (1.0 + (lighting-0.65)*0.55*(0.5-ink.w));
    return abExpose(ink, luminanceV, p);
}

fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn projectPlane(plane: vec2f) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let eye = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let localRay = vec3f(2.0 * plane * viewTanHalfFov, -1.0);
    let ray = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    let side = 2.0 * step(0.0, eye.z) - 1.0;
    let facing = -side * ray.z;
    let distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    let hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3f(hit, smoothstep(0.045, 0.18, facing));
}

fn renderAt(coord: vec2f) -> vec4f {
    var delta: vec2f = coord - 0.5 * fullResolution;
    if (rigChanged()) {
        delta = projectPlane(delta / fullResolution.y).xy * fullResolution.y;
    }
    let uv = delta / (fullResolution.y * zoom);
    let theta = rotation * PI / 180.0;
    let p = cos(theta) * uv + sin(theta) * vec2f(-uv.y, uv.x);
    let t = abClock(p);
    return scene(p, t);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    var outColor: vec4f = renderAt(position.xy);
    if (rigChanged()) {
        outColor = vec4f(outColor.rgb * projectPlane((position.xy - 0.5 * fullResolution) / fullResolution.y).z, outColor.a);
    }
    return outColor;
}
