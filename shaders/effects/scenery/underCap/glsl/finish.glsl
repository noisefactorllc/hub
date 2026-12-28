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
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
uniform sampler2D worldTex;
uniform sampler2D beadsTex;
uniform sampler2D binsTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float phase() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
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

float sporeView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phase();
    float z = (approach-0.5)*1.131;
    return vec3(-0.133+0.761*(travel-0.5)+0.117*sin(2.0*t),0.611+0.381*altitude-0.091*cos(t),z);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3(-4.0,0.3,-9.0),vec3(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    float z = eye.z;
    float channel = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    float bank = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    vec2 mound = (eye.xz-vec2(1.61,4.43))*vec2(1.091,1.37);
    float floorY = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    float tall = 1.0-smoothstep(0.67,1.439,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.271*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.033*sin(t+0.171)+0.013*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.891-0.151*tall),-0.177+0.077*(altitude-0.5)-0.041*cos(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.043-0.171*tall-0.091*(0.5-travel));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec4 kernel(float f) {
    float g = 1.0-f;
    return vec4(-0.5*f*g*g, g*(1.0+f*(1.0-1.5*f)), f*(1.0+g*(1.0-1.5*g)), -0.5*g*f*f);
}
vec4 reconstruct(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    vec2 p = uv*vec2(size)-vec2(0.5);
    ivec2 base = ivec2(floor(p));
    vec4 wx = kernel(fract(p.x));
    vec4 wy = kernel(fract(p.y));
    vec3 v = vec3(0.0);
    vec3 hi = vec3(0.0);
    vec3 lo = vec3(100.0);
    for (int j = 0; j < 4; j++) {
        for (int i = 0; i < 4; i++) {
            ivec2 pos = clamp(base+ivec2(i-1,j-1),ivec2(0),size-ivec2(1));
            vec3 c = texelFetch(worldTex,pos,0).rgb;
            if (i > 0 && i < 3 && j > 0 && j < 3) {
                lo = min(lo,c);
                hi = max(hi,c);
            }
            v += c*wx[i]*wy[j];
        }
    }
    float z = texelFetch(worldTex,clamp(ivec2(p+vec2(0.5)),ivec2(0),size-ivec2(1)),0).a;
    return vec4(clamp(v,lo,hi),z);
}

// Young bracken within the near focal plane. Bend the rachis before
// measuring the individual pinnae and integrate their edges over the pupil.
vec3 frond(vec3 light, vec2 pos, float t, float layer) {
    vec2 p = pos;
    float reach = 0.891+0.041*sin(t+layer);
    p.y -= 0.114*sin(p.x*3.371+layer*0.43)+0.045*sin(t*2.0+p.x*1.871);
    float x = p.x-0.62*abs(p.y)-0.31*p.y*p.y;
    if (x < -0.51 || x > reach+0.09 || abs(p.y)>0.371) { return light; }
    float k = x*11.71+0.31*(2.0*step(0.0,p.y)-1.0);
    float row = floor(k);
    float rand = hashCell(ivec2(vec2(row+11.0,23.0+2.0*layer+2.0*step(0.0,p.y)-1.0)));
    float width = 1.0-smoothstep(0.19,reach,x);
    float span = (0.237+0.147*rand)*width+0.006;
    float u = abs(p.y)/span;
    float offset = fract(k)-0.5+0.077*sin(11.71*u+row);
    float blade = 0.379*(1.0-u*u)*(0.83+0.17*rand);
    float coc = 0.004+0.021*aperture;
    float d = max((abs(offset)-blade)*0.081,abs(p.y)-span);
    float spine = abs(p.y)-0.007*width;
    float mask = 1.0-smoothstep(-coc,coc,min(d,spine));
    mask *= (1.0-smoothstep(0.31,0.371,abs(p.y)))*(1.0-smoothstep(reach-0.041,reach,x))*smoothstep(-0.51,-0.25,x);
    float speck = bell(6.0*offset)*bell((u-0.53)*9.0)*dew;
    float gold = (0.23+0.77*rand)*sat(u)*sat(0.53+offset);
    vec3 col = mix(vec3(0.007,0.011,0.001),vec3(0.311,0.307,0.047),gold);
    col += vec3(0.61,0.479,0.133)*speck;
    float rim = bell(d*57.11)*width;
    col += vec3(0.271,0.217,0.051)*rim*rand;
    float bead = length(vec2(offset*0.071,(u-0.31-0.317*rand)*span));
    float radius = (0.011+0.013*aperture)*sqrt(width);
    float disc = (1.0-smoothstep(0.491*radius,0.003+radius,bead))*sq(rand);
    col += vec3(1.71,1.311,0.71)*disc*dew;
    return mix(light,col,0.997*mask);
}

// Trace both refractions through the bead. The ray leaving the rear
// interface samples the deflected backdrop, retaining off-axis highlights.
vec4 pearl(vec3 eye, vec3 ray, vec4 field, vec2 uv, bool spatial) {
    float best = field.a;
    vec3 n = vec3(0.0);
    float size = 0.0;
    if (!spatial) {
        ivec2 authored = ivec2(floor(24.0*ray.xy/max(ray.z,0.01)+vec2(48.0,16.0)));
        if (authored.x<0 || authored.x>=96 || authored.y<0 || authored.y>=88) { return field; }
    }
    vec3 axis = abs(ray);
    vec3 p = ray;
    int face = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; face=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; face=2; }
    int row = 0;
    if (p.z<0.0) { row=1; }
    vec2 local = (p.xy/abs(p.z)+vec2(1.0))*12.0;
    ivec2 tile = clamp(ivec2(local),ivec2(0),ivec2(23))+ivec2(face*24,row*24);
    int groups = 3;
    if (spatial) { groups=7; }
    for (int k = 0; k < groups; k++) {
        vec4 words = texelFetch(binsTex,tile+ivec2(72*k,0),0);
        if (dot(words,vec4(1.0)) < 0.5) { continue; }
        for (int c = 0; c < 4; c++) {
            uint bits = uint(words[c]);
            for (int j = 0; j < 14; j++) {
                if (bits == 0u) { break; }
                int i = k*56+c*14+int(log2(float(bits & (0u-bits)))+0.1);
                bits = bits & (bits-1u);
                vec4 bead = texelFetch(beadsTex,ivec2(i,0),0);
                vec3 q = bead.xyz-eye;
                float d = dot(q,ray);
                if (d+bead.w<=0.0 || d-bead.w >= best) { continue; }
                vec3 sep = q-d*ray;
                float disc = bead.w*bead.w-dot(sep,sep);
                if (disc < 0.0) { continue; }
                float root = sqrt(disc);
                if (spatial && d-root<0.001 && d+root>0.001 && d+root<best) {
                    best=d+root;
                    n=(sep-ray*root)/bead.w;
                    size=bead.w;
                }
                if (((!spatial && d-root>0.041) || (spatial && d-root>=0.001)) && d-root<best) {
                    best = d-root;
                    n = (-sep-ray*root)/bead.w;
                    size = bead.w;
                }
            }
        }
    }
    if (size <= 0.0 || dew <= 0.001) { return field; }
    vec3 sun = normalize(vec3(-0.617,0.641,0.997));
    vec3 inside = refract(ray,n,0.751);
    vec3 back = n-2.0*dot(n,inside)*inside;
    vec3 outRay = refract(inside,-back,1.33156);
    vec3 reflected = reflect(ray,n);
    vec2 off = (outRay.xy-ray.xy)*min(resolution.y,resolution.x*1.271)/resolution;
    if (spatial) {
        vec3 xAxis = normalize(viewRay(vec2(0.75,0.5))-viewRay(vec2(0.25,0.5)));
        vec3 yAxis = normalize(viewRay(vec2(0.5,0.75))-viewRay(vec2(0.5,0.25)));
        vec3 change = outRay-ray;
        off=vec2(dot(change,xAxis),dot(change,yAxis))*min(resolution.y,resolution.x*1.271)/(resolution*max(0.091,rigFov()));
    }
    ivec2 edge = ivec2(textureSize(worldTex,0))-ivec2(1);
    vec2 coord = clamp(uv+off*0.143,vec2(0.0),vec2(1.0));
    vec3 through = texelFetch(worldTex,ivec2(coord*vec2(edge)),0).rgb;
    float f = 0.071+0.781*pow(1.0-sat(dot(n,-ray)),3.91);
    vec3 light = mix(0.871*through+vec3(0.091,0.063,0.071),vec3(0.911,0.731,1.311),f);
    light += vec3(8.111,4.31,1.37)*pow(sat(dot(sun,outRay)),19.0);
    light += vec3(11.71,8.31,5.71)*pow(sat(dot(sun,reflected)),23.71);
    light += vec3(1.77,1.141,0.641)*smoothstep(0.91,0.99,reflected.y);
    return vec4(mix(field.rgb,light,smoothstep(0.01,0.471,dew)),best);
}

