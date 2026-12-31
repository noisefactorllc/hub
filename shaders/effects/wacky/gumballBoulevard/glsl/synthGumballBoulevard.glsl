#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float bounce;
uniform float mirror;
uniform float sun;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 eye;
vec3 ray;
vec3 primary;
vec3 n;
vec3 dye;
vec3 uvw;
float finish;
float phase;
float advance;
float depth;
float contact;
float sparkle;

float hash(uint k) {
    k = (k^(k>>16u))*2246822519u;
    k = (k^(k>>13u))*3266489917u;
    return float(k>>8u)/16777216.0;
}

float cellValue(float id) {
    return hash(uint(int(floor(id*64.0+0.3))));
}

vec3 palette(float value) {
    float q = fract(value);
    if (q<0.13) { return vec3(0.032,0.61,1.0); }
    if (q<0.24) { return vec3(0.24,0.17,0.86); }
    if (q<0.40) { return vec3(0.99,0.17,0.54); }
    if (q<0.52) { return vec3(1.0,0.48,0.77); }
    if (q<0.66) { return vec3(1.0,0.71,0.04); }
    if (q<0.77) { return vec3(0.02,0.91,0.76); }
    if (q<0.89) { return vec3(1.0,0.28,0.14); }
    return vec3(1.0,0.86,0.87);
}

vec3 ribbon(float a) {
    float x = fract(a)*6.0;
    return clamp(abs(fract(vec3(x/6.0)+vec3(0.0,0.666667,0.333333))*6.0-vec3(3.0))-vec3(1.0),vec3(0.0),vec3(1.0))*0.91+vec3(0.09);
}

bool visible(vec3 p,float radius) {
    vec3 v = p-eye;
    float t = clamp(dot(ray,v),0.0,depth);
    vec3 d = v-ray*t;
    return dot(d,d)<radius*radius;
}

void ball(vec3 p,float radius,vec3 paint,float kind) {
    vec3 v = p-eye;
    float t = dot(v,ray);
    // Measure the line's distance before subtracting the larger depth terms.
    vec3 lateral = cross(v,ray);
    float h = radius*radius-dot(lateral,lateral);
    if (h>0.0 && t>radius && t-radius<depth) {
        float s = t-sqrt(h);
        if (s<depth) {
            depth = s;
            n = normalize(cross(lateral,ray)-ray*sqrt(h));
            uvw = n;
            dye = paint;
            finish = kind;
        }
    }
}

void oval(vec3 p,vec3 axes,vec3 paint,float kind) {
    vec3 d = ray/axes;
    vec3 c = (p-eye)/axes;
    float a = 1.0/length(d);
    vec3 unitRay = d*a;
    float t = dot(c,unitRay);
    vec3 lateral = cross(c,unitRay);
    float h = 1.0-dot(lateral,lateral);
    if (h>0.0) {
        float s = (t-sqrt(h))*a;
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = cross(lateral,unitRay)-unitRay*sqrt(h);
            n = normalize(uvw/axes);
            dye = paint;
            finish = kind;
        }
    }
}

void pillar(vec3 bottom,float height,float radius,vec3 paint) {
    float t = dot(bottom.xz-eye.xz,ray.xz)/max(0.00001,dot(ray.xz,ray.xz));
    vec3 p = bottom;
    p.y += clamp(eye.y+t*ray.y-bottom.y,0.0,height);
    ball(p,radius,paint,0.0);
}

// A dark iris carries a broad window reflection and a pin light.
vec3 eyes(vec2 p,vec3 iris) {
    float r = length(p);
    vec3 c = vec3(0.029,0.012,0.037)+iris*(0.27+0.39*max(0.0,-p.y))*smoothstep(0.61,0.74,r)*(1.0-smoothstep(0.86,1.0,r));
    c += vec3(0.141,0.077,0.131)*smoothstep(0.09,0.82,p.y);
    c += vec3(2.1,2.06,2.0)*(1.0-smoothstep(0.211,0.297,length(p-vec2(0.353,0.417))));
    c += vec3(0.79,0.766,0.76)*(1.0-smoothstep(0.073,0.137,length(p-vec2(-0.23,-0.571))));
    return c;
}

