#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float foliage;
uniform float daylight;
uniform float steam;
uniform float ripple;
uniform float focus;
uniform float motes;
uniform sampler2D gardenTex;
uniform sampler2D frondsTex;
uniform sampler2D binsTex;
uniform sampler2D arcadeTex;
uniform sampler2D lightTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float season() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }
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

float palmView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float w = season();
    return vec3(-1.417+0.846*(travel-0.5)+0.137*sin(w*2.0),0.119+altitude*0.199,-0.411+1.071*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),0.38);
    // Keep the drifting lens between the stone rails and below the vault.
    float run = max(0.0,abs(eye.z)-1.26);
    float travelLimit = mix(7.46,14.06,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),1.26)+run/(1.0+run/travelLimit));
    float reach = max(0.0,abs(eye.x)-2.0);
    eye.x = sign(eye.x)*(min(abs(eye.x),2.0)+reach/(1.0+reach/0.58));
    float headroom = 3.551+sqrt(3.07*3.07-eye.x*eye.x)-1.12;
    float rise = max(0.0,eye.y-1.12);
    eye.y = max(0.077,min(1.12,eye.y)+rise/(1.0+rise/headroom));
    return eye;
}
vec3 viewRay(vec2 uv) {
    float mobile = 1.0-smoothstep(0.68,1.49,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.987-0.081*mobile),-0.212-0.047*(altitude-0.5)-0.091*mobile);
    vec2 xz = turn(vec2(film.x,yz.y),0.233-0.151*mobile-0.171*(travel-0.5));
    vec3 localRay = normalize(vec3(xz.x,yz.x,max(0.013,xz.y)));
    if (!rigChanged()) { return localRay; }
    localRay = normalize(vec3(xz.x,yz.x,xz.y));
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sunDir() { return normalize(vec3(-0.047+0.143*(daylight-0.5),0.547,1.0)); }
vec4 bark(vec2 q) {
    vec2 pos = fract(q/3.0)*512.0-vec2(0.5);
    ivec2 i = (ivec2(floor(pos))+ivec2(512))%ivec2(512);
    ivec2 j = (i+ivec2(1))%ivec2(512);
    vec4 a = mix(texelFetch(gardenTex,i,0),texelFetch(gardenTex,ivec2(j.x,i.y),0),fract(pos.x));
    vec4 b = mix(texelFetch(gardenTex,ivec2(i.x,j.y),0),texelFetch(gardenTex,j,0),fract(pos.x));
    return mix(a,b,fract(pos.y));
}
float grid(float x, float w, float aa) {
    return 1.0-smoothstep(max(0.0,w-aa),w+aa,abs(fract(x+0.5)-0.5));
}

