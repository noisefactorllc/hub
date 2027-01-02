#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform int speed;
uniform float gaze;
uniform float treats;
uniform float glow;
uniform float pulse;
uniform float mirror;
uniform float hue;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const vec3 PINK = vec3(1.0,0.13,0.80);
const vec3 GOLD = vec3(1.0,0.70,0.04);
const vec3 AMBER = vec3(1.0,0.36,0.02);
const vec3 AZURE = vec3(0.02,0.52,1.0);
const vec3 AQUA = vec3(0.16,0.84,0.88);
const vec3 CORAL = vec3(1.0,0.22,0.12);
const vec3 GRAPE = vec3(0.34,0.06,0.46);
const vec3 INK = vec3(0.012,0.002,0.022);

// The wall art is drawn in units of a quarter of the distance to the wall.
const float WALL = 4.0;
const float ART = 2.3525;
const float FLOOR = -0.68;
const float ROOF = 2.7;
const float SIDE = 4.6;
const float BELT = -0.345;
const float LANE = 0.4;
const float BEND = 4.6;
const float LANE_X = -0.05;
const float TURN = 4.4;
const float GAP = 0.6;

const float K_ROOM = 0.0;
const float K_WALL = 1.0;
const float K_FLOOR = 2.0;
const float K_TOP = 3.0;
const float K_SKIRT = 4.0;
const float K_CASE = 5.0;
const float K_COLLAR = 6.0;
const float K_COLUMN = 7.0;
const float K_BULB = 8.0;
const float K_CUP = 9.0;
const float K_PLATE = 10.0;
const float K_CAKE = 11.0;
const float K_CHERRY = 12.0;
const float K_HANDLE = 13.0;
const float K_CAP = 14.0;
const float K_TUNNEL = 15.0;
const float K_COFFEE = 16.0;
const float K_END = 17.0;

// The paint functions read the surface position, two shape values and a seed.
struct Hit {
    float depth;
    float kind;
    vec2 uv;
    vec2 shape;
    float edge;
    float seed;
};

vec3 rig(vec3 v) {
    return vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}

float dice(float i) {
    uint v = uint(int(floor(i))) * 2246822519u;
    v = (v ^ (v >> 16u))*3266489917u;
    return float(v ^ (v >> 13u))*2.32830643654e-10;
}

float grain(vec2 p) {
    vec2 f = fract(p);
    float k = floor(p.x)+floor(p.y)*2731.0;
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(dice(k),dice(k+1.0),u.x),mix(dice(k+2731.0),dice(k+2732.0),u.x),u.y);
}

vec2 turn(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c*p.x+s*p.y,c*p.y-s*p.x);
}

float seg(vec2 p, vec2 a, vec2 b) {
    vec2 v = b-a;
    vec2 w = p-a;
    return length(w-v*clamp(dot(w,v)/dot(v,v),0.0,1.0));
}

float slab(vec2 p, vec2 b, float r) {
    vec2 q = abs(p)-b+vec2(r);
    return length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-r;
}

float gem(vec2 p, float r) {
    return (abs(p.x)+abs(p.y)-r)*0.7071;
}

float cover(float d, float px) {
    return 1.0-smoothstep(-px,px,d);
}

float saw(float x) {
    return abs(fract(x)-0.5);
}

// A glass tube with a pale gas core and light spilling onto its backing.
vec3 tube(vec3 base, float dist, float width, vec3 tint, float px) {
    float d = abs(dist);
    float w = max(width,0.55*px);
    float body = cover(d-w,px)*min(1.0,width/w+0.25);
    float core = max(0.0,1.0-d/w);
    vec3 gas = tint*(0.86+0.24*core)+vec3(0.44,0.40,0.42)*core*core;
    float spill = exp(-max(0.0,d-w)/(2.4*width+0.4*px));
    return mix(base,gas,body)+tint*(1.0-body)*spill*0.42*glow;
}

// An L-shaped pipe whose legs leave the bend along the two given directions.
float elbow(vec2 p, vec2 corner, vec2 dir, vec2 legs, float r) {
    vec2 q = (p-corner)*dir;
    float bend = length(q-vec2(r))-r;
    float along = length(vec2(max(q.x-legs.x,0.0)+max(r-q.x,0.0),q.y));
    float up = length(vec2(q.x,max(q.y-legs.y,0.0)+max(r-q.y,0.0)));
    float d = min(along,up);
    if (q.x<r && q.y<r) { d = min(d,abs(bend)); }
    return d;
}

vec3 pipe(vec3 base, float dist, float width, vec3 tint, float px) {
    float body = cover(dist-width,px);
    float x = dist/width;
    vec3 glass = tint*(0.30+0.24*x*x);
    vec3 col = mix(base,glass,body);
    col = tube(col,dist-0.86*width,0.17*width,tint,px);
    return tube(col,dist,0.15*width,mix(tint,vec3(1.0),0.24),px);
}

vec3 tile(vec3 base, vec2 p, float r, vec3 tint, vec3 heart, float px) {
    vec3 col = mix(base,INK,cover(slab(p,vec2(r),0.2*r),px));
    col = tube(col,slab(p,vec2(r),0.2*r),0.15*r,tint,px);
    return tube(col,slab(p,vec2(0.34*r),0.06*r),0.13*r,heart,px);
}

vec3 jewel(vec3 base, vec2 p, float r, vec3 heart, float px) {
    vec3 col = mix(base,INK,cover(gem(p,r),px));
    col = tube(col,gem(p,r),0.085*r,GOLD,px);
    col = tube(col,gem(p,0.52*r),0.07*r,AMBER,px);
    return mix(col,heart,cover(gem(p,0.24*r),px));
}

vec3 cog(vec3 base, vec2 p, float r, float spin, float px) {
    vec2 q = turn(p,spin);
    float l = length(q);
    if (l>1.5*r) { return base; }
    float a = atan(q.y,q.x+0.000001);
    float tooth = smoothstep(-0.30,0.30,cos(12.0*a));
    float rim = l-r*(0.83+0.17*tooth);
    vec3 col = mix(base,vec3(0.20,0.045,0.01),cover(rim,px));
    col = tube(col,rim,0.045*r,GOLD,px);
    col = tube(col,l-0.66*r,0.05*r,AMBER,px);
    col = mix(col,INK,cover(l-0.58*r,px));
    col = tube(col,l-0.29*r,0.055*r,GOLD,px);
    return mix(col,vec3(0.72,0.66,0.62),cover(l-0.09*r,px));
}

