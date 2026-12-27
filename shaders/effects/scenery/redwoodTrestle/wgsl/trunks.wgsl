// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Gently meandering coastal redwood ravine creek centerline.
fn creekCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.

// Project the same crown openings onto the understory and onto the
// suspended droplets. Follow the light path rather than the view plane.

// Fixed tree lines beyond the ravine. Reproject the same canopy from
// the water hit so its reflected crowns track the moving viewpoint.

fn trestleFrame(p: vec3f) -> vec3f {
    var z: f32 = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3f(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.

// A single stem position for bark and crown, including the deck clearing.
fn treeRoot(row: f32, side: f32, fc: f32) -> vec3f {
    var r: f32 = wrapMod(row,6.0);
    var a: f32 = hash21(vec2i(vec2f(r*73.0+fc*31.0,side*190.0+50.0)));
    var b: f32 = hash21(vec2i(vec2f(r*117.0+fc*59.0,side*290.0+130.0)));
    var z: f32 = (row+0.5)*4.0;
    var x: f32 = creekCenterX(z)+side*(4.71+fc*2.23+1.15*(a-0.5));
    var depth: f32 = z+(b-0.5)*2.1;
    return vec3f(x,a,depth);
}
// Trace towering furrowed coastal redwood trunks flanking the ravine.

// Sample both layers on the same footprint for the wet contact line.

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn timberView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}


fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotOrigin() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var zScroll: f32 = fract(uniforms.travel)*PERIOD_Z;
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.45+0.14*sin(t);
    var altY: f32 = 1.27+(sat(uniforms.altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3f(creekCenterX(zScroll)+swayX,altY,zScroll);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    var center: f32 = creekCenterX(eye.z);
    var lateral: f32 = eye.x-center;
    var beyond: f32 = max(0.0,abs(lateral)-1.85);
    var crossBank: f32 = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    var floorY: f32 = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}
fn trunkAt(rMod: f32, side: f32, fc: f32) -> vec4f {
    var root: vec3f = treeRoot(rMod,side,fc);
    var h3: f32 = hash21(vec2i(vec2f(rMod*171.0+fc*93.0,side*370.0+70.0)));
    var rad: f32 = 0.44+0.34*h3;
    if (abs(trestleFrame(root).z)<1.94) { rad = -1.0; }
    return vec4f(root,rad);
}

// Bin whole leaning trunks in slope space. The disk includes the
// flared foot, expanded by the width of the pencil at its far edge.
fn trunkMask(eye: vec3f, slope: f32, heading: f32) -> f32 {
    var size: f32 = sqrt(1.0+slope*slope);
    var mask: u32 = 0u;
    var moved: bool = rigChanged();
    for (var r: i32 = 0; r<11; r++) {
        if (!moved && r==10) { break; }
        var row: f32 = floor(eye.z/4.0)+heading*f32(r);
        if (moved) { row -= heading; }
        var dz: f32 = ((row+0.5)*4.0-eye.z)*heading;
        if (moved) {
            if (dz< -2.96 || dz>36.96) { continue; }
        } else if (dz< -1.21 || dz>34.01) { continue; }
        var k: f32 = wrapMod(row,6.0);
        for (var j: i32 = 0; j<4; j++) {
            var tree: vec4f = trunkAt(k,2.0*step(2.0,f32(j))-1.0,f32(j%2));
            var z: f32 = tree.z+(row-k)*4.0-eye.z;
            var radius: f32 = 1.69*tree.w;
            // Include the lean of the upper bole and the widest fluting at the root.
            if (moved) { radius = max(radius,max(1.605*tree.w+0.07,0.865*tree.w+0.75)); }
            var extent: f32 = size*radius+0.004*(abs(z)+radius)+0.003;
            if (tree.w>0.0 && abs(tree.x-eye.x-slope*z*heading)<=extent) {
                mask |= 1u<<u32(r*2+j%2);
            }
        }
    }
    return f32(mask);
}

fn draw(pixel: vec2f) -> vec4f {
    if (pixel.y<6.0) {
        if (pixel.x>=4.0) { return vec4f(0.0); }
        return trunkAt(floor(pixel.y),2.0*step(2.0,pixel.x)-1.0,wrapMod(floor(pixel.x),2.0));
    }
    var eye: vec3f = camera();
    var slope: f32 = (pixel.x-256.0)/128.0;
    var rear: f32 = 0.0;
    if (rigChanged()) { rear = trunkMask(eye,slope,-1.0); }
    return vec4f(trunkMask(eye,slope,1.0),rear,0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
