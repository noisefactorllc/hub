struct Uniforms {
    fullResolution: vec2f,
    time: f32,
    zoom: f32,
    phase: f32,
    speed: i32,
    gaze: f32,
    treats: f32,
    glow: f32,
    pulse: f32,
    mirror: f32,
    hue: f32,
    alpha: f32,
    viewMatrix: mat4x4f,
    viewTanHalfFov: f32,
}
@group(0) @binding(0) var<uniform> params: Uniforms;
@group(0) @binding(1) var inputTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PINK: vec3f = vec3f(1.0,0.13,0.80);
const GOLD: vec3f = vec3f(1.0,0.70,0.04);
const AMBER: vec3f = vec3f(1.0,0.36,0.02);
const AZURE: vec3f = vec3f(0.02,0.52,1.0);
const AQUA: vec3f = vec3f(0.16,0.84,0.88);
const CORAL: vec3f = vec3f(1.0,0.22,0.12);
const GRAPE: vec3f = vec3f(0.34,0.06,0.46);
const INK: vec3f = vec3f(0.012,0.002,0.022);

// The wall art is drawn in units of a quarter of the distance to the wall.
const WALL: f32 = 4.0;
const ART: f32 = 2.3525;
const FLOOR: f32 = -0.68;
const ROOF: f32 = 2.7;
const SIDE: f32 = 4.6;
const BELT: f32 = -0.345;
const LANE: f32 = 0.4;
const BEND: f32 = 4.6;
const LANE_X: f32 = -0.05;
const TURN: f32 = 4.4;
const GAP: f32 = 0.6;

const K_ROOM: f32 = 0.0;
const K_WALL: f32 = 1.0;
const K_FLOOR: f32 = 2.0;
const K_TOP: f32 = 3.0;
const K_SKIRT: f32 = 4.0;
const K_CASE: f32 = 5.0;
const K_COLLAR: f32 = 6.0;
const K_COLUMN: f32 = 7.0;
const K_BULB: f32 = 8.0;
const K_CUP: f32 = 9.0;
const K_PLATE: f32 = 10.0;
const K_CAKE: f32 = 11.0;
const K_CHERRY: f32 = 12.0;
const K_HANDLE: f32 = 13.0;
const K_CAP: f32 = 14.0;
const K_TUNNEL: f32 = 15.0;
const K_COFFEE: f32 = 16.0;
const K_END: f32 = 17.0;

// The paint functions read the surface position, two shape values and a seed.
struct Hit {
    depth: f32,
    kind: f32,
    uv: vec2f,
    shape: vec2f,
    edge: f32,
    seed: f32,
}

fn rig(v: vec3f) -> vec3f {
    return vec3f(dot(params.viewMatrix[0].xyz,v),dot(params.viewMatrix[1].xyz,v),dot(params.viewMatrix[2].xyz,v));
}

fn dice(i: f32) -> f32 {
    var v: u32 = u32(i32(floor(i))) * 2246822519u;
    v = (v ^ (v >> 16u))*3266489917u;
    return f32(v ^ (v >> 13u))*2.32830643654e-10;
}

fn grain(p: vec2f) -> f32 {
    var f: vec2f = fract(p);
    var k: f32 = floor(p.x)+floor(p.y)*2731.0;
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(dice(k),dice(k+1.0),u.x),mix(dice(k+2731.0),dice(k+2732.0),u.x),u.y);
}

fn turn(p: vec2f, a: f32) -> vec2f {
    var c: f32 = cos(a);
    var s: f32 = sin(a);
    return vec2f(c*p.x+s*p.y,c*p.y-s*p.x);
}

fn seg(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    var v: vec2f = b-a;
    var w: vec2f = p-a;
    return length(w-v*clamp(dot(w,v)/dot(v,v),0.0,1.0));
}

fn slab(p: vec2f, b: vec2f, r: f32) -> f32 {
    var q: vec2f = abs(p)-b+vec2f(r);
    return length(max(q,vec2f(0.0)))+min(max(q.x,q.y),0.0)-r;
}

fn gem(p: vec2f, r: f32) -> f32 {
    return (abs(p.x)+abs(p.y)-r)*0.7071;
}

fn cover(d: f32, px: f32) -> f32 {
    return 1.0-smoothstep(-px,px,d);
}

fn saw(x: f32) -> f32 {
    return abs(fract(x)-0.5);
}

// A glass tube with a pale gas core and light spilling onto its backing.
fn tube(base: vec3f, dist: f32, width: f32, tint: vec3f, px: f32) -> vec3f {
    var d: f32 = abs(dist);
    var w: f32 = max(width,0.55*px);
    var body: f32 = cover(d-w,px)*min(1.0,width/w+0.25);
    var core: f32 = max(0.0,1.0-d/w);
    var gas: vec3f = tint*(0.86+0.24*core)+vec3f(0.44,0.40,0.42)*core*core;
    var spill: f32 = exp(-max(0.0,d-w)/(2.4*width+0.4*px));
    return mix(base,gas,body)+tint*(1.0-body)*spill*0.42*params.glow;
}

// An L-shaped pipe whose legs leave the bend along the two given directions.
fn elbow(p: vec2f, corner: vec2f, dir: vec2f, legs: vec2f, r: f32) -> f32 {
    var q: vec2f = (p-corner)*dir;
    var bend: f32 = length(q-vec2f(r))-r;
    var along: f32 = length(vec2f(max(q.x-legs.x,0.0)+max(r-q.x,0.0),q.y));
    var up: f32 = length(vec2f(q.x,max(q.y-legs.y,0.0)+max(r-q.y,0.0)));
    var d: f32 = min(along,up);
    if (q.x<r && q.y<r) { d = min(d,abs(bend)); }
    return d;
}

fn pipe(base: vec3f, dist: f32, width: f32, tint: vec3f, px: f32) -> vec3f {
    var body: f32 = cover(dist-width,px);
    var x: f32 = dist/width;
    var glass: vec3f = tint*(0.30+0.24*x*x);
    var col: vec3f = mix(base,glass,body);
    col = tube(col,dist-0.86*width,0.17*width,tint,px);
    return tube(col,dist,0.15*width,mix(tint,vec3f(1.0),0.24),px);
}

fn tile(base: vec3f, p: vec2f, r: f32, tint: vec3f, heart: vec3f, px: f32) -> vec3f {
    var col: vec3f = mix(base,INK,cover(slab(p,vec2f(r),0.2*r),px));
    col = tube(col,slab(p,vec2f(r),0.2*r),0.15*r,tint,px);
    return tube(col,slab(p,vec2f(0.34*r),0.06*r),0.13*r,heart,px);
}

fn jewel(base: vec3f, p: vec2f, r: f32, heart: vec3f, px: f32) -> vec3f {
    var col: vec3f = mix(base,INK,cover(gem(p,r),px));
    col = tube(col,gem(p,r),0.085*r,GOLD,px);
    col = tube(col,gem(p,0.52*r),0.07*r,AMBER,px);
    return mix(col,heart,cover(gem(p,0.24*r),px));
}