// Signed distance to the stepped headdress, ears and jaw of the cat sign.
float mask(vec2 p0) {
    vec2 p = vec2(abs(p0.x),p0.y);
    float d = seg(p,vec2(0.0,1.60),vec2(0.40,1.60));
    d = min(d,seg(p,vec2(0.40,1.60),vec2(0.40,1.31)));
    d = min(d,seg(p,vec2(0.40,1.31),vec2(0.74,1.31)));
    d = min(d,seg(p,vec2(0.74,1.31),vec2(0.80,0.84)));
    d = min(d,seg(p,vec2(0.80,0.84),vec2(1.92,1.90)));
    d = min(d,seg(p,vec2(1.92,1.90),vec2(2.16,1.90)));
    d = min(d,seg(p,vec2(2.16,1.90),vec2(2.28,1.68)));
    d = min(d,seg(p,vec2(2.28,1.68),vec2(2.28,0.56)));
    d = min(d,seg(p,vec2(2.28,0.56),vec2(2.72,0.54)));
    d = min(d,seg(p,vec2(2.72,0.54),vec2(2.93,0.32)));
    d = min(d,seg(p,vec2(2.93,0.32),vec2(2.93,-0.36)));
    d = min(d,seg(p,vec2(2.93,-0.36),vec2(2.70,-0.60)));
    d = min(d,seg(p,vec2(2.70,-0.60),vec2(2.10,-0.62)));
    d = min(d,seg(p,vec2(2.10,-0.62),vec2(1.55,-1.08)));
    d = min(d,seg(p,vec2(1.55,-1.08),vec2(0.82,-1.36)));
    d = min(d,seg(p,vec2(0.82,-1.36),vec2(0.0,-1.42)));
    float top = 1.60;
    if (p.x>0.40) { top = 1.31; }
    if (p.x>0.74) { top = 1.31-(p.x-0.74)*7.8333; }
    if (p.x>0.80) { top = 0.84+(p.x-0.80)*0.9464; }
    if (p.x>1.92) { top = 1.90; }
    if (p.x>2.16) { top = 1.90-(p.x-2.16)*1.8333; }
    if (p.x>2.28) { top = 0.54; }
    if (p.x>2.72) { top = 0.54-(p.x-2.72)*1.0476; }
    float low = -1.42+p.x*0.0732;
    if (p.x>0.82) { low = -1.36+(p.x-0.82)*0.3836; }
    if (p.x>1.55) { low = -1.08+(p.x-1.55)*0.8364; }
    if (p.x>2.10) { low = -0.62; }
    if (p.x>2.70) { low = -0.60+(p.x-2.70)*1.0435; }
    if (p.x<2.93 && p.y<top && p.y>low) { d = -d; }
    return d;
}

vec3 cat(vec3 base, vec2 p, float px, float seed, float t) {
    if (abs(p.x)>3.6 || abs(p.y-0.2)>2.5) { return base; }
    float hum = 1.0-0.34*pulse*(0.5-0.5*cos(t*2.0+seed*2.1));
    vec2 m = vec2(abs(p.x),p.y);
    float side = 2.0*step(0.0,p.x)-1.0;
    float rim = mask(p*1.055)/1.055-0.19;
    vec3 col = mix(base,INK,cover(rim,px));
    col = tube(col,rim,0.075,PINK*hum,px);

    // Pricked ears and square ear ornaments.
    vec2 tip = vec2(1.92,1.46);
    vec2 back = vec2(1.98,0.66);
    vec2 front = vec2(1.10,0.60);
    float ear = min(min(seg(m,tip,back),seg(m,back,front)),seg(m,front,tip));
    col = tube(col,ear,0.055,GOLD,px);
    float lining = min(min(seg(m,vec2(1.80,1.14),vec2(1.83,0.77)),seg(m,vec2(1.83,0.77),vec2(1.42,0.75))),seg(m,vec2(1.42,0.75),vec2(1.80,1.14)));
    col = tube(col,lining,0.022,AMBER*0.8,px);
    vec2 plug = m-vec2(2.29,-0.03);
    col = tube(col,slab(plug,vec2(0.29),0.07),0.05,GOLD,px);
    col = tube(col,slab(plug,vec2(0.13,0.08),0.02),0.026,AMBER,px);

    // The brow jewel.
    col = jewel(col,p-vec2(0.0,0.83),0.46,GOLD*hum,px);

    // Slanted eyes follow the belt and blink once in each loop.
    float shut = smoothstep(0.965,0.992,cos(t-3.3-0.5*seed));
    vec2 e = turn(m-vec2(1.02,0.01),0.27);
    float lid = 0.235*(1.0-0.93*shut);
    float r = (0.4761+lid*lid)/(2.0*lid);
    float eye = max(length(e-vec2(0.0,r-lid)),length(e+vec2(0.0,r-lid)))-r;
    col = mix(col,vec3(1.0,0.90,0.04),cover(eye,px));
    vec2 q = p-vec2(side*1.02,0.01);
    float look = 0.33*mix(1.0,cos(t+0.35*seed),gaze);
    float pupil = max(slab(q-vec2(look,0.015+0.09*side*look),vec2(0.135,0.19),0.08),eye);
    col = mix(col,INK,cover(pupil,px));
    col = tube(col,eye,0.035,AMBER,px);

    // Nose, wide smile and two small fangs.
    vec2 n = p-vec2(0.0,-0.44);
    float nose = max(n.y-0.09,abs(n.x)*0.74-0.67*(n.y+0.17));
    col = mix(col,vec3(1.0,0.50,0.20),cover(nose,px));
    col = tube(col,seg(p,vec2(0.0,-0.60),vec2(0.0,-0.80)),0.018,CORAL,px);
    vec2 f = m-vec2(0.65,-0.77);
    float fang = max(-f.y-0.30+2.5*abs(f.x),f.y-0.02)*0.45;
    col = mix(col,vec3(1.0,0.86,0.55),cover(fang,px));
    float x = min(m.x,1.42);
    float smile = length(vec2(m.x-x,(p.y+0.82-0.185*x*x)/sqrt(1.0+0.137*x*x)));
    return tube(col,smile,0.036,CORAL,px);
}

// Stepped arch over the tunnel. The interior is negative.
float portal(vec2 p) {
    float d = slab(p-vec2(0.0,-2.3),vec2(1.72,2.72),0.18);
    d = min(d,slab(p-vec2(0.0,-2.0),vec2(1.38,2.90),0.24));
    return min(d,slab(p-vec2(0.0,-1.8),vec2(1.02,3.04),0.18));
}

