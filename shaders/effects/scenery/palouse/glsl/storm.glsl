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
uniform float twist;
uniform float lightning;
uniform float sunbreak;
uniform float wind;
uniform float focus;
uniform float motes;
uniform sampler2D vaporTex;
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

bool moved;
float viewShift;
float openArc() {
    if (!rigChanged()) { return 0.0; }
    float moveBy = length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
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

vec3 viewRay(vec2 uv) {
    float t = 6.28318531*fract(time);
    vec2 plane = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.42);
    if (moved) { plane *= rigFov(); }
    plane = turn(plane,0.019*sin(t)+0.007*cos(3.0*t));
    vec2 yz = turn(vec2(plane.y,0.986),-0.084+0.039*(altitude-0.5)+0.014*sin(2.0*t));
    vec2 xz = turn(vec2(plane.x,yz.y),0.081*(travel-0.5)-0.028*cos(t)+0.254*(1.0-smoothstep(0.637,1.32,resolution.x/resolution.y)));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!moved) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));

}
float pulse(float phase) {
    float p = abs(fract(phase+0.5)-0.5);
    return exp(-187.0*p)+0.57*exp(-371.0*abs(p-0.021));
}
float strike() {
    return lightning*(pulse(fract(time)-0.002)+0.81*pulse(fract(time)-0.639));
}

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Sample a periodic volume along the descent vector, keeping each fall streak on its own slant.
vec3 drySlot(vec2 s, float t) {
    float phase = fract(time);
    vec2 p = turn(s,0.162)*vec2(1.02,2.7);
    vec3 air = vec3(p.x,p.y,phase);
    float large = volumeAt(air+vec3(0.23,0.21,0.13)).x;
    float curl = volumeAt(air*vec3(3.7,3.1,1.0)+vec3(0.0,0.22*large,0.0)).x;
    float billow = 0.65*large+0.35*curl-0.49;
    float angle = s.x-0.268*s.y+0.029*sin(s.x*6.6+t)+0.027*billow;
    float swath = volumeAt(vec3(1.7*angle,0.376*s.y+0.07*sin(t),0.39)).x;
    float rain = volumeAt(vec3(6.3*angle,0.91*s.y+phase,0.81)).x;
    float streak = volumeAt(vec3(37.0*angle,2.1*s.y+2.0*phase,0.69)).x;
    float veil = volumeAt(vec3(83.0*angle,4.1*s.y+4.0*phase,0.09)).x;
    float shower = 0.31*rain+0.26*streak+0.19*veil+0.24*swath;
    float curtain = smoothstep(-0.39,0.261,s.x)*(1.0-smoothstep(0.51,0.788,s.x));
    float solar = length((s-vec2(0.881,0.041))*vec2(0.83,1.85));
    float horizon = exp(-14.1*abs(s.y+0.019));
    vec3 amber = vec3(2.95,1.82,0.64)*(0.37+1.05*sunbreak);
    vec3 col = vec3(0.106,0.138,0.148)*(0.78+0.39*large);
    col += amber*exp(-6.9*solar)*(0.52+0.43*rain)+vec3(3.85,2.95,1.45)*sunbreak*exp(-18.0*solar);
    col += vec3(0.33,0.252,0.149)*(0.31+0.66*sunbreak)*horizon;
    float gap = smoothstep(0.472,0.916,s.x);
    float bars = volumeAt(vec3(s.x*2.46,s.y*23.0+0.261*large,phase)).x;
    col *= 1.0-gap*0.91*smoothstep(0.47,0.681,bars)*smoothstep(0.014,0.116,s.y);
    float caul = 0.131+0.034*sin(4.4*s.x)+0.094*gap+0.246*billow;
    float underside = s.y-caul;
    float scud = volumeAt(air*vec3(8.6,11.8,2.0)+vec3(0.0,1.1*billow,0.0)).x;
    float folds = underside+0.084*(scud-0.51);
    float body = smoothstep(-0.128,0.061,folds);
    vec3 cloud = vec3(0.017,0.033,0.043)*(0.95+1.6*billow+0.6*scud);
    float jade = exp(-sq((folds-0.027)*10.0)-sq((s.x+0.042)*2.73));
    cloud += vec3(0.052,0.216,0.202)*jade*sq(sat(0.59+2.2*billow+1.2*(scud-0.47)));
    float rim = smoothstep(0.31,0.93,s.x)*exp(-sq(10.6*folds));
    cloud += vec3(0.24,0.157,0.119)*rim*(0.54+0.55*scud)*sunbreak;
    col = mix(col,cloud,body);
    vec3 mist = mix(vec3(0.029,0.047,0.054),vec3(0.281,0.267,0.227),smoothstep(0.16,0.76,shower));
    float sheet = curtain*(1.0-smoothstep(-0.087,0.054,folds))*(0.09+0.84*smoothstep(0.24,0.7,swath));
    col = mix(col,mist,0.71*sheet);
    col += vec3(0.147,0.159,0.143)*sq(veil)*rain*sheet;
    vec2 storm = vec2(s.x+0.243,1.971*(s.y-0.219-0.19*(s.x+0.243)));
    float dist = length(storm);
    vec2 rot = turn(storm,0.877*dist+t);
    vec3 airfoil = vec3(rot.x,rot.y,dist*0.914);
    float wave = volumeAt(airfoil*1.48).x;
    float tube = dist+0.217*(wave-0.51)+0.153*billow;
    vec2 roll = volumeAt(airfoil*5.81+vec3(0.129*wave,0.737*tube,0.0));
    vec2 lace = volumeAt(airfoil*18.61+vec3(0.29*roll.x,0.61*tube,0.11*wave));
    float edge = tube+0.079*(roll.x-0.49)+0.031*(lace.x-0.47);
    float crest = exp(-sq(10.7*(edge-0.643)));
    float hollow = exp(-sq(8.1*(tube-0.534)));
    float foldsLit = sat(0.49+0.83*(wave-0.52)+0.93*(roll.x-0.5)-0.079*roll.y-0.044*lace.y);
    float glint = pow(sat(0.5+0.86*storm.x+0.36*storm.y),1.5);
    vec3 high = vec3(0.021,0.034,0.039)*(0.37+wave+0.63*lace.x+1.11*billow);
    high += vec3(0.087,0.124,0.128)*sq(foldsLit)*glint*(0.37+2.18*crest);
    high += vec3(0.033,0.163,0.137)*glint*hollow*(0.39+0.66*wave);
    float cut = s.y-0.109-0.271*sq(s.x+0.182)+0.19*billow+0.091*(roll.x-0.5)+0.046*(lace.x-0.5);
    float shelf = smoothstep(-0.03,0.041,cut);
    float crossWind = s.y-0.12*s.x-0.23*sq(s.x+0.21);
    vec3 inflow = vec3(1.31*s.x+phase,6.19*crossWind+0.62*billow,0.13);
    float scudBar = volumeAt(inflow).x;
    vec2 rag = volumeAt(6.0*inflow+vec3(0.39*scudBar));
    float broken = smoothstep(0.447,0.681,scudBar+0.29*(rag.x-0.5));
    float shaft = exp(-sq(8.91*(crossWind-0.167)));
    vec3 streaks = vec3(0.029,0.046,0.05)*(0.54+0.93*rag.x-0.029*rag.y);
    high = mix(high,streaks,0.69*broken*shaft);
    return mix(col,high,shelf*(1.0-0.68*gap));
}
// The vorticity axis leans east. Integrate near-to-far across each lifted, rolled lip.
// Horizontal slices rotate in depth, so cloudlets grow over the crest and curl underneath.
vec3 collar(vec2 s, float t, float tier, vec3 bg) {
    vec2 center = vec2(-0.373+0.034*tier,0.208+0.069*tier);
    float radius = 0.224+0.144*tier;
    float thick = 0.039+0.009*tier;
    vec2 offset = turn(s-center,-0.078-0.033*tier);
    float x = offset.x;
    float y = offset.y-0.022*sq(x/radius)-0.006*sin(13.1*x+0.44*sin(t)+tier);
    float tilt = 0.377;
    float bound = radius+3.64*thick;
    if (abs(x)>bound || y < -2.14*thick || y > tilt*radius+2.36*thick) { return bg; }
    float farEdge = sqrt(max(0.0,sq(bound)-sq(x)));
    float z0 = min(farEdge,(y+1.88*thick)/tilt);
    float z1 = max(-0.024,(y-1.88*thick)/tilt);
    if (z0<=z1) { return bg; }
    float roll = t+0.511*tier;
    vec2 v = vec2(cos(roll),sin(roll));
    float arc = sqrt(sat(1.0-sq(x/radius)));
    float eta = y-tilt*radius*arc;
    vec3 vapor = vec3(1.36*x+fract(time),2.16*eta,tier*0.14+0.341*arc);
    float shred = volumeAt(vapor).x;
    vec2 silk = volumeAt(vapor*vec3(3.0,7.0,2.0)+vec3(0.213*shred)).xy;
    float lined = 0.49+0.51*sin(259.0*eta+4.97*shred+2.93*silk.x-2.0*t);
    float enter = 0.0;
    vec3 outLight = vec3(0.0);
    float stepZ = (z0-z1)*0.1;
    float rim = smoothstep(-0.83,0.76,x/radius);
    float lip = exp(-sq((y-tilt*radius+0.091)/0.039));
    float fill = sat(1.1-length(vec2(x/radius,y/(tilt*radius+0.009))));
    vec3 body = mix(vec3(0.017,0.028,0.031),vec3(0.049,0.099,0.098),rim);
    body += vec3(0.035,0.137,0.127)*lip*rim*sat(tier);
    float hollow = exp(-sq(9.1*(fill-0.086)));
    body += vec3(0.051,0.184,0.167)*rim*hollow*sat(tier);
    vec3 col = mix(bg,body,smoothstep(0.007,0.216,fill)*smoothstep(-1.71,0.08,y/thick));
    for (int i = 0; i < 10; i++) {
        float z = z0-(float(i)+0.48)*stepZ;
        vec2 p = vec2(x,z);
        float r = length(p);
        float u = (r-radius)/thick;
        float h = (y-tilt*z)/thick;
        float wall = length(vec2(u*0.531,h));
        if (wall > 1.92) { continue; }
        vec2 q = vec2(x*v.x-z*v.y,x*v.y+z*v.x);
        vec3 a = vec3(q.x,0.81*y,q.y)*(2.81-0.29*tier)+vec3(0.187*tier,0.029*u,0.024*h);
        vec2 puff = volumeAt(a);
        vec2 fold = volumeAt(3.94*a+vec3(0.141*puff.x,0.167*puff.x,0.0));
        float height = 0.94-wall+1.21*(puff.x-0.48)+0.581*(fold.x-0.495);
        float density = smoothstep(-0.17,0.23,height)*smoothstep(-0.024,0.074,z)*(1.0-smoothstep(1.192,1.913,wall));
        if (density < 0.001) { continue; }
        vec2 detail = volumeAt(a*13.9+vec3(0.37*fold.x));
        float edge = sat(0.34+0.37*x/radius+0.26*h-0.152*puff.y-0.06*fold.y-0.021*detail.y);
        float inside = exp(-2.11*max(0.0,height));
        float silver = (0.28+0.72*rim)*sq(edge)*(0.36+0.96*inside)*(0.32+1.09*detail.x);
        vec3 lobe = vec3(0.022,0.033,0.037)*(0.51+0.77*fold.x+0.6*detail.x);
        lobe += mix(vec3(0.314,0.282,0.221),vec3(0.349,0.389,0.378),sat(0.65*tier))*silver;
        lobe += vec3(0.006,0.037,0.035)*rim*lip*(0.36+0.71*inside)*sat(tier);
        float weight = (1.0-enter)*(1.0-exp(-density*stepZ*66.0));
        enter += weight;
        outLight += weight*lobe;
        if (enter > 0.992) { break; }
    }
    float trough = smoothstep(-1.37,-0.43,eta/thick)*(1.0-smoothstep(0.21,1.14,eta/thick));
    vec3 tonal = vec3(0.141,0.167,0.149)*(0.39+0.57*rim)*(0.54+0.46*silk.x)*shred;
    float wrap = trough*arc*enter;
    vec3 result = col*(1.0-enter)+outLight;
    float lipFade = smoothstep(0.01,0.91,(bound-abs(x))/thick)*smoothstep(-1.69,-0.79,y/thick)*(1.0-smoothstep(1.21,2.33,(y-tilt*radius)/thick));
    return mix(bg,result*(1.0-0.29*wrap*lined)+tonal*wrap*(0.71+0.59*lined),lipFade);
}
float toe() {
    return -0.458+0.074*(twist-0.5);
}