fn cog(base: vec3f, p: vec2f, r: f32, spin: f32, px: f32) -> vec3f {
    var q: vec2f = turn(p,spin);
    var l: f32 = length(q);
    if (l>1.5*r) { return base; }
    var a: f32 = atan2(q.y,q.x+0.000001);
    var tooth: f32 = smoothstep(-0.30,0.30,cos(12.0*a));
    var rim: f32 = l-r*(0.83+0.17*tooth);
    var col: vec3f = mix(base,vec3f(0.20,0.045,0.01),cover(rim,px));
    col = tube(col,rim,0.045*r,GOLD,px);
    col = tube(col,l-0.66*r,0.05*r,AMBER,px);
    col = mix(col,INK,cover(l-0.58*r,px));
    col = tube(col,l-0.29*r,0.055*r,GOLD,px);
    return mix(col,vec3f(0.72,0.66,0.62),cover(l-0.09*r,px));
}

// Signed distance to the stepped headdress, ears and jaw of the cat sign.
fn mask(p0: vec2f) -> f32 {
    var p: vec2f = vec2f(abs(p0.x),p0.y);
    var d: f32 = seg(p,vec2f(0.0,1.60),vec2f(0.40,1.60));
    d = min(d,seg(p,vec2f(0.40,1.60),vec2f(0.40,1.31)));
    d = min(d,seg(p,vec2f(0.40,1.31),vec2f(0.74,1.31)));
    d = min(d,seg(p,vec2f(0.74,1.31),vec2f(0.80,0.84)));
    d = min(d,seg(p,vec2f(0.80,0.84),vec2f(1.92,1.90)));
    d = min(d,seg(p,vec2f(1.92,1.90),vec2f(2.16,1.90)));
    d = min(d,seg(p,vec2f(2.16,1.90),vec2f(2.28,1.68)));
    d = min(d,seg(p,vec2f(2.28,1.68),vec2f(2.28,0.56)));
    d = min(d,seg(p,vec2f(2.28,0.56),vec2f(2.72,0.54)));
    d = min(d,seg(p,vec2f(2.72,0.54),vec2f(2.93,0.32)));
    d = min(d,seg(p,vec2f(2.93,0.32),vec2f(2.93,-0.36)));
    d = min(d,seg(p,vec2f(2.93,-0.36),vec2f(2.70,-0.60)));
    d = min(d,seg(p,vec2f(2.70,-0.60),vec2f(2.10,-0.62)));
    d = min(d,seg(p,vec2f(2.10,-0.62),vec2f(1.55,-1.08)));
    d = min(d,seg(p,vec2f(1.55,-1.08),vec2f(0.82,-1.36)));
    d = min(d,seg(p,vec2f(0.82,-1.36),vec2f(0.0,-1.42)));
    var top: f32 = 1.60;
    if (p.x>0.40) { top = 1.31; }
    if (p.x>0.74) { top = 1.31-(p.x-0.74)*7.8333; }
    if (p.x>0.80) { top = 0.84+(p.x-0.80)*0.9464; }
    if (p.x>1.92) { top = 1.90; }
    if (p.x>2.16) { top = 1.90-(p.x-2.16)*1.8333; }
    if (p.x>2.28) { top = 0.54; }
    if (p.x>2.72) { top = 0.54-(p.x-2.72)*1.0476; }
    var low: f32 = -1.42+p.x*0.0732;
    if (p.x>0.82) { low = -1.36+(p.x-0.82)*0.3836; }
    if (p.x>1.55) { low = -1.08+(p.x-1.55)*0.8364; }
    if (p.x>2.10) { low = -0.62; }
    if (p.x>2.70) { low = -0.60+(p.x-2.70)*1.0435; }
    if (p.x<2.93 && p.y<top && p.y>low) { d = -d; }
    return d;
}

fn cat(base: vec3f, p: vec2f, px: f32, seed: f32, t: f32) -> vec3f {
    if (abs(p.x)>3.6 || abs(p.y-0.2)>2.5) { return base; }
    var hum: f32 = 1.0-0.34*params.pulse*(0.5-0.5*cos(t*2.0+seed*2.1));
    var m: vec2f = vec2f(abs(p.x),p.y);
    var side: f32 = 2.0*step(0.0,p.x)-1.0;
    var rim: f32 = mask(p*1.055)/1.055-0.19;
    var col: vec3f = mix(base,INK,cover(rim,px));
    col = tube(col,rim,0.075,PINK*hum,px);

    // Pricked ears and square ear ornaments.
    var tip: vec2f = vec2f(1.92,1.46);
    var back: vec2f = vec2f(1.98,0.66);
    var front: vec2f = vec2f(1.10,0.60);
    var ear: f32 = min(min(seg(m,tip,back),seg(m,back,front)),seg(m,front,tip));
    col = tube(col,ear,0.055,GOLD,px);
    var lining: f32 = min(min(seg(m,vec2f(1.80,1.14),vec2f(1.83,0.77)),seg(m,vec2f(1.83,0.77),vec2f(1.42,0.75))),seg(m,vec2f(1.42,0.75),vec2f(1.80,1.14)));
    col = tube(col,lining,0.022,AMBER*0.8,px);
    var plug: vec2f = m-vec2f(2.29,-0.03);
    col = tube(col,slab(plug,vec2f(0.29),0.07),0.05,GOLD,px);
    col = tube(col,slab(plug,vec2f(0.13,0.08),0.02),0.026,AMBER,px);

    // The brow jewel.
    col = jewel(col,p-vec2f(0.0,0.83),0.46,GOLD*hum,px);

    // Slanted eyes follow the belt and blink once in each loop.
    var shut: f32 = smoothstep(0.965,0.992,cos(t-3.3-0.5*seed));
    var e: vec2f = turn(m-vec2f(1.02,0.01),0.27);
    var lid: f32 = 0.235*(1.0-0.93*shut);
    var r: f32 = (0.4761+lid*lid)/(2.0*lid);
    var eye: f32 = max(length(e-vec2f(0.0,r-lid)),length(e+vec2f(0.0,r-lid)))-r;
    col = mix(col,vec3f(1.0,0.90,0.04),cover(eye,px));
    var q: vec2f = p-vec2f(side*1.02,0.01);
    var look: f32 = 0.33*mix(1.0,cos(t+0.35*seed),params.gaze);
    var pupil: f32 = max(slab(q-vec2f(look,0.015+0.09*side*look),vec2f(0.135,0.19),0.08),eye);
    col = mix(col,INK,cover(pupil,px));
    col = tube(col,eye,0.035,AMBER,px);

    // Nose, wide smile and two small fangs.
    var n: vec2f = p-vec2f(0.0,-0.44);
    var nose: f32 = max(n.y-0.09,abs(n.x)*0.74-0.67*(n.y+0.17));
    col = mix(col,vec3f(1.0,0.50,0.20),cover(nose,px));
    col = tube(col,seg(p,vec2f(0.0,-0.60),vec2f(0.0,-0.80)),0.018,CORAL,px);
    var f: vec2f = m-vec2f(0.65,-0.77);
    var fang: f32 = max(-f.y-0.30+2.5*abs(f.x),f.y-0.02)*0.45;
    col = mix(col,vec3f(1.0,0.86,0.55),cover(fang,px));
    var x: f32 = min(m.x,1.42);
    var smile: f32 = length(vec2f(m.x-x,(p.y+0.82-0.185*x*x)/sqrt(1.0+0.137*x*x)));
    return tube(col,smile,0.036,CORAL,px);
}

