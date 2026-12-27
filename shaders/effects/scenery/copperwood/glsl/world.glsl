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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float spread;
uniform float twist;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
uniform highp sampler2D solarTex;
uniform highp sampler2D landTex;
uniform highp sampler2D binsTex;
in vec2 v_texCoord;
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
    for (int i = 0; i < 6; i++) {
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

vec3 authoredEye() {
    float phase = 6.28318530718*fract(time);
    return vec3(0.28*sin(phase)+0.69*(travel-0.5),1.07+0.53*altitude,1.11*(approach-0.5));
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.2);
    vec3 delta = pos-origin;
    // Pass outside the flared trunk on a left orbit. Forward tracks
    // thread the opening between its long root and the low bough.
    float west = smoothstep(-0.63,0.63,-delta.x-0.53*delta.z+1.24*smoothstep(2.05,3.74,-delta.x));
    float lane = 1.0-smoothstep(0.45,2.35,abs(delta.x));
    float turnIn = smoothstep(0.4,1.5,length(delta.xz));
    float bend = smoothstep(0.25,2.94,pos.z)*(1.0-smoothstep(4.78+1.28*lane,7.45+1.24*lane,pos.z));
    bend *= turnIn*(1.0-smoothstep(4.0,10.0,pos.y));
    pos.x += bend*mix(max(0.0,1.16-0.78*origin.x-0.88*delta.x),-2.71,west);
    pos.z -= 0.84*bend*west;
    float bough = (1.0-smoothstep(0.72,3.74,abs(pos.z-4.1)))*(1.0-smoothstep(0.91,3.01,abs(pos.x-0.74)));
    pos.y -= 0.66*max(0.0,delta.y)*bough*turnIn*(1.0-smoothstep(4.52,7.18,pos.y));

    // Ease up from the moss to the higher banks and exposed roots.
    float bank = 0.61+1.27*smoothstep(0.5,3.1,length(pos.xz));
    float root = 0.47*(1.0-smoothstep(0.8,2.87,length(pos.xz-vec2(-2.77,2.7))));
    float lift = max(0.0,bank+root-pos.y);
    pos.y += lift*lift/(0.16+lift);
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.021*sin(phase));
    vec2 yz = turn(vec2(film.y,0.84),-(0.202+0.052*spread));
    vec2 xz = turn(vec2(film.x,yz.y),0.079*sin(phase)-0.011*cos(2.0*phase));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    vec3 ray = rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    // Swing the whole image plane toward the original point of aim
    // as the eye rises and turns. Keep the authored roll and lens.
    vec3 direct = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.2);
    vec3 forward = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    vec3 aim = direct-camera();
    aim += forward*max(4.2,1.0-dot(aim,forward));
    aim = normalize(aim);
    vec3 axis = cross(forward,aim);
    vec3 swing = cross(axis,ray);
    return ray+swing+cross(axis,swing)/(1.0+dot(forward,aim));
}
// A split outer lip and a narrow petiole share one curved sheet.
float lip(float ang, float key) {
    float scallop = 0.051*sin(ang*13.0+key*6.2831853)+0.031*cos(ang*25.0);
    return 1.72+scallop-0.27*exp(-ang*ang*36.0);
}
bool bladeAt(vec2 p, float key) {
    if (p.y<0.0 || p.y>1.81 || abs(p.x)>1.55) { return false; }
    if (abs(p.x)<0.027 && p.y<0.45) { return true; }
    if (key>=2.0) {
        float width = 0.35*sin(max(0.0,p.y-0.11)*1.86);
        return abs(p.x-0.13*sin(p.y*2.27))<width;
    }
    float curve = 1.71*(p.y-0.21)+0.17*sin((p.y-0.21)*4.51);
    if (abs(p.x)>curve || abs(p.x)>1.41-0.92*(p.y-0.87)*(p.y-0.87)) { return false; }
    float ang = atan(p.x,max(p.y,0.0001));
    float r = dot(p,p);
    if (r<1.66) { return true; }
    float edge = lip(ang,key);
    return r<=edge*edge;
}
float fan(vec3 orig, vec3 d, float key, float nearT) {
    vec3 o = orig+vec3(0.0,1.0,0.0);
    float a = 0.19*d.x*d.x-0.17*d.y*d.y;
    float b = 0.38*d.x*o.x+(0.19-0.34*o.y)*d.y-d.z;
    float c = 0.19*o.x*o.x+o.y*(0.19-0.17*o.y)-o.z;
    float disc = b*b-4.0*a*c;
    if (disc<=0.0) { return 10000.0; }
    float q = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
    float t0 = q/max(1e-9,abs(a))*sign(a);
    float t1 = c/q;
    float best = 10000.0;
    if (abs(a)>1e-9 && t0>nearT && abs(t0)<2.1 && bladeAt(o.xy+t0*d.xy,key)) { best=t0; }
    if (t1>nearT && t1<best && abs(t1)<2.1 && bladeAt(o.xy+t1*d.xy,key)) { best=t1; }
    return best;
}
// A cap contributes only the part beyond the taper's tangent circle.
float capAt(vec3 o, vec3 d, float r, float k, float side, float nearT) {
    float along = dot(o,d);
    vec3 perp = o-d*along;
    float disc = r*r-dot(perp,perp);
    if (disc<0.0) { return 1000.0; }
    float root = sqrt(disc);
    float entry = -along-root;
    if (entry>nearT && side*(o.y+entry*d.y+k*r)>=-0.000002) { return entry; }
    float leave = -along+root;
    if (leave>nearT && side*(o.y+leave*d.y+k*r)>=-0.000002) { return leave; }
    return 1000.0;
}
// Envelope of a ball whose radius varies continuously along the axis.
float timber(vec3 o, vec3 d, float ra, float rb, float h, float nearT) {
    float k = (rb-ra)/(2.0*h);
    float r = 0.5*(ra+rb);
    float m = 1.0-k*k;
    float a = m-d.y*d.y;
    float b = m*dot(o.xz,d.xz)-(r+k*o.y)*k*d.y;
    float c = m*dot(o.xz,o.xz)-(r+k*o.y)*(r+k*o.y);
    float disc = b*b-a*c;
    float best = 1000.0;
    if (disc>=0.0 && abs(a)>1e-8) {
        float root = sqrt(disc);
        float entry = (-b-root)/a;
        float leave = (-b+root)/a;
        // Near a generator the small root loses precision by cancellation.
        if (abs(a)<0.001) {
            if (b<0.0) { entry = c/(-b+root); }
            if (b>0.0) { leave = c/(-b-root); }
        }
        if (entry>nearT && abs(o.y+entry*d.y+k*r)<m*h) { return entry; }
        if (leave>nearT && abs(o.y+leave*d.y+k*r)<m*h) { best = leave; }
    } else if (abs(a)<=1e-8 && abs(b)>1e-9) {
        float t = -0.5*c/b;
        if (t>nearT && abs(o.y+t*d.y+k*r)<m*h) { best = t; }
    }
    float bottom = capAt(o+vec3(0.0,h,0.0),d,ra,k,-1.0,nearT);
    float top = capAt(o-vec3(0.0,h,0.0),d,rb,k,1.0,nearT);
    return min(best,min(bottom,top));
}
vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(1e-9));
    vec2 dir = ray.xy/(abs(ray.xy)+vec2(max(abs(ray.z),0.00001)));
    ivec2 tile = ivec2(clamp((dir+vec2(1.0))*vec2(48.0,36.0),vec2(0.0),vec2(95.0,71.0)));
    if (ray.z<0.0) { tile.x += 96; }
    for (int bank = 0; bank < 2; bank++) {
        vec4 words = texelFetch(binsTex,tile,0);
        if (abs(ray.z)<=0.00001) { words = vec4(131071.0); }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 17; j++) {
                if (bits==0u) { break; }
                int g = bank*68+lane*17+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
                vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
                vec3 t0g = (lo.xyz-eye)*inv;
                vec3 t1g = (hi.xyz-eye)*inv;
                vec3 entry = min(t0g,t1g);
                vec3 exitT = max(t0g,t1g);
                float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
                if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
                for (int i = int(lo.w); i < int(hi.w); i++) {
                    vec4 center = texelFetch(poseTex,ivec2(0,i),0);
                    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                    vec3 off = eye-center.xyz;
                    float proj = -dot(off,ray);
                    vec3 rel = off+proj*ray;
                    float r0 = 2.05*v.w;
                    if (center.w<1.0) { r0=v.w+texelFetch(poseTex,ivec2(1,i),0).w; }
                    if (dot(rel,rel)>r0*r0 || proj-r0>=best.x || proj+r0<=0.0) { continue; }
                    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                    vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                    vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                    // The local ray starts at the closest approach to the object center.
                    // Clip each candidate at the eye before choosing between crossings.
                    float hit = proj;
                    if (center.w>=1.0) {
                        hit += u.w*fan(o/u.w,d,center.w,-proj/u.w);
                    } else {
                        hit += timber(o,d,u.w,w.w,v.w,-proj);
                    }
                    if (hit>0.0 && hit<best.x) { best=vec3(hit,float(i),0.0); }
                }
            }
        }
        tile.y += 72;
    }
    return best;
}
vec3 sun() { return normalize(vec3(0.61,0.578,1.0)); }
float groveView() {
    float delta = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float heading = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,0.61,max(delta,max(heading,abs(rigFov()-1.0))));
}

