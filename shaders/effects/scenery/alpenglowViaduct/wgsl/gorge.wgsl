// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    lamps: f32,
    mist: f32,
    pines: f32,
    dusk: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hash21(p: vec2i) -> f32 {
    var uv: vec2f = vec2f((((p+vec2i(1000000000))%vec2i(1000000))*1031)%vec2i(1000000))*0.000001;
    var p3: vec3f = uv.xyx;
    // Bound each stage before reducing. A contracted dot product can
    // otherwise move a stone or a tree across the cell boundary.
    var term: vec3f = min(p3*(p3.yzx+vec3f(33.33)),vec3f(35.0));
    var pair: f32 = min(term.x+term.y,70.0);
    p3 += vec3f(min(pair+term.z,105.0));
    return fract((p3.x + p3.y) * p3.z);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(vec2i(round((i)*100.0))), hash21(vec2i(round((i + vec2f(1.0, 0.0))*100.0))), u.x),
               mix(hash21(vec2i(round((i + vec2f(0.0, 1.0))*100.0))), hash21(vec2i(round((i + vec2f(1.0, 1.0))*100.0))), u.x), u.y);
}

fn fbm4(coord: vec2f) -> f32 {
    var q: vec2f = coord;
    var s: f32 = 0.0;
    var a: f32 = 0.53;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80*q.x+0.60*q.y,0.80*q.y-0.60*q.x)*2.03+vec2f(13.7,9.3);
        a *= 0.48;
    }
    return s;
}

fn viaductX(z: f32) -> f32 {
    return 1.7 + 0.012 * z * z;
}

fn ridgeFbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var s: f32 = 0.0;
    var a: f32 = 0.52;
    var w: f32 = 1.0;
    for (var i: i32 = 0; i < 4; i++) {
        var n: f32 = 1.0 - abs(2.0 * noise2(p) - 1.0);
        n = n * n * w;
        w = clamp(n * 1.75, 0.20, 1.0);
        s += a * n;
        p = vec2f(1.66 * p.x - 1.22 * p.y, 1.22 * p.x + 1.66 * p.y) + vec2f(11.3, -7.7);
        a *= 0.48;
    }
    return s;
}

// Distant 3D Dolomite mountain range elevation in canyon-aligned coordinates (u = right, v = forward depth).
// Prebaked into gorgeTex.w over u in [-160, 160], v in [92, 284].
fn dolomiteHeight(uv: vec2f) -> f32 {
    var u: f32 = uv.x;
    var v: f32 = uv.y;

    // Left-center monumental serrated Dolomite massif (broad ridge descending smoothly down-right into the V-valley).
    var dMain: vec2f = vec2f((u + 38.0) / 34.0, (v - 168.0) / 28.0);
    var mMain: f32 = 39.5 * exp(-pow(dot(dMain, dMain) + 0.001, 0.74));

    var dLeft: vec2f = vec2f((u + 74.0) / 30.0, (v - 178.0) / 30.0);
    var mLeft: f32 = 36.5 * exp(-pow(dot(dLeft, dLeft) + 0.001, 0.74));

    var dMidRidge: vec2f = vec2f((u + 14.0) / 26.0, (v - 162.0) / 22.0);
    var mMidRidge: f32 = 25.0 * exp(-pow(dot(dMidRidge, dMidRidge) + 0.001, 0.78));

    // Further center-right iconic sunlit Dolomite cathedral spire framed cleanly inside the valley notch.
    var dSpire: vec2f = vec2f((u - 21.0) / 21.0, (v - 224.0) / 24.0);
    var mSpire: f32 = 45.5 * exp(-pow(dot(dSpire, dSpire) + 0.001, 0.70));

    var dSpireL: vec2f = vec2f((u - 1.0) / 17.0, (v - 232.0) / 22.0);
    var mSpireL: f32 = 34.5 * exp(-pow(dot(dSpireL, dSpireL) + 0.001, 0.74));

    // Far-right alpine peak shoulder peeking gently behind the forested right cliff crest.
    var dFarR: vec2f = vec2f((u - 92.0) / 34.0, (v - 196.0) / 30.0);
    var mFarR: f32 = 39.0 * exp(-pow(dot(dFarR, dFarR) + 0.001, 0.76));

    var basePeak: f32 = max(max(mMain, max(mLeft, mMidRidge)), max(max(mSpire, mSpireL), mFarR));
    if (basePeak < 1.5) { return 3.0; }

    // Sharp jagged limestone arêtes, oblique strata crags, and deeply carved vertical couloir chutes.
    var cragUV: vec2f = vec2f(u * 0.046 + v * 0.015, v * 0.040 - u * 0.018);
    var ridgeA: f32 = ridgeFbm4(cragUV + vec2f(2.4, -1.7));
    var ridgeB: f32 = ridgeFbm4(cragUV * 2.55 + vec2f(ridgeA * 0.92, -ridgeA * 0.72));
    var ridgeC: f32 = 1.0 - abs(2.0 * noise2(cragUV * 6.2 + vec2f(ridgeB * 1.1)) - 1.0);

    // Narrow jagged scree gullies and steep snow couloirs slicing down the rock flanks.
    var chuteA: f32 = abs(noise2(vec2f(u * 0.17 + ridgeA * 2.4, v * 0.055)) - 0.5);
    var chuteB: f32 = abs(noise2(vec2f(u * 0.34 - ridgeB * 1.9, v * 0.11 + 4.2)) - 0.5);
    var gullyCarve: f32 = (1.0 - smoothstep(0.015, 0.13, chuteA)) * 5.8
                     + (1.0 - smoothstep(0.012, 0.09, chuteB)) * 2.6;
    gullyCarve *= smoothstep(10.0, 32.0, basePeak);

    var cragLift: f32 = (ridgeA * 0.52 + ridgeB * 0.33 + ridgeC * ridgeC * 0.15 - 0.34) * 20.5 * smoothstep(5.0, 28.0, basePeak);
    return 3.0 + basePeak + cragLift - gullyCarve;
}