// Stepped arch over the tunnel. The interior is negative.
fn portal(p: vec2f) -> f32 {
    var d: f32 = slab(p-vec2f(0.0,-2.3),vec2f(1.72,2.72),0.18);
    d = min(d,slab(p-vec2f(0.0,-2.0),vec2f(1.38,2.90),0.24));
    return min(d,slab(p-vec2f(0.0,-1.8),vec2f(1.02,3.04),0.18));
}

fn brick(p: vec2f, px: f32) -> vec3f {
    var q: vec2f = p*vec2f(0.95,1.9);
    var row: f32 = floor(q.y);
    q.x += 0.5*fract(row*0.5)*2.0;
    var id: f32 = floor(q.x)+row*57.0;
    var f: vec2f = fract(q);
    var line: f32 = min(min(f.y,1.0-f.y)/1.9,min(f.x,1.0-f.x)/0.95);
    var worn: f32 = smoothstep(0.46,0.74,dice(id+17.0))*smoothstep(0.05,0.3,saw(q.x+dice(id)));
    return INK+GRAPE*0.55*worn*cover(line-0.012,px);
}

fn wallPaint(pos: vec2f, px0: f32, t: f32) -> vec3f {
    var p: vec2f = pos*ART;
    var px: f32 = px0*ART;
    var col: vec3f = brick(p,px);
    var spin: f32 = t/6.0;

    // Service pipes run behind the signs.
    col = pipe(col,elbow(p,vec2f(-8.55,4.55),vec2f(1.0,-1.0),vec2f(1.3,1.2),0.35),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2f(-7.25,4.55),vec2f(-1.0,1.0),vec2f(1.3,4.0),0.35),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2f(-4.42,5.05),vec2f(-1.0,-1.0),vec2f(1.9,3.8),0.6),0.14,AZURE,px);
    col = pipe(col,elbow(p,vec2f(-4.74,4.72),vec2f(-1.0,-1.0),vec2f(1.5,3.2),0.5),0.12,AMBER,px);
    col = pipe(col,elbow(p,vec2f(-5.0,4.02),vec2f(-1.0,-1.0),vec2f(1.0,1.6),0.32),0.09,PINK,px);
    col = pipe(col,elbow(p,vec2f(-3.56,4.94),vec2f(1.0,-1.0),vec2f(1.0,2.2),0.4),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2f(-2.56,4.94),vec2f(-1.0,1.0),vec2f(1.0,3.0),0.4),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2f(3.20,4.25),vec2f(-1.0,1.0),vec2f(0.95,4.0),0.5),0.13,AZURE,px);
    col = pipe(col,elbow(p,vec2f(3.72,2.46),vec2f(-1.0,-1.0),vec2f(0.8,3.4),0.34),0.12,AZURE,px);
    col = pipe(col,elbow(p,vec2f(2.48,-0.42),vec2f(-1.0,-1.0),vec2f(0.7,2.4),0.3),0.11,AZURE,px);
    col = pipe(col,elbow(p,vec2f(3.68,4.96),vec2f(1.0,-1.0),vec2f(1.5,1.9),0.55),0.12,PINK,px);
    col = pipe(col,elbow(p,vec2f(6.05,4.55),vec2f(1.0,1.0),vec2f(3.0,3.0),0.55),0.14,PINK,px);
    col = pipe(col,abs(p.x+9.05),0.16,AZURE,px);

    // Small indicator tiles take turns brightening.
    for (var i: i32 = 0; i < 12; i++) {
        var id: f32 = f32(i);
        var at: vec2f = vec2f(-8.13,4.10);
        if (i==1) { at = vec2f(-7.58,4.14); }
        if (i==2) { at = vec2f(-2.82,4.41); }
        if (i==3) { at = vec2f(2.53,4.71); }
        if (i==4) { at = vec2f(3.10,3.78); }
        if (i==5) { at = vec2f(6.30,4.00); }
        if (i==6) { at = vec2f(6.82,4.03); }
        if (i==7) { at = vec2f(-2.21,0.09); }
        if (i==8) { at = vec2f(1.50,1.35); }
        if (i==9) { at = vec2f(2.15,-0.05); }
        if (i==10) { at = vec2f(-10.2,2.60); }
        if (i==11) { at = vec2f(8.40,2.20); }
        var r: f32 = 0.115;
        if (i==2) { r = 0.20; }
        if (i==1 || i==5 || i==8) { r = 0.085; }
        var lamp: f32 = 1.0-0.7*params.pulse*(0.5+0.5*sin(t*2.0+id*2.4));
        var q: vec2f = p-at;
        if (abs(q.x)<1.0 && abs(q.y)<1.0) {
            if (i==4 || i==6) { col = tube(col,seg(q,vec2f(-0.62,0.03),vec2f(-0.14,0.03)),0.013,CORAL*0.8,px); }
            col = tile(col,q,r,mix(GOLD,AMBER,dice(id+3.0))*lamp,AMBER*lamp,px);
        }
    }

    // The stepped header hangs from the ceiling.
    var h: vec2f = vec2f(abs(p.x+0.06),p.y);
    if (h.x<2.2 && p.y>3.6) {
        for (var i: i32 = 0; i < 2; i++) {
            var k: f32 = 0.115*f32(i);
            var header: f32 = seg(h,vec2f(1.24-k,7.0),vec2f(1.24-k,4.50+k));
            header = min(header,seg(h,vec2f(1.24-k,4.50+k),vec2f(0.46+k,4.50+k)));
            header = min(header,seg(h,vec2f(0.46+k,4.50+k),vec2f(0.46+k,4.80+k)));
            header = min(header,seg(h,vec2f(0.46+k,4.80+k),vec2f(0.24+k,4.80+k)));
            header = min(header,seg(h,vec2f(0.24+k,4.80+k),vec2f(0.24+k,5.10+k)));
            header = min(header,seg(h,vec2f(0.24+k,5.10+k),vec2f(0.0,5.10+k)));
            col = tube(col,header,0.034,mix(GOLD,AMBER,f32(i)),px);
        }
    }

    col = cat(col,turn(p-vec2f(-6.75,2.12),-0.06)/0.57,px/0.57,1.0,t);
    col = cat(col,turn(p-vec2f(5.52,2.12),0.13)/0.55,px/0.55,2.0,t);
    col = cog(col,p-vec2f(-2.33,1.18),0.68,spin,px);
    col = cog(col,p-vec2f(2.63,1.12),0.86,-spin+0.2,px);
    col = cat(col,p-vec2f(-0.05,2.85),px,0.0,t);

    // Two outlines and a dotted track frame the mouth of the tunnel.
    var d: f32 = portal(p);
    var frame: f32 = cover(d-0.30,px);
    col = mix(col,vec3f(0.16,0.03,0.02),frame);
    col = tube(col,d-0.30,0.05,GOLD,px);
    var a: f32 = atan2(p.x,p.y+1.0);
    var bead: f32 = max(abs(d-0.19)-0.018,(saw(a*9.0+0.25)-0.17)*0.2);
    var run: f32 = 0.55+0.45*cos(18.0*a-4.0*t);
    col = mix(col,mix(AMBER,GOLD,run),cover(bead,px));
    return tube(col,d-0.05,0.055,PINK,px);
}