float shadowAt(vec3 p, bool wide) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.069+vec2(354.5,171.5);
    if (wide) { xy = (p.xy-p.z*sun().xy/sun().z)/0.181+vec2(255.5,132.5); }
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec4 a = texelFetch(solarTex,base,0);
    vec4 b = texelFetch(solarTex,base+ivec2(1,0),0);
    vec4 c = texelFetch(solarTex,base+ivec2(0,1),0);
    vec4 d = texelFetch(solarTex,base+ivec2(1,1),0);
    vec4 z = vec4(a.x,b.x,c.x,d.x);
    vec4 leaf = vec4(a.y,b.y,c.y,d.y);
    if (wide) {
        z = vec4(a.z,b.z,c.z,d.z);
        leaf = vec4(a.w,b.w,c.w,d.w);
    }
    vec4 amount = smoothstep(vec4(-0.32),vec4(0.58),vec4(p.z)-z+vec4(0.29))*(vec4(1.0)-leaf);
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}


float groveBlend(vec3 p) {
    float reach = max(smoothstep(6.0,15.0,abs(p.x)),1.0-smoothstep(-3.0,0.0,p.z));
    return groveView()*reach;
}

float transmission(vec3 p) {
    float weight = groveBlend(p);
    if (weight<=0.0) { return shadowAt(p,false); }
    if (weight>=1.0) { return shadowAt(p,true); }
    return mix(shadowAt(p,false),shadowAt(p,true),weight);
}