vec3 funnel(vec2 s, vec3 bg, float t) {
    float h = s.y+0.039+0.018*(1.0-smoothstep(-0.01,0.111,s.y));
    if (h < -0.027 || h > 0.377) { return bg; }
    float center = toe()+0.126*h+0.619*sq(h);
    center += (0.0033+0.014*h)*sin(24.0*h+2.0*t)+0.0068*sin(9.0*h-3.0*t);
    float radius = max(0.013,0.014+0.176*h+4.82*h*h*h)*(0.767+0.446*twist);
    float x = (s.x-center)/radius;
    if (abs(x) > 1.56) { return bg; }
    float rise = log(max(0.029,h+0.079));
    float a = rise*2.23-2.0*t;
    vec2 spin = vec2(cos(a),sin(a));
    float band = 36.61*rise-4.0*t-1.13*x;
    float optical = 0.0;
    vec3 light = vec3(0.0);
    for (int i = 0; i < 15; i++) {
        float z = 1.451-0.192*float(i);
        float r = length(vec2(x,z));
        if (r > 1.57) { continue; }
        vec2 rotor = spin*x+vec2(-spin.y,spin.x)*z;
        vec3 p = vec3(0.707*rotor.x,1.81*rise-fract(time),0.707*rotor.y);
        vec2 n = volumeAt(p);
        vec2 m = volumeAt(p*4.0+vec3(0.271*n.x));
        float rib = sin(band+0.79*z+1.94*n.x+0.87*m.x);
        float d = 0.94-r+0.63*(n.x-0.5)+0.39*(m.x-0.5)+0.069*rib;
        float fog = smoothstep(-0.113,0.21,d);
        if (fog < 0.001) { continue; }
        vec2 dust = volumeAt(p*11.0+vec3(0.19*m.x));
        float side = sat(0.47+0.43*x+0.16*z-0.05*n.y-0.091*m.y-0.031*dust.y);
        float sun = sq(side)*exp(-2.7*max(0.0,d))*(0.763+0.356*rib+0.53*(dust.x-0.5));
        vec3 ash = mix(vec3(0.36,0.241,0.16),vec3(0.178,0.203,0.193),smoothstep(0.013,0.23,h));
        ash += vec3(0.364,0.256,0.118)*sq(sat(x+0.12))*(0.45+0.62*sunbreak);
        vec3 tint = ash*(0.071+0.063*m.x+0.033*rib+1.177*sun);
        float weight = (1.0-optical)*fog;
        light += tint*weight;
        optical += weight;
        if (optical > 0.99) { break; }
    }
    float fade = smoothstep(-0.015,0.009,h)*(1.0-smoothstep(0.187,0.352,h))*(1.0-smoothstep(1.27,1.559,abs(x)));
    return mix(bg,bg*(1.0-optical)+light,fade);
}
vec3 touchdown(vec2 s, float t, vec3 bg) {
    vec2 p = (s-vec2(toe(),-0.033))*vec2(3.71,17.1);
    if (dot(p,p)>5.0) { return bg; }
    vec3 mist = vec3(p.x*0.71,p.y*0.28-fract(time),p.y*0.12);
    vec2 grit = volumeAt(mist);
    vec2 rolling = volumeAt(mist*3.0+vec3(0.27*grit.x));
    float plume = exp(-1.14*dot(p,p))*(0.14+0.73*smoothstep(0.31,0.82,grit.x+0.39*rolling.x))*(1.0-smoothstep(4.0,5.0,dot(p,p)));
    vec3 dust = vec3(1.15,0.734,0.386)*(0.141+0.621*sq(grit.x)+0.61*sq(rolling.x)-0.029*rolling.y);
    float gritHalo = exp(-sq(p.x*3.6)-sq(1.76*p.y));
    return mix(bg,dust,plume)+vec3(0.131,0.079,0.033)*gritHalo*sq(1.21-grit.x);
}
vec3 shelfLight(vec2 s, float t, bool facing) {
    vec3 col = drySlot(s,t);
    if (facing) {
        for (int i = 0; i < 3; i++) {
            col = collar(s,t,2.0-float(i),col);
        }
    }
    if (s.y < 0.011) {
        float hills = fbm(vec2(s.x*17.0,56.0));
        float haze = 1.0-smoothstep(-0.002,0.001,s.y+0.041-0.017*hills);
        col = mix(col,vec3(0.094,0.119,0.143)*(0.76+0.43*hills),haze);
    }
    if (facing) {
        col = funnel(s,col,t);
        col = touchdown(s,t,col);
        float flash = exp(-6.7*length(s-vec2(0.51,0.161)));
        col += vec3(0.201,0.223,0.337)*strike()*flash;
    }
    return col;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    viewShift = openArc();
    float t = 6.28318531*fract(time);
    vec3 ray = viewRay(uv);
    vec2 s = ray.xy/max(0.24,ray.z);
    if (s.y < -0.118) { return vec4(0.12,0.154,0.16,1.0); }
    if (viewShift==0.0) { return vec4(shelfLight(s,t,true),1.0); }
    float horiz = max(0.00001,length(ray.xz));
    float yaw = 0.0;
    if (horiz>0.00001) { yaw = atan(ray.x,ray.z); }
    float turnBy = max(abs(yaw)-0.872664626,0.0);
    if (turnBy>0.0) {
        float x = 1.19175359+2.42027663*turnBy;
        float stretch = 1.55572383+0.46*(1.0-exp(-4.0*turnBy));
        s = mix(s,vec2(sign(yaw)*x,ray.y*stretch/horiz),viewShift);
    }
    float pole = viewShift*smoothstep(0.573576,0.866025,ray.y);
    vec3 col = vec3(0.0);
    if (pole<1.0) {
        col = shelfLight(s,t,ray.z>0.0);
        if (abs(yaw)>2.94) {
            vec2 other = s-vec2(sign(yaw)*13.36637414*viewShift,0.0);
            col = mix(col,shelfLight(other,t,false),0.5*smoothstep(2.94,3.14159265,abs(yaw)));
        }
    }
    if (pole>0.0) {
        vec2 highCloud = ray.xz/(0.35+ray.y)*vec2(0.74,0.33)+vec2(-0.12,1.42);
        col = mix(col,drySlot(highCloud,t),pole);
    }
    return vec4(col,1.0);
}

void main() { fragColor = draw(v_texCoord); }