// Diffuse ceiling and side walls close the room behind the camera.
fn roomPaint(p: vec2f, px: f32, seed: f32, t: f32) -> vec3f {
    var col: vec3f = brick(p*ART,px*ART);
    var cell: vec2f = floor(p/1.4);
    var q: vec2f = (fract(p/1.4)-vec2f(0.5))*1.4;
    var id: f32 = cell.x+cell.y*31.0+seed*97.0;
    if (dice(id+5.0)>0.45) {
        var lamp: f32 = 1.0-0.6*params.pulse*(0.5+0.5*sin(t+TAU*dice(id)));
        col = tile(col,q-0.35*vec2f(dice(id+1.0)-0.5,dice(id+2.0)-0.5),0.05+0.1*dice(id+7.0),mix(GOLD,PINK,step(0.6,dice(id+9.0)))*lamp,AMBER*lamp,px);
    }
    return col;
}

fn floorPaint(p: vec2f, px: f32) -> vec3f {
    var q: vec2f = vec2f(saw(p.x/0.46+0.21),saw(p.y/0.46));
    var d: vec2f = (vec2f(0.5)-q)*0.46;
    var col: vec3f = vec3f(0.040,0.005,0.060);
    col += PINK*0.55*(cover(d.x-0.003,px)+exp(-d.x*60.0)*0.13*params.glow);
    return col+PINK*0.55*(cover(d.y-0.003,2.4*px)+exp(-d.y*60.0)*0.13*params.glow);
}

// Three layers of sponge under a coat of icing.
fn sponge(h: f32) -> vec3f {
    var col: vec3f = vec3f(1.0,0.34,0.16);
    if (h>0.24) { col = vec3f(1.0,0.86,0.50); }
    if (h>0.44) { col = vec3f(1.0,0.52,0.20); }
    if (h>0.60) { col = vec3f(1.0,0.88,0.62); }
    if (h>0.76) { col = vec3f(1.0,0.45,0.80); }
    return col;
}

fn cherry(q: vec2f) -> vec3f {
    var l: f32 = dot(q,q);
    var col: vec3f = mix(vec3f(1.0,0.06,0.10),vec3f(0.50,0.0,0.05),smoothstep(0.15,1.0,l));
    var s: vec2f = q-vec2f(-0.32,0.36);
    return col+vec3f(0.95,0.75,0.72)*(1.0-smoothstep(0.08,0.24,length(s)));
}

fn slice(base: vec3f, p: vec2f, px: f32) -> vec3f {
    var x: f32 = abs(p.x);
    var low: f32 = -0.62+0.22*x;
    var high: f32 = 0.28+0.22*x;
    var side: f32 = max(x-1.0,max(low-p.y,p.y-high));
    var lid: f32 = max(p.y-0.72+0.22*x,high-p.y);
    var col: vec3f = mix(base,sponge((p.y-low)/0.90)*(0.78+0.22*step(p.x,0.0)),cover(side,px));
    col = mix(col,vec3f(1.0,0.62,0.93),cover(lid,px));
    var q: vec2f = (p-vec2f(0.0,0.76))/0.30;
    return mix(col,cherry(q),cover((length(q)-1.0)*0.30,px));
}

fn casePaint(h: Hit, px: f32, t: f32) -> vec3f {
    var u: f32 = h.uv.x;
    var v: f32 = h.uv.y;
    var col: vec3f = vec3f(0.020,0.004,0.034);
    if (h.edge<0.5) {
        // The ends and roof carry only their outlines.
        return tube(col+GRAPE*0.12,min(abs(v-0.27),abs(v+0.40)),0.012,GOLD,px);
    }
    var pitch: f32 = 0.36;
    var n: f32 = floor(u/pitch);
    var x: f32 = (fract(u/pitch)-0.5)*pitch;
    col = tube(col,v-0.262,0.015,GOLD,px);
    col = tube(col,v-0.215,0.010,AMBER,px);

    // The crenellated frieze is one continuous square wave.
    var c: f32 = saw(u/0.15)*0.15;
    var level: f32 = 0.095;
    if (c<0.0375) { level = 0.165; }
    var wave: f32 = abs(v-level);
    wave = min(wave,length(vec2f(c-0.0375,max(abs(v-0.13)-0.035,0.0))));
    col = tube(col,wave,0.009,GOLD,px);
    col = tube(col,v-0.045,0.012,PINK,px);

    // Look through each arch to a cake standing behind the face.
    var q: vec2f = vec2f(x,max(v+0.165,0.0));
    var arch: f32 = max(length(q)-0.135,-0.36-v);
    if (arch<px) {
        var inner: vec2f = vec2f(x,v)+0.09*h.shape;
        var back: vec3f = mix(vec3f(0.05,0.006,0.055),vec3f(0.012,0.002,0.02),smoothstep(-0.33,-0.08,v));
        back = tube(back,length(vec2f(inner.x,max(inner.y+0.165,0.0)))-0.128,0.004,AMBER*0.6,px);
        var hop: f32 = 0.010*max(0.0,sin(t*2.0-1.3*n));
        var size: f32 = 0.078*(0.72+0.28*params.treats);
        var at: vec2f = vec2f(inner.x,inner.y+0.345-0.62*size-hop);
        back = mix(back,vec3f(0.0),0.6*cover(slab(inner+vec2f(0.0,0.345),vec2f(size,0.008),0.005),0.02));
        back = slice(back,at/size,px/size);
        col = mix(col,back,cover(arch,px));
    }
    if (v>-0.36) { col = tube(col,arch,0.010,GOLD,px); }

    // Counter, tiles and skirting.
    col = tube(col,v+0.372,0.013,GOLD,px);
    col = tube(col,v+0.415,0.011,AMBER,px);
    var s: vec2f = vec2f(x,v+0.515);
    col = tile(col,s,0.048,GOLD,AMBER,px);
    var dash: vec2f = vec2f(abs(abs(x)-0.5*pitch),v+0.52);
    col = tube(col,slab(dash,vec2f(0.075,0.026),0.005),0.004,GRAPE,px);
    return tube(col,v+0.645,0.011,PINK,px);
}

