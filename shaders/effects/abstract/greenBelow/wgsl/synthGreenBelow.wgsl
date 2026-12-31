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
    var flow: vec2f = vec2f(0.4*cos(2.0*a-1.17*p.y),0.83*sin(a-1.9*p.y));
    var x: f32 = abCloud(p+flow*0.54+vec2f(11.4,3.7));
    var y: f32 = abCloud(abRotate(p,1.81)-flow*0.46);
    return vec2f(y-0.5,0.5-x);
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
fn abSwirl(p: vec2f, a: f32, power: f32) -> vec2f {
    var m: f32 = dot(p,p);
    return abRotate(p,(power+0.34*sin(a-5.8*m+1.6*p.y))/(1.0+m*4.21));
}
fn scene(p: vec2f, cyclePhase: f32) -> vec4f {
    var A: vec3f = vec3f(0.00154,0.01828,0.01828);
    var B: vec3f = vec3f(0.00778,0.07539,0.07761);
    var C: vec3f = vec3f(0.00938,0.34348,0.23296);
    var D: vec3f = vec3f(0.33904,0.61719,0.18024);
    var E: vec3f = vec3f(0.94214,0.75875,0.34796);
    let t = cyclePhase - (2.77*p.y+0.47*sin(p.x*5.0))*0.725 + 1.36*(abNoise(2.15*p+vec2f(3.7,1.2))-0.5);
    var l: vec2f = vec2f(0.4*cos(2.0*t-1.17*p.y),0.83*sin(t-1.9*p.y));
    var gain: f32 = 0.54+0.92*form;
    var soft: f32 = 0.58+0.84*spread;
    var q: vec2f = p*(0.82+0.36*form);
    var ink: vec4f = vec4f(A,0.8);
    q = abRotate(p-vec2f(0.38000,0.11000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,1.61000*gain);
    {
        var trans: f32 = 1.0;
        var fogColor: vec3f = vec3f(0.0);
        var focusW: f32 = 0.0;
        for(var j: i32 =0;j<16;j++){
            var section: f32 = (f32(j)+0.5)/16.0;
            var pos: vec3f = vec3f(q*(0.88+0.27*section),section*1.73000-0.71);
            pos += vec3f(0.11*l*(1.0-section),0.23*sin(t-4.47*section));
            var valueV: f32 = abVolume(pos*3.80000,t-2.6*section);
            var extinction: f32 = smoothstep(0.04000-0.11,0.04000+0.41*soft,valueV);
            var weightV: f32 = (1.0-exp(-extinction*0.49000))*trans;
            var albedo: vec3f = abShade(0.44+0.38*valueV+0.35*section,B,C,D);
            fogColor += albedo*weightV*(0.68+0.53*lighting);
            focusW += weightV*(0.2+0.61*section);
            trans *= 1.0-weightV/max(trans,0.00001);
        }
        var gate: f32 = smoothstep(-0.73,0.26,q.x);
        var cover: f32 = max(0.00001,1.0-trans);
        ink = abOver(ink,fogColor/cover,cover*gate,focusW/cover);
    }
    {
        var smoke: f32 = abFog(q*2.13000+vec2f(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        var amountV: f32 = smoothstep(0.22,0.82,smoke)*0.53000*(1.0);
        ink = abOver(ink,B,amountV,0.55000);
    }
    {
        var rel: vec2f = abRotate(q-vec2f(0.13000,0.09000),0.00000)/(vec2f(0.47000,0.33000)*soft);
        var energy: f32 = 0.43000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
    }
    q = abRotate(p-vec2f(0.13000,0.03000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.76000,t)*(0.33000*gain);
    {
        var angleV: f32 = (q.y+0.33*sin(q.x*3.12+t))*46.00000;
        var strand: f32 = 0.5+0.5*sin(angleV+0.61*cos(0.39*angleV+q.x*13.61));
        var hot: f32 = pow(strand,5.0+14.0*detail)*(abPulse(q*1.93));
        ink = abGlow(ink,E,hot*0.58000*detail,0.39000);
    }
    var luminanceV: f32 = 1.0605+0.77*(lighting-0.65);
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