float nearFloor(vec2 p) {
    vec2 pixel = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}

float wideFloor(vec2 p) {
    vec2 pixel = clamp((p-vec2(0.0,9.0))/0.34+vec2(319.5,255.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).g,texelFetch(landTex,i+ivec2(1,0),0).g,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).g,texelFetch(landTex,i+ivec2(1,1),0).g,f.x),f.y);
}

float floorAt(vec2 p) {
    vec2 delta = abs(p-vec2(0.0,14.28));
    float edge = min(26.75-delta.x,21.39-delta.y);
    if (edge>=2.4) { return nearFloor(p); }
    float outerBank = wideFloor(p);
    if (edge<=0.0) { return outerBank; }
    return mix(outerBank,nearFloor(p),smoothstep(0.0,2.4,edge));
}


float terrain(vec3 eye, vec3 ray, float limit) {
    // Clip the whole ray to the hillside before stepping. A camera
    // above the crowns can see through the canopy down to the roots.
    float movement = groveView();
    float ceiling = mix(1.65,3.8,movement);
    float d = mix(0.35,0.017,movement);
    float endD = min(mix(38.0,79.0,movement),limit);
    if (ray.y< -0.00001) {
        d = max(d,(ceiling-eye.y)/ray.y);
        endD = min(endD,(-1.1-eye.y)/ray.y);
    } else if (ray.y>0.00001) {
        endD = min(endD,(ceiling-eye.y)/ray.y);
    } else if (eye.y>ceiling) { return 180.0; }
    if (d>=endD) { return 180.0; }
    float last = 0.0;
    float scale = 1.0/(4.23+max(0.0,-ray.y));
    for (int k = 0; k < 768; k++) {
        d = min(d,endD);
        vec3 p = eye+ray*d;
        float h = p.y-floorAt(p.xz);
        if (h < 0.0033) {
            for (int i = 0; i < 7; i++) {
                float mid = (last+d)*0.5;
                vec3 pos = eye+ray*mid;
                if (pos.y > floorAt(pos.xz)) { last = mid; } else { d = mid; }
            }
            return d;
        }
        if (d >= endD) { break; }
        last = d;
        d += max(0.0041+0.00084*d*movement,h*scale);
    }
    return 180.0;
}

// The animated film stays inside these horizontal and vertical bounds.
// Only directions outside them roll into the surrounding forest.
float groveWeight(vec3 ray) {
    vec2 film = 0.5*resolution/min(resolution.y,resolution.x*1.24);
    vec2 frameSize = film+0.021*film.yx;
    float front = 0.813-0.252*frameSize.y;
    float horizontal = length(ray.xz);
    float edge = (0.995*front-0.091*frameSize.x)/length(vec2(frameSize.x,front));
    float side = 1.0-smoothstep(edge-0.19,edge,ray.z/max(horizontal,0.00001));
    float top = max(0.031,front/length(vec2(frameSize.y,0.84)));
    float pole = 1.0-smoothstep(0.61*top,top,horizontal);
    if (front<0.11) {
        float turnSize = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+abs(rigFov()-1.0);
        return max(side,pole)*smoothstep(0.0,0.11,turnSize);
    }
    return max(side,pole);
}

vec2 groveGrain(vec2 p, float layer, float t) {
    float f = fbm(p*vec2(0.94,1.49)+vec2(0.03*sin(t+layer),0.0));
    float leaf = noise2(p*vec2(24.0,37.0));
    return vec2(f,leaf);
}

// The same twisted trunks and copper crowns continue around the grove.
// The circumference is an integer number of trunk intervals. Blend only
// the nonperiodic grain at the back of the arc.
vec3 treeCurtain(vec3 sky, vec3 light, vec2 p, float layer, float t, float arc, float period, float footprint) {
    vec2 grain = groveGrain(p,layer,t);
    if (abs(arc)>2.79) {
        vec2 opposite = p-vec2(sign(arc)*period,0.0);
        grain = mix(grain,groveGrain(opposite,layer,t),0.5*smoothstep(2.79,3.14159265,abs(arc)));
    }
    float f = grain.x;
    float split = abs(fract(p.x+0.31*f+0.17*sin(p.y*1.93+layer))-0.5);
    float aa = min(0.047,max(0.0,0.51*footprint-0.014));
    float trunk = 1.0-smoothstep(0.051-aa,0.079+aa,split-0.19*exp(-max(0.0,p.y)*2.91));
    float leaf = mix(grain.y,0.5,smoothstep(0.013,0.069,footprint));
    float crown = smoothstep(0.43,0.67,f+0.24*leaf-0.33*exp(-abs(p.y)));
    vec3 forest = mix(vec3(0.026,0.042,0.031),vec3(0.26,0.166,0.076),leaf*crown);
    return mix(sky,forest+0.113*light*(2.0-layer),max(trunk,crown)*(0.49+0.17*layer));
}

