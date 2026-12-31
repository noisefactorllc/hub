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
    var x: f32 = abCurrent(p+flow*0.54+vec2f(11.4,3.7));
    var y: f32 = abCurrent(abRotate(p,1.81)-flow*0.46);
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
    var A: vec3f = vec3f(0.00778,0.02706,0.04931);
    var B: vec3f = vec3f(0.00090,0.17695,0.14561);
    var C: vec3f = vec3f(0.09154,0.48408,0.20057);
    var D: vec3f = vec3f(0.78475,0.57682,0.20406);
    var E: vec3f = vec3f(0.98538,0.94928,0.55990);
    let t = cyclePhase - (-1.72*p.x+1.37*p.y+0.41*cos(5.2*p.y))*0.835;
    var l: vec2f = vec2f(0.85*sin(t+1.81*p.y),0.45*cos(2.0*t-2.4*p.x));
    var gain: f32 = 0.54+0.92*form;
    var soft: f32 = 0.58+0.84*spread;
    var q: vec2f = p*(0.82+0.36*form);
    var ink: vec4f = vec4f(A,0.8);
    q = abRotate(p-vec2f(0.07000,0.22000),-0.49000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.81000,t)*(0.43000*gain);
    {
        var trails: vec3f = vec3f(0.0);
        var accum: f32 = 0.0;
        for(var j: i32 =0;j<15;j++){
            var k: f32 = f32(j);
            var a: f32 = k*2.39996;
            var radiusV: f32 = 0.66000*sqrt((k+0.3)/15.00000);
            var offsetV: vec2f = radiusV*vec2f(cos(a),sin(a))*(1.0+0.24*sin(t-6.5*radiusV+1.2*sin(a)));
            var rel: vec2f = abRotate(q-offsetV,k+0.32*sin(k+t-4.0*radiusV))/(0.24000*soft*(0.87+0.28*cos(k*1.66)+0.17*cos(2.0*t-6.5*radiusV)));
            var amount: f32 = max(0.0,abPulse(rel*vec2f(0.39,1.62)));
            trails += abShade(0.5+0.5*sin(k+0.9*cos(t+k)),B,C,D)*amount;
            accum += amount;
        }
        ink = abOver(ink,trails/max(accum,0.001),1.0-exp(-accum),0.61-0.23*min(1.0,accum));
    }
    {
        var sumLight: vec3f = vec3f(0.0);
        for(var j: i32 =0;j<7;j++){
            var k: f32 = f32(j)/6.00000-0.5;
            var axisV: vec2f = abRotate(q,k*0.81000+0.13*sin(4.92*k+t-3.1*length(q)));
            var h: f32 = axisV.y+0.074*gain*sin(5.3*axisV.x-3.91*k-t)*(0.63+0.42*sin(t+4.11*k));
            var strength: f32 = abVelvet(h,0.09400*soft*(0.47+0.73*abs(axisV.x)+0.19*cos(2.0*t-6.1*axisV.x+2.18*k)));
            sumLight += abShade(0.5+k,B,B,C)*strength*smoothstep(-0.31,0.53,axisV.x);
        }
        ink = abGlow(ink,sumLight,0.31000,0.40000);
    }
    q = abRotate(p-vec2f(0.27000,0.08000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        var u: vec2f = q*1.83000;
        var fog: f32 = 0.0;
        var drag: vec2f = abCurl(u,t);
        for(var j: i32 =0;j<6;j++){
            var k: f32 = f32(j);
            var offsetV: vec2f = gain*abRotate(drag,1.3+k*0.21);
            u += 0.48000*offsetV;
            fog += 0.1667*abCloud(u+l*0.23);
            drag = mix(drag,abCurl(u+vec2f(0.47),-t),0.41);
        }
        var spreadCol: vec3f = abShade(0.49+2.6*(fog-0.47),A,B,C);
        ink = abOver(ink,spreadCol,0.87000*smoothstep(0.71,0.94,0.87+drag.x),0.47);
    }
    {
        var motes: f32 = abDust(q*19.00000,t,soft)*(abPulse(q*1.98));
        ink = abGlow(ink,E,motes*0.91000*detail,0.26000);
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
