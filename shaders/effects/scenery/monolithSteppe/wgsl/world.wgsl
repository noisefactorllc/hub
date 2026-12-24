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
@group(0) @binding(1) var stoneTex: texture_2d<f32>;
@group(0) @binding(2) var poseTex: texture_2d<f32>;
@group(0) @binding(3) var weatherTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var vaporTex: texture_2d<f32>;

@group(0) @binding(6) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(7) var<uniform> viewTanHalfFov: f32;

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

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
fn hashCorners(x: vec2i, y: vec2i) -> vec4f {
    var h: vec4u = (vec4u(x.xyxy)*1597334677u) ^ (vec4u(y.xxyy)*3812015801u);
    h = (h ^ (h >> vec4u(16u)))*2246822519u;
    h = (h ^ (h >> vec4u(13u)))*3266489917u;
    return vec4f(h ^ (h >> vec4u(16u))) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var v: vec4f = hashCorners(vec2i(vec2f(i.x,i.x+1.0)),vec2i(vec2f(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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
    var v: vec4f = hashCorners(vec2i(vec2f(a.x,b.x)),vec2i(vec2f(a.y,b.y)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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

// The clouds are drawn around the heading of the view, in columns that close
// after a full turn. x is one column, y the bearing in the middle.
fn compass() -> vec2f {
    if (!moved) { return vec2f(6.28318530718/2061.0,0.281); }
    var aim: vec3f = gaze(vec2f(0.5));
    var grain: f32 = 6.28318530718/2061.0;
    return vec2f(grain,0.281+grain*floor((atan2(aim.x,aim.z+0.00001)-0.281)/grain+0.5));
}

// Remote stones go down behind the ridge. A free eye counts from its own place.
fn sunk(way: vec3f) -> f32 {
    var far: f32 = way.z;
    if (moved) { far = mix(way.z,length(way.xz),viewShift); }
    return 5.71*smoothstep(24.0,34.0,far);
}

// Past the map the open meadow goes on, mirrored, without stones or shadows.
// The shot itself only draws out the edge.
fn foldX(x: f32) -> f32 {
    if (!moved || abs(x)<16.0) { return x; }
    var m: f32 = 16.0-6.5+abs(x-16.0-13.0*floor((x-16.0)/13.0)-6.5);
    if (x<0.0) { m = -16.0+12.0-abs(-16.0-x-24.0*floor((-16.0-x)/24.0)-12.0); }
    return mix(16.0*(2.0*step(0.0,x)-1.0),m,viewShift);
}

// A high eye sees farther over the steppe.
fn sight(height: f32) -> f32 {
    if (!moved) { return 1.0; }
    return min(5.0,1.0+0.11*max(0.0,height-2.2));
}

fn soil(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(foldX(p.x)*24.0+383.5,0.0,766.998),fract(p.y/24.0)*576.0-0.5);
    var f: vec2f = fract(q);
    var a: vec2i = vec2i(floor(q));
    a.y = (a.y+576)%576;
    var b: vec2i = vec2i(a.x+1,(a.y+1)%576);
    var u: vec4f = mix(textureLoad(landTex,a,0),textureLoad(landTex,vec2i(b.x,a.y),0),f.x);
    var v: vec4f = mix(textureLoad(landTex,vec2i(a.x,b.y),0),textureLoad(landTex,b,0),f.x);
    return mix(u,v,f.y);
}

fn soilDepth(eye: vec3f, ray: vec3f, farT: f32) -> f32 {
    var none: f32 = 180.0;
    var last: f32 = 48.0;
    if (moved) {
        none = 60000.0;
        last = 48.0*sight(eye.y);
    }
    if (ray.y>= -0.0171 && (!moved || eye.y>0.72)) { return none; }
    var a: f32 = (eye.y-0.683)/(-ray.y);
    if (moved) { a = max(0.05,(eye.y-0.683)/max(0.001,-ray.y)); }
    var previous: f32 = a;
    for (var i: i32 = 0; i<112; i++) {
        if (a>farT || a>last) { break; }
        var p: vec3f = eye+ray*a;
        var gap: f32 = p.y-soil(p.xz).x;
        if (gap<0.0027) {
            for (var j: i32 = 0; j<4; j++) {
                var m: f32 = 0.5*(a+previous);
                var h: vec3f = eye+ray*m;
                if (h.y-soil(h.xz).x>0.0027) { previous = m; }
                else { a = m; }
            }
            return a;
        }
        previous = a;
        a += max(0.011+0.0017*a,gap/max(0.1,0.361-ray.y));
    }
    return none;
}
fn storm(p: vec2f) -> vec4f {
    var grid: vec2f = compass();
    var az: f32 = p.x-grid.y;
    az -= 6.28318530718*floor(az/6.28318530718+0.5);
    var q: vec2f = clamp(vec2f(az/grid.x+448.0,(p.y+0.021)*(288.0/0.811))-vec2f(0.5),vec2f(0.0),vec2f(894.997,286.997));
    var a: vec2i = vec2i(q);
    var f: vec2f = fract(q);
    var u: vec4f = mix(textureLoad(weatherTex,a,0),textureLoad(weatherTex,a+vec2i(1,0),0),f.x);
    var v: vec4f = mix(textureLoad(weatherTex,a+vec2i(0,1),0),textureLoad(weatherTex,a+vec2i(1),0),f.x);
    return mix(u,v,f.y);
}
fn sky(ray: vec3f, x: f32) -> vec3f {
    var sBoost: f32 = 0.60+0.58*uniforms.sunlight;
    var up: f32 = sat(ray.y);
    var h: f32 = ray.y/max(0.31,length(ray.xz));
    var sunDir: vec3f = sun();
    var sunDot: f32 = sat(dot(ray,sunDir));
    var delta: vec2f = vec2f(x+0.08976,h-0.09861);
    var dist: f32 = length(delta);
    var zenCol: vec3f = vec3f(0.036,0.095,0.245);
    var midCol: vec3f = mix(vec3f(0.14,0.22,0.36),vec3f(0.361,0.301,0.271)*sBoost,pow(sunDot,7.8));
    var horCol: vec3f = mix(vec3f(0.321,0.311,0.331),vec3f(0.713,0.459,0.217)*sBoost,pow(sunDot,2.35));
    var c: vec3f = mix(horCol,midCol,smoothstep(0.008,0.231,up));
    c = mix(c,zenCol,smoothstep(0.161,0.491,up));
    var angular: f32 = atan2(delta.y,delta.x+0.000001);
    var fan: f32 = 0.5+0.317*sin(13.0*angular+0.4)+0.317*cos(23.0*angular-0.9);
    var sunRays: f32 = pow(sat(fan),2.4)*exp(-6.71*dist);
    c += vec3f(0.95,0.62,0.26)*sunRays*0.271*sBoost;
    c += vec3f(0.31,0.18,0.06)*pow(sunDot,12.0)*0.28*sBoost;
    c += vec3f(1.35,0.88,0.42)*pow(sunDot,95.0)*0.387*sBoost;
    if (h>0.011) {
        var cloud: vec4f = storm(vec2f(x,h));
        var flow: vec2f = vec2f(sin(wave())*0.071,cos(wave())*0.041);
        var feather: f32 = fbm4Clean(vec2f(x,h)*vec2f(97.1,207.3)+flow*31.3);
        var back: vec3f = cloud.rgb*(0.89+0.23*feather)+cloud.w*c;
        var lane: vec2f = vec2f(x,h)*vec2f(6.17,23.37)+flow;
        var web: f32 = fbm4Clean(lane);
        var n: f32 = fbm4Clean(lane*2.41+vec2f(web,-web)*1.631);
        var deck: f32 = 0.131+0.097*cos(4.11*x-1.791)+0.041*n;
        var body: f32 = bell((h-deck)*16.31);
        var fringe: f32 = smoothstep(0.317,0.671,web+0.241*n+0.079*feather)*body;
        var halo: f32 = bell((web+0.171*n-0.449)*13.73);
        var fire: f32 = exp(-5.971*dist)*uniforms.sunlight;
        var cirrus: vec3f = mix(vec3f(0.041,0.069,0.117),vec3f(0.411,0.459,0.477),n);
        cirrus += vec3f(1.671,0.813,0.191)*fire*(0.297+halo);
        var weight: f32 = smoothstep(0.19,0.43,abs(x+0.031));
        back = mix(back,cirrus,fringe*(0.28+0.621*weight)*smoothstep(0.013,0.077,dist));
        back += vec3f(1.37,0.813,0.471)*body*halo*fire*(0.311+feather);
        back += vec3f(0.091,0.141,0.211)*web*cloud.w;
        var window: f32 = bell((x+0.427)*5.53)*bell((h-0.271+0.057*web)*8.317);
        back += vec3f(1.217,0.893,0.563)*window*sq(0.331+web*0.391+n*0.519);
        var zenith: vec3f = mix(c*vec3f(0.81,0.917,0.971),vec3f(0.197,0.231,0.279),0.171+0.57*web);
        zenith *= 0.437+0.891*n+0.31*feather;
        if (moved && h>0.591) {
            // Overhead the uniforms.clouds lie flat, the bearings would run together there.
            var lying: vec2f = ray.xz/max(0.25,ray.y)*7.1+flow;
            var cover: f32 = fbm4Clean(lying);
            var fleece: f32 = fbm4Clean(lying*2.41+vec2f(cover,-cover)*1.631);
            var dome: vec3f = mix(c*vec3f(0.81,0.917,0.971),vec3f(0.197,0.231,0.279),0.171+0.57*cover)*(0.437+0.891*fleece+0.31*fbm4Clean(lying*9.3));
            zenith = mix(zenith,dome,viewShift);
        }
        c = mix(back,zenith,smoothstep(0.591,0.791,h));
    }
    var aperture: f32 = 0.223+0.217*noise2(vec2f(17.13*cos(angular),17.13*sin(angular)))+0.071*cos(73.0*angular);
    c += vec3f(0.311,0.161,0.059)*exp(-13.17*dist)*sBoost*aperture;
    c += vec3f(4.713,2.119,0.817)*bell(dist*49.1)*uniforms.sunlight;
    c += vec3f(14.31,11.71,7.331)*(1.0-smoothstep(0.008,0.013,dist))*uniforms.sunlight;
    return c;
}
fn horizon(ray: vec3f, light: vec3f, az: f32) -> vec3f {
    var h: f32 = ray.y;
    if (h>0.057) { return light; }
    var col: vec3f = light;
    var facing: f32 = pow(sat(dot(ray,sun())),5.11);
    for (var i: i32 = 0; i<6; i++) {
        var k: f32 = f32(i);
        var x: f32 = az*(2.11+0.611*k)+k*5.71;
        var terrain: f32 = fbm4Clean(vec2f(x,9.7+k));
        var ridge: f32 = 0.019-0.0131*k+0.051*(terrain-0.5)+0.009*sin(x*2.41)+0.0027*(noise2(vec2f(x*41.0,k))-0.51);
        var lightGap: f32 = smoothstep(0.001,0.017,ridge-h);
        var key: f32 = sat(0.103+0.87*facing+0.071*sin(x*3.73));
        var valley: vec3f = mix(vec3f(0.061,0.104,0.161),vec3f(0.389,0.241,0.077),key);
        valley *= (0.531+0.43*terrain+0.33*lightGap);
        var glow: f32 = exp(-sq(0.133*k+0.29))*(0.133+0.547*uniforms.haze);
        var dust: vec3f = mix(vec3f(0.171,0.217,0.271),vec3f(1.113,0.663,0.261),facing);
        var t: f32 = 1.0-smoothstep(ridge-0.0031,ridge+0.0013,h);
        col = mix(col,mix(valley,dust,glow),t);
    }
    var row: f32 = h+0.00171*cos(23.11*az+0.713*h);
    var field: f32 = 0.537+0.511*fbm4Clean(vec2f(az*121.7,h*913.1))+0.473*fbm4Clean(vec2f(az*9.71,row*571.31));
    return col*mix(1.0,field,1.0-smoothstep(-0.051,0.021,h));
}

fn localSpace(p: vec3f, yaw: f32) -> vec3f {
    var q: vec2f = turn(p.xz,-yaw);
    return vec3f(q.x,p.y,q.y);
}
// Plane intersections define torn shoulders, chamfered edges and
// flat facets. A second, finer displacement opens the frost joints.
fn granite(p: vec3f, size: vec4f, id: i32) -> f32 {
    var seed: f32 = size.w;
    var q: vec3f = p;
    var v: f32 = 0.5+0.5*p.y/size.y;
    var flare: f32 = 0.0;
    var tilt: f32 = 0.137*(seed-0.477);
    if (id>=3 && id<10) { tilt = 0.209*(seed-0.471)+0.039*sin(f32(id)*3.97); }
    if (id==2) {
        tilt = 0.0;
        q.y -= 0.027*p.x-0.013*p.z+0.071*(1.0-sq(p.x/size.x))+0.041*sin(3.81*p.x+0.57)+0.013*sin(9.91*p.x+1.41*p.z);
        q.z += 0.029*p.x+0.041*cos(2.73*p.x);
        flare = 0.063*sin(2.373*p.x-0.871);
    } else {
        q.x -= p.y*tilt;
        q.z += 0.071*p.y*(seed-0.68);
        flare = 0.047-0.081*v*v+0.101*bell(v*5.11)+0.037*cos(p.y*4.13+seed*6.31);
    }
    var x: f32 = abs(q.x+0.039*q.z)-size.x-flare;
    var y: f32 = abs(q.y-p.x*tilt)-size.y;
    var z: f32 = abs(q.z+0.127*q.x)-size.z-0.73*flare;
    var h: f32 = max(max(x,y),z);
    if (id==2) {
        var shoulder: f32 = 0.251+0.043*cos(4.71*q.x);
        h = max(h,0.719*(z+y+shoulder));
        h = max(h,0.677*(x+z+0.271)+0.277*y);
    } else {
        h = max(h,0.667*(x+0.173)+0.531*(z+0.13)+0.377*(y+0.091));
    }
    h = max(h,0.711*(x+z+0.191+0.093*seed));
    h = max(h,0.817*y+0.579*(x+0.171));
    h = max(h,0.647*(y+z+0.141));
    var bank: f32 = 0.211+0.121*seed;
    h = max(h,0.737*x-0.653*q.z+0.293*y+0.61*bank-0.453*size.z);
    if (id!=2) {
        h = max(h,q.z*0.791+0.587*x+0.207*p.y-0.866*size.z-0.091);
        h = max(h,-0.311*q.x+0.711*z+0.673*y-0.059);
        h = max(h,0.581*q.x+0.17*q.y+0.81*q.z-0.891*size.x-0.181);
    }
    if (h>0.139) { return h-0.076; }
    var uv: vec2f = vec2f(q.x+0.3*q.y,q.z+0.617*q.y)+vec2f(27.311*seed);
    var flake: f32 = noise2(uv*2.117);
    var cleft: f32 = abs(noise2(q.zy*1.73+vec2f(flake*0.411,seed+0.591*q.x))-0.51);
    var chip: f32 = noise2(vec2f(q.x-0.711*q.z,q.y+0.511*q.z)*8.971);
    var lift: f32 = 0.103*abs(flake-0.491)+0.061*cleft+0.023*chip-0.047;
    if (id==2) { lift *= 0.911+0.271*p.y; }
    return h+lift;
}
fn facet(p: vec3f, size: vec4f, id: i32) -> vec3f {
    // The slope from the four corners of a tetrahedron, by one call. Direct3D would
    // write out a loop whose length it knows.
    var g: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var k: vec3f = vec3f(0.004,-0.004,-0.004);
        if (i==1) { k = vec3f(-0.004,-0.004,0.004); }
        if (i==2) { k = vec3f(-0.004,0.004,-0.004); }
        if (i==3) { k = vec3f(0.004); }
        g += k*granite(p+k,size,id);
    }
    return normalize(g+vec3f(0.0000001));
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    // Match texel weights before differencing the stone relief.
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Folded strata carry deep cleavage and denser pits at a finer scale.
fn crust(q: vec3f, seed: f32) -> vec4f {
    var r: vec3f = q+vec3f(seed*4.731);
    var base: f32 = volumeAt(r*0.417).x;
    // Sample a skewed, unbounded lattice for the fine relief. The
    // storm volume repeats too soon for the rock's short wavelengths.
    var sheet: vec2f = vec2f(r.x+0.677*r.z,r.y-0.571*r.x+0.317*r.z);
    var grit: f32 = noise2(sheet*39.117+vec2f(1.173*base));
    var grain: f32 = volumeAt(r*1.917+vec3f(0.13*base)).x;
    var vein: f32 = volumeAt(q*vec3f(0.591,0.157,0.479)+vec3f(seed+base*0.091)).x;
    var chip: f32 = abs(vein+0.071*(grain-0.51)-0.531);
    var vCrack: f32 = bell(chip*61.1);
    var fissure: f32 = max(bell((grain-0.531)*19.31)*0.34,vCrack);
    var lift: f32 = 0.047*base+0.019*grain+0.011*grit-0.013*fissure;
    return vec4f(lift,base,grain,fissure);
}
fn mineral(hp: vec3f, ray: vec3f, index: i32, d: f32) -> vec3f {
    var item: vec4f = textureLoad(poseTex,vec2i(index,0),0);
    var size: vec4f = textureLoad(poseTex,vec2i(index,1),0);
    var id: i32 = index%14;
    var drop: f32 = sunk(item.xyz-station());
    var q: vec3f = localSpace(hp-item.xyz+vec3f(0.0,drop,0.0),item.w);
    var normal: vec3f = facet(q,size,id);
    var seed: f32 = size.w;
    var e: f32 = 0.0021+0.000397*d;
    // The crust at the place and one step along each axis, by one call.
    var b: vec4f = vec4f(0.0);
    var db: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<4; i++) {
        var at: vec3f = q;
        if (i==1) { at.x += e; }
        if (i==2) { at.y += e; }
        if (i==3) { at.z += e; }
        var relief: vec4f = crust(at,seed);
        if (i==0) { b = relief; }
        if (i==1) { db.x = relief.x; }
        if (i==2) { db.y = relief.x; }
        if (i==3) { db.z = relief.x; }
    }
    db -= vec3f(b.x);
    var g: vec3f = db/e;
    var cone: f32 = d*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x);
    var detail: f32 = 1.0-smoothstep(0.007,0.043,cone);
    var n: vec3f = normalize(localSpace(normal-(0.329+0.371*detail)*(g-normal*dot(normal,g)),-item.w));
    var uvFront: vec2f = q.xy;
    var uvSide: vec2f = q.zy;
    var bw: vec3f = pow(abs(normal),vec3f(4.0));
    bw /= max(0.0001,bw.x+bw.y+bw.z);
    var baseGrain: f32 = b.y;
    var midGrain: f32 = b.z;
    var fissure: f32 = b.w;
    var axis: vec3f = q*74.71+vec3f(0.913*baseGrain,1.571*midGrain,-0.71*baseGrain);
    var grit: f32 = bw.x*noise2(turn(axis.yz,0.871))+bw.y*noise2(turn(axis.xz,-0.371))+bw.z*noise2(turn(axis.xy,0.481));
    var microGrit: f32 = mix(0.5,grit,detail);
    var lAmt: f32 = uniforms.lichen;
    var graniteDark: vec3f = vec3f(0.137, 0.116, 0.097);
    var graniteMid: vec3f = vec3f(0.347, 0.307, 0.251);
    var granitePale: vec3f = vec3f(0.557, 0.49, 0.397);
    var rockCol: vec3f = mix(graniteDark, graniteMid, sat(baseGrain * 0.52 + midGrain * 0.48));
    rockCol = mix(rockCol, granitePale, smoothstep(0.52, 0.86, midGrain * 0.62 + microGrit * 0.38) * 0.62);
    rockCol *= (1.0 - fissure * 0.42) * (0.84 + 0.32 * microGrit);

    // Bold irregular crusty sage-olive & warm ochre-rust steppe uniforms.lichen colonies
    var lichenField: f32 = fbm4Clean(uvFront * 2.6 + vec2f(baseGrain * 1.9, midGrain)) * bw.z
                      + fbm4Clean(uvSide * 2.6 + vec2f(midGrain, -baseGrain * 1.7)) * (1.0 - bw.z);
    var sageMask: f32 = smoothstep(0.47, 0.53, lichenField + (microGrit - 0.5) * 0.18) * sqrt(lAmt);
    var rustMask: f32 = smoothstep(0.514, 0.571, midGrain * 0.58 + lichenField * 0.42) * lAmt;
    rockCol = mix(rockCol, vec3f(0.401, 0.419, 0.291), sageMask * 0.84);
    rockCol = mix(rockCol, vec3f(0.599, 0.339, 0.129), rustMask * 0.72);

    var u: f32 = (hp.y-hill(hp.xz));
    var contact: f32 = 0.281+0.719*smoothstep(0.0,0.731,u);
    if (id<2) { contact *= 0.371+0.629*smoothstep(0.01,0.33,size.y-q.y); }
    if (id==2) { contact *= 0.31+0.69*smoothstep(-0.93,0.141,n.y); }
    var speck: vec3f = q*vec3f(33.7,38.43,41.73)+vec3f(grit+1.71*midGrain);
    var quartz: f32 = bw.x*noise2(turn(speck.yz,-0.37))+bw.y*noise2(turn(speck.xz,0.81))+bw.z*noise2(turn(speck.xy,-0.61));
    var sparkle: f32 = mix(0.5,quartz,detail);
    var direct: f32 = sat(dot(n,sun()));
    var edge: f32 = pow(1.0-sat(-dot(n,ray)),2.9)*smoothstep(-0.171,0.471,dot(n,sun()));
    var skyAmb: vec3f = mix(vec3f(0.241,0.177,0.117),vec3f(0.597,0.681,0.797),sat(0.611*n.y+0.43));
    var sunLit: vec3f = vec3f(3.73,1.871,0.639)*pow(direct,0.81)*(0.39+0.87*uniforms.sunlight);
    var spec: vec3f = vec3f(0.813,0.517,0.339)*pow(sat(dot(n,normalize(sun()-ray+vec3f(0.000011)))),9.0)*sparkle;
    var tuft: f32 = smoothstep(0.37,0.61,microGrit)*sageMask;
    rockCol += vec3f(0.139,0.147,0.077)*tuft*sat(0.391+n.y);
    rockCol *= (0.497+1.177*sparkle)*(1.0-0.51*fissure);
    return (rockCol*(skyAmb+sunLit)+spec+edge*vec3f(0.317,0.171,0.073))*contact;
}
fn dryEarth(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var ground: vec4f = soil(p.xz);
    var e: vec2f = vec2f(0.031,0.0);
    var normal: vec3f = normalize(vec3f(ground.x-soil(p.xz+e).x,e.x,ground.x-soil(p.xz+e.yx).x));
    var green: f32 = ground.y;
    var lit: f32 = ground.z;
    var tussock: f32 = ground.w;
    var grit: f32 = tile(p.xz*29.0,vec2f(4096.0,696.0));
    var flake: f32 = tile(p.xz*81.0,vec2f(4096.0,1944.0));
    var fur: f32 = tile(p.xz*vec2f(73.0,15.0)+vec2f(1.91*grit),vec2f(4096.0,360.0));
    var key: f32 = sat(0.211+dot(normal,sun()))*lit;
    var loam: vec3f = mix(vec3f(0.039,0.043,0.009),vec3f(0.241,0.203,0.071),sat(0.091+0.397*grit+0.711*flake-0.161*fur));
    var pebbles: vec3f = mix(vec3f(0.027,0.023,0.017),vec3f(0.31,0.277,0.221),key);
    loam = mix(loam,pebbles,smoothstep(0.679,0.931,grit));
    var gust: f32 = sin(cp(p.z)*7.0+0.711*p.x+1.37*grit+2.0*wave());
    var glint: f32 = smoothstep(0.517,0.913,0.691*fur+0.511*tussock+0.11*uniforms.wind*gust);
    var shadow: vec3f = vec3f(0.033,0.067,0.019);
    var stubble: vec3f = mix(shadow,vec3f(0.139,0.183,0.047),sat(ground.w*0.791+0.181*fur));
    var plume: vec3f = vec3f(1.197,0.813,0.341)*glint*sq(tussock)*lit;
    stubble += plume*smoothstep(3.771,11.11,d)*(0.237+0.417*uniforms.sunlight);
    var c: vec3f = mix(loam,stubble,green);
    c *= vec3f(0.319,0.361,0.417)+vec3f(2.493,1.413,0.731)*key*uniforms.sunlight;
    c *= 0.37+0.71*lit;
    return c*(0.237+1.071*flake+0.43*grit+0.611*fur);
}
fn backdrop(rd: vec3f) -> vec3f {
    var az: f32 = atan2(rd.x,rd.z);
    var behind: f32 = abs(az)-2.9415927;
    var far: vec3f = vec3f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        if (i==1) {
            if (behind<=0.0 || !moved) { break; }
            // Behind the shot both ends of the panorama run into each other.
            az -= 6.28318530718*(2.0*step(0.0,az)-1.0);
        }
        // The furthest ridge covers the sky completely below this slope.
        var air: vec3f = vec3f(0.0);
        if (rd.y> -0.0201) { air = sky(rd,az); }
        var seen: vec3f = horizon(rd,air,az);
        if (i==0) { far = seen; } else { far = mix(far,seen,0.5*smoothstep(0.0,0.2,behind)); }
    }
    return far;
}
fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    var ro: vec3f = station();
    var rd: vec3f = gaze(uv);
    var hit: vec2f = textureLoad(stoneTex,vec2i(uv*vec2f(textureDimensions(stoneTex,0))),0).xy;
    var farT: f32 = 48.0;
    var reach: f32 = sight(ro.y);
    var none: f32 = 170.0;
    if (moved) {
        // One dark tone in the ground and in a stone.
        if (ro.y<soil(ro.xz).x || (hit.y>=0.0 && hit.x<0.043)) { return vec4f(0.010,0.009,0.007,0.0); }
        farT = 48.0*reach;
        none = 59000.0;
    }
    if (hit.y>=0.0) { farT = hit.x+0.013; }
    var depth: f32 = soilDepth(ro,rd,farT);
    var c: vec3f = vec3f(0.0);
    if (hit.y>=0.0 && hit.x<depth) {
        depth = hit.x;
        c = mineral(ro+depth*rd,rd,i32(hit.y),depth);
    } else if (depth<none) {
        c = dryEarth(ro+depth*rd,rd,depth);
    }
    // The backdrop stands alone behind all, or fades in over the far steppe.
    var open: f32 = 1.0;
    if (depth<=min(none,160.0) || depth<none-10.0) {
        var glow: f32 = pow(sat(dot(rd,sun())),7.11);
        var hazeCol: vec3f = mix(vec3f(0.211,0.251,0.331),vec3f(0.971,0.531,0.171),glow);
        var fog: f32 = (0.0031+0.013*uniforms.haze)*max(0.0,depth/reach-2.713);
        c = mix(c,hazeCol,1.0-exp(-fog*fog-0.317*fog));
        if (depth<=23.0*reach) { return vec4f(c,depth); }
        open = smoothstep(23.1,35.31,depth/reach);
        if (hit.y>=0.0 && hit.x<=depth) {
            // Lower the remote alignment behind the ridge as the
            // intervening haze thickens, keeping the skyline opaque.
            return vec4f(mix(c,hazeCol,0.519*open),depth);
        }
    }
    return vec4f(mix(c,backdrop(rd),open),depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