vec3 brick(vec2 p, float px) {
    vec2 q = p*vec2(0.95,1.9);
    float row = floor(q.y);
    q.x += 0.5*fract(row*0.5)*2.0;
    float id = floor(q.x)+row*57.0;
    vec2 f = fract(q);
    float line = min(min(f.y,1.0-f.y)/1.9,min(f.x,1.0-f.x)/0.95);
    float worn = smoothstep(0.46,0.74,dice(id+17.0))*smoothstep(0.05,0.3,saw(q.x+dice(id)));
    return INK+GRAPE*0.55*worn*cover(line-0.012,px);
}

vec3 wallPaint(vec2 pos, float px0, float t) {
    vec2 p = pos*ART;
    float px = px0*ART;
    vec3 col = brick(p,px);
    float spin = t/6.0;

    // Service pipes run behind the signs.
    col = pipe(col,elbow(p,vec2(-8.55,4.55),vec2(1.0,-1.0),vec2(1.3,1.2),0.35),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2(-7.25,4.55),vec2(-1.0,1.0),vec2(1.3,4.0),0.35),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2(-4.42,5.05),vec2(-1.0,-1.0),vec2(1.9,3.8),0.6),0.14,AZURE,px);
    col = pipe(col,elbow(p,vec2(-4.74,4.72),vec2(-1.0,-1.0),vec2(1.5,3.2),0.5),0.12,AMBER,px);
    col = pipe(col,elbow(p,vec2(-5.0,4.02),vec2(-1.0,-1.0),vec2(1.0,1.6),0.32),0.09,PINK,px);
    col = pipe(col,elbow(p,vec2(-3.56,4.94),vec2(1.0,-1.0),vec2(1.0,2.2),0.4),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2(-2.56,4.94),vec2(-1.0,1.0),vec2(1.0,3.0),0.4),0.13,PINK,px);
    col = pipe(col,elbow(p,vec2(3.20,4.25),vec2(-1.0,1.0),vec2(0.95,4.0),0.5),0.13,AZURE,px);
    col = pipe(col,elbow(p,vec2(3.72,2.46),vec2(-1.0,-1.0),vec2(0.8,3.4),0.34),0.12,AZURE,px);
    col = pipe(col,elbow(p,vec2(2.48,-0.42),vec2(-1.0,-1.0),vec2(0.7,2.4),0.3),0.11,AZURE,px);
    col = pipe(col,elbow(p,vec2(3.68,4.96),vec2(1.0,-1.0),vec2(1.5,1.9),0.55),0.12,PINK,px);
    col = pipe(col,elbow(p,vec2(6.05,4.55),vec2(1.0,1.0),vec2(3.0,3.0),0.55),0.14,PINK,px);
    col = pipe(col,abs(p.x+9.05),0.16,AZURE,px);

    // Small indicator tiles take turns brightening.
    for (int i = 0; i < 12; i++) {
        float id = float(i);
        vec2 at = vec2(-8.13,4.10);
        if (i==1) { at = vec2(-7.58,4.14); }
        if (i==2) { at = vec2(-2.82,4.41); }
        if (i==3) { at = vec2(2.53,4.71); }
        if (i==4) { at = vec2(3.10,3.78); }
        if (i==5) { at = vec2(6.30,4.00); }
        if (i==6) { at = vec2(6.82,4.03); }
        if (i==7) { at = vec2(-2.21,0.09); }
        if (i==8) { at = vec2(1.50,1.35); }
        if (i==9) { at = vec2(2.15,-0.05); }
        if (i==10) { at = vec2(-10.2,2.60); }
        if (i==11) { at = vec2(8.40,2.20); }
        float r = 0.115;
        if (i==2) { r = 0.20; }
        if (i==1 || i==5 || i==8) { r = 0.085; }
        float lamp = 1.0-0.7*pulse*(0.5+0.5*sin(t*2.0+id*2.4));
        vec2 q = p-at;
        if (abs(q.x)<1.0 && abs(q.y)<1.0) {
            if (i==4 || i==6) { col = tube(col,seg(q,vec2(-0.62,0.03),vec2(-0.14,0.03)),0.013,CORAL*0.8,px); }
            col = tile(col,q,r,mix(GOLD,AMBER,dice(id+3.0))*lamp,AMBER*lamp,px);
        }
    }

    // The stepped header hangs from the ceiling.
    vec2 h = vec2(abs(p.x+0.06),p.y);
    if (h.x<2.2 && p.y>3.6) {
        for (int i = 0; i < 2; i++) {
            float k = 0.115*float(i);
            float header = seg(h,vec2(1.24-k,7.0),vec2(1.24-k,4.50+k));
            header = min(header,seg(h,vec2(1.24-k,4.50+k),vec2(0.46+k,4.50+k)));
            header = min(header,seg(h,vec2(0.46+k,4.50+k),vec2(0.46+k,4.80+k)));
            header = min(header,seg(h,vec2(0.46+k,4.80+k),vec2(0.24+k,4.80+k)));
            header = min(header,seg(h,vec2(0.24+k,4.80+k),vec2(0.24+k,5.10+k)));
            header = min(header,seg(h,vec2(0.24+k,5.10+k),vec2(0.0,5.10+k)));
            col = tube(col,header,0.034,mix(GOLD,AMBER,float(i)),px);
        }
    }

    col = cat(col,turn(p-vec2(-6.75,2.12),-0.06)/0.57,px/0.57,1.0,t);
    col = cat(col,turn(p-vec2(5.52,2.12),0.13)/0.55,px/0.55,2.0,t);
    col = cog(col,p-vec2(-2.33,1.18),0.68,spin,px);
    col = cog(col,p-vec2(2.63,1.12),0.86,-spin+0.2,px);
    col = cat(col,p-vec2(-0.05,2.85),px,0.0,t);

    // Two outlines and a dotted track frame the mouth of the tunnel.
    float d = portal(p);
    float frame = cover(d-0.30,px);
    col = mix(col,vec3(0.16,0.03,0.02),frame);
    col = tube(col,d-0.30,0.05,GOLD,px);
    float a = atan(p.x,p.y+1.0);
    float bead = max(abs(d-0.19)-0.018,(saw(a*9.0+0.25)-0.17)*0.2);
    float run = 0.55+0.45*cos(18.0*a-4.0*t);
    col = mix(col,mix(AMBER,GOLD,run),cover(bead,px));
    return tube(col,d-0.05,0.055,PINK,px);
}