vec3 spores(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int i = 0; i < 13; i++) {
        float id = float(i);
        float z = 0.671+0.631*id;
        float d = (z-eye.z)/max(ray.z,0.07);
        if (d < 0.17 || d > depth) { continue; }
        vec2 q = eye.xy+d*ray.xy;
        float bank = q.y+q.x*0.53+0.147*sin(1.97*q.x+z+t);
        float stream = bell(2.19*(bank-1.591-0.33*sin(t+z)));
        float size = 0.063+0.103*hashCell(ivec2(vec2(id,7.0)));
        vec2 p = (q+vec2(0.671*cos(t+id),0.29*sin(t+id)+0.071*cos(t+q.x)))/size;
        vec2 cell = floor(p);
        float a = hashCell(ivec2(cell));
        float b = hashCell(ivec2(cell+vec2(7.0,31.0)));
        vec2 delta = fract(p)-vec2(0.131)-vec2(a,b)*0.741;
        float blur = min(0.061,0.0047*abs(d-2.1-4.71*focus));
        float radius = 0.00139+0.00153*a+blur*0.37;
        float r = length(delta)*size/radius;
        float fade = smoothstep(0.17,0.691,d)*smoothstep(0.0,0.127,depth-d);
        float flicker = 0.461+0.53*sin(4.0*t+71.0*b);
        float weight = (0.019+stream*2.319*bell((ray.x+0.319)*3.71))*fade*sq(flicker)/(1.0+blur*91.71);
        light += mix(vec3(0.761,0.671,1.73),vec3(2.711,1.169,0.31),a)*weight*bell(r);
    }
    return light*drift;
}