vec2 sunAt(vec2 q) {
    vec2 pos = clamp((q+vec2(6.0,14.0))*vec2(32.0,22.0)-vec2(0.5),vec2(0.0,-308.0*palmView()),vec2(382.999,900.999));
    ivec2 i = ivec2(floor(pos))+ivec2(0,308);
    vec2 a = mix(texelFetch(lightTex,i,0).xy,texelFetch(lightTex,i+ivec2(1,0),0).xy,fract(pos.x));
    vec2 b = mix(texelFetch(lightTex,i+ivec2(0,1),0).xy,texelFetch(lightTex,i+ivec2(1),0).xy,fract(pos.x));
    return mix(a,b,fract(pos.y));
}
float shadow(vec3 p) {
    vec3 dir = sunDir();
    return sunAt(p.xz-dir.xz*(p.y/dir.y)).x;
}
vec4 palmBoughs(vec4 hit, vec3 eye, vec3 ray, float motion) {
    vec2 q = ray.xy/(abs(ray.xy)+vec2(max(0.000001,abs(ray.z))));
    ivec2 cell = clamp(ivec2(floor((q+vec2(1.0))*vec2(24.0,18.0))),ivec2(0),ivec2(47,35));
    if (eye.y<0.0) { cell.y += 36; }
    float nearest = hit.a;
    vec3 normal = vec3(0.0);
    vec3 tangent = vec3(0.0);
    float leaves = 0.0;
    float weight = 1.0;
    for (int unit = 0; unit<6; unit++) {
        int i = unit+12;
        if (unit>=4) {
            if (motion<=0.0) { break; }
            i = unit+18;
        }
        vec4 words = texelFetch(binsTex,cell+ivec2(48*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 20; j++) {
                if (bits==0u) { break; }
                int k = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(frondsTex,ivec2(k,2*i),0);
                vec4 b = texelFetch(frondsTex,ivec2(k,2*i+1),0);
                vec3 axis = b.xyz-a.xyz;
                vec3 v = a.xyz-eye;
                vec3 proj = axis-ray*dot(ray,axis);
                float u = sat(-dot(proj,v)/max(0.000001,dot(proj,proj)));
                vec3 c = v+u*axis;
                float d = dot(ray,c);
                float r = mix(a.w,b.w,u);
                vec3 delta = ray*d-c;
                float h = r*r-dot(delta,delta);
                float t = 0.0;
                if (motion<=0.0) {
                    if (h<=0.0 || d<0.0 || d-r>=nearest) { continue; }
                    t = d-sqrt(h);
                } else {
                    // Sweep the varying radius along the branch. Work about
                    // the projected root to retain precision at long range.
                    float maxR = max(a.w,b.w);
                    if (dot(delta,delta)>maxR*maxR+0.000001) { continue; }
                    float dr = b.w-a.w;
                    float den = dot(axis,axis)-dr*dr;
                    float origin = dot(ray,v);
                    vec3 off = ray*origin-v;
                    float rate = dot(ray,axis);
                    float lift = dot(axis,off)+a.w*dr;
                    float best = nearest;
                    float part = 0.0;
                    for (int piece = 0; piece<3; piece++) {
                        float uu = min(1.0,float(piece));
                        vec3 anchor = off-uu*axis;
                        float A = 1.0;
                        float B = dot(ray,anchor);
                        float C = dot(anchor,anchor)-sq(a.w+dr*uu);
                        if (piece==2) {
                            if (den<=0.000001) { continue; }
                            A = 1.0-rate*rate/den;
                            B = dot(ray,off)-rate*lift/den;
                            C = dot(off,off)-a.w*a.w-lift*lift/den;
                        }
                        float disc = B*B-A*C;
                        if (disc<0.0) { continue; }
                        float first = -B-(2.0*step(0.0,B)-1.0)*sqrt(disc);
                        if (abs(first)<0.0000001) { continue; }
                        for (int face = 0; face<2; face++) {
                            float local = C/first;
                            if (face==1) {
                                if (abs(A)<0.000001) { continue; }
                                local = first/A;
                            }
                            float along = rate*local+lift;
                            if (piece==0 && along>0.0) { continue; }
                            if (piece==1 && along<den) { continue; }
                            if (piece==2) {
                                uu = along/den;
                                if (uu<0.0 || uu>1.0) { continue; }
                            }
                            float probe = origin+local;
                            if (probe<=0.00001 || probe>=best || eye.y+probe*ray.y<0.0) { continue; }
                            best = probe;
                            part = uu;
                        }
                    }
                    if (best>=nearest) { continue; }
                    t = best;
                    if (i<16 && h>0.0 && d>sqrt(h)) { t = mix(d-sqrt(h),best,motion); }
                    c = v+mix(u,part,motion)*axis;
                }
                if (t<=0.0 || t>=nearest || eye.y+t*ray.y<0.0) { continue; }
                if (i==14 || i==15 || i==23) {
                    vec3 pt = eye+t*ray;
                    if (h<r*r*0.961 && bark(pt.xy*4.27+pt.zx).z< -0.079) { continue; }
                }
                nearest = t;
                normal = normalize(ray*t-c);
                tangent = normalize(axis);
                leaves = step(13.5,float(i));
                if (i==22) { leaves = 0.0; }
                weight = 1.0;
                if (i>=22) { weight = motion; }
            }
        }
    }
    if (nearest==hit.a) { return hit; }
    vec3 p = eye+nearest*ray;
    vec2 st = vec2(dot(cross(tangent,vec3(0.12,0.51,0.711)),p),dot(tangent,p));
    vec4 m = bark(st*vec2(7.31,0.871));
    vec4 s = bark(p.xy+p.zx*vec2(1.071,0.51));
    float moss = max(leaves,smoothstep(-0.051,0.171,s.z+0.121*normal.y));
    float rim = pow(sat(1.0+dot(ray,normal)),2.91);
    float l = shadow(p);
    vec3 c = mix(vec3(0.153,0.079,0.033),vec3(0.151,0.241,0.011),moss);
    c *= 0.179+2.67*m.x*m.y+0.173*s.w;
    c *= 0.317+(2.47*sat(dot(normal,sunDir())+0.491*leaves)+0.51*rim)*l;
    c += vec3(0.31,0.211,0.071)*rim*l;
    vec4 lichen = bark(st*vec2(3.091,1.23)+vec2(s.x,s.w)*0.151);
    float groove = sin(271.0*st.x+3.71*m.z+1.613*lichen.z);
    float green = smoothstep(-0.281,0.349,normal.y+1.31*lichen.z+0.517*m.z+0.281*s.z);
    float crest = sat(dot(normal,vec3(-0.741,0.269,0.47))+0.49);
    c *= 0.879+0.411*lichen.y+0.211*groove;
    c += vec3(0.369,0.353,0.039)*green*(0.113+0.919*crest)*sq(lichen.x+0.319*lichen.w);
    c += vec3(0.37,0.543,0.013)*leaves*sat(0.71+1.79*lichen.z)*(0.53+0.47*l);
    c += vec3(0.771,0.537,0.133)*rim*(0.233+0.77*l)*crest*lichen.y;
    vec4 result = vec4(c*(0.51+0.49*smoothstep(0.0,0.061,p.y)),nearest);
    if (weight<1.0) { return mix(hit,result,weight); }
    return result;
}