// Diffuse ceiling and side walls close the room behind the camera.
vec3 roomPaint(vec2 p, float px, float seed, float t) {
    vec3 col = brick(p*ART,px*ART);
    vec2 cell = floor(p/1.4);
    vec2 q = (fract(p/1.4)-vec2(0.5))*1.4;
    float id = cell.x+cell.y*31.0+seed*97.0;
    if (dice(id+5.0)>0.45) {
        float lamp = 1.0-0.6*pulse*(0.5+0.5*sin(t+TAU*dice(id)));
        col = tile(col,q-0.35*vec2(dice(id+1.0)-0.5,dice(id+2.0)-0.5),0.05+0.1*dice(id+7.0),mix(GOLD,PINK,step(0.6,dice(id+9.0)))*lamp,AMBER*lamp,px);
    }
    return col;
}

vec3 floorPaint(vec2 p, float px) {
    vec2 q = vec2(saw(p.x/0.46+0.21),saw(p.y/0.46));
    vec2 d = (vec2(0.5)-q)*0.46;
    vec3 col = vec3(0.040,0.005,0.060);
    col += PINK*0.55*(cover(d.x-0.003,px)+exp(-d.x*60.0)*0.13*glow);
    return col+PINK*0.55*(cover(d.y-0.003,2.4*px)+exp(-d.y*60.0)*0.13*glow);
}

// Three layers of sponge under a coat of icing.
vec3 sponge(float h) {
    vec3 col = vec3(1.0,0.34,0.16);
    if (h>0.24) { col = vec3(1.0,0.86,0.50); }
    if (h>0.44) { col = vec3(1.0,0.52,0.20); }
    if (h>0.60) { col = vec3(1.0,0.88,0.62); }
    if (h>0.76) { col = vec3(1.0,0.45,0.80); }
    return col;
}

vec3 cherry(vec2 q) {
    float l = dot(q,q);
    vec3 col = mix(vec3(1.0,0.06,0.10),vec3(0.50,0.0,0.05),smoothstep(0.15,1.0,l));
    vec2 s = q-vec2(-0.32,0.36);
    return col+vec3(0.95,0.75,0.72)*(1.0-smoothstep(0.08,0.24,length(s)));
}

vec3 slice(vec3 base, vec2 p, float px) {
    float x = abs(p.x);
    float low = -0.62+0.22*x;
    float high = 0.28+0.22*x;
    float side = max(x-1.0,max(low-p.y,p.y-high));
    float lid = max(p.y-0.72+0.22*x,high-p.y);
    vec3 col = mix(base,sponge((p.y-low)/0.90)*(0.78+0.22*step(p.x,0.0)),cover(side,px));
    col = mix(col,vec3(1.0,0.62,0.93),cover(lid,px));
    vec2 q = (p-vec2(0.0,0.76))/0.30;
    return mix(col,cherry(q),cover((length(q)-1.0)*0.30,px));
}

vec3 casePaint(Hit h, float px, float t) {
    float u = h.uv.x;
    float v = h.uv.y;
    vec3 col = vec3(0.020,0.004,0.034);
    if (h.edge<0.5) {
        // The ends and roof carry only their outlines.
        return tube(col+GRAPE*0.12,min(abs(v-0.27),abs(v+0.40)),0.012,GOLD,px);
    }
    float pitch = 0.36;
    float n = floor(u/pitch);
    float x = (fract(u/pitch)-0.5)*pitch;
    col = tube(col,v-0.262,0.015,GOLD,px);
    col = tube(col,v-0.215,0.010,AMBER,px);

    // The crenellated frieze is one continuous square wave.
    float c = saw(u/0.15)*0.15;
    float level = 0.095;
    if (c<0.0375) { level = 0.165; }
    float wave = abs(v-level);
    wave = min(wave,length(vec2(c-0.0375,max(abs(v-0.13)-0.035,0.0))));
    col = tube(col,wave,0.009,GOLD,px);
    col = tube(col,v-0.045,0.012,PINK,px);

    // Look through each arch to a cake standing behind the face.
    vec2 q = vec2(x,max(v+0.165,0.0));
    float arch = max(length(q)-0.135,-0.36-v);
    if (arch<px) {
        vec2 inner = vec2(x,v)+0.09*h.shape;
        vec3 back = mix(vec3(0.05,0.006,0.055),vec3(0.012,0.002,0.02),smoothstep(-0.33,-0.08,v));
        back = tube(back,length(vec2(inner.x,max(inner.y+0.165,0.0)))-0.128,0.004,AMBER*0.6,px);
        float hop = 0.010*max(0.0,sin(t*2.0-1.3*n));
        float size = 0.078*(0.72+0.28*treats);
        vec2 at = vec2(inner.x,inner.y+0.345-0.62*size-hop);
        back = mix(back,vec3(0.0),0.6*cover(slab(inner+vec2(0.0,0.345),vec2(size,0.008),0.005),0.02));
        back = slice(back,at/size,px/size);
        col = mix(col,back,cover(arch,px));
    }
    if (v>-0.36) { col = tube(col,arch,0.010,GOLD,px); }

    // Counter, tiles and skirting.
    col = tube(col,v+0.372,0.013,GOLD,px);
    col = tube(col,v+0.415,0.011,AMBER,px);
    vec2 s = vec2(x,v+0.515);
    col = tile(col,s,0.048,GOLD,AMBER,px);
    vec2 dash = vec2(abs(abs(x)-0.5*pitch),v+0.52);
    col = tube(col,slab(dash,vec2(0.075,0.026),0.005),0.004,GRAPE,px);
    return tube(col,v+0.645,0.011,PINK,px);
}

vec3 columnPaint(Hit h, float px, float t) {
    float v = h.uv.y;
    float u = h.uv.x;
    float r = h.shape.x;
    vec3 col = mix(vec3(0.03,0.006,0.05),GRAPE*0.62,smoothstep(0.55,1.0,h.edge));
    col += PINK*0.55*smoothstep(0.93,0.985,h.edge);
    col += GRAPE*0.55*smoothstep(0.05,0.0,abs(h.edge-0.72));
    if (h.seed<0.5) {
        // The near column stacks tiles above a single large jewel.
        for (int i = 0; i < 3; i++) {
            col = tile(col,vec2(u,v-0.569+0.116*float(i)),0.046,GOLD,CORAL,px);
        }
        col = tube(col,v-0.675,0.024,AZURE,px);
        col = jewel(col,vec2(u,v+0.234),0.105,AQUA,px);
        float step1 = 0.0;
        if (abs(u)>0.062) { step1 = 0.036; }
        col = tube(col,v+0.050+step1,0.006,PINK,px);
        col = tube(col,v+0.415-step1,0.006,PINK,px);
    } else if (h.seed<1.5) {
        col = jewel(col,vec2(u,v-0.123),0.115,AQUA,px);
        col = tile(col,vec2(u,v+0.130),0.066,AMBER,GOLD,px);
        float panel = max(abs(u)-0.17,abs(v+0.18)-0.44);
        col = tube(col,panel,0.004,PINK*0.8,px);
        col = tube(col,v+0.52,0.008,GRAPE,px);
    } else if (h.seed<2.5) {
        col = tile(col,vec2(u,v-1.077),0.036,GOLD,AMBER,px);
        col = tile(col,vec2(u,v-0.964),0.036,GOLD,AMBER,px);
    } else if (h.seed<3.5) {
        col = tile(col,vec2(u,v-0.790),0.040,GOLD,AMBER,px);
        col = tile(col,vec2(u,v-0.660),0.040,AQUA,AZURE,px);
    } else {
        col += PINK*0.24*(1.0-h.edge);
        col = tube(col,h.edge-0.62,0.09,AMBER*0.8,px/r);
    }
    return col*(0.94+0.06*cos(t));
}