float windowGlint(float x) {
    float a = x*x;
    float b = a*a;
    float c = b*b;
    float d = c*c;
    return d*d;
}
vec3 plastic(vec3 pigment,vec3 normal,vec3 key,float sparklePower) {
    float d = dot(normal,key);
    vec3 r = reflect(ray,normal);
    float edge = 1.0-clamp(-dot(normal,ray),0.0,1.0);
    float rim = edge*edge*edge;
    vec3 c = pigment*(vec3(0.452,0.26,0.578)+vec3(0.683,0.892,0.551)*smoothstep(-0.66,0.85,d));
    c += vec3(0.17,0.03,0.08)*max(0.0,-normal.y);
    c += vec3(0.289,0.147,0.071)*smoothstep(0.28,1.0,d);
    vec3 hot = vec3(1.0,0.90,0.79)*windowGlint(max(0.0,dot(r,vec3(-0.6951103339,0.6265783292,-0.3524503102))));
    float pin = windowGlint(max(0.0,dot(r,vec3(0.9176172886,0.3790158366,0.1196892116))));
    hot += vec3(0.49,0.78,1.0)*pin*pin;
    hot += vec3(0.63,0.52,0.60)*smoothstep(0.87,0.985,r.y);
    return c+gloss*(hot*sparklePower+rim*(vec3(0.36,0.28,0.36)+vec3(0.9,0.52,0.24)*max(0.0,d)));
}

vec3 glints(vec3 N, float amount) {
    vec3 r = reflect(ray,N);
    // One soft window above and a warm bounce from the ground.
    vec2 q = vec2(r.x+0.47-0.20*r.y,r.y-0.50);
    vec2 d = max(abs(q)-vec2(0.15,0.09),vec2(0.0));
    float pane = 1.0-smoothstep(0.0,0.0085,dot(d,d));
    vec2 b = r.xy-vec2(0.62,-0.22);
    float low = max(0.0,1.0-2.6*dot(b,b));
    return amount*(vec3(0.92,0.87,0.86)*pane*(0.62+0.5*q.y)+vec3(0.34,0.16,0.10)*low*low);
}
void garland(vec3 c,float s,float id) {
    if (!visible(c,1.81*s)) { return; }
    vec3 gold = vec3(1.0,0.59,0.043);
    vec3 paint = palette(cellValue(id+0.311));
    for (int j=0;j<6;j++) {
        float k = float(j);
        float a = k*1.0472+id;
        vec3 p = c+s*vec3(0.72*cos(a),0.72*sin(a),0.13*sin(a*2.0));
        ball(p,0.43*s,paint,0.0);
    }
    ball(c-vec3(0.0,0.0,s*0.241),0.492*s,gold,0.0);
}
void bonnet(vec3 p,float s,float id) {
    if (!visible(p,1.041*s)) { return; }
    vec3 coat=palette(cellValue(id+1.384));
    vec3 gold=vec3(1.0,0.64,0.011);
    float kind=cellValue(id+0.036);
    if (kind<0.38) {
        for (int i=0;i<5;i++) {
            float k=float(i);
            float r=s*(0.581-0.099*k);
            oval(p+s*vec3(0.047*k,0.169*k,0.0),vec3(r,0.139*s,r),ribbon(0.111*k+0.181*id),0.0);
        }
        ball(p+s*vec3(0.191,0.87,0.0),0.147*s,gold,0.0);
    } else if (kind<0.63) {
        oval(p,s*vec3(0.67,0.073,0.44),gold,0.0);
        for (int i=0;i<3;i++) {
            float k=float(i)-1.0;
            vec3 c=p+s*vec3(k*0.38,0.331-abs(k)*0.091,0.0);
            oval(c,s*vec3(0.177,0.369,0.129),gold,0.0);
            ball(c+s*vec3(0.0,0.313,0.0),s*0.16,coat,0.0);
        }
    } else {
        oval(p+s*vec3(-0.243,0.171,0.0),s*vec3(0.353,0.346,0.233),coat,0.0);
        oval(p+s*vec3(0.243,0.171,0.0),s*vec3(0.353,0.346,0.233),coat,0.0);
        ball(p+s*vec3(0.0,0.11,-0.27),s*0.191,gold,0.0);
    }
}