fn columnPaint(h: Hit, px: f32, t: f32) -> vec3f {
    var v: f32 = h.uv.y;
    var u: f32 = h.uv.x;
    var r: f32 = h.shape.x;
    var col: vec3f = mix(vec3f(0.03,0.006,0.05),GRAPE*0.62,smoothstep(0.55,1.0,h.edge));
    col += PINK*0.55*smoothstep(0.93,0.985,h.edge);
    col += GRAPE*0.55*smoothstep(0.05,0.0,abs(h.edge-0.72));
    if (h.seed<0.5) {
        // The near column stacks tiles above a single large jewel.
        for (var i: i32 = 0; i < 3; i++) {
            col = tile(col,vec2f(u,v-0.569+0.116*f32(i)),0.046,GOLD,CORAL,px);
        }
        col = tube(col,v-0.675,0.024,AZURE,px);
        col = jewel(col,vec2f(u,v+0.234),0.105,AQUA,px);
        var step1: f32 = 0.0;
        if (abs(u)>0.062) { step1 = 0.036; }
        col = tube(col,v+0.050+step1,0.006,PINK,px);
        col = tube(col,v+0.415-step1,0.006,PINK,px);
    } else if (h.seed<1.5) {
        col = jewel(col,vec2f(u,v-0.123),0.115,AQUA,px);
        col = tile(col,vec2f(u,v+0.130),0.066,AMBER,GOLD,px);
        var panel: f32 = max(abs(u)-0.17,abs(v+0.18)-0.44);
        col = tube(col,panel,0.004,PINK*0.8,px);
        col = tube(col,v+0.52,0.008,GRAPE,px);
    } else if (h.seed<2.5) {
        col = tile(col,vec2f(u,v-1.077),0.036,GOLD,AMBER,px);
        col = tile(col,vec2f(u,v-0.964),0.036,GOLD,AMBER,px);
    } else if (h.seed<3.5) {
        col = tile(col,vec2f(u,v-0.790),0.040,GOLD,AMBER,px);
        col = tile(col,vec2f(u,v-0.660),0.040,AQUA,AZURE,px);
    } else {
        col += PINK*0.24*(1.0-h.edge);
        col = tube(col,h.edge-0.62,0.09,AMBER*0.8,px/r);
    }
    return col*(0.94+0.06*cos(t));
}

// Colored lamps chase around the glass band between two bright hoops.
fn collarPaint(h: Hit, px: f32, t: f32) -> vec3f {
    var high: f32 = h.shape.y;
    var v: f32 = h.uv.y;
    var w: f32 = min(0.021,0.15*high);
    var col: vec3f = mix(vec3f(0.12,0.015,0.17),vec3f(0.42,0.06,0.42),h.edge);
    var pitch: f32 = 0.085;
    var bulbs: f32 = floor(TAU*h.shape.x/pitch);
    var a: f32 = h.uv.x/(TAU*h.shape.x)*bulbs;
    var id: f32 = floor(a);
    var k: f32 = dice(id+31.0*h.seed);
    var tint: vec3f = AQUA;
    if (k<0.70) { tint = GOLD; }
    if (k<0.45) { tint = PINK; }
    if (k<0.22) { tint = AZURE; }
    var q: vec2f = vec2f((fract(a)-0.5)*pitch,v-0.5*high);
    var lamp: f32 = slab(q,vec2f(0.020,0.014),0.009);
    var power: f32 = 1.0-0.75*params.pulse*(0.5+0.5*cos(t*2.0-id*TAU/3.0));
    if (high>0.09) { col = mix(col,(tint+vec3f(0.12))*power,cover(lamp,px)); }
    col = tube(col,v-w,w,GOLD,px);
    return tube(col,v-high+w,w,GOLD,px);
}

fn skirtPaint(h: Hit, px: f32, t: f32) -> vec3f {
    var u: f32 = h.uv.x;
    var v: f32 = h.uv.y;
    var col: vec3f = vec3f(0.022,0.004,0.036);
    col = mix(col,vec3f(0.30,0.05,0.01),cover(abs(v+0.057)-0.020,px));
    var id: f32 = floor(u/0.07);
    var q: vec2f = vec2f((fract(u/0.07)-0.5)*0.07,v+0.057);
    var lamp: f32 = 1.0-0.8*params.pulse*(0.5+0.5*cos(TAU*id/6.0+4.0*t));
    col = mix(col,vec3f(1.0,0.82,0.10)*lamp,cover(slab(q,vec2f(0.013,0.008),0.007),px));
    col = tube(col,v+0.018,0.014,PINK,px);
    var pitch: f32 = 0.42;
    var n: f32 = floor(u/pitch);
    var p: vec2f = vec2f((fract(u/pitch)-0.5)*pitch,v+0.205);
    var pick: f32 = n-4.0*floor(n/4.0);
    var frame: vec3f = GOLD;
    if (pick==1.0 || pick==3.0) { frame = AZURE; }
    var box: f32 = slab(p,vec2f(0.172,0.103),0.035);
    col = mix(col,INK,cover(box,px));
    col = tube(col,box,0.0105,frame,px);
    if (pick==0.0) {
        col = tube(col,slab(p,vec2f(0.052),0.006),0.007,PINK,px);
        col = tube(col,slab(p,vec2f(0.022),0.003),0.006,AMBER,px);
    } else if (pick==2.0) {
        var a: vec2f = vec2f(abs(p.x),p.y);
        var tri: f32 = min(seg(a,vec2f(0.0,0.062),vec2f(0.080,-0.050)),seg(a,vec2f(0.080,-0.050),vec2f(0.0,-0.050)));
        col = tube(col,tri,0.007,PINK,px);
        a.y += 0.010;
        tri = min(seg(a,vec2f(0.0,0.026),vec2f(0.032,-0.018)),seg(a,vec2f(0.032,-0.018),vec2f(0.0,-0.018)));
        col = tube(col,tri,0.005,GOLD,px);
    } else {
        col = tube(col,gem(p,0.080),0.007,PINK,px);
        col = tube(col,gem(p,0.036),0.006,AMBER,px);
    }
    return col;
}

fn beltPaint(h: Hit, px: f32) -> vec3f {
    var u: f32 = h.uv.x;
    var v: f32 = h.uv.y;
    var gap: f32 = (0.5-saw(u/0.1))*0.1;
    var id: f32 = floor(u/0.1);
    id = id-12.0*floor(id/12.0);
    var col: vec3f = mix(vec3f(0.135,0.022,0.215),vec3f(0.205,0.040,0.290),dice(id+4.0));
    col *= 0.78+0.32*smoothstep(0.0,0.05,gap);
    col = mix(col,vec3f(0.020,0.0,0.035),cover(gap-0.0065,px));
    var w: f32 = (fract((u-0.30)/(2.0*GAP)+0.5)-0.5)*2.0*GAP;
    var q: vec2f = vec2f(w,v);
    if (abs(w)<0.2) {
        var d: f32 = (abs(q.x)*1.25+abs(q.y)*0.80-0.105)*0.67;
        col = tube(col,d,0.010,GOLD,px);
        col = tube(col,d+0.040,0.007,AMBER,px);
    }
    return tube(col,LANE-0.018-abs(v),0.018,PINK,px);
}

fn itemPaint(h: Hit, px: f32) -> vec3f {
    var v: f32 = h.uv.y;
    var col: vec3f = vec3f(0.03,0.006,0.03);
    if (h.kind==K_CUP) {
        var high: f32 = h.shape.y;
        var r: f32 = h.shape.x;
        var q: vec2f = vec2f(h.uv.x,v-0.48*high)*(0.094/r);
        var line: f32 = min(min(v,high-v),(1.0-h.edge)*r*0.7);
        line = min(line,abs(slab(q,vec2f(0.036,0.025),0.005)));
        col = tube(col,line,0.0058,GOLD,px);
        return tube(col,slab(q,vec2f(0.015,0.007),0.002),0.0025,AMBER,px);
    }
    if (h.kind==K_COFFEE) {
        var d: f32 = length(h.uv)-h.shape.x;
        col = mix(vec3f(0.20,0.055,0.02),vec3f(0.42,0.14,0.03),smoothstep(-0.02,0.0,d+0.02));
        return tube(col,d+0.007,0.008,GOLD,px);
    }
    if (h.kind==K_PLATE) {
        var l: f32 = length(h.uv);
        var r: f32 = h.shape.x;
        col = mix(vec3f(0.44,0.15,0.01),vec3f(0.86,0.42,0.02),smoothstep(0.55*r,r,l));
        col *= 0.45+0.55*smoothstep(0.52*r,0.74*r,l);
        col = tube(col,l-0.70*r,0.006,AMBER,px);
        return tube(col,l-r+0.011,0.012,GOLD,px);
    }
    if (h.kind==K_CAKE) {
        if (h.edge>1.5) {
            var rim: f32 = max(abs(h.uv.x),abs(h.uv.y))/h.shape.x;
            return mix(vec3f(1.0,0.60,0.95),vec3f(1.0,0.78,0.98),smoothstep(0.86,0.94,rim));
        }
        return sponge(v/h.shape.y)*mix(0.76,1.0,h.edge);
    }
    if (h.kind==K_CHERRY) { return cherry(h.uv); }
    return tube(col,h.edge,0.009,GOLD,px);
}

