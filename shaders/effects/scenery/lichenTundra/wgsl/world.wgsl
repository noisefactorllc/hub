// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var canopyTex: texture_2d<f32>;
@group(0) @binding(3) var stemsTex: texture_2d<f32>;
@group(0) @binding(4) var rangeTex: texture_2d<f32>;
@group(0) @binding(5) var snowTex: texture_2d<f32>;
@group(0) @binding(6) var depthTex: texture_2d<f32>;
@group(0) @binding(7) var landTex: texture_2d<f32>;
@group(0) @binding(8) var mistTex: texture_2d<f32>;

@group(0) @binding(9) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(10) var<uniform> viewTanHalfFov: f32;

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
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn braid(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

fn camera() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = 0.617*braid(z+1.33)+2.511*(uniforms.drift-0.5)+0.147*sin(t);
    var h: f32 = 1.313+0.719*(uniforms.altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3f(x,h,z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.67,1.537,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.211*uniforms.resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.193*tall),0.073+0.097*(uniforms.altitude-0.51)+0.014*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(uniforms.drift-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn anchor() -> f32 { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = camera();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}

fn gaze(uv: vec2f) -> vec3f {
    if (!rigChanged()) { return viewRay(uv); }
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return rigDirection(viewRay((uv-vec2f(0.5))*rigFov()+vec2f(0.5)),axes[0],axes[1],axes[2]);
}

// The ground repeats every 24 m along the stream. Beyond the map the dry
// tundra at its sides goes on, mirrored, without a second stream. The shot
// itself only draws out the edge of the map.
fn fold(i: i32) -> i32 {
    if (i<0) {
        var m: i32 = (-1-i)%576;
        return i32(floor(f32(min(m,575-m))*leaving()+0.5));
    }
    if (i>1151) {
        var m: i32 = (i-1152)%576;
        return 1151-i32(floor(f32(min(m,575-m))*leaving()+0.5));
    }
    return i;
}

fn around(i: i32) -> i32 {
    var offset: i32 = i-768*(i/768);
    if (offset<0) { return offset+768; }
    return offset;
}

// The corner of the plot of plants around the eye, in whole cells.
fn plot() -> vec2i { return vec2i(floor(station().xz*32.0))-vec2i(256); }

// The mountains stand around the valley. An eye that leaves the shot sees them
// shift, but it never reaches them.
fn astray(way: vec2f) -> vec2f { return way*22.0/sqrt(484.0+dot(way,way)); }

// The map of the mountains follows the heading, in steps that close after a
// full turn. x is one step, y the step in the middle.
fn compass() -> vec2f {
    if (!rigChanged()) { return vec2f(2.431/1536.0,0.0); }
    var aim: vec3f = gaze(vec2f(0.5));
    var wide: f32 = atan2(0.5*uniforms.resolution.x*rigFov()/min(uniforms.resolution.y,1.211*uniforms.resolution.x),1.031)+0.12;
    var grain: f32 = mix(2.431/1536.0,6.28318530718/floor(3970.0/max(1.0,wide/1.2155)),leaving());
    return vec2f(grain,floor(atan2(aim.x,aim.z+0.00001)/grain+0.5));
}

// A high eye sees farther over the tundra.
fn sight(height: f32) -> f32 {
    if (!rigChanged()) { return 1.0; }
    return min(4.7,1.0+0.09*max(0.0,height-2.5));
}

fn fieldAt(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(p.x*32.0+575.5,p.y*32.0-anchor()-0.5);
    if (!rigChanged()) { q = clamp(q,vec2f(0.0),vec2f(1150.999,766.999)); }
    var a: vec2i = vec2i(floor(q));
    var e: vec2i = a+vec2i(1);
    if (rigChanged()) {
        a = vec2i(fold(a.x),around(a.y));
        e = vec2i(fold(e.x),around(e.y));
    }
    var u: vec2f = fract(q);
    var c: vec4f = mix(textureLoad(landTex,a,0),textureLoad(landTex,vec2i(e.x,a.y),0),u.x);
    var b: vec4f = mix(textureLoad(landTex,vec2i(a.x,e.y),0),textureLoad(landTex,e,0),u.x);
    return mix(c,b,u.y);
}
fn clouds(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p)*640.0-vec2f(0.5);
    if (min(uv.x,uv.y)>=0.0 && max(uv.x,uv.y)<639.0) { return textureSampleLevel(mistTex,fieldSampler,fract(p),0.0); }
    var a: vec2i = (vec2i(floor(uv))+vec2i(640))%vec2i(640);
    var b: vec2i = (a+vec2i(1))%vec2i(640);
    var x: vec4f = textureLoad(mistTex,a,0);
    var y: vec4f = textureLoad(mistTex,vec2i(b.x,a.y),0);
    var z: vec4f = textureLoad(mistTex,vec2i(a.x,b.y),0);
    var w: vec4f = textureLoad(mistTex,b,0);
    var f: vec2f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

// Sum the slopes of dispersive capillaries. Opposite sweeps carry
// the small ripples through the wider standing wave at the fork.
fn waterNormal(p: vec2f) -> vec3f {
    var t: f32 = wave();
    var a: f32 = cp(p.y);
    var u: f32 = cos(3.11*p.x+19.0*a-2.0*t+0.57*sin(3.0*a));
    var v: f32 = cos(-9.611*p.x+33.0*a+3.0*t+1.1*u);
    var w: f32 = cos(12.0*p.x+57.0*a-4.0*t+0.71*v);
    var grit: f32 = tile(p*vec2f(13.17,29.0),vec2f(1024.0,696.0))-0.5;
    var fine: f32 = tile(p*vec2f(16.67,49.0)+vec2f(0.39*v,0.39*u),vec2f(1024.0,1176.0))-0.5;
    return normalize(vec3f((u-1.41*v+0.71*w+1.57*fine)*0.0057*uniforms.ripples,1.0,(2.37*u+1.03*v-0.56*w+1.937*grit+0.641*fine)*0.0073*uniforms.ripples));
}
// Clouds in w, and the light of the curtain.
fn curtain(az: f32, h: f32, t: f32) -> vec4f {
    var result: vec4f = vec4f(0.0,0.0,0.0,1.0);
    var polar: vec2f = vec2f(az,asin(min(1.0,h)));
    var cloud: vec4f = clouds(polar*vec2f(0.41,1.37)+vec2f(0.027*cos(t),0.031*sin(t)));
    result.w = 0.931+0.141*cloud.z;
    if (uniforms.aurora>0.0001 && (h<0.8 || !rigChanged())) {
        // Integrate fine rays on a pleated luminous curtain.
        var light: vec3f = vec3f(0.0);
        for (var i: i32 = 0; i<17; i++) {
            var z: f32 = f32(i)/16.0;
            var x: f32 = (az-0.243)*(0.811+0.267*z)-0.081*sin(t)+0.131*z;
            var fiber: vec4f = clouds(vec2f(0.637*x,0.093*z)+vec2f(0.013*cos(2.0*t),0.021*sin(t)));
            var path: f32 = x+0.133*(fiber.y-0.5)+0.041*sin(6.17*x+0.871*cos(t));
            var fold: f32 = path*11.19+1.091*sin(7.11*path-0.97*cos(t))+0.371*sin(t);
            var elevation: f32 = 0.203+0.041*cos(8.31*path+0.67*sin(t))+0.031*sin(17.917*path+0.67*cos(t));
            elevation += 0.067*(fiber.z-0.5)+0.063*(z-0.47);
            var ribbon: f32 = bell((z-0.47-0.213*sin(fold))*5.11);
            var y: f32 = h-elevation;
            var shaft: f32 = smoothstep(-0.021,0.011,y)*exp(-max(y,0.0)*13.73);
            var base: f32 = bell(y*35.0);
            var drape: f32 = 0.471+0.437*fiber.w+0.231*cos(fold+0.77*cos(t));
            var intensity: f32 = 0.39+0.977*bell((x-0.097)*4.711);
            light += (vec3f(0.099,0.461,0.197)*base+vec3f(0.053,0.341,0.241)*shaft)*drape*ribbon*intensity;
        }
        var ray: f32 = 0.439+1.071*noise2(vec2f(az*63.771+h*7.171+0.871*cos(t),1.31+sin(t)));
        result = vec4f(light*uniforms.aurora*ray*0.077*smoothstep(0.081,0.181,h),result.w);
    }
    return result;
}

// One star in some of the cells.
fn starAt(grid: vec2f, t: f32) -> f32 {
    var cell: vec2f = floor(grid);
    var seed: f32 = hashCell(vec2i(cell));
    if (seed<=0.879) { return 0.0; }
    var pos: vec2f = fract(grid)-vec2f(0.5);
    var delta: vec2f = pos-0.61*(vec2f(hashCell(vec2i(cell+vec2f(3.0))),hashCell(vec2i(cell+vec2f(7.0))))-vec2f(0.5));
    return (0.61+0.36*sin(2.0*t+seed*133.0))*exp(-dot(delta,delta)*177.0);
}

fn polarSky(rd: vec3f) -> vec3f {
    var t: f32 = wave();
    var az: f32 = atan2(rd.x,max(0.001,rd.z));
    if (rigChanged()) { az = atan2(rd.x,rd.z+0.000001); }
    var h: f32 = max(0.0,rd.y);
    var glow: f32 = bell((az+0.411)*1.673);
    var notch: f32 = bell((az+0.231)*4.717);
    if (rigChanged()) {
        // Overhead, no direction is warmer than another.
        var flank: f32 = 1.0-leaving()*smoothstep(0.45,0.95,h);
        glow *= flank;
        notch *= flank;
    }
    var low: vec3f = mix(vec3f(0.259,0.231,0.31),vec3f(1.493,0.811,0.511),sat(1.193*glow+0.137*notch));
    var blue: vec3f = mix(vec3f(0.079,0.103,0.176),vec3f(0.129,0.113,0.143),glow);
    var sky: vec3f = mix(low,blue,smoothstep(0.014,0.287,h));
    sky += vec3f(1.091,0.597,0.131)*notch*exp(-h*11.0);
    sky += vec3f(0.141,0.087,0.097)*glow*bell((h-0.182)*9.391);
    sky *= 1.0-0.567*smoothstep(0.191,0.873,h);
    if (h>0.049) {
        var polar: vec2f = vec2f(az,asin(min(1.0,h)));
        var grid: vec2f = polar*83.0;
        var sparkle: f32 = 0.0;
        var over: f32 = 0.0;
        if (rigChanged()) {
            // The cells close after a full turn. Overhead they lie flat.
            var turned: f32 = leaving();
            grid.x = az*mix(83.0,83.0788803,turned);
            over = turned*smoothstep(0.62,0.82,polar.y);
        }
        if (over<1.0) { sparkle = starAt(grid,t); }
        if (over>0.0) { sparkle = mix(sparkle,starAt(rd.xz*166.0/(1.0+h)+vec2f(500.0),t),over); }
        sky += vec3f(0.73,0.79,1.0)*uniforms.stars*sparkle*smoothstep(0.057,0.39,h);
        var veil: vec4f = curtain(az,h,t);
        var behind: f32 = abs(az)-2.9815927;
        if (behind>0.0 && rigChanged()) {
            // Behind the shot both ends of the sky run into each other.
            veil = mix(veil,curtain(az-6.28318530718*(2.0*step(0.0,az)-1.0),h,t),0.5*smoothstep(0.0,0.16,behind));
        }
        if (over>0.0) { veil.w = mix(veil.w,1.0,over); }
        sky *= veil.w;
        sky += veil.rgb;
    }
    return sky;
}
fn ridgeHeight(column: i32, row: i32, f: f32) -> vec4f {
    var lo: vec2i = vec2i(column,clamp(row,0,191));
    return mix(textureLoad(rangeTex,lo,0),textureLoad(rangeTex,lo+vec2i(1,0),0),f);
}

// Where the shot sees a point of the mountains, as a share of the width of its
// map and as a height. z is 1 for what lies ahead of the shot, 0 behind it.
fn fromShot(rd: vec3f, r: f32) -> vec3f {
    var eye: vec3f = station();
    var shot: vec3f = camera();
    var way: vec2f = astray(eye.xz-shot.xz)+rd.xz*(r/max(0.0001,length(rd.xz)));
    var az: f32 = atan2(way.x,way.y+0.000001);
    var a: f32 = abs(az);
    var ahead: f32 = 1.0-smoothstep(1.2155,1.71,a);
    // Behind the shot the pattern runs back, so it closes.
    if (a>1.2155) { a = 0.6310944*(3.14159265-a); }
    var rise: f32 = (eye.y+rd.y*(r/max(0.0001,length(rd.xz)))-shot.y)/max(3.0,length(way));
    return vec3f(0.5+(2.0*step(0.0,az)-1.0)*a/2.431,rise/sqrt(1.0+rise*rise),ahead);
}

fn ridgeLight(ix: i32, iz: i32, u: f32, field: vec4f, rd: vec3f, r: f32) -> vec3f {
    var across: f32 = ridgeHeight(ix+1,iz,u).y-ridgeHeight(ix-1,iz,u).y;
    var along: f32 = ridgeHeight(ix,iz+1,u).y-ridgeHeight(ix,iz-1,u).y;
    var n: vec3f = normalize(vec3f(-across/(0.003166*r),1.0,-along/1.14));
    var x: f32 = (f32(ix)+0.5+u)/1536.0;
    var rise: f32 = rd.y;
    var ahead: f32 = 1.0;
    var side: f32 = n.x;
    var dawn: f32 = 0.0;
    if (rigChanged()) {
        // The pattern stays on the rock when the eye moves.
        var seen: vec3f = fromShot(rd,r);
        x = seen.x;
        rise = seen.y;
        ahead = seen.z;
        side = n.x*(2.0*ahead-1.0);
        dawn = -0.476*n.z*(1.0-ahead);
    }
    var strata: f32 = 0.073*sin(21.1*x+1.7)+0.039*sin(47.19*x);
    var face: vec2f = vec2f(x,rise)*vec2f(31.7,21.0);
    var fold: vec4f = clouds(face*0.41);
    var ice: vec4f = clouds(vec2f(face.x*0.937+face.y*0.27+0.086*fold.y,face.y*0.44));
    var fiss: f32 = (face.x+0.211*face.y+0.371*fold.z)*2.71;
    var wind: vec4f = clouds(vec2f(fiss,rise+1.17*strata));
    var gully: f32 = 1.0-abs(wind.y*2.0-1.0);
    var high: f32 = smoothstep(0.019,0.119,field.x);
    var deposits: f32 = (0.19*n.y+0.091*n.x+0.14*field.w+0.217*fold.z+0.227*gully+0.171*ice.w+0.173*wind.w);
    var snow: f32 = smoothstep(0.639,0.853,deposits)*field.z*high*(0.271+0.837*smoothstep(0.371,0.693,fold.x+0.33*ice.z));
    var rib: f32 = 0.44*face.x+face.y+0.216*fold.z+0.211*wind.z;
    var snowbank: f32 = smoothstep(0.717,0.937,0.871*clouds(vec2f(rib*0.493,0.09*face.x)).w+0.31*gully);
    snow = sat(snow+snowbank*field.z*high*smoothstep(0.337,0.651,x));
    var sun: f32 = sat(0.31+0.617*n.y-0.476*side+dawn);
    var fissure: f32 = sat(0.31*fold.y+0.33*ice.w+0.29*ice.z+0.19*gully);
    var rock: vec3f = mix(vec3f(0.023,0.027,0.041),vec3f(0.086,0.071,0.067),fissure);
    var frost: vec3f = vec3f(0.369,0.393,0.464)*(0.37+0.613*ice.z);
    var color: vec3f = mix(rock,frost,snow)*(0.511+0.823*sun);
    color += vec3f(0.097,0.053,0.037)*sun*high*pow(sat(side*-1.0),3.0);
    // Exposed schist, moraine and outwash fans at the foot of the pass.
    var glow: f32 = bell((x-0.361)*6.11)*ahead;
    var mistY: f32 = rd.y+0.017;
    var atlas: vec2f = vec2f(x+0.000331*r,rise);
    var fan: vec4f = clouds(atlas*vec2f(1.917,6.31)+0.017*fold.xy);
    var heath: vec4f = clouds(atlas*vec2f(7.11,31.17)+0.073*fan.xy);
    var wash: f32 = sat(0.291*fan.z+0.393*heath.y+0.319*wind.w+0.327*ice.z);
    var edge: f32 = 0.013+0.171*abs(x-0.411)+0.071*(fan.z-0.5);
    var base: f32 = smoothstep(-0.011,0.036,edge-rise);
    var warm: f32 = smoothstep(0.317,0.673,fan.x+0.171*(heath.z-0.53));
    var scree: vec3f = mix(vec3f(0.034,0.029,0.037),vec3f(0.171,0.091,0.053),warm*wash);
    scree *= (0.517+0.721*heath.w)*(0.419+0.867*sun);
    color = mix(color+vec3f(0.007,0.017,0.037)*high,scree,base*0.731);
    var valleyFloor: f32 = 0.006+0.043*(fan.z-0.51)+0.031*(heath.x-0.5);
    var plain: f32 = 1.0-smoothstep(valleyFloor-0.033,valleyFloor+0.007,rise);
    var flats: vec3f = mix(vec3f(0.021,0.019,0.017),vec3f(0.197,0.111,0.049),sq(wash));
    color = mix(color,flats*(0.37+0.817*heath.w),plain);
    var vapour: f32 = bell((mistY-0.023*fan.z-0.057*abs(x-0.419))*73.1);
    if (rigChanged()) { vapour *= 1.0-smoothstep(2.5,7.0,station().y); }
    var fog: f32 = sat((r-36.0)*0.00173)+vapour*(0.157+0.597*heath.y)*(0.29+0.619*glow);
    var air: vec3f = mix(vec3f(0.197,0.163,0.237),vec3f(0.27,0.237,0.251),glow);
    return mix(color,air,sat(fog));
}

fn valley(dir: vec3f) -> vec4f {
    var h: f32 = dir.y/max(0.31,length(dir.xz));
    var az: f32 = atan2(dir.x,max(0.0001,dir.z));
    var top: f32 = 0.369;
    if (rigChanged()) { top = 0.9; }
    var px: f32 = clamp((az/2.431+0.5)*1536.0-0.5,1.0,1533.99);
    if (rigChanged()) {
        var grid: vec2f = compass();
        az = atan2(dir.x,dir.z+0.000001)-grid.y*grid.x;
        az -= 6.28318530718*floor(az/6.28318530718+0.5);
        px = clamp(az/grid.x+767.5,1.0,1533.99);
    }
    var ix: i32 = i32(px);
    var f: f32 = fract(px);
    // Find the row first. Its light and the sky are then taken in one place.
    var row: i32 = -1;
    var p: vec4f = vec4f(0.0);
    if (h<=top) {
        for (var j: i32 = select(0,1,uniforms.resolution.x<0.0); j<12 && row<0; j++) {
            var high: vec4f = max(textureLoad(snowTex,vec2i(ix,j),0),textureLoad(snowTex,vec2i(ix+1,j),0));
            if (h<=high.w) {
                for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<16 && row<0; i++) {
                    if (h<=high[i/4]) {
                        p = ridgeHeight(ix,j*16+i,f);
                        if (h<=p.x) { row = j*16+i; }
                    }
                }
            }
        }
    }
    var color: vec3f = vec3f(0.0);
    var above: vec3f = dir;
    var r: f32 = 60000.0;
    var lost: f32 = 1.0;
    if (row>=0) {
        r = 22.0+(f32(row)+0.5)*0.57;
        lost = 0.0;
        if (rigChanged()) {
            // Between two rows the slope is even.
            if (row>0) {
                var before: f32 = ridgeHeight(ix,row-1,f).x;
                r -= 0.57*leaving()*(1.0-sat((h-before)/max(0.00001,p.x-before)));
            }
            // From above, the land beyond the mountains is lost in the haze.
            lost = smoothstep(4.0,15.0,station().y)*smoothstep(70.0,130.0,r);
            above = vec3f(dir.x,min(0.0,dir.y),dir.z);
        }
        color = ridgeLight(ix,row,f,p,dir,r);
    }
    if (lost>0.0) { color = mix(color,polarSky(above),lost); }
    return vec4f(color,r);
}
fn tundra(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var q: vec2f = p.xz;
    var field: vec4f = fieldAt(q);
    var dx: f32 = fieldAt(q-vec2f(0.029,0.0)).x-fieldAt(q+vec2f(0.029,0.0)).x;
    var dz: f32 = fieldAt(q-vec2f(0.0,0.029)).x-fieldAt(q+vec2f(0.0,0.029)).x;
    var n: vec3f = normalize(vec3f(dx,0.058,dz));
    var fine: f32 = tile(q*vec2f(39.711,39.0),vec2f(4096.0,936.0));
    var grain: f32 = tile(q*vec2f(89.173,87.0),vec2f(4096.0,2088.0));
    var mat: f32 = tile(q*vec2f(6.781,7.0),vec2f(512.0,168.0));
    var dry: f32 = smoothstep(0.021,0.143,p.y);
    var lobe: f32 = smoothstep(0.216,0.813,0.479*fine+0.621*grain);
    var clump: f32 = sat(0.229+0.53*fine+0.471*mat);
    var peat: vec3f = mix(vec3f(0.013,0.009,0.009),vec3f(0.084,0.057,0.027),clump);
    var heather: vec3f = mix(vec3f(0.113,0.071,0.026),vec3f(0.381,0.123,0.025),lobe);
    var leaf: vec3f = mix(vec3f(0.113,0.013,0.009),vec3f(0.631,0.039,0.013),lobe);
    var moss: vec3f = mix(vec3f(0.131,0.141,0.09),vec3f(0.621,0.657,0.518),lobe);
    var gravel: vec3f = mix(vec3f(0.019,0.019,0.027),vec3f(0.199,0.201,0.217),lobe);
    var color: vec3f = mix(peat,heather,uniforms.foliage*mat);
    color = mix(color,leaf,field.z*uniforms.foliage*clump);
    color = mix(color,moss,sat(field.y*uniforms.lichen*clump*1.297));
    var seed: f32 = tile(q*vec2f(21.017,23.0),vec2f(1024.0,552.0));
    var shale: f32 = 1.0-smoothstep(0.091,0.153,abs((fine-grain)*0.231+seed-0.517));
    gravel *= 0.57+0.553*shale;
    gravel += vec3f(0.141,0.117,0.113)*pow(sat(fine*grain),3.0);
    color = mix(color,gravel,field.w);
    color = mix(peat*0.39+gravel*0.31,color,dry);
    var direct: f32 = sat(dot(n,normalize(vec3f(-0.47,0.411,0.831))));
    var grazing: f32 = pow(1.0-sat(-dot(n,ray)),3.0);
    var light: vec3f = vec3f(0.279,0.329,0.329)*(0.33+0.667*n.y)+vec3f(0.633,0.417,0.219)*direct;
    color *= light*(0.673+0.791*grain+0.23*fine);
    color += vec3f(0.117,0.079,0.049)*grazing*direct;
    color += vec3f(0.083,0.053,0.017)*smoothstep(3.0,9.31,d)*field.z*direct*grain;
    var rocky: f32 = smoothstep(0.197,0.741,field.w);
    color += vec3f(0.146,0.107,0.093)*rocky*grazing*grain;
    return color;
}
// Traverse the near canopy in world space. Each stand carries
// forked reindeer lichen, paired bearberry leaves or a bent sedge.
// The rows are crossed along the axis the ray follows most. Quarter counts
// the right angles between that axis and the shot.
fn toRows(v: vec2f, quarter: i32) -> vec2f {
    if (quarter==1) { return vec2f(-v.y,v.x); }
    if (quarter==2) { return vec2f(-v.x,-v.y); }
    if (quarter==3) { return vec2f(v.y,-v.x); }
    return v;
}

fn standAt(i: i32, row: i32, quarter: i32) -> vec2i {
    if (quarter==1) { return vec2i(row,-1-i); }
    if (quarter==2) { return vec2i(-1-i,-1-row); }
    if (quarter==3) { return vec2i(-1-row,i); }
    return vec2i(i,row);
}

// Traverse the near canopy in world space. Each stand carries
// forked reindeer lichen, paired bearberry leaves or a bent sedge.
fn plantRows(origin: vec3f, way: vec3f, backdrop: vec3f, limit: f32, fromSide: bool) -> vec3f {
    if (limit>8.331) { return backdrop; }
    var eye: vec3f = origin;
    var ray: vec3f = way;
    var quarter: i32 = 0;
    var corner: vec2i = vec2i(-256,0);
    var square: f32 = 1.0;
    var base: f32 = anchor();
    if (rigChanged()) {
        var turned: f32 = leaving();
        if (fromSide) {
            quarter = 1;
            if (way.x<0.0) { quarter = 3; }
        } else if (way.z<0.0) { quarter = 2; }
        var stand: vec2f = origin.xz;
        var to: vec2f = way.xz;
        var plan: f32 = length(to);
        var lean: f32 = turned*max(0.0,1.1-plan/max(0.0001,-way.y));
        if (way.y<0.0 && plan>0.0001) {
            // Seen from above, the plants lie down away from the eye.
            var tilt: vec2f = to*(-way.y*lean/plan);
            stand -= tilt*limit;
            to += tilt;
        }
        var p: vec2f = toRows(stand,quarter);
        var q: vec2f = toRows(to,quarter);
        eye = vec3f(p.x,origin.y,p.y);
        ray = vec3f(q.x,way.y,q.y);
        corner = plot();
        base = 0.0;
        // Every plant turns its face to the eye.
        square = mix(1.0,ray.z/max(0.0001,length(ray.xz)),turned);
    }
    if (ray.z<0.037) { return backdrop; }
    var inv: f32 = 1.0/ray.z;
    var start: f32 = max(0.173,limit*ray.z-0.853);
    var first: f32 = ceil((start+eye.z)*32.0-0.5)-base;
    var color: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    var size: f32 = 0.711*rigFov()/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    for (var j: i32 = 0; j<29; j++) {
        var z: f32 = first+f32(j);
        var rz: f32 = (z+base+0.5)/32.0-eye.z;
        var t: f32 = rz*inv;
        if (trans<0.037 || t>limit+0.011) { break; }
        var p: vec2f = eye.xy+t*ray.xy;
        var center: i32 = i32(floor(p.x*32.0))+256;
        var blur: f32 = max(0.0011,t*size);
        var cell: vec2i = standAt(center-256,i32(z),quarter)-corner;
        if (min(cell.y,511-cell.y)<0) { continue; }
        var reaches: vec4f = textureLoad(canopyTex,vec2i(clamp(cell.x,0,511),cell.y),0);
        var coverY: vec2f = reaches.xy;
        if (quarter==1 || quarter==3) { coverY = reaches.zw; }
        var pad: f32 = abs(ray.y*inv)*0.01451+0.00731+blur;
        if (p.y>coverY.y+pad || p.y<coverY.x-pad) { continue; }
        for (var k: i32 = -3; k<=3; k++) {
            var i: i32 = center+k;
            cell = standAt(i-256,i32(z),quarter)-corner;
            if (min(min(cell.x,cell.y),511-max(cell.x,cell.y))<0) { continue; }
            var plant: vec4f = textureLoad(stemsTex,cell,0);
            var y: f32 = p.y-plant.x;
            if (y< -0.034 || y>0.157) { continue; }
            var seed: f32 = plant.z;
            var jitter: f32 = fract(seed*7.73)-0.5;
            var nudge: vec2f = toRows(vec2f(-0.0253*jitter,(fract(seed*193.31)-0.5)*0.029),quarter);
            var reach: vec2f = ray.xy*(nudge.y*inv);
            var x: f32 = (p.x-(f32(i)-255.5)/32.0-nudge.x+reach.x)*square;
            y += (fract(seed*33.93)-0.5)*0.0131+reach.y;
            var twist: f32 = fract(seed*41.71);
            var lean: f32 = 0.711*plant.y;
            var a: f32 = fract(seed*19.71);
            var h: f32 = 0.013+0.023*seed;
            if (plant.w>2.5) { h = 0.019+0.073*seed*seed; }
            var u: f32 = y/h;
            if (u>1.0+blur/h || u< -0.37) { continue; }
            var offset: f32 = x-y*lean+(twist-0.5)*0.197*y;
            var radiusX: f32 = 0.027+2.17*blur;
            if (plant.w<0.5 || plant.w>2.5) { radiusX = 0.004+1.07*blur+max(0.0,y)*0.527; }
            if (abs(offset)>radiusX) { continue; }
            var litSide: f32 = 0.49+0.51*fract(seed*47.1);
            var grain: f32 = 0.51+0.49*hashCell(vec2i(vec2f(floor(x*337.0+seed*93.71),floor(y*313.0))));
            var mixLight: f32 = sat(0.11+0.71*grain+0.341*a+0.27*litSide);
            var gap: f32 = 1.0;
            var lit: f32 = 0.3;
            var paint: vec3f = vec3f(0.0);
            if (plant.w<0.5 || plant.w>2.5) {
                var spread: f32 = (0.29+0.213*a)*y*(1.0-0.41*u);
                var across: f32 = abs(offset-0.313*y*u*(twist-0.51));
                var blade: f32 = min(across,abs(across-spread));
                var thin: f32 = 0.00231-0.00181*sat(u);
                gap = blade-thin;
                lit = 0.253+0.691*a+0.31*sat(u);
                paint = mix(vec3f(0.027,0.027,0.011),vec3f(0.341,0.173,0.041),seed);
                if (plant.w<0.5) { paint = vec3f(0.077,0.093,0.041); }
                if (a>0.861 && u>0.79) {
                    gap = min(gap,across-0.0039);
                    paint += vec3f(0.229,0.167,0.071);
                }
            } else if (plant.w<1.5) {
                var branch: f32 = abs(offset)-max(0.0,y-0.231*h)*(0.379+0.263*twist);
                var twine: f32 = abs(branch)-max(0.0,y-0.591*h)*0.511;
                gap = abs(twine)-0.0013;
                var relief: f32 = 0.0;
                for (var k2: i32 = 0; k2<4; k2++) {
                    var l: f32 = f32(k2);
                    var skew: f32 = fract(seed*931.157+l*0.619);
                    var tipX: f32 = (l-1.5)*(0.00339+0.00331*twist);
                    var tipY: f32 = h*(0.637+0.273*skew)-0.093*abs(tipX);
                    var local: vec2f = vec2f(offset-tipX,y-tipY);
                    var radius: f32 = 0.00371+0.00273*fract(twist*3.71+l*0.381);
                    var q: vec2f = local/radius;
                    var cap: f32 = (length(q)-1.0)*radius;
                    if (cap<gap) {
                        gap = cap;
                        relief = sat(0.361+0.471*q.y-0.373*q.x+0.381*skew);
                        relief *= 0.49+0.701*grain;
                    }
                }
                lit = (0.26+0.67*sat(u)+0.391*relief)*(0.619+0.433*a);
                paint = mix(vec3f(0.077,0.071,0.049),vec3f(0.389,0.449,0.357),sat(0.713*relief+0.529*a));
            } else {
                var phase: f32 = step(0.0,offset);
                var tier: f32 = u*(1.73+0.57*a)+0.711*a+0.493*phase;
                var side: f32 = abs(offset);
                var q: f32 = fract(tier)-0.5;
                var width: f32 = 0.0051+0.00313*seed;
                var local: vec2f = vec2f(side-0.00671,q*h*0.427);
                local = turn(local,-0.073-0.493*twist-0.281*phase);
                var point: vec2f = local/vec2f(width,0.0033+0.00137*twist);
                var leaf: f32 = length(point);
                gap = min(side-0.00107,(leaf-1.0)*0.0051);
                lit = sat(0.63+0.437*u+0.237*point.y-0.379*leaf);
                paint = mix(vec3f(0.083,0.008,0.013),vec3f(0.491,0.022,0.024),seed);
                paint += vec3f(0.117,0.059,0.046)*bell(point.y*5.37)*a;
                paint += vec3f(0.349,0.183,0.123)*bell((point.y+0.39)*5.33)*bell((point.x+0.31)*2.67);
            }
            gap = max(gap,max(-y,y-h));
            if (gap>=blur) { continue; }
            var cover: f32 = (1.0-smoothstep(-blur,blur,gap))*smoothstep(0.0,0.159,rz-start);
            var rim: f32 = sat(-lean+0.33)*pow(sat(u),4.0);
            paint *= (0.31+0.641*lit)*(0.261+0.83*sat(u));
            paint += vec3f(0.127,0.093,0.081)*rim;
            paint *= 0.193+0.671*twist+0.291*a;
            color += trans*cover*paint*mixLight;
            trans *= 1.0-cover;
        }
    }
    return mix(color+trans*backdrop,backdrop,smoothstep(3.671,8.291,limit));
}
// At diagonal bearings a single row direction would switch the
// plane of every blade at once. Integrate both orientations there.
fn tundraPlants(origin: vec3f, way: vec3f, backdrop: vec3f, limit: f32) -> vec3f {
    if (limit>8.331) { return backdrop; }
    var across: f32 = 0.0;
    if (rigChanged()) {
        var turnWeight: f32 = leaving();
        var x: f32 = abs(way.x);
        var z: f32 = abs(way.z)*mix(3.0,1.0,turnWeight);
        across = smoothstep(-0.12,0.12,(x-z)/max(0.0001,x+z))*turnWeight;
    }
    var color: vec3f = backdrop;
    for (var axis: i32 = 0; axis<2; axis++) {
        if ((axis==0 && across>=1.0) || (axis==1 && across<=0.0)) { continue; }
        var sampleColor: vec3f = plantRows(origin,way,backdrop,limit,axis==1);
        if (axis==0) { color = sampleColor; }
        else { color = mix(color,sampleColor,across); }
    }
    return color;
}

fn stream(point: vec3f, ray: vec3f, d: f32, bank: f32, n: vec3f, bounce: vec3f, fade: f32, echo: vec3f) -> vec3f {
    var color: vec3f = echo;
    if (bank<99.0) {
        color = tundra(point+bank*bounce,bounce,d+bank);
        if (d+bank<8.331) {
            var mirror: vec3f = point-d*bounce;
            color = tundraPlants(mirror,bounce,color,d+bank);
        }
        color *= vec3f(0.691,0.763,0.864);
        color = mix(color,echo,fade);
    }
    var depth: f32 = max(0.0,-fieldAt(point.xz).x);
    var wavelet: f32 = tile(point.xz*vec2f(41.17,45.0),vec2f(2048.0,1080.0));
    var fresnel: f32 = 0.187+0.799*pow(1.0-sat(-dot(n,ray)),3.831);
    var silt: vec3f = mix(vec3f(0.083,0.063,0.059)*(0.41+wavelet),vec3f(0.011,0.021,0.027),smoothstep(0.0,0.153,depth));
    return mix(silt,color,sat(fresnel*1.131+0.109));
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = station();
    var ray: vec3f = gaze(uv);
    var hit: vec4f = textureLoad(depthTex,vec2i(uv*vec2f(textureDimensions(depthTex,0))),0);
    var d: f32 = hit.x;
    var col: vec3f = vec3f(0.0);
    var reach: f32 = 1.0;
    var last: f32 = 95.0;
    var run: f32 = d*ray.z;
    if (rigChanged()) {
        // One dark tone in the ground and under the water.
        if (eye.y<max(0.0,fieldAt(eye.xz).x)) { return vec4f(0.006,0.007,0.01,0.0); }
        reach = sight(eye.y);
        last = 59000.0;
        run = d*mix(ray.z,length(ray.xz),leaving())/reach;
        if (d>last) { run = d; }
    }
    var plan: f32 = d*length(ray.xz);
    var open: bool = run>13.71 || (rigChanged() && eye.y>2.5 && plan>22.0);
    // The mirror image in the stream and the view itself look into the valley
    // by the same call. Direct3D would write out a loop whose length it knows.
    var n: vec3f = vec3f(0.0,1.0,0.0);
    var bounce: vec3f = ray;
    var fade: f32 = 0.0;
    if (d<last && hit.z>0.5) {
        var point: vec3f = eye+ray*d;
        n = waterNormal(point.xz);
        bounce = reflect(ray,n);
        fade = 1.0;
        if (hit.y<99.0) {
            var bend: f32 = min(14.0,(23.749-point.z+camera().z)/max(0.017,bounce.z));
            if (rigChanged()) { bend = mix(bend,14.0,leaving()); }
            fade = smoothstep(0.71,1.0,hit.y/max(0.001,bend));
        }
    }
    var echo: vec3f = vec3f(0.0);
    var far: vec4f = vec4f(0.0);
    for (var i: i32 = select(0,1,uniforms.resolution.x<0.0); i<2; i++) {
        var mirror: bool = i==0;
        if ((mirror && fade>0.0) || (!mirror && open)) {
            var along: vec3f = ray;
            if (mirror) { along = bounce; }
            var seen: vec4f = valley(along);
            if (mirror) { echo = seen.rgb; } else { far = seen; }
        }
    }
    if (d<last) {
        var p: vec3f = eye+ray*d;
        if (hit.z>0.5) { col = stream(p,ray,d,hit.y,n,bounce,fade,echo); }
        else { col = tundra(p,ray,d); }
        var mist: f32 = sat((d/reach-6.0)*0.0071);
        col = mix(col,vec3f(0.211,0.149,0.141),mist);
    }
    if (open) {
        var share: f32 = smoothstep(13.71,23.27,run);
        if (rigChanged() && far.a<plan) {
            // From above, the slopes rise out of the tundra.
            var height: f32 = eye.y+ray.y*(far.a/max(0.0001,length(ray.xz)));
            var foot: vec2f = eye.xz+ray.xz*d;
            height += 1.9*(0.6*noise2(foot*0.17)+0.4*noise2(foot*0.53)-0.5);
            share = max(share,smoothstep(2.5,8.0,eye.y)*smoothstep(0.7,2.3,height));
        }
        if (rigChanged()) { share = max(share,smoothstep(95.0,125.0,plan)); }
        col = mix(col,far.rgb,share);
    }
    col = tundraPlants(eye,ray,col,d);
    return vec4f(col,d);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