bool meets(vec3 p,vec3 extent) {
    vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.000001));
    vec3 mid = (p-eye)*(2.0*step(vec3(0.0),ray)-vec3(1.0))*inv;
    vec3 lo = mid-extent*inv;
    vec3 hi = mid+extent*inv;
    return max(max(lo.x,lo.y),max(lo.z,0.0))<=min(min(hi.x,hi.y),min(hi.z,depth));
}

// Analytic cross sections of round cords follow the rising rainbow.
void rainbow(vec3 p, float radius,float slope,float width,float hue) {
    if (abs(ray.z)<0.001) { return; }
    float t = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    vec2 d = eye.xy+t*ray.xy-p.xy;
    vec2 q = vec2(d.x,max(0.0,d.y)/slope);
    float r = length(q);
    float tube = width/7.0;
    float band = floor((radius-r)/tube);
    if (band<0.0 || band>6.0 || r<0.0001) { return; }
    vec2 u = q*((radius-(band+0.5)*tube)/r);
    vec2 c = p.xy+vec2(u.x,u.y*slope+min(0.0,d.y));
    float mixIn = 0.14+0.08*cos(band);
    vec3 coat = mix(ribbon(hue+0.117*band),vec3(1.0),mixIn);
    ball(vec3(c,p.z),0.63*tube*max(1.0,slope),coat,2.0);
}
void crate(vec3 p,vec3 axes,vec3 pigment,float kind) {
    vec3 v = eye-p;
    vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.00001));
    vec3 base = -v*(2.0*step(vec3(0.0),ray)-vec3(1.0))*inv;
    vec3 nearT = base-axes*inv;
    vec3 farT = base+axes*inv;
    float t = max(nearT.x,max(nearT.y,nearT.z));
    if (t<0.0001 || t>depth || t>min(farT.x,min(farT.y,farT.z))) { return; }
    depth = t;
    uvw = (v+t*ray)/axes;
    n = normalize(sign(uvw)*max(abs(uvw)-vec3(0.90),vec3(0.0)));
    dye = pigment;
    finish = kind;
}

// The gaze follows a point on the path in front of each toy.
void cub(vec3 p,float s,vec3 fur,float species,float id) {
    if (!visible(p,s*1.97)) { return; }
    float hop = bounce*0.116*(1.0+sin(phase*2.0+id*12.0));
    vec3 c = p+vec3(0.0,hop*s,0.0);
    vec3 milk = vec3(1.0,0.89,0.91);
    vec3 paws = mix(fur,milk,0.26);
    oval(c,s*vec3(1.0,0.86,0.92),fur,10.0+species);
    oval(c-vec3(0.0,0.98*s,0.0),s*vec3(0.64,0.65,0.65),paws,0.0);
    oval(c+s*vec3(0.0,-1.0,-0.30),s*vec3(0.45,0.48,0.46),milk,0.0);
    for (int j=0;j<2;j++) {
        float side = 2.0*float(j)-1.0;
        vec3 foot = c+s*vec3(0.41*side,-1.44,-0.27);
        ball(foot,s*0.282,fur,0.0);
        oval(c+s*vec3(0.65*side,-0.96+0.13*side*sin(phase*2.0+id)*bounce,-0.2),s*vec3(0.207,0.43,0.26),fur,0.0);
        vec3 e = c+s*vec3(0.69*side,0.61,0.061);
        if (species==1.0) {
            e.y += 0.32*s;
            oval(e,s*vec3(0.247,0.72,0.253),fur,0.0);
            oval(e-s*vec3(0.0,0.0,0.084),s*vec3(0.175,0.56,0.20),vec3(1.0,0.29,0.54),0.0);
        } else if (species==2.0) {
            e = c+s*vec3(0.92*side,-0.50,0.14);
            oval(e,s*vec3(0.31,0.94,0.42),fur*vec3(0.71,0.60,1.0),0.0);
        } else {
            ball(e,s*0.35,fur,0.0);
            ball(e-s*vec3(0.0,0.0,0.15),s*0.244,fur*vec3(0.70,0.42,0.62),0.0);
        }
    }
}
vec3 smile(vec3 base) {
    if (uvw.z>0.0) { return base; }
    float species = finish-10.0;
    vec2 q = vec2(uvw.x+0.189*sign((eye+ray*depth).x),uvw.y-0.138);
    vec2 u = vec2(abs(q.x),q.y);
    vec3 c = base;
    vec3 frost = vec3(1.0,0.89,0.83);
    float mask = length((u-vec2(0.291,0.0))*vec2(1.631,1.51));
    if (species>0.5 || (species==0.0 && base.g>0.67)) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    float muzzle = length((u-vec2(0.067,-0.23))*vec2(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2(0.58,-0.23))));
    float mouth = length((q+vec2(0.0,0.339))*vec2(4.219,4.41));
    if (mouth<1.0 && q.y< -0.203+0.251*u.x) {
        c = mix(vec3(0.94,0.06,0.19),vec3(0.17,0.014,0.05),smoothstep(-0.438,-0.36,q.y));
    }
    if (length((q+vec2(0.0,0.096))*vec2(1.0,1.51))<0.084) { c = vec3(0.111,0.027,0.10); }
    vec2 lens = (u-vec2(0.409,0.061))/vec2(0.276,0.333);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
}

