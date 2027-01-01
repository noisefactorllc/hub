#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float march;
uniform float bounce;
uniform float glow;
uniform float arch;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

vec3 eye;
vec3 ray;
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
    vec3 q = t*ray-v;
    float h = radius*radius-dot(q,q);
    if (h>0.0 && t>radius && t-radius<depth) {
        float s = t-sqrt(h);
        if (s<depth) {
            depth = s;
            n = (q-ray*sqrt(h))/radius;
            uvw = n;
            dye = paint;
            finish = kind;
        }
    }
}

void oval(vec3 p,vec3 axes,vec3 paint,float kind) {
    vec3 d = ray/axes;
    vec3 c = (p-eye)/axes;
    float a = dot(d,d);
    float t = dot(c,d)/a;
    // Measure the perpendicular distance to the ray without subtracting nearly equal positions.
    vec3 lateral = cross(c,d);
    float h = 1.0-dot(lateral,lateral)/a;
    if (h>0.0) {
        float chord = sqrt(h/a);
        float s = t-chord;
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = cross(lateral,d)/a-d*chord;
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
    vec3 hot = vec3(1.0,0.90,0.79)*windowGlint(max(0.0,dot(r,normalize(vec3(-0.71,0.64,-0.36)))));
    float pin = windowGlint(max(0.0,dot(r,normalize(vec3(0.92,0.38,0.12)))));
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
    vec3 mid = (p-eye)*sign(ray)*inv;
    vec3 lo = mid-extent*inv;
    vec3 hi = mid+extent*inv;
    return max(max(lo.x,lo.y),max(lo.z,0.0))<=min(min(hi.x,hi.y),min(hi.z,depth));
}

// The gaze follows a point on the path in front of each toy.
void cub(vec3 p,float s,vec3 fur,float species,float id) {
    if (!visible(p,s*1.97)) { return; }
    float hop = bounce*0.22*(1.0+sin(phase*2.0+id*12.0));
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
    vec2 q = vec2(uvw.x+0.147*sign((eye+ray*depth).x),uvw.y-0.138);
    vec2 u = vec2(abs(q.x),q.y);
    vec3 c = base;
    vec3 frost = vec3(1.0,0.89,0.83);
    float mask = length((u-vec2(0.291,0.0))*vec2(1.631,1.51));
    if (species>0.5 || (species==0.0 && base.g>0.67)) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    float muzzle = length((u-vec2(0.067,-0.23))*vec2(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2(0.58,-0.23))));
    float mouth = length((q+vec2(0.0,0.339))*vec2(4.627,4.81));
    if (mouth<1.0 && q.y< -0.203+0.251*u.x) {
        c = mix(vec3(0.94,0.06,0.19),vec3(0.17,0.014,0.05),smoothstep(-0.438,-0.36,q.y));
    }
    if (length((q+vec2(0.0,0.096))*vec2(1.0,1.51))<0.084) { c = vec3(0.111,0.027,0.10); }
    vec2 lens = (u-vec2(0.409,0.061))/vec2(0.276,0.333);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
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
void tuft(vec3 p,float r,float seed) {
    if (!visible(p,1.86*r)) { return; }
    vec3 foam = vec3(0.99,0.83,0.96);
    oval(p,r*vec3(1.35,0.57,0.78),foam,5.0);
    for (int i=0;i<5;i++) {
        float k = float(i)+seed;
        vec3 c = p+r*vec3(0.469*(float(i)-2.0),0.616*cellValue(k),-0.319);
        ball(c,r*(0.473+0.27*cellValue(k*3.21)),foam,5.0);
    }
}

void crate(vec3 p,vec3 axes,vec3 pigment,float kind) {
    vec3 v = eye-p;
    vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.00001));
    vec3 base = -v*sign(ray)*inv;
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

float stars(vec2 uv,float id) {
    vec2 p = floor(uv);
    vec2 v = (fract(uv)-vec2(0.5))*2.0;
    float k = cellValue(137.0*p.x+p.y+id);
    if (k<0.82) { return 0.0; }
    vec2 q = abs(v+vec2(cellValue(k*11.0)-0.5,cellValue(k*26.0)-0.5));
    float r = dot(q,q);
    float pulse = 0.17+0.61*(1.0+cos(phase*2.0+k*93.0));
    return pulse*(exp(-29.0*r)+exp(-49.0*min(q.x,q.y)-7.0*r));
}

