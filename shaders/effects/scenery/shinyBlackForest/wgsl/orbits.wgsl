// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn streamPeriod(k: f32) -> f32 {
    return 64.0*(0.29+0.08*sin(k*4.7));
}

fn advance(phase: f32) -> f32 {
    return 176.0*fract(3.0*phase/6.28318530718);
}

// The eddy preserves radius. Reverse its rotation to carry a point
// on a filament back into the world without integrating a velocity field.
fn twistPoint(p: vec2f, k: f32, period: f32, phase: f32, direction: f32) -> vec2f {
    var offsetX: f32 = 9.3*k+2.0*sin(phase+1.8*k)+2.5*uniforms.current;
    var offsetY: f32 = 4.2+1.9*sin(k*2.7+phase);
    var eddy: vec2f = vec2f(period*(fract((p.x-offsetX)/period+0.5)-0.5),p.y-offsetY);
    var twist: f32 = 1.0-smoothstep(0.0,0.46*period,length(eddy));
    var turn: f32 = (2.8+2.1*uniforms.current+1.1*sin(phase+2.0*k))*cos(3.14*k);
    return p+spin(eddy,direction*turn*twist*twist)-eddy;
}

fn bandHeight(u: f32, k: f32, phase: f32) -> f32 {
    return 4.1+1.8*sin(u)+0.76*sin(2.0*u+0.9*k+phase)+1.35*cos(2.9*k);
}

fn branchOffset(u: f32, phase: f32) -> f32 {
    return 0.19*sin(5.0*u+phase)+0.077*sin(11.0*u-phase);
}

fn knotAt(u: f32, k: f32, phase: f32) -> f32 {
    var beat: f32 = 0.5+0.5*cos(4.0*u-phase+1.41*sin(2.0*u+phase+k));
    return smoothstep(0.15,0.91,beat);
}

fn onFilament(x: f32, k: f32, period: f32, phase: f32, branch: f32, across: f32) -> vec2f {
    var u: f32 = 6.28318530718*(x-1.7*uniforms.current)/period-phase+2.4*k;
    var y: f32 = bandHeight(u,k,phase)+branch*branchOffset(u,phase)+across;
    return twistPoint(vec2f(x,y),k,period,phase,-1.0);
}

// Each spark keeps its strand and signed offset for its entire orbit.
// The head and successive pairs of wake points share a moving contour.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y);
    var strand: i32 = row/4;
    var pairIndex: i32 = row-4*strand;
    var layer: i32 = strand/8;
    var k: f32 = f32(max(0,2*layer-1));
    var braid: f32 = step(6.0,f32(strand-8*layer));
    var branch: f32 = mix(-0.61,1.0,braid);
    var id: vec2f = vec2f(floor(pixel.x),f32(strand));
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var period: f32 = streamPeriod(k);
    var pitch: f32 = period/176.0;
    var scatter: f32 = hashCell(vec2i(id+vec2f(23.0,37.0)))+hashCell(vec2i(id+vec2f(13.0,79.0)))+hashCell(vec2i(id+vec2f(97.0,31.0)))-1.5;
    var across: f32 = mix(0.42,0.16,braid)*scatter;
    var jitter: f32 = hashCell(vec2i(id+vec2f(43.0,97.0)));
    var x: f32 = pitch*(id.x+jitter+advance(phase));
    if (pairIndex == 0) {
        var u: f32 = 6.28318530718*(x-1.7*uniforms.current)/period-phase+2.4*k;
        var knot: f32 = knotAt(u,k,phase);
        var density: f32 = uniforms.spores*mix(0.0818*(0.21+0.79*knot),0.0608*(0.48+0.52*knot),braid)/pitch;
        var weight: f32 = smoothstep(0.0,0.12,density)*smoothstep(-0.10,0.10,density-hashCell(vec2i(id)));
        var path: f32 = branch*branchOffset(u,phase)+across;
        var tint: f32 = 0.19*k+0.23*sin(u)+0.13*cos(phase+k)+0.08*path;
        var center: vec2f = onFilament(x,k,period,phase,branch,across);
        return vec4f(center,weight,tint);
    }
    var stepX: f32 = pitch*0.0065*uniforms.trailIntensity;
    var endX: f32 = x-f32(2*pairIndex)*stepX;
    var a: vec2f = onFilament(endX+stepX,k,period,phase,branch,across);
    var b: vec2f = onFilament(endX,k,period,phase,branch,across);
    return vec4f(a,b);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