void tuft(vec3 p,float r,float seed) {
    if (!visible(p,1.86*r)) { return; }
    vec3 foam = vec3(1.0,0.611,0.767);
    oval(p,r*vec3(1.35,0.57,0.78),foam,5.0);
    for (int i=0;i<5;i++) {
        float k = float(i)+seed;
        vec3 c = p+r*vec3(0.496*(float(i)-2.0),0.39*cellValue(k),-0.319);
        ball(c,r*(0.419+0.18*cellValue(k*3.21)),foam,5.0);
    }
}

float stars(vec2 uv,float id) {
    vec2 p = floor(uv);
    vec2 v = (fract(uv)-vec2(0.5))*2.0;
    float k = cellValue(137.0*p.x+p.y+id);
    if (k<0.82) { return 0.0; }
    vec2 q = abs(v+vec2(cellValue(k*11.0)-0.5,cellValue(k*26.0)-0.5));
    float r = dot(q,q);
    float pulse = 0.17+0.61*(1.0+cos(phase*2.0+k*93.0));
    float core = 1.0-smoothstep(0.0,0.089,r);
    float spikes = (1.0-smoothstep(0.0,0.059,min(q.x,q.y)))*(1.0-smoothstep(0.0,0.253,r));
    return pulse*(core*0.719+spikes*0.81);
}

vec3 jawbreaker(vec3 base,vec3 coord) {
    float band = coord.y+0.54*coord.x;
    vec3 paint = mix(base,vec3(1.0,0.23,0.05),smoothstep(-0.04,0.0,-band));
    paint = mix(paint,vec3(0.38,0.07,0.14),1.0-smoothstep(0.0,0.037,abs(band)));
    paint += vec3(0.97,0.59,0.18)*(1.0-smoothstep(0.0,0.04,abs(band-0.045)));
    return paint;
}
vec3 glazing(vec3 body) {
    vec2 q = uvw.xy;
    if (abs(uvw.x)>0.99) { q=uvw.zy; }
    vec2 tile = q*vec2(1.0,1.51)+vec2(0.031,0.061);
    vec2 f = abs(fract(tile)-vec2(0.5));
    float pane = length(max(f-vec2(0.19,0.159),vec2(0.0)));
    float shine = 1.0-smoothstep(0.013,0.173,pane);
    float outline = 1.0-smoothstep(0.019,0.093,abs(pane-0.149));
    vec3 light=mix(vec3(1.0,0.47,0.117),vec3(0.081,0.783,1.021),step(0.0,q.x*q.y));
    light*=0.51+0.67*cellValue(14.0*floor(tile.x)+floor(tile.y));
    vec3 shell=body*(0.417+0.113*cos(8.1*q.y))+vec3(0.059,0.017,0.09);
    return mix(shell,light,shine*0.747)+outline*vec3(0.361,0.131,0.061);
}