// Intersect each bent leaf surface with the ray, then cut individual pinnae and veins.
// Ease from the authored branch silhouette into the solid
// taper at the first fraction of a turn, including tangent rays.
vec4 ancient(vec4 hit, vec3 eye, vec3 ray) {
    float motion = palmView();
    vec4 result = hit;
    for (int k = 0; k<2; k++) {
        if (k==0 && motion>=0.019) { continue; }
        if (k==1 && motion<=0.0) { break; }
        float coverage = motion;
        if (k==0) { coverage = 0.0; }
        vec4 wood = palmBoughs(hit,eye,ray,coverage);
        if (k==0 || motion>=0.019) { result = wood; }
        else { result = mix(result,wood,smoothstep(0.0,0.019,motion)); }
    }
    return result;
}

vec4 fern(vec4 hit, vec3 eye, vec3 ray) {
    vec2 q = ray.xy/(abs(ray.xy)+vec2(max(0.000001,abs(ray.z))));
    ivec2 cell = clamp(ivec2(floor((q+vec2(1.0))*vec2(24.0,18.0))),ivec2(0),ivec2(47,35));
    if (eye.y<0.0) { cell.y += 36; }
    float nearest = hit.a;
    vec3 normal = vec3(0.0);
    vec3 albedo = vec3(0.0);
    float sprout = 0.0;
    float motion = palmView();
    float weight = 1.0;
    for (int unit = 0; unit<18; unit++) {
        int i = unit;
        if (unit>=12) {
            if (motion<=0.0) { break; }
            i += 4;
        }
        if (i<9 && float(i)*1.836-1.33-eye.z>max(0.0,nearest*ray.z)) { continue; }
        if (i>9 && i<12 && 6.09-eye.z>max(0.0,nearest*ray.z)) { continue; }
        vec4 words = texelFetch(binsTex,cell+ivec2(48*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 20; j++) {
                if (bits == 0u) { break; }
                int k = 20*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(frondsTex,ivec2(k,2*i),0);
                if (a.z-eye.z-a.w*1.2>max(0.0,nearest*ray.z)) { continue; }
                if (motion>0.0 && a.z-eye.z+a.w*1.2<min(0.0,nearest*ray.z)) { continue; }
                vec4 b = texelFetch(frondsTex,ivec2(k,2*i+1),0);
                vec3 origin = eye-a.xyz;
                vec2 perp = vec2(-b.y,b.x);
                float slope = dot(ray.xz,b.xy);
                float root = dot(origin.xz,b.xy);
                float roll = 0.411*b.y;
                float m = b.w/a.w;
                float A = m*slope*slope;
                float B = ray.y-b.z*slope+2.0*m*slope*root-roll*dot(ray.xz,perp);
                float C = origin.y-b.z*root+m*root*root-roll*dot(origin.xz,perp);
                float disc = B*B-4.0*A*C;
                if (disc<0.0) { continue; }
                float D = -0.5*(B+(2.0*step(0.0,B)-1.0)*sqrt(disc));
                vec2 roots = vec2(D/max(A,0.0000001),C/(D+0.0000001));
                for (int idx = 0; idx<2; idx++) {
                    float t = roots.x;
                    if (idx==1) { t = roots.y; }
                    if (t<=0.011 || t>=nearest || eye.y+t*ray.y<0.0) { continue; }
                    float u = (root+slope*t)/a.w;
                    if (u<=0.0 || u>=1.0) { continue; }
                    float v = dot(origin.xz+t*ray.xz,perp)/a.w;
                    float width = 0.143*sqrt(max(0.0,4.0*u*(1.0-u)))*(1.0-0.47*u);
                    float r = abs(v)/max(width,0.00001);
                    if (r>1.0) { continue; }
                    float phase = u*27.0-abs(v)*(11.0+3.9*u)+0.13*(2.0*step(0.0,v)-1.0);
                    float tooth = abs(fract(phase+0.5)-0.5);
                    float midrib = 1.0-smoothstep(0.001,0.007,abs(v)+0.0037*u);
                    if (tooth>0.47-0.29*r && midrib<0.1) { continue; }
                    nearest = t;
                    sprout = u;
                    weight = 1.0;
                    if (i>=16) { weight = motion; }
                    vec2 tilt = (2.0*b.w*u-b.z)*b.xy-roll*perp;
                    tilt += perp*(0.39*(2.0*step(0.0,v)-1.0)+0.41*cos(6.283185*phase));
                    normal = normalize(vec3(tilt.x,1.0,tilt.y));
                    albedo = mix(vec3(0.023,0.053,0.003),vec3(0.37,0.481,0.017),0.211+0.71*u);
                    albedo *= 0.53+0.47*r+0.19*b.x+0.81*bell(17.0*tooth)+0.719*midrib;
                }
            }
        }
    }
    if (nearest==hit.w) { return hit; }
    vec3 p = eye+nearest*ray;
    float l = shadow(p);
    vec3 sun = sunDir();
    float key = abs(dot(normal,sun));
    vec3 emerald = mix(vec3(0.041,0.109,0.011),vec3(0.287,0.389,0.017),sat(0.25+0.75*sprout));
    vec3 c = mix(albedo,emerald,0.39)*(vec3(0.211,0.237,0.119)+vec3(3.09,2.71,1.051)*key*l);
    float back = pow(sat(dot(ray,sun)),2.2)*(0.45+0.55*sprout);
    c += vec3(0.491,0.651,0.069)*back*(0.091+0.479*l);
    c += vec3(1.171,1.071,0.371)*l*pow(sat(dot(reflect(ray,normal),sun)),27.0);
    vec4 result = vec4(c*(0.51+0.49*smoothstep(0.0,0.061,p.y)),nearest);
    if (weight<1.0) { return mix(hit,result,weight); }
    return result;
}

