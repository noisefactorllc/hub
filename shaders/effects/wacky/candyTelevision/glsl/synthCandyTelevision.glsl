#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float current;
uniform float bounce;
uniform float mirror;
uniform float broadcast;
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
    vec3 q = d*t-c;
    float h = 1.0-dot(q,q);
    if (h>0.0) {
        float s = t-sqrt(h/a);
        if (s>0.0001 && s<depth) {
            depth = s;
            uvw = d*s-c;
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
// The gaze follows a point on the path in front of each toy.
void cub(vec3 p,float s,vec3 fur,float species,float id) {
    if (!visible(p,s*(1.97+0.437*step(0.39,species)))) { return; }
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
        vec3 boot=fur;
        if (species==2.0) { boot=vec3(1.0,0.131,0.424); }
        oval(foot,s*vec3(0.281,0.387,0.41),boot,0.0);
        oval(c+s*vec3(0.65*side,-0.96+0.13*side*sin(phase*2.0+id)*bounce,-0.2),s*vec3(0.207,0.43,0.26),fur,0.0);
        vec3 e = c+s*vec3(0.69*side,0.61,0.061);
        if (species==1.0) {
            e.y += 0.474*s;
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
    vec2 q = vec2(uvw.x+0.167*clamp((eye+ray*depth).x*1.481,-1.0,1.0),uvw.y-0.138);
    vec2 u = vec2(abs(q.x),q.y);
    vec3 c = base;
    vec3 frost = vec3(1.0,0.89,0.83);
    float mask = length((u-vec2(0.25,0.0))*vec2(1.71,1.57));
    if (species>1.5) { c = mix(frost,c,smoothstep(0.91,1.01,mask)); }
    float muzzle = length((u-vec2(0.067,-0.23))*vec2(3.73,3.92));
    c = mix(frost,c,smoothstep(0.86,1.03,muzzle));
    c = mix(c,vec3(1.0,0.09,0.36),1.0-smoothstep(0.10,0.143,length(u-vec2(0.58,-0.23))));
    float mouth = length((q+vec2(0.0,0.279))*vec2(5.711,4.717));
    if (mouth<1.0) {
        c = mix(vec3(0.94,0.06,0.19),vec3(0.17,0.014,0.05),smoothstep(-0.32,-0.27,q.y));
    }
    if (length((q+vec2(0.0,0.116))*vec2(1.0,1.51))<0.084) { c = vec3(0.111,0.027,0.10); }
    if (species==2.0) {
        c=mix(c,vec3(0.016,0.841,0.919),1.0-smoothstep(-0.47,-0.404,q.y));
        vec2 rim = (u-vec2(0.396,0.04))/vec2(0.36,0.413);
        float ring = length(rim);
        if (ring<0.839) { return eyes(rim*1.19,vec3(0.19,0.31,0.391)); }
        if (ring<0.988) { return vec3(0.35,0.11,0.347)+vec3(0.49)*(rim.y*0.51+0.49); }
        if (ring<1.097) { return vec3(0.91,0.57,0.17); }
        if (length((q+vec2(0.0,0.51))*vec2(2.29,1.0))<0.199) { return vec3(0.96,0.039,0.09); }
    }
    if (species==1.0) {
        if (length((q+vec2(0.0,0.449))*vec2(1.531,1.0))<0.211) { c=vec3(1.0,0.119,0.361); }
        float smileLine=abs(length(u-vec2(0.099,-0.119))-0.104);
        if (smileLine<0.017 && u.y< -0.133) { c=vec3(0.092,0.017,0.091); }
    }
    vec2 lens = (u-vec2(0.36,0.07))/vec2(0.264,0.316);
    if (length(lens)<1.0) { return eyes(lens,palette(0.081+0.19*species)); }
    return c;
}

void tuft(vec3 p,float r,float seed) {
    if (!visible(p,1.86*r)) { return; }
    vec3 foam = vec3(0.99,0.83,0.96);
    oval(p,r*vec3(1.35,0.57,0.78),foam,5.0);
    for (int i=0;i<5;i++) {
        float k = float(i)+seed;
        vec3 c = p+r*vec3(0.52*(float(i)-2.0),0.41*cellValue(k),-0.21);
        ball(c,r*(0.34+0.32*cellValue(k*3.21)),foam,5.0);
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

float stripe(vec2 q,float s) {
    return 1.0-smoothstep(0.0,0.021,max(0.0,length(q)-s));
}
vec3 sunset(vec2 coord) {
    vec2 p = coord*vec2(1.31,1.0);
    float y = p.y+0.431;
    vec3 sky = mix(vec3(1.0,0.63,0.71),vec3(0.011,0.84,1.0),smoothstep(0.01,1.289,y));
    float arc = length(vec2(p.x*0.86,y));
    if (arc<1.31 && arc>0.952) { sky=mix(sky,ribbon(1.44-arc*1.73),0.74); }
    float solar = length(vec2(p.x,y-0.41));
    sky += vec3(0.679,0.29,0.11)*exp(-3.451*solar);
    sky = mix(sky,vec3(1.71,0.841,0.067),1.0-smoothstep(0.309,0.34,solar));
    if (y<0.0) {
        float w = y*43.0+phase*3.0;
        float water = sin(w+0.713*sin(6.19*p.x+w));
        sky = mix(vec3(0.041,0.46,0.91),vec3(0.34,0.96,1.19),0.5+0.51*water);
        sky += vec3(1.0,0.63,0.21)*exp(-5.1*abs(p.x))*smoothstep(0.13,0.71,water);
    }
    for (int j=0;j<3;j++) {
        float k = float(j);
        float h = 0.113+0.118*k;
        float x = 2.43*(fract((p.x+1.21)/2.43-advance+k*0.43)-0.5);
        float q = y-h;
        float cloud = max(stripe(vec2(x,q)*vec2(0.31,1.51),0.152),stripe(vec2(x-0.083,q-0.021),0.159));
        cloud=max(cloud,stripe(vec2(x+0.18,q-0.083),0.11));
        sky=mix(sky,mix(vec3(1.0,0.171,0.56),vec3(1.17,0.92,1.0),smoothstep(-0.096,0.101,q)),cloud);
    }
    return sky;
}

void rod(vec3 a,vec3 b,float r,vec3 metal) {
    vec3 axis=b-a;
    vec3 v=eye-a;
    float dr=dot(ray,axis);
    float u=clamp((dot(v,axis)-dot(v,ray)*dr)/max(0.00001,dot(axis,axis)-dr*dr),0.0,1.0);
    ball(a+axis*u,r,metal,0.0);
}
void skyline() {
    if (!meets(vec3(0.0,2.36,8.01),vec3(4.62,2.71,1.96))) { return; }
    for (int j=0;j<38;j++) {
        float k=float(j);
        float side=sign(cellValue(k+0.831)-0.5);
        float x=side*(0.13+4.21*cellValue(k+0.91));
        float z=6.64+2.81*cellValue(k+0.161);
        float span = (x-eye.x)*ray.z-(z-eye.z)*ray.x;
        if (abs(span)>0.159) { continue; }
        float y=1.34+1.74*cellValue(k+0.751);
        vec3 p=vec3(x,0.0,z);
        vec3 coat=palette(cellValue(k+1.392));
        float r=0.041+0.111*cellValue(k+1.831);
        pillar(p,y,r,mix(coat,vec3(0.97,0.811,0.846),0.46));
        p.y=y;
        float spire=0.391+0.931*cellValue(k+1.761);
        pillar(p,spire,0.009,vec3(1.0,0.819,0.71));
        p.y+=spire;
        ball(p,0.027+0.047*cellValue(k+0.821),coat,0.0);
    }
}
void television() {
    vec3 cabinet = vec3(0.139,1.06,6.063);
    if (!meets(cabinet,vec3(1.162,1.176,0.793))) { return; }
    vec3 chrome=vec3(0.71,0.54,0.74);
    for (int j=0;j<2;j++) {
        float side=2.0*float(j)-1.0;
        vec3 foot=cabinet+vec3(0.17*side,0.53,0.0);
        vec3 tip=foot+vec3(0.24*side,0.47+0.107*side,0.0);
        rod(foot,tip,0.014,chrome);
        ball(tip,0.047,vec3(1.0,0.51,0.11),0.0);
        pillar(cabinet+vec3(0.381*side,-1.017,0.0),0.57,0.081,chrome);
    }
    rainbow(cabinet+vec3(0.0,0.53,0.217),0.411,0.811,0.179,0.034);
    for (int j=0;j<7;j++) {
        float k = float(j);
        vec3 p = cabinet+vec3(-k*0.068,-k*0.018,k*0.101);
        crate(p,vec3(0.704,0.567,0.16),ribbon(0.892-0.129*k),0.0);
    }
    crate(cabinet-vec3(0.0,0.0,0.036),vec3(0.697,0.564,0.181),vec3(0.166,0.129,0.32),0.0);
    crate(cabinet+vec3(0.0,0.093,-0.236),vec3(0.597,0.391,0.069),vec3(0.019,0.19,0.38),9.0);
    for (int j=0;j<7;j++) {
        float k = float(j);
        ball(cabinet+vec3(-0.531+k*0.178,-0.418,-0.212),0.046,palette(k*0.124),0.0);
    }
}
float cable(float z) {
    return 0.179*cos(z*3.06)+0.10*sin(z*4.38+0.16);
}
float runLength() {
    return 1.41+1.61*current;
}
void trinkets() {
    if (meets(vec3(0.0,1.46,5.99),vec3(2.43,1.47,1.331))) {
        for (int i=0;i<18;i++) {
            float k=float(i);
            float side=2.0*step(8.5,k)-1.0;
            float x=side*(0.591+1.49*cellValue(k+0.27));
            float z=5.74+0.83*cellValue(k+3.29);
            float rise=0.61+1.528*cellValue(k+0.919);
            vec3 c=vec3(x,rise,z);
            if (abs((x-eye.x)*ray.z-(z-eye.z)*ray.x)>0.233 || !visible(c,0.628)) { continue; }
            pillar(c-vec3(0.0,0.369,0.0),0.41,0.011,palette(k*0.141));
            float h=cellValue(k+0.42);
            if (h<0.39) { garland(c,0.154,k); }
            else if (h<0.79) { bonnet(c,0.214,k); }
            else {
                for (int j=0;j<7;j++) {
                    float d=float(j);
                    vec3 p=c+vec3(0.041*cos(d*0.691),0.061*d,0.041*sin(d*0.691));
                    float r=0.146-0.017*d;
                    oval(p,vec3(r,0.041,r),palette(h+d*0.081),0.0);
                }
            }
        }
    }
    if (meets(vec3(0.0,0.16,4.671),vec3(1.47,0.421,0.817))) {
        for (int j=0;j<17;j++) {
            float k=float(j);
            float id=k+0.337;
            vec3 c=vec3(2.49*(cellValue(k+0.711)-0.5),0.119,4.167+0.93*cellValue(k+0.341));
            if (abs((c.x-eye.x)*ray.z-(c.z-eye.z)*ray.x)>0.073 || !visible(c,0.71)) { continue; }
            float r=0.011+0.026*cellValue(k+0.614);
            float h=0.114+0.41*cellValue(k+0.39);
            pillar(c-vec3(0.0,0.107,0.0),h,r,palette(id*0.119));
            ball(c+vec3(0.0,h-0.107,0.0),r*1.731,palette(id*0.39),0.0);
        }
    }
}
void ribbonStand() {
    vec3 rim=vec3(0.13,0.033,2.187);
    if (!visible(rim,1.113)) { return; }
    for (int j=0;j<4;j++) {
        float k=float(j);
        float side=sign(k-1.5);
        vec3 c=vec3(side*(0.591+0.181*cellValue(k+0.391)),0.021,2.141+0.293*k);
        float r = 0.033+0.036*cellValue(k+0.17);
        if (!visible(c,r*3.74)) { continue; }
        crate(c+vec3(0.0,r,0.0),vec3(r*1.33,r,r),palette(k*0.367),0.0);
        ball(c+vec3(0.0,r*2.63,0.0),r*0.721,palette(0.69*k),0.0);
        ball(c+vec3(0.051,0.059,-r),r*0.44,vec3(0.043,0.37,0.491),0.0);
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
void moth(vec3 p,float s) {
    if (!visible(p,s*1.69)) { return; }
    vec3 pink=vec3(1.0,0.129,0.491);
    vec3 mint=vec3(0.016,0.891,0.71);
    vec3 gold=vec3(0.991,0.471,0.034);
    float flutter=0.261*sin(phase*4.0)*bounce;
    vec3 c=p+s*vec3(0.0,0.146*cos(phase*2.0)*bounce,0.0);
    for (int j=0;j<2;j++) {
        float side=2.0*float(j)-1.0;
        vec3 base=c+s*vec3(side*0.573,0.191,0.0);
        vec3 tip=base+s*vec3(0.714*side,0.331+flutter+side*0.21,flutter);
        taper(base,tip,s*0.431,s*0.053,pink,0.0);
        taper(base-vec3(0.0,0.0,s*0.249),tip-vec3(0.124*side,0.061,0.136)*s,s*0.283,s*0.079,mint,0.0);
        ball(base-s*vec3(0.0,0.0,0.483),s*0.146,gold,0.0);
        ball(base-s*vec3(0.08*side,0.594,0.0),s*0.326,mint,0.0);
        vec3 stem=c+s*vec3(side*0.356,0.917,0.0);
        rod(c,stem,s*0.047,gold);
        ball(stem,s*0.14,mint,0.0);
    }
    oval(c,s*vec3(0.303,0.739,0.413),vec3(0.191,0.051,0.341),0.0);
    ball(c+s*vec3(0.0,0.171,-0.221),0.386*s,gold,0.0);
    ball(c+s*vec3(0.0,0.171,-0.369),0.297*s,vec3(0.991,0.807,0.739),0.0);
    ball(c+s*vec3(0.0,0.171,-0.514),0.221*s,vec3(0.071,0.007,0.056),0.0);
    ball(c+s*vec3(0.0,-0.449,-0.117),0.143*s,pink,0.0);
}
void tinToy(vec3 p,float s,vec3 enamel,float id) {
    if (!visible(p,s*2.331)) { return; }
    vec3 brass=vec3(1.0,0.621,0.081);
    vec3 shell=vec3(0.153,0.059,0.256);
    vec3 c=p+s*vec3(0.0,bounce*0.116*sin(phase*2.0+id),0.0);
    ball(c,s*0.76,enamel,0.0);
    oval(c-s*vec3(0.0,1.14,0.0),s*vec3(0.81,0.972,0.653),shell,0.0);
    for (int i=0;i<2;i++) {
        float side=2.0*float(i)-1.0;
        vec3 lens=c+s*vec3(side*0.279,0.116,-0.51);
        ball(lens,0.263*s,brass,0.0);
        ball(lens-s*vec3(0.0,0.0,0.109),0.211*s,shell,0.0);
        oval(c+s*vec3(side*0.693,-1.073,-0.211),s*vec3(0.271,0.563,0.233),enamel,0.0);
    }
    ball(c+s*vec3(0.0,-0.127,-0.687),s*0.134,brass,0.0);
    pillar(c,1.039*s,0.049*s,brass);
    ball(c+s*vec3(0.0,1.039,0.0),s*0.119,enamel,0.0);
}

void studio() {
    ribbonStand();
    if (visible(vec3(0.498,0.109,2.773),0.349)) {
        for (int j=0;j<6;j++) {
            float k=float(j);
            float width=0.179-k*0.027;
            oval(vec3(0.499+0.021*cos(1.719*k),0.039+k*0.036,2.777),vec3(width,0.039,width),vec3(1.0,0.31+0.059*k,0.61),0.0);
        }
    }

    if (meets(vec3(0.0,0.093,2.86),vec3(0.963,0.123,1.74))) {
        float period = runLength();
        for (int i=0;i<14;i++) {
            float k = float(i);
            float u = fract(k/14.0-advance);
            float z = 1.317+u*period;
            if (abs((z-eye.z)*ray.y-(0.081-eye.y)*ray.z)>0.117) { continue; }
            float x = cable(z)+sign(cellValue(k+0.393)-0.5)*(0.132+0.371*cellValue(k+1.17));
            float s = (0.036+0.041*cellValue(k+0.931))*smoothstep(0.0,0.087,u)*(1.0-smoothstep(0.913,1.0,u));
            if (s<0.0001) { continue; }
            vec3 c = vec3(x,s,z);
            if (!visible(c,s*1.74)) { continue; }
            if (i<4) { crate(c,vec3(s),palette(cellValue(k+0.33)),0.0); }
            else { ball(c,s,palette(cellValue(k+0.331)),7.0); }
        }
        if (meets(vec3(0.0,0.049,3.047),vec3(0.541,0.069,1.479))) {
            for (int i=0;i<32;i++) {
                float k=float(i);
                float h=cellValue(k+0.061);
                float s=0.014+0.034*cellValue(k+0.471);
                float u=fract(cellValue(k+0.841)-advance);
                float z=1.638+2.811*u;
                if (abs((z-eye.z)*ray.y-(0.048-eye.y)*ray.z)>0.069) { continue; }
                float x=cable(z)+sign(h-0.5)*(0.119+0.081*cellValue(k+0.917));
                s*=smoothstep(0.0,0.076,u)*(1.0-smoothstep(0.934,1.0,u));
                ball(vec3(x,s,z),s,palette(cellValue(k+0.571)),0.0);
            }
        }
    }
    if (max(eye.z,eye.z+ray.z*depth)<3.31) { return; }
    if (meets(vec3(0.0,0.481,4.57),vec3(2.22,0.709,1.274))) {
        for (int j= -3;j<17;j++) {
            float k = float(j);
            float h = cellValue(k+0.27);
            float side = sign(h-0.5);
            float s = 0.041+0.119*cellValue(k+0.14);
            vec3 p = vec3(side*(0.384+1.47*cellValue(k+1.94)),1.71*s,3.691+1.59*cellValue(k+2.86));
            if (j>0 && abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>s*1.69) { continue; }
            vec3 coat=palette(h);
            float species=floor(2.99*cellValue(k+0.47));
            float id=k;
            if (j== -3) { p=vec3(0.086,0.486,4.603); s=0.307; coat=vec3(0.37,0.19,0.79); species=2.0; id=0.71; }
            if (j== -2) { p=vec3(0.734,0.461,4.91); s=0.277; coat=vec3(0.09,0.91,0.718); species=1.0; id=0.49; }
            if (j== -1) { p=vec3(-1.187,0.543,5.371); s=0.24; coat=vec3(0.98,0.23,0.47); species=0.0; id=0.39; }
            if (j== -1) { tinToy(vec3(-1.081,0.521,5.263),0.261,coat,id); }
            else if (j==0) { tinToy(vec3(-0.447,0.461,4.591),0.226,vec3(0.953,0.639,0.041),id); }
            else if (j>0 && species==2.0) { tinToy(p,s*0.846,coat,id); }
            else { cub(p,s,coat,species,id); }
        }
    }
    moth(vec3(0.603,2.024,4.967),0.316);
    moth(vec3(-0.771,1.866,5.171),0.177);
    trinkets();
    if (max(eye.z,eye.z+ray.z*depth)<4.86) { return; }
    if (meets(vec3(0.0,1.49,6.34),vec3(1.861,1.531,1.474))) {
        television();
        rainbow(vec3(-0.729,2.013,7.41),0.724,1.271,0.34,0.033);
        rainbow(vec3(-1.27,1.094,6.17),0.469,1.57,0.223,0.022);
        bloom(vec3(1.117,1.461,5.664),0.377,vec3(1.0,0.52,0.034),1.39);
        bloom(vec3(0.764,2.077,6.17),0.411,vec3(0.039,0.74,0.77),0.34);
    }
    if (meets(vec3(0.0,1.831,7.06),vec3(3.261,2.361,2.171))) {
        for (int i=0;i<27;i++) {
            float k = float(i);
            float side = sign(cellValue(k+0.38)-0.5);
            float x = side*(0.84+1.29*cellValue(k+0.73));
            float z = 5.83+2.47*cellValue(k+0.37);
            float span = (x-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (abs(span)>1.006 || (abs(span)>0.269 && i>=9)) { continue; }
            float h = 0.34+1.91*cellValue(k+0.919);
            if (abs(span)<0.143) { pillar(vec3(x,0.0,z),h,0.044+0.093*cellValue(k+0.15),palette(cellValue(k+0.551))); }
            vec3 p = vec3(x,h,z);
            if (i<9) {
                p.y += 0.503;
                tuft(p,0.397+0.141*cellValue(k+0.14),k);
            } else {
                ball(p,0.104+0.16*cellValue(k+1.391),palette(cellValue(k+0.51)),0.0);
            }
        }
    }
    if (meets(vec3(0.0,3.183,6.17),vec3(3.131,1.279,1.091))) {
        for (int i=0;i<27;i++) {
            float k = float(i);
            float height = 2.691+1.06*cellValue(k+0.762);
            float w = 5.78*(fract(cellValue(k+0.91)+advance)-0.5);
            vec3 bead = vec3(w,height,6.11+0.431*cellValue(k+0.542));
            float r = 0.046+0.143*cellValue(k+0.119);
            if (i==0) { bead = vec3(-1.069,2.41,5.93); r=0.434; }
            if (i==1) { bead = vec3(0.921,2.921,5.69); r=0.398; }
            if (i==2) { bead = vec3(-0.197,3.111,5.69); r=0.191; }
            float taperOff=1.0;
            if (i>2) {
                taperOff=1.0-smoothstep(2.54,2.89,abs(w));
                r*=taperOff;
            }
            if (abs((bead.x-eye.x)*ray.z-(bead.z-eye.z)*ray.x)>r+0.007) { continue; }
            if (i<7) {
                pillar(bead,0.688*taperOff,0.006*taperOff,vec3(1.0,0.661,0.526));
            }
            float id=7.0+step(2.5,k);
            if (i==0) { id=6.0; }
            ball(bead,r,palette(cellValue(k+3.84)),id);
        }
    }
    skyline();
}

vec3 horizon(vec3 v) {
    vec3 sky = mix(vec3(1.0,0.787,0.743),vec3(0.094,0.149,0.367),smoothstep(0.11,0.431,v.y));
    return sky+vec3(0.0,0.29,0.11)*smoothstep(-0.11,0.33,-v.x);
}
vec3 tube(vec3 p) {
    vec3 pigment=dye;
    if (finish>=10.0) {
        pigment=smile(dye);
        if (finish==11.0 && uvw.y< -0.297) { pigment=mix(pigment,dye,0.47); }
    }
    if (finish==9.0 && uvw.z< -0.981) {
        float corner = length(max(abs(uvw.xy)-vec2(0.814,0.75),vec2(0.0)));
        if (corner<0.182) { return sunset(uvw.xy)*broadcast*1.21+broadcast*vec3(0.13,0.497,0.71)*smoothstep(0.76,0.957,max(abs(uvw.x),abs(uvw.y))); }
    }
    if (finish==6.0) {
        float seam=uvw.x+0.781*uvw.y;
        pigment=mix(vec3(1.0,0.469,0.014),vec3(1.0,0.311,0.633),smoothstep(-0.031,0.007,seam));
        pigment+=vec3(0.49,0.31,0.193)*(1.0-smoothstep(0.0,0.029,abs(seam)));
    }
    if (finish==7.0) {
        vec3 q = uvw;
        float a = 3.01*q.z;
        float d = q.x*cos(a)-q.y*sin(a);
        pigment=mix(ribbon(0.19*floor(d*3.02)+0.811),vec3(1.0,0.776,0.751),0.237);
    }
    vec3 c = plastic(pigment,n,normalize(vec3(-0.681,0.61,-0.36)),1.17);
    c += broadcast*vec3(0.071,0.344,0.231)*pow(max(0.0,n.z),3.0);
    c+=glints(n,gloss*0.71);
    float ao=0.649+0.351*smoothstep(-0.319,0.296,n.y);
    c*=ao*mix(0.391,1.0,smoothstep(0.0,0.097,p.y));
    return mix(c,horizon(ray),0.227*smoothstep(5.97,8.95,p.z));
}
vec3 rails(vec3 p) {
    float x = p.x-cable(p.z);
    float d = min(abs(x),abs(p.x-0.24+0.139*sin(2.51*p.z)));
    float width = 0.061;
    float a = 6.28318530718*(p.z/runLength()+advance);
    float line = abs(p.z-2.131+0.29*abs(p.x-0.21));
    vec3 floorTint=vec3(0.43,0.391,0.433)+0.21*ribbon(0.71+p.x*0.3);
    if (line<0.086) { return ribbon(0.64+p.x*0.73)*(1.0-0.57*smoothstep(0.069,0.086,line))+gloss*vec3(0.941,0.63,0.319)*(1.0-smoothstep(0.0,0.023,abs(line-0.067))); }
    if (d<width) { return ribbon(floor(x*57.3)*0.139+0.196)+vec3(0.34)*smoothstep(0.69,0.96,cos(a*4.0)); }
    return floorTint;
}

vec3 frame() {
    vec3 base = vec3(0.0);
    float wet = 1.0;
    float distanceSoFar = 0.0;
    for (int bounceId=0;bounceId<2;bounceId++) {
        depth = 22.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        studio();
        vec3 sky = horizon(ray);
        vec3 p = eye+depth*ray;
        float mist = smoothstep(13.0,21.0,depth+distanceSoFar);
        if (finish>=0.0) {
            vec3 color = tube(p);
            if (bounceId>0) {
                float softness = smoothstep(0.14,1.34,p.y);
                color=mix(color,vec3(0.471,0.391,0.437),0.811*softness);
            }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=22.0 || bounceId>0) { return base+wet*sky; }
        wet=mirror*0.481;
        float d=abs(p.x-cable(p.z));
        float line=abs(p.z-2.131+0.29*abs(p.x-0.21));
        wet*=smoothstep(0.063,0.078,d)*smoothstep(0.081,0.096,line);
        vec2 a = (p.xz-vec2(0.086,4.603))*vec2(1.0,1.34);
        vec2 b = (p.xz-vec2(0.721,4.91))*vec2(1.0,1.34);
        float shadow=0.509+0.491*smoothstep(0.01,0.24,min(dot(a,a),dot(b,b)));
        base = (1.0-wet)*mix(rails(p),sky,mist)*shadow;
        wet*=shadow;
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
    vec3 ahead = normalize(vec3(0.0,-0.028,1.0));
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.087,0.0)+shift*1.13;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    ray = normalize(vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