float period() {
    return 11.91+5.68*travel;
}

void stall(vec3 p,float id) {
    float h = 0.311+1.357*cellValue(id);
    if (!visible(p+vec3(0.0,h*0.81,0.0),max(1.531,h*1.14+0.86))) { return; }
    vec3 pigment = palette(cellValue(id+1.73));
    crate(p+vec3(0.0,h*0.5,0.0),vec3(0.39,h*0.5,0.46),pigment,4.0);
    crate(p+vec3(0.0,h,0.0),vec3(0.43,0.069,0.5),pigment,0.0);
    if (cellValue(id+0.111)<0.57) {
        oval(p+vec3(0.0,h+0.074,0.0),vec3(0.439,0.296,0.517),palette(cellValue(id+0.319)),0.0);
    }
    float pole = 0.51+0.52*cellValue(id+4.32);
    pillar(p+vec3(0.0,h,0.0),pole,0.022,vec3(0.98,0.59,0.21));
    ball(p+vec3(0.0,h+pole,0.0),0.22+0.18*cellValue(id+1.71),palette(cellValue(id+4.63)),6.0);
    vec3 ledge = p+vec3(-0.49*sign(p.x),0.316,0.0);
    crate(ledge,vec3(0.169,0.317,0.311),palette(id*0.17),4.0);
    if (visible(ledge,0.557)) {
        vec3 cap = ledge+vec3(0.0,0.353,0.0);
        garland(cap,0.163,id+0.473);
        ball(cap+vec3(-0.113*sign(p.x),0.082,0.111),0.067,palette(id*0.36),7.0);
    }
    for (int i=0;i<9;i++) {
        float k = id*13.0+float(i);
        vec3 c = p+vec3(-sign(p.x)*(0.49+0.381*cellValue(k)),0.12+0.68*cellValue(k+0.32),cellValue(k+0.83)-0.5);
        ball(c,0.07+0.19*cellValue(k+0.39),palette(cellValue(k+1.67)),0.0);
    }
}

void market(vec3 p,float id) {
    if (!visible(p,0.919)) { return; }
    float side = sign(p.x);
    vec3 hue = palette(cellValue(id+0.147));
    float h = 0.094+0.269*cellValue(id+0.729);
    crate(p+vec3(0.0,h*0.5,0.0),vec3(0.21,h*0.5,0.249),hue,4.0);
    vec3 top=p+vec3(0.0,h,0.0);
    if (cellValue(id+0.111)<0.461) {
        for (int j=0;j<6;j++) {
            float k=float(j);
            float r=0.211-0.031*k;
            vec3 c=top+vec3(0.036*cos(k*1.411),0.027+0.057*k,0.041*sin(k*1.411));
            oval(c,vec3(r,0.061,r),ribbon(0.103*k+0.277),0.0);
        }
    } else {
        vec3 c=top+vec3(0.0,0.126,-0.041);
        ball(c,0.131,palette(cellValue(id+0.397)),10.0);
        for (int j=0;j<2;j++) {
            float x=2.0*float(j)-1.0;
            ball(c+vec3(0.084*x,0.093,0.0),0.049,palette(cellValue(id+0.397)),0.0);
        }
        bonnet(c+vec3(0.0,0.114,0.013),0.089,id);
    }
    for (int j=0;j<5;j++) {
        float k=float(j)+id;
        vec3 c=p+vec3(-side*(0.137+0.147*cellValue(k+0.139)),0.041+0.107*cellValue(k+1.17),0.47*(cellValue(k+0.413)-0.5));
        ball(c,0.043+0.071*cellValue(k+0.113),palette(cellValue(k+1.751)),0.0);
    }
}
float trackShadow(vec3 p) {
    float span=period();
    float z=(fract(p.z/span+advance))*span;
    vec2 left = vec2(p.x+0.53,z-4.27);
    vec2 right=vec2(p.x-0.24,z-4.14);
    vec2 last = vec2(p.x-0.74,z-3.71);
    float d=min(dot(left,left)*6.11,min(dot(right,right)*11.19,dot(last,last)*13.391));
    return 0.329+0.671*smoothstep(0.017,1.09,d);
}