fn take(h: Hit, depth: f32, kind: f32, uv: vec2f, shape: vec2f, edge: f32, seed: f32) -> Hit {
    if (depth<0.001 || depth>=h.depth) { return h; }
    return Hit(depth,kind,uv,shape,edge,seed);
}

// Vertical cylinder with optional flat ends. Its angle is measured from the room center.
fn drum(h0: Hit, eye: vec3f, ray: vec3f, c: vec2f, r: f32, low: f32, high: f32, kind: f32, seed: f32) -> Hit {
    var h: Hit = h0;
    var o: vec2f = eye.xz-c;
    var d: vec2f = ray.xz;
    var a: f32 = max(dot(d,d),0.000001);
    var side: f32 = o.x*d.y-o.y*d.x;
    var disc: f32 = r*r*a-side*side;
    if (disc<=0.0) { return h; }
    var b: f32 = dot(o,d);
    var depth: f32 = (-b-sqrt(disc))/a;
    var y: f32 = eye.y+ray.y*depth;
    var n: vec2f = (o+d*depth)/r;
    if (y>low && y<high) {
        var f: vec2f = -normalize(c);
        if (kind==K_CUP) { f = vec2f(0.0,1.0); }
        var angle: f32 = atan2(n.x*f.y-n.y*f.x,dot(n,f)+0.000001);
        h = take(h,depth,kind,vec2f(angle*r,y-low),vec2f(r,high-low),abs(side)/(r*sqrt(a)),seed);
        if (kind==K_COLUMN && h.depth==depth) { h.uv.y = y; }
    }
    var end: f32 = high;
    if (ray.y>0.0) { end = low; }
    if (abs(ray.y)>0.00001) {
        var flat0: f32 = (end-eye.y)/ray.y;
        var q: vec2f = o+d*flat0;
        if (dot(q,q)<r*r) {
            var cap: f32 = K_CAP;
            if (kind==K_CUP) { cap = K_COFFEE; }
            h = take(h,flat0,cap,q,vec2f(r),0.0,seed);
        }
    }
    return h;
}

fn bulb(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, axes: vec3f, kind: f32) -> Hit {
    var q: vec3f = (eye-c)/axes;
    var d: vec3f = ray/axes;
    var a: f32 = dot(d,d);
    var b: f32 = dot(q,d)/a;
    var off: vec3f = q-b*d;
    var span: f32 = 1.0-dot(off,off);
    if (span<=0.0) { return h; }
    var depth: f32 = -b-sqrt(span/a);
    var n: vec3f = q+d*depth;
    var face: vec2f = normalize(vec2f(ray.x,ray.z+0.000001));
    return take(h,depth,kind,vec2f(n.z*face.x-n.x*face.y,n.y),vec2f(span),span,0.0);
}

// Oriented box. The local axis runs from its origin along the given direction.
fn carton(h: Hit, eye: vec3f, ray: vec3f, c: vec3f, axis: vec2f, b: vec3f, kind: f32) -> Hit {
    var o: vec3f = eye-c;
    var normal: vec2f = vec2f(-axis.y,axis.x);
    var q: vec3f = vec3f(dot(o.xz,axis),o.y,dot(o.xz,normal));
    var d: vec3f = vec3f(dot(ray.xz,axis),ray.y,dot(ray.xz,normal));
    d += (vec3f(1.0)-step(vec3f(0.000001),abs(d)))*0.000001;
    var s: vec3f = sign(d);
    var lo: vec3f = (-s*b-q)/d;
    var hi: vec3f = (s*b-q)/d;
    var near: f32 = max(max(lo.x,lo.y),lo.z);
    var far: f32 = min(min(hi.x,hi.y),hi.z);
    if (near>=far) { return h; }
    var p: vec3f = q+d*near;
    if (kind==K_CASE) {
        var face: f32 = 0.0;
        if (near==lo.z && d.z<0.0) { face = 1.0; }
        return take(h,near,kind,vec2f(p.x+b.x,p.y+c.y),vec2f(d.x,d.y)/max(abs(d.z),0.05),face,0.0);
    }
    var shade: f32 = 0.0;
    if (near==lo.x) { shade = 1.0; }
    var uv: vec2f = vec2f(0.0,p.y+b.y);
    if (near==lo.y) { shade = 2.0; uv = p.xz; }
    return take(h,near,kind,uv,vec2f(b.x,2.0*b.y),shade,0.0);
}

fn lane(u: f32) -> vec3f {
    // Straight through the tunnel, then a circular bend toward the camera.
    if (u>0.0) { return vec3f(LANE_X,BELT,-TURN-u); }
    var a: f32 = -u/BEND;
    return vec3f(LANE_X-BEND+BEND*cos(a),BELT,-TURN+BEND*sin(a));
}

fn track(p: vec3f) -> vec2f {
    if (p.z<-TURN) { return vec2f(-TURN-p.z,p.x-LANE_X); }
    var q: vec2f = vec2f(p.x-LANE_X+BEND,p.z+TURN);
    return vec2f(-BEND*atan2(q.y,q.x+0.000001),length(q)-BEND);
}