// The deck crosses a hanging valley. Store the floor and crest in plan view,
// the fractured escarpment in elevation, so the stone can overhang the track.
fn draw(samplePoint: vec2f) -> vec4f {
    var pixel: vec2f = (samplePoint-vec2f(0.0,96.0))*vec2f(1.25,1.33333333);
    var xz: vec2f = pixel * vec2f(0.16,0.16) - vec2f(66.0,40.0);
    var x: f32 = xz.x;
    var z: f32 = xz.y;
    var valley: f32 = abs(z - 3.0*sin(0.14*x+0.8));
    var slope: f32 = fbm4(xz*0.105);
    var folds: f32 = abs(2.0*fbm4(xz*vec2f(0.24,0.13)+vec2f(0.0,slope))-1.0);
    var lip: f32 = smoothstep(11.0,24.0,-z + (slope-0.48)*4.3 + 1.3*cos(x*0.56));
    lip *= 1.0-0.67*smoothstep(8.0,24.0,x);
    var moraine: f32 = smoothstep(5.0,24.0,valley + 3.2*folds) * smoothstep(1.5,24.0,-x);
    var h: f32 = -4.5+min(4.0,valley*0.26)+1.7*(slope-0.5)+1.1*folds+0.81*max(0.0,fbm4(xz*2.2)-0.4)*smoothstep(0.08,1.6,valley);
    h += (13.5+6.0*(slope-0.4)+1.2*folds)*lip + moraine*(12.8+3.5*slope)*(1.0-0.96*lip);
    // A hanging spur behind the arches. The stream narrows and turns
    // behind its toe, leaving a second treeline visible through the pass.
    var spine: f32 = 6.5+sin(x*0.18+0.76)*3.5+3.0*(slope-0.42);
    var spur: f32 = smoothstep(9.0,27.0,-x)*smoothstep(-5.0,13.0,spine-z);
    var terrace: f32 = 4.5+10.3*smoothstep(0.0,18.0,spine-z)+5.0*(slope-0.43)+folds*2.5;
    h = mix(h,max(h,terrace),spur);
    var approach: f32 = (1.0-smoothstep(1.1,3.1,abs(x-viaductX(z))))*smoothstep(12.0,19.0,-z);
    h = mix(h,min(h,9.38),approach);
    h -= 6.0*smoothstep(32.0,41.0,abs(z));
    // The wooded bank rises behind the original camera. Build it in
    // the same relief map so the trees root on the very same surface.
    var eastBank: f32 = smoothstep(33.5,58.0,x+2.0*folds);
    var saddle: f32 = 0.37+0.63*smoothstep(1.8,23.0,valley);
    var backHill: f32 = 1.8+saddle*(10.9+11.0*(slope-0.37)+2.8*folds+2.2*cos(0.21*z+0.15*x));
    h = mix(h,backHill,eastBank);
    var cap: f32 = 18.5 + 4.9*slope + 1.25*folds + 1.0*sin(x*0.31+1.24) - 7.0*smoothstep(11.0,32.0,-x);
    var xy: vec2f = pixel*vec2f(0.10,0.0625)-vec2f(29.0,6.0);
    var shear: f32 = fbm4(xy*vec2f(0.16,0.085));
    var q: vec2f = vec2f(xy.x+0.18*xy.y+shear*1.9,xy.y-xy.x*0.13);
    var j: f32 = abs(fbm4(q*vec2f(0.55,0.16))*2.0-1.0);
    var beds: f32 = fbm4(q*vec2f(0.27,1.15)+vec2f(0.7*j,0.0));
    var wall: f32 = 19.7+1.55*sin(0.46*xy.x)+4.8*(shear-0.5)+2.2*j+0.69*(beds-0.55);
    wall -= 3.5*smoothstep(8.0,15.0,xy.x);
    wall += 8.0*smoothstep(2.0,19.0,-xy.x);
    wall -= 2.7*(1.0-smoothstep(-2.0,8.0,xy.y));
    var portal: f32 = 1.0-smoothstep(1.4,3.2,length(vec2f(xy.x-5.59,xy.y-10.0)));
    wall = mix(wall,18.16,portal);
    return vec4f(h,cap,wall,dolomiteHeight(pixel*vec2f(0.5,0.375)-vec2f(160.0,-92.0)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
