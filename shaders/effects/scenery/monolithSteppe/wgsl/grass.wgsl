// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    clouds: f32,
    wind: f32,
    lichen: f32,
    haze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var rowTex: texture_2d<f32>;
@group(0) @binding(3) var topsTex: texture_2d<f32>;
@group(0) @binding(4) var rootsTex: texture_2d<f32>;

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
var<private> moved: bool;
var<private> viewShift: f32;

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

// 0 in the original shot, 1 after the first degrees of a turn.
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}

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

fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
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
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn hill(p: vec2f) -> f32 {
    var a: f32 = cp(p.y);
    var ridge: f32 = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    var swell: f32 = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

fn sun() -> vec3f { return normalize(vec3f(-0.09,0.099,1.0)); }
fn camera() -> vec3f {
    var z: f32 = fract(uniforms.travel)*24.0;
    var a: f32 = cp(z);
    var x: f32 = (uniforms.drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3f(x,1.377+0.59*(uniforms.altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2f(x,z)),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var a: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    var yaw: f32 = 0.261+0.191*tall+0.071*sin(a)+0.089*(uniforms.drift-0.5);
    var yz: vec2f = turn(vec2f(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    var xz: vec2f = turn(vec2f(film.x,yz.y),-yaw);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!moved) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The axes of the film: right, up and ahead.
fn lens() -> mat3x3f {
    return mat3x3f(normalize(gaze(vec2f(1.0,0.5))-gaze(vec2f(0.0,0.5))),
        normalize(gaze(vec2f(0.5,1.0))-gaze(vec2f(0.5,0.0))),gaze(vec2f(0.5)));
}

fn inLens(v: vec3f) -> vec3f {
    var axes: mat3x3f = lens();
    return vec3f(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}

// The cell of the map for a cell of the steppe, see the ground.
fn foldCell(i: i32) -> i32 {
    if (i>63) {
        var m: i32 = (i-64)%26;
        return 63-min(m,25-m);
    }
    if (i<0) {
        var m: i32 = (-1-i)%48;
        return min(m,47-m);
    }
    return i;
}

// Invert the droop and wind shear at each root. Angle then indexes
// one tapered blade in a fan, with a separate length and plume.
// Convert transverse distance to pixel coverage before compositing.
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var ro: vec3f = station();
    var rd: vec3f = gaze(uv);
    var back: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var limit: f32 = back.a;
    var trans: f32 = 1.0;
    var depth: f32 = limit;
    var color: vec3f = vec3f(0.0);
    var spread: f32 = 0.671*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.171);
    var sBoost: f32 = 0.58+0.62*sat(uniforms.sunlight);
    var axis: f32 = length(rd-sun());
    var backLight: f32 = exp(-3.79*axis);
    var at: vec3f = ro;
    var way: vec3f = rd;
    var turned: f32 = 0.0;
    var pace: f32 = rd.z;
    var sense: f32 = 1.0;
    var aside: bool = false;
    var low: bool = rd.y<(1.371-ro.y)/13.31;
    if (moved) {
        if (back.a<=0.0) { return back; }
        turned = viewShift;
        var plan: f32 = length(rd.xz);
        var lean: f32 = turned*max(0.0,1.1-plan/max(0.0001,-rd.y));
        if (rd.y<0.0 && plan>0.0001 && limit<60.0) {
            // Seen from above, the grass lies down away from the eye.
            var tilt: vec2f = rd.xz*(-rd.y*lean/plan);
            at = vec3f(ro.x-tilt.x*limit,ro.y,ro.z-tilt.y*limit);
            way = vec3f(rd.x+tilt.x,rd.y,rd.z+tilt.y);
        }
    }
    // Rows are crossed along the slope, or from the side in cells of half a metre.
    aside = abs(way.x)>abs(way.z)*mix(3.0,1.0,turned);
    pace = abs(way.z);
    sense = 2.0*step(0.0,way.z)-1.0;
    if (aside) {
        pace = abs(way.x);
        sense = 2.0*step(0.0,way.x)-1.0;
    }
    if (low && pace>0.001) {
        var inv: f32 = 1.0/pace;
        var reach: f32 = min(13.31*pace,limit*pace);
        var startZ: f32 = max(0.0,ro.y-1.371)*pace/max(0.011,-rd.y);
        var first: i32 = max(0,i32(5.0*(startZ-sense*(ro.z-at.z)))-1);
        if (aside) { first = max(0,i32(2.0*startZ)-1); }
        var plan: f32 = max(0.0001,length(way.xz));
        var leftmost: i32 = -2;
        var rightmost: i32 = 1;
        if (aside) { leftmost = -4; rightmost = 4; }
        var follow: bool = moved || aside;
        for (var j: i32 = first; j<69; j++) {
            var r: vec4f = vec4f(0.0);
            var z: f32 = 0.0;
            var column: i32 = 0;
            if (aside) {
                column = i32(floor(at.x*2.0))+32+i32(sense)*j;
                z = ((f32(column)-31.5)*0.5-at.x)*sense;
                if (z< -0.31) { continue; }
                if (z>reach+0.31 || trans<0.021) { break; }
                z = max(0.0,z);
            } else {
                var slot: i32 = j;
                if (sense<0.0 && j>0) { slot = 68+j; }
                r = textureLoad(rowTex,vec2i(slot,0),0);
                z = r.x-at.z;
                z *= sense;
                if (z<0.071) { continue; }
                if (z>reach || trans<0.021) { break; }
            }
            var d: f32 = z*inv;
            var p: vec2f = at.xy+d*way.xy;
            if (p.y>1.371 && !aside) { continue; }
            var cell: i32 = i32(floor(p.x*2.0+32.0));
            var place: i32 = 0;
            var extents: vec2f = vec2f(0.0);
            if (aside) {
                place = i32(floor((at.z+d*way.z)*5.0));
                extents = textureLoad(topsTex,vec2i(foldCell(column),place-120*i32(floor(f32(place)/120.0))),0).zw+vec2f(-0.5,0.5)*abs(way.y)*inv;
            } else if (moved) { extents = textureLoad(topsTex,vec2i(foldCell(cell),i32(r.y)),0).xy; }
            else { extents = textureLoad(topsTex,vec2i(clamp(cell,0,63),i32(r.y)),0).xy; }
            if (p.y<extents.x || p.y>extents.y) { continue; }
            var blur: f32 = min(0.011,0.00031+d*spread);
            var reachFade: f32 = (1.0-smoothstep(8.13,13.31,d))*smoothstep(-0.021,0.041,limit-d);
            for (var k: i32 = leftmost; k<=rightmost; k++) {
                var i: i32 = cell+k;
                if (aside) {
                    i = column;
                    var slot: i32 = place+k-i32(floor(5.0*ro.z));
                    if (abs(slot)>68) { continue; }
                    if (slot<0) { slot = 68-slot; }
                    r = textureLoad(rowTex,vec2i(slot,0),0);
                }
                var stand: i32 = i;
                var mirrored: f32 = 1.0;
                if (moved) {
                    stand = foldCell(i);
                    if (foldCell(i+1)<stand) { mirrored = -1.0; }
                } else if (i<0 || i>=64) { continue; }
                var root: vec4f = textureLoad(rootsTex,vec2i(stand,i32(r.y)),0);
                var y: f32 = p.y-root.x;
                var size: f32 = root.y;
                if (size<0.029 || (!follow && (y< -0.019 || y>size+0.019))) { continue; }
                var id: vec2f = vec2f(f32(stand),r.y);
                var seed: f32 = hashCell(vec2i(id));
                var x: f32 = p.x-(f32(i)-31.5)*0.5-0.359*(seed-0.5);
                var bow: f32 = root.w;
                var close: f32 = 1.0;
                if (follow) {
                    // Every tuft turns its face to the eye. The uniforms.wind keeps its way.
                    var foot: vec2f = vec2f((f32(i)-31.5)*0.5+0.359*mirrored*(seed-0.5),r.x)-at.xz;
                    var near: f32 = dot(foot,way.xz)/(plan*plan);
                    var offset: f32 = (foot.y*way.x-foot.x*way.z)/plan;
                    var weight: f32 = max(turned,f32(aside));
                    x = mix(p.x-at.x-foot.x,offset,weight);
                    y = mix(p.y,at.y+near*way.y,weight)-root.x;
                    bow *= mix(1.0,way.z/plan,weight);
                    close = mix(1.0,smoothstep(0.13,0.67,near),weight);
                }
                if (follow && (y< -0.019 || y>size+0.019)) { continue; }
                if (x>size*1.177 || x< -0.83*size) { continue; }
                var h: f32 = y/size;
                var dx: f32 = x/size;
                var dy: f32 = h+sq(dx)*(0.447+0.161*seed);
                var sx: f32 = dx-0.937*bow*dy*dy-0.071*dy*bow;
                var radius: f32 = length(vec2f(sx,dy));
                if (radius>1.031 || dy<0.001) { continue; }
                var angle: f32 = atan2(sx,dy);
                var fan: f32 = angle+0.153*(seed-0.57)+0.077*sin(5.11*radius+9.71*seed)+0.019*r.z*uniforms.wind*sq(radius);
                if (abs(fan)>1.221) { continue; }
                var bend: f32 = 0.81*sin(13.17*fan+4.31*radius+seed*17.11);
                var pack: f32 = (fan+1.17)*(43.37+11.91*seed)+bend;
                var span: f32 = size*max(0.057,radius)/(43.37+11.91*seed);
                var radial: f32 = 0.811+0.071*seed+0.11*sin(17.71*fan+5.711*seed);
                if (radius>radial*0.9841*(1.0-0.269*fan*fan)+0.0211) { continue; }
                // Project the footprint through the two shears. Keep the
                // average silhouette coverage when multiple hairs share a pixel.
                var sy: f32 = -(sx+dy*bow*(1.874*dy+0.071))/max(0.017,radius);
                var gx: f32 = dy/max(0.017,radius)+sy*dx*(0.894+0.322*seed);
                var footprint: f32 = blur*max(0.79,length(vec2f(gx,sy)));
                var start: i32 = 0;
                var stop: i32 = 0;
                if (footprint>0.131*span && radius>0.17) {
                    // Even the widest flowering tip cannot reach beyond
                    // this interval, including the blade's lateral bend.
                    var reachTip: f32 = footprint+0.0031;
                    var lane: f32 = fract(pack);
                    if ((lane+0.0589)*span<=reachTip) { start = -1; }
                    if ((1.0579-lane)*span<=reachTip) { stop = 1; }
                }
                for (var strand: i32 = start; strand<=stop; strand++) {
                    var idx: f32 = floor(pack)+f32(strand);
                    var a: f32 = hashCell(vec2i(vec2f(idx,seed*11731.0)));
                    var b: f32 = fract(119.731*a);
                    var len: f32 = radial*(0.593+0.391*a)*(1.0-0.269*fan*fan);
                    if (radius>len+0.021) { continue; }
                    var u: f32 = sat(radius/max(len,0.017));
                    var offset: f32 = (pack-idx-0.139-0.721*b+0.081*sin(5.731*u+7.17*a))*span;
                    var head: f32 = smoothstep(0.471,0.749,u)*smoothstep(0.607,0.927,a);
                    var fibers: f32 = 0.511+0.211*cos(73.71*u+offset*279.1+11.3*b)+0.037*cos(141.0*u);
                    var stalk: f32 = 0.00034+(0.00091+0.0013*b)*(1.0-u);
                    var width: f32 = stalk+head*(0.00121)*sqrt(sat(13.0*(1.0-u)));
                    var rBlade: f32 = max(abs(offset)-width,(radius-len)*size);
                    if (rBlade>footprint) { continue; }
                    var filterW: f32 = min(footprint,1.173*span+0.000211);
                    var cover: f32 = (1.0-smoothstep(-filterW,filterW,rBlade))*min(1.0,1.57*width/filterW);
                    cover *= reachFade*close*smoothstep(-0.011,0.017,y);
                    // From above, the heart of a tuft lies open.
                    if (turned>0.0) { cover *= 1.0-0.75*turned*smoothstep(0.5,0.85,-rd.y)*(1.0-smoothstep(0.05,0.4,u)); }
                    var gustLit: f32 = sat(0.517+0.39*root.w+0.271*r.w+0.841*(b-0.5)-0.21*fan);
                    var tip: f32 = smoothstep(0.411,0.839,u);
                    var glint: f32 = sq(1.0-abs(0.47-b));
                    var face: f32 = sat(0.51+0.197*offset/width);
                    var sh: f32 = root.z;
                    var rootShadow: vec3f = vec3f(0.012,0.018,0.008);
                    var oliveStalk: vec3f = vec3f(0.089,0.141,0.036)*(0.38+0.62*seed)*(0.46+0.54*sh);
                    var warmStraw: vec3f = vec3f(0.189,0.157,0.049)*(0.38+0.62*gustLit)*(0.46+0.54*sh);
                    var silverPlume: vec3f = vec3f(1.417,0.913,0.483)*sBoost*(0.19+0.81*sh);
                    var base: vec3f = mix(rootShadow,oliveStalk,smoothstep(0.0,0.3,u));
                    base = mix(base,warmStraw,smoothstep(0.261,0.671,u));
                    var blade: vec3f = mix(base,silverPlume,head*(0.171+0.431*glint));
                    blade *= (0.451+0.417*face+0.311*fibers)*(0.377+0.66*smoothstep(-0.031,0.691,h));
                    blade += vec3f(1.371,0.871,0.317)*sh*(0.067+2.291*backLight)*sq(tip*gustLit)*(0.17+head);
                    blade *= (0.471+0.731*sq(a)+0.211*b)*(0.651+0.519*seed);
                    color += trans*cover*blade;
                    trans *= 1.0-cover;
                    if (trans<0.5) { depth = min(depth,d); }
                }
            }
        }
    }
    color += trans*back.rgb;
    var delta: vec3f = rd-sun();
    var angle: f32 = atan2(delta.y,delta.x+0.00001);
    var star: f32 = pow(abs(cos(angle*6.0)),19.0)*exp(-21.73*axis);
    if (star>0.0001 && moved) {
        // No star where a stone or the slope hides the sun.
        var seen: vec3f = inLens(sun());
        var upright: f32 = 1.0-smoothstep(0.601,1.497,uniforms.resolution.x/uniforms.resolution.y);
        var scale: vec2f = (0.99-0.251*upright)*min(uniforms.resolution.y,uniforms.resolution.x*1.17)/(uniforms.resolution*rigFov());
        var open: f32 = 0.0;
        for (var k: i32 = 0; k<5; k++) {
            var tap: vec2f = seen.xy/max(0.05,seen.z)+0.009*vec2f(f32(k%2)*f32(2-k),f32(1-k%2)*f32(k/2)*f32(3-k));
            var spot: vec2f = clamp(tap*scale+vec2f(0.5),vec2f(0.0),vec2f(0.9999));
            open += 0.2*step(160.0,textureLoad(worldTex,vec2i(spot*vec2f(textureDimensions(worldTex,0))),0).a);
        }
        star *= mix(1.0,open,viewShift);
    }
    var air: f32 = 0.003+0.021*smoothstep(2.911,17.1,depth);
    color += vec3f(2.913,1.411,0.417)*sBoost*(0.197*star+air*backLight);
    return vec4f(color,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
