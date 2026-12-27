// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var waveTex: texture_2d<f32>;
@group(0) @binding(2) var fluxTex: texture_2d<f32>;

fn waveLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(waveTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(waveTex,a,0),textureLoad(waveTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(waveTex,a+vec2i(0,1),0),textureLoad(waveTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}

fn fluxLinear(uv: vec2f) -> vec4f {
    var extent: vec2f = vec2f(textureDimensions(fluxTex,0));
    var p: vec2f = clamp(uv*extent-vec2f(0.5),vec2f(0.0),extent-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var lo: vec4f = mix(textureLoad(fluxTex,a,0),textureLoad(fluxTex,a+vec2i(1,0),0),f.x);
    var hi: vec4f = mix(textureLoad(fluxTex,a+vec2i(0,1),0),textureLoad(fluxTex,a+vec2i(1),0),f.x);
    return mix(lo,hi,f.y);
}


fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn square(a: f32) -> f32 {
    return a*a;
}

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

fn rigEye() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.8);
}

fn rigRay(screenPos: vec2f) -> vec3f {
    return rigDirection(vec3f(screenPos * rigFov() + vec2f(0.0,0.081),0.519),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

fn centered(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)/uniforms.resolution.y*max(1.0,1.16*uniforms.resolution.y/uniforms.resolution.x);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn bell(x: f32) -> f32 { return exp(-x*x); }

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.53,0.623,1.0)); }
fn subSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return subSun().xz/subSun().y; }
fn seaUV(p: vec2f) -> vec2f {
    return (fract(p/vec2f(6.0,9.0))*vec2f(384.0,576.0)+vec2f(1.0))/vec2f(386.0,578.0);
}

fn waveAt(p: vec2f) -> vec4f { return waveLinear(seaUV(p)); }

fn causticAt(p: vec2f, depth: f32) -> f32 {
    var uv: vec2f = (fract(p/vec2f(6.0,9.0))*vec2f(240.0,360.0)+vec2f(1.0))/vec2f(242.0,362.0);
    var flux: vec2f = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.29,3.227,depth));
}

// Search across the visible displacement interval before refining the
// first crossing. A nearer crest can hide the underside of the next one.
fn seaHit(eye: vec3f, ray: vec3f, side: f32) -> f32 {
    if (side*ray.y<0.035) { return 25.0; }
    var nearD: f32 = (3.456-side*0.322-eye.y)/ray.y;
    var farD: f32 = min(14.1,(3.456+side*0.322-eye.y)/ray.y);
    nearD = max(nearD,0.0);
    if (nearD>farD) { return 25.0; }
    var a: f32 = nearD;
    var b: f32 = nearD;
    var found: bool = false;
    for (var j: i32 = 1; j<=18; j++) {
        b = mix(nearD,farD,f32(j)/18.0);
        var p: vec3f = eye+ray*b;
        if (side*p.y>side*(3.456+waveAt(p.xz).x)) { found = true; break; }
        a = b;
    }
    if (!found) { return 25.0; }
    for (var j: i32 = 0; j<6; j++) {
        var mid: f32 = (a+b)*0.5;
        var p: vec3f = eye+ray*mid;
        if (side*p.y>side*(3.456+waveAt(p.xz).x)) { b = mid; } else { a = mid; }
    }
    return 0.5*(a+b);
}