void boulevard() {
    float span = period();
    float run = floor(eye.z/span+advance);
    for (int i=0;i<3;i++) {
        float z = (run+float(i)-advance)*span;
        if (ray.z<0.0) { z = (run-float(i)-advance)*span; }
        // The first bay contains the eye. A close floor hit can still lie inside it.
        if (i>0 && min(abs(z-eye.z),abs(z+span-eye.z))>depth+1.0) { break; }
        rainbow(vec3(0.0,1.74,z+span*0.77),2.91,1.60,1.04,0.94);
        // Lift the spring line and keep the flight path inside the opening.
        rainbow(vec3(0.21,1.12,z+span*0.61),1.56,1.06,0.57,0.021);
        vec3 shop=vec3(-0.691,0.163,z+3.517);
        if (visible(shop,0.39)) {
            crate(shop,vec3(0.177,0.166,0.153),vec3(0.071,0.971,0.211),0.0);
            for (int k=0;k<2;k++) {
                float side=2.0*float(k)-1.0;
                ball(shop+vec3(side*0.087,0.047,-0.151),0.043,vec3(0.981,0.129,0.043),0.0);
                ball(shop+vec3(side*0.021,-0.047,-0.159),0.022,vec3(0.981,0.131,0.307),0.0);
            }
            ball(shop+vec3(0.0,-0.063,-0.159),0.021,vec3(0.981,0.131,0.307),0.0);
        }
        bool nearToys = meets(vec3(0.0,0.59,z+span*0.49),vec3(1.79,0.68,span*0.401));
        bool airborne = visible(vec3(-1.267,2.89,z+9.41),1.36);
        int first = 0;
        int last = 13;
        if (!nearToys) { first=3; last=4; }
        if (!airborne && !nearToys) { last=0; }
        for (int j=first;j<last;j++) {
            float k = float(j);
            float h = cellValue(k+1.91);
            float s = 0.14+0.18*h;
            vec3 p = vec3(sign(h-0.52)*(0.64+0.61*cellValue(k+2.83)),s*1.71,z+span*(0.23+0.59*cellValue(k+0.74)));
            vec3 coat = palette(cellValue(k+0.42));
            float species = floor(2.98*cellValue(k*11.47));
            if (j==0) { p=vec3(-0.53,0.489,z+4.27); s=0.287; coat=vec3(1.0,0.54,0.012); species=0.0; }
            if (j==1) { p=vec3(0.24,0.362,z+4.14); s=0.212; coat=vec3(0.28,0.10,0.86); species=0.0; }
            if (j==2) { p=vec3(0.74,0.304,z+3.71); s=0.178; coat=vec3(1.0,0.78,0.02); species=1.0; }
            if (j==3) { p=vec3(-1.42,3.06,z+9.41); s=0.577; coat=vec3(0.89,0.74,1.0); species=2.0; }
            if (j>=8) {
                s=0.103+0.052*h;
                p=vec3(sign(h-0.49)*(0.62+0.52*cellValue(k+3.09)),s*1.71+0.16*cellValue(k+5.44),z+span*(0.17+0.42*cellValue(k+0.67)));
            }
            cub(p,s,coat,species,k);
            if (j==2 && visible(p,0.36)) {
                vec3 bow=p+s*vec3(0.576,0.529,-0.401);
                ball(bow,0.227*s,vec3(0.994,0.034,0.346),0.0);
                for (int sideId=0;sideId<2;sideId++) {
                    float side=2.0*float(sideId)-1.0;
                    oval(bow+s*vec3(0.274*side,0.081*side,0.0),s*vec3(0.186,0.293,0.197),vec3(0.967,0.027,0.219),0.0);
                }
            }
        }
        if (meets(vec3(0.0,4.63,z+span*0.59),vec3(4.31,2.29,3.97))) {
            for (int j=0;j<6;j++) {
                float k = float(j);
                float side = 2.0*fract(0.5*k)*2.0-1.0;
                vec3 p = vec3(side*(1.68+cellValue(k+1.03)),3.68+cellValue(k+0.17)*1.89,z+span*(0.49+0.18*cellValue(k)));
                if (j<2) {
                    p = vec3(side*1.83,3.971+0.137*side,z+9.51);
                    ball(p,0.491,palette(0.66+0.063*side),6.0);
                    if (side<0.0 && visible(p,0.961)) {
                        vec3 knot=p-vec3(0.0,0.493,0.0);
                        ball(knot,0.111,vec3(0.091,0.691,0.979),0.0);
                        for (int x=0;x<2;x++) {
                            float dir=2.0*float(x)-1.0;
                            oval(knot+vec3(dir*0.181,0.0,0.031),vec3(0.176,0.193,0.167),vec3(0.271,0.071,0.71),0.0);
                        }
                    }
                    pillar(p,1.91,0.009,vec3(1.0,0.77,0.39));
                } else {
                    tuft(p,0.416+0.43*cellValue(k*3.14),k);
                }
            }
        }
    }
    float stride = span/24.0;
    float stepZ = advance*24.0;
    // Clip each market row against the ray segment, including off-axis
    // and broadside views where the line stays in a row for its full length.
    float dirZ=1.0;
    if (ray.z<0.0) { dirZ= -1.0; }
    float invZ=1.0/max(abs(ray.z),0.000001);
    float origin=ceil(dirZ*(eye.z/stride+stepZ)-0.769/stride);
    for (int j=0;j<48;j++) {
        float row = dirZ*(origin+float(j));
        float z = (row-stepZ)*stride;
        float dz = (z-eye.z)*dirZ;
        if (dz>min(depth,22.0)*abs(ray.z)+0.769) { break; }
        float t0=max(0.0,(dz-0.769)*invZ);
        float t1=min(depth,(dz+0.769)*invZ);
        vec2 nearP=eye.xy+ray.xy*t0;
        vec2 farP=eye.xy+ray.xy*t1;
        vec2 hi=max(nearP,farP);
        vec2 lo=min(nearP,farP);
        if (lo.x>2.79 || hi.x< -2.79 || lo.y>3.111 || hi.y< -0.159) {
            if ((nearP.x*ray.x>0.0 && abs(nearP.x)>2.79) || (nearP.y>3.111 && ray.y>0.0) || (nearP.y< -0.159 && ray.y<0.0)) { break; }
            continue;
        }
        int firstSide=int(step(0.0,lo.x));
        int lastSide=int(step(0.0,hi.x));
        for (int i=firstSide;i<=lastSide;i++) {
            float side=2.0*float(i)-1.0;
            float left=min(side*lo.x,side*hi.x);
            float right=max(side*lo.x,side*hi.x);
            float key=row-24.0*floor(row/24.0)+32.0*float(i);
            if (fract(key*0.5)<0.1) {
                if (right>0.738) { stall(vec3(side*(1.88+cellValue(key+0.31)*0.46),0.0,z),key); }
            } else if (right>0.623 && left<1.563 && lo.y<0.811) {
                market(vec3(side*(1.031+0.267*cellValue(key+0.145)),0.0,z),key);
            }
            if (lo.y<0.213 && left<1.827) {
                for (int a=0;a<4;a++) {
                    float id = key+float(a)*78.0;
                    float x = side*(0.153+0.44*float(a)+0.24*cellValue(id+0.331));
                    if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.331) { continue; }
                    float r = 0.036+0.068*cellValue(id+3.14);
                    vec3 c = vec3(x,r,z+0.20*cellValue(id+1.91));
                    float h = cellValue(id*7.14);
                    if (h>0.78) {
                        c.y*=0.49;
                        crate(c,vec3(r,0.49*r,r),palette(h*4.0),8.0);
                    } else {
                        ball(c,r,palette(h),6.0*step(0.32,h));
                    }
                }
            }
        }
    }
}

