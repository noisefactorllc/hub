// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    twist: f32,
    lightning: f32,
    sunbreak: f32,
    wind: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var plane: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.42);
    if (moved) { plane *= rigFov(); }
    plane = turn(plane,0.019*sin(t)+0.007*cos(3.0*t));
    var yz: vec2f = turn(vec2f(plane.y,0.986),-0.084+0.039*(uniforms.altitude-0.5)+0.014*sin(2.0*t));
    var xz: vec2f = turn(vec2f(plane.x,yz.y),0.081*(uniforms.travel-0.5)-0.028*cos(t)+0.254*(1.0-smoothstep(0.637,1.32,uniforms.resolution.x/uniforms.resolution.y)));
    var localRay: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));

}
fn pulse(phase: f32) -> f32 {
    var p: f32 = abs(fract(phase+0.5)-0.5);
    return exp(-187.0*p)+0.57*exp(-371.0*abs(p-0.021));
}
fn strike() -> f32 {
    return uniforms.lightning*(pulse(fract(uniforms.time)-0.002)+0.81*pulse(fract(uniforms.time)-0.639));
}

fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let f = textureSampleLevel(vaporTex,fieldSampler,(coord+vec2f(0.5))/520.0,0.0);
    return mix(f.xz,f.yw,fract(q.z));
}
// Sample a periodic volume along the descent vector, keeping each fall streak on its own slant.
fn drySlot(s: vec2f, t: f32) -> vec3f {
    var phase: f32 = fract(uniforms.time);
    var p: vec2f = turn(s,0.162)*vec2f(1.02,2.7);
    var air: vec3f = vec3f(p.x,p.y,phase);
    var large: f32 = volumeAt(air+vec3f(0.23,0.21,0.13)).x;
    var curl: f32 = volumeAt(air*vec3f(3.7,3.1,1.0)+vec3f(0.0,0.22*large,0.0)).x;
    var billow: f32 = 0.65*large+0.35*curl-0.49;
    var angle: f32 = s.x-0.268*s.y+0.029*sin(s.x*6.6+t)+0.027*billow;
    var swath: f32 = volumeAt(vec3f(1.7*angle,0.376*s.y+0.07*sin(t),0.39)).x;
    var rain: f32 = volumeAt(vec3f(6.3*angle,0.91*s.y+phase,0.81)).x;
    var streak: f32 = volumeAt(vec3f(37.0*angle,2.1*s.y+2.0*phase,0.69)).x;
    var veil: f32 = volumeAt(vec3f(83.0*angle,4.1*s.y+4.0*phase,0.09)).x;
    var shower: f32 = 0.31*rain+0.26*streak+0.19*veil+0.24*swath;
    var curtain: f32 = smoothstep(-0.39,0.261,s.x)*(1.0-smoothstep(0.51,0.788,s.x));
    var solar: f32 = length((s-vec2f(0.881,0.041))*vec2f(0.83,1.85));
    var horizon: f32 = exp(-14.1*abs(s.y+0.019));
    var amber: vec3f = vec3f(2.95,1.82,0.64)*(0.37+1.05*uniforms.sunbreak);
    var col: vec3f = vec3f(0.106,0.138,0.148)*(0.78+0.39*large);
    col += amber*exp(-6.9*solar)*(0.52+0.43*rain)+vec3f(3.85,2.95,1.45)*uniforms.sunbreak*exp(-18.0*solar);
    col += vec3f(0.33,0.252,0.149)*(0.31+0.66*uniforms.sunbreak)*horizon;
    var gap: f32 = smoothstep(0.472,0.916,s.x);
    var bars: f32 = volumeAt(vec3f(s.x*2.46,s.y*23.0+0.261*large,phase)).x;
    col *= 1.0-gap*0.91*smoothstep(0.47,0.681,bars)*smoothstep(0.014,0.116,s.y);
    var caul: f32 = 0.131+0.034*sin(4.4*s.x)+0.094*gap+0.246*billow;
    var underside: f32 = s.y-caul;
    var scud: f32 = volumeAt(air*vec3f(8.6,11.8,2.0)+vec3f(0.0,1.1*billow,0.0)).x;
    var folds: f32 = underside+0.084*(scud-0.51);
    var body: f32 = smoothstep(-0.128,0.061,folds);
    var cloud: vec3f = vec3f(0.017,0.033,0.043)*(0.95+1.6*billow+0.6*scud);
    var jade: f32 = exp(-sq((folds-0.027)*10.0)-sq((s.x+0.042)*2.73));
    cloud += vec3f(0.052,0.216,0.202)*jade*sq(sat(0.59+2.2*billow+1.2*(scud-0.47)));
    var rim: f32 = smoothstep(0.31,0.93,s.x)*exp(-sq(10.6*folds));
    cloud += vec3f(0.24,0.157,0.119)*rim*(0.54+0.55*scud)*uniforms.sunbreak;
    col = mix(col,cloud,body);
    var mist: vec3f = mix(vec3f(0.029,0.047,0.054),vec3f(0.281,0.267,0.227),smoothstep(0.16,0.76,shower));
    var sheet: f32 = curtain*(1.0-smoothstep(-0.087,0.054,folds))*(0.09+0.84*smoothstep(0.24,0.7,swath));
    col = mix(col,mist,0.71*sheet);
    col += vec3f(0.147,0.159,0.143)*sq(veil)*rain*sheet;
    var storm: vec2f = vec2f(s.x+0.243,1.971*(s.y-0.219-0.19*(s.x+0.243)));
    var dist: f32 = length(storm);
    var rot: vec2f = turn(storm,0.877*dist+t);
    var airfoil: vec3f = vec3f(rot.x,rot.y,dist*0.914);
    var wave: f32 = volumeAt(airfoil*1.48).x;
    var tube: f32 = dist+0.217*(wave-0.51)+0.153*billow;
    var roll: vec2f = volumeAt(airfoil*5.81+vec3f(0.129*wave,0.737*tube,0.0));
    var lace: vec2f = volumeAt(airfoil*18.61+vec3f(0.29*roll.x,0.61*tube,0.11*wave));
    var edge: f32 = tube+0.079*(roll.x-0.49)+0.031*(lace.x-0.47);
    var crest: f32 = exp(-sq(10.7*(edge-0.643)));
    var hollow: f32 = exp(-sq(8.1*(tube-0.534)));
    var foldsLit: f32 = sat(0.49+0.83*(wave-0.52)+0.93*(roll.x-0.5)-0.079*roll.y-0.044*lace.y);
    var glint: f32 = pow(sat(0.5+0.86*storm.x+0.36*storm.y),1.5);
    var high: vec3f = vec3f(0.021,0.034,0.039)*(0.37+wave+0.63*lace.x+1.11*billow);
    high += vec3f(0.087,0.124,0.128)*sq(foldsLit)*glint*(0.37+2.18*crest);
    high += vec3f(0.033,0.163,0.137)*glint*hollow*(0.39+0.66*wave);
    var cut: f32 = s.y-0.109-0.271*sq(s.x+0.182)+0.19*billow+0.091*(roll.x-0.5)+0.046*(lace.x-0.5);
    var shelf: f32 = smoothstep(-0.03,0.041,cut);
    var crossWind: f32 = s.y-0.12*s.x-0.23*sq(s.x+0.21);
    var inflow: vec3f = vec3f(1.31*s.x+phase,6.19*crossWind+0.62*billow,0.13);
    var scudBar: f32 = volumeAt(inflow).x;
    var rag: vec2f = volumeAt(6.0*inflow+vec3f(0.39*scudBar));
    var broken: f32 = smoothstep(0.447,0.681,scudBar+0.29*(rag.x-0.5));
    var shaft: f32 = exp(-sq(8.91*(crossWind-0.167)));
    var streaks: vec3f = vec3f(0.029,0.046,0.05)*(0.54+0.93*rag.x-0.029*rag.y);
    high = mix(high,streaks,0.69*broken*shaft);
    return mix(col,high,shelf*(1.0-0.68*gap));
}
// The vorticity axis leans east. Integrate near-to-far across each lifted, rolled lip.
// Horizontal slices rotate in depth, so cloudlets grow over the crest and curl underneath.
fn collar(s: vec2f, t: f32, tier: f32, bg: vec3f) -> vec3f {
    var center: vec2f = vec2f(-0.373+0.034*tier,0.208+0.069*tier);
    var radius: f32 = 0.224+0.144*tier;
    var thick: f32 = 0.039+0.009*tier;
    var offset: vec2f = turn(s-center,-0.078-0.033*tier);
    var x: f32 = offset.x;
    var y: f32 = offset.y-0.022*sq(x/radius)-0.006*sin(13.1*x+0.44*sin(t)+tier);
    var tilt: f32 = 0.377;
    var bound: f32 = radius+3.64*thick;
    if (abs(x)>bound || y < -2.14*thick || y > tilt*radius+2.36*thick) { return bg; }
    var farEdge: f32 = sqrt(max(0.0,sq(bound)-sq(x)));
    var z0: f32 = min(farEdge,(y+1.88*thick)/tilt);
    var z1: f32 = max(-0.024,(y-1.88*thick)/tilt);
    if (z0<=z1) { return bg; }
    var roll: f32 = t+0.511*tier;
    var v: vec2f = vec2f(cos(roll),sin(roll));
    var arc: f32 = sqrt(sat(1.0-sq(x/radius)));
    var eta: f32 = y-tilt*radius*arc;
    var vapor: vec3f = vec3f(1.36*x+fract(uniforms.time),2.16*eta,tier*0.14+0.341*arc);
    var shred: f32 = volumeAt(vapor).x;
    var silk: vec2f = volumeAt(vapor*vec3f(3.0,7.0,2.0)+vec3f(0.213*shred)).xy;
    var lined: f32 = 0.49+0.51*sin(259.0*eta+4.97*shred+2.93*silk.x-2.0*t);
    var enter: f32 = 0.0;
    var outLight: vec3f = vec3f(0.0);
    var stepZ: f32 = (z0-z1)*0.1;
    var rim: f32 = smoothstep(-0.83,0.76,x/radius);
    var lip: f32 = exp(-sq((y-tilt*radius+0.091)/0.039));
    var fill: f32 = sat(1.1-length(vec2f(x/radius,y/(tilt*radius+0.009))));
    var body: vec3f = mix(vec3f(0.017,0.028,0.031),vec3f(0.049,0.099,0.098),rim);
    body += vec3f(0.035,0.137,0.127)*lip*rim*sat(tier);
    var hollow: f32 = exp(-sq(9.1*(fill-0.086)));
    body += vec3f(0.051,0.184,0.167)*rim*hollow*sat(tier);
    var col: vec3f = mix(bg,body,smoothstep(0.007,0.216,fill)*smoothstep(-1.71,0.08,y/thick));
    for (var i: i32 = 0; i < 10; i++) {
        var z: f32 = z0-(f32(i)+0.48)*stepZ;
        var p: vec2f = vec2f(x,z);
        var r: f32 = length(p);
        var u: f32 = (r-radius)/thick;
        var h: f32 = (y-tilt*z)/thick;
        var wall: f32 = length(vec2f(u*0.531,h));
        if (wall > 1.92) { continue; }
        var q: vec2f = vec2f(x*v.x-z*v.y,x*v.y+z*v.x);
        var a: vec3f = vec3f(q.x,0.81*y,q.y)*(2.81-0.29*tier)+vec3f(0.187*tier,0.029*u,0.024*h);
        var puff: vec2f = volumeAt(a);
        var fold: vec2f = volumeAt(3.94*a+vec3f(0.141*puff.x,0.167*puff.x,0.0));
        var height: f32 = 0.94-wall+1.21*(puff.x-0.48)+0.581*(fold.x-0.495);
        var density: f32 = smoothstep(-0.17,0.23,height)*smoothstep(-0.024,0.074,z)*(1.0-smoothstep(1.192,1.913,wall));
        if (density < 0.001) { continue; }
        var detail: vec2f = volumeAt(a*13.9+vec3f(0.37*fold.x));
        var edge: f32 = sat(0.34+0.37*x/radius+0.26*h-0.152*puff.y-0.06*fold.y-0.021*detail.y);
        var inside: f32 = exp(-2.11*max(0.0,height));
        var silver: f32 = (0.28+0.72*rim)*sq(edge)*(0.36+0.96*inside)*(0.32+1.09*detail.x);
        var lobe: vec3f = vec3f(0.022,0.033,0.037)*(0.51+0.77*fold.x+0.6*detail.x);
        lobe += mix(vec3f(0.314,0.282,0.221),vec3f(0.349,0.389,0.378),sat(0.65*tier))*silver;
        lobe += vec3f(0.006,0.037,0.035)*rim*lip*(0.36+0.71*inside)*sat(tier);
        var weight: f32 = (1.0-enter)*(1.0-exp(-density*stepZ*66.0));
        enter += weight;
        outLight += weight*lobe;
        if (enter > 0.992) { break; }
    }
    var trough: f32 = smoothstep(-1.37,-0.43,eta/thick)*(1.0-smoothstep(0.21,1.14,eta/thick));
    var tonal: vec3f = vec3f(0.141,0.167,0.149)*(0.39+0.57*rim)*(0.54+0.46*silk.x)*shred;
    var wrap: f32 = trough*arc*enter;
    var result: vec3f = col*(1.0-enter)+outLight;
    var lipFade: f32 = smoothstep(0.01,0.91,(bound-abs(x))/thick)*smoothstep(-1.69,-0.79,y/thick)*(1.0-smoothstep(1.21,2.33,(y-tilt*radius)/thick));
    return mix(bg,result*(1.0-0.29*wrap*lined)+tonal*wrap*(0.71+0.59*lined),lipFade);
}
fn toe() -> f32 {
    return -0.458+0.074*(uniforms.twist-0.5);
}