fn canopy(ray: vec3f, hit: vec3f) -> vec3f {
    var swell: vec4f = waveAt(hit.xz);
    var cap: vec4f = waveAt(3.0*hit.xz+vec2f(0.17,1.03));
    var fine: vec4f = waveAt(8.0*hit.xz+vec2f(2.07,1.29));
    var slope: vec2f = swell.yz+0.361*cap.yz+0.213*fine.yz;
    var down: vec3f = normalize(vec3f(slope.x,-1.0,slope.y));
    var reflection: vec3f = reflect(ray,down);
    var sky: vec3f = refract(ray,down,1.3333333);
    var incidence: f32 = sat(-dot(down,ray));
    var c2: f32 = 1.0-1.77777778*(1.0-incidence*incidence);
    var trans: f32 = smoothstep(0.0,0.045,c2)*(1.0-pow(1.0-sqrt(max(0.0,c2)),5.0));
    var gleam: f32 = pow(sat(dot(airSun(),sky)),96.0);
    var q: vec2f = hit.xz+2.29*reflection.xz+2.4*slopeSun();
    var lace: f32 = causticAt(q,2.4);
    var waveLight: f32 = 0.011+0.243*square(sat(0.87+reflection.y))*(0.3+0.61*lace);
    var silver: f32 = bell((incidence-0.634)*24.8)*(0.31+2.46*cap.w);
    var pool: f32 = bell((hit.x-1.43)*0.453)*bell((hit.z-2.79)*0.5);
    var light: vec3f = vec3f(0.019,0.351,1.37)*waveLight+vec3f(0.151,0.793,1.18)*silver;
    light = mix(light,vec3f(0.23,0.93,2.59)*(0.13+1.37*gleam+0.101*min(lace*lace,6.0)),trans);
    var spark: f32 = pow(sat(dot(airSun(),sky)),271.0);
    light += vec3f(8.31,13.79,19.73)*spark*trans*(0.21+0.79*cap.w);
    var fan: f32 = bell((incidence-0.731)*17.1);
    light += vec3f(0.031,0.219,0.641)*fan*(0.13+square(min(2.17,lace)));
    var crest: f32 = bell(37.3*(incidence-0.691));
    light += vec3f(0.79,1.31,2.1)*crest*(0.13+0.24*min(lace,2.9));
    return (0.207+3.81*pool)*light;
}

// The bell and its grazing reflection both read this water buffer.
// Project the lit filaments along the sun direction below the waves.
fn curtains(eye: vec3f, ray: vec3f, top: f32) -> vec3f {
    var origin: vec2f = eye.xz+(3.456-eye.y)*slopeSun();
    var slope: vec2f = ray.xz-ray.y*slopeSun();
    var tint: f32 = 0.0;
    var sum: f32 = 0.0;
    for (var j: i32 = 0; j<18; j++) {
        var z: f32 = 1.231+f32(j)*0.267;
        var d: f32 = (z-origin.y)/max(slope.y,0.001);
        if (d>top || d>=9.5) { break; }
        if (d<0.0) { continue; }
        var q: vec2f = origin+d*slope;
        var h: f32 = 3.456-eye.y-ray.y*d;
        var lobe: f32 = bell((q.x-1.53)*0.62)*bell((q.y-2.83)*0.667);
        var net: f32 = causticAt(q,2.13);
        var scatter: f32 = exp(-0.17*d-0.94*abs(h))*smoothstep(0.0,0.61,top-d);
        scatter *= smoothstep(0.14,1.33,d)*(1.0-smoothstep(7.0,9.5,d));
        tint += lobe*scatter;
        sum += lobe*scatter*smoothstep(0.61,4.22,net);
    }
    var phaseGain: f32 = 0.067+pow(sat(dot(ray,subSun())),5.0);
    return 1.48*phaseGain*(vec3f(0.002,0.029,0.051)*tint+vec3f(0.161,0.497,1.07)*sum);
}

// Fog is a field on the sphere. Transition from the original projection
// before its denominator vanishes, using depth to distinguish hemispheres.
fn waterColumn(sensor: vec2f, ray: vec3f, cam: vec2f, t: f32, moved: f32) -> vec3f {
    var outer: f32 = moved*(1.0-smoothstep(0.32,0.64,ray.z));
    var p: vec2f = sensor;
    if (rigChanged() && outer<1.0) { p = ray.xy*(0.519/max(ray.z,0.001))-vec2f(0.0,0.081); }
    var source: vec2f = vec2f(0.277-0.094*cam.x,0.554);
    var bright: f32 = exp(-3.8*length(p-source));
    var fog: f32 = noise2(3.7*p+0.14*cam+0.43*vec2f(cos(t),sin(t)));
    if (outer>0.0) {
        var z: f32 = 2.81*ray.z;
        var wind: vec2f = 0.14*cam+0.43*vec2f(cos(t),sin(t));
        var offset: vec2f = vec2f(17.0,11.0);
        var seed: vec2f = 2.81*ray.xy+wind+floor(z)*offset;
        var mist: f32 = mix(noise2(seed),noise2(seed+offset),smoothstep(0.0,1.0,fract(z)));
        var glare: f32 = exp(-4.11*length(ray-normalize(vec3f(source.x,source.y+0.081,0.519))));
        fog = mix(fog,mist,outer);
        bright = mix(bright,glare,outer);
        p.y = mix(p.y,ray.y*(0.519/max(0.51,length(ray.xz)))-0.081,outer);
    }
    return vec3f(p.y,bright,fog);
}