vec3 skybox(vec3 v) {
    vec3 c = mix(vec3(1.0,0.82,0.89),vec3(0.021,0.666,1.0),smoothstep(-0.026,0.131,v.y));
    c = mix(c,vec3(0.026,0.021,0.399),smoothstep(0.11,0.45,v.y));
    float d = length(v-vec3(0.0098201509,0.1885468968,0.9820150876));
    c += sun*vec3(1.419,0.779,0.261)/(1.0+d*(14.31+d*317.0));
    c += sun*vec3(1.961,1.821,0.011)*(1.0-smoothstep(0.022,0.028,d));
    return c+vec3(1.06,0.943,0.714)*stars(v.xy*14.0,0.47);
}
vec3 shell(vec3 p) {
    vec3 pigment = dye;
    if (finish==5.0) {
        float glow = smoothstep(-0.91,0.714,n.y*0.64-0.44*n.x);
        float blush = 1.0-clamp(-dot(ray,n),0.0,1.0);
        vec3 cotton=mix(vec3(0.701,0.329,0.734),vec3(1.429,0.878,0.784),glow);
        return cotton+sun*blush*vec3(0.517,0.331,0.261);
    }
    if (finish>=10.0) { pigment = smile(dye); }
    if (finish==8.0) {
        float rim=max(abs(uvw.x),abs(uvw.z));
        if (abs(uvw.y)<0.91) { rim=abs(uvw.y); }
        pigment+=vec3(0.491,0.271,0.091)*smoothstep(0.69,0.96,cos(19.3*rim));
    }
    if (finish==4.0) { pigment = glazing(dye); }
    if (finish==6.0) {
        pigment = jawbreaker(dye,uvw);
        if (p.x<0.0) {
            float a = dot(uvw,vec3(0.9032831217,0.3745320261,0.2092973087));
            pigment = ribbon(0.024+0.178*floor(a*3.0));
            pigment += vec3(0.42,0.31,0.21)*smoothstep(0.89,0.98,fract(a*3.0));
        }
    }
    vec3 c = plastic(pigment,n,vec3(-0.5541498318,0.7805077592,-0.2893537657),1.169);
    float rim=1.0-clamp(-dot(n,ray),0.0,1.0);
    c += vec3(0.791,0.497,0.167)*sun*rim*rim;
    c+=glints(n,gloss*0.49);
    float shadow = 0.711+0.289*smoothstep(-0.693,0.23,n.y);
    vec3 skyBounce=vec3(0.046,0.014,0.079)*max(0.0,0.311-n.y);
    return (c*shadow+skyBounce)*mix(0.471,1.0,smoothstep(0.0,0.079,p.y));
}
vec3 lacquer(vec3 p) {
    float z = (p.z/period()+advance)*6.28318530718;
    float trail = sin(18.0*p.x+1.35*cos(z*3.0));
    vec3 candy = ribbon(0.624+0.141*cos(z*2.0)+p.x*0.49);
    return candy*0.839+vec3(0.056,0.019,0.157)+vec3(0.113,0.081,0.173)*trail*trail;
}

