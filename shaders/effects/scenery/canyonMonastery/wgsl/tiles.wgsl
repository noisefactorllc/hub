// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    lamps: f32,
    sunlight: f32,
    haze: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ledgeTex: texture_2d<f32>;
@group(0) @binding(2) var sizeTex: texture_2d<f32>;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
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

fn authoredEye() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.931*uniforms.approach-2.661;
    return vec3f(-1.691+0.601*(uniforms.travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*uniforms.altitude+0.056*sin(8.0*t),z);
}
fn faceX(z: f32) -> f32 { return 3.917-0.307*z; }
fn lip(z: f32) -> f32 {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
fn bench(z: f32) -> f32 {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

// Travel down the canyon along the line cut by the galleries. The
// cross-canyon rail bends up the east wall as it approaches the stone.
fn camera() -> vec3f {
    var eye: vec3f = authoredEye();
    if (!rigChanged()) { return eye; }
    var place: vec3f = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),7.5);
    var dz: f32 = place.z-eye.z;
    var bend: f32 = bench(place.z);
    var side: f32 = max(0.0,place.x-eye.x-2.11);
    var lift: f32 = side*side/(side+6.41);
    place.x += bend-0.307*dz-side+1.76*side/(1.76+side);
    // Follow the west rim past the outer pillar of the return gallery.
    place.x -= 1.27*smoothstep(10.5,14.0,-place.z);
    place.y += 0.631*lift;
    var floorY: f32 = -0.89+2.31*smoothstep(-4.69,-3.87,place.x-faceX(place.z)-bend);
    var gap: f32 = max(0.0,floorY+0.571-place.y);
    place.y += gap*gap/(gap+0.521);
    return place;
}
fn tileRay(uv: vec2f, viewport: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.49,viewport.x/viewport.y);
    var p: vec2f = (uv-vec2f(0.5))*viewport/min(viewport.y,viewport.x*1.241);
    var focal: f32 = 1.029-0.347*tall;
    if (rigChanged()) { focal /= rigFov(); }
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    var yz: vec2f = turn(vec2f(p.y,focal),0.011+0.061*(0.5-uniforms.altitude)+0.026*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.202-0.098*(uniforms.travel-0.5)-0.154*tall);
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3f(xz.x,yz.x,xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}


fn keyLight() -> vec3f { return normalize(vec3f(-1.131,0.417,1.0)); }
// Bound the screen-space footprints of the stones, tufts, and the
// projected contact shadows. Store one bit per clast in each ray tile.
fn swift(k: f32, t: f32) -> vec4f {
    var id: f32 = hashCell(vec2i(vec2f(k,34.0)));
    var phase: f32 = t+1.93*id+0.097*k;
    var z: f32 = 26.13+6.11*sin(phase)+9.031*id;
    var pos: vec3f = vec3f(-13.17+4.73*cos(phase)+2.631*cos(3.61*k),9.51+2.31*sin(2.0*phase+1.21*k)+1.71*cos(0.71*k),z);
    return vec4f(pos,id);
}
fn draw(pixel: vec2f) -> vec4f {
    var viewport: vec2f = vec2f(textureDimensions(sizeTex,0));
    var eye: vec3f = camera();
    // Camera basis and rays use the output aspect, including portrait.
    var uv: vec2f = pixel/vec2f(128.0,72.0);
    var ray: vec3f = tileRay(uv,viewport);
    var slope: f32 = length(vec2f(viewport.x/128.0,viewport.y/72.0))/min(viewport.y,viewport.x*1.241);
    var cone: f32 = 0.741*slope/(1.029-0.347*(1.0-smoothstep(0.67,1.49,viewport.x/viewport.y)));
    if (rigChanged()) { cone *= rigFov(); }
    // Allow for rounding of the reduced world texture relative to the output.
    cone += 1.5*max(1.0,rigFov())/min(viewport.x,viewport.y);
    var birds: u32 = 0u;
    var rock: u32 = 0u;
    var grass: u32 = 0u;
    var shadow: u32 = 0u;
    for (var i: i32 = 0; i<23; i++) {
        var site: vec4f = textureLoad(ledgeTex,vec2i(i,0),0);
        var delta: vec3f = site.xyz-eye;
        var r: f32 = site.w;
        var pad: f32 = length(delta)*cone;
        var d: f32 = dot(delta,ray);
        var miss: f32 = length(delta-d*ray);
        var bit: u32 = 1u << u32(i);
        var bird: vec3f = swift(f32(i),tau()).xyz-eye;
        var extent: f32 = 0.873+length(bird)*cone;
        // Reject only footprints entirely behind the eye, including the
        // angular allowance at the edge of the tile.
        var birdDepth: f32 = dot(bird,ray);
        if (birdDepth > -extent && length(bird-birdDepth*ray)<extent) { birds = birds | bit; }
        var rockExtent: f32 = 2.13*r+pad;
        var grassExtent: f32 = 1.73*r+1.241+pad;
        if (d > -rockExtent && miss < rockExtent) { rock = rock | bit; }
        if (i<15 && d > -grassExtent && miss < grassExtent) { grass = grass | bit; }
        var perp: vec3f = cross(ray,keyLight());
        if (d > -(3.8*r+pad) && abs(dot(delta,perp))<1.211*r*length(perp)+pad+4.61*r*cone+0.061) { shadow = shadow | bit; }
    }
    return vec4f(f32(rock|shadow),f32(grass),f32(rock),f32(birds));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