// Colored lamps chase around the glass band between two bright hoops.
vec3 collarPaint(Hit h, float px, float t) {
    float high = h.shape.y;
    float v = h.uv.y;
    float w = min(0.021,0.15*high);
    vec3 col = mix(vec3(0.12,0.015,0.17),vec3(0.42,0.06,0.42),h.edge);
    float pitch = 0.085;
    float bulbs = floor(TAU*h.shape.x/pitch);
    float a = h.uv.x/(TAU*h.shape.x)*bulbs;
    float id = floor(a);
    float k = dice(id+31.0*h.seed);
    vec3 tint = AQUA;
    if (k<0.70) { tint = GOLD; }
    if (k<0.45) { tint = PINK; }
    if (k<0.22) { tint = AZURE; }
    vec2 q = vec2((fract(a)-0.5)*pitch,v-0.5*high);
    float lamp = slab(q,vec2(0.020,0.014),0.009);
    float power = 1.0-0.75*pulse*(0.5+0.5*cos(t*2.0-id*TAU/3.0));
    if (high>0.09) { col = mix(col,(tint+vec3(0.12))*power,cover(lamp,px)); }
    col = tube(col,v-w,w,GOLD,px);
    return tube(col,v-high+w,w,GOLD,px);
}

vec3 skirtPaint(Hit h, float px, float t) {
    float u = h.uv.x;
    float v = h.uv.y;
    vec3 col = vec3(0.022,0.004,0.036);
    col = mix(col,vec3(0.30,0.05,0.01),cover(abs(v+0.057)-0.020,px));
    float id = floor(u/0.07);
    vec2 q = vec2((fract(u/0.07)-0.5)*0.07,v+0.057);
    float lamp = 1.0-0.8*pulse*(0.5+0.5*cos(TAU*id/6.0+4.0*t));
    col = mix(col,vec3(1.0,0.82,0.10)*lamp,cover(slab(q,vec2(0.013,0.008),0.007),px));
    col = tube(col,v+0.018,0.014,PINK,px);
    float pitch = 0.42;
    float n = floor(u/pitch);
    vec2 p = vec2((fract(u/pitch)-0.5)*pitch,v+0.205);
    float pick = n-4.0*floor(n/4.0);
    vec3 frame = GOLD;
    if (pick==1.0 || pick==3.0) { frame = AZURE; }
    float box = slab(p,vec2(0.172,0.103),0.035);
    col = mix(col,INK,cover(box,px));
    col = tube(col,box,0.0105,frame,px);
    if (pick==0.0) {
        col = tube(col,slab(p,vec2(0.052),0.006),0.007,PINK,px);
        col = tube(col,slab(p,vec2(0.022),0.003),0.006,AMBER,px);
    } else if (pick==2.0) {
        vec2 a = vec2(abs(p.x),p.y);
        float tri = min(seg(a,vec2(0.0,0.062),vec2(0.080,-0.050)),seg(a,vec2(0.080,-0.050),vec2(0.0,-0.050)));
        col = tube(col,tri,0.007,PINK,px);
        a.y += 0.010;
        tri = min(seg(a,vec2(0.0,0.026),vec2(0.032,-0.018)),seg(a,vec2(0.032,-0.018),vec2(0.0,-0.018)));
        col = tube(col,tri,0.005,GOLD,px);
    } else {
        col = tube(col,gem(p,0.080),0.007,PINK,px);
        col = tube(col,gem(p,0.036),0.006,AMBER,px);
    }
    return col;
}

vec3 beltPaint(Hit h, float px) {
    float u = h.uv.x;
    float v = h.uv.y;
    float gap = (0.5-saw(u/0.1))*0.1;
    float id = floor(u/0.1);
    id = id-12.0*floor(id/12.0);
    vec3 col = mix(vec3(0.135,0.022,0.215),vec3(0.205,0.040,0.290),dice(id+4.0));
    col *= 0.78+0.32*smoothstep(0.0,0.05,gap);
    col = mix(col,vec3(0.020,0.0,0.035),cover(gap-0.0065,px));
    float w = (fract((u-0.30)/(2.0*GAP)+0.5)-0.5)*2.0*GAP;
    vec2 q = vec2(w,v);
    if (abs(w)<0.2) {
        float d = (abs(q.x)*1.25+abs(q.y)*0.80-0.105)*0.67;
        col = tube(col,d,0.010,GOLD,px);
        col = tube(col,d+0.040,0.007,AMBER,px);
    }
    return tube(col,LANE-0.018-abs(v),0.018,PINK,px);
}

vec3 itemPaint(Hit h, float px) {
    float v = h.uv.y;
    vec3 col = vec3(0.03,0.006,0.03);
    if (h.kind==K_CUP) {
        float high = h.shape.y;
        float r = h.shape.x;
        vec2 q = vec2(h.uv.x,v-0.48*high)*(0.094/r);
        float line = min(min(v,high-v),(1.0-h.edge)*r*0.7);
        line = min(line,abs(slab(q,vec2(0.036,0.025),0.005)));
        col = tube(col,line,0.0058,GOLD,px);
        return tube(col,slab(q,vec2(0.015,0.007),0.002),0.0025,AMBER,px);
    }
    if (h.kind==K_COFFEE) {
        float d = length(h.uv)-h.shape.x;
        col = mix(vec3(0.20,0.055,0.02),vec3(0.42,0.14,0.03),smoothstep(-0.02,0.0,d+0.02));
        return tube(col,d+0.007,0.008,GOLD,px);
    }
    if (h.kind==K_PLATE) {
        float l = length(h.uv);
        float r = h.shape.x;
        col = mix(vec3(0.44,0.15,0.01),vec3(0.86,0.42,0.02),smoothstep(0.55*r,r,l));
        col *= 0.45+0.55*smoothstep(0.52*r,0.74*r,l);
        col = tube(col,l-0.70*r,0.006,AMBER,px);
        return tube(col,l-r+0.011,0.012,GOLD,px);
    }
    if (h.kind==K_CAKE) {
        if (h.edge>1.5) {
            float rim = max(abs(h.uv.x),abs(h.uv.y))/h.shape.x;
            return mix(vec3(1.0,0.60,0.95),vec3(1.0,0.78,0.98),smoothstep(0.86,0.94,rim));
        }
        return sponge(v/h.shape.y)*mix(0.76,1.0,h.edge);
    }
    if (h.kind==K_CHERRY) { return cherry(h.uv); }
    return tube(col,h.edge,0.009,GOLD,px);
}