fn funnel(s: vec2f, bg: vec3f, t: f32) -> vec3f {
    var h: f32 = s.y+0.039+0.018*(1.0-smoothstep(-0.01,0.111,s.y));
    if (h < -0.027 || h > 0.377) { return bg; }
    var center: f32 = toe()+0.126*h+0.619*sq(h);
    center += (0.0033+0.014*h)*sin(24.0*h+2.0*t)+0.0068*sin(9.0*h-3.0*t);
    var radius: f32 = max(0.013,0.014+0.176*h+4.82*h*h*h)*(0.767+0.446*uniforms.twist);
    var x: f32 = (s.x-center)/radius;
    if (abs(x) > 1.56) { return bg; }
    var rise: f32 = log(max(0.029,h+0.079));
    var a: f32 = rise*2.23-2.0*t;
    var spin: vec2f = vec2f(cos(a),sin(a));
    var band: f32 = 36.61*rise-4.0*t-1.13*x;
    var optical: f32 = 0.0;
    var light: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 15; i++) {
        var z: f32 = 1.451-0.192*f32(i);
        var r: f32 = length(vec2f(x,z));
        if (r > 1.57) { continue; }
        var rotor: vec2f = spin*x+vec2f(-spin.y,spin.x)*z;
        var p: vec3f = vec3f(0.707*rotor.x,1.81*rise-fract(uniforms.time),0.707*rotor.y);
        var n: vec2f = volumeAt(p);
        var m: vec2f = volumeAt(p*4.0+vec3f(0.271*n.x));
        var rib: f32 = sin(band+0.79*z+1.94*n.x+0.87*m.x);
        var d: f32 = 0.94-r+0.63*(n.x-0.5)+0.39*(m.x-0.5)+0.069*rib;
        var fog: f32 = smoothstep(-0.113,0.21,d);
        if (fog < 0.001) { continue; }
        var dust: vec2f = volumeAt(p*11.0+vec3f(0.19*m.x));
        var side: f32 = sat(0.47+0.43*x+0.16*z-0.05*n.y-0.091*m.y-0.031*dust.y);
        var sun: f32 = sq(side)*exp(-2.7*max(0.0,d))*(0.763+0.356*rib+0.53*(dust.x-0.5));
        var ash: vec3f = mix(vec3f(0.36,0.241,0.16),vec3f(0.178,0.203,0.193),smoothstep(0.013,0.23,h));
        ash += vec3f(0.364,0.256,0.118)*sq(sat(x+0.12))*(0.45+0.62*uniforms.sunbreak);
        var tint: vec3f = ash*(0.071+0.063*m.x+0.033*rib+1.177*sun);
        var weight: f32 = (1.0-optical)*fog;
        light += tint*weight;
        optical += weight;
        if (optical > 0.99) { break; }
    }
    var fade: f32 = smoothstep(-0.015,0.009,h)*(1.0-smoothstep(0.187,0.352,h))*(1.0-smoothstep(1.27,1.559,abs(x)));
    return mix(bg,bg*(1.0-optical)+light,fade);
}
fn touchdown(s: vec2f, t: f32, bg: vec3f) -> vec3f {
    var p: vec2f = (s-vec2f(toe(),-0.033))*vec2f(3.71,17.1);
    if (dot(p,p)>5.0) { return bg; }
    var mist: vec3f = vec3f(p.x*0.71,p.y*0.28-fract(uniforms.time),p.y*0.12);
    var grit: vec2f = volumeAt(mist);
    var rolling: vec2f = volumeAt(mist*3.0+vec3f(0.27*grit.x));
    var plume: f32 = exp(-1.14*dot(p,p))*(0.14+0.73*smoothstep(0.31,0.82,grit.x+0.39*rolling.x))*(1.0-smoothstep(4.0,5.0,dot(p,p)));
    var dust: vec3f = vec3f(1.15,0.734,0.386)*(0.141+0.621*sq(grit.x)+0.61*sq(rolling.x)-0.029*rolling.y);
    var gritHalo: f32 = exp(-sq(p.x*3.6)-sq(1.76*p.y));
    return mix(bg,dust,plume)+vec3f(0.131,0.079,0.033)*gritHalo*sq(1.21-grit.x);
}
fn shelfLight(s: vec2f, t: f32, facing: bool) -> vec3f {
    var col: vec3f = drySlot(s,t);
    if (facing) {
        for (var i: i32 = 0; i < 3; i++) {
            col = collar(s,t,2.0-f32(i),col);
        }
    }
    if (s.y < 0.011) {
        var hills: f32 = fbm(vec2f(s.x*17.0,56.0));
        var haze: f32 = 1.0-smoothstep(-0.002,0.001,s.y+0.041-0.017*hills);
        col = mix(col,vec3f(0.094,0.119,0.143)*(0.76+0.43*hills),haze);
    }
    if (facing) {
        col = funnel(s,col,t);
        col = touchdown(s,t,col);
        var flash: f32 = exp(-6.7*length(s-vec2f(0.51,0.161)));
        col += vec3f(0.201,0.223,0.337)*strike()*flash;
    }
    return col;
}

