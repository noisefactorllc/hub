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

fn sdBox(p: vec3f, b: vec3f) -> f32 {
    var q: vec3f = abs(p) - b;
    return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn trestleFrame(p: vec3f) -> vec3f {
    var z: f32 = (wrapMod(p.z-0.45*p.x-1.5,PERIOD_Z)-12.0)*0.9119215;
    return vec3f(p.x*1.0965856+0.45*z,p.y,z);
}

// Square timbers, through-bolted sway braces and low stone footings.
fn timberField(q: vec3f) -> vec2f {
    var slab: f32 = max(abs(q.z)-1.48,max(-0.34-q.y,q.y-6.78));
    if (slab>0.35) { return vec2f(slab,1.0); }
    var x: f32 = abs(q.x);
    var z: f32 = abs(q.z);
    var y: f32 = q.y;
    // Nothing occupies the nave below the low chord. Its nearest
    // possible contacts are the footings and the overhead bearer.
    var clearSpan: f32 = min(2.38-x,4.24-y);
    if (clearSpan>0.18) { return vec2f(clearSpan,1.0); }
    var post: f32 = min(abs(x-3.35),abs(x-7.88));
    var local: f32 = abs(post-0.74);
    var deck: f32 = max(abs(y-6.14)-0.176,abs(z-0.64)-0.15);
    var ties: f32 = sdBox(vec3f(wrapMod(q.x,0.36)-0.18,y-6.40,z),vec3f(0.107,0.083,1.065));
    var rails: f32 = max(abs(y-6.554)-0.077,abs(z-0.55)-0.045);
    var cap: f32 = sdBox(vec3f(local,y-5.86,z),vec3f(0.163,0.133,1.18));
    var bearer: f32 = max(abs(y-4.35)-0.095,abs(z-0.89)-0.093);
    var low: f32 = max(2.48-x,max(abs(y-2.35)-0.097,abs(z-1.04)-0.095));
    var beam: f32 = min(min(deck,ties),min(cap,min(low,bearer)));
    var offset: f32 = 1.245-y*0.086;
    var uprights: f32 = min(abs(z-0.32),abs(z-offset));
    var pier: f32 = sdBox(vec3f(post,y-0.085,z),vec3f(0.897,0.372,1.307))-0.024;
    var sill: f32 = sdBox(vec3f(post,y-0.505,z),vec3f(0.937,0.051,1.377))-0.021;
    pier = min(pier,sill);
    var braceDistance: f32 = 45.0;
    var cull: f32 = max(post-0.96,max(-y,y-6.13));
    if (cull<0.25) {
        var leg: f32 = sdBox(vec3f(local,y-3.05,uprights),vec3f(0.111,3.05,0.108));
        var yBrace: f32 = wrapMod(y-0.35,2.0)-1.0;
        var diagonal: f32 = abs(abs(yBrace)*0.74-post)*0.802;
        var brace: f32 = max(diagonal-0.067,abs(z-offset-0.132)-0.050);
        braceDistance = max(brace,max(max(0.38-y,y-5.97),post-0.82));
        beam = min(beam,leg);
        var crossCap: f32 = sdBox(vec3f(local,yBrace,z),vec3f(0.084,0.080,offset));
        beam = min(beam,max(crossCap,max(0.64-y,y-5.51)));
    } else {
        beam = min(beam,cull);
    }
    var panel: f32 = wrapMod(x+0.655,1.31)-0.655;
    var diagonal: f32 = abs(abs(y-5.21)*0.795-abs(panel))*0.782;
    var king: f32 = min(abs(x-1.31),abs(x-2.62));
    var truss: f32 = max(max(4.34-y,y-6.04),max(x-2.68,abs(z-0.804)-0.082));
    beam = min(beam,max(truss,king-0.076));
    var trussWood: f32 = max(truss,diagonal-0.066);
    var sideX: f32 = abs(x-5.61);
    var sideDiag: f32 = abs(sideX-abs(wrapMod(y-0.35,2.0)-1.0)*1.49)*0.555;
    var sideBrace: f32 = max(abs(z-offset)-0.081,max(sideDiag-0.063,sideX-1.54));
    var sideWood: f32 = max(sideBrace,max(0.43-y,y-5.82));
    var best: vec2f = vec2f(beam,1.0);
    if (braceDistance<best.x) { best = vec2f(braceDistance,1.1); }
    if (trussWood<best.x) { best = vec2f(trussWood,1.2); }
    if (sideWood<best.x) { best = vec2f(sideWood,1.3); }
    if (pier<best.x) { best = vec2f(pier,2.0); }
    if (rails<best.x) { best = vec2f(rails,3.0); }
    return best;
}

// The four corners of this texel stay inside the expanding ball.
// An unfinished walk only advances the lower bound for the next pass.
fn traceTrestle(eye: vec3f, ray: vec3f, tMax: f32, cone: f32) -> f32 {
    var depth: f32 = 0.025;
    for (var i: i32 = 0; i<42; i++) {
        if (depth>=tMax) { break; }
        var p: vec3f = eye+ray*depth;
        var q: vec3f = trestleFrame(p);
        var bound: f32 = max(abs(q.z)-1.409,max(p.y-6.642,-0.34-p.y));
        if (bound<0.21) { bound = timberField(q).x; }
        var gap: f32 = bound-depth*cone-0.0021-0.00024*depth;
        if (gap<0.001) { break; }
        depth += gap*0.91;
    }
    return depth;
}

// A single stem position for bark and crown, including the deck clearing.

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


fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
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
fn draw(uv: vec2f) -> vec4f {
    var res: vec2f = max(uniforms.resolution, vec2f(1.0));
    var film: vec2f = (uv - vec2f(0.5)) * res / min(res.y, res.x * 1.24);
    var t: f32 = fract(uniforms.time) * TAU;
    var zScroll: f32 = fract(uniforms.travel) * PERIOD_Z;

    var swayX: f32 = (sat(uniforms.drift) - 0.5) * 1.45 + 0.14 * sin(t);
    var eye: vec3f = camera();
    var lookAt: vec3f = vec3f(creekCenterX(zScroll + 14.0) + swayX * 0.25, 2.77 + (sat(uniforms.altitude) - 0.5) * 0.35, 16.0+zScroll);
    var fwd: vec3f = normalize(lookAt - shotOrigin());
    var right: vec3f = normalize(cross(vec3f(0.0, 1.0, 0.0), fwd));
    var up: vec3f = cross(fwd, right);
    var ray: vec3f = normalize(fwd * 1.084 + right * film.x + up * film.y);
    if (rigChanged()) {
        ray = rigDirection(normalize(fwd * 1.084 + rigFov() * (right * film.x + up * film.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    }

    var sunDir: vec3f = normalize(vec3f(-0.34, 0.558, 0.79));

    // Resolution is the full output. Expand by the half diagonal
    // of a reduced tile, allowing for rounding on odd targets.
    var cone: f32 = 2.47/max(1.0,min(res.y,res.x*1.24)-4.0);
    if (rigChanged()) { cone *= rigFov(); }
    return vec4f(traceTrestle(eye,ray,34.0,cone),0.0,0.0,0.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