Hit take(Hit h, float depth, float kind, vec2 uv, vec2 shape, float edge, float seed) {
    if (depth<0.001 || depth>=h.depth) { return h; }
    return Hit(depth,kind,uv,shape,edge,seed);
}

// Vertical cylinder with optional flat ends. Its angle is measured from the room center.
Hit drum(Hit h0, vec3 eye, vec3 ray, vec2 c, float r, float low, float high, float kind, float seed) {
    Hit h = h0;
    vec2 o = eye.xz-c;
    vec2 d = ray.xz;
    float a = max(dot(d,d),0.000001);
    float side = o.x*d.y-o.y*d.x;
    float disc = r*r*a-side*side;
    if (disc<=0.0) { return h; }
    float b = dot(o,d);
    float depth = (-b-sqrt(disc))/a;
    float y = eye.y+ray.y*depth;
    vec2 n = (o+d*depth)/r;
    if (y>low && y<high) {
        vec2 f = -normalize(c);
        if (kind==K_CUP) { f = vec2(0.0,1.0); }
        float angle = atan(n.x*f.y-n.y*f.x,dot(n,f)+0.000001);
        h = take(h,depth,kind,vec2(angle*r,y-low),vec2(r,high-low),abs(side)/(r*sqrt(a)),seed);
        if (kind==K_COLUMN && h.depth==depth) { h.uv.y = y; }
    }
    float end = high;
    if (ray.y>0.0) { end = low; }
    if (abs(ray.y)>0.00001) {
        float flat0 = (end-eye.y)/ray.y;
        vec2 q = o+d*flat0;
        if (dot(q,q)<r*r) {
            float cap = K_CAP;
            if (kind==K_CUP) { cap = K_COFFEE; }
            h = take(h,flat0,cap,q,vec2(r),0.0,seed);
        }
    }
    return h;
}

Hit bulb(Hit h, vec3 eye, vec3 ray, vec3 c, vec3 axes, float kind) {
    vec3 q = (eye-c)/axes;
    vec3 d = ray/axes;
    float a = dot(d,d);
    float b = dot(q,d)/a;
    vec3 off = q-b*d;
    float span = 1.0-dot(off,off);
    if (span<=0.0) { return h; }
    float depth = -b-sqrt(span/a);
    vec3 n = q+d*depth;
    vec2 face = normalize(vec2(ray.x,ray.z+0.000001));
    return take(h,depth,kind,vec2(n.z*face.x-n.x*face.y,n.y),vec2(span),span,0.0);
}

// Oriented box. The local axis runs from its origin along the given direction.
Hit carton(Hit h, vec3 eye, vec3 ray, vec3 c, vec2 axis, vec3 b, float kind) {
    vec3 o = eye-c;
    vec2 normal = vec2(-axis.y,axis.x);
    vec3 q = vec3(dot(o.xz,axis),o.y,dot(o.xz,normal));
    vec3 d = vec3(dot(ray.xz,axis),ray.y,dot(ray.xz,normal));
    d += (vec3(1.0)-step(vec3(0.000001),abs(d)))*0.000001;
    vec3 s = sign(d);
    vec3 lo = (-s*b-q)/d;
    vec3 hi = (s*b-q)/d;
    float near = max(max(lo.x,lo.y),lo.z);
    float far = min(min(hi.x,hi.y),hi.z);
    if (near>=far) { return h; }
    vec3 p = q+d*near;
    if (kind==K_CASE) {
        float face = 0.0;
        if (near==lo.z && d.z<0.0) { face = 1.0; }
        return take(h,near,kind,vec2(p.x+b.x,p.y+c.y),vec2(d.x,d.y)/max(abs(d.z),0.05),face,0.0);
    }
    float shade = 0.0;
    if (near==lo.x) { shade = 1.0; }
    vec2 uv = vec2(0.0,p.y+b.y);
    if (near==lo.y) { shade = 2.0; uv = p.xz; }
    return take(h,near,kind,uv,vec2(b.x,2.0*b.y),shade,0.0);
}

vec3 lane(float u) {
    // Straight through the tunnel, then a circular bend toward the camera.
    if (u>0.0) { return vec3(LANE_X,BELT,-TURN-u); }
    float a = -u/BEND;
    return vec3(LANE_X-BEND+BEND*cos(a),BELT,-TURN+BEND*sin(a));
}

vec2 track(vec3 p) {
    if (p.z<-TURN) { return vec2(-TURN-p.z,p.x-LANE_X); }
    vec2 q = vec2(p.x-LANE_X+BEND,p.z+TURN);
    return vec2(-BEND*atan(q.y,q.x+0.000001),length(q)-BEND);
}