vec3 lightPath(vec3 eye,vec3 ray,vec4 hit) {
    vec3 sun = sunDir();
    float beam = sat(dot(ray,sun));
    float start = 0.0;
    if (eye.y<0.0) { start = min(hit.w,-eye.y/max(ray.y,0.00001)); }
    float len = max(0.0,min(hit.w,25.3)-start);
    float l = 0.0;
    vec2 slope = sun.xz/sun.y;
    vec2 v = ray.xz-slope*ray.y;
    vec2 base = eye.xz-slope*eye.y+v*start;
    for (int j = 0; j<18; j++) {
        float u = len*(float(j)+0.5)/18.0;
        l += sunAt(base+v*u).y;
    }
    float mist = 1.0-exp(-len*(0.019+0.037*steam));
    vec3 haze = vec3(1.01,0.919,0.417)*(0.233+0.913*pow(beam,9.0+9.0*focus));
    float glow = 0.293*pow(beam,161.0+471.0*focus)+1.79*pow(beam,4791.0);
    vec2 delta = ray.xy-sun.xy;
    float star = pow(max(0.0,cos(4.0*atan(delta.y,delta.x+0.00001))),23.0);
    float edge = glow+9.11*star*pow(beam,413.0);
    vec3 halo = vec3(2.77,2.01,0.811)*edge*mist;
    return mix(hit.rgb,haze*(0.061+1.273*l/18.0),mist*0.981)+halo;
}

