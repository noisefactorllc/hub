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
    var flow: vec2f = vec2f(0.85*sin(a+1.81*p.y),0.45*cos(2.0*a-2.4*p.x));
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
    var A: vec3f = vec3f(0.00064,0.00329,0.04402);
    var B: vec3f = vec3f(0.00329,0.02844,0.21829);
    var C: vec3f = vec3f(0.00564,0.10914,0.42812);
    var D: vec3f = vec3f(0.00778,0.55990,0.49989);
    var E: vec3f = vec3f(0.68320,1.00000,0.45316);
    let t = cyclePhase - (-1.72*p.x+1.37*p.y+0.41*cos(5.2*p.y))*0.670;
    var l: vec2f = vec2f(0.85*sin(t+1.81*p.y),0.45*cos(2.0*t-2.4*p.x));
    var gain: f32 = 0.54+0.92*form;
    var soft: f32 = 0.58+0.84*spread;
    var q: vec2f = p*(0.82+0.36*form);
    var ink: vec4f = vec4f(A,0.8);
    q = abRotate(p-vec2f(-0.32000,0.12000),-0.68000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        var u: vec2f = abRotate(q,-1.26000);
        var amountV: f32 = 0.09700*gain;
        for(var k: i32 =0;k<2;k++){
            var stepV: f32 = f32(k);
            u += amountV*vec2f(sin(3.1*u.y+t+stepV),0.63*cos(2.6*u.x-2.0*t+0.7*stepV));
            u = abRotate(u,0.53);
            amountV *= 0.71;
        }
        q = u;
    }
    {
        var field: f32 = 0.51-0.34*cos(5.1*q.y+l.x);
        ink = abOver(ink,abShade(field,B,C,A),1.00000,0.70000);
    }
    {
        for(var j: i32 =0;j<9;j++){
            var k: f32 = f32(j)/8.00000-0.5;
            var field: f32 = q.y+0.24*sin(3.8*q.x+t+k*1.4)-k*0.39;
            var widthV: f32 = 0.04700*soft;
            var edge: f32 = abVelvet(field,widthV*0.21);
            var dense: f32 = abVelvet(field+0.54*widthV,widthV);
            var dye: vec3f = abShade(k+0.5,B,C,D);
            ink = abOver(ink,dye,dense*0.62000,0.45-0.41*k);
            ink = abGlow(ink,mix(E,dye,0.36),edge*0.28*detail,0.45-0.41*k);
        }
    }
    q += abCurl(q*3.16000,-t)*(0.36000*gain);
    {
        var motes: f32 = abDust(q*26.00000,t,soft)*(abVelvet(q.y,0.23));
        ink = abGlow(ink,E,motes*0.78000*detail,0.26000);
    }
    {
        var smoke: f32 = abFog(q*1.94000+vec2f(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        var amountV: f32 = smoothstep(0.22,0.82,smoke)*0.54000*(1.0);
        ink = abOver(ink,A,amountV,0.55000);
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