vec3 groveLayer(vec3 sky, vec3 light, vec3 eye, vec3 ray, float layer, float radius, float t, float pixel) {
    // Intersect a ring for lateral rays. Ease the translated eye inside
    // the ring so passing the original tree plane cannot invert the view.
    float overhead = smoothstep(0.39,0.74,abs(ray.y));
    vec3 color = sky;
    if (overhead<1.0) {
        vec2 bearing = normalize(ray.xz);
        vec2 origin = eye.xz*inversesqrt(1.0+dot(eye.xz,eye.xz)/sq(0.74*radius));
        float along = dot(origin,bearing);
        float d = sqrt(sq(radius)-dot(origin,origin)+sq(along))-along;
        vec2 hit = origin+bearing*d;
        float arc = atan(hit.x,hit.y);
        float period = floor(6.28318531*0.136*radius+0.5);
        float distanceToTree = d/length(ray.xz);
        vec2 p = vec2(arc*(period/6.28318531)+17.41*layer,(eye.y+ray.y*distanceToTree)*0.136);
        color = treeCurtain(sky,light,p,layer,t,arc,period,0.136*pixel*distanceToTree);
        color = mix(vec3(0.087,0.077,0.036),color,smoothstep(-0.69,0.07,p.y));
    }
    if (overhead>0.0) {
        vec3 roof = vec3(0.087,0.077,0.036);
        if (ray.y>0.0) {
            // Looking up samples the underside of each crown in world
            // space, with no azimuth or singular projection at the pole.
            float d = (0.51*radius-eye.y)/ray.y;
            vec2 p = (eye.xz+ray.xz*d)*0.136+vec2(17.41*layer,0.0);
            vec2 grain = groveGrain(p,layer,t);
            float leaf = mix(grain.y,0.5,smoothstep(0.013,0.069,0.136*pixel*d));
            float crown = smoothstep(0.49,0.72,grain.x+0.21*leaf);
            vec3 foliage = mix(vec3(0.026,0.042,0.031),vec3(0.26,0.166,0.076),leaf*crown);
            roof = mix(sky,foliage+0.113*light*(2.0-layer),crown*(0.49+0.17*layer)*smoothstep(0.0,5.0,d));
        }
        color = mix(color,roof,overhead);
    }
    return color;
}

// Filter the light in the mist. At each depth look toward
// the same sun through the gaps in the nearest overhead crown.
float groveShaft(vec3 eye, vec3 ray, float t) {
    vec2 lean = sun().xz/sun().y;
    vec2 intercept = eye.xz+(20.4-eye.y)*lean;
    vec2 path = ray.xz-ray.y*lean;
    float through = 0.0;
    for (int j = 0; j<8; j++) {
        float d = 7.0+1.87*float(j);
        vec2 p = (intercept+path*d)*0.136+vec2(34.82,0.0);
        vec2 q = p*vec2(0.94,1.49)+vec2(0.03*sin(t+2.0),0.0);
        float f = 0.51*noise2(q)+0.255*noise2(vec2(1.63*q.x-1.25*q.y,1.25*q.x+1.63*q.y)+vec2(8.31,3.17));
        float y = eye.y+ray.y*d;
        through += (1.0-smoothstep(0.23,0.47,f))*smoothstep(0.0,2.1,y)*(1.0-smoothstep(16.0,20.4,y));
    }
    return through*0.125;
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    vec2 dir = ray.xy/max(0.14,ray.z);
    float glare = length(ray-sun());
    vec3 light = vec3(1.0,0.729,0.384);
    vec3 color = light*(0.76+3.17*exp(-4.11*glare)+8.15*exp(-27.0*glare));
    float wrap = groveWeight(ray);
    float pixel = rigFov()/(0.84*min(resolution.y,resolution.x*1.24));
    for (int k = 0; k < 3; k++) {
        float layer = float(k);
        float z = 86.0-23.0*layer;
        float bend = max(wrap,smoothstep(0.37*z,0.88*z,eye.z));
        vec3 farColor = color;
        if (bend<1.0) {
            vec2 p = (eye.xy+dir*(z-eye.z))*0.136+vec2(17.41*layer,0.0);
            color = treeCurtain(color,light,p,layer,t,0.0,0.0,0.0);
        }
        if (bend>0.0) {
            color = mix(color,groveLayer(farColor,light,eye,ray,layer,z,t,pixel),bend);
        }
    }
    if (wrap>0.0) {
        color += light*groveShaft(eye,ray,t)*wrap*(0.17+0.49*exp(-2.31*glare))*(0.23+veil);
    }
    return color;
}

float airMove() {
    if (!rigChanged()) { return 0.0; }
    float shift = length(camera() - authoredEye());
    float turnAng = length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.45, max(shift, max(turnAng, abs(rigFov() - 1.0))));
}

