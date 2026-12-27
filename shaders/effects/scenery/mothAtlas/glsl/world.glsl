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
uniform float flight;
uniform float wingbeat;
uniform float silkTint;
uniform float lanterns;
uniform float mist;
uniform float ripples;
uniform float motes;
uniform float focus;
uniform sampler2D valleyTex;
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

float polarity(float x) { return 2.0*step(0.0,x)-1.0; }

float phase() { return 6.28318530718*fract(time); }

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

float mothView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.27,max(0.058*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotEye() {
    float a = phase();
    return vec3(0.179*(travel-0.5)+0.041*sin(2.0*a),0.304+0.091*(altitude-0.5)+0.018*sin(a*3.0),0.413*(approach-0.5));
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    vec3 rawEye = eye;
    if (abs(eye.x)>1.27) {
        float beyond = abs(eye.x)-1.27;
        eye.x = sign(eye.x)*(1.27+2.73*beyond/(2.73+beyond));
    }
    if (eye.z< -2.0) { eye.z = -2.0-3.0*(-eye.z-2.0)/(1.0-eye.z); }
    if (eye.z>6.0) { eye.z = 6.0+4.0*(eye.z-6.0)/(eye.z-2.0); }
    if (eye.y>3.61) { eye.y = 3.61+2.39*(eye.y-3.61)/(eye.y-1.22); }
    float distanceZ = max(eye.z,-eye.z-1.3125);
    float line = abs(eye.x)+0.409*smoothstep(1.21,5.97,distanceZ);
    float crown = smoothstep(0.39,1.19,line)*smoothstep(0.21,1.19,distanceZ);
    float slope = 0.481*max(0.0,line-0.359)+0.477*max(0.0,line-1.27);
    float floorY = 0.161+slope+0.711*crown+0.79*smoothstep(1.73,3.87,line)*smoothstep(2.01,6.19,distanceZ);
    float t = phase();
    float frame = smoothstep(0.59,1.56,resolution.x/resolution.y);
    float mothZ = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    float mothX = (-0.377+0.791*(flight-0.51))*(0.21+0.79*frame);
    float mothY = 0.251-0.231*approach+(0.391+0.063*frame)*mothZ+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    float clearance = length(eye.xz-vec2(mothX,mothZ));
    floorY = max(floorY,(mothY+0.247)*(1.0-smoothstep(0.189,0.519,clearance)));
    if (eye.y<floorY+0.07) { eye.y = floorY+0.0049/(floorY+0.14-eye.y); }
    return mix(rawEye,eye,mothView());
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.33);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.014*sin(t));
    vec2 yz = turn(vec2(p.y,1.011),-0.231+0.023*(altitude-0.5));
    vec2 xz = turn(vec2(p.x,yz.y),0.051*(travel-0.5)-0.017*sin(t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float fourth(float a) { return sq(sq(a)); }
float repeatAt(float v) { return abs(fract(v+0.5)-0.5); }
vec4 orb(vec3 eye, vec3 rd, vec3 p, vec3 rad) {
    vec3 o = (eye-p)/rad;
    vec3 r = rd/rad;
    float a = dot(r,r);
    float b = -dot(o,r)/a;
    vec3 u = o+b*r;
    float disc = 1.0-dot(u,u);
    if (disc <= 0.0 || (b<0.0 && mothView()<=0.0)) { return vec4(0.0,0.0,0.0,120.0); }
    float h = sqrt(disc/a);
    if (b<=h && mothView()>0.0) {
        if (b+h<=0.0) { return vec4(0.0,0.0,0.0,120.0); }
        return vec4(normalize((u+r*h)/rad),b+h);
    }
    return vec4(normalize((u-r*h)/rad),b-h);
}
vec3 nearest(vec3 eye, vec3 rd, vec3 root, vec3 tip) {
    vec3 axis = tip-root;
    vec3 side = axis-rd*dot(rd,axis);
    float u = sat(dot(eye-root,side)/max(0.00000001,dot(side,side)));
    vec3 t = mix(root,tip,u)-eye;
    float d = dot(t,rd);
    return vec3(length(t-d*rd),u,d);
}

vec3 eyeSpot(vec3 base, vec2 delta, float fold) {
    float r = length(delta);
    if (r > 1.85) { return base; }
    vec3 c = base * (1.0 - 0.34 * exp(-sq((r - 1.04) * 3.4)));
    // Dark velvety sepia-charcoal outer ring
    vec3 outerInk = vec3(0.022, 0.014, 0.008);
    c = mix(c, outerInk, 1.0 - smoothstep(0.937, 1.03, r));
    // Warm golden-amber crescent
    float eye = length(delta - vec2(-0.10, -0.04));
    float cut = length(delta - vec2(0.42, 0.24));
    vec3 amberRing = mix(vec3(0.055, 0.024, 0.006), vec3(1.95, 1.02, 0.14), smoothstep(0.42, 0.68, cut));
    amberRing *= 0.64 + 0.62 * fold;
    c = mix(c, amberRing, 1.0 - smoothstep(0.689, 0.749, eye));
    // Dark obsidian pupil crescent + delicate pearly inner window
    float pupil = length(delta - vec2(0.18, 0.08));
    c = mix(c, vec3(0.018, 0.014, 0.012), (1.0 - smoothstep(0.46, 0.56, pupil)) * 0.85);
    c = mix(c, vec3(1.39, 1.37, 1.48), (1.0 - smoothstep(0.32, 0.48, length(delta + vec2(0.24, 0.10)))) * 0.88);
    c += vec3(1.15, 1.12, 0.85) * exp(-85.0 * dot(delta - vec2(0.30, 0.14), delta - vec2(0.30, 0.14)));
    return c;
}

// Backlit translucent lime-chartreuse Luna moth wing silk with golden costal edge & delicate glowing veins
vec3 silk(vec2 p, float w, float h, float margin, float upper, float key, float scatter, float side) {
    float r = length(p);
    float a = atan(p.y, p.x);
    float rad = noise2(p * 620.0);
    float scale = noise2(vec2(480.0 * a, 86.0 * r));
    float bend = a + 0.24 * p.x - 0.15 * p.y + 0.038 * sin(6.0 * r + 2.1 * a);
    float fork = sin(27.0*bend+6.73*r)*0.037*smoothstep(0.37,0.87,r);
    bend += fork;
    float vein = repeatAt(7.85 * bend);
    float secondary = repeatAt(16.2 * bend + 0.04 * sin(14.0 * r));
    float pixel = 3.71/min(resolution.y,resolution.x*1.33);
    float blur = min(0.089,7.71*pixel);
    float rib = (1.0-smoothstep(0.0,0.019+blur,vein*r))*0.035/(0.019+blur);
    float veinlet = (1.0-smoothstep(0.0,0.034+blur,secondary*r))*0.057/(0.034+blur);
    float trim = min(upper,abs(margin));

    // Luminous yellow-chartreuse to pale seafoam-lime translucent wing membrane
    vec3 limeCore = mix(vec3(0.091, 0.367, 0.037), vec3(0.123, 0.537, 0.237), silkTint);
    vec3 warmTrans = vec3(0.693, 1.039, 0.201);
    vec3 membrane = mix(limeCore, warmTrans, sat(0.22 + 0.52 * scatter) * (1.0 - smoothstep(0.18, 0.92, r)));
    membrane *= 0.571 + 0.57 * scatter + 0.237 * key;
    membrane *= 0.63 + 0.119 * cos(46.0 * bend) + 0.31 * rad + 0.17 * scale;

    // Warm sunlit vein glow and delicate golden secondary reticulation
    membrane = mix(membrane, vec3(0.95, 0.88, 0.34), 0.127 * veinlet);
    float rootVein = abs(dot(p, normalize(vec2(0.213, -1.0))) - 0.049 * sin(p.x * 6.76));
    if (w > 0.5) { rootVein = abs(dot(p, normalize(vec2(1.0, 0.714))) - 0.051 * sin(h * 8.13)); }
    membrane *= (1.0 - rib * 0.42) * (1.0 - 0.38 * exp(-210.0 * rootVein));
    membrane += vec3(0.167, 0.177, 0.037) * (1.0 - smoothstep(0.0, 0.019+blur, abs(0.031 - vein * r)));

    if (w < 0.5) {
        float hook = length((p - vec2(0.143, -0.034)) * vec2(2.79, 7.3));
        membrane *= 1.0 - 0.28 * (1.0 - smoothstep(0.017, 0.079, abs(hook - 0.831)));
        membrane = eyeSpot(membrane, (p - vec2(0.437, 0.131)) * vec2(21.1, 14.1), scatter);
        // Characteristic warm amber-russet Luna moth leading costal border
        vec3 costalTrim = vec3(0.051, 0.013, 0.003) * (0.65 + 0.65 * key);
        membrane = mix(membrane, costalTrim, 1.0 - smoothstep(0.034, 0.061, upper));
    } else {
        membrane = eyeSpot(membrane, (p - vec2(0.267, -0.44)) * vec2(16.8, 18.0), scatter);
        // Glowing golden-lime translucent hindwing swallowtail ribbon
        membrane += vec3(0.55, 0.48, 0.12) * exp(-sq(11.0 * (h - 0.90)));
    }

    // Fine warm golden-cream silk fringe around scalloped outer margin
    float edge = exp(-210.0 * max(0.0, trim));
    membrane += vec3(0.081,0.197,0.157)*smoothstep(0.53,0.967,r);
    membrane *= 0.54 + 0.46 * smoothstep(0.035, 0.28, r);
    membrane += vec3(2.15, 1.62, 0.58) * edge * (0.65 + 0.45 * rad);
    float veinRoot = exp(-17.1*abs(r-0.71));
    float comb = repeatAt(23.71*bend+0.13*sin(47.0*r));
    membrane += vec3(0.61,0.53,0.19)*veinRoot*exp(-19.0*comb);
    float rootHeat = (0.19+0.81*smoothstep(0.027,0.097,upper))*exp(-sq(r*1.69))*(0.39+0.91*rib+0.491*veinlet);
    membrane += vec3(0.391,0.457,0.087)*rootHeat;
    return membrane * (0.631 + 0.291 * scatter + 0.161 * key + 0.06 * side);
}

struct MothWing { vec3 color; float alpha; float depth; };
MothWing wing(vec3 eye, vec3 rd, float side, float w, float t, float limit) {
    float flutter = t*7.0+0.67*sin(t*3.0)-0.61*w+0.14*side;
    float swing = (0.097+0.517*wingbeat)*sin(flutter)-0.107+0.107*w;
    vec3 across = vec3(side*cos(swing),0.0,sin(swing));
    vec3 up = vec3(0.0,1.0,0.0);
    vec3 normal = vec3(-side*sin(swing),0.0,cos(swing));
    vec3 o = vec3(dot(eye,across),dot(eye,up),dot(eye,normal))-vec3(0.0,-0.009*w,0.036*w);
    vec3 r = vec3(dot(rd,across),dot(rd,up),dot(rd,normal));
    float motion = mothView();
    float slide = 0.0;
    if (motion>0.0) {
        slide = -dot(o,r);
        o += slide*r;
    }
    float k = -0.14+0.21*cos(flutter);
    float l = -0.071+0.23*w*cos(t*7.0);
    float a = k*r.x*r.x+l*r.y*r.y;
    float b = 2.0*(k*r.x*o.x+l*r.y*o.y)-r.z;
    float c = k*o.x*o.x+l*o.y*o.y-o.z;
    float disc = b*b-4.0*a*c;
    MothWing hit = MothWing(vec3(0.0),0.0,limit);
    if (disc<0.0 || (motion<=0.0 && disc<0.0000001)) { return hit; }
    float stable = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
    if (abs(stable)<0.0000000001) { return hit; }
    for (int j = 0; j < 2; j++) {
        float d = c/stable;
        if (j == 1) {
            if (abs(a)<0.0000000001 || (motion<=0.0 && abs(a)<0.000001)) { continue; }
            d = stable/a;
        }
        if (d+slide<0.0 || d+slide>=hit.depth) { continue; }
        vec3 p = o+r*d;
        if (p.x < 0.0 || p.x > 1.0) { continue; }
        float u = p.x;
        float h = -p.y;
        float margin = 0.0;
        float upper = 0.0;
        if (w < 0.5) {
            float tip = pow(max(0.0,1.0-fourth(u)),0.719);
            float lead = 0.073+0.29*(1.0-exp(-5.1*u))+0.139*sin(2.977*u);
            float mid = lead-0.229;
            float top = mid+0.229*tip;
            float bottom = mid-(0.219+0.153*sq(sin(2.431*u+0.117)))*tip;
            bottom += 0.0231*(abs(sin(31.0*u))-0.39)+0.0031*sin(127.0*u)*smoothstep(0.43,0.81,u);
            upper = top-p.y;
            margin = min(p.y-bottom,upper);
        } else {
            if (h < 0.0 || h > 1.19) { continue; }
            float tail = smoothstep(0.59,0.919,h);
            float center = 0.217+0.121*sin(h*5.31)+tail*(0.047*sin(h*17.0+t*2.0+side)+0.047*sin(flutter));
            float halfSpan = (0.091+0.236*sin(3.89*h+0.31))*(1.0-tail);
            halfSpan = max(0.0,halfSpan)+tail*(0.023+0.014*sin(21.0*h+2.0*t+side))*smoothstep(0.0,0.079,1.19-h);
            halfSpan += 0.013*sin(41.0*h+1.411)*(1.0-tail);
            margin = halfSpan-abs(u-center);
            upper = h;
        }
        if (margin < 0.0 || upper < 0.0) { continue; }
        vec3 n = normalize(normal-2.0*k*u*across-2.0*l*p.y*up);
        float key = sat(0.27+0.79*dot(n,normalize(vec3(0.41,0.77,0.39))));
        float scatter = sat(0.258+0.741*dot(n,normalize(vec3(-0.721,0.41,0.871))));
        vec3 cWing = silk(p.xy,w,h,margin,upper,key,scatter,side);
        float alpha = 0.791+0.118*sq(1.0-abs(dot(n,rd)))+0.016*key;
        alpha += 0.031*(1.0-smoothstep(0.0,0.041,margin));
        float body = exp(-sq(p.x/0.141)-sq((p.y+0.057)/0.231));
        cWing *= 1.0-0.517*body;
        hit = MothWing(cWing,alpha,d+slide);
    }
    return hit;
}

// A combed coat in the moth's local frame. Roots repeat around each
// latitude. The growing tips drift outward from the spine as they turn.
vec2 filaments(float arc, float y, float loft, float collar, float part, float px) {
    float flare = sin(arc)*(0.159+0.253*collar);
    float lean = 0.31*flare+0.061*sin(arc*5.0+5.7*y+part);
    float s = arc+0.071*sin(y*37.0+arc*2.0)-lean*(loft+0.17)+y*(1.7*flare+0.64*sin(3.0*arc));
    float v = y+0.045*loft+0.017*cos(arc*3.0);
    float bunch = noise2(vec2(7.1*s+part,v*11.0));
    s += 0.057*(bunch-0.5);
    float count = 23.0+23.0*collar;
    float family = s*count;
    float line = floor(family);
    float tip = v*(9.0-2.9*collar)+hashCell(ivec2(vec2(line,part)));
    vec2 id = vec2(line,floor(tip));
    float seed = hashCell(ivec2(id));
    float depth = fract(tip);
    float strand = abs(fract(family)-0.5+(seed-0.5)*(0.23+depth*0.57));
    float width = (0.29-0.19*loft)*(0.47+0.53*depth);
    float aa = clamp(0.31*px*count/(0.067+0.043*collar),0.061,0.32);
    float hair = (1.0-smoothstep(width-aa,width+aa,strand))*smoothstep(0.0,0.27,depth)*(1.0-smoothstep(0.83,1.0,depth));
    return vec2(hair,0.41*seed+0.31*bunch+0.28*noise2(vec2(19.0*s+0.71,v*8.9)));
}

vec4 coat(vec3 eye, vec3 rd, vec3 root, vec3 size, int j, vec4 bg) {
    vec3 q = (eye-root)/size;
    vec3 v = rd/size;
    float a = dot(v,v);
    float mid = -dot(q,v)/a;
    vec3 axis = q+v*mid;
    if (dot(axis,axis)>2.91 || (mid<0.0 && mothView()<=0.0)) { return bg; }
    float collar = 0.0;
    if (j==1) { collar = 1.0; }
    float part = float(j)*11.0;
    float px = mid/min(resolution.y,resolution.x*1.33);
    vec4 hit = bg;
    for (int i = 0; i<8; i++) {
        float loft = float(i)/7.0;
        vec3 offset = vec3(0.0,-loft*(0.021+0.013*collar),0.0);
        vec3 cap = size+loft*vec3(0.014+0.013*collar,0.009,0.013+0.017*collar);
        vec4 face = orb(eye,rd,root+offset,cap);
        if (face.a>=hit.a || face.a>=120.0) { continue; }
        vec3 n = face.xyz;
        vec3 p = eye-root+rd*face.a-offset;
        float arc = atan(p.x,max(0.0001,-p.z));
        float frontArc = arc;
        float rear = mothView()*smoothstep(0.0,0.013,p.z);
        if (rear>0.0) { arc = atan(p.x,-p.z); }
        float wave = 0.11*cos(arc*2.0)+0.013*sin(5.0*arc);
        float segment = repeatAt(p.y*17.3+wave);
        float band = smoothstep(0.019,0.29,segment);
        float mane = collar*exp(-sq((p.y-0.041)/0.083));
        float depth = 1.0-sat(-dot(n,rd));
        float warm = sat(0.53+dot(n,vec3(0.417,0.49,-0.21)));
        vec2 tufts = filaments(arc,p.y,loft,collar,part,px);
        if (rear>0.0) {
            if (abs(arc)>2.71) {
                float shift = arc-polarity(arc)*6.28318530718;
                tufts = mix(tufts,filaments(shift,p.y,loft,collar,part,px),0.5*smoothstep(2.71,3.14159265,abs(arc)));
            }
            if (rear<1.0) { tufts = mix(filaments(frontArc,p.y,loft,collar,part,px),tufts,rear); }
        }
        float locks = tufts.y;
        float tip = tufts.x;
        float guard = smoothstep(0.067,0.27,abs(p.x/cap.x));
        float extinction = (1.0-smoothstep(0.13,0.55,loft-0.53*locks-0.21*mane*guard));
        float alpha = sat(extinction*(0.17+0.76*tip+0.25*locks)+tip*smoothstep(0.39,0.89,locks));
        float join = 1.0;
        if (i==0) { alpha = 1.0; }
        if (j==0) {
            join = (0.49+0.51*band)*(0.57+0.43*smoothstep(0.0,0.129,-p.y));
            join *= 0.79+0.27*sat(-p.y*3.0);
        }
        if (j==1) { join *= 0.83+0.17*smoothstep(-0.15,-0.061,p.y); }
        float ao = 1.0-0.419*mane*sq(sin(arc));
        float shade = (0.049+0.691*locks+0.53*tip)*(0.317+0.791*warm)*join*ao;
        vec3 col = mix(vec3(0.059,0.026,0.011),vec3(1.471,1.129,0.579),sat(shade));
        col += vec3(1.21,1.139,0.797)*(0.97*sq(tip)+0.16*sq(loft)+0.13*mane)*locks;
        col += vec3(1.511,1.19,0.703)*sq(depth)*(0.097+0.731*locks);
        if (alpha>0.019) { hit = vec4(mix(hit.rgb,col,alpha),face.a); }
    }
    return hit;
}
// Narrow golden joints and the raised rachis remain visible in profile.
vec4 joint(vec3 eye, vec3 rd, vec3 a, vec3 b, float width, vec3 pigment, vec4 bg) {
    vec3 axis = b-a;
    vec3 info = nearest(eye,rd,a,b);
    if (info.x>=width) { return bg; }
    float rootT = info.z-sqrt(max(0.0,width*width-info.x*info.x));
    if (rootT<=0.0 || rootT>=bg.a) { return bg; }
    vec3 n = normalize(eye+rd*rootT-(a+axis*info.y));
    float sun = sat(dot(n,normalize(vec3(-0.41,0.61,-0.77))));
    float silkBand = 0.77+0.23*cos(57.1*info.y);
    float rim = fourth(1.0-sat(-dot(n,rd)));
    vec3 col = pigment*(0.49+0.931*sun+0.419*rim)*silkBand;
    return vec4(mix(bg.rgb,col,mothView()),rootT);
}
vec4 limbs(vec3 eye, vec3 rd, vec4 bg, float t) {
    vec3 offset = eye-vec3(0.0,-0.081,-0.201);
    float depth = -dot(offset,rd);
    if (depth< -0.51 || depth>bg.a+0.51 || length(offset+rd*depth)>0.51) { return bg; }
    vec4 hit = bg;
    for (int j = 0; j<6; j++) {
        float s = 2.0*float(j%2)-1.0;
        float row = float(j/2)-1.0;
        float sway = 0.031*sin(7.0*t+1.31*row+s);
        vec3 root = vec3(0.061*s,-0.083+0.057*row,-0.131);
        vec3 knee = vec3(s*(0.137+0.011*row),-0.079+0.139*row,-0.211+sway);
        vec3 ankle = vec3(s*(0.159+0.023*row+sway),-0.141+0.191*row,-0.269+0.021*row);
        vec3 toe = ankle+vec3(-0.043*s,-0.069+0.027*row,-0.027+sway);
        hit = joint(eye,rd,root,knee,0.011,vec3(0.713,0.403,0.171),hit);
        hit = joint(eye,rd,knee,ankle,0.0061,vec3(1.119,0.761,0.341),hit);
        hit = joint(eye,rd,ankle,toe,0.0039,vec3(0.427,0.197,0.061),hit);
    }
    return hit;
}
vec4 down(vec3 eye, vec3 rd, vec4 bg, float t) {
    vec4 hit = bg;
    for (int j = 0; j < 5; j++) {
        vec3 root = vec3(0.0, -0.319, -0.034);
        vec3 size = vec3(0.053, 0.291, 0.056);
        if (j == 1) { root = vec3(0.0, -0.079, -0.083); size = vec3(0.116, 0.154, 0.102); }
        if (j == 2) { root = vec3(0.0, 0.061, -0.094); size = vec3(0.080, 0.070, 0.072); }
        if (j > 2) { root = vec3(0.127 * float(j) - 0.444, 0.084, -0.139); size = vec3(0.0265); }
        if (j<3) {
            hit = coat(eye,rd,root,size,j,hit);
            continue;
        }
        vec4 face = orb(eye, rd, root, size);
        if (face.a >= 120.0 || face.a >= hit.a) { continue; }
        vec3 n = face.xyz;
        float rim = fourth(1.0-sat(-dot(n,rd)));
        vec3 col = vec3(0.012,0.008,0.006)+vec3(1.95,1.65,0.85)*rim;
        col += vec3(3.8)*pow(sat(dot(reflect(rd,n),normalize(vec3(0.31,0.61,-0.57)))),22.0);
        hit = vec4(col,face.a);
    }
    float motion = mothView();
    if (motion>0.0) { hit = limbs(eye,rd,hit,t); }
    // Each comb follows a curved sheet attached to the head.
    for (int j = 0; j < 2; j++) {
        float s = 2.0 * float(j) - 1.0;
        float bend = 0.191 + 0.041 * sin(3.0 * t + s);
        vec2 start = turn(vec2(eye.x*s-0.033,eye.y-0.071),bend);
        vec2 along = turn(vec2(rd.x*s,rd.y),bend);
        float y = start.y/0.427;
        float dy = along.y/0.427;
        float a = motion*0.046*dy*dy;
        float b = motion*((0.092*y-0.091)*dy+0.141*along.x)-rd.z;
        float c = motion*(0.017-0.091*y+0.046*y*y+0.141*start.x)-0.171-eye.z;
        float disc = b*b-4.0*a*c;
        float pivot = -0.5*(b+polarity(b)*sqrt(max(0.0,disc)));
        for (int i = 0; i<2; i++) {
            float d = (-0.171-eye.z)/max(0.001,rd.z);
            if (motion>0.0) {
                if (disc<0.0 || abs(pivot)<0.0000001) { break; }
                d = c/pivot;
                if (i==1) {
                    if (abs(a)<0.0000001) { break; }
                    d = pivot/a;
                }
            } else if (i==1) { break; }
            if (d<=0.0 || d>hit.a) { continue; }
            vec3 q = eye+d*rd;
            vec2 uv = turn(vec2(q.x*s-0.033,q.y-0.071),bend);
            float v = uv.y/0.427;
            if (v<=0.0 || v>=1.0) { continue; }
            float x = abs(uv.x-0.084*v*v);
            float width = 0.051*pow(max(0.0,sin(3.14159265*v)),0.68);
            float hairs = 1.0-smoothstep(0.071,0.42,repeatAt((uv.y-x*0.77-3.7*x*x)*69.0));
            hairs *= 0.81+0.19*sin(uv.y*183.0);
            float alpha = max(1.0-smoothstep(0.0019,0.0067,x),hairs*(1.0-smoothstep(width,width+0.004,x)));
            if (alpha>0.046) {
                vec3 plumeCol = mix(vec3(0.713,0.317,0.079),vec3(1.919,1.471,0.711),v);
                hit = vec4(mix(hit.rgb,plumeCol,alpha),d);
            }
        }
        vec3 offset = eye-vec3(0.113*s,0.279,-0.181);
        if (motion>0.0 && length(offset-rd*dot(offset,rd))<0.279) {
            vec3 root = vec3(0.033*s,0.071,-0.171+0.017*motion);
            for (int i = 1; i<=8; i++) {
                float v = float(i)*0.125;
                float x = 0.084*v*v;
                vec2 pt = turn(vec2(x,0.427*v),-bend);
                vec3 tip = vec3((pt.x+0.033)*s,pt.y+0.071,-0.171+motion*(0.017-0.091*v+0.046*v*v+0.141*x));
                hit = joint(eye,rd,root,tip,0.0057-0.0027*v,vec3(1.691,1.071,0.417),hit);
                root = tip;
            }
        }
    }
    return hit;
}

vec4 mothFlight(vec3 eye, vec3 rd, vec4 bg) {
    float t = phase();
    float frame = smoothstep(0.59,1.56,resolution.x/resolution.y);
    float z = 2.119+0.111*sin(t)+0.081*cos(2.0*t);
    float x = (-0.377+0.791*(flight-0.51))*(0.21+0.79*frame);
    float h = 0.251-0.231*approach+(0.391+0.063*frame)*z+0.047*sin(2.0*t+0.011)+0.021*cos(t*7.0)+0.11*sin(t);
    vec3 center = vec3(x,h,z);
    float radius = 0.437+0.19*frame;
    vec3 o = (eye-center)/radius;
    float distanceTo = -dot(o,rd);
    if (distanceTo< -1.537 || length(o+distanceTo*rd) > 1.537 || distanceTo*radius > bg.a+0.946) { return bg; }
    float roll = 0.623+0.141*cos(t)+0.073*sin(3.0*t);
    float bank = 0.221*sin(t*2.0)+0.107*cos(t);
    vec3 rel = vec3(turn(o.xy,roll),o.z);
    vec3 dir = vec3(turn(rd.xy,roll),rd.z);
    vec2 xz = turn(rel.xz,bank);
    vec2 xzDir = turn(dir.xz,bank);
    vec3 localEye = vec3(xz.x,turn(vec2(rel.y,xz.y),-0.359));
    vec3 localRay = vec3(xzDir.x,turn(vec2(dir.y,xzDir.y),-0.359));
    float motion = mothView();
    vec4 hit = vec4(bg.rgb,bg.a/radius);
    MothWing layers[4];
    int count = 0;
    for (int j = 1; j >= 0; j--) {
        for (int s = 0; s < 2; s++) {
            float side = 2.0*float(s)-1.0;
            MothWing layer = wing(localEye,localRay,side,float(j),t,bg.a/radius);
            if (layer.alpha<=0.0) { continue; }
            if (layer.depth<hit.a) {
                hit = vec4(mix(hit.rgb,layer.color,layer.alpha),layer.depth);
            }
            if (motion>0.0) {
                int slot = count;
                for (int k = 0; k<3; k++) {
                    if (slot<=0) { break; }
                    if (layers[slot-1].depth>=layer.depth) { break; }
                    layers[slot] = layers[slot-1];
                    slot--;
                }
                layers[slot] = layer;
                count++;
            }
        }
    }
    // Layer the translucent membranes from far to near for either hemisphere.
    if (count>1) {
        vec3 color = bg.rgb;
        for (int k = 0; k<4; k++) {
            if (k>=count) { break; }
            color = mix(color,layers[k].color,layers[k].alpha);
        }
        hit = vec4(mix(hit.rgb,color,motion),hit.a);
    }
    hit = down(localEye,localRay,hit,t);
    return vec4(hit.rgb,hit.a*radius);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(valleyTex,0)));
    vec4 bed = texelFetch(valleyTex,pixel,0);
    return mothFlight(camera(),viewRay(uv),bed);
}

void main() { fragColor = draw(v_texCoord); }
