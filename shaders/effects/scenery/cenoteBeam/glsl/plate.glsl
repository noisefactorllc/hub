#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec2 sunSlope() { return vec2(0.419,0.604); }
vec3 airSun() { return normalize(vec3(sunSlope().x,1.0,sunSlope().y)); }
vec3 underwaterSun() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75019); }
vec3 camera() {
    float t = tau();
    return vec3((drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
vec3 sight(vec2 uv) {
    vec3 eye = camera();
    vec3 fwd = normalize(vec3(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
float smin(float a, float b, float k) {
    float h = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
// Stereographic chart for the roof and the entire wraparound wall.
// Continue the chart below the waterline to eliminate a longitude seam.
vec3 shellCoord(vec3 p) {
    return (p-vec3(0.0,1.391,1.401))/vec3(11.91,5.861,12.171);
}
vec2 chart(vec3 q) {
    return vec2(0.5)+q.xz*(0.337/max(0.101,length(q)+q.y));
}
vec3 chartPoint(vec2 uv) {
    vec2 s = (uv-vec2(0.5))/0.337;
    float r = dot(s,s);
    return vec3(0.0,1.391,1.401)+vec3(11.91,5.861,12.171)*vec3(2.0*s.x,1.0-r,2.0*s.y)/(1.0+r);
}
// Dissolution follows bedding planes. Broad buttresses accumulate
// vertical calcite curtains where water runs off the lip of each bench.
vec4 draw(vec2 pixel) {
    vec3 p = chartPoint(pixel/vec2(768.0));
    vec2 v = p.xz;
    vec2 q = v+vec2(0.28*p.y,0.16*p.y);
    float warp = noise2(v*0.611)+0.37*noise2(q*1.791);
    float r = length(v);
    vec2 n = v/max(0.491,r);
    float k = 0.79*noise2(4.71*n)+0.251*noise2(9.13*n+vec2(p.y*0.371));
    float joint = abs(noise2(n*11.71+vec2(warp*0.53,p.y*0.197))-0.51);
    float shear = smoothstep(0.01,0.13,joint);
    float wall = smoothstep(4.7,10.19,r);
    float y = p.y+0.37*warp+0.191*sin(2.871*k+v.x*0.64)+0.037*noise2(q*3.11);
    float sheet = y*0.673+0.771*k+0.287*noise2(q*0.29);
    float strata = smoothstep(0.39,0.721,noise2(vec2(1.1+q.x*0.13+q.y*0.22,sheet*2.39)));
    float stepY = abs(fract(sheet)-0.5);
    float hollow = 1.0-smoothstep(0.061,0.157,stepY);
    float rib = fbm(16.1*n+vec2(0.113*y))+0.31*noise2(63.1*n+vec2(0.177*y));
    float column = smoothstep(0.49,0.93,rib)*smoothstep(0.36,0.67,k+0.091*warp);
    float flute = abs(noise2(n*97.17+vec2(0.14*y+0.33*warp))-0.5);
    float folds = column*(0.591+0.517*flute)*smoothstep(-0.1,2.11,p.y);
    float block = fbm(q*1.29+vec2(warp*0.29));
    float fracture = abs(noise2(q*1.47+vec2(0.21*warp))-0.514);
    float rubble = (block-0.52)*0.741+0.071*noise2(q*8.93);
    float ceiling = smoothstep(3.61,5.301,p.y);
    float pendant = sq(smoothstep(0.52,0.93,noise2(1.94*v)+0.17*block));
    float tooth = smoothstep(0.41,0.83,noise2(v*0.91));
    float rough = 0.16+0.75*(warp-0.651)+rubble*1.219;
    rough += wall*(0.931*k-0.47+0.171*strata-0.119*hollow+1.217*folds-0.371*(1.0-shear));
    rough += ceiling*(0.231+0.757*tooth)*(0.181+0.961*pendant);
    rough -= (1.0-smoothstep(0.007,0.083,fracture))*0.121;
    // Seams enlarge toward the mouth. Calcite gathers below their rims.
    vec2 cone = (v-vec2(0.391,3.271))*vec2(0.893,0.899);
    float spill = bell((length(cone)-3.391)*1.47);
    float channels = smoothstep(0.31,0.83,noise2(vec2(2.291*v.x,0.871*v.y)));
    rough += spill*ceiling*(0.181+0.471*channels)*(0.211+pendant);
    // Clusters of flowstone grow from the lip. Narrow flutes on the
    // projecting side change the silhouette as well as the shaded relief.
    if (spill*ceiling>0.001) {
        vec2 toothUV = vec2(1.81*v.x+0.27*v.y,2.71*v.y)+vec2(0.36*block,0.51*warp);
        vec2 id = floor(toothUV);
        float seed = hashCell(ivec2(id));
        vec2 local = fract(toothUV)-vec2(0.5);
        local += vec2(seed-0.5,hashCell(ivec2(id+vec2(11.0)))-0.5)*0.174;
        float fluteY = 0.27*noise2(41.31*local+id)+0.13*noise2(7.91*local);
        float rill = 1.0-smoothstep(0.024,0.421,length(local)*1.07);
        float limestone = (0.37+0.51*seed)*rill*(0.73+fluteY);
        rough += spill*ceiling*(limestone-0.114);
        folds = max(folds,limestone*ceiling*spill);
    }
    float moss = sat((noise2(0.87*v+vec2(1.713*y,0.13*warp))-0.49)*1.7+0.16*block+0.21*(foliage-0.68));
    return vec4(clamp(rough,-0.591,1.931),folds,0.19+0.51*block+0.23*shear+0.061*strata,moss);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
