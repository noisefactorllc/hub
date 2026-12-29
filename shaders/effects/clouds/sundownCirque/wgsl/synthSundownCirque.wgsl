struct Uniforms {
    fullResolution: vec2f,
    time: f32,
    zoom: f32,
    rotation: f32,
    phase: f32,
    motion: f32,
    form: f32,
    spread: f32,
    detail: f32,
    lighting: f32,
    viewMatrix: mat4x4f,
    viewTanHalfFov: f32,
    sunElevation: f32,
    sunPower: f32,
    sunTint: vec3f,
    skyLight: f32,
    skyTint: vec3f,
    scattering: f32,
    hazeAmount: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(uniforms.viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(uniforms.viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(uniforms.viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(uniforms.viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        uniforms.viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return uniforms.viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -uniforms.viewMatrix[3].xyz;
    let position = vec3f(dot(uniforms.viewMatrix[0].xyz, offset), dot(uniforms.viewMatrix[1].xyz, offset), dot(uniforms.viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(uniforms.viewMatrix[0].xyz, localRay), dot(uniforms.viewMatrix[1].xyz, localRay), dot(uniforms.viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

struct CloudFrame {
    @location(0) fragColor: vec4f,
    @location(1) sunData: vec4f,
}

#include "shared/cloudLight.wgsl"

fn cloudHash(key: vec4u) -> vec4f {
    var x: vec4u = (key ^ (key >> vec4u(16u))) * 2246822519u;
    x = (x ^ (x >> vec4u(13u))) * 3266489917u;
    return vec4f((x ^ (x >> vec4u(16u))) & vec4u(65535u)) * (1.0 / 65535.0);
}

fn cloudNoiseZ(q: vec3f, maskZ: u32) -> f32 {
    var id: vec3u = vec3u(vec3i(floor(q)));
    var key: u32 = id.x * 1597334677u + id.y * 3812015801u;
    var plane: vec4u = vec4u(key, key + 1597334677u, key + 3812015801u, key + 1114383182u);
    var z0: u32 = (id.z & maskZ) * 2798796415u;
    var z1: u32 = ((id.z + 1u) & maskZ) * 2798796415u;
    var f: vec3f = fract(q);
    var w: vec3f = f * f * (vec3f(3.0) - 2.0 * f);
    var a: vec4f = mix(cloudHash(plane + vec4u(z0)), cloudHash(plane + vec4u(z1)), w.z);
    var b: vec2f = mix(a.xy, a.zw, w.y);
    return mix(b.x, b.y, w.x);
}

fn cloudNoise(q: vec3f) -> f32 {
    return cloudNoiseZ(q, 0xffffffffu);
}

// Orthonormal rotation between octaves breaks up the lattice axes.
fn cloudTurn(q: vec3f) -> vec3f {
    return vec3f(0.8 * q.y + 0.6 * q.z,
            -0.8 * q.x + 0.36 * q.y - 0.48 * q.z,
            -0.6 * q.x - 0.48 * q.y + 0.64 * q.z);
}

fn cloudRandom(tile: vec2u) -> f32 {
    var x: u32 = tile.x * 1597334677u + tile.y * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    return f32((x ^ (x >> 13u)) & 65535u) * (1.0 / 65535.0);
}


// The local coordinates below are nm_in the same frame as the sun,
// wind, optical length, and both shadow rays and primary rays.
fn bank(q: vec3f, h: f32, bend: f32) -> f32 {
    return h-q.y+bend*sin(1.6*q.x+1.38*q.z)+0.074*cos(q.z*2.8-0.7*q.x);
}
fn plume(p: vec3f, x: f32, z: f32, level: f32, reach: f32, width: f32, shear: f32) -> f32 {
    var y: f32 =(p.y-level)/reach;
    var axis: vec2f =vec2f(p.x-x-shear*y+0.09*sin(5.0*y),p.z-z);
    return min(min(reach*(1.0-y),y*reach),width*(0.68+0.44*y)-length(axis));
}
fn lens(p: vec3f, x: f32, y: f32, z: f32, w: f32, h: f32, d: f32) -> f32 {
    var a: vec3f =(p-vec3f(x,y,z))/vec3f(w,h,d);
    return (1.0-length(a))*min(0.74,0.109+h);
}
fn wall(p: vec3f, angle: f32, front: f32, h: f32, depth: f32) -> f32 {
    var incline: f32 =p.z-front-angle*p.x;
    return min(h-p.y,depth-abs(incline+0.28*sin(2.8*p.x+p.y)));
}
fn vault(p: vec3f, w: f32, y: f32, z: f32, spreadY: f32, width: f32) -> f32 {
    var rad: f32 =length(vec2f(p.x/w,(p.y-y)/spreadY));
    return min(width-abs(rad-1.0),0.93-abs(p.z-z));
}
fn rolls(p: vec3f, gap: f32, y: f32, slope: f32, tiltX: f32) -> f32 {
    var a: vec2f =vec2f((p.z+tiltX*p.x)/gap,p.y-y+slope*p.x);
    var r: f32 =(fract(a.x)-0.5)*gap;
    return gap*0.294-length(vec2f(r,1.34*a.y));
}
fn skirt(p: vec3f, y: f32, radius: f32, x: f32, z: f32, slope: f32) -> f32 {
    var r: f32 =length(vec2f(p.x-x,(p.z-z)*1.17));
    return min(radius-r,0.126-abs(y-p.y-r*r*slope));
}
fn funnel(p: vec3f, x: f32, z: f32, low: f32, slope: f32) -> f32 {
    var h: f32 =clamp(p.y-low,0.0,1.58);
    var r: f32 =length(vec2f(p.x-x+0.163*sin(h*4.19),p.z-z));
    return min(0.093+h*h*slope-r,p.y-low);
}
fn vents(p: vec3f, stepX: f32, stepZ: f32, base: f32, phaseX: f32) -> f32 {
    var v: vec2f =vec2f(p.x/stepX,p.z/stepZ)+vec2f(phaseX,0.7);
    var id: vec2f =floor(v);
    var xy: vec2f =fract(v)-vec2f(0.5);
    var cap: f32 =base+0.304*cos(21.1*id.x+41.53*id.y);
    return 0.328-length(vec3f(xy,(p.y-cap)*0.75));
}
fn filament(p: vec3f, y: f32, slope: f32, period: f32, depth: f32) -> f32 {
    var a: f32 =p.y-y-slope*p.x;
    var curve: f32 =0.172*sin(p.z*period+p.x*1.37)+0.049*sin(5.0*p.x-3.11*p.z);
    return depth-abs(a-curve);
}
fn torusCloud(p: vec3f, x: f32, z: f32, y: f32, d: f32, w: f32) -> f32 {
    var r: f32 =length(vec2f(p.x-x,p.z-z));
    return w-length(vec2f(r-d,(p.y-y)*0.85));
}
fn tooth(q: vec3f, speed: f32, y: f32) -> f32 {
    var ridge: f32 =cos(2.3*q.x+q.z*1.42+speed)+0.48*sin(5.3*q.x-1.94*q.z);
    return min(y-q.y+0.352*ridge,q.y-y+0.484);
}
fn spiralCloud(p: vec3f, x: f32, z: f32, base: f32, w: f32, spin: f32) -> f32 {
    var v: vec2f =vec2f(p.x-x,p.z-z);
    var r: f32 =length(v);
    var turn: f32 =sin(atan2(v.y,v.x+0.00001)*2.0+spin*r);
    return min(w+0.212*turn-abs(p.y-base),min(r-0.318,2.45-r));
}
fn climate(p: vec3f, wind: vec3f) -> f32 {
    var x: f32 =p.x;
    var y: f32 =p.y;
    var z: f32 =p.z;
    var a: f32 =wind.x;
    var b: f32 =wind.z;
    return max(min(torusCloud(p,-0.341,3.136,0.012,1.497,0.614),z-1.741+0.414*x),min(tooth(p,b,0.062),-x-1.419));
}
fn vapor(p: vec3f, pulsePhase: f32, coarse: bool) -> f32 {
    var rim: f32 = length(p.xz - vec2f(-0.341, 3.136));
    var rimWave: f32 = sin(pulsePhase - 3.849 * rim - 0.866 * p.y);
    var spill: f32 = sin(2.0 * pulsePhase + 3.76 * p.y + 1.53 * p.z);
    var wind: vec3f = uniforms.motion * vec3f(0.23 * rimWave, 0.36 * spill, 0.26 * rimWave - 0.13 * spill);
    var q: vec3f = p + vec3f(0.29 * wind.x, 0.41 * wind.y, 0.18 * wind.z);
    var d: f32 =climate(q,wind)+0.585*(uniforms.form-0.5);
    if (d < -0.57) {return 0.0;}
    var turn: f32 =0.59*q.y+0.17*cos(3.1*q.y+wind.x)+0.291*wind.z; var v: vec2f =vec2f(q.x,q.z-2.72); v=cos(turn)*v+sin(turn)*vec2f(-v.y,v.x); q.x=v.x;q.z=v.y+2.72;
    var coarsePos: vec3f =cloudTurn(q*vec3f(2.25597,2.84916,2.89556)+wind)+vec3f(12.00000,0.00000,6.30000);
    var mid: vec3f =cloudTurn(coarsePos*2.23+wind*1.76);
    var b: f32 =d+1.00000*(0.764*cloudNoise(coarsePos)+0.372*cloudNoise(mid)-0.590);
    if (coarse) {return smoothstep(-0.15,0.36,b);}
    if (b<-0.21) {return 0.0;}
    var small: vec3f =cloudTurn(2.21*mid-wind*2.3);
    var travelPhase: f32 = 4.0 * (pulsePhase / TAU);
    var current: vec3f = vec3f(q.x * 7.1, q.z * 8.7, 6.44 * rim - travelPhase);
    var billow: f32 = mix(cloudNoise(small), cloudNoiseZ(current, 3u), uniforms.motion);
    b+=1.00000*(0.21*(billow-0.46)+(0.04+uniforms.detail*0.073)*(cloudNoise(2.13*cloudTurn(small)+wind*6.12)-0.53));
    if(uniforms.detail>0.43){b+=0.058*(cloudNoise(4.37*small-wind*3.3)-0.5);}
    return smoothstep(-0.074,0.271,b);
}

#include "shared/cloudVolume.wgsl"

fn scene(p: vec2f, t: f32) -> CloudFrame {
    var pulsePhase: f32 = t + 3.83500;
    var wind: vec3f = uniforms.motion * vec3f(0.36 * sin(pulsePhase), 0.14 * sin(2.0 * pulsePhase - 0.72), 0.26 * sin(pulsePhase - 0.59 * cos(pulsePhase)));
    var sun: vec3f =normalize(vec3f(-0.16700+0.936*(uniforms.spread-0.5), 0.17297 + 0.68 * uniforms.sunElevation, 1.0));
    var eye: vec3f =vec3f(0.11700,0.31800,0.0);
    var rollAngle: f32 =0.05200;
    var viewP: vec2f =cos(rollAngle)*p+sin(rollAngle)*vec2f(-p.y,p.x);
    if (rigChanged()) {
        viewP *= rigFov();
    }
    var ray: vec3f =normalize(vec3f(viewP.x,viewP.y+ -0.06800,1.20300));
    if (rigChanged()) {
        var rigRight: vec3f = vec3f(cos(rollAngle), sin(rollAngle), 0.0);
        var rigUp: vec3f = vec3f(-sin(rollAngle), cos(rollAngle), 0.0);
        var rigAhead: vec3f = vec3f(0.0, 0.0, 1.0);
        eye = rigOrigin(eye, rigRight, rigUp, rigAhead, 2.89);
        ray = rigDirection(ray, rigRight, rigUp, rigAhead);
    }
    var sunColor: vec3f = vec3f(1.08480,0.54182,0.40439) * uniforms.sunTint * uniforms.sunPower;
    var mu: f32 =clamp(dot(ray,sun),0.0,1.0);
    var sky: vec3f =mix(vec3f(0.97638,0.27673,0.28089),vec3f(0.07773,0.01917,0.11659),smoothstep(-0.174,0.436,ray.y)) * uniforms.skyTint;
    var halo: f32 =0.31*exp(12.0*(mu-1.0))+1.48*exp(113.0*(mu-1.0));
    sky+=sunColor*(1.00000*halo*(0.40 + 0.35 * uniforms.scattering))*(0.28 + uniforms.lighting);
    var highLayer: f32 =cloudNoise(vec3f(ray.x*3.7+wind.x*0.23,ray.y*13.17+1.73*ray.x,2.03+wind.y));
    var highRipple: f32 =cloudNoise(vec3f(ray.x*16.0,ray.y*49.11+4.62*ray.x,4.2+wind.y));
    var stream: f32 =smoothstep(0.51,0.921,0.76*highLayer+0.24*highRipple);
    sky=mix(sky,sunColor*0.62+0.61*sky,0.49*stream);
    var terrainSeed: f32 =8.16000;var shadeColor: vec3f =vec3f(0.18298,0.04028,0.09861);
    var land: f32 =ray.x*1.28+terrainSeed;
var farRidge: f32 =0.22*cloudNoise(vec3f(land*3.06,4.07,0.7))+0.076*cloudNoise(vec3f(land*11.8,5.0,9.08))+0.024*cloudNoise(vec3f(land*45.3,9.32,3.0))+0.01*cloudNoise(vec3f(land*119.0,2.0,1.0))-0.201;
var slope: f32 =0.177*cloudNoise(vec3f(land*4.17,2.16,4.85))+0.064*cloudNoise(vec3f(land*12.33,7.2,0.6))+0.02*cloudNoise(vec3f(land*65.9,2.0,1.0))-0.249;
var farFace: f32 =cloudNoise(vec3f(land*28.7+ray.y*10.4,ray.y*9.3,1.1));
var ridgeColor: vec3f =mix(shadeColor,sky,0.31+0.32*smoothstep(-0.04,0.17,farRidge-ray.y));
ridgeColor+=sunColor*(0.46*farFace*exp(-23.0*abs(farRidge-ray.y))+0.068*halo);
sky=mix(ridgeColor,sky,smoothstep(-0.004,0.006,ray.y-farRidge));
var baseColor: vec3f =mix(shadeColor*0.81,sky,0.13+0.42*smoothstep(0.0,0.24,slope-ray.y));
baseColor+=sunColor*(0.119*exp(-33.0*abs(ray.y-slope))*farFace);
sky=mix(baseColor,sky,smoothstep(-0.003,0.003,ray.y-slope));
    var visibility: f32 = (1.0 - 0.1911 * stream) * smoothstep(-0.004, 0.006, ray.y - farRidge) * smoothstep(-0.003, 0.003, ray.y - slope);
    var source: vec3f = cloudProject(sun, rollAngle, 1.20300, -0.06800, 0.0);
    return cloudVolume(p, eye, ray, sun, sky, sunColor, vec3f(0.18298,0.04028,0.09861), pulsePhase, 0.21700, 7.80200, source, visibility, 0.03240370);
}

fn renderAt(coord : vec2f) -> CloudFrame {
    var shape: vec2f = max(floor(uniforms.fullResolution * 0.5), vec2f(1.0));
    var uv: vec2f = (coord / shape - vec2f(0.5)) * uniforms.fullResolution / (uniforms.fullResolution.y * uniforms.zoom);
    var theta: f32 = uniforms.rotation * PI / 180.0;
    var p: vec2f = cos(theta) * uv + sin(theta) * vec2f(-uv.y, uv.x);
    let t = TAU * fract(select(uniforms.time + uniforms.phase, uniforms.phase, uniforms.motion == 0.0));
    return scene(p, t);
}

@fragment
fn main(@builtin(position) position: vec4f) -> CloudFrame {
    return renderAt(position.xy);
}