vec3 ground(vec3 p, vec3 ray, float t, float sunlit) {
    float motion = airMove();

    float dist = length(p - camera());
    vec2 nearDelta = abs(p.xz - vec2(0.0, 14.28));
    float outerBank = 1.0 - smoothstep(0.0, 4.5, min(26.75 - nearDelta.x, 21.39 - nearDelta.y));
    float farStep = smoothstep(8.0, 28.0, dist);
    float dSpan = mix(0.081, clamp(0.081 + 0.0105 * dist + 0.24 * outerBank, 0.081, 0.42), motion * max(farStep, outerBank));
    vec2 d = vec2(dSpan, 0.0);
    vec3 norm = normalize(vec3(
        floorAt(p.xz - d) - floorAt(p.xz + d),
        2.0 * dSpan,
        floorAt(p.xz - d.yx) - floorAt(p.xz + d.yx)
    ));

    float focal = 0.84 * min(resolution.y, resolution.x * 1.24);
    float pixelWorld = dist * rigFov() / max(1.0, focal);
    float ndv = max(0.22, abs(dot(norm, -ray)));
    float foot = pixelWorld / ndv;
    float effDist = mix(dist, dist * rigFov() / max(0.38, ndv), motion);

    float crisp = 1.0 - smoothstep(2.97, 9.73, effDist);
    float gritAA = exp(-sq(foot * 5.2));
    float litterAA = exp(-sq(foot * 8.5));

    float field = fbm(p.xz * 1.35);
    float cushionRaw = fbm(p.xz * 5.2 + vec2(field * 1.4));
    float cushion = mix(0.48, cushionRaw, mix(1.0, exp(-sq(foot * 3.8)), motion));
    vec2 turf = p.xz + vec2(0.39, 0.916) * p.y;
    float tuft = fbm(turf * 37.0);
    float moss = mix(0.5, noise2(turf * 149.0), crisp);
    float gritRaw = fbm(turf * 8.83);
    float grit = mix(0.48, gritRaw, mix(1.0, gritAA, motion));
    tuft = mix(0.35 + 0.21 * grit, sat(1.67 * tuft + 0.71 * moss + 0.71 * grit - 1.03), crisp);

    // Macro woodland floor variation in side, rear, and elevated views.
    float macroFloor = fbm(turn(p.xz * 0.145, 0.52) + vec2(4.1, -2.7));
    float litterPatch = fbm(turn(p.xz * 0.36, -0.68) + vec2(macroFloor * 1.85, -macroFloor * 1.45));
    float cut = abs(p.x - 1.37 * sin(0.31 * p.z + 0.4));
    float swale = (1.0 - smoothstep(0.65, 3.8, cut)) * (1.0 - smoothstep(0.18, 0.85, p.y));
    float outerZone = motion * sat(max(outerBank, max(smoothstep(7.5, 18.0, dist), 1.0 - smoothstep(0.15, 0.55, ray.z))));

    float microAmp = mix(0.82, 0.30 + 0.52 * crisp, motion);
    vec3 mossN = normalize(norm + vec3((tuft - 0.5) * 0.26, 0.0, (cushion - 0.5) * 0.26));
    mossN = normalize(mossN + vec3(moss - 0.5, grit - 0.5, tuft - 0.5) * microAmp);

    float light = max(0.0, dot(mossN, sun())) * sunlit;
    float rim = pow(1.0 - sat(dot(mossN, -ray)), 3.0);
    vec3 humus = mix(vec3(0.022, 0.018, 0.012), vec3(0.013, 0.014, 0.009), outerZone * swale * 0.75);
    vec3 deepMoss = mix(vec3(0.032, 0.082, 0.018), vec3(0.024, 0.064, 0.020), outerZone * (0.35 + 0.65 * (1.0 - macroFloor)));
    vec3 velvetMoss = mix(vec3(0.221, 0.317, 0.032), vec3(0.172, 0.255, 0.036), outerZone * 0.45);
    float mossMask = smoothstep(0.24, 0.66, field * 0.41 + cushion * 0.33 + grit * 0.381 + outerZone * (macroFloor - 0.5) * 0.28);
    vec3 soil = mix(humus, mix(deepMoss, velvetMoss, sat(cushion * 0.65 + tuft * 0.35)), mossMask);

    // Subtle verdigris lichen dusting raised mossy hummocks in outer clearings.
    float lichen = outerZone * smoothstep(0.58, 0.86, macroFloor) * smoothstep(0.88, 0.98, norm.y) * mossMask;
    soil = mix(soil, vec3(0.068, 0.175, 0.118), lichen * 0.36);

    // Fine fallen copper leaf flecks plus macro russet leaf-litter drifts under outer canopies.
    float fallenFine = smoothstep(0.76, 0.90, noise2(p.xz * 11.5 + vec2(3.1, -2.4))) * (1.0 - mossMask * 0.45) * mix(1.0, litterAA, motion);
    float fallenDrift = outerZone * smoothstep(0.52, 0.82, litterPatch) * (0.45 + 0.55 * (1.0 - mossMask * 0.55));
    soil = mix(soil, vec3(0.42, 0.15, 0.045), fallenFine * 0.55);
    soil = mix(soil, vec3(0.29, 0.102, 0.028), fallenDrift * 0.48);

    vec3 amb = mix(vec3(0.25, 0.29, 0.163), vec3(0.37, 0.31, 0.181), sat(mossN.y * 0.5 + 0.5));
    vec3 col = soil * (amb + vec3(1.45, 1.05, 0.52) * light) + vec3(0.24, 0.32, 0.08) * rim * sunlit * mossMask * 0.35 * mix(1.0, 0.45 + 0.55 * crisp, motion);
    float dampSpec = outerZone * swale * pow(sat(dot(reflect(ray, norm), sun())), 14.0) * sunlit * exp(-sq(foot * 4.0));
    col += vec3(0.18, 0.16, 0.10) * dampSpec * 0.35;

    float detailGrain = mix(0.47, noise2(p.xz * 99.0), crisp);
    float glintGain = mix(1.0, 0.28 + 0.72 * crisp, motion);
    return col * smoothstep(0.03, 0.63, cushion * 0.59 + 0.41 * moss) * (0.37 + 1.38 * tuft + 0.68 * detailGrain) + vec3(0.51, 0.437, 0.056) * pow(tuft, 4.0) * rim * glintGain;
}