// At grazing and reverse angles sample along the ray instead of advancing
// through the forward light planes. Each probe follows the refracted sun.
fn scatteredLight(eye: vec3f, ray: vec3f, top: f32) -> vec3f {
    var origin: vec2f = eye.xz+(3.456-eye.y)*slopeSun();
    var slope: vec2f = ray.xz-ray.y*slopeSun();
    var stepD: f32 = min(top,9.5)/18.0;
    var tint: f32 = 0.0;
    var sum: f32 = 0.0;
    for (var j: i32 = 0; j<18; j++) {
        var d: f32 = (f32(j)+0.5)*stepD;
        var q: vec2f = origin+d*slope;
        var h: f32 = 3.456-eye.y-ray.y*d;
        var lobe: f32 = bell((q.x-1.53)*0.62)*bell((q.y-2.83)*0.667);
        var net: f32 = causticAt(q,2.13);
        var scatter: f32 = exp(-0.17*d-0.94*abs(h))*smoothstep(0.0,0.61,top-d);
        scatter *= smoothstep(0.14,1.33,d)*(1.0-smoothstep(7.0,9.5,d));
        scatter *= (0.21+0.79*lobe)*stepD/0.267;
        tint += scatter;
        sum += scatter*smoothstep(0.61,4.22,net);
    }
    var phaseGain: f32 = 0.067+pow(sat(dot(ray,subSun())),5.0);
    return 1.48*phaseGain*(vec3f(0.002,0.029,0.051)*tint+vec3f(0.161,0.497,1.07)*sum);
}

// A straight front shelf with semicircular returns preserves the original
// depth plane. Its perimeter is measured in the same units as its height.
fn reefPoint(eye: vec3f, ray: vec3f, depth: f32) -> vec2f {
    if (dot(ray.xz,ray.xz)<0.0000001) { return vec2f(0.0,100.0*sign(ray.y)); }
    var o: vec3f = eye/depth;
    var span: f32 = 1.01;
    var radius: f32 = 0.519;
    var halfLength: f32 = 2.0*span+3.141592654*radius;
    var face: f32 = 1.0;
    if (ray.z<0.0) { face = -1.0; }
    var along: f32 = 0.0;
    var x: f32 = 2.0*sign(ray.x);
    if (abs(ray.z)>0.0000001) {
        along = (face*radius-o.z)/ray.z;
        x = o.x+along*ray.x;
    }
    var u: f32 = x;
    if (abs(x)>span) {
        var side: f32 = 1.0;
        if (x<0.0) { side = -1.0; }
        var delta: vec2f = o.xz-vec2f(side*span,0.0);
        var a: f32 = max(0.0000001,dot(ray.xz,ray.xz));
        var b: f32 = dot(ray.xz,delta);
        var c: f32 = dot(delta,delta)-radius*radius;
        along = (sqrt(max(0.0,b*b-a*c))-b)/a;
        var rim: vec2f = delta+along*ray.xz;
        var angle: f32 = atan2(max(0.0,side*rim.x),rim.y);
        u = side*(span+radius*angle);
    } else if (face<0.0) {
        u = halfLength-x;
        if (x<0.0) { u = -halfLength-x; }
    }
    return vec2f(u,o.y+along*ray.y-0.081);
}

fn reefHeight(x: f32, k: f32, rise: f32) -> f32 {
    var ridge: f32 = (noise2(vec2f(x*4.5,2.8*k))-0.35)*0.24;
    ridge += (noise2(vec2f(x*13.9,0.6*k))-0.65)*0.077+noise2(vec2f(x*133.0,k))*0.035;
    return ridge+0.079*rise;
}

// Overlap a second noise field across the back so that the parameter
// cut never falls on a visible change in height or color.
fn reefSummit(point: vec2f, cam: vec2f, k: f32, moved: f32) -> f32 {
    var x: f32 = point.x+cam.x*(0.06+0.043*k);
    var distanceY: f32 = point.y+0.24+0.097*k+cam.y*0.11;
    var ridge: f32 = reefHeight(x,k,abs(x));
    var around: f32 = moved*smoothstep(0.95,1.84,abs(point.x));
    if (around>0.0) {
        var halfLength: f32 = 2.02+3.141592654*0.519;
        var rear: f32 = x-sign(point.x)*halfLength;
        ridge = mix(ridge,reefHeight(rear+7.31,k,min(1.06,abs(rear))),around);
    }
    return distanceY-ridge;
}

