// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;
@group(0) @binding(4) var landTex: texture_2d<f32>;
@group(0) @binding(5) var roofTex: texture_2d<f32>;
@group(0) @binding(6) var ridgeTex: texture_2d<f32>;
@group(0) @binding(7) var vaporTex: texture_2d<f32>;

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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn phaseAngle() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn polar(a: f32) -> f32 { return 2.0*step(0.0,a)-1.0; }
fn sun() -> vec3f { return normalize(vec3f(0.739,0.367,1.0)); }
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;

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

fn almanacView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phaseAngle();
    return vec3f(1.61*(uniforms.travel-0.05)+0.107*sin(t),2.271+0.681*(uniforms.altitude-0.37)+0.051*sin(3.0*t),2.371*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Limit the dolly to the mapped inlet, easing out toward its margins.
    var xRun: f32 = max(0.0,abs(eye.x)-1.71);
    var zRun: f32 = max(0.0,abs(eye.z)-1.37);
    var xLimit: f32 = mix(9.29,10.29,step(0.0,eye.x));
    var zLimit: f32 = mix(14.63,11.63,step(0.0,eye.z));
    eye.x = sign(eye.x)*(min(1.71,abs(eye.x))+xRun/(1.0+xRun/xLimit));
    eye.z = sign(eye.z)*(min(1.37,abs(eye.z))+zRun/(1.0+zRun/zLimit));
    var lift: f32 = max(0.0,eye.y-4.1);
    var tide: f32 = 1.61+0.85*smoothstep(2.0,4.0,abs(eye.z));
    var inland: f32 = max(0.0,-eye.x-0.36);
    var shelf: f32 = 1.71+0.61*inland+2.43*smoothstep(0.21,3.31,inland)+min(2.93,0.59*max(0.0,inland-1.4));
    var reef: f32 = 4.7*smoothstep(3.71,6.13,eye.x)*smoothstep(5.3,8.7,-eye.z);
    var ridge: f32 = max(shelf,reef);
    ridge = max(ridge,14.0*smoothstep(7.31,9.0,-eye.x)*smoothstep(9.31,11.5,eye.z));
    eye.y = max(max(tide,ridge),min(eye.y,4.1)+lift/(1.0+lift/27.9));
    return eye;
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = phaseAngle();
    var portrait: f32 = 1.0-smoothstep(0.619,1.481,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.19);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0091*sin(2.0*t));
    var yz: vec2f = turn(vec2f(film.y,0.951-0.211*portrait),0.0491-0.031*(uniforms.altitude-0.371)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.143*(uniforms.travel-0.05)+0.037*sin(t)-0.043*portrait);
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
fn siteAt(p: vec2f) -> vec2f {
    var row: f32 = floor(p.y*1.15470054+0.5);
    var shift: f32 = fract(0.5*row);
    var site: vec2f = vec2f(floor(p.x-shift+0.5)+shift,row);
    var q: vec2f = p-vec2f(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2f(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
fn centre(site: vec2f) -> vec2f { return vec2f(site.x,site.y*0.8660254); }
fn basalt(site: vec2f) -> vec4f {
    var key: vec2i = vec2i(floor(site)+vec2f(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4f(-97.0); }
    return textureLoad(poseTex,key,0);
}
fn sides(p: vec2f) -> vec3f {
    return vec3f(p.x,0.5*p.x+0.8660254*p.y,-0.5*p.x+0.8660254*p.y);
}
fn hexagon(q: vec2f) -> f32 { return max(abs(q.x),0.5*abs(q.x)+0.8660254*abs(q.y)); }
fn planeNormal(i: i32) -> vec3f {
    if (i==0) { return vec3f(1.0,0.0,0.0); }
    if (i==1) { return vec3f(0.5,0.0,0.8660254); }
    return vec3f(-0.5,0.0,0.8660254);
}
fn columns(eye: vec3f, ray: vec3f, start: f32, limit: f32) -> vec4f {
    var extension: f32 = smoothstep(0.0,0.071,almanacView());
    var extended: bool = extension>0.0;
    var site: vec2f = siteAt(eye.xz+ray.xz*start);
    var speed: vec3f = sides(ray.xz);
    var outward: vec3f = 2.0*step(vec3f(0.0),speed)-vec3f(1.0);
    var inverse: vec3f = outward/max(vec3f(0.0000001),abs(speed));
    var z: f32 = start;
    for (var i: i32 = 0; i<144; i++) {
        if (z>=limit) { break; }
        if (site.x< -36.0 || site.x>35.51 || site.y< -40.0 || site.y>39.0) { break; }
        if (!extended && (site.x< -28.0 || site.x>27.51 || site.y< -4.0 || site.y>31.0)) { break; }
        if ((extended || ray.z>0.0) && i%4==0) {
            var reach: vec4f = textureLoad(boundsTex,vec2i(0,i32(site.y)+40),0);
            var bounds: vec2f = reach.xy;
            if (ray.z<0.0) { bounds = reach.zw; }
            if (ray.x>=0.0 && site.x>bounds.x+0.5) { break; }
            if (ray.y>=0.0 && eye.y+z*ray.y>bounds.y) { break; }
        }
        var rel: vec2f = eye.xz-centre(site);
        var q: vec3f = sides(rel);
        var exitAt: vec3f = (outward*0.5-q)*inverse;
        var end: f32 = min(exitAt.x,min(exitAt.y,exitAt.z));
        var b: vec4f = basalt(site);
        if (extension<1.0 && (site.x< -28.0 || site.y>31.0 || site.y< -4.0 || (site.x<=-3.0 && site.y<=0.0))) {
            b.x = mix(-2.71,b.x,extension);
        }
        if (b.x> -1.71 && eye.y+min(z*ray.y,end*ray.y)<b.x+0.071) {
            var nearFace: vec3f = (-outward*b.y-q)*inverse;
            var entry: f32 = max(nearFace.x,max(nearFace.y,nearFace.z));
            var farFace: vec3f = (outward*b.y-q)*inverse;
            var leave: f32 = min(limit,min(farFace.x,min(farFace.y,farFace.z)));
            var h: f32 = eye.y-b.x-dot(rel,b.zw);
            var v: f32 = ray.y-dot(ray.xz,b.zw);
            var top: f32 = -h*polar(v)/max(0.0000001,abs(v));
            if (v>0.0) { leave = min(leave,top); }
            if (extended && abs(v)<0.0000001 && h>0.0) { leave = entry; }
            var n: vec3f = vec3f(0.0,1.0,0.0);
            if (v<0.0 && top>entry) {
                entry = top;
                n = vec3f(-b.z,1.0,-b.w);
            } else {
                var face: i32 = 0;
                if (entry==nearFace.y) { face = 1; }
                if (entry==nearFace.z) { face = 2; }
                n = -outward[face]*planeNormal(face);
            }
            if (entry<leave && entry>start) {
                if (h+v*entry> -0.047) {
                    var cap: vec3f = vec3f(-b.z,1.0,-b.w);
                    for (var j: i32 = 0; j<3; j++) {
                        for (var k: i32 = 0; k<2; k++) {
                            var s: f32 = 2.0*f32(k)-1.0;
                            var bevel: f32 = 0.009+0.031*fract(37.31*b.y+141.37*b.z+0.713*f32(j)+0.13*s);
                            var dv: f32 = v+s*speed[j];
                            var cut: f32 = (b.y-bevel-s*q[j]-h)*polar(dv)/max(0.0000001,abs(dv));
                            if (dv<0.0 && cut>entry) {
                                entry = cut;
                                n = cap+planeNormal(j)*s;
                            }
                            if (dv>=0.0) { leave = min(leave,cut); }
                        }
                    }
                }
                if (entry<leave) { return vec4f(normalize(n),entry); }
            }
        }
        if (end==exitAt.x) { site.x += outward.x; }
        else if (end==exitAt.y) { site += outward.y*vec2f(0.5,1.0); }
        else { site += outward.z*vec2f(-0.5,1.0); }
        z = end;
    }
    return vec4f(0.0,0.0,0.0,limit);
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    var i: vec2i = vec2i(coord);
    var u: vec2f = fract(coord);
    var a: vec4f = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    var b: vec4f = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    var f: vec4f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// A bank of low ocean cloud. Follow a ray through its depth and
// compare local extinction with a second sample toward the limb.
// Full-period volumetric ocean storm deck and isotropic 360-degree night sky.
fn almanacCloudsAuthored(sky: vec3f, ray: vec3f) -> vec3f {
    if (ray.y > 0.313 || ray.y < 0.0) { return sky; }
    var t: f32 = phaseAngle();
    var drift: vec3f = vec3f(0.061 * sin(t), 0.013 * cos(2.0 * t), 0.037 * cos(t));
    var glow: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var toward: vec3f = normalize(vec3f(0.49, 0.27, 1.0));
    var scatter: f32 = pow(sat(dot(ray, toward)), 17.0);
    for (var i: i32 = 0; i < 15; i++) {
        var d: f32 = 0.591 + f32(i) * 0.071;
        var p: vec3f = ray * d;
        var h: f32 = (p.y - 0.093) * 12.91;
        if (h > 1.11) { break; }
        if (h < -1.0) { continue; }
        var uv: vec3f = p * vec3f(2.73, 3.71, 0.791) + vec3f(0.617, 0.713, 0.419) + drift;
        var field: vec2f = volumeAt(uv);
        var core: f32 = field.x - 0.437 - 0.47 * h * h;
        if (core < -0.161) { continue; }
        var curl: vec3f = uv * 3.71 + vec3f(field.x * 0.217) + drift * 1.117;
        var billow: vec2f = volumeAt(curl);
        var grit: f32 = volumeAt(curl * 3.91 + vec3f(billow.x * 0.317)).x;
        var body: f32 = core + 0.241 * (billow.x - 0.51) + 0.107 * (grit - 0.51);
        if (body <= 0.0) { continue; }
        var shadow: f32 = volumeAt(uv + vec3f(0.051, 0.097, 0.039)).x;
        var direct: f32 = sat(0.37 + 2.31 * (field.x - shadow) + 0.63 * h - 0.049 * field.y + 0.373 * (billow.x - 0.511) + 0.219 * (grit - 0.5));
        var opacity: f32 = 1.0 - exp(-body * 5.91);
        var light: vec3f = vec3f(0.017, 0.047, 0.089) + vec3f(0.107, 0.173, 0.291) * direct;
        light += vec3f(0.139, 0.117, 0.097) * scatter * direct * direct;
        glow += through * opacity * light;
        through *= 1.0 - opacity;
        if (through < 0.017) { break; }
    }
    return glow + sky * through;
}

fn almanacCloudsVista(sky: vec3f, ray: vec3f) -> vec3f {
    if (ray.y > 0.43 || ray.y < -0.025) { return sky; }
    var uTime: f32 = fract(uniforms.time);
    var t: f32 = phaseAngle();
    var eye: vec3f = camera();
    var glow: vec3f = vec3f(0.0);
    var through: f32 = 1.0;
    var toward: vec3f = normalize(vec3f(0.49, 0.27, 1.0));
    var limbDot: f32 = sat(dot(ray, toward));
    var scatter: f32 = pow(limbDot, 15.0);
    var antiDark: f32 = sat(0.5 - 0.5 * dot(ray, toward));
    // Smooth vertical envelope so clouds settle naturally to the ocean horizon and thin out cleanly overhead
    var upperFade: f32 = 1.0 - smoothstep(0.24, 0.42, ray.y);
    var lowerFade: f32 = smoothstep(-0.022, 0.008, ray.y);
    var deckEnv: f32 = upperFade * lowerFade;
    var windBase: vec3f = vec3f(1.0, 0.0, -1.0) * uTime + vec3f(0.0, 0.012 * cos(2.0 * t), 0.0);
    var windCurl: vec3f = vec3f(4.0, 0.0, -4.0) * uTime + vec3f(0.0, 0.014 * cos(2.0 * t), 0.0);
    var windGrit: vec3f = vec3f(15.0, 0.0, -15.0) * uTime;
    var camShift: vec3f = vec3f(eye.x * 0.0035, 0.0, eye.z * 0.0035);
    var clampedY: f32 = max(0.0, ray.y);

    for (var i: i32 = 0; i < 16; i++) {
        var d: f32 = 0.56 + f32(i) * 0.082;
        var p: vec3f = vec3f(ray.x, clampedY, ray.z) * d + camShift;
        // Gentle Earth-curvature drop brings distant storm cloud bases cleanly down to the sea horizon
        var earthDrop: f32 = 0.026 * d * d;
        var h: f32 = (p.y + earthDrop - 0.098) * 11.4;
        if (h > 1.18) { break; }
        if (h < -1.12) { continue; }
        var baseUV: vec3f = p * vec3f(1.86, 3.71, 1.86) + vec3f(0.617, 0.713, 0.419);
        var uv: vec3f = baseUV + windBase;
        var field: vec2f = volumeAt(uv);
        var core: f32 = field.x - 0.428 - 0.44 * h * h;
        if (core < -0.165) { continue; }
        var curlBase: vec3f = baseUV * 3.71 + vec3f(field.x * 0.217);
        var billow: vec2f = volumeAt(curlBase + windCurl);
        var grit: f32 = volumeAt(curlBase * 3.91 + vec3f(billow.x * 0.317) + windGrit).x;
        var body: f32 = core + 0.241 * (billow.x - 0.51) + 0.107 * (grit - 0.51);
        if (body <= 0.0) { continue; }
        var shadow: f32 = volumeAt(uv + vec3f(0.048, 0.097, 0.048)).x;
        var direct: f32 = sat(0.37 + 2.31 * (field.x - shadow) + 0.63 * h - 0.049 * field.y + 0.373 * (billow.x - 0.511) + 0.219 * (grit - 0.5));
        var distFade: f32 = 1.0 - 0.48 * smoothstep(1.15, 1.85, d);
        var opacity: f32 = (1.0 - exp(-body * 5.75)) * deckEnv * distFade;
        var ambientCloud: vec3f = mix(vec3f(0.017, 0.047, 0.089), vec3f(0.012, 0.036, 0.072), antiDark * 0.55);
        var litCloud: vec3f = mix(vec3f(0.107, 0.173, 0.291), vec3f(0.086, 0.145, 0.248), antiDark * 0.5);
        var light: vec3f = ambientCloud + litCloud * direct;
        light += vec3f(0.155, 0.125, 0.098) * scatter * direct * direct;
        // Blend far storm bases gently into marine twilight mist right along the ocean horizon
        var rimMist: f32 = exp(-clampedY * 32.0) * smoothstep(0.95, 1.75, d);
        light = mix(light, vec3f(0.114, 0.228, 0.398), rimMist * 0.65);
        glow += through * opacity * light;
        through *= 1.0 - opacity;
        if (through < 0.017) { break; }
    }
    return glow + sky * through;
}



// Seamless 3D unit-sphere starfield (2x2x2 integer lattice): completely isotropic
// with zero polar pinch and zero azimuth wrap seam.
fn almanacStarLayer(ray: vec3f, scale: f32, threshold: f32, t: f32) -> vec3f {
    var p: vec3f = ray * scale;
    var base: vec3f = floor(p - vec3f(0.5));
    var acc: vec3f = vec3f(0.0);
    for (var ix: i32 = 0; ix < 2; ix++) {
        for (var iy: i32 = 0; iy < 2; iy++) {
            for (var iz: i32 = 0; iz < 2; iz++) {
                var cell: vec3f = base + vec3f(f32(ix), f32(iy), f32(iz));
                var hA: vec2f = vec2f(cell.x + cell.z * 73.0, cell.y + cell.z * 191.0);
                var seed: f32 = hashCell(vec2i(hA));
                if (seed > threshold) {
                    var jx: f32 = hashCell(vec2i(hA + vec2f(17.0, 41.0)));
                    var jy: f32 = hashCell(vec2i(hA + vec2f(53.0, 97.0)));
                    var jz: f32 = hashCell(vec2i(hA + vec2f(89.0, 131.0)));
                    var starPos: vec3f = cell + vec3f(0.18) + 0.64 * vec3f(jx, jy, jz);
                    var starDir: vec3f = normalize(starPos);
                    var dAng: f32 = length(ray - starDir) * scale;
                    var core: f32 = bell(dAng * 5.7);
                    var mag: f32 = smoothstep(threshold, 1.0, seed);
                    var twinkle: f32 = 0.89 + 0.11 * sin(2.0 * t + seed * 62.831853);
                    var temp: f32 = hashCell(vec2i(hA + vec2f(149.0, 211.0)));
                    var tint: vec3f = mix(vec3f(0.511, 0.711, 0.961), vec3f(0.95, 0.84, 0.71), smoothstep(0.68, 0.98, temp));
                    acc += tint * core * mag * twinkle;
                }
            }
        }
    }
    return acc;
}

fn almanacPlanet(background: vec3f, local: vec2f, r: f32, t: f32) -> vec3f {
    var sky: vec3f = background;
    var disk: vec2f = turn(local, -0.079);
    var ring: f32 = length(vec2f(disk.x, 3.891 * disk.y));
    if (ring > 1.09 && ring < 2.571 && local.x > 0.3) {
        var bend: f32 = 0.119 * noise2(vec2f(ring * 11.79, 0.37));
        var bands: f32 = fbm(vec2f(ring * 23.71, 0.71));
        var gaps: f32 = 0.691 + 0.309 * sin(ring * 91.1 + 4.71 * bands);
        var edges: f32 = smoothstep(1.09, 1.291, ring) * (1.0 - smoothstep(1.83, 2.57, ring));
        var glint: f32 = bell((ring - 1.647) * 41.9) + 0.711 * bell((ring - 1.571) * 123.0);
        sky += vec3f(0.611, 0.391, 0.317) * (0.29 * bands + 0.39 * glint + bend + 0.311 * bell((ring - 1.871) * 79.0)) * edges * (0.27 + 0.73 * gaps) * sat(2.0 * local.x - 0.6);
    }
    if (r < 1.071) {
        var depth: f32 = sqrt(max(0.0, 1.0 - r * r));
        var lon: f32 = atan2(local.x, max(depth, 0.003));
        var gas: vec2f = vec2f(lon * 2.1 + 0.191 * sin(t), local.y * 23.9 + 0.531 * noise2(vec2f(lon * 2.13, local.y * 21.3)));
        var belt: f32 = fbm(gas + vec2f(0.43, 1.37) * fbm(gas * 0.491));
        var fine: f32 = noise2(gas * vec2f(3.17, 2.49) + vec2f(belt));
        var value: f32 = 0.21 + 0.73 * belt + 0.291 * fine;
        var sunrise: f32 = smoothstep(-0.071, 1.0, 0.931 * local.x + 0.169 * local.y - 0.269 * depth);
        var mask: f32 = 1.0 - smoothstep(0.993, 1.003, r);
        var globe: vec3f = vec3f(0.061, 0.153, 0.267) * mix(0.879, value, 0.33 + 0.67 * sunrise) + vec3f(0.537, 0.419, 0.419) * value * value * sunrise;
        sky = mix(sky, globe, mask * sat(0.59 + local.x));
        var arc: f32 = pow(sat(0.977 * local.x + 0.211 * local.y), 3.71);
        sky += vec3f(1.391, 0.711, 0.391) * arc * (bell((r - 0.997) * 111.0) + 0.23 * bell((r - 1.0) * 23.71));
    }
    return sky;
}

fn almanacHeavensAuthored(ray: vec3f) -> vec3f {
    var h: f32 = max(0.0, ray.y);
    var t: f32 = phaseAngle();
    var direction: vec2f = vec2f(atan2(ray.x, ray.z), asin(clamp(ray.y, -1.0, 1.0)));
    var dusk: vec3f = mix(vec3f(0.241, 0.381, 0.531), vec3f(0.067, 0.153, 0.269), smoothstep(0.0, 0.161, h));
    var sky: vec3f = mix(dusk, vec3f(0.009, 0.037, 0.093), smoothstep(0.143, 0.481, h));
    var coord: vec2f = direction * 337.1;
    var star: f32 = hashCell(vec2i(floor(coord)));
    var starlight: vec3f = vec3f(0.511, 0.711, 0.931) * bell(length(fract(coord) - vec2f(0.5)) * 5.9) * smoothstep(0.989, 1.0, star);
    var facing: vec3f = normalize(vec3f(0.169, 0.157, 1.0));
    var across: vec3f = normalize(cross(vec3f(0.13, 1.0, 0.0), facing));
    var up: vec3f = cross(facing, across);
    var local: vec2f = vec2f(dot(ray, across), dot(ray, up)) / 0.301;
    var r: f32 = length(local);
    sky += starlight * smoothstep(1.001, 1.017, r) * smoothstep(0.13, 0.191, h);
    sky = almanacPlanet(sky,local,r,t);

    sky = mix(sky, vec3f(0.137, 0.279, 0.491), 1.0 - smoothstep(0.019, 0.107, h));
    return almanacCloudsAuthored(sky, ray);
}

fn almanacHeavensVista(ray: vec3f) -> vec3f {
    var h: f32 = max(0.0, ray.y);
    var t: f32 = phaseAngle();
    var facing: vec3f = normalize(vec3f(0.169, 0.157, 1.0));
    var frontFacing: f32 = dot(ray, facing);
    var limbSide: f32 = sat(0.5 + 0.5 * frontFacing);

    // 360-degree subarctic twilight sky: luminous dusk toward the planet, deeper midnight indigo opposite
    var lowTint: vec3f = mix(vec3f(0.175, 0.295, 0.435), vec3f(0.241, 0.381, 0.531), limbSide);
    var midTint: vec3f = mix(vec3f(0.048, 0.118, 0.228), vec3f(0.067, 0.153, 0.269), limbSide);
    var dusk: vec3f = mix(lowTint, midTint, smoothstep(0.0, 0.161, h));
    var sky: vec3f = mix(dusk, vec3f(0.009, 0.037, 0.093), smoothstep(0.143, 0.52, h));

    // Faint 3D seamless galactic dust band arching across the high night sky
    var galAxis: vec3f = normalize(vec3f(-0.61, 0.47, 0.64));
    var galBand: f32 = bell(dot(ray, galAxis) * 4.4);
    var galTex: vec2f = volumeAt(ray * 1.45 + vec3f(0.27, 0.51, 0.19));
    var galDetail: f32 = smoothstep(0.28, 0.78, galTex.x * 0.72 + galTex.y * 0.36);
    sky += vec3f(0.022, 0.036, 0.064) * galBand * galDetail * smoothstep(0.12, 0.42, h);

    // Seamless 3D isotropic stars (bright + faint field), occluded ONLY in front of the true planet
    var across: vec3f = normalize(cross(vec3f(0.13, 1.0, 0.0), facing));
    var up: vec3f = cross(facing, across);
    var local: vec2f = vec2f(dot(ray, across), dot(ray, up)) / 0.301;
    var r: f32 = length(local);
    var planetOcc: f32 = 1.0;
    if (frontFacing > 0.0) { planetOcc = smoothstep(1.001, 1.017, r); }

    var starVis: f32 = smoothstep(0.08, 0.21, h) * planetOcc;
    if (starVis > 0.001) {
        var stars: vec3f = almanacStarLayer(ray, 148.0, 0.968, t) * 1.05;
        stars += almanacStarLayer(ray, 236.0, 0.962, t) * 0.46;
        sky += stars * starVis;
    }

    // Ringed gas giant and illuminated planetary rings strictly in the forward hemisphere (frontFacing > 0)
    if (frontFacing > 0.0) {
        sky = almanacPlanet(sky,local,r,t);
    }

    // Horizon marine dusk haze blending smoothly to the distant stormy sea below ray.y = 0
    var horizonFog: vec3f = mix(vec3f(0.104, 0.218, 0.388), vec3f(0.137, 0.279, 0.491), limbSide);
    sky = mix(sky, horizonFog, 1.0 - smoothstep(0.019, 0.112, h));
    if (ray.y < 0.0) {
        sky = mix(sky, vec3f(0.061, 0.123, 0.181), smoothstep(0.0, 0.018, -ray.y));
    }
    return almanacCloudsVista(sky, ray);
}

fn heavens(ray: vec3f) -> vec3f {
    var motion: f32 = almanacView();
    if (motion <= 0.0) { return almanacHeavensAuthored(ray); }
    if (motion >= 1.0) { return almanacHeavensVista(ray); }
    return mix(almanacHeavensAuthored(ray), almanacHeavensVista(ray), motion);
}

fn brokenShelf(eye: vec3f, ray: vec3f, limit: f32, west: bool) -> vec4f {
    var best: vec4f = vec4f(0.0,0.0,0.0,limit);
    if (ray.z<=0.0 || eye.z+limit*ray.z<12.91) { return best; }
    for (var k: i32 = 0; k<3; k++) {
        var layer: f32 = f32(k);
        var a: f32 = 0.619+0.049*layer;
        var x: f32 = eye.x-a*eye.z+20.71+2.61*layer;
        var v: f32 = a*ray.z-ray.x;
        if (v<0.111) { continue; }
        var begin: f32 = (x-2.83)/v;
        var end: f32 = min(best.w,(x+0.17)/v);
        if (end<=begin) { continue; }
        var index: f32 = max(28.0,floor((eye.z+ray.z*begin)/0.451)-1.0);
        for (var j: i32 = 0; j<39; j++) {
            var i: f32 = index+f32(j);
            if (i>=256.0) { break; }
            var baseZ: f32 = 0.451*i+0.131*sin(2.391*i+1.711*layer);
            var endZ: f32 = 0.451*(i+1.0)+0.131*sin(2.391*(i+1.0)+1.711*layer);
            var face: f32 = (baseZ-eye.z)/ray.z;
            if (face>=end) { break; }
            var cell: vec4f = textureLoad(ridgeTex,vec2i(i32(i),k),0);
            // A separate chain of storm-cut stacks beyond the western
            // reefs. Slice the far shelf into islands, with lower shelves
            // where the sea cuts through the layered basalt.
            if (west) {
                var run: f32 = baseZ-0.21*layer;
                var mass: f32 = 1.0-smoothstep(4.0,10.7,abs(run-25.0));
                mass += 1.0-smoothstep(0.7,3.1,abs(run-39.0));
                mass += 1.0-smoothstep(3.1,8.1,abs(run-51.0));
                mass += 1.0-smoothstep(3.9,17.0,abs(run-79.0));
                var col: f32 = 0.67+0.19*cos(0.77*run+0.43*layer)+0.14*cell.z;
                cell.y = cell.y*(0.21+0.47*mass)+8.9*mass*col-2.76;
                cell.x += 0.19*(cell.z-0.5);
                if (cell.y<=0.01) { continue; }
            }
            var side: f32 = (x-cell.x)/v;
            var hit: f32 = max(side,face);
            var stop: f32 = min(end,(endZ-eye.z)/ray.z);
            if (hit>=stop) { continue; }
            var slope: f32 = 0.113+0.913*(cell.z-0.5);
            var capY: f32 = cell.y+(baseZ-eye.z)*slope;
            var dh: f32 = ray.y+ray.z*slope;
            var roof: f32 = (capY-eye.y)*polar(dh)/max(0.000001,abs(dh));
            if (dh<0.0) { hit = max(hit,roof); }
            else { stop = min(stop,roof); }
            if (hit>=stop) { continue; }
            var p: vec3f = eye+ray*hit;
            var u: f32 = (p.z-baseZ)/(endZ-baseZ);
            var lip: f32 = min(cell.y-p.y,min(u,1.0-u));
            var key: f32 = 0.081+0.179*cell.z;
            if (side<face) { key *= 0.391; }
            var uv: vec2f = vec2f(1.71*p.z,0.791*p.y);
            if (side<face) { uv.x = 1.71*p.x; }
            if (hit==roof) { uv = p.xz*1.31; key = 0.57; }
            var grain: f32 = fbm(uv+vec2f(layer*13.0));
            var chips: f32 = fbm(uv*vec2f(3.117,5.917)+vec2f(grain));
            var wet: f32 = bell((p.y-0.57)*1.91);
            var moss: f32 = smoothstep(0.49,0.719,grain+0.271*(chips-0.51)+0.191*bell((p.y-cell.y)*0.791));
            var frost: f32 = bell((p.y-cell.y+0.83*(chips-0.57))*2.031)*smoothstep(4.7,8.3,p.y);
            var ice: f32 = smoothstep(0.41,0.617,chips+0.431*(grain-0.51))*frost;
            moss *= (1.0-ice)*smoothstep(0.319,0.661,0.731*grain+0.53*chips);
            var c: vec3f = vec3f(0.091,0.121,0.149)*(0.43+chips)*key;
            c += vec3f(0.157,0.137,0.037)*moss*(0.27+key)*(0.49+0.71*grain);
            c += vec3f(0.271,0.419,0.59)*ice;
            c *= 0.63+0.37*smoothstep(0.0,0.179,lip);
            c += vec3f(0.089,0.147,0.217)*wet;
            best = vec4f(c,hit);
            break;
        }
    }
    return best;
}
fn coastline(eye: vec3f, ray: vec3f, limit: f32) -> vec4f {
    if (ray.z>=0.0) { return brokenShelf(eye,ray,limit,false); }
    // The western islands lie beyond the edge of the breaker field.
    // Keep the distance parameter in world units for depth comparison.
    var origin: vec3f = vec3f(0.79*(eye.x-6.0),1.21*eye.y,-0.89*(eye.z+23.0));
    var direction: vec3f = vec3f(0.79*ray.x,1.21*ray.y,-0.89*ray.z);
    return brokenShelf(origin,direction,limit,true);
}
fn transmission(p: vec3f) -> f32 {
    var axis: vec3f = sun()/sun().z;
    var q: vec2f = (p.xy-axis.xy*(p.z-9.0)-vec2f(-4.0,2.0))/0.061+vec2f(256.0,128.0);
    var light: f32 = 1.0;
    if (q.x>=0.0 && q.x<512.0 && q.y>=0.0 && q.y<256.0) {
        var z: f32 = textureLoad(solarTex,vec2i(q),0).w;
        light = 1.0-smoothstep(0.041,0.237,z-p.z);
    }
    var motion: f32 = almanacView();
    if (motion<=0.0) { return light; }
    var edge: vec2f = min(q,vec2f(512.0,256.0)-q);
    var overlap: f32 = smoothstep(0.0,17.0,min(edge.x,edge.y))*smoothstep(-3.17,-0.37,p.z);
    if (overlap>=1.0) { return light; }
    var farUV: vec2f = (p.xy-axis.xy*p.z+vec2f(56.5,14.0))/vec2f(0.13671875,0.15625);
    if (min(farUV.x,farUV.y)<0.0 || farUV.x>=768.0 || farUV.y>=256.0) { return light; }
    var occluder: f32 = textureLoad(solarTex,vec2i(farUV)+vec2i(0,256),0).w;
    var wide: f32 = 1.0-smoothstep(0.113,0.39,occluder-p.z);
    return mix(light,wide,motion*(1.0-overlap));
}

fn joint(p: vec2f) -> f32 {
    var key: vec2f = floor(p);
    var a: f32 = 7.0;
    var b: f32 = 7.0;
    for (var i: i32 = 0; i<9; i++) {
        var id: vec2f = key+vec2f(f32(i%3)-1.0,f32(i/3)-1.0);
        var q: vec2f = p-id-vec2f(0.13)-0.74*vec2f(hashCell(vec2i(id)),hashCell(vec2i(id+vec2f(11.0,21.0))));
        var d: f32 = dot(q,q);
        b = min(b,max(a,d));
        a = min(a,d);
    }
    return sqrt(b)-sqrt(a);
}
fn wetStone(p: vec3f, n: vec3f, ray: vec3f, z: f32) -> vec3f {
    var site: vec2f = siteAt(p.xz);
    var q: vec2f = p.xz-centre(site);
    var seed: f32 = hashCell(vec2i(site*2.0));
    var shape: vec4f = basalt(site);
    var rim: f32 = shape.y-hexagon(q);
    var gap: f32 = shape.x+dot(q,shape.zw)-p.y;
    var crown: f32 = smoothstep(0.81,0.97,n.y);
    var edge: f32 = 1.0-smoothstep(0.0,0.13,max(rim,gap));
    var footprint: f32 = z/uniforms.resolution.y;
    var uv: vec2f = vec2f(p.x-0.731*p.z,p.y+0.617*p.z);
    if (n.y>0.87) { uv = p.xz; }
    uv += vec2f(19.371*seed,3.17*seed);
    var mass: f32 = fbm(uv*3.71);
    var chips: f32 = fbm(uv*13.791+vec2f(1.713*mass));
    var grit: f32 = mix(noise2(uv*89.19),0.5,smoothstep(0.007,0.027,footprint));
    var ribs: f32 = fbm(uv*vec2f(17.71,2.37)+vec2f(0.39*mass));
    var split: f32 = joint(uv*vec2f(2.71,2.31)+vec2f(0.117*chips+0.031*grit,0.13*mass));
    var scratch: f32 = 1.0-smoothstep(0.003,0.019+footprint,split);
    var chip: f32 = (0.5-chips)+0.311*(grit-0.5);
    var thin: f32 = bell((split-0.037)*41.0);
    var wet: f32 = smoothstep(0.421,0.457,mass+0.119*chips-0.291*edge);
    var exposed: f32 = transmission(p);
    var bump: vec3f = vec3f(ribs-0.531,0.57*chip,mass-0.47+0.117*thin);
    var face: vec3f = normalize(n+bump*(0.191+0.341*edge+0.211*crown));
    var direct: f32 = sat(dot(face,sun()))*exposed;
    var crack: f32 = (1.0-0.857*scratch)*(0.311+0.689*smoothstep(0.0,0.039,max(rim,gap)));
    var grain: f32 = (0.611+0.39*chips+0.31*grit)*(0.41+0.711*mass);
    var stone: vec3f = vec3f(0.017,0.029,0.047)*grain*(0.43+0.79*seed);
    var moss: f32 = smoothstep(0.781,0.937,mass+0.479*(ribs-0.39)+0.311*(grit-0.47));
    stone += vec3f(0.113,0.089,0.013)*moss*(0.37+grit);
    var amber: f32 = direct*(0.037+0.493*edge+0.171*thin)*grain;
    stone += vec3f(0.191,0.099,0.039)*amber;
    var r: vec3f = reflect(ray,face);
    var sky: f32 = smoothstep(-0.019,0.317,r.y);
    var fresnel: f32 = pow(1.0-sat(-dot(ray,face)),3.73);
    var rimSky: f32 = smoothstep(0.37,0.91,0.151+chips+rim*0.31)*sat(n.y*0.71+0.291);
    stone += vec3f(0.027,0.069,0.131)*rimSky*(0.391+0.711*wet);
    var glaze: f32 = sky*(0.231+0.571*wet+0.29*edge)*fresnel;
    stone += vec3f(0.131,0.247,0.459)*glaze;
    var spec: f32 = pow(sat(dot(r,sun())),51.31);
    stone += vec3f(2.71,1.37,0.471)*spec*exposed*(0.011+0.071*wet+0.159*edge);
    var rough: f32 = smoothstep(0.23,0.731,0.591*grit+chip+0.117)*smoothstep(0.39,0.611,mass);
    var flash: f32 = bell((r.x+0.143-0.171*mass)*6.91)*sat(r.z);
    stone += vec3f(0.761,0.391,0.137)*flash*crown*rough*exposed*wet;
    var pool: f32 = crown*smoothstep(0.067,0.129,rim)*smoothstep(0.471,0.493,0.471+chip*0.19+0.21*mass-0.269*length(q)+0.219*(seed-0.51));
    var glimmer: vec3f = vec3f(0.061,0.119,0.211)*(0.37+0.131*grit+fresnel);
    glimmer += vec3f(0.491,0.279,0.113)*flash*rough*exposed;
    var blue: f32 = bell((r.x+0.411)*5.371)*smoothstep(0.37,0.51,r.y)*sat(r.z);
    glimmer += vec3f(0.131,0.283,0.479)*blue;
    stone = mix(stone*crack,glimmer,pool);
    var dark: f32 = smoothstep(-0.07,0.371,p.y-0.119*mass);
    return stone*(0.411+0.589*dark);
}
// A ray over a bilinear cell has a quadratic signed gap. Check the
// interior minimum too, so grazing rays see the front of a breaker.
// Keep the original floating-point coordinates through interpolation.
// Offset only the integer texel address into the wider wave field.
fn tideSample(cell: vec2i) -> vec4f {
    var shift: vec2i = vec2i(320,512);
    var prior: vec2i = clamp(cell,vec2i(0),vec2i(639,511));
    if (all(prior==cell)) { return textureLoad(landTex,cell+shift,0); }
    var motion: f32 = almanacView();
    if (motion<=0.0) { return textureLoad(landTex,prior+shift,0); }
    var key: vec2i = clamp(cell+shift,vec2i(0),vec2i(1023));
    var wave: vec4f = textureLoad(landTex,key,0);
    if (motion>=1.0) { return wave; }
    return mix(textureLoad(landTex,prior+shift,0),wave,motion);
}
fn levelAt(cell: vec2f) -> f32 {
    return tideSample(vec2i(cell)).x;
}
fn firstWater(eye: vec3f, ray: vec3f, origin: vec2f, speed: vec2f, inv: vec2f, dir: vec2f, start: f32, limit: f32) -> f32 {
    var t: f32 = start;
    var cell: vec2f = floor(origin+speed*t);
    var side: vec2f = cell+dir;
    var along: vec2f = dir*2.0-vec2f(1.0);
    for (var i: i32 = 0; i<19; i++) {
        var exitAt: vec2f = (side-origin)*inv;
        var end: f32 = min(limit,min(exitAt.x,exitAt.y));
        var a: f32 = levelAt(cell);
        var b: f32 = levelAt(cell+vec2f(1.0,0.0));
        var c: f32 = levelAt(cell+vec2f(0.0,1.0));
        var d: f32 = levelAt(cell+vec2f(1.0));
        var lo: vec2f = clamp(origin+speed*t-cell,vec2f(0.0),vec2f(1.0));
        var hi: vec2f = clamp(origin+speed*end-cell,vec2f(0.0),vec2f(1.0));
        var g: f32 = eye.y+ray.y*t-mix(mix(a,b,lo.x),mix(c,d,lo.x),lo.y);
        var h: f32 = eye.y+ray.y*end-mix(mix(a,b,hi.x),mix(c,d,hi.x),hi.y);
        if (g<=0.0) { return t; }
        var curve: f32 = (b+c-a-d)*(hi.x-lo.x)*(hi.y-lo.y);
        var slope: f32 = h-g-curve;
        if (h<=0.0 || (curve>0.0 && slope<0.0 && slope> -2.0*curve)) {
            var disc: f32 = slope*slope-4.0*g*curve;
            if (disc>=0.0 || h<=0.0) {
                var fraction: f32 = 2.0*g/max(0.00000001,sqrt(max(0.0,disc))-slope);
                return mix(t,end,clamp(fraction,0.0,1.0));
            }
        }
        if (end>=limit) { break; }
        if (exitAt.x<=exitAt.y) { cell.x += along.x; side.x += along.x; }
        else { cell.y += along.y; side.y += along.y; }
        t = end;
    }
    return limit;
}
fn waveDepth(eye: vec3f, ray: vec3f, limit: f32) -> f32 {
    var motion: f32 = almanacView();
    if (motion<=0.0 && ray.y>= -0.0001) { return limit; }
    if (ray.y>=0.0 && eye.y>=2.071) { return limit; }
    var origin: vec2f = eye.xz*16.0+vec2f(196.5,-0.5);
    var speed: vec2f = ray.xz*16.0;
    var dir: vec2f = step(vec2f(0.0),speed);
    var along: vec2f = dir*2.0-vec2f(1.0);
    var inv: vec2f = along/max(vec2f(0.00000001),abs(speed));
    var start: f32 = 0.01;
    if (ray.y<0.0) { start = max(0.01,(2.071-eye.y)/ray.y); }
    var stop: f32 = min(limit,(511.0-origin.y)*inv.y);
    if (motion>0.0) {
        var edge: vec2f = mix(vec2f(-320.0,-512.0),vec2f(703.0,511.0),dir);
        var leave: vec2f = (edge-origin)*inv;
        stop = min(limit,min(leave.x,leave.y));
        if (ray.y>0.0) { stop = min(stop,(2.071-eye.y)/ray.y); }
    }
    var tile: vec2f = floor((origin+speed*start)/8.0);
    for (var i: i32 = 0; i<259; i++) {
        if (i==129 && motion<=0.0) { break; }
        if (start>=stop) { break; }
        var exitAt: vec2f = ((tile+dir)*8.0-origin)*inv;
        var end: f32 = min(stop,min(exitAt.x,exitAt.y));
        var key: vec2i = vec2i(clamp(tile,vec2f(0.0),vec2f(79.0,63.0)));
        var peak: f32 = -7.0;
        if (motion<1.0) {
            peak = textureLoad(roofTex,key+vec2i(40,64),0).y;
        }
        if (motion>0.0) {
            var bank: vec2i = clamp(vec2i(tile)+vec2i(40,64),vec2i(0),vec2i(127));
            peak = max(peak,textureLoad(roofTex,bank,0).x);
        }
        if (eye.y+ray.y*end<=peak+0.0001 || (ray.y>0.0 && eye.y+ray.y*start<=peak+0.0001)) {
            var hit: f32 = firstWater(eye,ray,origin,speed,inv,dir,start,end);
            if (hit<end) { return hit; }
        }
        if (exitAt.x<=exitAt.y) { tile.x += along.x; }
        else { tile.y += along.y; }
        start = end;
    }
    if (start>=limit || ray.y>=0.0) { return limit; }
    return min(limit,-eye.y/ray.y);
}
fn swellAt(p: vec2f) -> vec4f {
    var q: vec2f = clamp(p*16.0+vec2f(196.5,-0.5),vec2f(0.0),vec2f(638.99994,510.99997));
    if (almanacView()>0.0) {
        q = clamp(p*16.0+vec2f(196.5,-0.5),vec2f(-320.0,-512.0),vec2f(702.99994,510.99997));
    }
    var cell: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var a: vec4f = mix(tideSample(cell),tideSample(cell+vec2i(1,0)),f.x);
    var b: vec4f = mix(tideSample(cell+vec2i(0,1)),tideSample(cell+vec2i(1)),f.x);
    return mix(a,b,f.y);
}
fn tideHeight(p: vec2f) -> f32 {
    return swellAt(p).x;
}
fn ocean(p: vec3f, ray: vec3f, d: f32) -> vec3f {
    var wave: vec4f = swellAt(p.xz);
    var t: f32 = phaseAngle();
    var e: vec2f = vec2f(0.041,0.0);
    var z: f32 = tideHeight(p.xz);
    var n: vec3f = normalize(vec3f(z-tideHeight(p.xz+e),e.x,z-tideHeight(p.xz+e.yx)));
    var detail: f32 = 1.0-smoothstep(14.0,37.0,d);
    var motion: f32 = almanacView();
    var swell: f32 = 1.0-smoothstep(23.0,31.5,mix(p.z,abs(p.z),motion));
    var gust: f32 = fbm(p.xz*vec2f(1.11,1.61)+vec2f(0.79*sin(t),0.331*cos(t)));
    gust = mix(0.5,gust,1.0-smoothstep(21.0,51.0,d));
    var flow: vec2f = p.xz*vec2f(2.91,5.39)+vec2f(1.53*gust+0.31*sin(t),0.73*cos(3.0*t)+3.11*wave.z);
    var wind: f32 = mix(0.51,fbm(flow),1.0-smoothstep(13.0,39.0,d));
    var streak: f32 = mix(0.5,noise2(p.xz*vec2f(11.79,24.31)+vec2f(wind*2.71)),detail);
    var normal: vec3f = normalize(n+vec3f(gust-0.49,0.0,wind+0.53*streak-0.751)*(0.617*detail+0.17));
    var r: vec3f = reflect(ray,normal);
    var fresnel: f32 = pow(1.0-sat(dot(-ray,normal)),3.71);
    var lather: f32 = wave.w;
    var crest: f32 = wave.y*swell;
    var web: f32 = abs(fbm(flow*1.17+vec2f(0.73*wind))-0.497);
    var bubbles: f32 = 1.0-smoothstep(0.011,0.097,web);
    var band: f32 = crest+1.091*lather+0.297*bell((p.z-6.371)*0.73);
    var foam: f32 = smoothstep(0.791,1.331,0.719*wind+0.201*wave.z+0.519*band+0.19*(streak-0.5));
    foam *= 0.119+0.881*bubbles;
    foam += 0.677*smoothstep(0.741,1.21,wind+0.471*crest+0.631*lather+0.29*(gust-0.5));
    var breaker: f32 = smoothstep(0.79,1.21,crest+0.31*(wave.z-0.51)+0.61*(wind-0.53)+0.173*(streak-0.5));
    foam += breaker*(0.33+0.91*bubbles);
    foam += 0.57*smoothstep(0.371,0.913,lather+0.41*(wind-0.5))*(0.119+0.97*bubbles);
    var light: f32 = sat(0.537+0.419*dot(normal,sun())+0.211*gust);
    var water: vec3f = mix(vec3f(0.001,0.013,0.031),vec3f(0.003,0.093,0.13),light);
    water += vec3f(0.009,0.411,0.391)*crest*(0.47+light)*smoothstep(0.31,0.791,wave.x);
    var horizon: vec3f = vec3f(0.073,0.147,0.23)*(0.51+wind);
    var c: vec3f = mix(water,horizon,0.71*fresnel);
    var strip: f32 = 1.0-smoothstep(13.0,43.0,d);
    var flash: f32 = pow(sat(dot(sun(),r)),31.0+59.0*detail);
    c += vec3f(0.341,0.491,0.651)*flash*(0.27+0.719*strip);
    var reach: f32 = 0.0;
    if (d<17.0 && abs(p.x)<5.71) { reach = 1.0; }
    if (motion>0.0) {
        var shore: f32 = (1.0-smoothstep(16.0,26.0,d))*smoothstep(-0.43,0.09,r.y);
        reach = mix(reach,shore,motion);
    }
    if (reach>0.0) {
        var mirror: vec4f = columns(p+0.019*n,r,0.031,6.31);
        if (mirror.w<6.31) {
            var rock: vec3f = vec3f(0.029,0.041,0.061)*(0.391+0.61*sat(mirror.y));
            c = mix(c,rock,(0.517+0.449*fresnel)*(1.0-smoothstep(2.0,6.31,mirror.w))*reach);
        }
    }
    // The horizon takes over at subpixel wavelengths. Evaluate the
    // remaining roughness in angular space to avoid flicker in motion.
    var azimuth: f32 = 0.0;
    if (dot(ray.xz,ray.xz)>0.00000001) { azimuth = atan2(ray.x,ray.z); }
    var fall: f32 = 0.741*ray.y;
    var normalUV: vec2f = vec2f(azimuth*103.71,fall*711.3);
    var haze: f32 = noise2(normalUV*0.31+vec2f(0.731*cos(t),0.271*sin(t)));
    var caps: f32 = noise2(normalUV+vec2f(1.17*haze,0.931*sin(2.0*t)+1.31*haze));
    // Cross to a second azimuth chart before reaching the rear seam.
    // At the pole use the water contact itself instead of an undefined angle.
    if (ray.z<0.0) {
        var back: f32 = atan2(-ray.x,-ray.z);
        var rearUV: vec2f = vec2f(back*103.71,fall*711.3);
        var blur: f32 = noise2(rearUV*0.31+vec2f(0.731*cos(t),0.271*sin(t)));
        var foamTip: f32 = noise2(rearUV+vec2f(1.17*blur,0.931*sin(2.0*t)+1.31*blur));
        var amount: f32 = smoothstep(0.0,0.39,-ray.z);
        haze = mix(haze,blur,amount);
        caps = mix(caps,foamTip,amount);
    }
    if (abs(ray.y)>0.58) {
        var seaUV: vec2f = p.xz*vec2f(5.71,10.39);
        var cloud: f32 = noise2(seaUV*0.31+vec2f(0.731*cos(t),0.271*sin(t)));
        var speck: f32 = noise2(seaUV+vec2f(1.17*cloud,0.931*sin(2.0*t)+1.31*cloud));
        var amount: f32 = smoothstep(0.58,0.89,abs(ray.y))*motion;
        haze = mix(haze,cloud,amount);
        caps = mix(caps,speck,amount);
    }
    var white: f32 = smoothstep(0.661,0.971,caps+0.39*(haze-0.5));
    var head: f32 = 0.33+0.531*haze+0.43*caps;
    var openSea: vec3f = vec3f(0.039,0.093,0.151)*head;
    openSea += vec3f(0.109,0.171,0.237)*white*(1.0-smoothstep(41.0,111.0,d));
    var nearSea: vec3f = mix(c,vec3f(0.571,0.931,1.271)*(0.37+0.711*light),sat(foam)*strip);
    return mix(nearSea,openSea,smoothstep(16.11,35.17,d));
}
// Sample the long curtain of spray where the waves reach the
// receding stepped rock. Integrate in front of the closest surface.

fn seaAir(eye: vec3f, ray: vec3f, color: vec3f, depth: f32) -> vec3f {
    var t: f32 = phaseAngle();
    if (depth<9.0 || ray.y>0.17) { return color; }
    var start: f32 = 9.0;
    var stepSize: f32 = (min(61.0,depth)-start)/9.0;
    var sum: f32 = 0.0;
    var glow: f32 = 0.0;
    for (var i: i32 = 0; i<9; i++) {
        var d: f32 = start+(f32(i)+0.5)*stepSize;
        var p: vec3f = eye+ray*d;
        var foot: f32 = 0.591*p.z-17.731+1.3*sin(0.617*p.z);
        var sand: f32 = min(abs(p.x-foot)*0.21,abs(p.x+1.91+0.117*p.z)*0.347+0.11*max(0.0,p.z-17.0));
        if (p.z<0.0 && almanacView()>0.0) {
            var bay: f32 = abs(p.x+4.31+1.77*cos(p.z*0.351));
            var surf: f32 = 0.19*bay+0.17*max(0.0,-p.z-26.0);
            var cliff: f32 = abs(0.79*(p.x-6.0)+0.551*(p.z+23.0)+18.71);
            surf = min(surf,cliff*0.21+0.29*max(0.0,p.z+36.0));
            sand = mix(sand,surf,smoothstep(0.0,3.1,-p.z)*almanacView());
        }
        var contact: f32 = bell(sand);
        if (contact<0.015 || p.y>6.0) { continue; }
        var channel: vec2f = vec2f(p.x-0.37*p.z,p.y+0.21*p.z);
        var f: f32 = noise2(channel*vec2f(0.73,1.191)+vec2f(0.33*cos(t),0.711*sin(t)));
        var fine: f32 = noise2(channel*vec2f(4.19,3.711)+vec2f(1.713*f+0.391*cos(3.0*t)));
        var high: f32 = bell((p.y-0.57)/(0.39+1.73*f));
        var v: f32 = high*contact*smoothstep(0.417,0.87,0.613*f+0.387*fine);
        v *= smoothstep(0.0,1.91,depth-d);
        sum += v*stepSize;
        glow += v*stepSize*(0.39+0.511*sat(p.y-0.73));
    }
    var scatter: f32 = 1.0-exp(-sum*(0.097+0.317*uniforms.veil));
    var mist: vec3f = vec3f(0.241,0.431,0.711)*(0.571+glow/max(0.001,sum));
    return mix(color,mist,scatter);
}
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var hit: vec4f = columns(eye,ray,0.01,181.0);
    var z: f32 = waveDepth(eye,ray,hit.w);
    var cliff: vec4f = coastline(eye,ray,z);
    var p: vec3f = eye+ray*z;
    var c: vec3f = vec3f(0.0);
    if (cliff.w<z) {
        var fog: f32 = 1.0-exp(-max(0.0,cliff.w-13.0)*(0.0047+0.011*uniforms.veil));
        var fringe: f32 = fbm(vec2f((eye.x+ray.x*cliff.w)*0.371+1.37,ray.y*39.71));
        var low: f32 = bell((eye.y+ray.y*cliff.w-0.197)*0.711)*(0.51+0.717*fringe);
        var air: vec3f = mix(vec3f(0.107,0.231,0.371),vec3f(0.211,0.357,0.517),low);
        return vec4f(seaAir(eye,ray,mix(cliff.xyz,air,sat(fog+0.171*low)),cliff.w),cliff.w);
    }
    if (z<hit.w) { c = ocean(p,ray,z); }
    else if (z<181.0) { c = wetStone(p,hit.xyz,ray,z); }
    else { return vec4f(heavens(ray),181.0); }
    var haze: f32 = 1.0-exp(-min(47.0,max(0.0,z-5.0))*(0.003+0.021*uniforms.veil));
    c = mix(c,vec3f(0.061,0.123,0.181),haze);
    var distant: vec3f = seaAir(eye,ray,c,z);
    if (z>75.0 && almanacView()>0.0) {
        var horizon: f32 = smoothstep(75.0,179.0,z)*almanacView();
        distant = mix(distant,heavens(ray),horizon);
    }
    return vec4f(distant,z);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
