// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    milkyway: f32,
    stars: f32,
    airglow: f32,
    ripples: f32,
    moonlight: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var peakTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
fn sat(v: f32) -> f32 { return clamp(v,0.0,1.0); }
fn sq(v: f32) -> f32 { return v*v; }
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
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

// The survey is 64 units wide. Past each edge the desert goes on as the
// mirror image of the survey, which meets it at the same height.
const EDGE: f32 = 31.93;
fn fold(x: f32) -> f32 {
    var u: f32 = wrapMod(x+EDGE,4.0*EDGE);
    return min(u,4.0*EDGE-u)-EDGE;
}

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm4Clean(coord: vec2f) -> f32 {
    var p: vec2f = coord;
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2f(p.x * 1.624 - p.y * 1.218, p.x * 1.218 + p.y * 1.624) + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn crest(z: f32) -> f32 {
    var a: f32 = z*(TAU/32.0);
    return -1.743*sin(2.0*a+0.107)-0.471*cos(a-0.21)-0.39*sin(3.0*a+0.257);
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
fn cutPatch(h: vec4f, uv: vec2f, vel: vec2f, height: f32, dy: f32, span: f32) -> f32 {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    var sl: vec2f = h.yz-vec2f(h.x);
    var twist: f32 = h.x-h.y-h.z+h.w;
    var c: f32 = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    var m: f32 = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    var q: f32 = -twist*vel.x*vel.y;
    var disc: f32 = m*m-4.0*q*c;
    if (disc>=0.0) {
        var denom: f32 = sqrt(disc)-m;
        if (denom>0.0000001) {
            var root: f32 = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

fn channelAt(at: vec2f) -> vec4f {
    var p: vec2f = at;
    if (abs(p.x)>EDGE && rigChanged()) { p.x = fold(p.x); }
    var grid: vec2f = vec2f(clamp(p.x*8.0+255.5,0.001,510.999),wrapMod(p.y*12.0-0.5,384.0));
    var i: vec2i = vec2i(i32(grid.x),i32(grid.y)%384);
    var j: vec2i = vec2i(i.x,(i.y+1)%384);
    var f: vec2f = fract(grid);
    var a: vec4f = mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(landTex,j,0),textureLoad(landTex,j+vec2i(1,0),0),f.x);
    return mix(a,b,f.y);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
fn terrain(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var gridOrigin: vec2f = eye.xz*vec2f(8.0,12.0)+vec2f(255.5,-0.5);
    var velocity: vec2f = ray.xz*vec2f(8.0,12.0);
    var dir: vec2f = step(vec2f(0.0),velocity);
    var inv: vec2f = (dir*2.0-vec2f(1.0))/max(abs(velocity),vec2f(0.0000001));
    if (gridOrigin.x<0.001 || gridOrigin.x>510.999) { return 180.0; }
    var span: f32 = min(limit,(mix(0.001,510.999,dir.x)-gridOrigin.x)*inv.x);
    var a: f32 = 0.0;
    var checkTo: f32 = 0.0;
    for (var k: i32 = 0; k<1650; k++) {
        if (a>=span) { break; }
        var h: f32 = eye.y+ray.y*a;
        if (ray.y>0.0 && h>4.51) { break; }
        var g: vec2f = gridOrigin+velocity*(a+0.000026);
        if (g.x<0.0 || g.x>=511.0) { break; }
        if (a>=checkTo-0.000001) {
            var tile: vec2f = floor(g*0.125);
            var boundary: vec2f = ((tile+dir)*8.0-gridOrigin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            var roof: vec2f = textureLoad(peakTex,vec2i(i32(tile.x),(i32(tile.y)+384)%48),0).xy;
            var ceiling: f32 = min(roof.x,roof.y);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        var cell: vec2f = floor(g);
        var next: vec2f = (cell+dir-gridOrigin)*inv;
        var b: f32 = min(span,min(next.x,next.y));
        var i: vec2i = vec2i(i32(cell.x),(i32(cell.y)+3072)%384);
        var j: vec2i = vec2i(i.x+1,(i.y+1)%384);

        var ll: vec3f = textureLoad(landTex,i,0).xyz;
        var lr: vec3f = textureLoad(landTex,vec2i(j.x,i.y),0).xyz;
        var ul: vec3f = textureLoad(landTex,vec2i(i.x,j.y),0).xyz;
        var ur: vec3f = textureLoad(landTex,j,0).xyz;
        var uv: vec2f = gridOrigin+velocity*a-cell;
        var stoss: vec4f = vec4f(ll.x,lr.x,ul.x,ur.x);
        var slip: vec4f = vec4f(ll.y,lr.y,ul.y,ur.y);
        // The crest varies linearly in this row, so the two sides
        // divide the ray interval at a single, exact crossing.
        var edge: f32 = mix(ll.z,ul.z,uv.y)+uv.x*0.125;
        var slope: f32 = ray.x+(ul.z-ll.z)*velocity.y;
        var width: f32 = max(0.0,b-a);
        var front: vec4f = stoss;
        var rear: vec4f = slip;
        if (edge>0.0) { front = slip; rear = stoss; }
        if (edge==0.0 && slope>0.0) { front = slip; rear = stoss; }
        var split: f32 = width;
        if (edge*(edge+slope*width)<0.0) { split = -edge/slope; }
        var t0: f32 = cutPatch(front,uv,velocity,h,ray.y,split);
        if (t0<99.0) { return a+t0; }
        if (split<width) {
            var t1: f32 = cutPatch(rear,uv+velocity*split,velocity,h+ray.y*split,ray.y,width-split);
            if (t1<99.0) { return a+split+t1; }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

// March the survey and its mirror images one after another. Nothing in
// it stands higher than 4.51, so an eye above that starts there.
fn desert(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var start: f32 = 0.0;
    if (eye.y>4.51) {
        if (ray.y>-0.0001) { return limit; }
        start = (4.51-eye.y)/ray.y;
        // Beyond 170 the air has taken all of it.
        if (start>170.0) { return limit; }
    }
    for (var k: i32 = 0; k<5; k++) {
        if (start>=limit) { break; }
        var p: vec3f = eye+ray*start;
        var u: f32 = wrapMod(p.x+EDGE,4.0*EDGE);
        var side: f32 = 1.0;
        if (u>2.0*EDGE) { side = -1.0; }
        var way: vec3f = vec3f(side*ray.x,ray.yz);
        p = vec3f(fold(p.x),p.y,wrapMod(p.z,32.0));
        var room: f32 = (EDGE-sign(way.x)*p.x)/max(0.0001,abs(way.x));
        var hit: f32 = terrain(p,way,min(limit-start,room));
        if (hit<179.0) { return start+hit; }
        start += room+0.0004;
    }
    return limit;
}

fn heightAt(p: vec2f) -> f32 {
    var h: vec2f = channelAt(p).xy;
    return min(h.x,h.y);
}

// Equal area chart centred on the forward axis. Convolve distant
// pinpoints with the pixel footprint, keeping the energy of each star.
fn starLayer(uv: vec2f, freq: f32, odds: f32, energy: f32, pixel: f32, t: f32) -> vec3f {
    var pos: vec2f = uv*freq+vec2f(3.71,-1.133)*freq;
    var i: vec2f = floor(pos);
    var seed: f32 = hash21(vec2i(i));
    if (seed>=odds) { return vec3f(0.0); }
    var grade: f32 = hash21(vec2i(i+vec2f(273.0,37.0)));
    var radius: f32 = 0.00029+(0.00043+0.00043*sq(sq(grade)))*sq(sq(grade));
    var delta: vec2f = vec2f(hash21(vec2i(i+vec2f(91.0))),hash21(vec2i(i+vec2f(511.0,23.0))))-vec2f(0.5);
    var d: vec2f = (fract(pos)-vec2f(0.5)-0.673*delta)/freq;
    var area: f32 = sq(radius)+sq(pixel);
    var spot: f32 = dot(d,d)/area;
    var disc: f32 = exp(-spot);
    var halo: f32 = sq(grade)*0.041*exp(-0.095*spot);
    var heat: f32 = hash21(vec2i(i+vec2f(437.0,-113.0)));
    var tint: vec3f = mix(vec3f(0.57,0.739,1.291),vec3f(1.43,0.831,0.49),sq(heat));
    var scintillation: f32 = 1.0+0.169*sin(3.0*t+91.37*seed);
    return tint*((disc+halo)*energy*scintillation*(0.33+0.69*grade)*sq(radius)/area);
}

fn air(ray: vec3f) -> vec3f {
    var h: f32 = min(1.0,abs(ray.y));
    var yaw: f32 = smoothstep(-0.61,0.51,ray.x);
    var dust: vec3f = mix(vec3f(0.059,0.081,0.047),vec3f(0.103,0.067,0.027),yaw);
    var glow: vec3f = dust*exp(-h*13.4)*(0.21+0.74*uniforms.airglow);
    return glow+mix(vec3f(0.013,0.023,0.039),vec3f(0.003,0.005,0.017),smoothstep(0.0,0.53,h));
}
fn sky(ray: vec3f, t: f32, base: vec3f) -> vec3f {
    var h: f32 = sat(ray.y);
    // The chart ahead ends at the great circle abeam. Its mirror image
    // continues it astern, so the band and the stars meet there.
    var front: f32 = ray.z;
    if (rigChanged()) { front = abs(front); }
    var chart: vec2f = ray.xy*sqrt(2.0/max(0.01,1.0+front));
    var p: vec2f = chart-vec2f(0.397,0.18);
    var g: vec2f = vec2f(0.879*p.x-0.477*p.y,0.477*p.x+0.879*p.y);
    var fade: f32 = smoothstep(0.0,0.081,h);
    var belt: f32 = exp(-sq(g.y*5.71))*uniforms.milkyway;
    var dust: f32 = 0.0;
    var col: vec3f = base;
    if (abs(g.y)<0.67 && h>0.0) {
        var w: f32 = fbm4Clean(g*vec2f(3.41,6.71)+vec2f(1.4,-0.7));
        var a: f32 = fbm4Clean(g*vec2f(11.37,18.97)+vec2f(w,-0.831*w));
        var b: f32 = fbm4Clean(g*vec2f(31.71,41.53)+vec2f(0.671*a,0.27*w));
        var m: f32 = fbm4Clean(g*vec2f(83.17,137.0)+vec2f(-1.673*b,w));
        var cluster: f32 = max(0.0,0.317*a+0.391*b+0.221*m+0.071*w);
        var core: f32 = exp(-sq(g.y*11.97)-sq((g.x-0.091)*3.137));
        var bar: f32 = exp(-sq((g.y+0.041)*13.317));
        var stream: f32 = g.y-0.023+0.171*(w-0.46)+0.141*(a-0.47)+0.091*(b-0.47)+0.071*(m-0.51);
        var lane: f32 = exp(-sq(stream*27.1))+0.41*exp(-sq((stream-0.057+0.127*(b-0.51))*29.1));
        var veil: f32 = smoothstep(0.191,0.737,0.37*b+0.43*a+0.2*w);
        dust = 1.0-exp(-3.31*lane*(0.17+veil)*exp(-sq(g.y*7.31)));
        var mist: vec3f = vec3f(0.031,0.051,0.097)*exp(-sq(g.y*4.039))*sq(0.43+w);
        var coreLight: vec3f = vec3f(1.79,1.197,0.791)*core+vec3f(0.227,0.195,0.333)*bar;
        var knots: f32 = sq(smoothstep(0.451,0.717,cluster));
        var knotsCol: vec3f = vec3f(0.419,0.491,0.957)*knots*bar;
        var light: vec3f = (mist+coreLight*sq(cluster)*(0.231+1.57*cluster)+knotsCol)*(1.0-0.976*dust);
        light += vec3f(0.257,0.107,0.073)*core*dust*sq(1.0-veil);
        col += light*uniforms.milkyway*fade*(0.233+0.47*sq(noise2(chart*311.0)));
    }
    var px: f32 = 0.491*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var swarm: f32 = belt*(1.0-0.941*dust);
    var pin: vec3f = starLayer(chart,219.0,0.103+0.5*swarm,0.93,px,t);
    pin += starLayer(chart,116.0,0.109+0.45*swarm,1.63,px,t);
    pin += starLayer(chart,51.0,0.117+0.19*swarm,4.93,px,t);
    pin += starLayer(chart,23.0,0.069+0.11*swarm,13.71,px,t);
    return col+pin*uniforms.stars*smoothstep(0.0,0.083,h)*(0.367+swarm*0.53);
}

fn shadow(p: vec3f, sun: vec3f) -> f32 {
    var sh: f32 = 1.0;
    var d: f32 = 0.19;
    for (var i: i32 = 0; i<9; i++) {
        var q: vec3f = p+sun*d;
        var h: f32 = q.y-heightAt(q.xz);
        sh = min(sh,smoothstep(-0.041-0.029*d,0.019+0.069*d,h));
        d = d*1.571+0.077;
    }
    return sh;
}

fn sand(p: vec3f, ray: vec3f, dist: f32) -> vec3f {
    var c: vec4f = channelAt(p.xz);
    var e: f32 = clamp(0.083+0.000349*dist*dist,0.083,0.274);
    var a: vec2f = channelAt(p.xz+vec2f(e,0.0)).xy-channelAt(p.xz-vec2f(e,0.0)).xy;
    var b: vec2f = channelAt(p.xz+vec2f(0.0,e)).xy-channelAt(p.xz-vec2f(0.0,e)).xy;
    var w: f32 = max(0.00047,dist*0.49*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.24));
    var slope: vec2f = mix(vec2f(a.x,b.x),vec2f(a.y,b.y),smoothstep(-w,w,c.z))/(2.0*e);
    var face: vec3f = normalize(vec3f(-slope.x,1.0,-slope.y));
    var moon: vec3f = normalize(vec3f(-0.873,0.297,0.389));
    var pixel: f32 = 2.0*w/max(0.031,-dot(ray,face));
    var windward: f32 = smoothstep(-0.047,0.239,-face.x);
    var slipFace: f32 = smoothstep(0.071,0.419,face.x);
    var sh: f32 = shadow(p,moon);
    // Project the phase gradient onto the tangent plane along the ray.
    // Oblique sand waves survive when their spacing still spans pixels.
    var wave: vec3f = vec3f(39.1,0.0,-148.0*TAU/32.0);
    var spread: f32 = 2.0*w*length(wave+face*(dot(ray,wave)/max(0.031,-dot(ray,face))));
    var fine: f32 = 1.0-smoothstep(0.059,0.171,pixel);
    var ripple: f32 = uniforms.ripples*exp(-0.139*sq(spread))*windward*(1.0-smoothstep(13.0,23.0,dist));
    var warp: f32 = noise2Z(p.xz*vec2f(1.31,1.125),36.0);
    var ripWarp: f32 = 6.73*warp+1.371*noise2Z(p.xz*vec2f(4.1,3.0),96.0)+0.593*noise2Z(p.xz*vec2f(11.37,13.0),416.0);
    ripWarp += 0.23*noise2Z(p.xz*vec2f(23.1,37.5),1200.0);
    var fork: f32 = noise2Z(p.xz*vec2f(1.97,2.25),72.0);
    var branch: f32 = smoothstep(0.37,0.77,fork);
    var phase: f32 = dot(p,wave)+ripWarp+3.83*sin(p.x*1.4+p.z*TAU/4.0);
    phase += branch*3.31*sin(phase*0.25+0.691*p.x+0.673*warp);
    var waves: f32 = sin(phase)+0.32*sin(2.0*phase+0.48)*fine;
    var furrow: f32 = cos(phase)+0.63*cos(2.0*phase+0.48)*fine;
    var avalanche: f32 = noise2Z(p.xz*vec2f(3.47,21.0),672.0);
    var grain: f32 = noise2Z(p.xz*vec2f(57.0,67.0),2144.0)-0.5;
    var lit: f32 = ripple*furrow*(0.083+0.097*c.w);
    var n: vec3f = normalize(face+vec3f(lit+0.211*grain*fine,0.0,-0.63*lit+0.053*slipFace*(avalanche-0.5)));
    var ndl: f32 = sat(dot(n,moon));
    var bounce: f32 = (0.027+0.071*face.y)*(0.81+0.39*warp+0.39*grain*fine);
    var fall: f32 = exp(-max(0.0,c.z)*0.79)*slipFace;
    var traces: f32 = sq(1.0-avalanche)*fall*0.253*(1.0-smoothstep(0.061,0.179,pixel));
    // The sand is cool on the left of the ridge and warm on the right. Keep
    // that over the mirror images, or they would lie in stripes.
    var tone: f32 = c.z;
    if (abs(p.x)>EDGE) { tone = 20.0*sign(p.x); }
    var base: vec3f = mix(vec3f(0.211,0.22,0.261),vec3f(0.249,0.193,0.163),smoothstep(-3.71,8.13,tone));
    var ao: f32 = 1.0+0.209*waves*ripple+0.31*grain*fine;
    var shade: vec3f = vec3f(0.389,0.417,0.691)*bounce*(1.0-0.49*slipFace);
    shade += vec3f(0.187,0.169,0.153)*traces;
    var spill: f32 = exp(-0.479*abs(c.z))*(0.87+0.23*warp+0.13*grain*fine);
    shade += vec3f(0.071,0.051,0.043)*spill*slipFace*(0.51+0.49*face.z);
    var seeds: f32 = noise2Z(p.xz*vec2f(129.0,117.0),3744.0);
    var glint: f32 = smoothstep(0.94,0.999,seeds)*fine;
    var leeGrain: f32 = (seeds-0.5)*(0.11+0.28*slipFace);
    var ridge: f32 = exp(-sq((c.z+0.021*grain*fine)*14.0));
    var sheen: f32 = pow(sat(dot(n,normalize(moon-ray))),17.0);
    var light: vec3f = vec3f(1.0,0.931,0.991)*(ndl+0.341*sheen+0.37*ridge+0.39*glint);
    return base*ao*(1.0+leeGrain*fine)*(shade+light*sh*(0.29+0.719*uniforms.moonlight));
}

// Sample the distant ridge lines on world-space rows. Interpolate a
// sloping face between successive profiles instead of hanging vertical
// silhouettes from the horizon.
fn horizonWeight() -> f32 {
    var pose: vec3f = viewMatrix[3].xyz+vec3f(0.0,0.0,5.0);
    var lens: f32 = rigFov()-1.0;
    return smoothstep(0.0,0.005,dot(pose,pose)+lens*lens+
        max(0.0,3.0-viewMatrix[0].x-viewMatrix[1].y-viewMatrix[2].z));
}

fn erg(eye: vec3f, ray: vec3f, bg: vec3f) -> vec3f {
    var top: f32 = 0.073;
    var ahead: f32 = 1.0;
    if (rigChanged()) {
        // A low eye sees the crests higher. Rows astern run the other way.
        top = max(top,(3.6-eye.y)/27.0);
        if (ray.z<0.0) { ahead = -1.0; }
    }
    if (ray.y>top) { return bg; }
    var inv: f32 = 1.0/max(0.1,ahead*ray.z);
    var slope: f32 = ray.y*inv;
    var px: f32 = 0.81*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var yaw: f32 = ray.x*inv;
    var base: f32 = floor(ahead*eye.z*0.25)+7.0;
    var tint: vec3f = mix(vec3f(0.057,0.081,0.137),vec3f(0.091,0.061,0.039),smoothstep(-0.51,0.571,ray.x));
    var color: vec3f = bg;
    var ridge: f32 = -0.006+0.009*(fbm4Clean(vec2f(17.89*yaw,0.79))-0.3);
    var streak: f32 = noise2(vec2f(77.13*yaw,0.39));
    // Only a high eye looks far below the last ridge, into plain mist.
    var lift: f32 = 1.0-smoothstep(1.0,6.0,eye.y-4.5);
    var change: f32 = horizonWeight();
    if (rigChanged()) { streak = mix(0.5,streak,mix(1.0,lift*(1.0-smoothstep(0.02,0.09,ridge-slope)),change)); }
    if (rigChanged()) { streak = mix(0.46,streak,1.0-change*smoothstep(0.0,0.018,ridge-slope)); }
    color = mix(color,mix(tint*(0.319+streak*0.319),bg,0.7-0.7*lift),smoothstep(-px,px,ridge-slope));
    var prev: f32 = -0.031;
    var prior: f32 = 0.0;
    for (var j: i32 = 23; j>=0; j--) {
        var row: f32 = base+f32(j);
        var k: f32 = wrapMod(ahead*row,8.0);
        var z: f32 = row*4.0-ahead*eye.z;
        var x: f32 = eye.x+yaw*z;
        var shift: f32 = noise2(vec2f(0.121*x,3.41*k));
        var angle: f32 = 0.321*x+7.19*k+0.78*sin(0.23*x+4.711*k)+1.571*shift;
        var s: f32 = 0.51+0.49*cos(angle);
        var chatter: f32 = noise2(vec2f(x*0.93,1.31*k))-0.5;
        var h: f32 = 1.19+1.37*s+0.461*sin(0.171*x+1.49*k)+0.43*chatter;
        var height: f32 = (h-eye.y)/z;
        var w: f32 = lift*smoothstep(-px,px,height-slope)*smoothstep(28.0,39.0,z);
        var u: f32 = sat((height-slope)/max(0.009,height-prev));
        var rake: f32 = exp(-max(0.0,(height-slope)*z)*1.37);
        var tilt: f32 = -sin(angle)*(0.51+0.291*cos(0.23*x+4.711*k));
        var sun: f32 = sat(0.331+0.813*tilt-0.063*(prior-h));
        var shade: f32 = (0.13+sun*(0.79+0.937*uniforms.moonlight))*(0.359+0.397*u+0.37*chatter+0.479*rake);
        var haze: f32 = smoothstep(31.0,110.0,z);
        if (rigChanged()) {
            // A crest casts a curved shadow down its lee slope. As the
            // surface turns away the next dune shows through the haze.
            var drop: f32 = max(0.0,(height-slope)*z);
            var face: f32 = exp(-drop*(1.39-0.54*tilt));
            shade = mix(0.22+0.09*sun,shade,mix(1.0,face,change));
            w *= 1.0-change*smoothstep(0.44,2.73,drop);
        }
        color = mix(color,mix(tint*shade,bg,0.171+0.829*haze),w);
        prev = height;
        prior = h;
    }
    return color;
}

// The same ridges abeam. Their rows run along the travel, so every wave in
// them closes on the period of the survey.
fn ergAbeam(eye: vec3f, ray: vec3f, bg: vec3f) -> vec3f {
    if (ray.y>max(0.073,(3.6-eye.y)/27.0)) { return bg; }
    var ahead: f32 = 2.0*step(0.0,ray.x)-1.0;
    var inv: f32 = 1.0/max(0.1,ahead*ray.x);
    var slope: f32 = ray.y*inv;
    var px: f32 = 0.81*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var yaw: f32 = ray.z*inv;
    var base: f32 = floor(ahead*eye.x*0.25)+7.0;
    var tint: vec3f = mix(vec3f(0.057,0.081,0.137),vec3f(0.091,0.061,0.039),smoothstep(-0.51,0.571,ray.x));
    var color: vec3f = bg;
    var ridge: f32 = -0.006+0.009*(fbm4Clean(vec2f(17.89*yaw,4.79+ahead))-0.3);
    var lift: f32 = 1.0-smoothstep(1.0,6.0,eye.y-4.5);
    var streak: f32 = mix(0.5,noise2(vec2f(77.13*yaw,2.39+ahead)),lift*(1.0-smoothstep(0.02,0.09,ridge-slope)));
    if (rigChanged()) { streak = mix(0.46,streak,1.0-smoothstep(0.0,0.018,ridge-slope)); }
    color = mix(color,mix(tint*(0.319+streak*0.319),bg,0.7-0.7*lift),smoothstep(-px,px,ridge-slope));
    var prev: f32 = -0.031;
    var prior: f32 = 0.0;
    for (var j: i32 = 23; j>=0; j--) {
        var row: f32 = base+f32(j);
        var k: f32 = ahead*row;
        var z: f32 = row*4.0-ahead*eye.x;
        var a: f32 = (eye.z+yaw*z)*(TAU/32.0);
        var shift: f32 = noise2Z(vec2f(3.41*k,a*(4.0/TAU)),4.0);
        var angle: f32 = 2.0*a+7.19*k+0.78*sin(a+4.711*k)+1.571*shift;
        var s: f32 = 0.51+0.49*cos(angle);
        var chatter: f32 = noise2Z(vec2f(1.31*k,a*(30.0/TAU)),30.0)-0.5;
        var h: f32 = 1.19+1.37*s+0.461*sin(a+1.49*k)+0.43*chatter;
        var height: f32 = (h-eye.y)/z;
        var w: f32 = lift*smoothstep(-px,px,height-slope)*smoothstep(28.0,39.0,z);
        var u: f32 = sat((height-slope)/max(0.009,height-prev));
        var rake: f32 = exp(-max(0.0,(height-slope)*z)*1.37);
        var tilt: f32 = -sin(angle)*(0.51+0.291*cos(a+4.711*k));
        var sun: f32 = sat(0.331+0.813*tilt-0.063*(prior-h));
        var shade: f32 = (0.13+sun*(0.79+0.937*uniforms.moonlight))*(0.359+0.397*u+0.37*chatter+0.479*rake);
        var haze: f32 = smoothstep(31.0,110.0,z);
        if (rigChanged()) {
            // A crest casts a curved shadow down its lee slope. As the
            // surface turns away the next dune shows through the haze.
            var drop: f32 = max(0.0,(height-slope)*z);
            var face: f32 = exp(-drop*(1.39-0.54*tilt));
            shade = mix(0.22+0.09*sun,shade,face);
            w *= 1.0-smoothstep(0.44,2.73,drop);
        }
        color = mix(color,mix(tint*shade,bg,0.171+0.829*haze),w);
        prev = height;
        prior = h;
    }
    return color;
}
fn camera(z: f32, t: f32) -> vec3f {
    var spine: f32 = crest(z+2.5);
    var x: f32 = spine-1.017+(uniforms.drift-0.5)*1.79+0.157*sin(t);
    var y: f32 = heightAt(vec2f(crest(z),z))+1.173+0.931*(uniforms.altitude-0.5)+0.041*cos(t*2.0);
    return vec3f(x,y,z);
}
fn frame(eye: vec3f) -> mat3x3f {
    var aim: vec3f = vec3f(crest(eye.z+10.1),eye.y-0.619,eye.z+13.31);
    var fwd: vec3f = normalize(aim-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    return mat3x3f(right,up,fwd);
}
fn sight(uv: vec2f, eye: vec3f) -> vec3f {
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
    var axes: mat3x3f = frame(eye);
    return normalize(0.963*axes[2]+axes[0]*p.x+axes[1]*p.y);
}
fn draw(uv: vec2f) -> vec4f {
    var t: f32 = fract(uniforms.time)*TAU;
    var eye: vec3f = camera(fract(uniforms.travel)*32.0,t);
    var ray: vec3f = sight(uv,eye);
    var limit: f32 = 51.0;
    var extra: f32 = 0.0;
    var dist: f32 = 0.0;
    if (rigChanged()) {
        var railY: f32 = eye.y;
        var axes: mat3x3f = frame(eye);
        var p: vec2f = rigFov()*(uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.24);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.5);
        ray = rigDirection(normalize(0.963*axes[2]+axes[0]*p.x+axes[1]*p.y),axes[0],axes[1],axes[2]);
        if (eye.y<heightAt(eye.xz)) { return vec4f(0.003,0.004,0.007,1.0); }
        // Haze counts from the height of the original eye.
        if (ray.y<0.0) { extra = max(0.0,eye.y-railY)/max(0.02,-ray.y); }
        limit += extra;
        dist = desert(eye,ray,limit);
    } else {
        dist = terrain(eye,ray,51.0);
    }
    var reach: f32 = dist-extra;
    var fog: vec3f = air(ray);
    var veil: f32 = smoothstep(21.0,29.0,reach);
    if (extra>0.0) { veil = max(veil,smoothstep(30.0,90.0,dist)); }
    if (veil>0.0) {
        var far: vec3f = vec3f(0.0);
        var abeam: f32 = 0.0;
        if (rigChanged()) { abeam = horizonWeight()*(1.0-smoothstep(0.57,0.81,abs(ray.z)/max(0.0001,length(ray.xz)))); }
        if (abeam<1.0) { far = erg(eye,ray,fog); }
        if (abeam>0.0) { far = mix(far,ergAbeam(eye,ray,fog),abeam); }
        fog = mix(fog,far,veil);
    }
    if (dist>=limit) {
        return vec4f(sky(ray,t,fog),1.0);
    }
    var p: vec3f = eye+dist*ray;
    var color: vec3f = sand(p,ray,dist);
    var haze: f32 = max(0.417*(1.0-exp(-0.033*reach)),smoothstep(27.0,43.0,reach));
    // From high up the far desert still melts into the air by distance.
    if (extra>0.0) { haze = max(haze,smoothstep(60.0,170.0,dist)); }
    return vec4f(mix(color,fog,haze),1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