vec3 lilyBase(int k) {
    vec3 p = vec3(-2.439,0.027,0.881);
    if (k==1) { p = vec3(-2.091,0.011,3.171); }
    if (k==2) { p = vec3(1.31,0.011,10.71); }
    if (k==3) { p = vec3(-1.61,0.011,6.19); }
    if (k==4) { p = vec3(-2.711,0.021,6.19); }

    if (k==5) { p = vec3(-2.493,0.024,-1.418); }
    if (k==6) { p = vec3(1.971,0.017,-2.493); }
    if (k==7) { p = vec3(-1.401,0.021,-4.211); }
    if (k==8) { p = vec3(2.491,0.013,-6.401); }
    if (k==9) { p = vec3(-2.501,0.016,-8.107); }
    if (k==10) { p = vec3(-1.419,0.023,-9.201); }
    if (k==11) { p = vec3(1.367,0.019,-10.339); }
    if (k==12) { p = vec3(0.291,0.016,-11.463); }
    return p;
}
vec3 lilyCenter(int k) {
    vec3 p = lilyBase(k);
    return p+vec3(0.011*cos(season()+p.z),0.007*sin(season()*3.0+p.x),0.021*cos(season()*2.0+p.z));
}
vec4 petals(vec4 hit, vec3 eye, vec3 ray) {
    float depth = hit.w;
    vec3 color = hit.rgb;
    int amount = 5;
    float m = palmView();
    if (m>0.0) {
        amount=13;
        if (eye.y>0.161 && ray.y>=0.0) { return hit; }
    }
    for (int i = 0; i<amount; i++) {
        vec3 center = lilyCenter(i);
        vec3 o = eye-center;
        float t = -dot(o,ray);
        vec3 mid = o+t*ray;
        if ((t<0.0 && (m<=0.0 || t< -0.137)) || t-0.137>depth || dot(mid,mid)>0.019) { continue; }
        vec3 h = (o+t*ray-vec3(0.0,0.019,0.0))/vec3(0.024,0.019,0.024);
        vec3 d = ray/vec3(0.024,0.019,0.024);
        float id = float(i);
        float k = -dot(h,d)/dot(d,d);
        vec3 core = h+k*d;
        float disc = 1.0-dot(core,core);
        if (disc>0.0) {
            float radius = sqrt(disc/dot(d,d));
            float nearT = t+k-radius;
            if (m>0.0 && nearT<0.0001) { nearT=t+k+radius; }
            if ((m<=0.0 && t+k<depth) || (m>0.0 && nearT>=0.0001 && nearT<depth)) {
                depth=nearT;
                color = vec3(0.719,0.371,0.051)*(0.91+0.49*hashCell(ivec2(floor(core.xy*31.0))));
            }
        }
        for (int j = 0; j<17; j++) {
            float az = 2.399963*float(j)+id+0.091*sin(season()+id);
            float a = 0.271+0.057*float(j)+0.113*sin(1.37*float(j)+id+season()*2.0);
            vec3 axis = vec3(cos(az)*cos(a),sin(a),sin(az)*cos(a));
            vec3 side = vec3(-sin(az),0.0,cos(az));
            vec3 n = cross(side,axis);
            float r = dot(n,ray);
            if (abs(r)<0.00001) { continue; }
            float dist = (0.003-dot(o,n))/r;
            if (dist>=depth || dist<=0.01) { continue; }
            vec3 p = o+dist*ray;
            float u = dot(p,axis)/0.113;
            float v = dot(p,side)/0.029;
            float b = v*v+sq(2.0*u-1.0);
            if (b>1.0 || u<0.091) { continue; }
            depth = dist;
            vec3 normal = normalize(n+side*v*0.69-axis*(u-0.71));
            float l = abs(dot(normal,sunDir()));
            vec3 c = mix(vec3(0.791,0.311,0.061),vec3(1.39,1.31,1.093),smoothstep(0.13,0.59,u));
            color = c*(0.121+0.171*l+u*(0.411+0.671*l)+0.071*sin(41.1*v));
        }
    }
    return vec4(color,depth);
}
vec3 padTint(vec3 p, vec3 ray, vec2 uv, vec2 radius, float phi, float theta, float r, float edge) {
    float vein = grid(theta*2.546479+0.163*r,0.017,0.041);
    float fine = grid(theta*7.639437+1.21*r,0.037,0.073);
    vec4 tissue = bark(0.63*uv+vec2(phi));
    float rim = smoothstep(edge-0.063,edge,r);
    vec3 n = normalize(vec3(-0.034*uv.x/radius.x,1.0,-0.034*uv.y/radius.y));
    vec3 vNormal = n+vec3(uv.y,0.0,-uv.x)*(0.047*sin(16.0*theta)+0.149*vein);
    vec3 normal = normalize(vNormal+vec3(tissue.z,0.0,tissue.x-0.51)*0.211);
    vec3 sun = sunDir();
    float l = shadow(p);
    float gleam = pow(sat(dot(reflect(ray,normal),sun)),37.0);
    float sky = pow(sat(1.0+dot(normal,ray)),3.51);
    vec2 cells = uv*11.0;
    vec2 at = floor(cells);
    float drop = hashCell(ivec2(at+vec2(phi)));
    vec2 delta = fract(cells)-vec2(0.5)+0.37*(vec2(fract(drop*23.0),fract(drop*13.0))-vec2(0.5));
    float bead = step(0.63,drop)*(1.0-smoothstep(0.091,0.171,length(delta)));
    vec3 green = mix(vec3(0.033,0.071,0.009),vec3(0.379,0.553,0.017),sat(tissue.z+0.347+0.457*vein));
    vec3 leaf = green*(0.49+1.331*l)*(0.67+0.59*tissue.x+0.171*fine)*(0.47+0.51*r);
    leaf += vec3(0.271,0.297,0.067)*rim*(0.239+l);
    leaf += vec3(0.811,0.891,0.371)*(0.37*gleam+0.037*sky+bead*bell(19.0*length(delta+vec2(0.063,0.047))))*(0.63+0.39*l);
    return leaf;
}
// A cupped floating leaf with a radial slit. The rim is raised in
// world units, so it can hide the next pad at grazing incidence.
vec4 nymphaea(vec3 eye,vec3 ray,vec3 center,vec2 radius,float phi,vec4 under) {
    vec2 v = (eye.xz-center.xz)/radius;
    vec2 w = ray.xz/radius;
    float a = 0.017*dot(w,w);
    float b = 0.017*dot(v,w)-0.5*ray.y;
    float c = 0.017*dot(v,v)+center.y-eye.y;
    float disc = b*b-a*c;
    if (disc<=0.0) { return under; }
    float t = -c/(sqrt(disc)+b+0.0000001);
    if (t<=0.0 || t>under.a) { return under; }
    vec2 uv = v+t*w;
    float r = length(uv);
    if (r>1.017) { return under; }
    float theta = atan(uv.y,uv.x+0.00001)+phi;
    float edge = 0.981+0.019*sin(11.0*theta)+0.013*cos(19.0*theta);
    if (r>edge || abs(sin(theta*0.5))<0.083*r) { return under; }
    vec3 leaf = padTint(eye+ray*t,ray,uv,radius,phi,theta,r,edge);
    return vec4(leaf,t);
}

