#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float neon;
uniform float traffic;
uniform float rain;
uniform float focus;
uniform sampler2D sceneTex;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float box(vec2 p, vec2 h) {
    vec2 q = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2(0.0)));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float angleOf(vec2 p) {
    return atan(p.y,p.x+1e-8);
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

vec3 film(vec3 c) {
    vec3 x = max(c,vec3(0.0));
    float peak = max(x.r,max(x.g,x.b));
    float luma = dot(x,vec3(0.213,0.715,0.072));
    float hot = smoothstep(0.87,5.7,luma);
    x = mix(x,vec3(luma),0.26*hot);
    vec3 filmic = x*(x+vec3(0.017))/(x*(x+vec3(0.242))+vec3(0.067));
    vec3 hue = x*((peak+0.017)/(peak*(peak+0.242)+0.067));
    vec3 mapped = mix(filmic,hue,0.26*(1.0-hot));
    return sqrt(clamp(mapped,vec3(0.0),vec3(1.0)));
}

vec3 sampleScene(vec2 pixel) {
    ivec2 size = textureSize(sceneTex,0);
    vec2 q = pixel*vec2(size)/resolution-vec2(0.5);
    vec2 f = fract(q);
    ivec2 i = clamp(ivec2(floor(q)),ivec2(0),size-ivec2(1));
    ivec2 j = clamp(ivec2(floor(q))+ivec2(1),ivec2(0),size-ivec2(1));
    return mix(mix(texelFetch(sceneTex,i,0).rgb,texelFetch(sceneTex,ivec2(j.x,i.y),0).rgb,f.x),
               mix(texelFetch(sceneTex,ivec2(i.x,j.y),0).rgb,texelFetch(sceneTex,j,0).rgb,f.x),f.y);
}

float horizon() {
    return 0.066+0.083*(altitude-0.5);
}
float mile() {
    float t = 6.2831853*fract(time);
    // Surge out of the apex. The final mark lines up with the starting grid.
    return 90.0*fract(time)+1.13*(approach-0.5)+0.98*sin(4.0*t+0.72)+0.36*sin(7.0*t-1.31);
}
float bend(float t) {
    return 0.366*sin(2.0*t+0.36)+0.143*sin(3.0*t-1.12)+0.054*sin(5.0*t+1.76);
}
float leftRacer(float t) {
    return 2.57+2.11*sin(2.0*t+0.37)+0.164*sin(4.0*t);
}
float rightRacer(float t) {
    return 2.44+1.93*cos(3.0*t+1.19)+0.136*sin(5.0*t);
}
float racingLine(float t) {
    float line = 0.116*sin(2.0*t+1.12)+0.031*sin(5.0*t-0.78);
    float spaceL = smoothstep(2.57,4.42,leftRacer(t));
    float spaceR = smoothstep(2.57,4.21,rightRacer(t));
    return line+0.277*(spaceR-spaceL);
}
float avenue(float t) {
    // Ease out of the slipstream to see down the flank of the leader.
    float peek = (0.165*sin(t-0.31)+0.086*sin(2.0*t+0.61)+0.145*pow(max(0.0,sin(t-0.27)),4.0))*smoothstep(0.39,1.55,resolution.x/resolution.y);
    return 0.79*racingLine(t-0.087)+0.101*(travel-0.5)-peek;
}
float bank(float t) {
    return 0.163*bend(t-0.072)+0.014*sin(5.0*t);
}
float sight(float t) {
    return 0.349*bend(t+0.096);
}
// The projected centre converges to the next straight. Inverting it in
// reciprocal depth gives the first intersection with either track edge.
float centre(float z, float turn) {
    return turn*z/(3.2+z);
}
float intercept(float rayX, float offset, float turn) {
    float side = sign(offset);
    float d = abs(offset);
    float v = side*rayX-d/3.2;
    float disc = v*v+1.25*d*side*(rayX-turn);
    if (disc<0.0) { return 96.0; }
    return min(96.0,2.0*d/max(0.001,v+sqrt(disc)));
}
vec3 signHue(float h) {
    return mix(vec3(0.004,1.34,3.52),vec3(3.35,0.002,0.704),smoothstep(0.33,0.58,h));
}

vec4 draw(vec2 pixel) {
    vec2 p = view(pixel);
    float t = fract(time);
    vec3 c = texelFetch(sceneTex,ivec2(pixel),0).rgb;
    // Short exposure along the flow of the track. Leave the central car sharp.
    float ph = 6.2831853*t;
    vec2 tangent = p-spin(vec2(0.47*bend(ph)-sight(ph),horizon()),-bank(ph));
    float speed = 0.67+0.25*cos(ph*4.0+0.72)+0.08*cos(ph*7.0-1.31);
    float margin = smoothstep(0.188,0.85,abs(p.x)+0.33*abs(p.y));
    if (margin>0.0) {
        vec2 delta = tangent*(speed*0.015+0.006)*margin/scaleView();
        vec2 end = resolution-vec2(1.0);
        vec3 echo = texelFetch(sceneTex,ivec2(clamp(pixel+delta,vec2(0.0),end)),0).rgb;
        echo += texelFetch(sceneTex,ivec2(clamp(pixel+0.34*delta,vec2(0.0),end)),0).rgb;
        echo += texelFetch(sceneTex,ivec2(clamp(pixel-0.34*delta,vec2(0.0),end)),0).rgb;
        echo += texelFetch(sceneTex,ivec2(clamp(pixel-delta,vec2(0.0),end)),0).rgb;
        c = mix(c,echo*0.25,0.48*margin);
    }
    // Independent beads slide in their own channels, refracting the road.
    for (int i = 0; i<3; i++) {
        float n = float(i);
        float s = 12.0+11.0*n;
        vec2 grid = spin(p,0.11-0.08*n)*s;
        float k = floor(grid.x);
        float seed = hashCell(ivec2(vec2(k,n)));
        grid.y += seed*17.0+t*(1.0+floor(seed*3.0))*6.0;
        vec2 id = vec2(k,6.0*fract(floor(grid.y)/6.0)+9.1*n);
        float h = hashCell(ivec2(floor(id+vec2(0.15))));
        vec2 q = fract(grid)-vec2(0.19+0.62*seed,0.22+h*0.53);
        float r = 0.028+h*h*0.09;
        q.y *= 0.84;
        float dist = length(q);
        float bead = ink(dist-r,0.006+0.046*focus)*smoothstep(0.73-0.51*rain,0.97,h);
        // A draining bead leaves a thinning wet track that refracts the
        // same scene. Fade inside the cell before the bead ID changes.
        float wetness = smoothstep(0.73-0.51*rain,0.97,h)*rain;
        float wake = smoothstep(0.004,0.071,q.y)*(1.0-smoothstep(0.13,0.21,q.y));
        float route = q.x+0.18*q.y*sin(18.0*q.y+seed*24.0);
        float coat = wake*wetness*glow(route,0.026+0.26*r);
        if (coat>0.012) {
            vec3 refracted = sampleScene(pixel+vec2(0.49*route,0.012)*resolution.y/s);
            c = mix(c,refracted*1.11+vec3(0.084,0.041,0.14),0.52*coat);
        }
        if (bead>0.0) {
            float radial = clamp(dist/r,0.0,1.0);
            float bendDrop = 0.27+0.31*sq(radial);
            vec3 cc = sampleScene(pixel-q*resolution.y*bendDrop);
            float caustic = glow(radial-0.81,0.089)*smoothstep(-0.28,0.78,-q.y/r);
            cc += vec3(0.61,0.812,1.0)*caustic*(vec3(0.051)+0.65*cc);
            cc *= 1.0-0.62*sq(radial);
            cc += vec3(0.43,0.34,1.12)*glow(length(q-vec2(-0.31,0.49)*r),0.22*r);
            c = mix(c,cc,0.78*bead);
        }
    }
    // Rain catches light in the slipstream.
    vec2 slip = tangent;
    // Fast drops at an oblique angle. The temporal cell index wraps with the lap.
    vec2 sheet = vec2(127.0*(p.x+0.17*p.y+0.022*sin(ph)),11.0*p.y+42.0*t);
    vec2 cell = floor(sheet);
    float splash = hashCell(ivec2(vec2(cell.x,floor(42.0*fract(cell.y/42.0)+0.1))));
    vec2 streakUV = fract(sheet)-vec2(0.12+0.76*splash,0.5);
    float thread = glow(streakUV.x,0.061)*glow(streakUV.y,0.21);
    float exposed = smoothstep(-0.17,0.44,p.y)*rain*smoothstep(0.63,0.95,splash);
    c += (vec3(0.39,0.145,0.37)+0.24*c)*thread*exposed;
    vec2 uv = vec2(angleOf(slip)*93.0,log(max(0.001,length(slip)))*3.0-48.0*t);
    float drop = hashCell(ivec2(vec2(floor(uv.x),24.0*fract(floor(uv.y)/24.0)+0.1)));
    float dash = ink(box(fract(uv)-vec2(0.5),vec2(0.044,0.11+0.206*speed)),0.066);
    c += vec3(0.32,0.37,0.81)*dash*rain*smoothstep(0.63,1.0,drop)*smoothstep(0.19,0.69,length(slip));
    float streak = noise2(vec2(p.x*26.0,p.y*2.0)+unit(6.2831853*t));
    c += vec3(0.017,0.006,0.041)*sq(streak)*rain;
    vec3 emulsion = film(0.84*c)*vec3(1.0,1.017,1.029);
    emulsion += vec3(0.021*(hashCell(ivec2(floor(pixel)))-0.5));
    return vec4(emulsion,1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