fn reefLayer(summit: f32, k: f32, bright: f32, fog: f32) -> vec3f {
    var blue: vec3f = vec3f(0.002,0.041,0.094)*(1.1-0.43*k)*(0.45+bright+0.65*fog);
    var rim: f32 = exp(-46.0*abs(summit));
    blue += vec3f(0.005,0.083,0.113)*rim*(0.19+0.48*fog+0.67*bright)*uniforms.sunlight;
    return blue;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2f = uv*uniforms.resolution;
    var t: f32 = 6.2831853*fract(uniforms.time);
    var p: vec2f = centered(pixel);
    var cam: vec2f = eyeShift();
    var origin: vec3f = vec3f(0.0);
    var dir: vec3f = vec3f(p.x,p.y+0.081,0.519);
    var moved: f32 = 0.0;
    if (rigChanged()) {
        origin = rigEye();
        dir = rigRay(p);
        var bend: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        moved = smoothstep(0.0,0.23,max(max(bend,length(origin)),abs(rigFov()-1.0)));
    }
    var ray: vec3f = normalize(dir);
    var field: vec3f = waterColumn(p,ray,cam,t,moved);
    var bright: f32 = field.y;
    var fog: f32 = field.z;
    var c: vec3f = vec3f(0.0008,0.004,0.023)+vec3f(0.0015,0.021,0.149)*(0.43+fog)*smoothstep(-0.45,0.4,field.x);
    c += vec3f(0.011,0.211,0.761)*bright;

    var eye: vec3f = vec3f(cam.x,1.698+cam.y,0.643*uniforms.approach)+origin;
    var side: f32 = 1.0;
    if (eye.y>3.134 && eye.y>3.456+waveAt(eye.xz).x) { side = -1.0; }
    var top: f32 = seaHit(eye,ray,side);
    if (field.x> -0.34 && side>0.0) {
        var oblique: f32 = moved*(1.0-smoothstep(0.09,0.53,ray.z-ray.y*slopeSun().y));
        var shafts: vec3f = vec3f(0.0);
        if (oblique<1.0) { shafts = curtains(eye,ray,top); }
        if (oblique>0.0) { shafts = mix(shafts,scatteredLight(eye,ray,top),oblique); }
        c += shafts*smoothstep(-0.34,0.227,field.x);
    }
    if (top<14.1) {
        var hit: vec3f = eye+ray*top;
        var veil: f32 = smoothstep(0.173,0.431,field.x)*(1.0-smoothstep(6.6,14.1,top));
        if (side<0.0) { veil = 0.073*smoothstep(0.08,0.61,-ray.y)*(1.0-smoothstep(6.6,14.1,top)); }
        c += veil*canopy(side*ray,hit);
    }
    c *= 0.43+0.98*uniforms.sunlight;

    // As the eye approaches the nearest shelf, resolve the next group
    // farther out through the water instead of clipping a vertical wall.
    var interval: f32 = 16.667/2.434;
    var band: f32 = max(abs(origin.z)/0.519,abs(origin.x)/1.01)/interval;
    var adjacent: f32 = smoothstep(0.67,0.99,fract(band));
    var bottom: f32 = moved*smoothstep(0.76,0.96,-ray.y);
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var depth: f32 = 16.667/(1.0+0.717*k)+floor(band)*interval;
        var point: vec2f = p;
        if (rigChanged()) {
            point = reefPoint(origin,dir,depth);
            // An ultrawide authored frame can reach beyond the turns.
            if (moved<1.0 && abs(point.x)>1.01 && dir.z>0.0) {
                var along: f32 = (depth*0.519-origin.z)/dir.z;
                var forward: vec2f = (origin.xy+along*dir.xy)/depth-vec2f(0.0,0.081);
                point = mix(forward,point,moved);
            }
        }
        var summit: f32 = reefSummit(point,cam,k,moved);
        var scatter: f32 = 0.016+0.057*moved*smoothstep(0.25,0.92,abs(ray.x));
        var blue: vec3f = reefLayer(summit,k,bright,fog);
        var layer: vec3f = mix(c,blue,1.0-smoothstep(0.0,scatter,summit));
        if (adjacent>0.0) {
            var other: vec2f = reefPoint(origin,dir,depth+interval);
            var edge: f32 = reefSummit(other,cam,k,moved);
            var outer: vec3f = mix(c,reefLayer(edge,k,bright,fog),1.0-smoothstep(0.0,scatter,edge));
            layer = mix(layer,outer,adjacent);
        }
        c = mix(layer,c,bottom);
    }
    return vec4f(c,100.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
