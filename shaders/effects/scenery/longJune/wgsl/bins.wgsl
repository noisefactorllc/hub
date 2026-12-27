// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    bloom: f32,
    sunset: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var plantsTex: texture_2d<f32>;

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
    for (var i: i32 = 0; i < 6; i++) {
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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn flank(v: f32) -> f32 { return step(0.0,v)*2.0-1.0; }
fn pathX(z: f32) -> f32 {
    var k: f32 = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
fn soilAt(x: f32) -> f32 { return 0.061*x+0.041*abs(x); }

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

fn shotEye() -> vec3f {
    var t: f32 = wave();
    var z: f32 = 10.0*fract(uniforms.time)+0.327*(uniforms.approach-0.5);
    return vec3f(0.831*pathX(z)+0.203*(uniforms.travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(uniforms.altitude-0.59)+0.037*sin(t*3.0),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    var side: f32 = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    var forward: f32 = eye.z-shotEye().z;
    var reach: f32 = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    var floorY: f32 = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
fn juneView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    film = turn(film,0.013*cos(2.0*t+0.5));
    var yz: vec2f = turn(vec2f(film.y,0.954),0.081+0.019*sin(t+0.86));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.103*(uniforms.travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn sun() -> vec3f { return normalize(vec3f(-0.497,0.119+0.061*uniforms.sunset,1.0)); }
// Place complete plants, including the crown and both stem segments.
// Stagger the outer beds and follow the same slope as the grass.
fn plantShift(root: vec4f, joint: vec4f, head: vec4f, eyeZ: f32, i: i32, bed: i32) -> vec4f {
    var offset: vec3f = vec3f(0.0);
    var radius: f32 = head.w;
    if (bed>=2) {
        var side: f32 = 1.0-4.0*fract(0.5*f32(i));
        var spread: f32 = fract(7.41*joint.w+12.77*root.w);
        var x: f32 = side*(2.27+5.89*spread);
        offset.x = x-root.x;
        offset.y = soilAt(x)-soilAt(root.x);
        var along: f32 = fract(17.53*joint.w+3.91*root.w);
        offset.z = 10.0*along;
        offset.z -= 10.0*floor((head.z-eyeZ+offset.z)*0.1);
        if (i<60) { radius = min(0.191,radius*(0.71+0.54*root.w)); }
    }
    offset.z -= 10.0*f32(bed%2);
    return vec4f(offset,radius);
}
// Slope tiles reject the empty sky and the spaces between stems.
// Clip the projected stalk and the actual curved span of each awn.
fn draw(pixel: vec2f) -> vec4f {
    var layer: i32 = i32(pixel.y)/96;
    var eye: vec3f = camera();
    var lo: vec2f = (floor(pixel)-vec2f(64.0,48.0+96.0*f32(layer)))/vec2f(32.0,48.0);
    var hi: vec2f = lo+vec2f(0.03125,0.020833334);
    // Each panel contains a cube map for each side of each period.
    var face: i32 = 0;
    var bed: i32 = 0;
    if (rigChanged()) {
        var size: vec2f = vec2f(32.0,16.0);
        var at: vec2f = floor(pixel)-vec2f(0.0,96.0*f32(layer));
        var block: vec2f = floor(at/size);
        var panel: i32 = i32(block.x)+4*i32(block.y);
        face = panel%6;
        bed = panel/6;
        lo = 2.0*(at-block*size)/size-vec2f(1.0);
        hi = lo+vec2f(2.0)/size;
    }
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var i: i32 = layer*80+lane*20+j;
            var head: vec4f = textureLoad(plantsTex,vec2i(0,i),0);
            var joint: vec4f = textureLoad(plantsTex,vec2i(2,i),0);
            var foot: vec4f = textureLoad(plantsTex,vec2i(3,i),0);
            var mid: vec3f = joint.xyz-eye;
            var root: vec3f = foot.xyz-eye;
            var top: vec3f = head.xyz-eye;
            if (rigChanged()) {
                var shift: vec4f = plantShift(foot,joint,head,eye.z,i,bed);
                top += shift.xyz;
                if (abs(top.z)>9.411) { continue; }
                root += shift.xyz;
                mid += shift.xyz;
                var lower: vec3f = min(root,mid)-vec3f(0.043);
                var upper: vec3f = max(root,mid)+vec3f(0.043);
                if (i<60) {
                    var radius: f32 = max(0.043,1.76*shift.w);
                    lower = min(lower,top-vec3f(radius));
                    upper = max(upper,top+vec3f(radius));
                } else {
                    var k: f32 = textureLoad(plantsTex,vec2i(1,i),0).x;
                    var radius: f32 = 1.08*(1.81*shift.w+0.009)+0.0001;
                    var vy: f32 = top.y-mid.y+k;
                    var u: f32 = sat(0.5*vy/k);
                    var apex: vec3f = max(mid,top);
                    apex.y = mid.y+u*(vy-u*k);
                    lower = min(lower,min(mid,top)-vec3f(radius));
                    upper = max(upper,apex+vec3f(radius));
                }
                var center: vec3f = 0.5*(lower+upper);
                var halfSize: vec3f = 0.5*(upper-lower);
                if (face>=4) { center = center.xzy; halfSize = halfSize.xzy; }
                else if (face>=2) { center = center.zyx; halfSize = halfSize.zyx; }
                if (face%2==1) { center.z = -center.z; }
                if (center.z< -halfSize.z) { continue; }
                var gap: vec2f = max(lo*center.z-center.xy,center.xy-hi*center.z);
                var pad: vec2f = halfSize.xy+max(abs(lo),abs(hi))*halfSize.z;
                if (gap.x<=pad.x && gap.y<=pad.y) { bits = bits | (1u<<u32(j)); }
                continue;
            }
            var extent: f32 = 0.043;
            var low: vec2f = min(root.xy-hi*root.z,mid.xy-hi*mid.z)-vec2f(extent);
            var high: vec2f = max(root.xy-lo*root.z,mid.xy-lo*mid.z)+vec2f(extent);
            var r: f32 = 1.571*head.w;
            var reach: f32 = 0.0;
            if (i>=60) {
                r = head.w*1.871+0.011;
                var vel: vec3f = top-mid;
                var k: f32 = textureLoad(plantsTex,vec2i(1,i),0).x;
                var vy: f32 = vel.y-lo.y*vel.z+k;
                var u: f32 = sat(0.5*vy/k);
                reach = mid.y-lo.y*mid.z+u*(vy-u*k);
                high.y = max(high.y,reach+r);
                low = min(low,mid.xy-hi*mid.z-vec2f(r));
                high = max(high,mid.xy-lo*mid.z+vec2f(r));
            }
            low = min(low,top.xy-hi*top.z-r*sqrt(vec2f(1.0)+hi*hi));
            high = max(high,top.xy-lo*top.z+r*sqrt(vec2f(1.0)+lo*lo));
            if (low.x<=0.0 && low.y<=0.0 && high.x>=0.0 && high.y>=0.0) { bits = bits | (1u<<u32(j)); }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
