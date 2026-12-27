// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var coastTex: texture_2d<f32>;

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

fn tauTime() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn solar() -> vec3f { return normalize(vec3f(-0.649,0.057,1.0)); }

// Equirectangular light probe warped toward the horizon and the sea arch.
fn draw(pixel: vec2f) -> vec4f {
    // Keep the original angular pitch over the full forward field.
    // Pack the overhead and rear hemispheres for glossy reflections.
    var signedX: f32 = pixel.x-544.0;
    var xPixel: f32 = abs(signedX);
    var w: f32 = (xPixel+3.25*max(0.0,xPixel-416.0))/960.0;
    w *= 2.0*step(0.0,signedX)-1.0;
    var angle: f32 = w*(1.217+1.92459265*abs(w));
    var v: f32 = (pixel.y+2.0*max(0.0,pixel.y-384.0))/576.0;
    var y: f32 = v*(0.371+0.629*v);
    var dir: vec2f = vec2f(sin(angle),cos(angle));
    var t: f32 = tauTime();
    // Blend the reverse azimuth into a continuous profile behind the eye.
    var x: f32 = mix(angle,sin(angle),smoothstep(1.31,2.711,abs(angle)));
    var dusk: f32 = length(dir-normalize(solar().xz));
    var warmth: f32 = bell(dusk*4.113)*bell(11.71*(y-0.049));
    var sky: vec3f = mix(vec3f(0.119,0.217,0.391),vec3f(0.013,0.041,0.117),1.0-exp(-8.91*y));
    sky += vec3f(0.047,0.021,0.009)*warmth;
    var sun: f32 = bell(91.0*length(vec2f(dusk,y-0.057)));
    sky += vec3f(0.211,0.031,0.011)*sun;
    var starCell: vec2f = vec2f(w*217.0,v*139.0);
    var seed: f32 = hashCell(vec2i(floor(starCell)));
    var star: vec2f = fract(starCell)-vec2f(0.5);
    var glimmer: vec3f = vec3f(0.731,0.891,1.17)*smoothstep(0.979,1.0,seed)*exp(-dot(star,star)*151.0);
    var moon: vec2f = vec2f(x+0.571,y-0.281);
    var rim: f32 = smoothstep(2.691,3.117,abs(angle));
    var seam: vec3f = vec3f(0.031,0.071,0.139)*(1.119-0.71*y);
    if (y>=0.43) {
        sky += glimmer+vec3f(0.041,0.071,0.121)*bell(length(moon)*21.1);
        return vec4f(mix(sky,seam,rim),1.0);
    }
    var plane: vec2f = dir/(0.39+1.411*y);
    var flow: vec2f = turn(vec2f(0.291,0.073),t);
    var haze: f32 = fbm(plane*1.73+flow);
    var p: vec2f = plane*vec2f(3.171,7.711)+vec2f(1.119*haze);
    var cloud: f32 = fbm(p*1.371+flow);
    var fine: f32 = fbm(p*5.171+vec2f(1.191*cloud)+flow);
    var tuft: f32 = fbm(p*13.71+vec2f(1.371*fine)+flow);
    fine = 0.711*fine+0.289*tuft;
    var rolls: f32 = 0.41*cloud+0.39*haze+0.2*fine;
    var deck: f32 = 0.391+0.171*uniforms.storm-0.057*bell((y-0.191)*6.11);
    var windowGap: f32 = bell(dusk*6.1)*bell((y-0.029)*71.0);
    var crest: f32 = fbm(vec2f(x*13.71+0.731*haze,y*47.311+1.011*fine)+flow);
    var cover: f32 = smoothstep(deck,deck+0.117,rolls+0.147*crest-0.091*windowGap);
    cover *= 0.93+0.07*tuft;
    cover *= 1.0-smoothstep(0.261,0.43,y);
    var vapor: vec3f = vec3f(0.011,0.027,0.073)*(0.57+0.79*fine);
    vapor += vec3f(0.13,0.191,0.311)*sq(sat(1.79-2.37*rolls))*fine;
    vapor += vec3f(0.191,0.079,0.011)*warmth*sq(fine+0.171);
    sky = mix(sky,vapor,cover);
    sky += vec3f(0.049,0.091,0.171)*sq(crest)*cover;
    sky += vec3f(2.117,0.417,0.011)*windowGap*(0.691-0.571*cover)*crest;
    var edge: f32 = smoothstep(0.021,0.17,y);
    sky += glimmer*(1.0-cover)*edge;
    var lunar: f32 = 1.0-smoothstep(0.0103,0.0127,length(moon));
    var cut: f32 = smoothstep(0.0103,0.0127,length(moon-vec2f(0.0013,0.0019)));
    sky += vec3f(2.71,2.319,2.017)*lunar*cut+vec3f(0.041,0.071,0.121)*bell(length(moon)*21.1);
    var tear: f32 = smoothstep(0.371,0.691,crest+0.311*(tuft-0.5));
    var beam: f32 = bell((y-0.031+0.013*(haze-0.611))*137.0)*bell(dusk*6.73);
    sky += vec3f(1.337,0.333,0.017)*beam*(1.0-tear);
    sky += vec3f(3.791,0.617,0.011)*bell((y-0.031)*193.31)*bell(dusk*71.0);
    if (y<0.293) {
        var shore: f32 = smoothstep(-0.557,-0.411,x);
        var atmosphere: f32 = 0.0;
        var cliffs: vec3f = vec3f(0.0);
        var through: f32 = 1.0;
        for (var j: i32 = 0; j<4; j++) {
            var k: i32 = 3-j;
            var layer: f32 = f32(k);
            var coast: vec3f = textureLoad(coastTex,vec2i(i32(pixel.x),k),0).xyz;
            var h: f32 = coast.x;
            var ridge: f32 = coast.y;
            var scree: f32 = coast.z;
            if (k==0) {
                var arch: f32 = length(vec2f((x+0.371)*33.0,(y-0.009)*27.0));
                if (arch<0.619+0.199*scree) { continue; }
            }
            var z: f32 = h-y;
            if (z<=0.0) { continue; }
            var uv: vec2f = vec2f(x*33.1+y*11.39+layer*7.0,y*61.31-x*17.91);
            var facets: f32 = fbm(uv+vec2f(1.91*ridge,0.617*scree));
            var seams: f32 = fbm(uv*4.13+vec2f(0.917*facets));
            var light: f32 = smoothstep(0.33,0.691,facets+0.311*(seams-0.5));
            var ledge: f32 = bell((z-0.019)*63.1)*sq(seams);
            var rock: vec3f = vec3f(0.013,0.033,0.053)*(0.371+light);
            rock += vec3f(0.071,0.109,0.089)*ledge;
            var bank: f32 = bell((z+0.057*haze-0.071)*51.13);
            var vapor: f32 = smoothstep(0.311,0.719,0.471*cloud+0.391*crest+0.269*seams);
            rock += vec3f(0.067,0.097,0.157)*bank*vapor*(0.179+0.73*tuft);
            rock += vec3f(0.037,0.061,0.113)*(0.719-0.217*layer);
            var coverage: f32 = smoothstep(0.0,0.00171,z);
            cliffs += through*coverage*rock;
            through *= 1.0-coverage;
            atmosphere = 1.0;
            if (through<=0.0) { break; }
        }
        sky = sky*through+cliffs;
        var foot: f32 = bell((y-0.003)*103.1)*shore;
        var breakers: f32 = smoothstep(0.481,0.719,0.319*fine+0.197*crest+0.47*noise2(vec2f(x*27.0,y*391.0)+flow+vec2f(1.7*tuft)));
        sky += vec3f(0.041,0.073,0.117)*foot*breakers*(0.091+0.91*atmosphere);
        sky += vec3f(0.071,0.111,0.179)*atmosphere*bell((y-0.021)*39.1)*sq(cloud);
    }
    sky = mix(sky,seam,rim);
    return vec4f(sky,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