// Twisted oxidized verdigris-and-copper spiral trunks & pleated hammered-copper fan-shaped ginkgo leaves.
vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    vec3 st = q / size;
    float key = origin.w;

    float k = (w.w-u.w)/(2.0*v.w);
    float foot = clamp((q.y+k*0.5*(u.w+w.w))/(1.0-k*k),-v.w,v.w);
    vec3 normal = normalize(q.x*u.xyz+(q.y-foot)*v.xyz+q.z*w.xyz);
    float rim = sq(1.0 - abs(dot(ray, normal)));

    if (key >= 1.0) {
        vec2 fanP = vec2(st.x, st.y + 1.0);
        float fanAng = atan(fanP.x, max(0.08, fanP.y));
        float fanR = length(fanP);
        normal = normalize(w.xyz-0.38*st.x*u.xyz+(0.34*fanP.y-0.19)*v.xyz);
        rim = sq(1.0-abs(dot(ray,normal)));
        float hammer = fbm(st.xy * 8.5 + vec2(key * 3.1));
        float pleat = sin(fanAng * 36.0 + 0.35 * sin(fanR * 9.0));
        float fineVein = 0.5 + 0.5 * sin(fanAng * 127.0 + 2.9 * hammer + 0.51*sin(fanR*13.0));
        float groove = 0.5 + 0.5 * pleat;
        vec3 rib = u.xyz*cos(fanAng)-v.xyz*sin(fanAng);
        vec3 leafN = normalize(normal+rib*(cos(fanAng*36.0+0.61*sin(fanR*4.7))*0.37+(hammer-0.5)*0.36+(fineVein-0.5)*0.26));
        if (dot(ray,leafN)>0.0) { leafN=-leafN; }

        vec3 refl = reflect(ray, leafN);
        float ndl = sat(dot(leafN, sun()));
        float backTrans = pow(sat(dot(ray, sun())), 4.0) * (0.45 + 0.55 * sat(fanR * 0.55));
        float spec = pow(sat(dot(refl, sun())), 22.0) * (0.62 + 0.58 * fineVein);
        float broadSpec = pow(sat(dot(refl, sun())), 5.0);

        vec3 deepCopper = vec3(0.24, 0.068, 0.022);
        vec3 burnishedCopper = vec3(1.51, 0.37, 0.095);
        vec3 roseGoldEdge = vec3(1.75, 0.88, 0.42);
        vec3 leafCol = mix(deepCopper, burnishedCopper, sat(0.03 + 0.21 * groove + 0.27 * fineVein + 1.19*(hammer-0.5)));
        float margin = 1.0-smoothstep(0.006,0.043,lip(fanAng,key)-fanR);
        leafCol = mix(leafCol, roseGoldEdge, sat(margin * 0.42 + backTrans * 0.26));

        vec3 amb = vec3(0.18, 0.16, 0.12) * (0.55 + 0.45 * leafN.y);
        vec3 col = leafCol * (amb + vec3(1.35, 0.92, 0.48) * (0.13 + 0.78 * ndl) * (0.45 + 0.65 * sunlit));
        col += vec3(2.85, 1.48, 0.68) * (spec * 0.95 + broadSpec * 0.24) * (0.35 + 0.85 * sunlit);
        col += vec3(0.42, 0.18, 0.05) * rim * (0.45 + 0.55 * sunlit);
        float glint = pow(sat(dot(reflect(ray,leafN),normalize(vec3(0.617,0.74,-0.29)))),34.0);
        float reflection = pow(sat(reflect(ray,leafN).y),4.0);
        col += vec3(1.0,0.52,0.243)*(glint*4.7+reflection*0.26+margin*0.81+0.068*pow(fineVein,7.0))*(.29+.71*sunlit);
        if (key>=2.0) {
            return mix(vec3(0.018,0.025,0.003),vec3(0.617,0.717,0.031),sat(0.7*hammer+0.31*fineVein+0.43*margin))*(0.41+0.71*sunlit+0.27*backTrans);
        }
        float through = smoothstep(0.19,1.91,fanR)*pow(sat(dot(ray,sun())),3.0);
        col += vec3(1.0,0.241,0.053)*through*(0.26+0.93*sq(hammer))*(0.29+0.53*groove);
        float skyLight = pow(sat(dot(refl,normalize(vec3(0.31,-0.62,-0.69)))),17.0);
        float curl = pow(sat(0.44+0.59*cos(157.0*fanAng+6.11*hammer)),6.0);
        col += vec3(1.18,0.56,0.22)*(0.71*curl+1.37*skyLight)*smoothstep(0.79,1.71,fanR);
        return col*(0.46+0.78*hammer+0.17*fineVein);
    }

    vec2 rock = p.xy+vec2(0.71,-0.69)*p.z;
    float wear = fbm(rock*6.391);
    float hammered = fbm(rock*49.13+vec2(wear*6.11));
    if (key<0.0) { return vec3(0.091,0.097,0.007)*(0.351+0.83*sunlit); }
    float spiral = p.x+0.28*p.z+0.19*p.y+0.321*sin(p.y*1.67+p.z*0.78)+0.53*fbm(rock*1.13)+0.071*wear;
    vec2 barkUV = vec2(spiral * 3.2, p.y * 1.45);
    float macroBark = fbm(barkUV);
    float flutePhase = spiral * 8.57 + 3.1 * macroBark;
    float flute = 0.5 + 0.5 * sin(flutePhase);
    float fineGrain = fbm(barkUV*vec2(9.5,4.2)+vec2(4.17*macroBark));
    float softness = 1.0/(1.0+0.14*hit.x);
    float striae = sin(4.17*flutePhase+fineGrain*9.47)*softness;
    float pit = mix(0.5,noise2((p.xy+p.zz)*87.0),softness);
    fineGrain = sat(1.21*fineGrain+0.37*striae+0.29*pit-0.25);
    vec3 grainAxis = normalize(vec3(1.0,0.39+0.76*cos(p.y*1.821+p.z*0.819),0.41));
    float detail = 0.26*cos(flutePhase)+0.29*striae+0.48*(fineGrain-0.5);
    vec3 barkN = normalize(normal+grainAxis*detail+vec3(hammered-0.5,pit-0.5,wear-0.5)*0.37);

    float oxMask = smoothstep(0.43,0.67,0.061*(1.0-flute)+1.08*(wear-0.5)+0.71*hammered+1.31*(macroBark-0.486)+0.19*sat(barkN.y)+0.14*(1.0-fineGrain));
    float trunk = smoothstep(0.10,0.24,max(u.w,w.w));
    oxMask *= trunk;
    vec3 rawCopper = mix(vec3(0.034, 0.015, 0.007), vec3(0.82, 0.26, 0.068), sat(flute*0.24+fineGrain*0.39+0.48*(wear-0.391)));
    vec3 verdigris = mix(vec3(0.032, 0.155, 0.118), vec3(0.14, 0.62, 0.513), sat((wear-0.37)*1.4 + fineGrain * 0.59));
    vec3 barkAlb = mix(rawCopper, verdigris, oxMask);

    float baseMoss = (1.0 - smoothstep(0.38, 1.45, p.y - floorAt(p.xz))) * smoothstep(0.34, 0.54, wear) * sat(barkN.y + 0.25);
    barkAlb = mix(barkAlb, vec3(0.085, 0.165, 0.025), baseMoss * 0.78);

    float ndl = sat(dot(barkN, sun()));
    float spec = pow(sat(dot(reflect(ray, barkN), sun())), 18.0) * (1.0 - oxMask * 0.75) * (1.0 - baseMoss);
    vec3 amb = mix(vec3(0.138, 0.162, 0.14), vec3(0.34, 0.32, 0.21), sat(barkN.y * 0.5 + 0.5));
    vec3 col = barkAlb * (amb + vec3(1.38, 0.94, 0.48) * ndl * (0.35 + 0.75 * sunlit));
    col += vec3(2.95, 1.52, 0.62) * spec * (0.35 + 0.85 * sunlit) + rawCopper * rim * 0.22;
    vec3 reflected = reflect(ray,barkN);
    float windowLight = pow(sat(dot(reflected,normalize(vec3(0.691,0.51,-0.41)))),31.0);
    float opening = smoothstep(0.41,0.88,reflected.y);
    col += vec3(1.0,0.55,0.31)*(windowLight*0.77+opening*0.32)*(1.0-0.87*oxMask)*(0.27+0.73*fineGrain);
    float edgeLight = pow(sat(1.0-abs(dot(barkN,ray))),3.0);
    float coat = pow(sat(dot(reflected,normalize(vec3(-0.41,0.58,-0.431)))),21.0);
    float streak = pow(sat(0.61+0.44*cos(flutePhase*3.0+1.13*striae)),6.0);
    col += vec3(1.0,0.51,0.23)*(0.771*coat+streak*(1.61*edgeLight+0.231*fineGrain))*(1.0-0.821*oxMask);
    col += vec3(0.039,0.231,0.221)*oxMask*sq(fineGrain)*softness;
    col *= 0.71+0.36*sat(barkN.y+0.19)+0.12*rim;
    float cavity = smoothstep(0.15,0.76,0.26*flute+0.74*hammered);
    float cover = trunk*smoothstep(0.43,0.71,wear+(hammered-0.41)*0.67)*smoothstep(0.31,0.93,normal.y);
    float pile = 0.33*pit+0.81*hammered;
    vec3 velvet = mix(vec3(0.021,0.034,0.007),vec3(0.49,0.531,0.037),sq(pile))*(0.41+0.93*sunlit+0.61*rim);
    return mix(col*(0.46+0.63*cavity+0.47*(fineGrain-0.52)),velvet,cover);
}
float airCanopyDapple(vec3 p, float t) {
    vec3 s = sun();
    vec2 proj = p.xz - p.y * s.xz / max(0.2, s.y);
    vec2 q = proj * 0.22 + vec2(0.07 * sin(t), 0.05 * cos(t));
    float cloud = 0.64 * noise2(q) + 0.36 * noise2(q * 2.13 + vec2(4.7, -3.1));
    return 0.32 + 0.68 * smoothstep(0.32, 0.72, cloud);
}