vec3 frame() {
    vec3 base = vec3(0.0);
    float wet = 1.0;
    float distanceSoFar = 0.0;
    for (int bounceId=0;bounceId<2;bounceId++) {
        depth = 23.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        boulevard();
        vec3 sky = skybox(ray);
        vec3 p = eye+depth*ray;
        float mist = smoothstep(13.0,22.0,depth+distanceSoFar);
        if (finish>=0.0) {
            vec3 color = shell(p);
            if (bounceId>0) { color=mix(color,vec3(0.23,0.117,0.31),0.581*smoothstep(0.071,0.692,p.y)); }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=23.0 || bounceId>0) { return base+wet*sky; }
        p = vec3(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        wet = mirror*0.631;
        base = (1.0-wet)*mix(lacquer(p),sky,mist);
        float ground=trackShadow(p);
        base*=ground;
        wet*=ground;
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
        if (wet<=0.001) { break; }
    }
    return base;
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
    phase = 6.28318530718*fract(time);
    advance = fract(time);
    vec2 uv = (gl_FragCoord.xy-0.5*resolution)/resolution.y;
    vec3 offset = -viewMatrix[3].xyz;
    vec3 rig = vec3(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    vec3 ahead = vec3(0.0,-0.0598922907,0.9982048455);
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.55,0.0)+shift*1.22;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    primary = vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead;
    ray = normalize(primary);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