vec4 closePads(vec3 eye,vec3 ray,vec4 hit) {
    if (palmView()>=1.0 || ray.y>=0.0 || eye.z>=2.31) { return hit; }
    float t = season();
    vec2 v = vec2(0.023*sin(t),0.013*cos(2.0*t));
    vec3 a = lilyCenter(0);
    vec4 h = nymphaea(eye,ray,vec3(a.x,0.005,a.z),vec2(0.29,0.219),1.59,hit);
    h = nymphaea(eye,ray,vec3(-1.911+v.x,0.003,0.673+v.y),vec2(0.279,0.327),2.17,h);
    h = nymphaea(eye,ray,vec3(-1.531-v.x,0.007,1.131-v.y),vec2(0.263,0.223),3.71,h);
    h = nymphaea(eye,ray,vec3(-1.949+v.x,0.003,1.467-v.y),vec2(0.209,0.237),0.91,h);
    h = nymphaea(eye,ray,vec3(-1.471+v.x,0.003,0.479+v.y),vec2(0.199,0.151),4.47,h);
    h = nymphaea(eye,ray,vec3(-2.43-v.x,0.007,0.353-v.y),vec2(0.181,0.231),3.11,h);
    return h;
}
vec3 surfaceLeaf(vec3 water, vec2 q, vec3 ray) {
    for (int k = 1; k < 5; k++) {
        vec2 d = (q-lilyCenter(k).xz)/vec2(0.249,0.231);
        float r = length(d);
        if (r<1.0) {
            float a = atan(d.y,d.x);
            float veins = grid(a*2.546479,0.041,0.029);
            float wet = bark(q*3.71).y;
            return vec3(0.061,0.11,0.007)*(wet+veins*0.31+0.49)*r+water*wet*0.11+vec3(0.23,0.31,0.041)*smoothstep(0.93,1.0,r);
        }
    }
    vec2 st = q*1.791;
    vec2 tile = floor(st);
    if (tile.y<3.0 && tile.x< -2.0) { return water; }
    float a = hashCell(ivec2(tile));
    float b = hashCell(ivec2(tile+vec2(3.0,29.0)));
    if (abs(tile.x+0.5)/1.791<1.37+0.49*b && a<0.939) { return water; }
    float size = 0.329+0.089*a;
    float t = season();
    vec2 uv = (fract(st)-vec2(0.5)+0.071*vec2(sin(t+17.0*a),cos(t+31.0*b)))/size;
    float r = length(uv);
    float phi = atan(uv.y,uv.x)+b*6.283185;
    float edge = 0.959+0.019*sin(11.0*phi)+0.019*cos(19.0*phi);
    if (r>edge || abs(sin(0.5*phi))<0.089*r) { return water; }
    float vein = grid(phi*2.864789,0.023,0.017);
    vec4 info = bark(q*3.91);
    float bead = smoothstep(0.651,0.731,info.y+0.091*info.w);
    vec3 c = mix(vec3(0.037,0.059,0.011),vec3(0.191,0.271,0.017),0.51*a+0.71*info.x);
    float l = 0.431+1.19*shadow(vec3(q.x,0.0,q.y));
    c *= (l+vein*0.241)*(0.47+1.11*info.y);
    c += mix(vec3(0.129,0.19,0.051),water,0.761)*(0.131+0.37*bead);
    c += vec3(1.21,0.971,0.731)*sq(info.w)*bead*l;
    vec3 cup = normalize(vec3(-uv.x*r,2.61,-uv.y*r));
    float dew = pow(sat(dot(reflect(ray,cup),sunDir())),63.0);
    return c+vec3(0.317,0.417,0.081)*smoothstep(0.863,1.0,r/edge)+vec3(0.173,0.231,0.067)*dew*l;
}

vec3 pondLeaf(vec3 water, vec2 q, vec3 ray) {
    float m = palmView();
    if (m>=1.0) { return water; }
    vec3 paint = surfaceLeaf(water,q,ray);
    if (m<=0.0) { return paint; }
    return mix(paint,water,m);
}



bool rootedPatch(vec2 site) {
    for (int i = 0; i<13; i++) {
        vec2 delta = lilyBase(i).xz-site;
        if (dot(delta,delta)<0.2916) { return true; }
    }
    return false;
}

// Recenter the ray on the leaf before solving. The near root may
// fall outside the rim or in the slit and expose the opposite lip.
vec4 waterCup(vec3 eye, vec3 ray, vec3 center, vec2 radius, float phi, vec4 under) {
    float mid = dot(center-eye,ray);
    if (mid< -0.34 || mid>under.a+0.34) { return under; }
    vec3 offset = eye+mid*ray-center;
    if (dot(offset,offset)>0.117) { return under; }
    vec2 v = offset.xz/radius;
    vec2 w = ray.xz/radius;
    float a = 0.017*dot(w,w);
    float b = 0.017*dot(v,w)-0.5*ray.y;
    float c = 0.017*dot(v,v)-offset.y;
    float disc = b*b-a*c;
    if (disc<=0.0) { return under; }
    float q = -b-sqrt(disc);
    if (b<0.0) { q=-b+sqrt(disc); }
    float t0 = c/q;
    float t1 = q/max(0.00000001,a);
    for (int j = 0; j<2; j++) {
        float u = min(t0,t1);
        if (j==1) { u=max(t0,t1); }
        float t = mid+u;
        if (t<=0.0001 || t>=under.a) { continue; }
        vec2 uv = v+u*w;
        float r = length(uv);
        if (r>1.017) { continue; }
        float theta = atan(uv.y,uv.x+0.00001)+phi;
        float edge = 0.981+0.019*sin(11.0*theta)+0.013*cos(19.0*theta);
        if (r>edge || abs(sin(theta*0.5))<0.083*r) { continue; }
        vec3 shade = padTint(eye+ray*t,ray,uv,radius,phi,theta,r,edge);
        if (eye.y<0.0) { shade*=vec3(0.61,0.49,0.31); }
        return vec4(shade,t);
    }
    return under;
}