float airSolarMask(vec3 p) {
    vec2 xy = (p.xy - p.z * sun().xy / sun().z) / 0.069 + vec2(354.5, 171.5);
    float border = min(min(xy.x, xy.y), min(511.0 - xy.x, 255.0 - xy.y));
    vec2 broad = (p.xy-p.z*sun().xy/sun().z)/0.181+vec2(255.5,132.5);
    float reach = min(min(broad.x,broad.y),min(511.0-broad.x,255.0-broad.y));
    return smoothstep(0.0,19.0,mix(border,reach,groveBlend(p)));
}

vec3 mist(vec3 eye, vec3 ray, vec3 col, float depth, float t, float offset) {
    float motion = airMove();

    vec2 wind = vec2(cos(t), sin(t));
    float shaft = 0.0;
    float low = 0.0;
    float shaftSpan = min(21.0, depth);
    // Keep ground mist visible from elevated cameras by extending the low-mist sample window.
    float lowSpan = mix(shaftSpan, min(42.0, depth), motion);
    float lowScale = shaftSpan / max(0.001, lowSpan);
    for (int i = 0; i < 16; i++) {
        float frac = (float(i) + offset) / 16.0;
        vec3 pShaft = eye + ray * (frac * shaftSpan);
        float inSolar = airSolarMask(pShaft);
        float through = transmission(pShaft);
        if (inSolar < 0.999) {
            through = mix(through, mix(airCanopyDapple(pShaft, t), through, inSolar), motion);
        }
        shaft += through;

        vec3 pLow = eye + ray * (frac * lowSpan);
        float lowThrough = through;
        if (lowSpan > shaftSpan + 0.01) {
            float inSolarL = airSolarMask(pLow);
            lowThrough = transmission(pLow);
            if (inSolarL < 0.999) {
                lowThrough = mix(lowThrough, mix(airCanopyDapple(pLow, t), lowThrough, inSolarL), motion);
            }
        }
        float mistBand = exp(-sq(mix(1.61,1.45,motion) * (pLow.y - 0.471)));
        low += mistBand * (0.34 + 0.66 * lowThrough);
    }

    float skyLift = exp(-max(0.0, ray.y) * 2.2);
    float vaporRaw = noise2((eye + shaftSpan * ray).xz * 0.41 + wind * 0.51);
    float vapor = mix(vaporRaw, mix(0.52, vaporRaw, 0.35 + 0.65 * skyLift), motion);

    float lowAccum = low * mix(shaftSpan, lowSpan * mix(1.0, 0.62, smoothstep(2.4, 9.0, eye.y)), motion);
    float optical = min(42.0, depth) * (0.012 + veil * 0.039) * mix(1.0, 0.42 + 0.58 * skyLift, motion) + lowAccum * (0.004 + 0.015 * vapor);
    float path = 1.0 - exp(-optical * min(1.0, depth * 0.116));
    float groundFog = 1.0 - exp(-lowAccum * mix(0.033,0.031,motion));

    vec3 hazeTint = vec3(0.125, 0.121, 0.097) * (0.741 + 0.54 * vapor);
    vec3 color = mix(col, hazeTint, path);

    // Composite ground fog smoothly on moved views so shadows stay grounded rather than milky.
    vec3 fogTint = mix(vec3(0.155, 0.172, 0.178), vec3(0.245, 0.215, 0.165), sat(dot(ray, sun()) * 0.5 + 0.5));
    vec3 fogAdd = color + vec3(0.209, 0.224, 0.231) * groundFog;
    vec3 fogBlend = mix(color, fogTint * (0.78 + 0.32 * vapor), groundFog * 0.58) + vec3(0.115, 0.122, 0.125) * groundFog * (0.45 + 0.55 * lowScale);
    color = mix(fogAdd, fogBlend, motion);

    float glow = exp(-3.71 * length(ray - sun()));
    float shaftDamp = mix(1.0, 0.65 + 0.35 * skyLift, motion);
    color += vec3(1.0, 0.76, 0.477) * shaft * (0.0013 + 0.0061 * glow) * shaftSpan * (0.23 + veil) * shaftDamp;
    return color;
}
vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,180.0);
    float landT = terrain(eye,ray,hit.x);
    float depth = min(hit.x,landT);
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    // Let the last ridge recede into the forest at grazing angles.
    if (landT<hit.x && depth>26.0 && rigChanged()) {
        float fade = smoothstep(26.0,65.0,depth)*groveView();
        color = mix(color,horizon(eye,ray,t),fade);
    }
    float dither = fract(52.9829189*fract(dot(floor(uv*resolution),vec2(0.06711056,0.00583715)))+0.211*hashCell(ivec2(floor(uv*resolution))));
    return vec4(mist(eye,ray,color,depth,t,dither),depth);
}

void main() { fragColor = draw(v_texCoord); }