fn draw(uv: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var t: f32 = 6.28318531*fract(uniforms.time);
    var ray: vec3f = viewRay(uv);
    var s: vec2f = ray.xy/max(0.24,ray.z);
    if (s.y < -0.118) { return vec4f(0.12,0.154,0.16,1.0); }
    if (viewShift==0.0) { return vec4f(shelfLight(s,t,true),1.0); }
    var horiz: f32 = max(0.00001,length(ray.xz));
    var yaw: f32 = 0.0;
    if (horiz>0.00001) { yaw = atan2(ray.x,ray.z); }
    var turnBy: f32 = max(abs(yaw)-0.872664626,0.0);
    if (turnBy>0.0) {
        var x: f32 = 1.19175359+2.42027663*turnBy;
        var stretch: f32 = 1.55572383+0.46*(1.0-exp(-4.0*turnBy));
        s = mix(s,vec2f(sign(yaw)*x,ray.y*stretch/horiz),viewShift);
    }
    var pole: f32 = viewShift*smoothstep(0.573576,0.866025,ray.y);
    var col: vec3f = vec3f(0.0);
    if (pole<1.0) {
        col = shelfLight(s,t,ray.z>0.0);
        if (abs(yaw)>2.94) {
            var other: vec2f = s-vec2f(sign(yaw)*13.36637414*viewShift,0.0);
            col = mix(col,shelfLight(other,t,false),0.5*smoothstep(2.94,3.14159265,abs(yaw)));
        }
    }
    if (pole>0.0) {
        var highCloud: vec2f = ray.xz/(0.35+ray.y)*vec2f(0.74,0.33)+vec2f(-0.12,1.42);
        col = mix(col,drySlot(highCloud,t),pole);
    }
    return vec4f(col,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