float petal(vec2 q) {
    vec2 k = vec2(0.80901699,-0.58778525);
    vec2 p = vec2(abs(q.x),q.y);
    p -= 2.0*max(dot(k,p),0.0)*k;
    k.x = -k.x;
    p -= 2.0*max(dot(k,p),0.0)*k;
    p.x = abs(p.x);
    return dot(p-vec2(0.0,1.0),vec2(0.919,0.394));
}

float constellation(vec3 v) {
    vec2 field = v.xy*vec2(10.0,9.3);
    field.x += 4.0*advance;
    float lane = floor(field.y);
    field.x += cellValue(lane+0.419);
    float key = floor(field.x)-4.0*floor(field.x/4.0)+lane*9.0;
    vec2 q = fract(field)-vec2(0.5);
    q -= 0.54*(vec2(cellValue(key),cellValue(key+0.312))-vec2(0.5));
    float radius = 0.114+0.157*cellValue(key+0.54);
    float d = petal(q/radius);
    float star = (1.0-smoothstep(-0.034,0.061,d))+0.399*exp(-47.0*dot(q,q));
    return step(0.54,cellValue(key+0.813))*star*smoothstep(0.172,0.29,v.y);
}


void dolly(vec3 p,float s,vec3 hair,vec3 costume,float id) {
    if (!visible(p,s*2.09)) { return; }
    vec3 c = p+vec3(0.0,s*bounce*0.083*cos(phase+id),0.0);
    vec3 ivory = vec3(1.0,0.92,0.81);
    oval(c-vec3(0.0,s*1.04,0.0),s*vec3(0.71,0.77,0.60),costume,0.0);
    oval(c-s*vec3(0.0,1.16,0.16),s*vec3(0.57,0.62,0.5),ivory,0.0);
    oval(c,s*vec3(1.0,0.91,0.92),hair,0.0);
    oval(c-s*vec3(0.0,0.09,0.39),s*vec3(0.88,0.74,0.69),ivory,13.0);
    oval(c+s*vec3(0.0,0.59,-0.49),s*vec3(0.84,0.381,0.531),hair,0.0);
    oval(c+s*vec3(0.07,0.53,-0.714),s*vec3(0.426,0.391,0.401),hair,0.0);
    for (int j=0;j<2;j++) {
        float side = 2.0*float(j)-1.0;
        vec3 bun = c+s*vec3(side*0.991,0.463,0.14);
        oval(bun,s*vec3(0.52,0.71,0.71),hair,0.0);
        ball(bun+s*vec3(-side*0.29,0.387,-0.451),0.239*s,vec3(0.99,0.08,0.49),0.0);
        oval(c+s*vec3(0.71*side,-1.09+side*0.13*bounce*sin(phase*2.0+id),0.04),s*vec3(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
vec3 dollface(vec3 base) {
    if (uvw.z>0.0) { return base; }
    vec2 q = vec2(abs(uvw.x),uvw.y);
    vec2 eyeUV = (q-vec2(0.433,0.062))/vec2(0.286,0.362);
    if (length(eyeUV)<1.0) { return eyes(eyeUV,vec3(0.37,0.10,0.19)); }
    if (length((q-vec2(0.68,-0.30))*vec2(1.0,1.11))<0.15) { return vec3(1.0,0.19,0.37); }
    if (length((q+vec2(0.0,0.317))*vec2(4.877,4.811))<1.0 && q.y< -0.181+0.15*q.x) {
        return mix(vec3(1.0,0.09,0.21),vec3(0.17,0.02,0.04),smoothstep(-0.421,-0.357,q.y));
    }
    if (length((q+vec2(0.0,0.079))*vec2(1.0,1.52))<0.042) { return vec3(0.27,0.061,0.085); }
    return base;
}

void bloom(vec3 p,float r,vec3 paint,float seed) {
    if (!visible(p,r*1.14)) { return; }
    for (int j=0;j<11;j++) {
        float a = 0.5711987*float(j)+seed;
        vec2 dir = vec2(cos(a),sin(a));
        vec3 c = p+r*vec3(dir*0.44,0.0);
        vec3 v = c-eye;
        float t = dot(ray,v);
        float m = clamp(dot((eye+t*ray-c).xy,dir),-0.11*r,0.34*r);
        ball(c+vec3(dir*m,0.0),r*0.19,paint,0.0);
    }
    ball(p-vec3(0.0,0.0,0.083*r),r*0.32,vec3(1.0,0.62,0.028),0.0);
}

void palm(vec3 p,float s) {
    if (!visible(p+vec3(0.0,s*0.66,0.0),s*0.937)) { return; }
    vec3 tip = p+vec3(0.0,s,0.0);
    pillar(p,s,0.044*s,vec3(0.62,0.29,0.07));
    ball(tip,s*0.098,vec3(0.81,0.391,0.071),0.0);
    if (!visible(tip,s*0.713)) { return; }
    // Use tangent frames to join two leaves along each arcing frond.
    vec3 origin=eye;
    vec3 look=ray;
    for (int i=0;i<7;i++) {
        float a=float(i)*0.897598;
        vec3 d=vec3(cos(a),0.0,sin(a));
        vec3 side=vec3(-d.z,0.0,d.x);
        float rise=0.151+0.044*cos(3.0*a);
        vec3 first=tip;
        for (int j=0;j<2;j++) {
            vec3 last=tip+s*(d*0.226+vec3(0.0,rise,0.0));
            if (j==1) { last=tip+s*(d*0.593+vec3(0.0,-0.079+0.067*sin(2.0*a),0.0)); }
            vec3 axis=normalize(last-first);
            vec3 up=cross(side,axis);
            vec3 v=origin-0.5*(first+last);
            eye=vec3(dot(v,axis),dot(v,up),dot(v,side));
            ray=vec3(dot(look,axis),dot(look,up),dot(look,side));
            float previous=depth;
            oval(vec3(0.0),vec3(0.5*length(last-first)+0.049*s,s*0.044,s*0.093),vec3(0.027,0.743-0.121*float(j),0.327),6.0);
            if (depth<previous) { n=n.x*axis+n.y*up+n.z*side; }
            first=last;
        }
    }
    eye=origin;
    ray=look;
}

void imp(vec3 p,float s,float id,vec3 fur) {
    if (!visible(p,s*1.90)) { return; }
    vec3 c = p+vec3(0.0,s*bounce*0.18*(1.0+cos(phase*2.0+id)),0.0);
    ball(c,s,fur,15.0+floor(3.0*cellValue(id+0.39)));
    for (int i=0;i<2;i++) {
        float side = 2.0*float(i)-1.0;
        vec3 e = c+s*vec3(0.61*side,0.76,0.04);
        ball(e,0.29*s,fur,0.0);
        ball(e-vec3(0.0,0.0,s*0.13),0.202*s,vec3(1.0,0.35,0.55),0.0);
        oval(c+s*vec3(side*0.46,-0.81,-0.32),s*vec3(0.33,0.29,0.37),fur,0.0);
    }
    if (cellValue(id)<0.31) {
        vec3 c0 = c+vec3(0.0,s*0.93,0.0);
        pillar(c0,0.425*s,0.073*s,fur);
        ball(c0+vec3(0.0,0.46*s,0.0),0.16*s,palette(id+0.67),0.0);
    } else {
        bonnet(c+s*vec3(0.119,0.941,-0.26),s*0.591,id);
    }
}
vec3 features(vec3 base,vec3 p) {
    if (uvw.z>0.0) { return base; }
    vec2 q = vec2(uvw.x+0.16*sign(p.x),uvw.y-0.14);
    float x = abs(q.x);
    if (finish==15.0) {
        vec2 lens = q/vec2(0.476,0.489);
        if (length(lens)<0.81) { return eyes(lens*1.21,vec3(0.02,0.61,0.99)); }
        if (length(lens)<1.0) { return vec3(0.99,0.89,0.96); }
    } else {
        vec2 lens = vec2(x-0.354,q.y-0.034)/vec2(0.241,0.297);
        if (length(lens)<1.0) { return eyes(lens,vec3(0.42,0.11,0.52)); }
        if (finish==17.0 && length(vec2(x-0.113,q.y+0.27))<0.209) { return vec3(1.0,0.73,0.69); }
    }
    if (length(vec2(x,q.y+0.415)*vec2(1.0,1.18))<0.162) {
        return mix(vec3(1.0,0.051,0.21),vec3(0.16,0.01,0.056),smoothstep(-0.51,-0.42,q.y));
    }
    if (length(vec2(x-0.58,q.y+0.27))<0.14) { return vec3(1.0,0.09,0.22); }
    return base;
}

void grandstand() {
    if (meets(vec3(0.0,0.77,3.73),vec3(1.51,0.611,1.56))) {
    for (int j=0;j<23;j++) {
        float k=float(j);
        float h=cellValue(k+0.53);
        float signX=sign(h-0.5);
        float x=signX*(0.37+0.84*cellValue(k+0.69));
        float z=2.49+2.49*cellValue(k+1.03);
        if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.417) { continue; }
        float y=0.39+0.149*(z-2.54)+0.36*cellValue(k+0.723);
        float s=0.067+0.094*cellValue(k+1.27);
        vec3 c=vec3(x,y,z);
        if (!visible(c,0.417)) { continue; }
        imp(c,s,k,palette(cellValue(k+0.34)));
        if (cellValue(k+0.172)<0.54) {
            vec3 p=c+vec3(0.153*signX,-0.073,-0.129);
            garland(p,0.046+0.047*cellValue(k+0.817),k);
        } else {
            ball(c+vec3(-0.072*signX,-0.091,0.037),0.094,palette(k*0.717),0.0);
        }
    }
    }
    if (!meets(vec3(-2.981,1.63,5.31),vec3(2.41,1.961,2.13)) &&
        !meets(vec3(2.981,1.63,5.31),vec3(2.41,1.961,2.13))) { return; }
    for (int j=0;j<17;j++) {
        float k=float(j);
        float h=cellValue(k+0.631);
        float signX=sign(h-0.5);
        float x=signX*(1.29+3.41*cellValue(k+0.917));
        float z=3.97+2.718*cellValue(k+1.91);
        if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.917) { continue; }
        float y=1.14+1.871*cellValue(k+1.61);
        float s=0.217+0.249*cellValue(k+0.38);
        vec3 p=vec3(x,y,z);
        if (!meets(vec3(x,y*0.5,z),vec3(0.671,y*0.51+s,0.831))) { continue; }
        crate(vec3(x,y*0.5,z),vec3(0.219,y*0.5,0.38),palette(h)*0.59,9.0);
        ball(p,s,palette(cellValue(k+0.137)),7.0);
        for (int i=0;i<4;i++) {
            float u=float(i);
            vec3 c=vec3(x+0.26*sin(u*3.91),0.61+0.19*u,z-0.39);
            ball(c,s*0.61,palette(h+u*0.23),0.0);
        }
    }
}

void crystalStage() {
    vec3 spire=vec3(1.011,2.761,5.29);
    if (!meets(spire-vec3(0.0,0.846,0.0),vec3(0.81,1.011,0.783))) { return; }
    for (int j=0;j<4;j++) {
        vec3 face=vec3(0.0,0.389,-1.0);
        if (j==1) { face.z=1.0; }
        if (j>=2) { face=vec3(2.0*float(j)-5.0,0.389,0.0); }
        float den=dot(face,ray);
        if (den>= -0.0001) { continue; }
        float t=dot(face,spire-eye)/den;
        if (t<=0.0 || t>depth) { continue; }
        vec3 a=eye+ray*t-spire;
        float width= -a.y*0.389;
        if (a.y>0.0 || a.y< -1.76 || max(abs(a.x),abs(a.z))>width+0.0001) { continue; }
        depth=t;
        vec3 f=a/max(0.001,width);
        float line=dot(f,face.zxy);
        n=normalize(face);
        uvw=vec3(f.x+f.z,f.y,line);
        dye=vec3(0.113,0.043,0.217);
        finish=4.0;
    }
}

void baubles() {
    if (!meets(vec3(0.0,0.633,3.311),vec3(0.47,0.658,1.689))) { return; }
    for (int i=0;i<19;i++) {
        float k=float(i);
        float t=fract((k+0.61)/19.0-advance);
        float z=1.98+t*2.831;
        float y=0.229+0.209*(z-1.91)+0.061*cellValue(k);
        float side=sign(cellValue(k+1.371)-0.5);
        float x=side*(0.167+0.029*z);
        float r=(0.026+0.032*cellValue(k+0.277))*smoothstep(0.0,0.081,t)*(1.0-smoothstep(0.919,1.0,t));
        if (r<0.0001) { continue; }
        vec3 p=vec3(x,y,z);
        if (!visible(p,r*2.91)) { continue; }
        if (i<7) {
            garland(p,r,k);
        } else {
            ball(p,r,palette(k*0.761),0.0);
            vec3 a=p+vec3(side*r*0.641,0.861*r,0.0);
            ball(a,r*0.46,vec3(1.0,0.73,0.137),0.0);
        }
    }
}
void balloonTrim() {
    if (!meets(vec3(0.0,0.279,1.84),vec3(1.1,0.33,0.337))) { return; }
    for (int j=0;j<7;j++) {
        float k=float(j);
        float x=1.821*(fract(k/7.0+advance)-0.5);
        float r=(0.161+0.147*cellValue(k+0.071))*(1.0-smoothstep(0.611,0.911,abs(x)));
        if (r<0.001) { continue; }
        vec3 c=vec3(x,r*0.721,1.719+0.191*cellValue(k+0.413));
        if (!visible(c,r*1.36)) { continue; }
        ball(c,r,palette(cellValue(k+0.173)),0.0);
        vec3 p=c+vec3(0.23,0.83,-0.51)*r;
        ball(p,r*0.186,palette(k*0.23),0.0);
        ball(p-vec3(0.467*r,0.0,0.0),r*0.186,palette(k*0.23),0.0);
    }
}
void gem(vec3 p,float s,float id) {
    if (!visible(p,1.14*s)) { return; }
    float h = cellValue(id);
    if (h>0.77) {
        for (int a=0;a<6;a++) {
            float k = float(a);
            float r = s*(0.66-0.089*k);
            vec3 c = p+s*vec3(0.12*cos(k),0.22*k-0.54,0.14*sin(k));
            oval(c,vec3(r,0.23*s,r),ribbon(k*0.14),0.0);
        }
    } else if (h<0.113) {
        imp(p,s*0.641,id,palette(h+0.431));
    } else {
        ball(p,s*0.781,palette(h),0.0);
        for (int i=0;i<3;i++) {
            float k = float(i)+id*7.17;
            vec3 c = p+s*(vec3(cellValue(k),cellValue(k+0.13),cellValue(k+0.31))-vec3(0.5))*1.4;
            ball(c,s*0.31,palette(cellValue(k+0.73)),0.0);
        }
    }
}
// A pair of tangent endcaps and their common conic envelope.
void taper(vec3 fromPoint,vec3 toPoint,float rootRadius,float tipRadius,vec3 pigment,float kind) {
    vec3 axis = toPoint-fromPoint;
    float span = length(axis);
    if (!visible(0.5*(fromPoint+toPoint),span*0.5+rootRadius)) { return; }
    axis /= span;
    ball(fromPoint,rootRadius,pigment,kind);
    ball(toPoint,tipRadius,pigment,kind);
    vec3 ro = eye-fromPoint;
    float slope = (rootRadius-tipRadius)/span;
    float cost = 1.0-slope*slope;
    float h = dot(axis,ro);
    float dy = dot(axis,ray);
    float a = cost-dy*dy;
    float b = cost*dot(ro,ray)+(rootRadius*slope-h)*dy;
    float c = cost*dot(ro,ro)-h*h+(2.0*slope*h-rootRadius)*rootRadius;
    float det = b*b-a*c;
    if (det<=0.0) { return; }
    float dist = 0.0;
    if (abs(a)<0.000001) {
        if (b>= -0.000001) { return; }
        dist = -0.5*c/b;
    } else { dist = (-b-sqrt(det))/a; }
    float y = h+dy*dist;
    if (dist<=0.0001 || dist>=depth || y<rootRadius*slope || y>span+tipRadius*slope) { return; }
    depth = dist;
    vec3 d = ro+ray*dist;
    n = normalize(cost*d+axis*(slope*rootRadius-y));
    uvw = n;
    dye = pigment;
    finish = kind;
}
void catEars(vec3 p,float s,vec3 coat) {
    for (int i=0;i<2;i++) {
        float side=2.0*float(i)-1.0;
        vec3 root=p+s*vec3(0.714*side,0.667,-0.319);
        vec3 tip=p+s*vec3(1.047*side,1.252,-0.291);
        taper(root,tip,s*0.376,s*0.083,coat,0.0);
        taper(root+s*vec3(-0.023*side,0.044,-0.217),tip+s*vec3(-0.043*side,-0.141,-0.107),s*0.219,s*0.053,vec3(0.51,0.017,0.116),0.0);
    }
}
void gatekeepers() {
    if (meets(vec3(0.0,0.987,3.56),vec3(0.987,0.533,0.49))) {
        for(int j=0;j<2;j++) {
            float side=2.0*float(j)-1.0;
            vec3 color=vec3(1.0,0.55,0.551);
            if (j==0) { color=vec3(1.0,0.77,0.07); }
            vec3 p=vec3(0.411*side,0.946+0.017*side,3.397+0.031*side);
            float size=0.161;
            if (visible(p,size*2.37)) {
                oval(p,size*vec3(1.093,0.927,0.93),color,11.0);
                oval(p-size*vec3(0.0,0.931,0.0),size*vec3(0.743,0.95,0.617),color,0.0);
                catEars(p,size*0.896,color);
                ball(p-size*vec3(0.0,0.84,0.593),size*0.271,vec3(0.971,0.071,0.183),0.0);
                for(int i=0;i<2;i++) {
                    float t=2.0*float(i)-1.0;
                    ball(p+size*vec3(t*0.631,-0.721,-0.271),size*0.27,vec3(0.99,0.807,0.67),0.0);
                }
            }
        }
    }
    if (meets(vec3(0.073,1.591,5.033),vec3(1.179,0.831,0.917))) {
        for(int j=0;j<5;j++) {
            float k=float(j);
            vec3 p=vec3(-0.881+0.391*k,1.051+0.103*cellValue(k+0.31),4.819);
            if (!visible(p,0.517)) { continue; }
            if (j!=2) { crate(p-vec3(0.0,0.147,0.0),vec3(0.189,0.144,0.141),palette(k*0.241),9.0); }
            imp(p+vec3(0.0,0.087,0.0),0.103,k,palette(k*0.131));
        }
    }
}
void candyBank() {
    if (!meets(vec3(0.0,0.678,3.88),vec3(1.97,1.01,2.64))) { return; }
    float invZ=1.0/max(0.04,abs(ray.z));
    float stepBase=floor(10.0*advance);
    for (int j=0;j<20;j++) {
        float row = float(j)+stepBase;
        float k = row-10.0*advance;
        float z = 1.74+0.22*k;
        if (z-eye.z>depth+0.51) { break; }
        float t = clamp((z-eye.z)/max(0.07,abs(ray.z))*sign(ray.z),0.0,depth);
        vec2 q = eye.xy+ray.xy*t;
        float reach=0.329*invZ;
        if (abs(q.x)>1.713+reach && abs(q.x)>abs(eye.x) && ray.z>0.071) { break; }
        if (q.y>0.696+0.17*(z-1.941)+reach || abs(q.x)>1.707+reach) { continue; }
        float offset = 0.17*(z-1.941);
        float side = sign(q.x);
        float key = row-10.0*floor(row/10.0);
        float h = 22.0*step(0.0,side)+key;
        float front = 1.0-smoothstep(1.48,3.29,k);
        float fade = smoothstep(-1.0,0.0,k)*(1.0-smoothstep(17.0,19.0,k));
        float lo = max(0.0,ceil((abs(q.x)-0.441-reach)/0.31));
        float hi = min(4.0,floor((abs(q.x)-0.172+reach)/0.31));
        for (int i=int(lo);i<=int(hi);i++) {
            float id = h+float(i)*51.0;
            float x = 0.29+float(i)*0.31+0.148*cellValue(id+0.18);
            if (abs(abs(q.x)-x)>reach+0.129) { continue; }
            float y = 0.131+0.069*x+offset+0.206*cellValue(id+0.71);
            float r = 0.12+0.13*cellValue(id+0.43);
            x-=0.117*front;
            r+=0.094*front;
            y-=0.17*front;
            if (i==0) { x=mix(x,0.226,front); r=mix(r,0.171,front); }
            r*=fade;
            if (r<0.001) { continue; }
            if (abs(abs(q.x)-x)>r+0.42) { continue; }
            gem(vec3(side*x,y,z),r,id);
        }
    }
}

void parade() {
    balloonTrim();
    candyBank();
    gatekeepers();
    if (meets(vec3(-0.24,0.89,5.399),vec3(0.741,0.431,0.748))) {
        for (int i=0;i<5;i++) {
            float k=float(i);
            float width=0.639-0.031*k;
            oval(vec3(-0.24,0.63+0.109*k,5.479),vec3(width,0.137,width),palette(k*0.139),0.0);
        }
        for (int i=0;i<5;i++) {
            float k=float(i);
            garland(vec3(-0.639+0.19*k,0.967+0.063*cos(k*2.91),5.04),0.073,k);
        }
    }
    crystalStage();
    baubles();
    dolly(vec3(-0.201,1.967,5.489),0.475,vec3(0.01,0.24,0.84),vec3(0.9,0.7,0.72),0.76);
    if (meets(vec3(0.0,1.381,4.19),vec3(1.81,1.66,2.19))) {
    for (int j=0;j<10;j++) {
        float k = float(j);
        float h = cellValue(k);
        float side = 2.0*step(0.5,h)-1.0;
        float s = 0.101+0.089*cellValue(k+0.35);
        vec3 p = vec3(side*(0.53+0.511*cellValue(k+0.71)),0.52+0.29*cellValue(k+0.13),3.51+1.36*cellValue(k+2.17));
        vec3 coat = palette(cellValue(k+0.82));
        float species = floor(h*2.99);
        if (j==0) { p=vec3(-0.633,0.777,2.64); s=0.203; coat=vec3(1.0,0.54,0.02); species=2.0; }
        if (j==1) { p=vec3(0.611,0.811,2.71); s=0.208; coat=vec3(0.012,0.71,0.69); species=0.0; }
        if (j==2) { p=vec3(-1.039,2.29,5.71); s=0.393; coat=vec3(1.0,0.65,0.02); species=0.0; }
        if (j==3) { p=vec3(0.389,1.041,4.611); s=0.247; coat=vec3(0.14,0.83,0.81); species=0.0; }
        if (j==4) { p=vec3(0.881,0.87,3.47); s=0.186; coat=vec3(1.0,0.37,0.61); species=1.0; }
        if (j==5) { p=vec3(-0.40,0.752,3.62); s=0.184; coat=vec3(1.0,0.68,0.03); species=0.0; }
        cub(p,s,coat,species,k);
    }
    }
    rainbow(vec3(0.11,2.33,8.63),1.71,1.27*arch,1.39,0.489);
    for (int i=0;i<2;i++) {
        float side = 2.0*float(i)-1.0;
        rainbow(vec3(2.74*side+0.06,1.47,5.92),2.06,(1.49+side*0.096)*arch,0.84,0.58);
        tuft(vec3(0.87*side,2.931+side*0.119,7.17),0.528,side);
        palm(vec3(side*(0.759+0.013*side),0.437,4.49),0.881+0.209*side);
        bloom(vec3(side*1.11,1.644+0.189*side,4.71),0.329,palette(0.31+0.07*side),side);
        crate(vec3(-1.39*side,0.8,5.87),vec3(0.48,0.8,0.43),palette(side*0.69),8.0);
    }
    if (meets(vec3(0.0,0.621,4.37),vec3(0.87,0.681,2.947))) {
    for (int i=0;i<6;i++) {
        float j=float(i);
        float z=2.73+0.451*j;
        float y=0.13+0.096*j;
        crate(vec3(0.0,y*0.5,z),vec3(0.49+0.064*j,y*0.5,0.226),palette(j*0.42),9.0);
    }
    float tread = 0.195+march*0.091;
    // Each stair carries its own color and passengers along the incline.
    float walk = 10.0*advance;
    for (int j=0;j<19;j++) {
        float number = float(j)+floor(walk);
        float ticket = number-10.0*floor(number/10.0);
        float u = number-walk;
        float z = 1.93+u*tread;
        if (z-eye.z>depth+0.4) { break; }
        float span = (z-eye.z)*ray.x+eye.x*ray.z;
        if (abs(span)>0.591) { continue; }
        float weight = smoothstep(-1.0,0.03,u)*(1.0-smoothstep(16.0,18.0,u));
        float y = (0.091+0.177*(z-1.91))*weight;
        if (y<=0.001) { continue; }
        float width = 0.141+z*0.037;
        float lamp=0.771+0.236*cos(ticket*0.62831853);
        vec3 stepTint = mix(ribbon(ticket*0.1+0.57),ribbon(lamp),0.703);
        crate(vec3(0.0,y*0.5,z),vec3(width,y*0.5,tread*0.501),stepTint,8.0);
        float side = 2.0*step(4.5,ticket)-1.0;
        if (fract(ticket*0.2)<0.012) {
            float size = (0.079+0.013*side)*weight;
            vec3 p = vec3(0.031*side,y+size*1.039,z);
            imp(p,size,ticket,palette(0.421+0.316*side));
        } else {
            vec3 p = vec3(width*side*0.79,y+0.026*weight,z);
            ball(p,0.036*weight,vec3(1.0,0.611,0.024),0.0);
        }
    }
    }
    if (ray.y>0.033 || eye.y>2.0) {
        for (int i=0;i<13;i++) {
            float j = float(i);
            float x = 9.1*(fract(cellValue(j)+advance)-0.5);
            vec3 p = vec3(x,2.53+1.61*cellValue(j+0.273),5.24+1.4*cellValue(j+0.33));
            ball(p,(0.059+0.13*cellValue(j+0.86))*(1.0-smoothstep(4.01,4.55,abs(x))),vec3(0.27,0.62,0.99),7.0);
        }
    }
    grandstand();
}

vec3 frame() {
    depth=31.0;
    finish= -1.0;
    if (eye.y>0.0 && ray.y< -0.001) { depth=min(31.0,-eye.y/ray.y); }
    parade();
    vec3 c = mix(vec3(0.99,0.48,0.27),vec3(0.043,0.071,0.29),smoothstep(-0.11,0.32,ray.y));
    c = mix(c,vec3(0.084,0.01,0.089),smoothstep(0.26,0.511,ray.y));
    c += glow*vec3(1.97,1.17,0.36)*constellation(ray);
    if (finish>=0.0) {
        vec3 pigment = dye;
        if (finish>=15.0) { pigment=features(dye,eye+depth*ray); }
        else if (finish>=10.0) { pigment=smile(dye); }
        if (finish==13.0) { pigment=dollface(dye); }
        if (finish==4.0) {
            float line=uvw.x*24.0;
            float crease=smoothstep(0.81,0.99,cos(line));
            vec3 gemTint=ribbon(0.21*uvw.x+0.41);
            pigment+=0.38*gemTint*crease+vec3(0.81,0.47,0.169)*smoothstep(0.979,0.997,cos(line*0.31));
        }
        if (finish==6.0) {
            float spine=1.0-smoothstep(0.07,0.18,abs(uvw.z));
            pigment+=vec3(0.082,0.196,0.101)*cos(28.0*uvw.x-4.9*abs(uvw.z))+spine*vec3(0.071,0.151,0.039);
        }
        if (finish==7.0) { pigment=ribbon(dot(uvw,vec3(0.40,0.119,0.21))); }
        if (finish==8.0) {
            pigment += glow*vec3(0.51,0.29,0.36)*smoothstep(0.85,0.99,abs(uvw.z));
            pigment += vec3(0.13)*smoothstep(0.91,0.98,cos(uvw.x*18.9));
            if (uvw.y>0.999) {
                float gold = 1.0-smoothstep(-0.03,0.086,petal(vec2(3.61*uvw.x,-1.91*uvw.z)));
                pigment = mix(pigment,vec3(1.43,0.821,0.19),0.86*gold);
                pigment += glow*vec3(0.43,0.27,0.201)*smoothstep(0.77,0.91,abs(uvw.x));
            }
        }
        if (finish==8.0) {
            float edge = max(abs(uvw.z),abs(uvw.x));
            vec3 tube = mix(vec3(0.16,0.841,1.0),vec3(1.0,0.41,0.793),smoothstep(-0.81,0.71,uvw.x));
            pigment+=glow*tube*smoothstep(0.714,0.968,edge);
        }
        if (finish==9.0) {
            pigment+=vec3(0.56,0.13,0.19)*smoothstep(0.936,0.97,cos(21.7*uvw.y));
        }
        c = plastic(pigment,n,normalize(vec3(0.55,0.93,-0.32)),1.17);
        float edge = 1.0-clamp(-dot(n,ray),0.0,1.0);
        c += glow*vec3(0.93,0.521,0.174)*edge*edge*(0.693+0.307*edge);
        if (finish==2.0) { c+=dye*0.32+glow*vec3(0.139,0.07,0.183); }
        if (finish==5.0) { c+=glow*vec3(0.371,0.241,0.091); }
        vec3 pos = eye+ray*depth;
        float ao = mix(0.68,1.0,smoothstep(-0.451,0.41,n.y));
        ao *= 0.81+0.19*smoothstep(0.31,1.74,pos.y);
        if (finish>9.0) { ao=mix(ao,1.0,0.42); }
        if (finish==8.0) { ao*=0.93; }
        c*=ao;
        float shade=0.497+0.503*smoothstep(-0.441,0.471,n.y);
        c*=mix(shade,1.0,smoothstep(0.93,2.48,pos.y));
        float fill=0.661+0.339*smoothstep(-0.4,0.241,n.x+0.41*n.y);
        c*=fill;
        float approach=1.0-smoothstep(0.137,0.56,abs(pos.x));
        c*=1.0-0.176*(1.0-approach)*(1.0-smoothstep(0.399,1.119,pos.y));
        c+=glow*vec3(0.313,0.079,0.416)*approach*(1.0-smoothstep(0.411,1.071,pos.y));
        c+=glints(n,gloss*0.521);
        c+=glow*vec3(0.47,0.219,0.081)*edge*edge*smoothstep(-0.32,0.31,n.y);
    } else if (depth<31.0) {
        vec3 p=eye+ray*depth;
        c=vec3(0.19,0.061,0.21)+0.21*ribbon(0.314*p.x+0.523)*exp(-depth*0.23);
    }
    c += glow*vec3(1.191,0.89,0.371)*(stars(ray.xy*16.9,0.18)+0.391*stars(ray.xy*36.43,0.761));
    return c;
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
    vec3 ahead = normalize(vec3(0.0,-0.046,1.0));
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.57,0.0)+shift*1.08;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    ray = normalize(vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