vec4 padField(vec3 eye, vec3 ray, vec4 under) {
    if (abs(ray.y)<0.000001) { return under; }
    float base = -eye.y/ray.y;
    float cap = (0.035-eye.y)/ray.y;
    float lo = max(0.0,min(base,cap));
    float hi = min(under.a,max(base,cap));
    if (hi<=lo) { return under; }
    vec2 start = eye.xz+lo*ray.xz;
    vec2 endPoint = eye.xz+hi*ray.xz;
    float z0 = min(start.y,endPoint.y);
    float z1 = max(start.y,endPoint.y);
    vec4 h = under;
    float t = season();
    if (z0<1.74 && z1>0.087 && min(start.x,endPoint.x)< -1.17) {
        vec2 drift = vec2(0.023*sin(t),0.013*cos(2.0*t));
        h = waterCup(eye,ray,vec3(-1.911+drift.x,0.003,0.673+drift.y),vec2(0.279,0.327),2.17,h);
        h = waterCup(eye,ray,vec3(-1.531-drift.x,0.007,1.131-drift.y),vec2(0.263,0.223),3.71,h);
        h = waterCup(eye,ray,vec3(-1.949+drift.x,0.003,1.467-drift.y),vec2(0.209,0.237),0.91,h);
        h = waterCup(eye,ray,vec3(-1.471+drift.x,0.003,0.479+drift.y),vec2(0.199,0.151),4.47,h);
        h = waterCup(eye,ray,vec3(-2.43-drift.x,0.007,0.353-drift.y),vec2(0.181,0.231),3.11,h);
    }
    for (int i = 0; i<13; i++) {
        vec3 bud = lilyCenter(i);
        if (bud.z<z0-0.25 || bud.z>z1+0.25) { continue; }
        vec2 radius = vec2(0.249,0.231);
        float slit = 1.59+float(i)*2.399963;
        if (i==0) { radius=vec2(0.29,0.219); }
        h=waterCup(eye,ray,vec3(bud.x,0.003+0.002*(1.0-step(0.5,float(i))),bud.z),radius,slit,h);
        // Short stalk between the cup and the bobbing bloom.
        vec2 rel = bud.xz-eye.xz;
        float denom = max(0.0000001,dot(ray.xz,ray.xz));
        float mid = dot(rel,ray.xz)/denom;
        vec2 axis = rel-mid*ray.xz;
        float disc = 0.000121-dot(axis,axis);
        if (disc>0.0) {
            float dist = mid-sqrt(disc/denom);
            float y = eye.y+ray.y*dist;
            if (dist>0.0001 && dist<h.a && y>=0.003 && y<=bud.y+0.011) {
                h=vec4(0.157,0.197,0.019,dist);
            }
        }
    }
    // Only walk the cells touched inside the shallow pad layer.
    vec2 cell = floor(start*1.791);
    vec2 last = floor(endPoint*1.791);
    vec2 cellDir = 2.0*step(vec2(0.0),ray.xz)-vec2(1.0);
    vec2 hop = vec2(1.0)/max(abs(ray.xz)*1.791,vec2(0.0000001));
    vec2 boundary = (cell+max(cellDir,vec2(0.0))-start*1.791)*cellDir*hop;
    for (int j = 0; j<76; j++) {
        float a = hashCell(ivec2(cell));
        float b = hashCell(ivec2(cell+vec2(3.0,29.0)));
        bool gap = cell.y<3.0 && cell.y>= -2.0 && cell.x< -2.0;
        if (abs(cell.x+0.5)/1.791<1.37+0.49*b && a<0.939) { gap=true; }
        if (!gap) {
            vec2 drift = 0.071*vec2(sin(t+17.0*a),cos(t+31.0*b));
            vec2 q = (cell+vec2(0.5)-drift)/1.791;
            vec2 site = (cell+vec2(0.5))/1.791;
            vec2 wall = vec2(site.x,site.y-clamp(site.y,-9.519,16.451));
            if (dot(wall,wall)<sq(2.961) && !rootedPatch(site)) {
                float radius = (0.329+0.089*a)/1.791;
                h=waterCup(eye,ray,vec3(q.x,0.002,q.y),vec2(radius),b*6.283185,h);
            }
        }
        if (abs(last.x-cell.x)+abs(last.y-cell.y)<0.5 || lo+min(boundary.x,boundary.y)>h.a) { break; }
        if (cell.y==last.y || (cell.x!=last.x && boundary.x<boundary.y)) {
            cell=cell+vec2(cellDir.x,0.0);
            boundary=boundary+vec2(hop.x,0.0);
        } else {
            cell=cell+vec2(0.0,cellDir.y);
            boundary=boundary+vec2(0.0,hop.y);
        }
    }
    return h;
}

vec4 lotus(vec4 hit, vec3 eye, vec3 ray) {
    vec4 h = petals(hit,eye,ray);
    float m = palmView();
    if (m<=0.0 || eye.y>=0.0) { return h; }
    vec4 pads = padField(eye,ray,h);
    if (m>=1.0) { return pads; }
    return mix(h,pads,m);
}

vec4 floatingPads(vec3 eye, vec3 ray, vec4 under) {
    float m = palmView();
    if (m<=0.0 || ray.y>=0.0) { return under; }
    vec4 pads = padField(eye,ray,under);
    if (pads.a>=under.a) { return under; }
    vec4 direct = vec4(lightPath(eye,ray,pads),pads.a);
    if (m>=1.0) { return direct; }
    return mix(under,direct,m);
}

// Each ripple moves through a whole number of wavelengths per loop.
// Use the analytic wave slopes so that the reflection stays attached.