Hit conveyor(Hit h0, vec3 eye, vec3 ray, float t, float shift) {
    Hit h = h0;
    if (abs(ray.y)>0.00001) {
        float depth = (BELT-eye.y)/ray.y;
        if (depth>0.0 && depth<h.depth) {
            vec2 q = track(eye+ray*depth);
            if (abs(q.y)<LANE) { h = take(h,depth,K_TOP,vec2(q.x+shift,q.y),vec2(0.0),0.0,0.0); }
        }
    }
    vec2 o = eye.xz-vec2(LANE_X-BEND,-TURN);
    vec2 d = ray.xz;
    float a = max(dot(d,d),0.000001);
    float b = dot(o,d);
    float cross0 = o.x*d.y-o.y*d.x;
    for (int i = 0; i < 2; i++) {
        float side = 1.0-2.0*float(i);
        float r = BEND+side*LANE;
        float disc = r*r*a-cross0*cross0;
        if (disc>0.0) {
            float depth = (-b-side*sqrt(disc))/a;
            vec3 p = eye+ray*depth;
            if (p.y<BELT && p.y>FLOOR && p.z>=-TURN) {
                h = take(h,depth,K_SKIRT,vec2(track(p).x,p.y-BELT),vec2(0.0),0.0,0.0);
            }
        }
        float x = LANE_X+side*LANE;
        if (abs(ray.x)>0.00001 && (eye.x-x)*side>0.0) {
            float depth = (x-eye.x)/ray.x;
            vec3 p = eye+ray*depth;
            if (p.y<BELT && p.y>FLOOR && p.z<-TURN) {
                h = take(h,depth,K_SKIRT,vec2(-TURN-p.z,p.y-BELT),vec2(0.0),0.0,0.0);
            }
        }
    }
    // Cups and cakes alternate, so the loop advances by whole pairs.
    float reachY = eye.y+ray.y*h.depth;
    if (h.kind==K_CAP || (max(eye.y,reachY)>BELT-0.002 && min(eye.y,reachY)<BELT+0.018+0.21*treats)) {
        float invLength = 1.0/dot(ray,ray);
        for (int i = 0; i < 23; i++) {
            float j = float(i)-12.0;
            vec3 at = lane(-3.10+GAP*j-shift);
            vec3 v = at+vec3(0.0,0.12*treats,0.0)-eye;
            vec3 off = v-ray*(dot(v,ray)*invLength);
            if (dot(off,off)>0.0576*treats*treats) { continue; }
            h = drum(h,eye,ray,at.xz,0.165*treats,BELT,BELT+0.016,K_PLATE,0.0);
            if (h.kind==K_CAP) { h.kind = K_PLATE; }
            if (fract(j*0.5)<0.25) {
                h = drum(h,eye,ray,at.xz,0.094*treats,BELT+0.016,BELT+0.016+0.152*treats,K_CUP,0.0);
                // A handle stands in the plane that faces the counter.
                if (abs(ray.z)>0.00001) {
                    float depth = (at.z-eye.z)/ray.z;
                    vec2 q = (eye.xy+ray.xy*depth-vec2(at.x+0.106*treats,BELT+0.016+0.082*treats))/treats;
                    float ring = slab(q,vec2(0.036,0.040),0.026);
                    if (abs(ring)<0.011 && q.x>-0.014) { h = take(h,depth,K_HANDLE,q,vec2(0.0),ring,0.0); }
                }
            } else {
                vec3 c = at+vec3(0.0,0.016+0.066*treats,0.0);
                h = carton(h,eye,ray,c,vec2(0.809,0.588),vec3(0.080,0.066,0.080)*treats,K_CAKE);
                h = bulb(h,eye,ray,c+vec3(0.0,0.100,0.0)*treats,vec3(0.040*treats),K_CHERRY);
            }
        }
    }
    return h;
}

Hit trace(vec3 eye, vec3 ray, float t, float shift) {
    Hit h = Hit(60.0,K_END,vec2(0.0),vec2(0.0),0.0,0.0);
    // Room shell.
    if (ray.y<-0.00001 && eye.y>FLOOR) {
        float depth = (FLOOR-eye.y)/ray.y;
        h = take(h,depth,K_FLOOR,eye.xz+ray.xz*depth,vec2(0.0),0.0,0.0);
    }
    if (ray.y>0.00001) {
        float depth = (ROOF-eye.y)/ray.y;
        h = take(h,depth,K_ROOM,eye.xz+ray.xz*depth,vec2(0.0),0.0,3.0);
    }
    if (abs(ray.x)>0.00001) {
        float side = sign(ray.x);
        float depth = (side*SIDE-eye.x)/ray.x;
        h = take(h,depth,K_ROOM,eye.zy+ray.zy*depth,vec2(0.0),0.0,1.5+0.5*side);
    }
    if (ray.z>0.00001) {
        float depth = (6.0-eye.z)/ray.z;
        h = take(h,depth,K_ROOM,eye.xy+ray.xy*depth,vec2(0.0),0.0,4.0);
    }
    if (ray.z<-0.00001 && eye.z>-WALL) {
        float depth = (-WALL-eye.z)/ray.z;
        if (depth<h.depth) {
            vec2 p = eye.xy+ray.xy*depth;
            if (portal(p*ART)>0.0) {
                h = take(h,depth,K_WALL,p,vec2(0.0),0.0,0.0);
            } else {
                // The first arch that blocks the ray closes the tunnel.
                for (int i = 1; i < 10; i++) {
                    float z = -WALL-0.62*float(i);
                    float far = (z-eye.z)/ray.z;
                    if (far>h.depth) { break; }
                    if (portal((eye.xy+ray.xy*far)*ART)>0.0 || i==9) {
                        h = take(h,far,K_TUNNEL,vec2(0.0),vec2(0.0),float(i),0.0);
                        break;
                    }
                }
            }
        }
    }

    // Tall machinery on the left.
    vec2 c = vec2(-2.13,-2.2);
    h = drum(h,eye,ray,c,0.127,FLOOR,ROOF,K_COLUMN,0.0);
    h = drum(h,eye,ray,c,0.170,0.735,0.965,K_COLLAR,1.0);
    h = drum(h,eye,ray,c,0.166,0.030,0.225,K_COLLAR,2.0);
    h = drum(h,eye,ray,c,0.170,-0.590,-0.440,K_COLLAR,3.0);
    c = vec2(-1.375,-3.3);
    h = drum(h,eye,ray,c,0.330,FLOOR,0.36,K_COLUMN,1.0);
    h = drum(h,eye,ray,c,0.395,0.310,0.545,K_COLLAR,4.0);
    c = vec2(-1.245,-3.3);
    h = drum(h,eye,ray,c,0.092,0.54,1.9,K_COLUMN,2.0);
    h = drum(h,eye,ray,c,0.190,0.560,0.710,K_COLLAR,5.0);
    h = drum(h,eye,ray,c,0.112,0.750,0.835,K_COLLAR,6.0);
    h = drum(h,eye,ray,c,0.145,1.205,1.365,K_COLLAR,7.0);
    c = vec2(-1.600,-3.3);
    h = drum(h,eye,ray,c,0.118,0.54,1.0,K_COLUMN,3.0);
    h = drum(h,eye,ray,c,0.166,0.945,1.145,K_COLLAR,8.0);

    // Pendant lamps.
    for (int i = 0; i < 3; i++) {
        vec4 at = vec4(-2.07,1.19,-3.0,0.235);
        if (i==1) { at = vec4(1.66,1.18,-3.0,0.240); }
        if (i==2) { at = vec4(1.305,1.07,-3.3,0.186); }
        float r = at.w;
        h = drum(h,eye,ray,at.xz,0.42*r,at.y+0.6*r,ROOF,K_COLUMN,5.0);
        h = drum(h,eye,ray,at.xz,0.62*r,at.y+0.72*r,at.y+1.08*r,K_COLLAR,9.0);
        h = drum(h,eye,ray,at.xz,r,at.y,at.y+0.74*r,K_COLLAR,10.0+float(i));
        h = bulb(h,eye,ray,vec3(at.x,at.y-0.02*r,at.z),vec3(0.62,0.30,0.62)*r,K_BULB);
    }

    // Glazed counters on both sides of the room.
    h = carton(h,eye,ray,vec3(-2.597,-0.19,-2.990),vec2(0.883,-0.469),vec3(1.0,0.49,0.18),K_CASE);
    h = carton(h,eye,ray,vec3(1.783,-0.19,-2.703),vec2(0.527,0.850),vec3(1.12,0.49,0.18),K_CASE);
    return conveyor(h,eye,ray,t,shift);
}