fn conveyor(h0: Hit, eye: vec3f, ray: vec3f, t: f32, shift: f32) -> Hit {
    var h: Hit = h0;
    if (abs(ray.y)>0.00001) {
        var depth: f32 = (BELT-eye.y)/ray.y;
        if (depth>0.0 && depth<h.depth) {
            var q: vec2f = track(eye+ray*depth);
            if (abs(q.y)<LANE) { h = take(h,depth,K_TOP,vec2f(q.x+shift,q.y),vec2f(0.0),0.0,0.0); }
        }
    }
    var o: vec2f = eye.xz-vec2f(LANE_X-BEND,-TURN);
    var d: vec2f = ray.xz;
    var a: f32 = max(dot(d,d),0.000001);
    var b: f32 = dot(o,d);
    var cross0: f32 = o.x*d.y-o.y*d.x;
    for (var i: i32 = 0; i < 2; i++) {
        var side: f32 = 1.0-2.0*f32(i);
        var r: f32 = BEND+side*LANE;
        var disc: f32 = r*r*a-cross0*cross0;
        if (disc>0.0) {
            var depth: f32 = (-b-side*sqrt(disc))/a;
            var p: vec3f = eye+ray*depth;
            if (p.y<BELT && p.y>FLOOR && p.z>=-TURN) {
                h = take(h,depth,K_SKIRT,vec2f(track(p).x,p.y-BELT),vec2f(0.0),0.0,0.0);
            }
        }
        var x: f32 = LANE_X+side*LANE;
        if (abs(ray.x)>0.00001 && (eye.x-x)*side>0.0) {
            var depth: f32 = (x-eye.x)/ray.x;
            var p: vec3f = eye+ray*depth;
            if (p.y<BELT && p.y>FLOOR && p.z<-TURN) {
                h = take(h,depth,K_SKIRT,vec2f(-TURN-p.z,p.y-BELT),vec2f(0.0),0.0,0.0);
            }
        }
    }
    // Cups and cakes alternate, so the loop advances by whole pairs.
    let reachY = eye.y+ray.y*h.depth;
    if (h.kind==K_CAP || (max(eye.y,reachY)>BELT-0.002 && min(eye.y,reachY)<BELT+0.018+0.21*params.treats)) {
        var invLength: f32 = 1.0/dot(ray,ray);
        for (var i: i32 = 0; i < 23; i++) {
            var j: f32 = f32(i)-12.0;
            var at: vec3f = lane(-3.10+GAP*j-shift);
            var v: vec3f = at+vec3f(0.0,0.12*params.treats,0.0)-eye;
            var off: vec3f = v-ray*(dot(v,ray)*invLength);
            if (dot(off,off)>0.0576*params.treats*params.treats) { continue; }
            h = drum(h,eye,ray,at.xz,0.165*params.treats,BELT,BELT+0.016,K_PLATE,0.0);
            if (h.kind==K_CAP) { h.kind = K_PLATE; }
            if (fract(j*0.5)<0.25) {
                h = drum(h,eye,ray,at.xz,0.094*params.treats,BELT+0.016,BELT+0.016+0.152*params.treats,K_CUP,0.0);
                // A handle stands in the plane that faces the counter.
                if (abs(ray.z)>0.00001) {
                    var depth: f32 = (at.z-eye.z)/ray.z;
                    var q: vec2f = (eye.xy+ray.xy*depth-vec2f(at.x+0.106*params.treats,BELT+0.016+0.082*params.treats))/params.treats;
                    var ring: f32 = slab(q,vec2f(0.036,0.040),0.026);
                    if (abs(ring)<0.011 && q.x>-0.014) { h = take(h,depth,K_HANDLE,q,vec2f(0.0),ring,0.0); }
                }
            } else {
                var c: vec3f = at+vec3f(0.0,0.016+0.066*params.treats,0.0);
                h = carton(h,eye,ray,c,vec2f(0.809,0.588),vec3f(0.080,0.066,0.080)*params.treats,K_CAKE);
                h = bulb(h,eye,ray,c+vec3f(0.0,0.100,0.0)*params.treats,vec3f(0.040*params.treats),K_CHERRY);
            }
        }
    }
    return h;
}

fn trace(eye: vec3f, ray: vec3f, t: f32, shift: f32) -> Hit {
    var h: Hit = Hit(60.0,K_END,vec2f(0.0),vec2f(0.0),0.0,0.0);
    // Room shell.
    if (ray.y<-0.00001 && eye.y>FLOOR) {
        var depth: f32 = (FLOOR-eye.y)/ray.y;
        h = take(h,depth,K_FLOOR,eye.xz+ray.xz*depth,vec2f(0.0),0.0,0.0);
    }
    if (ray.y>0.00001) {
        var depth: f32 = (ROOF-eye.y)/ray.y;
        h = take(h,depth,K_ROOM,eye.xz+ray.xz*depth,vec2f(0.0),0.0,3.0);
    }
    if (abs(ray.x)>0.00001) {
        var side: f32 = sign(ray.x);
        var depth: f32 = (side*SIDE-eye.x)/ray.x;
        h = take(h,depth,K_ROOM,eye.zy+ray.zy*depth,vec2f(0.0),0.0,1.5+0.5*side);
    }
    if (ray.z>0.00001) {
        var depth: f32 = (6.0-eye.z)/ray.z;
        h = take(h,depth,K_ROOM,eye.xy+ray.xy*depth,vec2f(0.0),0.0,4.0);
    }
    if (ray.z<-0.00001 && eye.z>-WALL) {
        var depth: f32 = (-WALL-eye.z)/ray.z;
        if (depth<h.depth) {
            var p: vec2f = eye.xy+ray.xy*depth;
            if (portal(p*ART)>0.0) {
                h = take(h,depth,K_WALL,p,vec2f(0.0),0.0,0.0);
            } else {
                // The first arch that blocks the ray closes the tunnel.
                for (var i: i32 = 1; i < 10; i++) {
                    var z: f32 = -WALL-0.62*f32(i);
                    var far: f32 = (z-eye.z)/ray.z;
                    if (far>h.depth) { break; }
                    if (portal((eye.xy+ray.xy*far)*ART)>0.0 || i==9) {
                        h = take(h,far,K_TUNNEL,vec2f(0.0),vec2f(0.0),f32(i),0.0);
                        break;
                    }
                }
            }
        }
    }

    // Tall machinery on the left.
    var c: vec2f = vec2f(-2.13,-2.2);
    h = drum(h,eye,ray,c,0.127,FLOOR,ROOF,K_COLUMN,0.0);
    h = drum(h,eye,ray,c,0.170,0.735,0.965,K_COLLAR,1.0);
    h = drum(h,eye,ray,c,0.166,0.030,0.225,K_COLLAR,2.0);
    h = drum(h,eye,ray,c,0.170,-0.590,-0.440,K_COLLAR,3.0);
    c = vec2f(-1.375,-3.3);
    h = drum(h,eye,ray,c,0.330,FLOOR,0.36,K_COLUMN,1.0);
    h = drum(h,eye,ray,c,0.395,0.310,0.545,K_COLLAR,4.0);
    c = vec2f(-1.245,-3.3);
    h = drum(h,eye,ray,c,0.092,0.54,1.9,K_COLUMN,2.0);
    h = drum(h,eye,ray,c,0.190,0.560,0.710,K_COLLAR,5.0);
    h = drum(h,eye,ray,c,0.112,0.750,0.835,K_COLLAR,6.0);
    h = drum(h,eye,ray,c,0.145,1.205,1.365,K_COLLAR,7.0);
    c = vec2f(-1.600,-3.3);
    h = drum(h,eye,ray,c,0.118,0.54,1.0,K_COLUMN,3.0);
    h = drum(h,eye,ray,c,0.166,0.945,1.145,K_COLLAR,8.0);

    // Pendant lamps.
    for (var i: i32 = 0; i < 3; i++) {
        var at: vec4f = vec4f(-2.07,1.19,-3.0,0.235);
        if (i==1) { at = vec4f(1.66,1.18,-3.0,0.240); }
        if (i==2) { at = vec4f(1.305,1.07,-3.3,0.186); }
        var r: f32 = at.w;
        h = drum(h,eye,ray,at.xz,0.42*r,at.y+0.6*r,ROOF,K_COLUMN,5.0);
        h = drum(h,eye,ray,at.xz,0.62*r,at.y+0.72*r,at.y+1.08*r,K_COLLAR,9.0);
        h = drum(h,eye,ray,at.xz,r,at.y,at.y+0.74*r,K_COLLAR,10.0+f32(i));
        h = bulb(h,eye,ray,vec3f(at.x,at.y-0.02*r,at.z),vec3f(0.62,0.30,0.62)*r,K_BULB);
    }

    // Glazed counters on both sides of the room.
    h = carton(h,eye,ray,vec3f(-2.597,-0.19,-2.990),vec2f(0.883,-0.469),vec3f(1.0,0.49,0.18),K_CASE);
    h = carton(h,eye,ray,vec3f(1.783,-0.19,-2.703),vec2f(0.527,0.850),vec3f(1.12,0.49,0.18),K_CASE);
    return conveyor(h,eye,ray,t,shift);
}