vec2 swell(vec2 q) {
    float t = season();
    float a = dot(q,vec2(7.13,33.1))+t*4.0;
    float b = dot(q,vec2(-16.41,41.47))-t*7.0;
    float c = dot(q,vec2(3.41,13.191))+t*2.0;
    float e = dot(q,vec2(-4.91,77.21))-t*11.0;
    float h = dot(q,vec2(27.71,58.031))+t*9.0;
    float x = -0.27*cos(a)+0.359*cos(b)-0.231*cos(c)+0.067*cos(e)-0.191*cos(h);
    float z = -1.251*cos(a)-0.911*cos(b)-0.891*cos(c)-1.031*cos(e)-0.401*cos(h);
    return vec2(x,z);
}
vec3 mirrorRay(vec3 p,vec3 ray,float d) {
    vec2 wave = swell(p.xz);
    vec3 n = normalize(vec3(wave.x*ripple,24.11+1.27*d,wave.y*ripple));
    vec3 r = reflect(ray,n);
    r.y = max(0.0001,r.y);
    r.z = mix(max(0.013,r.z),r.z,palmView());
    r = normalize(r);
    vec3 flatRay = vec3(ray.x,-ray.y,ray.z);
    float shift = length(r-flatRay)*d;
    return normalize(mix(flatRay,r,min(1.0,0.045/max(0.00001,shift))));
}
// Follow the refracted ray into the flooded aisle. The submerged
// encaustic pattern is fixed to the floor while the light ripples.
vec3 poolBed(vec3 p, vec3 ray, vec2 slope) {
    vec3 normal = normalize(vec3(slope.x*ripple,24.11,slope.y*ripple));
    vec3 bent = refract(ray,normal,0.752);
    vec2 q = p.xz+0.613*bent.xz/max(0.31,-bent.y);
    vec2 tile = q*2.19;
    vec2 cell = floor(tile);
    vec2 local = fract(tile)-vec2(0.5);
    float noise = hashCell(ivec2(cell));
    vec4 silt = bark(q*0.891+vec2(0.67,0.17));
    float flower = abs(length(abs(local)-vec2(0.119))-0.128);
    float border = max(abs(local.x),abs(local.y));
    float inlay = max((1.0-smoothstep(0.008,0.03,flower)),(1.0-smoothstep(0.011,0.037,abs(border-0.411))));
    vec3 stone = mix(vec3(0.039,0.089,0.057),vec3(0.093,0.137,0.061),noise);
    stone = mix(stone,vec3(0.249,0.219,0.111),inlay);
    stone *= 1.0-0.81*smoothstep(0.469,0.49,border);
    float scale = 1.0-smoothstep(0.01,0.17,silt.z);
    stone = mix(vec3(0.047,0.061,0.011),stone,scale);
    vec2 pattern = q+0.041*swell(q-vec2(0.11,0.19))*ripple;
    float caustic = abs(sin(pattern.x*11.3+pattern.y*7.5)+cos(pattern.y*17.9-pattern.x*3.7));
    vec3 sun = sunDir();
    float beam = shadow(vec3(q.x,0.0,q.y)+0.79*sun);
    return stone*(0.289+0.79*silt.x)*(0.41+beam*(0.81+2.93*bell(caustic*11.7)));
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float d = eye.y/max(0.000001,-ray.y);
    vec4 raw = texelFetch(arcadeTex,ivec2(uv*vec2(textureSize(arcadeTex,0))),0);
    vec4 direct = raw;
    if (raw.w<0.0) { direct.w = d; }
    vec4 hit = fern(ancient(direct,eye,ray),eye,ray);
    hit = closePads(eye,ray,hit);
    hit = lotus(hit,eye,ray);
    if (raw.w>=0.0 || d>hit.w) { return floatingPads(eye,ray,vec4(lightPath(eye,ray,hit),hit.w)); }
    vec3 p = eye+d*ray;
    vec3 r = mirrorRay(p,ray,d);
    vec3 virtualEye = p-d*r;
    vec4 reflected = fern(ancient(vec4(raw.rgb,-raw.w),virtualEye,r),virtualEye,r);
    reflected = lotus(reflected,virtualEye,r);
    float f = 0.197+0.771*pow(sat(1.0+ray.y),3.091);
    vec3 color = mix(vec3(0.017,0.041,0.009),lightPath(virtualEye,r,reflected),f);
    float line = pow(sat(dot(r,sunDir())),9.0);
    vec3 band = vec3(1.73,1.31,0.329)*line*shadow(p);
    vec2 slope = swell(p.xz);
    if (palmView()>0.0 && ray.y< -0.09) {
        float clearWater = smoothstep(0.09,0.49,-ray.y)*palmView();
        color += poolBed(p,ray,slope)*((1.0-f)*clearWater);
    }
    float curl = noise2(p.xz*vec2(10.11,4.719)+0.157*slope);
    float crest = sat(0.453*slope.y+0.691*curl-0.577+0.211*sin(17.89*p.x+0.217*slope.y));
    color *= vec3(0.739,0.783,0.617);
    color += band*(0.019+4.733*sq(crest)*(0.23+ripple));
    color += vec3(0.017,0.031,0.006)*sq(crest);
    return floatingPads(eye,ray,vec4(pondLeaf(color,p.xz,ray),d));
}

void main() { fragColor = draw(v_texCoord); }
