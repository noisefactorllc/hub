// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    traffic: f32,
    rain: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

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

// The stock shot uses the whole image for the road mirror. Fade to
// the extra sky and off-screen reflections as the view turns or widens.
// Half of (3 - trace) is 1 - cos of the rotation angle.
fn rigCoverage() -> f32 {
    var turnWeight: f32 = 0.5*(3.0-viewMatrix[0].x-viewMatrix[1].y-viewMatrix[2].z);
    var lensDelta: f32 = rigFov()-1.0;
    return smoothstep(0.0,0.035,turnWeight+lensDelta*lensDelta);
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn rnd(j: f32) -> f32 {
    return hashCell(vec2i(vec2f(j,87.0)));
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn box(p: vec2f, h: vec2f) -> f32 {
    var q: vec2f = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2f(0.0)));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn angleOf(p: vec2f) -> f32 {
    return atan2(p.y,p.x+1e-8);
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn sampleScene(pixel: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(sceneTex,0));
    var q: vec2f = pixel*vec2f(size)/uniforms.resolution-vec2f(0.5);
    var f: vec2f = fract(q);
    var i: vec2i = clamp(vec2i(floor(q)),vec2i(0),size-vec2i(1));
    var j: vec2i = clamp(vec2i(floor(q))+vec2i(1),vec2i(0),size-vec2i(1));
    return mix(mix(textureLoad(sceneTex,i,0).rgb,textureLoad(sceneTex,vec2i(j.x,i.y),0).rgb,f.x),
               mix(textureLoad(sceneTex,vec2i(i.x,j.y),0).rgb,textureLoad(sceneTex,j,0).rgb,f.x),f.y);
}

fn horizon() -> f32 {
    return 0.066+0.083*(uniforms.altitude-0.5);
}
fn mile() -> f32 {
    var t: f32 = 6.2831853*fract(uniforms.time);
    // Surge out of the apex. The final mark lines up with the starting grid.
    return 90.0*fract(uniforms.time)+1.13*(uniforms.approach-0.5)+0.98*sin(4.0*t+0.72)+0.36*sin(7.0*t-1.31);
}
fn bend(t: f32) -> f32 {
    return 0.366*sin(2.0*t+0.36)+0.143*sin(3.0*t-1.12)+0.054*sin(5.0*t+1.76);
}
fn leftRacer(t: f32) -> f32 {
    return 2.57+2.11*sin(2.0*t+0.37)+0.164*sin(4.0*t);
}
fn rightRacer(t: f32) -> f32 {
    return 2.44+1.93*cos(3.0*t+1.19)+0.136*sin(5.0*t);
}
fn racingLine(t: f32) -> f32 {
    var line: f32 = 0.116*sin(2.0*t+1.12)+0.031*sin(5.0*t-0.78);
    var spaceL: f32 = smoothstep(2.57,4.42,leftRacer(t));
    var spaceR: f32 = smoothstep(2.57,4.21,rightRacer(t));
    return line+0.277*(spaceR-spaceL);
}
fn avenue(t: f32) -> f32 {
    // Ease out of the slipstream to see down the flank of the leader.
    var peek: f32 = (0.165*sin(t-0.31)+0.086*sin(2.0*t+0.61)+0.145*pow(max(0.0,sin(t-0.27)),4.0))*smoothstep(0.39,1.55,uniforms.resolution.x/uniforms.resolution.y);
    return 0.79*racingLine(t-0.087)+0.101*(uniforms.travel-0.5)-peek;
}
fn bank(t: f32) -> f32 {
    return 0.163*bend(t-0.072)+0.014*sin(5.0*t);
}
fn sight(t: f32) -> f32 {
    return 0.349*bend(t+0.096);
}
// The projected centre converges to the next straight. Inverting it in
// reciprocal depth gives the first intersection with either track edge.
fn centre(z: f32, turn: f32) -> f32 {
    return turn*z/(3.2+z);
}
fn intercept(rayX: f32, offset: f32, turn: f32) -> f32 {
    var side: f32 = sign(offset);
    var d: f32 = abs(offset);
    var v: f32 = side*rayX-d/3.2;
    var disc: f32 = v*v+1.25*d*side*(rayX-turn);
    if (disc<0.0) { return 96.0; }
    return min(96.0,2.0*d/max(0.001,v+sqrt(disc)));
}
fn signHue(h: f32) -> vec3f {
    return mix(vec3f(0.004,1.34,3.52),vec3f(3.35,0.002,0.704),smoothstep(0.33,0.58,h));
}

// Wrap lattice addresses, preserving the surface slopes across the loop.
fn aggregate(p: vec2f, tiles: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var lo: f32 = i.y-tiles*floor(i.y/tiles);
    var hi: f32 = lo+1.0-tiles*step(tiles-1.0,lo);
    var l: f32 = mix(hashCell(vec2i(vec2f(i.x,lo))),hashCell(vec2i(vec2f(i.x+1.0,lo))),f.x);
    var h: f32 = mix(hashCell(vec2i(vec2f(i.x,hi))),hashCell(vec2i(vec2f(i.x+1.0,hi))),f.x);
    return mix(l,h,f.y);
}
// Concentric raindrop impact rings tiled across the wet track loop.
// Returns vec3f(normalTilt.xy, crestGlint).
fn rainRipples(asphalt: vec2f, tFrac: f32, a: f32) -> vec3f {
    var detail: f32 = 1.0-smoothstep(0.0045,0.019,a);
    if (detail <= 0.001 || uniforms.rain <= 0.01) { return vec3f(0.0); }
    var tilt: vec2f = vec2f(0.0);
    var glint: f32 = 0.0;
    for (var k: i32 = 0; k < 2; k++) {
        var fk: f32 = f32(k);
        var sc: vec2f = select(vec2f(31.0, 26.0), vec2f(19.0, 16.0), k == 0);
        var tiles: f32 = select(2340.0, 1440.0, k == 0);
        var uv: vec2f = asphalt * sc + vec2f(3.7 * fk, 0.0);
        var cell: vec2f = floor(uv);
        var f: vec2f = fract(uv);
        var wy: f32 = cell.y - tiles * floor(cell.y / tiles);
        var id: vec2f = vec2f(cell.x, wy);
        var h0: f32 = hashCell(vec2i(id + vec2f(17.0 * fk, 53.0)));
        var h1: f32 = hashCell(vec2i(id + vec2f(91.0, 31.0 * fk + 7.0)));
        var h2: f32 = hashCell(vec2i(id + vec2f(43.0, 113.0 + 19.0 * fk)));
        var rate: f32 = select(24.0, 18.0, k == 0);
        var age: f32 = fract(tFrac * rate + h2);
        var center: vec2f = vec2f(0.256 + 0.488 * h0, 0.256 + 0.488 * h1);
        var delta: vec2f = f - center;
        var dist: f32 = length(delta);
        var rad: f32 = 0.016 + 0.265 * age;
        var band: f32 = dist - rad;
        var clipEdge: f32 = smoothstep(0.0,0.067,min(min(f.x,f.y),min(1.0-f.x,1.0-f.y)));
        var env: f32 = sin(3.14159265 * age) * (1.0 - age) * smoothstep(0.58, 0.92, h2)*uniforms.rain;
        var envRing: f32 = exp(-sq(band / 0.057)) * env * clipEdge;
        var wave: f32 = sin(band * 36.0) * envRing;
        var dir: vec2f = delta / max(0.015, dist);
        tilt += dir * wave * select(0.65, 1.0, k == 0);
        glint += max(0.0, wave) * select(0.75, 1.0, k == 0);
    }
    return vec3f(tilt, glint) * detail;
}
// Domed rain beads clinging to wet coachwork clearcoat (distance-filtered).
fn carRainBeads(p: vec3f, n: vec3f, a: f32) -> vec3f {
    var detail: f32 = (1.0 - smoothstep(0.0055, 0.023, a)) * uniforms.rain;
    var cover: f32 = sat(n.y + 0.42);
    if (detail * cover <= 0.001) { return vec3f(0.0); }
    var uv: vec2f = vec2f(p.x * 26.0, p.z * 26.0 + p.y * 9.0);
    var cell: vec2f = floor(uv);
    var f: vec2f = fract(uv);
    var h0: f32 = hashCell(vec2i(cell + vec2f(13.0, 41.0)));
    var h1: f32 = hashCell(vec2i(cell + vec2f(79.0, 23.0)));
    var h2: f32 = hashCell(vec2i(cell + vec2f(37.0, 97.0)));
    var center: vec2f = vec2f(0.24 + 0.52 * h0, 0.24 + 0.52 * h1);
    var d: vec2f = f - center;
    var rad: f32 = 0.09 + 0.16 * h2;
    var r2: f32 = dot(d, d) / max(0.001, rad * rad);
    var bead: f32 = (1.0 - smoothstep(0.42, 1.0, r2)) * smoothstep(0.22, 0.76, h2 + 0.28 * uniforms.rain);
    var slope: vec2f = (d / max(0.01, rad)) * bead * detail * cover;
    var rim: f32 = smoothstep(0.32, 0.86, r2) * bead * detail * cover;
    return vec3f(slope, rim);
}
fn paintLight(r: f32) -> vec3f {
    return mix(vec3f(0.009,1.33,2.64),vec3f(1.62,0.028,2.22),smoothstep(0.21,0.79,r));
}
// Smooth intersections retain a real shoulder between the panels.
fn fillet(a: f32, b: f32, radius: f32) -> f32 {
    var delta: f32 = max(0.0,radius-abs(a-b));
    return max(a,b)+0.25*delta*delta/radius;
}

// In local space the rear deck starts at z = 0. The tyre centres and the
// cuts in the fenders use the same axle spacing. Keep each material's
// distance until the hit so a grazing ray can see into the wheel well.
fn coachwork(p: vec3f, r: f32) -> vec4f {
    var x: f32 = abs(p.x);
    var y: f32 = p.y;
    var z: f32 = p.z;
    var axle: f32 = abs(z-1.75)-1.09;
    var hub: f32 = length(vec2f(axle,y-0.271));
    var flare: f32 = max(0.0,1.0-3.12*axle*axle);
    var bow: f32 = max(0.0,z-2.62);
    var waist: f32 = 0.878+0.124*flare+0.03*max(0.0,1.0-z);
    waist -= 0.19*bow*bow+0.62*sq(y-0.365);
    var stern: f32 = 0.017+0.124*x*x*x+0.74*sq(y-0.43)-z;
    // Recess the light bar and lower valance into the tail skin.
    var bar: f32 = max(abs(y-0.491-0.05*x*x)-0.081,x-0.86);
    stern += 0.037*ink(bar,0.052)+0.067*ink(max(y-0.284,x-0.68),0.079);
    var prow: f32 = z-3.52+0.218*x*x+0.39*max(0.0,y-0.245);
    var shoulder: f32 = 0.612-0.045*z-0.421*bow*bow;
    shoulder += (0.106+0.069*r)*flare*smoothstep(0.31,0.81,x);
    shoulder += 0.071*max(0.0,z-1.34)*flare;
    var bottom: f32 = 0.104+0.018*sq(z-1.81)+0.037*sq(x)-y;
    var flank: f32 = fillet(x-waist,max(stern,prow),0.178);
    var shell: f32 = fillet(flank,max(bottom,y-shoulder+0.022*x*x),0.127);
    var arch: f32 = min(0.321-hub,x-0.688);
    shell = fillet(shell,arch,0.021);
    var sill: f32 = max(max(x-0.921-0.098*sq(z-1.75),abs(y-0.139-0.018*sq(z-1.72))-0.022),abs(z-1.75)-0.729);
    shell = min(shell,sill+0.061*sq(1.0-x));

    // A crowned compound curve runs from the rear glass to the windscreen.
    var spine: f32 = z-1.62;
    var top: f32 = 0.982-0.108*r-0.148*x*x-0.162*spine*spine;
    var fastback: f32 = 0.526+(0.343+0.158*r)*(z-0.212)-0.109*x*x;
    var screen: f32 = 0.426+0.537*(2.98-z);
    var tumble: f32 = x+0.657*(y-0.508)+0.096*spine*spine-0.793;
    var canopy: f32 = fillet(y-top,y-min(fastback,screen),0.164);
    canopy = max(fillet(canopy,0.853*tumble,0.093),0.452-y);
    var tyre: f32 = fillet(hub-0.271,abs(x-0.833)-0.141,0.045);

    // The uprights rake backwards into a cambered aerofoil.
    var bladeZ: f32 = z-0.122-0.129*x*x;
    var wing: f32 = 1.0;
    if (r>0.36 && r<0.82) {
        var blade: f32 = max(abs(bladeZ)-0.088,abs(y-0.766-0.069*x*x+0.16*z)-0.018);
        wing = max(blade,x-0.992);
        var strut: f32 = max(abs(x-0.571)-0.02,max(abs(y-0.668)-0.103,abs(z+0.626*y-0.61)-0.049));
        var cap: f32 = max(abs(x-0.977)-0.015,max(abs(y-0.794+0.24*(z-0.24))-0.059,abs(z-0.239)-0.126));
        wing = min(wing,min(cap,strut));
    }
    if (r<0.36) {
        var lip: f32 = abs(y-0.642-0.038*x*x+0.361*(z-0.136))-0.016;
        wing = max(max(lip,abs(z-0.136-0.114*x*x)-0.087),x-0.896);
    }
    if (r>0.81) {
        var vane: f32 = abs(x-0.759+0.198*(y-0.621))-0.022;
        wing = max(max(vane,y-0.652-0.33*z),max(abs(z-0.405)-0.221,0.529-y));
    }
    var stalk: f32 = max(abs(z-2.082)-0.03,max(abs(x-0.818)-0.12,abs(y-0.656-0.41*(x-0.818))-0.018));
    var mirrorPos: vec3f = vec3f(x-0.991,y-0.718-0.103*(x-0.99),z-2.049);
    var mirror: f32 = (length(mirrorPos*vec3f(0.459,1.0,0.561))-0.047);
    wing = min(wing,min(mirror,stalk));
    return vec4f(shell,canopy,tyre,wing);
}
fn surfaceDist(p: vec3f, r: f32) -> f32 {
    var d: vec4f = coachwork(p,r);
    return min(min(d.x,d.y),min(d.z,d.w));
}
fn bodyNormal(p: vec3f, r: f32) -> vec3f {
    var e: vec2f = vec2f(0.004,-0.004);
    var n: vec3f = e.xyy*surfaceDist(p+e.xyy,r)+e.yyx*surfaceDist(p+e.yyx,r);
    n += e.yxy*surfaceDist(p+e.yxy,r)+e.xxx*surfaceDist(p+e.xxx,r);
    return n/max(0.0000001,length(n));
}
// Reflect long cyan rails, magenta shopfronts and overhead lights in the
// lacquer. Sweep the light sources past the car in road coordinates.
fn studio(p: vec3f, d: vec3f, pulse: f32) -> vec3f {
    var rim: vec3f = mix(vec3f(0.011,0.86,1.98),vec3f(2.39,0.008,0.462),smoothstep(-0.48,0.38,d.x));
    var stripe: f32 = d.y+0.126*d.z+0.092*p.y;
    var rail: f32 = 0.35*glow(stripe+0.087,0.056)+1.66*glow(stripe-0.224,0.031);
    var high: f32 = glow(d.y-0.73+0.18*d.x,0.051);
    var spec: f32 = glow(sin(5.26*d.z+1.45*p.z+2.55*p.x+1.42*pulse),0.23);
    var window: f32 = 0.044+0.086*spec+0.15*high;
    var sky: vec3f = mix(vec3f(0.001,0.003,0.01),vec3f(0.056,0.011,0.121),smoothstep(0.07,0.89,d.y));
    sky += vec3f(0.21,0.151,0.162)*glow(d.z-0.61,0.118)*sat(d.y);
    var strip: vec3f = vec3f(3.28,2.71,2.56)*high*spec*sq(sat(0.65+0.33*pulse));
    // Use the actual passing signs and gantries as a second reflection
    // lobe. Fold rear-facing rays onto the matching side of the avenue.
    var sampleUV: vec2f = vec2f(0.5,0.563)+vec2f(0.435*d.x,0.371*abs(d.y))+vec2f(0.027*p.x,0.017*p.z);
    var hit: vec2f = clamp(sampleUV,vec2f(0.012),vec2f(0.988))*uniforms.resolution;
    var lobe: vec2f = vec2f(0.0042,0.0031)*uniforms.resolution;
    var signs: vec3f = sampleScene(hit)*0.46;
    signs += (sampleScene(hit+lobe)+sampleScene(hit-lobe))*0.27;
    var top: f32 = smoothstep(-0.47,0.12,d.y);
    var railLight: vec3f = rim*(window+rail)*(0.14+0.61*abs(d.x));
    // Hard highlights travel along the clear coat as each streetlamp passes.
    var zenith: f32 = d.y-0.81+0.17*d.x+0.056*p.z;
    var beam: f32 = glow(zenith,0.024)*glow(d.z+0.32*p.x-0.61*pulse,0.25);
    var sodium: vec3f = vec3f(4.37,2.41,1.04)*beam*(0.42+0.58*sat(pulse+0.25));
    var city: vec3f = signs/(vec3f(1.0)+signs*0.27);
    return sky+railLight+strip+top*city*0.81+sodium;
}
fn wheelPaint(p: vec3f, n: vec3f, env: vec3f, a: f32) -> vec3f {
    var uv: vec2f = vec2f(abs(p.z-1.75)-1.09,p.y-0.271);
    var radius: f32 = length(uv);
    var band: f32 = abs(n.x);
    var angle: f32 = angleOf(uv);
    // Alternating swept spokes show through a polished rim. Average the
    // highlights at subpixel widths to keep distant wheels quiet.
    var phase: f32 = 7.0*angle+radius*8.3+6.2831853*37.0*fract(uniforms.time);
    var spoke: f32 = abs(abs(sin(phase))-0.31);
    var line: f32 = mix(ink(spoke-0.161,0.1+a*5.0),0.24,smoothstep(0.013,0.05,a));
    var side: vec3f = mix(vec3f(0.006,0.24,0.74),vec3f(0.75,0.012,0.137),step(0.0,p.x));
    var shine: f32 = 0.27+0.71*sq(0.51+0.49*sin(angle*2.0));
    var alloy: vec3f = vec3f(0.006,0.008,0.018)+side*0.049;
    alloy += vec3f(0.219,0.161,0.217)*line*shine;
    alloy += vec3f(1.05,0.091,0.021)*ink(length((uv-vec2f(0.107,0.0))*vec2f(2.0,0.84))-0.07,a)*(1.0-line);
    alloy += (side+vec3f(0.492,0.421,0.41))*shine*(glow(radius-0.181,0.005)+0.61*glow(radius-0.055,0.007));
    alloy += vec3f(0.471,0.217,0.059)*ink(radius-0.021,a);
    var tyreGroove: f32 = abs(fract((abs(p.x)-0.833)*16.0+0.5)-0.5);
    var tread: f32 = smoothstep(0.051,0.187,tyreGroove);
    // Resolve directional wet tread only on the nearest tyres.
    var tyreAngle: f32 = angleOf(vec2f(p.z-1.75-1.09*sign(p.z-1.75),p.y-0.271));
    var channel: f32 = sin(19.0*tyreAngle+31.0*abs(abs(p.x)-0.833)+6.2831853*49.0*fract(uniforms.time));
    var detail: f32 = 1.0-smoothstep(0.007,0.023,a);
    tread *= 1.0-0.78*detail*glow(channel,0.31);
    alloy += vec3f(0.73,0.79,1.0)*detail*glow(radius-0.067,0.004)*glow(sin(phase),0.34);
    var rubber: vec3f = (vec3f(0.006,0.006,0.011)+env*(0.026+0.019*sq(sin(98.0*p.x))))*(0.31+0.69*tread);
    rubber += side*0.066*glow(radius-0.22,0.007)*band;
    return mix(rubber,alloy,ink(radius-0.193,a)*smoothstep(0.48,0.97,band))*smoothstep(-0.05,0.196,p.y);
}
fn finishCar(p: vec3f, n: vec3f, rd: vec3f, a: f32, r: f32, pulse: f32) -> vec3f {
    var parts: vec4f = coachwork(p,r);
    var d: f32 = min(min(parts.x,parts.y),min(parts.z,parts.w));
    var v0: vec3f = reflect(rd, n);
    if (d==parts.z) { return wheelPaint(p,n,studio(p,v0,pulse),a); }
    var beads: vec3f = carRainBeads(p, n, a);
    var wetN: vec3f = normalize(n + vec3f(beads.x, 0.0, beads.y) * 0.42);
    var v: vec3f = reflect(rd, wetN);
    var env: vec3f = studio(p,v,pulse);
    var x: f32 = abs(p.x);
    var y: f32 = p.y;
    var z: f32 = p.z;
    var grazing: f32 = sq(1.0-sat(-dot(wetN,rd)));
    var tint: vec3f = paintLight(r);
    var base: vec3f = vec3f(0.247,0.0015,0.003);
    if (r<0.36) { base = vec3f(0.002,0.052,0.176); }
    if (r>0.81) { base = vec3f(0.092,0.043,0.202); }
    var light: f32 = 0.097+0.673*sat(wetN.y)+0.146*sq(wetN.x);
    // Separate the lacquer's sharp source from colour scattered in the paint.
    var fresnel: f32 = 0.047+0.953*grazing*grazing*sqrt(grazing);
    var metallic: f32 = 0.027+0.095*sq(wetN.y);
    var pigment: vec3f = base*(0.63+0.69*light);
    var coat: vec3f = pigment*(vec3f(light)+env*0.43)*(1.0-fresnel)+env*(fresnel+metallic);
    // Wet rain-bead micro-glints catching passing neon & overhead lights on drenched panels.
    coat += (vec3f(0.15, 0.17, 0.25) + env * 1.15) * beads.z * (0.48 + 0.62 * uniforms.rain);
    // Passing light sweeps down the two ridges of the engine cover.
    var ridge: f32 = x-0.489-0.171*z+0.16*sq(z);
    var fold: f32 = glow(ridge,0.018)*sat(n.y)*ink(z-1.042,a);
    coat += (vec3f(0.14,0.18,0.23)+env*0.58)*fold;
    var rimBand: f32 = glow(v.y-0.096*v.x+0.31-0.114*z,0.028);
    var rimTint: vec3f = mix(vec3f(0.12,0.7,1.0),vec3f(1.0,0.13,0.34),sat(0.5+v.x));
    coat += rimTint*rimBand*(0.073+0.36*grazing)*sat(y*3.1);
    coat += vec3f(0.026,0.047,0.097)*grazing;
    // Flakes under the clear coat follow the body, not the camera.
    var flakeUV: vec2f = vec2f(p.x+p.y*0.61,p.z-p.y*0.82)*132.0;
    var flake: f32 = hashCell(vec2i(floor(flakeUV)));
    var paintAA: f32 = 1.0-smoothstep(0.003,0.012,a);
    coat *= 1.0+0.39*(flake-0.5)*paintAA;
    coat += vec3f(0.63,0.42,0.56)*smoothstep(0.95,1.0,flake)*paintAA*sat(env.r+env.b);
    var stripe: f32 = abs(x-0.112);
    if (r>0.36 && r<0.82) {
        var tape: f32 = ink(stripe-0.052,a)+0.39*glow(stripe-0.071,0.006);
        coat += vec3f(0.199,0.146,0.186)*tape*sat(n.y);
    }
    if (d==parts.w) {
        var edge: f32 = glow(y+0.16*z-0.761-0.069*x*x,0.009);
        var trim: vec3f = vec3f(0.003,0.002,0.006)+0.24*env+0.043*base+tint*edge*0.164;
        if (z>1.86) {
            trim += tint*glow(y-0.716,0.008)*0.116;
        } else {
            trim += vec3f(1.9,0.017,0.066)*edge*ink(x-0.195,a);
        }
        return trim;
    }
    if (d==parts.y) {
        // The backlight rolls away from the centreline, leaving painted
        // buttresses at the base and a thin bright surround at the roof.
        var rear: f32 = fillet(x-0.58+0.092*z,max(z-1.23+0.22*x*x,0.382+0.41*x*x-z),0.127);
        var side: f32 = max(0.526-x,max(0.804+1.84*(y-0.591)-z,z-2.543+1.43*(y-0.55)));
        var quarter: f32 = fillet(side,max(0.619-y-0.04*(z-1.0),y-0.839+0.136*sq(z-1.62)),0.064);
        var windshield: f32 = fillet(1.93+0.29*x*x-z,x-0.592,0.112);
        var glass: f32 = min(min(rear,quarter),windshield);
        var louver: f32 = abs(fract(9.0*z+0.762*x*x)-0.5);
        var smoked: vec3f = vec3f(0.001,0.002,0.009)+env*(0.094+0.27*grazing);
        if (rear<0.0) {
            // The louvre edges stand away from a second, reflected light bar.
            var slat: f32 = ink(louver-0.29,0.08+2.5*a);
            var echo: f32 = glow(z-0.72+0.51*x*x-0.29*rd.y,0.022);
            smoked *= 0.09+0.63*slat;
            smoked += vec3f(0.56,0.004,0.026)*echo*slat;
            smoked += vec3f(0.26,0.34,0.48)*glow(louver-0.35,0.042)*glow(v.z+pulse*0.47,0.28);
            smoked += (vec3f(0.095,0.108,0.165)+0.105*tint)*glow(louver-0.294,0.052)*(0.78+0.19*pulse);
            smoked += (vec3f(0.24, 0.28, 0.38) + env * 0.55) * beads.z * slat * 0.55;
        }
        smoked *= 1.0-0.93*ink(abs(z-1.38+0.47*y)-0.039,a)*ink(quarter,a);
        coat = mix(coat,smoked,ink(glass,a));
        coat *= 1.0-0.89*glow(glass-0.017,0.007);
        coat += tint*0.151*glow(glass,0.006);
        return coat;
    }
    var wheel: f32 = length(vec2f(abs(z-1.75)-1.09,y-0.271));
    var line: f32 = y-0.409+0.029*z-0.043*sq(z-1.77);
    var scoop: f32 = fillet(max(1.03-z,z-1.664+0.533*(y-0.152)),max(0.174-y,line+0.009+0.273*(z-1.12)),0.077);
    var skirt: f32 = max(abs(z-1.783)-0.719,abs(y-0.155-0.018*sq(z-1.72))-0.004);
    var groove: f32 = fillet(abs(z-1.798+0.132*(y-0.42))-0.568,abs(y-0.349)-0.177,0.131);
    var flank: f32 = smoothstep(0.67,0.93,x);
    coat *= 1.0-flank*(0.892*glow(groove,0.006)+0.16*glow(line+0.057,0.022));
    var carbonIntake: vec3f = vec3f(0.003,0.002,0.009)+0.022*tint*sq(sin(y*78.0));
    var intake: f32 = ink(scoop,a)*flank;
    var vanes: f32 = abs(fract(23.0*(y+0.13*z))-0.5);
    carbonIntake += 0.15*env*glow(vanes-0.18,0.064)*(1.0-smoothstep(0.009,0.023,a));
    coat = mix(coat,carbonIntake,intake);
    coat += rimTint*flank*(0.28*glow(line-0.074,0.005)+0.18*glow(groove+0.009,0.004))*sat(n.y+0.29);
    coat += flank*tint*(0.114*glow(skirt,0.006)+0.097*glow(line,0.013)+0.062*glow(scoop,0.006));
    coat += flank*vec3f(0.22,0.13,0.261)*glow(wheel-0.332,0.006);
    var handle: f32 = box(vec2f(z-1.392,y-0.438),vec2f(0.095,0.009));
    coat += flank*vec3f(0.342,0.21,0.12)*ink(handle,a);
    if (z>2.42) {
        var lamp: f32 = fillet(abs(x-0.681)-0.108,abs(z-3.22+0.47*(x-0.71))-0.047,0.046);
        coat += vec3f(1.72,2.61,3.48)*ink(lamp,a)*sat(n.y);
        var slot: f32 = max(abs(z-2.93)-0.164,abs(x-0.43)-0.086);
        coat *= 1.0-0.84*ink(slot,a)*step(0.193,fract(z*16.0))*sat(n.y);
    }
    if (z<0.34) {
        var back: f32 = 1.0-smoothstep(0.187,0.336,z);
        var arc: f32 = y-0.456-0.121*x*x+0.038*sq(sq(x));
        var tail: f32 = box(vec2f(x,arc),vec2f(0.784,0.012+0.019*x))-0.051;
        if (r<0.36) { tail = box(vec2f(x,arc),vec2f(0.769,0.032))-0.053; }
        var diffuser: f32 = max(y-0.281-0.041*x,x-0.726+0.29*y);
        var fins: f32 = abs(fract((x-0.47*x*(y-0.139))*7.3)-0.5);
        var carbon: vec3f = vec3f(0.004,0.003,0.011)+tint*(0.003+0.046*glow(fins,0.061));
        var panel: vec3f = mix(coat,carbon,ink(diffuser,a));
        panel += vec3f(0.16,0.14,0.253)*glow(fins,0.061)*ink(diffuser,a);
        panel *= 1.0-0.85*glow(max(y-0.394,x-0.207+0.14*y),0.006);
        var lensGlass: vec3f = vec3f(0.004,0.0006,0.006)+env*(0.038+0.19*fresnel);
        var prism: f32 = sin(165.0*(x+0.36*arc));
        var flutes: f32 = (1.0-smoothstep(0.005,0.023,a))*sq(prism);
        lensGlass += vec3f(0.127,0.001,0.011)*flutes*glow(arc,0.052)*smoothstep(0.41,0.57,x);
        panel = mix(panel,lensGlass,ink(tail,a));
        panel += vec3f(0.29,0.16,0.23)*glow(tail-0.011,0.004)*smoothstep(-0.071,0.064,arc);
        panel += tint*(0.083*glow(diffuser,0.008)+0.079*glow(tail,0.008));
        var slot: f32 = box(vec2f(x-0.753,y-0.322),vec2f(0.08,0.041))-0.016;
        panel *= 1.0-0.93*ink(slot,a);
        panel += 0.054*tint*ink(slot,a)*sq(sin(94.0*y));
        var pipe: f32 = length(vec2f(x-0.558,y-0.227));
        panel = mix(panel,vec3f(0.002,0.003,0.006),ink(pipe-0.059,a));
        panel += vec3f(0.61,0.45,0.48)*glow(pipe-0.053,0.007)*(0.66+0.34*sin(54.0*y));
        var bore: f32 = ink(pipe-0.044,a);
        var hot: f32 = sq(sq(sat(pulse)));
        var nozzle: f32 = 0.42+0.58*sq(sin(127.0*y+57.0*x));
        panel += vec3f(0.027,0.21,1.21)*bore*hot*nozzle;
        panel += vec3f(0.76,1.43,2.24)*hot*glow(pipe,0.016);
        panel += vec3f(0.18,0.117,0.068)*glow(pipe-0.039,0.004);
        var plate: f32 = box(vec2f(x,y-0.343),vec2f(0.118,0.032));
        var stencil: f32 = smoothstep(-0.41,0.47,sin(149.0*p.x)*sin(53.0*p.x+0.89));
        var mark: f32 = stencil*ink(plate+0.011,a)*(1.0-smoothstep(0.009,0.021,a));
        panel += vec3f(0.117,0.178,0.221)*ink(plate,a)*(0.87-0.69*mark);
        panel += vec3f(0.171,0.189,0.238)*glow(plate,0.004);
        var diode: f32 = max(abs(arc)-0.009,x-0.811);
        var hook: f32 = abs(abs(arc)-0.031-0.051*(x-0.645))-0.009;
        diode = min(diode,fillet(hook,abs(x-0.663)-0.147,0.015));
        diode = min(diode,max(abs(x-0.809)-0.006,abs(arc)-0.039));
        if (r<0.36) {
            var pair: f32 = abs(abs(x-0.654)-0.104);
            diode = abs(length(vec2f(pair,arc))-0.059)-0.013;
        }
        if (r>0.81) {
            var blade: f32 = abs(fract((x+0.516*y)*10.0)-0.5);
            diode = max(max(abs(x-0.648)-0.177,abs(arc)-0.058),0.091*(blade-0.205));
        }
        var lit: f32 = 0.143+0.857*smoothstep(0.214,0.56,x);
        var red: vec3f = mix(vec3f(3.98,0.006,0.035),vec3f(4.61,0.018,0.204),r);
        var lamp: f32 = ink(diode,a);
        var slatBar: f32 = mix(1.0, 0.68 + 0.32 * smoothstep(-0.25, 0.45, sin(arc * 240.0)), 1.0 - smoothstep(0.006, 0.022, a));
        var emitter: f32 = (0.63+0.37*flutes)*sat(1.1-0.33*pulse)*slatBar;
        panel += lit*red*(0.55*glow(diode,0.008)+0.056*glow(diode,0.049));
        panel += vec3f(4.85,0.39,0.089)*lit*lamp*emitter;
        panel += vec3f(0.86,0.12,0.045)*lit*glow(diode+0.007,0.003)*emitter;
        // Warm crimson tail-bar spill reflected onto the wet diffuser and rear bumper valance.
        panel += vec3f(0.68,0.018,0.032)*lit*glow(arc+0.14,0.11)*(0.25+0.75*uniforms.rain)*sat(1.0-ink(tail,a));
        coat = mix(coat,panel,back);
    }
    return coat*(0.43+0.57*smoothstep(0.04,0.219,y));
}
// Start a ray at the tail plane and clip it to the car. A second eye
// below the tarmac resolves the underside and wheel contacts in puddles.
// Paint in rgb, coverage in alpha.
fn marchCoupe(origin: vec3f, ray: vec3f, start: f32, stop: f32, a: f32, r: f32, pulse: f32, gloss: f32) -> vec4f {
    if (start>stop) { return vec4f(0.0); }
    var invLength: f32 = inverseSqrt(dot(ray,ray));
    var at: f32 = start;
    var closest: f32 = 12.0;
    var best: f32 = at;
    var width: f32 = clamp(a*0.74,0.002,0.039);
    for (var j: i32 = 0; j<34; j++) {
        var h: f32 = surfaceDist(origin+ray*at,r);
        if (h<closest) {
            best = at;
            closest = h;
        }
        if (h<min(0.0018,width*0.41)) { break; }
        at += max(0.003,0.82*h)*invLength;
        if (at>stop) { break; }
    }
    if (closest>width+0.002) { return vec4f(0.0); }
    var pos: vec3f = origin+best*ray;
    var normal: vec3f = bodyNormal(pos,r);
    var coverage: f32 = 1.0-smoothstep(0.0018,width+0.002,closest);
    var paint: vec3f = finishCar(pos,normal,ray*invLength,min(0.051,a),r,pulse);
    return vec4f(paint*gloss,coverage);
}

fn clipSpan(origin: vec3f, ray: vec3f) -> vec2f {
    var inv: vec3f = mix(vec3f(-1.0),vec3f(1.0),step(vec3f(0.0),ray))/max(abs(ray),vec3f(0.000001));
    var lo: vec3f = (vec3f(-1.121,-0.024,0.0)-origin)*inv;
    var hi: vec3f = (vec3f(1.121,1.026,3.57)-origin)*inv;
    var entryT: vec3f = min(lo,hi);
    var exitT: vec3f = max(lo,hi);
    var firstT: f32 = max(0.0,max(max(entryT.x,entryT.y),entryT.z));
    var lastT: f32 = min(min(exitT.x,exitT.y),exitT.z);
    return vec2f(firstT,lastT);
}

fn tailSpan(origin: vec3f, ray: vec3f) -> vec2f {
    var inv: vec2f = mix(vec2f(-1.0),vec2f(1.0),step(vec2f(0.0),ray.xy))/max(abs(ray.xy),vec2f(0.00001));
    var nearPlane: vec2f = (vec2f(-1.121,-0.024)-origin.xy)*inv;
    var farPlane: vec2f = (vec2f(1.121,1.026)-origin.xy)*inv;
    var enter: vec2f = min(nearPlane,farPlane);
    var leave: vec2f = max(nearPlane,farPlane);
    var start: f32 = max(0.0,max(enter.x,enter.y));
    var stop: f32 = min(3.57,min(leave.x,leave.y));
    return vec2f(start,stop);
}
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.2831853*fract(uniforms.time);
    var turn: f32 = bend(t);
    var camera: f32 = avenue(t);
    var look: f32 = sight(t);
    var p: vec2f = spin(view(pixel),bank(t))-vec2f(0.0,horizon());
    var rayX: f32 = p.x+look;
    // Express a sightline in the banked road frame. The two axial
    // charts share the same facade addresses at the side windows.
    var shift: vec3f = vec3f(0.0);
    var streetRay: vec3f = vec3f(rayX,p.y,1.0);
    var heading: f32 = 1.0;
    var axial: f32 = 1.0;
    if (rigChanged()) {
        var rightAxis: vec3f = vec3f(1.0,0.0,0.0);
        var upAxis: vec3f = vec3f(0.0,1.0,0.0);
        var aheadAxis: vec3f = vec3f(0.0,0.0,1.0);
        shift = rigOrigin(shift,rightAxis,upAxis,aheadAxis,0.36);
        camera += shift.x;
        var filmUV: vec2f = spin(view(pixel)*rigFov(),bank(t));
        streetRay = rigDirection(vec3f(filmUV.x+look,filmUV.y-horizon(),1.0),rightAxis,upAxis,aheadAxis);
        if (streetRay.z<0.0) { heading = -1.0; }
        axial = max(0.0001,abs(streetRay.z));
        rayX = streetRay.x/axial;
        p = vec2f(rayX-look,streetRay.y/axial);
    }
    var m: f32 = mile()+shift.z;
    var aa: f32 = scaleView();
    if (rigChanged()) { aa *= rigFov()/axial; }
    var coverage: f32 = max(rigCoverage(),smoothstep(0.0,0.037,length(shift)));
    var c: vec3f = textureLoad(sceneTex,vec2i(pixel),0).rgb;
    var z: f32 = (0.3+shift.y)/max(-p.y,0.0005);
    var x: f32 = (rayX-centre(z,turn))*z+camera;
    var a: f32 = aa*z;
    var asphalt: vec2f = vec2f(x,heading*z+m);
    var wet: f32 = aggregate(asphalt*vec2f(32.0,9.0),162.0);
    var seam: f32 = abs(x)-0.91;
    var slope: f32 = 0.0;
    if (p.y<0.0) {
        var n: f32 = aggregate(asphalt*vec2f(13.0,39.0),702.0);
        slope = n-0.5;
        // Deep puddles still the short capillary waves while catching concentric
        // raindrop impact rings and sharp reflections of the skyline.
        var pool: f32 = smoothstep(0.32,0.72,aggregate(asphalt*vec2f(7.0,4.0),360.0)+0.29*(wet-0.5));
        var filmDepth: f32 = pool*uniforms.rain;
        var rip: vec3f = rainRipples(asphalt, fract(uniforms.time), a);
        var ripple: vec2f = vec2f((wet-0.5)*0.021,0.168*(n-0.5))*(1.0-0.82*filmDepth);
        ripple += rip.xy * (0.019 * filmDepth);
        var hit: vec2f = pixel+spin(vec2f(ripple.x,-2.0*p.y+ripple.y*sat(-9.0*p.y)),-bank(t))/aa;
        var inFrame: f32 = 1.0;
        if (rigChanged()) {
            var echoRay: vec3f = vec3f(streetRay.x,-streetRay.y,-streetRay.z);
            echoRay += vec3f(ripple.x,ripple.y*sat(-9.0*p.y),0.0);
            var film: vec3f = viewMatrix[0].xyz*echoRay.x+viewMatrix[1].xyz*echoRay.y+viewMatrix[2].xyz*echoRay.z;
            var chart: vec2f = film.xy/max(0.01,-film.z)+vec2f(-look,horizon());
            hit = 0.5*uniforms.resolution+spin(chart,-bank(t))/(rigFov()*scaleView());
            var margin: vec2f = min(hit/uniforms.resolution,vec2f(1.0)-hit/uniforms.resolution);
            inFrame = mix(1.0,smoothstep(0.0,0.032,min(margin.x,margin.y))*smoothstep(0.0,0.04,-film.z),rigCoverage());
            hit = clamp(hit,-uniforms.resolution,2.0*uniforms.resolution);
        }
        var reflection: vec3f = 0.51*sampleScene(hit);
        var spread: f32 = 0.011*sat(-p.y*6.0)/aa;
        reflection += 0.245*(sampleScene(hit+vec2f(0.0,spread))+sampleScene(hit-vec2f(0.0,spread)));
        if (inFrame<1.0) {
            // Use the lacquer's environment lobe for reflected rays
            // outside the image instead of extending the viewport edge.
            var echoDir: vec3f = normalize(vec3f(streetRay.x+ripple.x,-streetRay.y+ripple.y*sat(-9.0*p.y),streetRay.z));
            var environment: vec3f = studio(vec3f(0.5+0.5*sin(3.14159265*x),0.0,0.5-0.5*cos(3.14159265*asphalt.y)),echoDir,cos(3.14159265*asphalt.y));
            reflection = mix(environment,reflection,inFrame);
        }
        var tracks: f32 = glow(abs(abs(fract(x*1.65+0.5)-0.5)-0.202),0.071);
        // Break the bright solar path into rippled patches of clear water with darker wet tarmac grain.
        var coat: f32 = (0.064+0.48*wet+0.15*tracks)*(0.22+0.84*uniforms.rain);
        var breakUp: f32 = aggregate(asphalt*vec2f(66.0,102.0),1836.0);
        var rim: f32 = 4.0*pool*(1.0-pool);
        var glint: f32 = smoothstep(0.70,0.96,breakUp)*(1.0-smoothstep(0.0028,0.0095,a));
        coat *= (0.24+0.78*breakUp)*(0.66+1.26*filmDepth)+glint*(0.32+0.72*rim);
        coat *= 0.78+0.45*sq(sat(1.0+p.y));
        var road: vec3f = vec3f(0.002,0.002,0.009)+reflection*coat;
        // Neon-lit concentric raindrop ripple crests shimmering on slick puddles.
        var ripLight: vec3f = reflection * 1.26 + signHue(0.46 + 0.5 * sign(x)) * 0.073;
        road += ripLight * rip.z * (sq(filmDepth)) * (0.45 + 0.55 * uniforms.neon) * 0.32;
        var d: f32 = abs(abs(x)-0.31);
        var dash: f32 = ink(d-0.016,a)*ink(abs(fract((heading*z+m)*0.5)-0.5)-0.2,a);
        var railLine: f32 = abs(abs(x)-0.726);
        var railPair: f32 = min(railLine,abs(railLine-0.028));
        var railColor: vec3f = signHue(0.46+0.5*sign(x));
        var cadence: f32 = 0.5+0.5*cos((heading*z+m)*6.2831853);
        var shine: f32 = (0.42+0.79*uniforms.neon)*(0.41+wet);
        road += railColor*shine*(0.094*glow(railPair,0.062)+0.41*ink(railPair-0.004,a));
        var along: f32 = min(abs(fract(2.0*x)-0.5),abs(fract((heading*z+m)*2.0)-0.5));
        var grid: f32 = glow(along,0.012+0.27*a);
        road += mix(vec3f(0.086,0.002,0.256),vec3f(0.211,0.002,0.088),cadence)*grid*shine*(1.0-smoothstep(2.2,6.6,z));
        road += vec3f(0.048,0.294,0.61)*(dash+ink(abs(seam+0.059)-0.008,a))*(0.17+wet);
        road += vec3f(0.63,0.068,0.229)*glow(x,0.42)*wet*sq(sat(z*0.153))*uniforms.neon;
        // Wet rumble strips and a start line anchored beneath the timing gate.
        var kerb: f32 = ink(abs(abs(x)-0.774)-0.054,a);
        var block: f32 = smoothstep(-a*15.0,a*15.0,sin(12.56637*(heading*z+m)));
        var strips: vec3f = mix(vec3f(0.71,0.007,0.059),vec3f(0.61,0.63,0.82),block);
        road = mix(road,strips*(0.28+0.54*wet)+reflection*0.107,kerb*0.82);
        var line: f32 = 90.0*(fract((heading*z+m)/90.0+0.5)-0.5);
        var square: f32 = floor(x*12.0)+floor(line*12.0);
        var check: f32 = step(0.5,fract(0.5*square));
        var stripe: f32 = ink(abs(line)-0.166,1.4*a)*ink(abs(x)-0.713,a);
        road = mix(road,vec3f(0.72,0.79,1.0)*check*(0.49+0.39*wet)+0.19*reflection,stripe*0.74);
        var onTrack: f32 = ink(abs(x)-0.916,a)*(1.0-smoothstep(14.0,32.0,z));
        if (rigChanged()) {
            // A wet service walk fills the space from the crash rail to
            // the shops. It meets the facade at the same ground depth.
            var curb: f32 = abs(x)-0.916;
            var edgeLight: vec3f = signHue(0.5+0.4*sign(x));
            var slab: vec2f = abs(fract(asphalt*vec2f(13.0,4.0))-vec2f(0.5));
            var drain: f32 = ink(abs(curb-0.073)-0.027,a)*ink(slab.y-0.26,4.0*a);
            var walk: vec3f = vec3f(0.019,0.013,0.046)*(0.5+wet)+reflection*(0.034+0.155*pool);
            walk *= 1.0-0.34*smoothstep(0.41,0.49,max(slab.x,slab.y));
            walk += edgeLight*(0.58*glow(curb,0.085)+0.068*glow(curb-0.264,0.019))*(0.37+wet);
            walk *= 1.0-0.78*drain;
            var clearance: f32 = ink(curb-0.344,a*1.1);
            if (abs(camera)>1.26) {
                var firstWall: f32 = 96.0;
                for (var row: i32 = 0; row<3; row++) {
                    var facade: f32 = 1.26+0.52*f32(row);
                    firstWall = min(firstWall,min(intercept(rayX,facade-camera,turn),intercept(rayX,-facade-camera,turn)));
                }
                clearance = ink(z-firstWall,max(0.001,a*1.1));
                onTrack *= clearance;
            }
            c = mix(c,walk,coverage*clearance*(1.0-smoothstep(14.0,32.0,z)));
        }
        c = mix(c,road,onTrack);
    }
    var leftZ: f32 = intercept(rayX,-0.91-camera,turn);
    var rightZ: f32 = intercept(rayX,0.91-camera,turn);
    var vz: f32 = min(leftZ,rightZ);
    var side: f32 = 2.0*step(rightZ,leftZ)-1.0;
    var wall: vec2f = vec2f(heading*vz+m,p.y*vz+shift.y);
    var d: f32 = wall.y+0.167;
    var sideFade: f32 = 1.0-smoothstep(12.0,28.0,vz);
    var barrier: f32 = ink(d,aa*vz)*ink(-wall.y-0.30,aa*vz);
    if (barrier>0.0 && vz<28.0) {
        var carbon: vec3f = vec3f(0.006,0.002,0.018)+vec3f(0.023,0.012,0.058)*aggregate(wall.yx*vec2f(58.0,10.0),180.0);
        carbon += vec3f(1.49,0.175,0.184)*ink(box(vec2f(fract(wall.x)-0.5,d+0.036),vec2f(0.078,0.009)),vz*aa);
        var runner: f32 = abs(fract(1.5*wall.x+abs(d+0.087)*6.7)-0.5);
        carbon += signHue(0.5+0.4*side)*ink(runner-0.094,3.0*vz*aa)*ink(abs(d+0.087)-0.026,vz*aa)*0.34;
        c = mix(c,carbon,barrier*sideFade);
    }
    c += signHue(0.5+0.4*side)*(0.98*glow(d,0.004)+0.099*glow(d,0.037)+0.38*glow(d+0.012,0.0024))*sideFade;
    // The outside cars trade places on independent clocks. They leave room
    // at the apex and tuck back towards the racing line on the straight.
    var hero: f32 = 0.638+0.63*uniforms.traffic+0.059*cos(4.0*t+0.72)-0.036*sq(sat(sin(t-0.35)));
    var leftGap: f32 = leftRacer(t);
    var rightGap: f32 = rightRacer(t);
    // Break depth ties in a stable order, even when scrubbing a pass.
    var centreRank: f32 = 3.0+step(hero,leftGap)+step(hero,rightGap);
    var leftRank: f32 = 4.0-step(hero,leftGap)+step(leftGap,rightGap);
    var contact: f32 = (0.276-0.3)/0.185;
    for (var j: i32 = 0; j<6; j++) {
        var k: f32 = f32(j);
        if (heading<0.0) { k = 5.0-k; }
        var depth: f32 = 12.8-3.13*k+0.85*sin(t*2.0+2.1*k);
        var lane: f32 = 0.49*sin(2.0*t+2.73*k);
        var r: f32 = rnd(4.0+k);
        var steering: f32 = 0.09*cos(2.0*t+2.73*k);
        if (k>=3.0) {
            var sideCar: f32 = 1.0;
            depth = rightGap;
            if (k==leftRank) {
                sideCar = -1.0;
                depth = leftGap;
            }
            var merge: f32 = smoothstep(2.68,4.68,depth);
            lane = sideCar*(0.614-0.341*merge)+0.031*sin(5.0*t+sideCar);
            steering = 0.134*cos(3.0*t+sideCar);
            r = 0.606+0.312*sideCar;
            if (k==centreRank) {
                depth = hero;
                lane = racingLine(t);
                steering = 0.86*(racingLine(t+0.068)-racingLine(t-0.068))+0.111*turn;
                r = 0.637;
            }
        }
        var tail: f32 = depth;
        var curve: f32 = centre(tail,turn);
        var tangent: f32 = curve*(1.0+3.2/(3.2+tail))+0.72*steering;
        depth -= shift.z;
        // Clip the entire car as its tail crosses the eye. Overlap the
        // two projections, keeping the wheel and ground passes shared.
        var axleDepth: f32 = depth*heading;
        if (axleDepth< -0.86 || axleDepth>15.5) { continue; }
        var nearCar: f32 = 0.0;
        if (rigChanged()) {
            nearCar = 1.0-smoothstep(0.2,0.39,depth);
            // Only the clipped ray can reach the roof above the rear
            // projection or the far flank when travelling off the road.
            nearCar = max(nearCar,smoothstep(0.025,0.12,max(abs(shift.y),abs(shift.x))));
            if (heading<0.0) { nearCar = 1.0; }
        }
        var alpha: f32 = 1.0-smoothstep(11.0,15.5,axleDepth);
        var q: vec2f = vec2f(rayX*axleDepth+camera-lane-curve*tail,p.y*axleDepth+0.276+shift.y)/0.185;
        var slip: f32 = 0.0;
        var lens: vec2f = vec2f(0.0);
        var shrink: f32 = 0.0;
        var extension: f32 = 0.0;
        if (nearCar<1.0) {
            var axis: f32 = centre(depth,turn);
            if (shift.z!=0.0) { axis = curve*tail/depth; }
            q = vec2f((rayX-axis)*depth+camera-lane,p.y*depth+0.276+shift.y)/0.185;
            slip = axis*3.2/(3.2+depth)+(camera-lane)/depth+0.72*steering;
            if (shift.z!=0.0) { slip = tangent-axis+(camera-lane)/depth; }
            shrink = depth/(depth+0.654);
            lens = vec2f(slip,0.185/depth);
            extension = 3.52*abs(slip)*shrink;
        }
        // A descending ray can hit the roof before it reaches the tail plane.
        var roofReach: f32 = 0.0;
        if (rigChanged()) { roofReach = 3.57*max(0.0,-p.y); }
        if (nearCar==0.0 && (abs(q.x)>3.46 || q.y>1.74+roofReach || alpha<0.0001)) { continue; }
        var approachLight: f32 = cos(3.14159265*(m+depth));
        var pixelWidth: f32 = aa*abs(depth)/0.185;
        var origin: vec3f = vec3f(camera-lane-curve*tail+depth*tangent,0.3+shift.y,-depth)/0.185;
        var sightline: vec3f = streetRay;
        sightline.x -= tangent*streetRay.z;
        var carAA: f32 = 0.0;
        if (nearCar>0.0) { carAA = scaleView()*rigFov()*max(0.12,length(origin-vec3f(0.0,0.47,1.77))); }
        var below: f32 = contact-q.y;
        var rx: f32 = abs(q.x);
        var mirrors: bool = nearCar>0.0 && streetRay.y<0.0 && origin.y>0.0;
        var echoes: bool = nearCar<1.0 && below> -1.622*(1.0-shrink) && below<1.29 && rx<1.27+extension;
        var shows: bool = nearCar<1.0 && below<0.15 && rx<1.23+extension && q.y<1.0+roofReach;
        var mirrored: vec2f = q;
        var blur: f32 = 0.0;
        var clarity: f32 = 0.0;
        var echo: f32 = 0.0;
        if (echoes) {
            // A virtual car below the road shares the original wheel contacts.
            // Long ripples bend the reflected body, shorter waves split its lights.
            var distanceFade: f32 = smoothstep(0.0,0.86,max(below,0.47*extension*smoothstep(0.87,1.41,rx)));
            var puddle: f32 = smoothstep(0.1,0.76,wet);
            var jitter: f32 = (0.73+0.55*uniforms.rain)*(0.39+0.99*(1.0-puddle))*distanceFade;
            var rippleY: f32 = aggregate(asphalt*vec2f(24.0,84.0),1512.0)-0.5;
            var corrugation: vec2f = vec2f(0.071*(wet-0.5)+0.033*rippleY,0.177*slope+0.12*rippleY);
            mirrored = vec2f(q.x,contact+below)+jitter*corrugation;
            blur = pixelWidth+distanceFade*(0.008+0.031*(1.0-puddle));
            var fresnel: f32 = 0.42+0.14*sat((depth-1.0)*0.39)+0.42*puddle;
            clarity = (0.71+0.29*uniforms.rain)*fresnel*(1.0-0.31*distanceFade);
            var fade: f32 = ink(rx-1.16-extension,0.109)*ink(below-1.04,0.25);
            var layer: f32 = (0.52+0.35*puddle+0.116*uniforms.rain)*(1.0-0.27*smoothstep(0.89,1.32,rx));
            echo = alpha*layer*fade;
        }
        // Integrate the bright filaments and the thin aerofoil in car
        // space. A single wide footprint suffices for distant traffic.
        var offset: vec2f = vec2f(0.241,0.269)*pixelWidth*(1.0-smoothstep(4.1,5.4,depth));
        // The road and the air each show the car, by the projection of its tail
        // and by the clipped ray. One search and one paint serve all five views.
        // Direct3D would write out a loop whose length it knows.
        var echoCar: vec4f = vec4f(0.0);
        var leftBody: vec4f = vec4f(0.0);
        var rightBody: vec4f = vec4f(0.0);
        var mirrorCar: vec4f = vec4f(0.0);
        var closeBody: vec4f = vec4f(0.0);
        for (var view: i32 = select(0,1,uniforms.resolution.x<0.0); view<5; view++) {
            if (view==0 && !echoes) { continue; }
            if (view==1 && !shows) { continue; }
            if (view==2 && (!shows || depth>=5.4)) { continue; }
            if (view==3 && !mirrors) { continue; }
            if (view==4 && nearCar<=0.0) { continue; }
            var begin: vec3f = origin;
            var along: vec3f = sightline;
            var width: f32 = carAA;
            var gloss: f32 = 1.0;
            var span: vec2f = vec2f(0.0);
            if (view<3) {
                var at: vec2f = mirrored;
                var rise: f32 = -(1.62162+shift.y/0.185);
                width = blur;
                gloss = clarity;
                if (view>0) {
                    at = q-offset;
                    if (view==2) { at = q+offset; }
                    rise = 1.62162+shift.y/0.185;
                    width = pixelWidth;
                    gloss = 1.0;
                }
                begin = vec3f(at.x,at.y+0.12973,0.0);
                along = vec3f(at.x*lens.y-lens.x,(begin.y-rise)*lens.y,1.0);
                span = tailSpan(begin,along);
            } else {
                if (view==3) {
                    begin = origin*vec3f(1.0,-1.0,1.0);
                    along = sightline*vec3f(1.0,-1.0,1.0);
                    along.y += 0.021*slope;
                    width = carAA+0.008;
                    gloss = 0.42+0.42*wet;
                }
                span = clipSpan(begin,along);
            }
            var car: vec4f = marchCoupe(begin,along,span.x,span.y,width,r,approachLight,gloss);
            if (view==0) { echoCar = car; }
            if (view==1) { leftBody = car; }
            if (view==2) { rightBody = car; }
            if (view==3) { mirrorCar = car; }
            if (view==4) { closeBody = car; }
        }
        var mirror: vec3f = c;
        if (mirrors) { mirror = mix(c,mix(c,mirrorCar.rgb,mirrorCar.a),alpha*(0.52+0.35*wet+0.116*uniforms.rain)); }
        if (echoes) { c = mix(c,mix(c,echoCar.rgb,echoCar.a),echo); }
        if (nearCar>0.0) { c = mix(c,mirror,nearCar); }
        if (axleDepth>0.0 && below>0.0) {
            var streak: f32 = smoothstep(0.0,0.12,below)*glow(rx-0.654+0.088*slope,0.17+0.106*wet)*exp(-0.78*below);
            c += vec3f(1.72,0.002,0.264)*streak*sq(wet)*alpha*(0.12+0.29*uniforms.rain);
        }
        // The wakes expand behind each wheel and pick up the colour of the
        // underbody. Streaks narrow back to the contact patch at their source.
        if (axleDepth>0.0 && below>0.0 && below<1.68 && axleDepth<5.5) {
            var wake: f32 = below/(1.622+below);
            var offset: f32 = ((lane-camera)/0.185-2.1*steering)*wake;
            var tread: f32 = abs(q.x*(1.0-wake)-offset);
            var plume: f32 = glow(tread-0.812,0.096+0.27*wake)*exp(-2.46*below);
            var flick: f32 = noise2(vec2f(tread*41.0,below*4.0-0.4*sin(13.0*t)+r*21.0)+0.73*unit(t*7.0));
            var sprayLight: vec3f = mix(vec3f(0.46,0.34,0.58),paintLight(r),0.32) + vec3f(0.38,0.08,0.16)*exp(-3.4*below);
            var fan: f32 = plume*sq(flick)*(0.32+1.18*uniforms.rain);
            var pop: f32 = sq(sq(sat(0.46+0.53*cos(4.0*t+0.72))));
            var thrust: f32 = glow(tread-0.568,0.042+0.12*below)*glow(below-0.113,0.206);
            c += alpha*(sprayLight*fan+vec3f(0.05,0.414,1.63)*thrust*pop*1.36)*(1.0-smoothstep(0.9,1.68,below));
        }
        // Intersect the ground ray in vehicle coordinates. The shadow and
        // tyre contacts stay under the actual axles through a passing manoeuvre.
        var roadZ: f32 = (heading*z-depth)/0.185;
        if (roadZ> -1.71 && roadZ<4.63) {
            var roadX: f32 = abs(q.x+roadZ*(q.x*lens.y-slip));
            if (nearCar>0.0) { roadX = abs((rayX*z+camera-lane-curve*tail)/0.185-roadZ*tangent); }
            var atAxle: f32 = abs(roadZ-1.75)-1.09;
            var treadMark: f32 = box(vec2f(roadX-0.833,atAxle),vec2f(0.128,0.069));
            var shade: f32 = box(vec2f(roadX,roadZ-1.75),vec2f(0.848,1.527))-0.109;
            var contactAO: f32 = ink(treadMark-0.027,0.19);
            var shadow: f32 = 0.81*ink(shade,0.427)+0.176*ink(shade,0.128);
            c *= 1.0-alpha*max(0.97*contactAO,shadow);
            var neonPool: f32 = glow(shade-0.036,0.136)*ink(roadX-1.16,0.22);
            neonPool += 0.58*glow(roadZ+0.041,0.25)*glow(roadX,0.56);
            c += paintLight(r)*alpha*(0.143+0.054*approachLight)*neonPool*(0.46+wet)*(1.0-contactAO);
        }
        var rearScale: f32 = abs(depth)/max(0.061,abs(depth+0.1221));
        var tyreX: f32 = abs(q.x-0.66*slip*rearScale)/max(rearScale,0.0001);
        var tyreY: f32 = below+(1.62162+shift.y/0.185)*(1.0-rearScale);
        if (nearCar>0.0) {
            tyreX = abs(q.x+0.66*(heading*rayX-tangent));
            tyreY = -(origin.y+p.y*heading*(depth+0.1221)/0.185)*max(rearScale,0.76);
        }
        var spray: f32 = glow(tyreX-1.01,0.12+0.12*wet)*glow(tyreY,0.182)*smoothstep(0.03,0.15,heading*(depth+0.1221));
        c += alpha*uniforms.rain*spray*vec3f(0.15,0.061,0.23)*sq(0.31+wet);
        var baseCar: vec3f = c;
        if (shows) {
            var body: vec3f = mix(c,leftBody.rgb,leftBody.a);
            if (depth<5.4) { body = 0.5*(body+mix(c,rightBody.rgb,rightBody.a)); }
            c = mix(c,body,alpha);
        }
        if (nearCar>0.0) { c = mix(c,mix(baseCar,closeBody.rgb,closeBody.a),alpha*nearCar); }
        // Lift turbulent rooster-tail spray and crisp flying droplets off the rear tyres.
        if (axleDepth<6.1 && tyreY> -0.58 && below<1.55 && rx<2.85) {
            var mist: f32 = 0.0;
            var flecks: f32 = 0.0;
            var sparks: f32 = 0.0;
            for (var layer: i32 = 0; layer<5; layer++) {
                var age: f32 = (f32(layer)+0.42)*0.20;
                var backZ: f32 = 0.68-3.55*age;
                var scale: f32 = 1.0+backZ*lens.y;
                if (heading*(depth+0.185*backZ)<0.26*max(axleDepth,0.0)) { continue; }
                var outX: f32 = q.x*scale-slip*backZ;
                var up: f32 = (1.62162+shift.y/0.185)+(q.y-contact-(1.62162+shift.y/0.185))*scale;
                if (nearCar>0.0) {
                    outX = q.x+backZ*(heading*rayX-tangent);
                    up = q.y-contact+backZ*heading*p.y;
                }
                var drop: vec2f = vec2f(abs(outX)-0.82-0.38*age,up-0.82*age*(1.0-0.72*age));
                var radius: vec2f = vec2f(0.085+0.36*age,0.062+0.23*age);
                var weight: f32 = exp(-dot(drop/radius,drop/radius))*smoothstep(-0.024,0.072,up);
                var field: vec2f = vec2f(outX,up)+age*vec2f(7.23,2.89)+0.094*unit(11.0*t+27.0*age);
                var plume: f32 = noise2(field*vec2f(9.7,16.5));
                var billow: f32 = noise2(field*vec2f(21.0,29.0)+vec2f(plume*1.4));
                mist += weight*sq(0.62*plume+0.38*billow)*(1.0-age*0.48);
                var grains: f32 = noise2(field*vec2f(64.0,44.0));
                var fine: f32 = noise2(field*vec2f(108.0,74.0)+vec2f(13.0*age));
                flecks += weight*smoothstep(0.74,0.97,grains)*(1.0-age*0.35);
                sparks += weight*smoothstep(0.84,0.99,fine)*(1.0-age*0.25);
            }
            var fade: f32 = smoothstep(-0.58,-0.28,tyreY)*(1.0-smoothstep(0.88,1.55,below));
            fade *= (1.0-smoothstep(4.0,6.1,axleDepth))*(1.0-smoothstep(2.28,2.85,rx));
            var sideNeon: vec3f = mix(vec3f(0.28,0.68,1.08),vec3f(1.18,0.22,0.44),sat(0.48+0.51*q.x));
            var tailWash: f32 = exp(-1.8*max(0.0, below+0.15))*glow(rx-0.68,0.45);
            var mistTint: vec3f = mix(sideNeon, vec3f(1.05,0.82,0.88), 0.42) + vec3f(0.95,0.12,0.16)*tailWash;
            var dropTint: vec3f = mix(vec3f(1.18,1.08,1.22), sideNeon, 0.35) + vec3f(1.25,0.18,0.22)*tailWash;
            var closeDrops: f32 = 1.0-smoothstep(0.008,0.025,pixelWidth);
            c += fade*alpha*uniforms.rain*(mistTint*0.89*mist + dropTint*(1.03*flecks + 0.73*sparks)*closeDrops);
        }
    }
    return vec4f(c,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