fn paint(h: Hit, eye: vec3f, ray: vec3f, t: f32, blur: f32) -> vec3f {
    var px: f32 = 0.75*h.depth/(params.fullResolution.y*params.zoom)+blur;
    if (h.kind==K_WALL) { return wallPaint(h.uv,px,t); }
    if (h.kind==K_FLOOR) {
        var p: vec3f = eye+ray*h.depth;
        if (p.z<-WALL) { return vec3f(0.045,0.006,0.065); }
        return floorPaint(h.uv,px);
    }
    if (h.kind==K_TOP) {
        var dim: f32 = 1.0-0.85*smoothstep(4.2,9.5,h.depth);
        return beltPaint(h,px)*dim;
    }
    if (h.kind==K_SKIRT) { return skirtPaint(h,px,t); }
    if (h.kind==K_CASE) { return casePaint(h,px,t); }
    if (h.kind==K_COLLAR) { return collarPaint(h,px,t); }
    if (h.kind==K_COLUMN) { return columnPaint(h,px,t); }
    if (h.kind==K_BULB) {
        var hum: f32 = 1.0-0.25*params.pulse*(0.5-0.5*cos(t));
        return mix(vec3f(1.0,0.62,0.04),vec3f(1.0,0.95,0.68),smoothstep(0.08,0.55,h.edge))*hum;
    }
    if (h.kind==K_CAP) {
        var d: f32 = length(h.uv)-h.shape.x;
        return tube(vec3f(0.03,0.006,0.045),d+0.018,0.016,GOLD,px);
    }
    if (h.kind==K_TUNNEL) {
        // Every visible arch glows, dimming toward the far end.
        var col: vec3f = vec3f(0.035,0.004,0.05);
        for (var i: i32 = 1; i < 10; i++) {
            var n: f32 = f32(i);
            if (n>h.edge) { break; }
            var depth: f32 = (-WALL-0.62*n-eye.z)/ray.z;
            var p: vec2f = (eye.xy+ray.xy*depth)*ART;
            var wide: f32 = px*ART*depth/h.depth;
            var tint: vec3f = PINK;
            if (fract(n*0.5)>0.25) { tint = mix(PINK,AMBER,0.75); }
            var run: f32 = 1.0-0.6*params.pulse*(0.5+0.5*cos(2.0*t+n*TAU/4.0));
            var fade: f32 = run*(1.05-0.085*n);
            col = tube(col,portal(p)+0.06,0.030,tint*fade,wide);
            var lamp: f32 = (length((p-vec2f(0.0,0.98))*vec2f(1.0,3.4))-0.33)*0.4;
            if (fract(n*0.5)>0.25) {
                col = mix(col,vec3f(1.0,0.78,0.16)*fade,cover(lamp,wide));
                col += GOLD*0.22*params.glow*fade*exp(-max(lamp,0.0)*9.0);
            }
        }
        return col+PINK*0.10*smoothstep(7.0,9.0,h.edge);
    }
    if (h.kind==K_ROOM) { return roomPaint(h.uv,px,h.seed,t); }
    if (h.kind==K_END) { return INK; }
    return itemPaint(h,px)*(1.0-0.8*smoothstep(5.0,10.0,h.depth));
}

fn sceneColor(offset: vec3f, p: vec2f, t: f32, pick: f32) -> vec3f {
    // Orbits stay inside the room and above the counter.
    var eye: vec3f = clamp(0.57*offset,vec3f(-4.4,-0.28,-3.6),vec3f(4.4,2.5,5.8));
    var lens: vec2f = p-vec2f(0.138,-0.058);
    var ray: vec3f = rig(vec3f(lens*(params.viewTanHalfFov/0.57735026919),-1.0));
    // The belt carries a whole number of cup and cake pairs through each loop.
    var shift: f32 = 2.0*GAP*fract(t/TAU*f32(params.speed));
    var h: Hit = trace(eye,ray,t,shift);
    var col: vec3f = paint(h,eye,ray,t,0.0);
    if (h.kind==K_FLOOR && params.mirror>0.0 && eye.z+ray.z*h.depth>-WALL) {
        // Brushed lacquer stretches each reflection toward the viewer.
        var pos: vec3f = eye+ray*h.depth;
        var sum: vec3f = vec3f(0.0);
        for (var i: i32 = 0; i < 2; i++) {
            // Four anti-aliasing samples share eight evenly spaced reflections.
            var s: f32 = (pick+4.0*f32(i)-3.5)/8.0;
            var rough: f32 = grain(pos.xz*vec2f(31.0,7.0))-0.5;
            var bounce: vec3f = vec3f(ray.x+0.012*rough,-ray.y*(1.0+0.30*s)+0.020*s+0.030*rough,ray.z);
            bounce.y = max(bounce.y,0.002);
            var g: Hit = trace(pos+vec3f(0.0,0.0005,0.0),bounce,t,shift);
            var far: f32 = g.depth;
            g.depth += h.depth;
            if (g.kind!=K_TUNNEL) { sum += 0.5*min(paint(g,pos,bounce,t,0.005*min(far,3.0)),vec3f(1.0)); }
        }
        var grazing: f32 = 1.0-smoothstep(0.05,0.75,-ray.y);
        col += sum*params.mirror*(0.72+0.40*grazing);
    }
    // Rotate color around the neutral axis without moving black or white.
    if (params.hue>0.0) {
        var a: f32 = TAU*params.hue;
        var k: vec3f = vec3f(0.57735026919);
        col = col*cos(a)+cross(k,col)*sin(a)+k*dot(k,col)*(1.0-cos(a));
    }
    return clamp(col,vec3f(0.0),vec3f(1.0));
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(params.alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}


@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let t = TAU * fract(fract(params.time)+params.phase);
    let p = (pos.xy-0.5*params.fullResolution)/(params.fullResolution.y*params.zoom);
    let v = -params.viewMatrix[3].xyz;
    var eye = vec3f(dot(params.viewMatrix[0].xyz,v),dot(params.viewMatrix[1].xyz,v),dot(params.viewMatrix[2].xyz,v))-vec3f(0.0,0.0,5.0);
    var sum: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i < 4; i++) {
        let n: f32 = f32(i);
        let q: vec2f = vec2f((n-1.5)*0.25,fract(n*0.5+0.25*step(1.5,n))-0.375);
        sum += sceneColor(eye,p+q/(params.fullResolution.y*params.zoom),t,n);
    }
    return nmCompositeAlpha(vec4f(sum*0.25,1.0), pos.xy);
}
