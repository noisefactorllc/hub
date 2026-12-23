#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D binsTex;
uniform sampler2D moonTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
float wrapMod(float x, float m) { return x - m * floor(x / m); }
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
float clockPhase() { return TAU*fract(time); }

float meridian() { return 1.023-0.493*(track-0.5); }
vec3 radial(float az) { return vec3(sin(az),0.0,cos(az)); }
vec3 tangentAt(float az) { return vec3(cos(az),0.0,-sin(az)); }
vec3 moonAxis() { return normalize(0.95*radial(meridian())+vec3(0.0,1.0,0.0)); }
vec2 footprintAt(vec3 p) {
    vec3 a = moonAxis();
    return p.xz-p.y*a.xz/a.y;
}
float wallExit(vec3 eye, vec3 ray, float r) {
    float a = max(0.0000001,dot(ray.xz,ray.xz));
    float b = dot(eye.xz,ray.xz);
    return (sqrt(max(0.0,b*b+a*(r*r-dot(eye.xz,eye.xz))))-b)/a;
}

// Both the wall lining and the furniture use the same wrapped bay index.
float chartBay(float bay) {
    float k = bay-16.0*floor(bay/16.0+0.5);
    return 1.0-step(0.5,abs(abs(k)-3.0));
}

vec3 camera() {
    float ang = 0.74*(orbit-0.5);
    return -6.52*radial(-ang)+vec3(0.0,2.29+0.83*(altitude-0.5)+0.051*sin(clockPhase()),0.0);
}

vec3 ahead(vec3 eye) {
    return normalize(vec3(0.0,3.294+0.24*(altitude-0.5),0.0)-eye);
}
vec3 mount(vec3 eye) {
    vec3 facing = normalize(ahead(eye)*vec3(1.0,0.0,1.0));
    vec3 x = normalize(vec3(facing.z,0.0,-facing.x));
    return rigOrigin(eye,x,cross(facing,x),facing,5.6);
}
vec3 rotateMount(vec3 v,vec3 eye) {
    vec3 facing = normalize(ahead(eye)*vec3(1.0,0.0,1.0));
    vec3 x = normalize(vec3(facing.z,0.0,-facing.x));
    return rigDirection(v,x,cross(facing,x),facing);
}


float focalLength() {
    return 0.61+0.077*smoothstep(0.62,1.46,resolution.x/resolution.y);
}

vec3 viewRay(vec2 uv) {
    vec3 forward = ahead(camera());
    vec3 right = normalize(vec3(forward.z,0.0,-forward.x));
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.17);
    return normalize(forward*focalLength()+right*film.x+cross(forward,right)*film.y);
}
float departure() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    shift += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,shift+abs(rigFov()-1.0));
}

