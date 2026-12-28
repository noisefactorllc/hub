// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    traffic: f32,
    rain: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> alpha: f32;
@group(0) @binding(3) var inputTex: texture_2d<f32>;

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

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn spin(p: vec2f, a: f32) -> vec2f {
    var cs: vec2f = unit(a);
    return vec2f(dot(vec2f(cs.x,-cs.y),p),dot(cs.yx,p));
}

fn box(p: vec2f, h: vec2f) -> f32 {
    var q: vec2f = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2f(0.0)));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}

fn angleOf(p: vec2f) -> f32 {
    return atan2(p.y,p.x+1e-8);
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn film(c: vec3f) -> vec3f {
    var x: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(x.r,max(x.g,x.b));
    var luma: f32 = dot(x,vec3f(0.213,0.715,0.072));
    var hot: f32 = smoothstep(0.87,5.7,luma);
    x = mix(x,vec3f(luma),0.26*hot);
    var filmic: vec3f = x*(x+vec3f(0.017))/(x*(x+vec3f(0.242))+vec3f(0.067));
    var hue: vec3f = x*((peak+0.017)/(peak*(peak+0.242)+0.067));
    var mapped: vec3f = mix(filmic,hue,0.26*(1.0-hot));
    return sqrt(clamp(mapped,vec3f(0.0),vec3f(1.0)));
}

fn sampleScene(pixel: vec2f) -> vec3f {
    var size: vec2i = vec2i(textureDimensions(sceneTex,0));
    var q: vec2f = pixel*vec2f(size)/uniforms.resolution-vec2f(0.5);
    var f: vec2f = fract(q);
    var i: vec2i = clamp(vec2i(floor(q)),vec2i(0),size-vec2i(1));
    var j: vec2i = clamp(vec2i(floor(q))+vec2i(1),vec2i(0),size-vec2i(1));
    return mix(mix(textureLoad(sceneTex,i,0).rgb,textureLoad(sceneTex,vec2i(j.x,i.y),0).rgb,f.x),
               mix(textureLoad(sceneTex,vec2i(i.x,j.y),0).rgb,textureLoad(sceneTex,j,0).rgb,f.x),f.y);
}

fn horizon() -> f32 {
    return 0.066+0.083*(uniforms.altitude-0.5);
}
fn mile() -> f32 {
    var t: f32 = 6.2831853*fract(uniforms.time);
    // Surge out of the apex. The final mark lines up with the starting grid.
    return 90.0*fract(uniforms.time)+1.13*(uniforms.approach-0.5)+0.98*sin(4.0*t+0.72)+0.36*sin(7.0*t-1.31);
}
fn bend(t: f32) -> f32 {
    return 0.366*sin(2.0*t+0.36)+0.143*sin(3.0*t-1.12)+0.054*sin(5.0*t+1.76);
}
fn leftRacer(t: f32) -> f32 {
    return 2.57+2.11*sin(2.0*t+0.37)+0.164*sin(4.0*t);
}
fn rightRacer(t: f32) -> f32 {
    return 2.44+1.93*cos(3.0*t+1.19)+0.136*sin(5.0*t);
}
fn racingLine(t: f32) -> f32 {
    var line: f32 = 0.116*sin(2.0*t+1.12)+0.031*sin(5.0*t-0.78);
    var spaceL: f32 = smoothstep(2.57,4.42,leftRacer(t));
    var spaceR: f32 = smoothstep(2.57,4.21,rightRacer(t));
    return line+0.277*(spaceR-spaceL);
}
fn avenue(t: f32) -> f32 {
    // Ease out of the slipstream to see down the flank of the leader.
    var peek: f32 = (0.165*sin(t-0.31)+0.086*sin(2.0*t+0.61)+0.145*pow(max(0.0,sin(t-0.27)),4.0))*smoothstep(0.39,1.55,uniforms.resolution.x/uniforms.resolution.y);
    return 0.79*racingLine(t-0.087)+0.101*(uniforms.travel-0.5)-peek;
}
fn bank(t: f32) -> f32 {
    return 0.163*bend(t-0.072)+0.014*sin(5.0*t);
}
fn sight(t: f32) -> f32 {
    return 0.349*bend(t+0.096);
}
// The projected centre converges to the next straight. Inverting it in
// reciprocal depth gives the first intersection with either track edge.
fn centre(z: f32, turn: f32) -> f32 {
    return turn*z/(3.2+z);
}
fn intercept(rayX: f32, offset: f32, turn: f32) -> f32 {
    var side: f32 = sign(offset);
    var d: f32 = abs(offset);
    var v: f32 = side*rayX-d/3.2;
    var disc: f32 = v*v+1.25*d*side*(rayX-turn);
    if (disc<0.0) { return 96.0; }
    return min(96.0,2.0*d/max(0.001,v+sqrt(disc)));
}
fn signHue(h: f32) -> vec3f {
    return mix(vec3f(0.004,1.34,3.52),vec3f(3.35,0.002,0.704),smoothstep(0.33,0.58,h));
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = view(pixel);
    var t: f32 = fract(uniforms.time);
    var c: vec3f = textureLoad(sceneTex,vec2i(pixel),0).rgb;
    // Short exposure along the flow of the track. Leave the central car sharp.
    var ph: f32 = 6.2831853*t;
    var tangent: vec2f = p-spin(vec2f(0.47*bend(ph)-sight(ph),horizon()),-bank(ph));
    var speed: f32 = 0.67+0.25*cos(ph*4.0+0.72)+0.08*cos(ph*7.0-1.31);
    var margin: f32 = smoothstep(0.188,0.85,abs(p.x)+0.33*abs(p.y));
    if (margin>0.0) {
        var delta: vec2f = tangent*(speed*0.015+0.006)*margin/scaleView();
        var end: vec2f = uniforms.resolution-vec2f(1.0);
        var echo: vec3f = textureLoad(sceneTex,vec2i(clamp(pixel+delta,vec2f(0.0),end)),0).rgb;
        echo += textureLoad(sceneTex,vec2i(clamp(pixel+0.34*delta,vec2f(0.0),end)),0).rgb;
        echo += textureLoad(sceneTex,vec2i(clamp(pixel-0.34*delta,vec2f(0.0),end)),0).rgb;
        echo += textureLoad(sceneTex,vec2i(clamp(pixel-delta,vec2f(0.0),end)),0).rgb;
        c = mix(c,echo*0.25,0.48*margin);
    }
    // Independent beads slide in their own channels, refracting the road.
    for (var i: i32 = 0; i<3; i++) {
        var n: f32 = f32(i);
        var s: f32 = 12.0+11.0*n;
        var grid: vec2f = spin(p,0.11-0.08*n)*s;
        var k: f32 = floor(grid.x);
        var seed: f32 = hashCell(vec2i(vec2f(k,n)));
        grid.y += seed*17.0+t*(1.0+floor(seed*3.0))*6.0;
        var id: vec2f = vec2f(k,6.0*fract(floor(grid.y)/6.0)+9.1*n);
        var h: f32 = hashCell(vec2i(floor(id+vec2f(0.15))));
        var q: vec2f = fract(grid)-vec2f(0.19+0.62*seed,0.22+h*0.53);
        var r: f32 = 0.028+h*h*0.09;
        q.y *= 0.84;
        var dist: f32 = length(q);
        var bead: f32 = ink(dist-r,0.006+0.046*uniforms.focus)*smoothstep(0.73-0.51*uniforms.rain,0.97,h);
        // A draining bead leaves a thinning wet track that refracts the
        // same scene. Fade inside the cell before the bead ID changes.
        var wetness: f32 = smoothstep(0.73-0.51*uniforms.rain,0.97,h)*uniforms.rain;
        var wake: f32 = smoothstep(0.004,0.071,q.y)*(1.0-smoothstep(0.13,0.21,q.y));
        var route: f32 = q.x+0.18*q.y*sin(18.0*q.y+seed*24.0);
        var coat: f32 = wake*wetness*glow(route,0.026+0.26*r);
        if (coat>0.012) {
            var refracted: vec3f = sampleScene(pixel+vec2f(0.49*route,0.012)*uniforms.resolution.y/s);
            c = mix(c,refracted*1.11+vec3f(0.084,0.041,0.14),0.52*coat);
        }
        if (bead>0.0) {
            var radial: f32 = clamp(dist/r,0.0,1.0);
            var bendDrop: f32 = 0.27+0.31*sq(radial);
            var cc: vec3f = sampleScene(pixel-q*uniforms.resolution.y*bendDrop);
            var caustic: f32 = glow(radial-0.81,0.089)*smoothstep(-0.28,0.78,-q.y/r);
            cc += vec3f(0.61,0.812,1.0)*caustic*(vec3f(0.051)+0.65*cc);
            cc *= 1.0-0.62*sq(radial);
            cc += vec3f(0.43,0.34,1.12)*glow(length(q-vec2f(-0.31,0.49)*r),0.22*r);
            c = mix(c,cc,0.78*bead);
        }
    }
    // Rain catches light in the slipstream.
    var slip: vec2f = tangent;
    // Fast drops at an oblique angle. The temporal cell index wraps with the lap.
    var sheet: vec2f = vec2f(127.0*(p.x+0.17*p.y+0.022*sin(ph)),11.0*p.y+42.0*t);
    var cell: vec2f = floor(sheet);
    var splash: f32 = hashCell(vec2i(vec2f(cell.x,floor(42.0*fract(cell.y/42.0)+0.1))));
    var streakUV: vec2f = fract(sheet)-vec2f(0.12+0.76*splash,0.5);
    var thread: f32 = glow(streakUV.x,0.061)*glow(streakUV.y,0.21);
    var exposed: f32 = smoothstep(-0.17,0.44,p.y)*uniforms.rain*smoothstep(0.63,0.95,splash);
    c += (vec3f(0.39,0.145,0.37)+0.24*c)*thread*exposed;
    var uv: vec2f = vec2f(angleOf(slip)*93.0,log(max(0.001,length(slip)))*3.0-48.0*t);
    var drop: f32 = hashCell(vec2i(vec2f(floor(uv.x),24.0*fract(floor(uv.y)/24.0)+0.1)));
    var dash: f32 = ink(box(fract(uv)-vec2f(0.5),vec2f(0.044,0.11+0.206*speed)),0.066);
    c += vec3f(0.32,0.37,0.81)*dash*uniforms.rain*smoothstep(0.63,1.0,drop)*smoothstep(0.19,0.69,length(slip));
    var streak: f32 = noise2(vec2f(p.x*26.0,p.y*2.0)+unit(6.2831853*t));
    c += vec3f(0.017,0.006,0.041)*sq(streak)*uniforms.rain;
    var emulsion: vec3f = film(0.84*c)*vec3f(1.0,1.017,1.029);
    emulsion += vec3f(0.021*(hashCell(vec2i(floor(pixel)))-0.5));
    return vec4f(emulsion,1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
