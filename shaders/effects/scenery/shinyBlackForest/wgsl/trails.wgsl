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
@group(0) @binding(1) var reefTex: texture_2d<f32>;
@group(0) @binding(2) var orbitTex: texture_2d<f32>;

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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn spectrum(t: f32) -> vec3f {
    var a: f32 = 6.2831853*(t+uniforms.hue-0.5);
    var blue: f32 = 0.5+0.5*cos(a);
    var rose: f32 = pow(max(0.0,sin(a)),5.0);
    return mix(vec3f(0.32,0.018,1.0),vec3f(0.005,0.83,1.0),blue*blue)+rose*vec3f(0.93,0.008,0.07);
}

fn rigBlend() -> f32 {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. Keep the first touch continuous.
    var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var shift: f32 = 0.2*length(viewMatrix[3].xyz-vec3f(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

fn sideWeight(ray: vec3f) -> f32 {
    var side: f32 = abs(ray.x)/max(0.0001,length(ray.xz));
    return rigBlend()*smoothstep(0.61,0.79,side);
}

fn meridian(v: vec3f, axis: vec2f) -> vec3f {
    return vec3f(dot(v.xz,vec2f(axis.y,-axis.x)),v.y,dot(v.xz,axis));
}

fn camera(phase: f32) -> vec3f {
    var eye: vec3f = vec3f(44.0*(uniforms.travel-0.5),2.1+4.8*uniforms.altitude,8.0*(uniforms.approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0); }
    return eye;
}

fn sight(uv: vec2f, phase: f32) -> vec3f {
    if (rigChanged()) {
        var film: vec2f = uv*rigFov();
        var local: vec3f = normalize(vec3f(film.x+0.105*sin(phase),film.y+0.062-0.11*uniforms.altitude,1.08));
        return rigDirection(local,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
    }
    return normalize(vec3f(uv.x+0.105*sin(phase),uv.y+0.062-0.11*uniforms.altitude,1.08));
}

fn streamPeriod(k: f32) -> f32 {
    return 64.0*(0.29+0.08*sin(k*4.7));
}

fn advance(phase: f32) -> f32 {
    return 176.0*fract(3.0*phase/6.28318530718);
}

// Undo the filament rotation. The radius times the angular derivative
// bounds the extra search width caused by shear around a tight bend.
fn bandSpace(p: vec2f, k: f32, period: f32, phase: f32) -> vec3f {
    var offsetX: f32 = 9.3*k+2.0*sin(phase+1.8*k)+2.5*uniforms.current;
    var offsetY: f32 = 4.2+1.9*sin(k*2.7+phase);
    var eddy: vec2f = vec2f(period*(fract((p.x-offsetX)/period+0.5)-0.5),p.y-offsetY);
    var r: f32 = min(1.0,length(eddy)/(0.46*period));
    var twist: f32 = 1.0-smoothstep(0.0,1.0,r);
    var turn: f32 = (2.8+2.1*uniforms.current+1.1*sin(phase+2.0*k))*cos(3.14*k);
    var shear: f32 = 12.0*r*r*(1.0-r)*twist;
    var stretch: f32 = 1.0+abs(turn)*(shear+0.05);
    return vec3f(p+spin(eddy,turn*twist*twist)-eddy,stretch);
}

fn bandHeight(u: f32, k: f32, phase: f32) -> f32 {
    return 4.1+1.8*sin(u)+0.76*sin(2.0*u+0.9*k+phase)+1.35*cos(2.9*k);
}

// Follow the wake backwards along the same strand, then measure
// the closest segment in the world plane before depth compositing.
fn worldTrail(p: vec2f, i: i32, k: f32, pitch: f32, phase: f32, blur: f32, aa: f32) -> vec3f {
    var period: f32 = streamPeriod(k);
    var band: vec3f = bandSpace(p,k,period,phase);
    var q: vec2f = band.xy;
    var u: f32 = 6.28318530718*(q.x-1.7*uniforms.current)/period-phase+2.4*k;
    if (abs(q.y-bandHeight(u,k,phase)) > 1.38) { return vec3f(0.0); }
    var strength: f32 = uniforms.trailIntensity*0.01;
    var light: vec3f = vec3f(0.0);
    var reach: f32 = 0.15+max(0.33,2.0*aa)*band.z;
    var grid: f32 = q.x/pitch-advance(phase);
    var first: i32 = i32(floor(grid-reach));
    var last: i32 = i32(floor(grid+reach+3.9*strength));
    for (var column: i32 = first; column <= last; column++) {
        var tile: i32 = i32(floor(f32(column)/176.0));
        var slot: i32 = column-176*tile;
        var point: vec2f = p-vec2f(f32(tile)*period,0.0);
        for (var lane: i32 = 0; lane < 8; lane++) {
            var strand: i32 = i*8+lane;
            var addr: vec2i = vec2i(slot,strand*4);
            var head: vec4f = textureLoad(orbitTex,addr,0);
            var visibility: f32 = head.z;
            if (visibility < 0.001) { continue; }
            var d0: vec2f = (head.xy-point)/pitch;
            var best: f32 = 0.018+4.0*aa*aa;
            var life: f32 = 1.0;
            for (var j: i32 = 0; j < 3; j++) {
                var pair: vec4f = textureLoad(orbitTex,addr+vec2i(0,j+1),0);
                for (var m: i32 = 0; m < 2; m++) {
                    var d1: vec2f = (mix(pair.xy,pair.zw,f32(m))-point)/pitch;
                    var segment: vec2f = d1-d0;
                    var f: f32 = clamp(-dot(d0,segment)/max(0.0000001,dot(segment,segment)),0.0,1.0);
                    var delta: vec2f = d0+f*segment;
                    var rr: f32 = dot(delta,delta);
                    if (rr < best) {
                        best = rr;
                        life = (f32(2*j+m)+f)/6.0;
                    }
                    d0 = d1;
                }
            }
            if (life >= 1.0) { continue; }
            var id: vec2f = vec2f(f32(slot),f32(strand));
            var b: f32 = hashCell(vec2i(id+vec2f(61.0,11.0)));
            var fade: f32 = 1.0-life;
            var c: f32 = hashCell(vec2i(id+vec2f(19.0,83.0)));
            var size: f32 = 0.023+0.028*c+0.050*pow(c,9.0);
            var width2: f32 = (0.24*size*size+0.29*blur*blur)*(0.24+0.76*fade)+aa*aa;
            var line: f32 = exp(-1.4*best/width2);
            // A line spreads its light across one dimension as its footprint widens.
            var energy: f32 = sqrt(0.24*size*size*(0.24+0.76*fade)/width2);
            var pigment: vec3f = spectrum(head.w+0.18*(b-0.5));
            light = max(light,pigment*(3.36*strength*visibility*energy*line*fade*fade));
        }
    }
    return light;
}

fn streamLight(eye: vec3f, ray: vec3f, dist: f32, phase: f32, px: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    var focal: f32 = 0.72+23.0*uniforms.focus*uniforms.focus;
    if (ray.z <= 0.001) { return light; }
    if (uniforms.trailIntensity <= 0.0 || uniforms.spores <= 0.0) { return light; }
    // The pixel cone expands along the sheet as the view turns oblique.
    let footprint = mix(1.0,1.0/max(0.36,ray.z*ray.z),rigBlend());
    for (var i: i32 = 0; i < 5; i++) {
        var k: f32 = f32(i);
        if (i > 0) { k = 2.0*k-1.0; }
        var z: f32 = 6.0-1.73*(k-3.0)+0.77*max(3.0-k,0.0)*max(3.0-k,0.0);
        var depth: f32 = z-eye.z;
        if (rigChanged()) {
            // Continue each stream in depth as the eye passes its plane.
            var next: f32 = depth-24.0*floor((depth-0.22)/24.0);
            if (depth < 0.22 || depth > 24.22) { depth = next; }
        }
        var t: f32 = depth/ray.z;
        if (depth < 0.22 || t >= dist) { continue; }
        var p: vec2f = eye.xy+t*ray.xy;
        var fade: f32 = smoothstep(0.22,0.95,depth)*smoothstep(0.0,0.44,dist-t);
        if (rigChanged()) {
            var visible: f32 = 1.0-smoothstep(19.8,24.22,depth);
            // Fade in wrapped sheets and ease the far falloff on the original sheet.
            if (z-eye.z < 0.22) { visible *= rigBlend(); }
            else { visible = mix(1.0,visible,rigBlend()); }
            fade *= visible;
        }
        fade *= smoothstep(0.0,0.68,p.y)*(1.0-smoothstep(10.0,17.0,p.y));
        if (fade < 0.001) { continue; }
        var pitch: f32 = streamPeriod(k)/176.0;
        var blur: f32 = min(0.084,0.063*abs(1.0-depth/focal));
        var aa: f32 = 0.84*px*depth/(1.08*pitch)*footprint;
        light += fade*worldTrail(p,i,k,pitch,phase,blur,aa);
    }
    return light;
}

// Trace the luminous paths separately. The reef depth clips each layer
// in the current view. Store that depth for edge-aware reconstruction.
fn draw(uv: vec2f, pixel: vec2f) -> vec4f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    let aspect = uniforms.resolution.x/uniforms.resolution.y;
    let framing = max(1.0,1.28/aspect);
    let px = framing*abs(dpdy(uv.y));
    var eye: vec3f = camera(phase);
    var ray: vec3f = sight((uv-0.5)*vec2f(aspect,1.0)*framing,phase);
    // Use integer centers so UV rounding cannot switch the depth tap at a texel boundary.
    let full = vec2i(textureDimensions(reefTex,0));
    let extent = max(vec2i(1),full/4);
    let center = 2*vec2i(pixel)+vec2i(1);
    let dist = textureLoad(reefTex,(center*full)/(2*extent),0).a;
    var light: vec3f = vec3f(0.0);
    var sideMix: f32 = sideWeight(ray);
    for (var panel = 0; panel < 2; panel++) {
        var axis: vec2f = vec2f(0.0,1.0);
        if (ray.z < 0.0) { axis.y = -1.0; }
        if (sideMix >= 1.0 || panel == 1) { axis = vec2f(sign(ray.x),0.0); }
        var localRay: vec3f = meridian(ray,axis);
        var localEye: vec3f = meridian(eye,axis);
        var band: vec3f = streamLight(localEye,localRay,dist,phase,px*rigFov());
        if (panel == 0) { light = band; }
        else { light = mix(light,band,sideMix); }
        if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
    }
    return vec4f(light,dist);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) pos: vec4f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y),pos.xy);
}
