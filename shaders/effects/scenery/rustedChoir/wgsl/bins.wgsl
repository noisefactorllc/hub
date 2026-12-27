// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    corrosion: f32,
    mistDepth: f32,
    wetness: f32,
    cutting: f32,
    sprayMist: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var embersTex: texture_2d<f32>;

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn yard() -> f32 { return 48.0*fract(uniforms.travel); }
fn saw(z: f32, scale: f32) -> f32 { return z-scale*floor(z/scale); }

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

fn choirView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.approach-0.5)*0.831+0.037*sin(5.0*t),1.011+0.571*uniforms.altitude+0.013*sin(16.0*t),yard());
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    var outboard: f32 = max(0.0,abs(eye.x)-1.18);
    var flank: f32 = mix(1.34,3.67,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(1.18,abs(eye.x))+outboard/(1.0+outboard/flank));
    var railClearance: f32 = 0.39+0.36*smoothstep(0.75,1.72,abs(eye.x));
    eye.y = max(railClearance,eye.y);
    return eye;
}

fn arcZ(t: f32) -> f32 { return 12.61+0.93*sin(2.0*t); }
fn arcY(t: f32) -> f32 { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }

fn arcSource(z: f32, t: f32) -> vec3f {
    return vec3f(5.571,arcY(t),z);
}

// Opposite views share a mask. Test each projection against its own
// source plane before taking the union of visible spark indices.
fn emberInTile(tile: vec2f, offset: vec2f, xy: vec2f, z: f32, depth: f32, mirror: bool) -> bool {
    if (z<1.31 || z>45.01 || depth<0.071) { return false; }
    var uv: vec2f = xy*(z/depth)-offset;
    var gap: vec2f = abs(uv-tile);
    var bound: f32 = 0.231+(0.241+0.0061*z)*max(1.0,z/depth);
    if (mirror) { bound += 0.017*z; }
    return max(gap.x,gap.y) < bound;
}


// Fold both directions down the yard onto the same tile. A spark is
// bounded by the whole exposure segment, including the defocused halo.
// The final row pair is beyond the axial shot's far cutoff.
fn directionBins(cell: vec2f, eye: vec3f, t: f32, groupIndex: i32, mirror: bool) -> vec4f {
    var slope: vec2f = cell/12.0-vec2f(1.0);
    var low: vec2f = slope-vec2f(0.04178);
    var high: vec2f = slope+vec2f(0.04178);
    var left: vec2f = low/max(vec2f(0.000001),vec2f(1.0)-abs(low));
    var right: vec2f = high/max(vec2f(0.000001),vec2f(1.0)-abs(high));
    var z: f32 = saw(arcZ(t)-eye.z+12.0,24.0)-12.0;
    var origin: vec3f = vec3f(5.571-eye.x,arcY(t)-eye.y,z);
    var words: vec4f = vec4f(0.0);
    for (var c: i32 = 0; c < 4; c++) {
        var bits: u32 = 0u;
        for (var i: i32 = 0; i < 20; i++) {
            var id: i32 = groupIndex*80+20*c+i;
            var local: vec3f = textureLoad(embersTex,vec2i(id,0),0).xyz;
            var velocity: vec4f = textureLoad(embersTex,vec2i(id,1),0);
            var halfTrail: vec3f = 0.5*velocity.a*velocity.xyz;
            var mid: vec3f = origin+local-halfTrail;
            for (var j: i32 = -2; j<=2; j++) {
                var axial: f32 = abs(mid.z+24.0*f32(j));
                var dist: f32 = sqrt(dot(mid.xy,mid.xy)+axial*axial);
                if (dist>45.5) { continue; }
                var halo: f32 = 0.0042+0.00031*dist+0.00057*abs(dist-13.0*uniforms.focus);
                if (mirror) { halo *= 2.31; }
                var radius: vec3f = abs(halfTrail)+vec3f(19.0*halo);
                var z0: f32 = max(0.0,axial-radius.z);
                var z1: f32 = axial+radius.z;
                var lo: vec2f = min(left*z0,left*z1)-step(vec2f(1.0),-low)*1000.0;
                var hi: vec2f = max(right*z0,right*z1)+step(vec2f(1.0),high)*1000.0;
                if (mid.x+radius.x>=lo.x && mid.y+radius.y>=lo.y &&
                    mid.x-radius.x<=hi.x && mid.y-radius.y<=hi.y) {
                    bits |= 1u << u32(i);
                    break;
                }
            }
        }
        words[c] = f32(bits);
    }
    return words;
}

fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = clockPhase();
    var eye: vec3f = camera();
    var groupIndex: i32 = i32(pixel.x)/24;
    var row: i32 = i32(pixel.y)/24;
    var cluster: i32 = row/2;
    var mirror: bool = row-2*cluster == 1;
    if (mirror) { eye.y = -eye.y; }
    if (cluster==2) {
        if (choirView()<=0.0) { return vec4f(0.0); }
        var cell: vec2f = pixel-24.0*vec2f(f32(groupIndex),f32(row));
        return directionBins(cell,eye,t,groupIndex,mirror);
    }
    if (choirView()>=1.0) { return vec4f(0.0); }
    var z: f32 = saw(arcZ(t)-eye.z+1.0,24.0)-1.0+24.0*f32(cluster);
    var backZ: f32 = saw(eye.z-arcZ(t)+1.0,24.0)-1.0+24.0*f32(cluster);
    if ((z < 1.31 || z > 45.01) && (backZ < 1.31 || backZ > 45.01 || !rigChanged())) {
        return vec4f(0.0);
    }
    var tile: vec2f = (pixel-24.0*vec2f(f32(groupIndex),f32(row)))*0.4375-vec2f(6.5,8.5);
    var src: vec3f = arcSource(z+eye.z,t)-eye;
    var words: vec4f = vec4f(0.0);
    for (var c: i32 = 0; c < 4; c++) {
        var bits: u32 = 0u;
        for (var i: i32 = 0; i < 20; i++) {
            var id: i32 = groupIndex*80+20*c+i;
            var p: vec3f = textureLoad(embersTex,vec2i(id,0),0).xyz+src;
            if (emberInTile(tile,src.xy,p.xy,z,p.z,mirror) ||
                (rigChanged() && emberInTile(tile,src.xy,p.xy,backZ,backZ-(p.z-src.z),mirror))) {
                bits = bits | (1u << u32(i));
            }
        }
        words[c] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