vec3 paint(Hit h, vec3 eye, vec3 ray, float t, float blur) {
    float px = 0.75*h.depth/(fullResolution.y*zoom)+blur;
    if (h.kind==K_WALL) { return wallPaint(h.uv,px,t); }
    if (h.kind==K_FLOOR) {
        vec3 p = eye+ray*h.depth;
        if (p.z<-WALL) { return vec3(0.045,0.006,0.065); }
        return floorPaint(h.uv,px);
    }
    if (h.kind==K_TOP) {
        float dim = 1.0-0.85*smoothstep(4.2,9.5,h.depth);
        return beltPaint(h,px)*dim;
    }
    if (h.kind==K_SKIRT) { return skirtPaint(h,px,t); }
    if (h.kind==K_CASE) { return casePaint(h,px,t); }
    if (h.kind==K_COLLAR) { return collarPaint(h,px,t); }
    if (h.kind==K_COLUMN) { return columnPaint(h,px,t); }
    if (h.kind==K_BULB) {
        float hum = 1.0-0.25*pulse*(0.5-0.5*cos(t));
        return mix(vec3(1.0,0.62,0.04),vec3(1.0,0.95,0.68),smoothstep(0.08,0.55,h.edge))*hum;
    }
    if (h.kind==K_CAP) {
        float d = length(h.uv)-h.shape.x;
        return tube(vec3(0.03,0.006,0.045),d+0.018,0.016,GOLD,px);
    }
    if (h.kind==K_TUNNEL) {
        // Every visible arch glows, dimming toward the far end.
        vec3 col = vec3(0.035,0.004,0.05);
        for (int i = 1; i < 10; i++) {
            float n = float(i);
            if (n>h.edge) { break; }
            float depth = (-WALL-0.62*n-eye.z)/ray.z;
            vec2 p = (eye.xy+ray.xy*depth)*ART;
            float wide = px*ART*depth/h.depth;
            vec3 tint = PINK;
            if (fract(n*0.5)>0.25) { tint = mix(PINK,AMBER,0.75); }
            float run = 1.0-0.6*pulse*(0.5+0.5*cos(2.0*t+n*TAU/4.0));
            float fade = run*(1.05-0.085*n);
            col = tube(col,portal(p)+0.06,0.030,tint*fade,wide);
            float lamp = (length((p-vec2(0.0,0.98))*vec2(1.0,3.4))-0.33)*0.4;
            if (fract(n*0.5)>0.25) {
                col = mix(col,vec3(1.0,0.78,0.16)*fade,cover(lamp,wide));
                col += GOLD*0.22*glow*fade*exp(-max(lamp,0.0)*9.0);
            }
        }
        return col+PINK*0.10*smoothstep(7.0,9.0,h.edge);
    }
    if (h.kind==K_ROOM) { return roomPaint(h.uv,px,h.seed,t); }
    if (h.kind==K_END) { return INK; }
    return itemPaint(h,px)*(1.0-0.8*smoothstep(5.0,10.0,h.depth));
}

vec3 sceneColor(vec3 offset, vec2 p, float t, float pick) {
    // Orbits stay inside the room and above the counter.
    vec3 eye = clamp(0.57*offset,vec3(-4.4,-0.28,-3.6),vec3(4.4,2.5,5.8));
    vec2 lens = p-vec2(0.138,-0.058);
    vec3 ray = rig(vec3(lens*(viewTanHalfFov/0.57735026919),-1.0));
    // The belt carries a whole number of cup and cake pairs through each loop.
    float shift = 2.0*GAP*fract(t/TAU*float(speed));
    Hit h = trace(eye,ray,t,shift);
    vec3 col = paint(h,eye,ray,t,0.0);
    if (h.kind==K_FLOOR && mirror>0.0 && eye.z+ray.z*h.depth>-WALL) {
        // Brushed lacquer stretches each reflection toward the viewer.
        vec3 pos = eye+ray*h.depth;
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 2; i++) {
            // Four anti-aliasing samples share eight evenly spaced reflections.
            float s = (pick+4.0*float(i)-3.5)/8.0;
            float rough = grain(pos.xz*vec2(31.0,7.0))-0.5;
            vec3 bounce = vec3(ray.x+0.012*rough,-ray.y*(1.0+0.30*s)+0.020*s+0.030*rough,ray.z);
            bounce.y = max(bounce.y,0.002);
            Hit g = trace(pos+vec3(0.0,0.0005,0.0),bounce,t,shift);
            float far = g.depth;
            g.depth += h.depth;
            if (g.kind!=K_TUNNEL) { sum += 0.5*min(paint(g,pos,bounce,t,0.005*min(far,3.0)),vec3(1.0)); }
        }
        float grazing = 1.0-smoothstep(0.05,0.75,-ray.y);
        col += sum*mirror*(0.72+0.40*grazing);
    }
    // Rotate color around the neutral axis without moving black or white.
    if (hue>0.0) {
        float a = TAU*hue;
        vec3 k = vec3(0.57735026919);
        col = col*cos(a)+cross(k,col)*sin(a)+k*dot(k,col)*(1.0-cos(a));
    }
    return clamp(col,vec3(0.0),vec3(1.0));
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    float t = TAU * fract(fract(time)+phase);
    vec2 p = (gl_FragCoord.xy-0.5*fullResolution)/(fullResolution.y*zoom);
    vec3 v = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v))-vec3(0.0,0.0,5.0);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float n = float(i);
        vec2 q = vec2((n-1.5)*0.25,fract(n*0.5+0.25*step(1.5,n))-0.375);
        sum += sceneColor(eye,p+q/(fullResolution.y*zoom),t,n);
    }
    fragColor = nmCompositeAlpha(vec4(sum*0.25,1.0));
}