// A ray visits only the drifting cells it actually crosses. Spore
// centres and their soft discs stay within those cells throughout flight.
vec3 airborne(vec3 eye, vec3 ray, float depth, float t) {
    float limit = min(depth,8.41);
    if (limit<=0.17 || drift<=0.0) { return vec3(0.0); }
    vec3 light = vec3(0.0);
    float pitch = 0.311;
    vec3 breeze = vec3(0.671*cos(t),0.29*sin(t),0.371*cos(t-0.73));
    vec3 sway = vec3(sin(t),cos(2.0*t),sin(2.0*t+0.731));
    vec3 origin = (eye+breeze)/pitch;
    vec3 cell = floor(origin);
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 hop = vec3(pitch)/max(abs(ray),vec3(0.000001));
    vec3 edge = (cell+max(direction,vec3(0.0))-origin)*direction*hop;
    for (int i = 0; i<50; i++) {
        vec2 key = cell.xy+cell.z*vec2(137.0,73.0);
        float a = hashCell(ivec2(key));
        float b = fract(171.119*a);
        vec3 shift = vec3(a,b,fract(3117.71*a))-vec3(0.5);
        vec3 pos = (cell-origin+vec3(0.5)+shift*0.519+sway*shift.yzx*0.091)*pitch;
        float d = dot(ray,pos);
        if (d>0.17 && d<limit) {
            vec3 sep = pos-d*ray;
            float r2 = dot(sep,sep);
            if (r2<0.00336) {
                vec3 q = eye+pos;
                float bank = q.y+0.979*sin(0.541*q.x)+0.147*sin(1.97*q.x+q.z+t);
                float stream = bell(2.19*(bank-1.591-0.33*sin(t+q.z)));
                float blur = min(0.061,0.0047*abs(d-2.1-4.71*focus));
                float radius = 1.67*(0.00139+0.00153*a+blur*0.37);
                float fade = smoothstep(0.17,0.691,d)*smoothstep(0.0,0.127,depth-d);
                fade *= (1.0-smoothstep(7.03,8.41,d))*(1.0-smoothstep(0.00191,0.00336,r2));
                float flicker = 0.461+0.53*sin(4.0*t+71.0*b);
                float glint = 0.23+0.77*bell((ray.x+0.319)*3.71);
                float weight = (0.019+stream*2.319*glint)*fade*sq(flicker)/(1.0+blur*91.71);
                light += mix(vec3(0.761,0.671,1.73),vec3(2.711,1.169,0.31),a)*weight*exp(-r2/sq(radius));
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=limit) { break; }
        if (edge.x<=edge.y && edge.x<=edge.z) {
            cell.x+=direction.x;
            edge.x+=hop.x;
        } else if (edge.y<=edge.z) {
            cell.y+=direction.y;
            edge.y+=hop.y;
        } else {
            cell.z+=direction.z;
            edge.z+=hop.z;
        }
    }
    return light*drift;
}

// Stems emerge from the substrate and meet the wind-bent leaf midrib.
vec4 fernStem(vec3 eye, vec3 ray, vec3 a, vec3 b, vec4 under) {
    vec3 axis = b-a;
    vec3 delta = a-eye;
    vec3 ortho = axis-ray*dot(ray,axis);
    float s = sat(-dot(delta,ortho)/max(0.0000001,dot(ortho,ortho)));
    vec3 offset = delta+axis*s;
    float d = dot(offset,ray);
    if (d<=0.003 || d>=under.a) { return under; }
    vec3 gap = offset-d*ray;
    float width = 0.017-0.009*s;
    float radius = length(gap);
    if (radius>width) { return under; }
    vec3 stem = vec3(0.091,0.107,0.019)*(0.39+0.731*sat(1.0-radius/width));
    return vec4(stem,d);
}

vec3 bracken(vec3 light, vec3 eye, vec3 ray, float depth, float t) {
    vec4 h = vec4(light,depth);
    for (int i = 0; i<2; i++) {
        float layer = float(i);
        float signY = 1.0-2.0*layer;
        vec3 anchor = vec3(-1.661,1.773,1.311);
        vec2 tangent = normalize(vec2(1.0,0.143));
        float tilt = -0.041;
        if (i==1) {
            anchor=vec3(1.291,0.503,1.311);
            tangent=normalize(vec2(-1.0,0.217));
            tilt=-0.091;
        }
        vec2 normal = vec2(-tangent.y,tangent.x);
        float foot = -0.351;
        float bend = 0.114*sin(foot*3.371+layer*0.43)+0.045*sin(t*2.0+foot*1.871);
        vec2 node = turn(vec2(foot,bend),tilt)*1.311;
        vec3 tip = anchor+vec3(tangent.x*node.x,node.y*signY,tangent.y*node.x);
        vec3 root = vec3(tip.x-0.177*tangent.x,0.027,tip.z-0.331);
        h=fernStem(eye,ray,root,tip,h);
        float rate = dot(ray.xz,normal);
        if (abs(rate)<0.00001) { continue; }
        float d = dot(anchor.xz-eye.xz,normal)/rate;
        if (d<=0.003 || d>=h.a) { continue; }
        vec3 offset = eye+d*ray-anchor;
        vec2 q = turn(vec2(dot(offset.xz,tangent),offset.y*signY)/1.311,-tilt);
        if (q.x< -0.511 || q.x>1.337 || abs(q.y)>0.551) { continue; }
        vec3 leaf = frond(h.rgb,q,t,layer);
        h=vec4(mix(h.rgb,leaf,smoothstep(0.003,0.057,d)),h.a);
    }
    return h.rgb;
}
vec4 finishView(vec2 uv, vec4 src, bool spatial) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 drop = pearl(camera(),viewRay(uv),src,uv,spatial);
    vec3 light = drop.rgb;
    float plane = 2.1+4.71*focus;
    float coc = min(9.0,abs(1.0/max(0.171,src.a)-1.0/plane)*mix(23.71,14.91,smoothstep(9.0,21.0,src.a)))*aperture;
    float w = 1.0;
    ivec2 edge = ivec2(textureSize(worldTex,0))-ivec2(1);
    if (coc > 0.59 && drop.a >= src.a) {
        for (int i = 1; i < 18; i++) {
            float k = float(i);
            vec2 uv2 = vec2(cos(k*2.399963),sin(k*2.399963))*coc*sqrt(k/17.0);
            vec4 nearC = texelFetch(worldTex,clamp(pixel+ivec2(round(uv2)),ivec2(0),edge),0);
            float trust = smoothstep(-0.147,0.0,(nearC.a-src.a)/max(src.a,0.13));
            trust *= 1.0+smoothstep(0.731,2.311,nearC.r)*sat(3.711-src.a);
            light += trust*nearC.rgb;
            w += trust;
        }
    }
    if (spatial) {
        vec3 eye = camera();
        vec3 dir = viewRay(uv);
        vec3 lit = bracken(light/w,eye,dir,drop.a,phase());
        return vec4(expose(lit+airborne(eye,dir,drop.a,phase())),1.0);
    }
    vec3 col = light/w+spores(camera(),viewRay(uv),drop.a,phase());
    vec3 ray = viewRay(uv);
    vec2 q = ray.xy/max(0.07,ray.z)+0.197*(camera().xy-vec2(-0.13,0.81));
    q *= 1.0-0.09*camera().z;
    if (q.x < 0.13 && q.y > 0.109) { col = frond(col,turn(q-vec2(-1.171,0.737),0.041),phase(),0.0); }
    if (q.x > -0.13 && q.y < 0.53) { col = frond(col,turn(vec2(1.091,-0.229)-q,0.091),phase(),1.0); }
    return vec4(expose(col),1.0);
}


vec4 draw(vec2 uv) {
    vec4 src = reconstruct(uv);
    float motion = sporeView();
    if (motion<=0.0) { return finishView(uv,src,false); }
    vec4 moved = finishView(uv,src,true);
    if (motion>=1.0) { return moved; }
    return mix(finishView(uv,src,false),moved,motion);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