float skylightAt(vec3 p) {
    vec2 q = (footprintAt(p)*0.05+vec2(0.5))*vec2(640.0,384.0);
    float shaft = 1.0-smoothstep(0.713,1.561,abs(dot(p,tangentAt(meridian()))));
    float light = 0.0;
    for (int k = 0; k<5; k++) {
        float a = float(k)*2.39996;
        vec2 u = q+vec2(cos(a),sin(a))*sqrt(float(k))*0.87;
        float top = texelFetch(moonTex,clamp(ivec2(u),ivec2(0),ivec2(639,383)),0).r;
        light += smoothstep(-0.126,-0.028,p.y-top);
    }
    return (0.296+0.704*shaft)*0.2*light;
}
vec3 reciprocal(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
vec2 clipSlabs(vec3 o, vec3 d, vec3 ext, vec2 span) {
    vec3 inv = reciprocal(d);
    vec3 a = (-ext-o)*inv;
    vec3 b = (ext-o)*inv;
    vec3 enter = min(a,b);
    vec3 leave = max(a,b);
    return vec2(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

// A finite circular groove leaves its inner rim visible through the bore.
float surface(vec3 o, vec3 d, vec3 size, int kind, float start, float limit) {
    vec2 cut = clipSlabs(o,d,size,vec2(-100.0,100.0));
    if (cut.x>=min(cut.y,limit) || cut.y<=start) { return limit; }
    if (kind==5) {
        vec3 q = vec3((o.x+o.z)*0.707106781,o.y,(o.x-o.z)*0.707106781);
        vec3 v = vec3((d.x+d.z)*0.707106781,d.y,(d.x-d.z)*0.707106781);
        cut = clipSlabs(q,v,size,cut);
    } else if (kind==4) {
        float m = -dot(o,d);
        vec3 delta = o+m*d;
        float disc = sq(size.x)-dot(delta,delta);
        if (disc<0.0) { return limit; }
        cut = vec2(m-sqrt(disc),m+sqrt(disc));
    } else if (kind>=2) {
        float a = max(0.00000001,dot(d.xz,d.xz));
        float m = -dot(o.xz,d.xz)/a;
        vec2 delta = o.xz+m*d.xz;
        float b = dot(delta,delta);
        float disc = sq(size.x)-b;
        if (disc<0.0) { return limit; }
        float span = sqrt(disc/a);
        cut = vec2(max(m-span,cut.x),min(m+span,cut.y));
        if (kind==3) {
            float gap = sq(size.x*0.906)-b;
            if (gap>0.0) {
                float inner = sqrt(gap/a);
                if (cut.x>=m-inner && cut.x<m+inner) { cut.x = m+inner; }
            }
        }
    }
    if (cut.x>start && cut.x<cut.y) { return min(cut.x,limit); }
    return limit;
}
vec2 closest(vec3 eye, vec3 ray, vec2 uv, int row, float start, float limit) {
    vec2 best = vec2(limit,-1.0);
    ivec2 cell = clamp(ivec2(uv*vec2(80.0,48.0)),ivec2(0),ivec2(79,47));
    for (int g = 0; g<8; g++) {
        vec4 bits = texelFetch(binsTex,cell+ivec2(80*g,row),0);
        if (dot(bits,vec4(1.0))<0.5) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint mask = uint(bits[lane]);
            for (int j = 0; j<24; j++) {
                if (mask==0u) { break; }
                uint first = mask & (~mask+1u);
                mask = mask & (mask-1u);
                int i = 96*g+24*lane+int(floatBitsToUint(float(first))>>23u)-127;
                vec4 center = texelFetch(boundsTex,ivec2(0,i),0);
                vec3 rel = eye-center.xyz;
                vec3 box = texelFetch(boundsTex,ivec2(1,i),0).xyz;
                vec2 test = clipSlabs(rel,ray,box,vec2(start,best.x));
                if (test.y<=test.x) { continue; }
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                vec3 d = vec3(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                // The round sleeves of each newel overlap. Intersect their shared
                // cylinder in one basis so equal depths keep the same material.
                if ((i>=216 && i<240) || (i>=360 && i<384)) {
                    o = rel;
                    d = ray;
                }
                float t = surface(o,d,vec3(u.w,v.w,w.w),int(center.w)/10,start,best.x);
                if (t<best.x) { best = vec2(t,float(i)); }
            }
        }
    }
    return best;
}
vec3 lampSite(vec3 p) {
    float a = atan(p.x,p.z+0.00001);
    float az = (floor(a*16.0/TAU)+0.5)*TAU/16.0;
    return 7.093*radial(az)+vec3(0.0,2.274,0.0);
}

vec3 skylight() {
    return normalize(radial(meridian())*0.79+vec3(0.0,0.618,0.0));
}

vec3 lampPower() {
    return vec3(1.0,0.581,0.289)*(0.31+0.74*lamps);
}

vec3 incident(vec3 p, vec3 n) {
    vec3 toLamp = lampSite(p)-p;
    float d = length(toLamp);
    float face = sat(dot(n,toLamp/max(d,0.0001)));
    float indirect = 0.138+0.087*n.y;
    float starlit = 0.49+0.51*dot(n,skylight());
    return vec3(0.29,0.382,0.546)*starlit*(0.51+0.67*starlight)
         + lampPower()*(indirect+(0.254+0.861*face)/(0.36+sq(d)));
}

// The broad copper reflection of the balcony and the slit in the dome
// move across the spun metal with the eye.
vec3 environment(vec3 p, vec3 r, float rough) {
    float strip = dot(r,tangentAt(meridian()));
    float slit = exp(-sq(strip/(0.137+rough*0.71)))*smoothstep(0.03,0.7,r.y);
    float belt = exp(-sq((r.y-0.12+0.115*(p.y-3.0))/(0.038+rough*0.49)));
    float arc = atan(r.x,r.z+0.00001);
    float row = exp(-sq((fract(arc*16.0/TAU)-0.5)/(0.022+rough*0.41)));
    float glint = exp(-sq((r.y+0.194)/(0.041+rough*0.44)));
    vec3 cool = vec3(0.61,0.78,1.0)*(0.026+0.29*sat(r.y)+2.43*slit);
    vec3 amber = lampPower()*(0.076+0.77*belt+row*(0.16+3.27*glint));
    return cool*(0.46+0.69*starlight)+amber;
}

float patina(vec3 p) {
    return 0.61*noise2(p.xy*13.1+p.z*vec2(7.1,4.3))+0.39*noise2(p.yz*57.0+p.x*vec2(29.0,-13.1));
}
vec3 metal(vec3 p, vec3 ray, int i) {
    vec4 c = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    int kind = int(c.w)/10;
    int mat = int(c.w)%10;
    vec3 rel = p-c.xyz;
    vec3 q = vec3(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
    vec3 size = vec3(u.w,v.w,w.w);
    vec3 s = 2.0*step(vec3(0.0),q)-vec3(1.0);
    vec3 gap = size-abs(q);
    float edge = 0.0049;
    if (i>=96 && i<192) { edge = 0.011; }
    vec3 local = s*(vec3(1.0)-smoothstep(vec3(0.0),vec3(edge),gap));
    if (kind==5) {
        float d = size.x-(abs(q.x)+abs(q.z))*0.707106781;
        local += s*vec3(0.70710678,0.0,0.70710678)*(1.0-smoothstep(0.0,edge,d));
    }
    if (kind==4) { local = q; }
    if (kind==2 || kind==3) {
        float radius = length(q.xz);
        float shell = size.x-radius;
        float side = 1.0;
        if (kind==3 && radius<0.953*size.x) {
            side = -1.0;
            shell = radius-0.906*size.x;
        }
        float ring = side*(1.0-smoothstep(0.0002,edge,shell))/max(radius,0.00001);
        local = vec3(q.x*ring,local.y,q.z*ring);
    }
    vec3 n = normalize(u.xyz*local.x+v.xyz*local.y+w.xyz*local.z-ray*0.000001);
    vec3 paint = vec3(0.047,0.036,0.031);
    float rough = 0.412;
    float tarnish = patina(q+vec3(0.119*float(i)));
    float grain = noise2(q.xz*311.0+q.y*vec2(263.0,-573.0));
    float line = 0.5+0.5*sin(q.y*554.0);
    float scale = 0.031;
    if (mat==4) {
        float diffuse = sat(-dot(ray,n));
        return (0.74+1.17*diffuse+0.19*grain)*vec3(1.87,1.43,0.79)*(0.29+1.36*lamps);
    }
    if (mat==2) {
        paint = mix(vec3(0.166,0.089,0.049),vec3(0.51,0.289,0.144),sat(0.23+0.73*brass+0.41*(tarnish-0.5)));
        rough = 0.092+0.149*tarnish;
        scale = 0.209+0.24*brass;
    }
    if (mat==3) {
        paint = vec3(0.071,0.067,0.069);
        rough = 0.094+0.11*tarnish;
        scale = 0.146;
    }
    if (mat==5) { paint = vec3(0.12,0.048,0.025)*(0.62+0.59*line); scale = 0.009; }
    if (mat==6) {
        float ink = step(0.73,fract(q.z*69.0))*step(abs(q.x),0.118)*step(abs(q.z),0.149);
        paint = vec3(0.627,0.506,0.331)*(1.0-ink*0.48);
        scale = 0.021;
    }
    float ao = smoothstep(0.0,0.321,p.y)*0.39+0.61;
    if (i>=96 && i<120) {
        vec2 panel = vec2(min(abs(q.x),abs(q.z)),wrapMod(p.y-0.49,1.431));
        float bevel = min(0.273-panel.x,min(panel.y-0.161,1.273-panel.y));
        paint *= (0.62+0.61*smoothstep(-0.013,0.017,bevel))*(0.79+0.21*step(0.0,bevel));
        paint += vec3(0.161,0.079,0.039)*exp(-sq(bevel*63.0));
        scale *= 0.37;
    }
    if (i>=192 && i<480) { paint *= 0.61; scale *= 0.61; }
    vec3 r = reflect(ray,n);
    float fres = pow(1.0-sat(-dot(n,ray)),4.0);
    vec3 env = environment(p,r,rough);
    if (mat==2) { env *= vec3(0.83,0.43,0.196); }
    float specWeight = scale+fres*min(0.124,scale*0.63);
    vec3 spec = env*specWeight*(0.48+0.59*tarnish+0.12*line);
    vec3 diffuse = incident(p,n)*paint*(0.59+0.83*tarnish);
    if (i>=576) { spec *= 0.196; }
    if (i<96 && mat==3) {
        float stripe = pow(sat(dot(n,normalize(vec3(0.09,0.721,-0.631)))),12.0);
        spec += vec3(0.171,0.197,0.236)*stripe*(0.31+0.69*tarnish);
    }
    if (i>=96 && i<192) {
        vec3 lampFill = vec3(0.031,0.021,0.013)*(0.42+0.86*tarnish);
        diffuse += lampFill*sat(-n.z+0.16);
    }
    if (i>=192 && i<480) {
        spec *= 0.53;
        float s = dot(n,normalize(vec3(0.21,0.63,-0.73)));
        diffuse += vec3(0.029,0.031,0.034)*sat(s)*(0.61+0.64*tarnish);
        float rim = pow(1.0-sat(-dot(n,ray)),2.0);
        spec += vec3(0.083,0.092,0.109)*rim*sat(n.y+0.37);
        if (kind==2 && size.x<0.04) {
            spec += vec3(0.137,0.083,0.048)*sat(0.54+0.46*n.y)*pow(sat(-n.z),6.0);
        }
    }
    if (mat==5) {
        return diffuse*0.826+spec*0.243+paint*(0.053+0.091*sat(n.y))+vec3(0.046,0.036,0.021)*fres;
    }
    if (mat==7) {
        return (0.43+0.47*grain+0.27*tarnish)*incident(p,n)*vec3(0.161,0.141,0.107);
    }
    return (diffuse+spec)*ao*(0.777+0.37*grain);
}
float fbm4Clean(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

vec3 skyChart(vec3 sky,float az,float el,float t,float sBoost) {
    vec2 gUV = turn(vec2(az - 0.491, el - 0.42), -0.36);

    float band = exp(-sq((gUV.x + 0.10 * sin(gUV.y * 2.8)) * 4.1));
    float c1 = fbm4Clean(gUV * vec2(5.4, 3.8) + vec2(1.9, -0.6));
    float c2 = fbm4Clean(gUV * vec2(13.5, 9.2) + vec2(c1 * 1.9, -c1 * 1.3));
    float rift = smoothstep(0.30, 0.70, c2) * exp(-sq(gUV.x * 7.6));

    float coreMask = exp(-dot(vec2(gUV.x * 3.1, (gUV.y + 0.14) * 2.5), vec2(gUV.x * 3.1, (gUV.y + 0.14) * 2.5)));
    vec3 dustCol = mix(vec3(0.043, 0.157, 0.418), vec3(0.311, 0.191, 0.129), sat(coreMask * 1.18 + smoothstep(0.46, 0.84, c1) * 0.45));
    sky += dustCol * band * (0.23 + 0.74 * c1) * (1.0 - 0.97 * rift) * sBoost * 0.239;
    sky += vec3(0.42, 0.30, 0.24) * coreMask * (0.42 + 0.68 * c1) * (1.0 - 0.58 * rift) * 0.022 * sBoost;

    vec2 s1 = vec2(az * 56.0, el * 56.0);
    vec2 i1 = floor(s1);
    vec2 f1 = fract(s1) - vec2(0.5);
    float h1 = hashCell(ivec2(i1));
    if (h1 > 0.72) {
        vec2 j1 = (vec2(hashCell(ivec2(i1 + vec2(3.7))), hashCell(ivec2(i1 + vec2(9.2)))) - vec2(0.5)) * 0.68;
        float tw = 0.80 + 0.20 * sin(t * 2.0 + h1 * 47.0);
        float st = exp(-dot(f1 - j1, f1 - j1) * 175.0) * smoothstep(0.81, 0.998, h1) * tw;
        vec3 stCol = mix(vec3(0.76, 0.90, 1.24), vec3(1.24, 0.98, 0.74), fract(h1 * 19.0));
        sky += stCol * st * 1.52 * sBoost;
    }

    vec2 s2 = vec2(az * 132.0, el * 132.0);
    vec2 i2 = floor(s2);
    vec2 f2 = fract(s2) - vec2(0.5);
    float h2 = hashCell(ivec2(i2 + vec2(41.0, 17.0)));
    if (h2 > 0.68) {
        vec2 j2 = (vec2(hashCell(ivec2(i2 + vec2(5.1))), hashCell(ivec2(i2 + vec2(12.8)))) - vec2(0.5)) * 0.64;
        float st2 = exp(-dot(f2 - j2, f2 - j2) * 155.0) * smoothstep(0.68, 0.99, h2) * (0.38 + 1.05 * band);
        sky += vec3(0.86, 0.92, 1.12) * st2 * 0.81 * sBoost;
    }
    vec2 fine = vec2(az,el)*271.0;
    float h = hashCell(ivec2(floor(fine)));
    vec2 point = fract(fine)-vec2(0.5);
    float star = smoothstep(0.819,0.986,h)*exp(-dot(point,point)*36.0);
    return sky*(0.71+0.44*noise2(fine*0.571))+vec3(0.19,0.27,0.43)*star*(band+0.16)*sBoost;
}
vec3 galaxy(vec3 rd, float t) {
    float sBoost = 0.42 + 1.18 * sat(starlight);
    float elev = sat(rd.y);
    vec3 sky = mix(vec3(0.002, 0.004, 0.013), vec3(0.002, 0.007, 0.017), pow(elev, 0.72));

    float az = atan(rd.x, max(rd.z, 0.001));
    float el = asin(clamp(rd.y, -1.0, 1.0));
    float amount = departure();
    if (amount==0.0) { return skyChart(sky,az,el,t,sBoost); }
    vec3 source = sky;
    if (amount<1.0) { source = skyChart(sky,az,el,t,sBoost); }
    float longitude = 0.0;
    float radius = length(rd.xz);
    if (radius>0.00001) { longitude = atan(rd.x,rd.z); }
    float cap = smoothstep(0.85,1.05,el);
    vec3 low = sky;
    if (cap<1.0) {
        low = skyChart(sky,longitude,el,t,sBoost);
        if (abs(longitude)>PI-0.03) {
            vec3 other = skyChart(sky,longitude-sign(longitude)*TAU,el,t,sBoost);
            low = mix(low,other,0.5*smoothstep(PI-0.03,PI,abs(longitude)));
        }
    }
    if (cap>0.0) {
        vec2 pole = rd.xz*((0.5*PI-el)/max(0.00001,radius));
        low = mix(low,skyChart(sky,pole.x,1.45-pole.y,t,sBoost),cap);
    }
    return mix(source,low,amount);
}

// The slit and the clockwork drive rotate with the polar mount.
// Trace the lattice at the inside and outside radius of each rib.
vec4 roof(vec3 eye, vec3 ray) {
    vec3 center = vec3(0.0,4.759,0.0);
    vec3 rel = eye-center;
    vec3 side = tangentAt(meridian());
    float b = dot(rel,ray);
    float c = dot(rel,rel);
    float t = -b+sqrt(max(0.0,b*b-c+64.0));
    float radius = 8.0;
    vec3 p = rel+ray*t;
    float az = 0.0;
    float lat = 0.0;
    float rib = 0.0;
    float seam = 0.0;
    float slit = 0.0;
    float flange = 0.0;
    for (int j = 0; j<3; j++) {
        radius = 7.727+0.137*float(j);
        t = -b+sqrt(max(0.0,b*b-c+radius*radius));
        p = rel+ray*t;
        slit = abs(dot(side,p))-1.403;
        az = atan(p.x,p.z+0.00001)-meridian();
        lat = asin(clamp(p.y/radius,-1.0,1.0));
        float pitch = max(0.061,length(p.xz))*TAU/32.0;
        float x = (fract(az*32.0/TAU+0.5)-0.5)*pitch;
        float z = lat*radius;
        float diagonal = abs(abs(fract(z/0.493)-0.5)*0.381-abs(x));
        rib = abs(x);
        seam = abs(fract(z/1.492)-0.5)*1.492;
        if (slit>=0.0 && slit<0.194) { flange = 1.0; break; }
        if (slit<0.0) { continue; }
        if (j==0 && (rib<0.036 || (diagonal<0.021 && abs(x)<0.18 && abs(wrapMod(az+PI/8.0,PI/4.0)-PI/8.0)<0.07))) { break; }
        if (j==1 && (rib<0.078 || seam<0.037)) { break; }
    }
    if (slit<0.0) { return vec4(galaxy(ray,clockPhase()),41.0); }
    vec3 n = -p/radius;
    vec2 uv = vec2(az*11.0,lat*19.0);
    float stain = fbm(uv+vec2(3.17,0.63));
    float oxide = noise2(uv*41.0);
    float longitude = az+meridian();
    if (abs(longitude)>PI-0.2) {
        vec2 across = uv-vec2(sign(longitude)*TAU*11.0,0.0);
        float join = 0.5*departure()*smoothstep(PI-0.2,PI,abs(longitude));
        stain = mix(stain,fbm(across+vec2(3.17,0.63)),join);
        oxide = mix(oxide,noise2(across*41.0),join);
    }
    float wear = 0.28+0.92*stain+0.37*oxide;
    float lower = exp(-abs(p.y)*0.81);
    float lamplight = exp(-abs(p.y)*0.54)*pow(sat(0.5-0.5*cos((az+meridian())*16.0)),6.0);
    float windowLight = 0.462+0.91*exp(-slit*0.671)+0.111*cos(az*3.0);
    vec3 diffuse = vec3(0.113,0.091,0.071)*wear;
    vec3 light = vec3(0.547,0.603,0.694)*starlight*windowLight+lampPower()*(0.12+0.36*lower+0.61*lamplight);
    float ao = (0.27+0.73*smoothstep(0.021,0.26,rib))*(0.61+0.39*smoothstep(0.0,0.12,seam));
    vec3 color = light*diffuse*ao*(0.67+0.61*stain);
    float bolt = length(vec2(rib,wrapMod(lat*radius+0.107,0.214)-0.107));
    if (radius<7.99) {
        color = vec3(0.037,0.029,0.031)*wear*light;
        color += vec3(0.047,0.052,0.058)*(1.0-smoothstep(0.011,0.026,bolt));
        color += vec3(0.033,0.031,0.028)*exp(-sq((rib-0.034)*133.0));
    }
    if (flange>0.5) {
        float stud = length(vec2(slit-0.117,wrapMod(lat*radius+0.135,0.27)-0.135));
        float rail = min(abs(slit-0.02),abs(slit-0.171));
        color = vec3(0.21,0.236,0.287)*(0.21+0.53*wear)*(0.39+0.61*starlight);
        color += vec3(0.41,0.55,0.831)*exp(-sq(116.0*rail));
        color *= 0.13+0.87*smoothstep(0.024,0.043,stud);
    }
    return vec4(color,t);
}
// The back of each alcove carries a celestial map or timber bookshelves.
vec3 library(vec3 p, float x, float bay) {
    float y = p.y;
    vec2 uv = vec2(x,y);
    float picture = chartBay(bay);
    float varnish = noise2(uv*vec2(73.0,4.0))+0.54*noise2(uv*vec2(147.0,1.74));
    vec3 oak = vec3(0.238,0.093,0.039)*(0.44+0.61*varnish);
    vec3 color = vec3(0.022,0.021,0.026);
    if (y<1.098) {
        float field = abs(wrapMod(x+0.294,0.588)-0.294);
        float raised = min(0.219-field,0.334-abs(y-0.571));
        float knob = length(vec2(field-0.164,y-0.81));
        color = oak*(0.431+0.371*smoothstep(-0.083,-0.053,raised));
        color += vec3(0.227,0.099,0.054)*exp(-sq(raised*57.0));
        color *= 1.0-0.793*exp(-sq((raised+0.025)*81.0));
        color += vec3(0.611,0.388,0.184)*(1.0-smoothstep(0.014,0.026,knob));
        if (y<0.134 || y>1.027) { color = oak*1.13; }
    } else if (y<2.591 && picture<0.5) {
        vec2 wood = vec2(x/0.621,(y-1.09)/0.368);
        vec2 seam = abs(fract(wood)-vec2(0.5));
        float u = x*14.47+0.49*floor(wood.y);
        float key = hashCell(ivec2(vec2(floor(u),floor(wood.y))+vec2(bay)));
        float r = hashCell(ivec2(vec2(floor(u)+bay*17.0,floor(wood.y))));
        float h = fract(wood.y);
        float edge = fract(u);
        if (r>0.274 && h<0.41+0.469*r && edge>0.12) {
            vec3 leather = mix(vec3(0.049,0.116,0.082),vec3(0.337,0.116,0.041),key);
            if (key<0.174) { leather = vec3(0.038,0.061,0.137); }
            if (key>0.812) { leather = vec3(0.249,0.034,0.033); }
            color = 0.43*leather*(0.431+0.94*r)*(0.56+0.48*sin(edge*PI));
            color += vec3(0.22,0.146,0.066)*(1.0-smoothstep(0.011,0.041,abs(h-0.219)));
        }
        if (seam.x>0.456 || seam.y>0.437) { color = oak; }
        if (seam.x>0.486 || seam.y>0.486) { color *= 1.151; }
    } else if (picture>0.5) {
        vec2 q = uv-vec2(0.0,1.941);
        float frame = max(abs(q.x)-0.812,abs(q.y)-0.536);
        if (frame<0.0) {
            float globe = length(vec2(abs(q.x)-0.362,q.y));
            float dial = min(abs(globe-0.33),abs(globe-0.289));
            vec2 arcs = abs(fract(q*vec2(8.5,7.5)+vec2(0.61*q.y*q.y,0.07*q.x))-vec2(0.5));
            float marks = max(exp(-sq(dial*133.0)),smoothstep(0.48,0.493,max(arcs.x,arcs.y)));
            color = mix(vec3(0.39,0.28,0.156),vec3(0.019,0.038,0.047),step(2.0,wrapMod(bay,4.0)));
            vec3 ink = mix(vec3(0.084,0.061,0.039),vec3(0.251,0.197,0.093),step(2.0,wrapMod(bay,4.0)));
            color = mix(color,ink,0.61*marks);
            color *= 0.59+0.76*fbm(uv*11.0);
        }
        if (abs(frame)<0.063) { color = vec3(0.451,0.237,0.081)*(0.413+0.614*cos(frame*107.0)); }
    }
    if (y>=2.57) {
        vec2 center = uv-vec2(0.0,2.997);
        float gear = abs(length(center)-0.269);
        float star = abs(sin(atan(center.x,center.y+0.00001)*4.0))*length(center);
        if (gear<0.018 || (star<0.036 && length(center)<0.356)) { color = vec3(0.089,0.054,0.021); }
    }
    return color;
}

// Concentric courses of carved stone are cut by vaults in each bay.
vec4 arcade(vec3 eye, vec3 ray) {
    float d = 0.0;
    float arch = 0.0;
    float bay = 0.0;
    float x = 0.0;
    float r = 0.0;
    vec3 p = vec3(0.0);
    for (int j = 0; j<=6; j++) {
        r = 7.467+float(j)*0.093;
        if (j==6) { r = 8.27; }
        d = wallExit(eye,ray,r);
        p = eye+d*ray;
        float u = atan(p.x,p.z)*16.0/TAU;
        bay = floor(u+0.5);
        x = (u-bay)*r*TAU/16.0;
        if (bay==8.0) { bay = -8.0; }
        arch = length(vec2(x,max(0.0,p.y-2.392)));
        if (arch>1.158+0.132*exp(-sq((float(j)-0.15)*0.81))) { break; }
        if (p.y<1.096 && j==3) { break; }
    }
    vec3 n = -normalize(vec3(p.x,0.0,p.z));
    float oxide = patina(p);
    float rise = abs(p.y-2.412);
    vec3 light = incident(p,n);
    vec3 stone = vec3(0.296,0.251,0.201)*(0.53+0.74*oxide+0.37*noise2(p.xz*1.19+vec2(p.y)));
    float cover = sat(2.31*(4.162-p.y))*sat(3.7*p.y);
    vec3 base = stone*(0.31+0.69*cover);
    if (r>8.0 || (r>7.69 && p.y<1.096 && arch<1.158)) {
        base = library(p,x,bay)*(0.72+0.38*oxide);
        light *= 0.441+0.41*exp(-sq((p.y-1.41)*1.38));
        if (p.y>1.12) { light += lampPower()*(0.263+0.947*exp(-sq((p.y-2.32)*3.72)-sq(x*1.53))); }
    } else {
        float joint = abs(wrapMod(p.y,0.531)-0.261);
        if (p.y>2.39) { joint = abs(wrapMod(atan(x,p.y-2.388),0.19634954)-0.09817); }
        base *= 0.421+0.579*smoothstep(0.0,0.008,joint);
        float ring = min(abs(arch-1.189),abs(arch-1.311));
        base *= 0.73+0.33*smoothstep(0.0,0.061,ring)+0.39*exp(-sq((ring-0.029)*82.0));
        if (rise<0.126 || p.y<0.214) {
            base *= 0.71+0.36*cos(3.0+63.0*rise);
        }
        if (arch>1.324 && p.y>2.64) {
            vec2 corner = vec2(abs(x)-1.302,p.y-3.761);
            float scroll = abs(length(corner)-0.129);
            base *= 0.21+0.08*exp(-sq(scroll*39.0));
        }
        if (r>7.61) { base *= 0.56; }
    }
    vec3 lamp = lampSite(p);
    float edge = length(p-lamp);
    vec3 color = base*light*(0.68+0.34*oxide);
    color += lampPower()*0.318*exp(-sq(edge*1.94));
    return vec4(color,d);
}
vec4 gallery(vec3 eye, vec3 ray) {
    float d = wallExit(eye,ray,6.724);
    vec3 p = eye+d*ray;
    float a = atan(p.x,p.z);
    vec3 n = -normalize(vec3(p.x,0.0,p.z));
    float x = abs(wrapMod(a*256.0/TAU+0.5,1.0)-0.5)*0.164;
    float post = abs(wrapMod(a*32.0/TAU+0.5,1.0)-0.5);
    float h = p.y-4.33;
    float y = abs(h-0.487);
    float landing = abs(abs(a)-0.582);
    float thickness = 0.009+0.013*exp(-sq((y-0.264)*53.0))+0.021*exp(-sq(post*27.0));
    if (h>=-0.248 && h<=1.031 && (landing>0.132 || h<0.0)) {
        float band = min(abs(h-0.881),abs(h-0.113));
        if (x<thickness || band<0.021 || h>0.964 || h<0.021) {
            float bright = step(0.964,h);
            float gleam = exp(-sq((x-0.007)*137.0));
            vec3 color = vec3(0.008,0.008,0.011)+vec3(0.084,0.084,0.091)*gleam;
            if (h<0.0) { color = vec3(0.021,0.019,0.019)*(0.796+0.58*patina(p)+0.36*cos(82.0*h)); }
            color += vec3(0.046,0.039,0.029)*bright;
            color *= 0.81+0.67*patina(p);
            return vec4(color,d);
        }
    }
    if (p.y<4.082 && ray.y>0.0) {
        float underside = (4.082-eye.y)/ray.y;
        vec3 q = eye+ray*underside;
        float r = length(q.xz);
        float az = atan(q.x,q.z);
        if (r>6.724 && r<7.95 && abs(abs(az)-0.582)>0.129) {
            float b = fract(az*32.0/TAU+0.5);
            vec3 timber = vec3(0.072,0.032,0.013)*(0.34+0.79*noise2(vec2(az*74.0,r*3.21)));
            timber *= 0.19+0.81*smoothstep(0.063,0.073,abs(b-0.5));
            timber *= (vec3(0.191,0.146,0.129)+incident(q,vec3(0.0,-1.0,0.0)))*(1.0-0.57*smoothstep(6.71,7.91,r));
            return vec4(timber,underside);
        }
    }
    float wall = wallExit(eye,ray,7.485);
    vec3 q = eye+ray*wall;
    if (q.y<4.087) { return arcade(eye,ray); }
    if (q.y<4.972) {
        float phi = atan(q.x,q.z);
        float s = abs(fract(phi*16.0/TAU)-0.5);
        float spot = exp(-sq(s*9.8)-sq((q.y-4.813)*3.79));
        vec3 base = vec3(0.112,0.098,0.091)*(0.73+0.68*patina(q)+0.31*cos(46.0*q.y));
        return vec4(base+lampPower()*spot*0.208,wall);
    }
    return roof(eye,ray);
}
// Fold the primary at the polished plane only after all foreground
// intersections. Share the same shading path and geometry on either side.
// Intersect the wall cylinder and the upper dome before tracing the interior.
float roomEntry(vec3 eye,vec3 ray) {
    float h = 4.972;
    vec3 rel = eye-vec3(0.0,4.759,0.0);
    float dome = 7.72*7.72;
    float ring = 7.45*7.45;
    if (eye.y>=0.0 && eye.y<=h && dot(eye.xz,eye.xz)<=ring) { return 0.0; }
    if (eye.y>=h && dot(rel,rel)<=dome) { return 0.0; }
    float best = 1e5;
    float b = dot(rel,ray);
    float delta = b*b-dot(rel,rel)+dome;
    if (delta>0.0) {
        float nearSphere = -b-sqrt(delta);
        if (nearSphere>=0.0 && eye.y+nearSphere*ray.y>=h) { best = nearSphere; }
    }
    float a = dot(ray.xz,ray.xz);
    b = dot(eye.xz,ray.xz);
    delta = b*b+a*(ring-dot(eye.xz,eye.xz));
    if (a>0.00000001 && delta>0.0) {
        float nearWall = (-b-sqrt(delta))/a;
        float y = eye.y+nearWall*ray.y;
        if (nearWall>=0.0 && y>=0.0 && y<=h) { best = min(best,nearWall); }
    }
    if (ray.y>0.000001) {
        if (eye.y<0.0) {
            float bottom = -eye.y/ray.y;
            vec2 q = eye.xz+bottom*ray.xz;
            if (dot(q,q)<ring) { best = min(best,bottom); }
        }
        if (eye.y<h) {
            float lip = (h-eye.y)/ray.y;
            vec3 q = rel+lip*ray;
            if (dot(q,q)<=dome) { best = min(best,lip); }
        }
    }
    return best+0.0001;
}
float walkDepth(vec3 eye,vec3 ray) {
    if (eye.y<=4.33 || ray.y>=-0.000001) { return 100.0; }
    float d = (4.33-eye.y)/ray.y;
    vec2 p = eye.xz+d*ray.xz;
    float r = length(p);
    if (r<6.724 || r>7.485 || abs(abs(atan(p.x,p.y))-0.582)<0.129) { return 100.0; }
    return d;
}
vec4 upperWalk(vec3 q,float d) {
    float a = atan(q.x,q.z);
    float r = length(q.xz);
    vec2 grain = vec2(fract(a/TAU)*256.0,r*3.21);
    float plank = abs(fract(a*128.0/TAU+0.5)-0.5);
    vec3 timber = vec3(0.121,0.062,0.029)*(0.54+0.79*noise2(grain));
    timber *= (0.33+0.67*smoothstep(0.011,0.049,plank))*(1.0-0.61*smoothstep(6.97,7.48,r));
    return vec4(timber*(vec3(0.37,0.32,0.29)+incident(q,vec3(0.0,1.0,0.0))),d);
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    if (rigChanged()) {
        ray = rotateMount(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),eye);
        eye = mount(eye);
    }
    float entry = 0.0;
    if (rigChanged()) {
        entry = roomEntry(eye,ray);
        if (entry>50000.0) { return vec4(0.0); }
        eye += ray*entry;
    }
    float deck = walkDepth(eye,ray);
    float floorT = eye.y/max(0.00001,-ray.y);
    float limit = 43.0;
    if (ray.y<0.0 && floorT<wallExit(eye,ray,7.45)) { limit = floorT; }
    limit = min(deck,limit);
    vec2 hit = closest(eye,ray,uv,0,0.0,limit);
    bool mirrored = hit.y<0.0 && limit<31.0 && limit<deck;
    if (mirrored) {
        eye.y = -eye.y;
        ray.y = -ray.y;
        hit = closest(eye,ray,uv,48,limit,43.0);
    }
    vec3 p = eye+ray*hit.x;
    vec4 front = vec4(0.0,0.0,0.0,100.0);
    if (hit.y<0.0 || length(p.xz)>6.713) { front = gallery(eye,ray); }
    if (!mirrored && deck<front.w) { front = upperWalk(eye+ray*deck,deck); }
    if (hit.y>=0.0 && hit.x<front.w+0.001) {
        front = vec4(metal(p,ray,int(hit.y)),hit.x);
    }
    vec3 col = front.rgb;
    if (front.w<32.0) {
        vec3 point = eye+ray*front.w;
        float moon = skylightAt(point);
        float center = 1.0-smoothstep(1.731,3.91,length(point.xz));
        col *= vec3(0.823,0.836,0.864)+(0.263+0.41*center)*moon*vec3(0.73,0.851,1.0);
    }
    if (mirrored) { return vec4(col,-(limit+entry)); }
    return vec4(max(col,vec3(0.0)),front.w+entry);
}

void main() { fragColor = draw(v_texCoord); }
