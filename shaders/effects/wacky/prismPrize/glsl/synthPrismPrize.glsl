#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float cascade;
uniform float bounce;
uniform float mirror;
uniform float glitter;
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

bool meets(vec3 p,vec3 extent) {
    vec3 inv = vec3(1.0)/max(abs(ray),vec3(0.000001));
    vec3 mid = (p-eye)*sign(ray)*inv;
    vec3 lo = mid-extent*inv;
    vec3 hi = mid+extent*inv;
    return max(max(lo.x,lo.y),max(lo.z,0.0))<=min(min(hi.x,hi.y),min(hi.z,depth));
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

void peeper(vec3 p,float r,vec3 iris) {
    oval(p,r*vec3(0.9,1.03,0.73),iris,14.0);
}
vec3 gaze(vec3 iris,vec3 p) {
    vec2 q = vec2(uvw.x+0.173*sign(p.x),uvw.y-0.08)/vec2(0.61,0.68);
    vec3 white = vec3(1.0,0.92,0.91);
    if (length(q)>=1.0 || uvw.z>0.0) { return white; }
    return eyes(q,iris);
}
void ribbonBow(vec3 p,float s,vec3 tint) {
    ball(p,0.24*s,tint,0.0);
    for (int i=0;i<2;i++) {
        float side = 2.0*float(i)-1.0;
        oval(p+s*vec3(0.38*side,0.036,-0.006),s*vec3(0.31,0.42,0.25),tint,0.0);
    }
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
    if (cellValue(id)<0.44) {
        vec3 c0 = c+vec3(0.0,s*0.93,0.0);
        pillar(c0,0.425*s,0.073*s,fur);
        ball(c0+vec3(0.0,0.46*s,0.0),0.16*s,palette(id+0.67),0.0);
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

void dolly(vec3 p,float s,vec3 hair,vec3 costume,float id) {
    if (!visible(p,s*2.09)) { return; }
    vec3 c = p+vec3(0.0,s*bounce*0.083*cos(phase+id),0.0);
    vec3 ivory = vec3(1.0,0.92,0.81);
    oval(c-vec3(0.0,s*1.04,0.0),s*vec3(0.71,0.77,0.60),costume,0.0);
    oval(c-s*vec3(0.0,1.16,0.16),s*vec3(0.57,0.62,0.5),ivory,0.0);
    oval(c,s*vec3(1.0,0.91,0.92),hair,0.0);
    oval(c-s*vec3(0.0,0.09,0.39),s*vec3(0.88,0.74,0.69),ivory,13.0);
    oval(c+s*vec3(0.0,0.59,-0.49),s*vec3(0.851,0.487,0.591),hair,0.0);
    oval(c+s*vec3(0.07,0.45,-0.71),s*vec3(0.433,0.391,0.337),hair,0.0);
    for (int j=0;j<2;j++) {
        float side = 2.0*float(j)-1.0;
        vec3 bun = c+s*vec3(side*0.95,0.37,0.19);
        oval(bun,s*vec3(0.52,0.71,0.71),hair,0.0);
        ball(bun+s*vec3(-side*0.19,0.37,-0.30),0.22*s,vec3(0.99,0.08,0.49),0.0);
        oval(c+s*vec3(0.71*side,-1.09+side*0.13*bounce*sin(phase*2.0+id),0.04),s*vec3(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
vec3 dollface(vec3 base) {
    if (uvw.z>0.0) { return base; }
    vec2 q = vec2(abs(uvw.x),uvw.y);
    vec2 eyeUV = (q-vec2(0.427,0.029))/vec2(0.307,0.371);
    if (length(eyeUV)<1.0) {
        vec3 iris=mix(vec3(0.96,0.07,0.36),vec3(0.04,0.74,1.0),step(0.0,uvw.x));
        float d=length(eyeUV);
        float glimmer=0.52+0.48*sin(eyeUV.y*33.0+0.91*sin(19.0*eyeUV.x))*cos(21.0*eyeUV.x);
        return eyes(eyeUV,iris)+iris*(0.09+glimmer*0.38)*(1.0-smoothstep(0.65,1.0,d));
    }
    if (length((q-vec2(0.68,-0.30))*vec2(1.0,1.11))<0.15) { return vec3(1.0,0.19,0.37); }
    if (length((q+vec2(0.0,0.409))*vec2(5.51,5.407))<1.0 && q.y< -0.09-0.31*q.x) {
        return mix(vec3(1.0,0.09,0.21),vec3(0.17,0.02,0.04),smoothstep(-0.478,-0.417,q.y));
    }
    if (length((q+vec2(0.0,0.085))*vec2(1.0,1.52))<0.042) { return vec3(0.27,0.061,0.085); }
    return base;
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


// A pair of tangent endcaps and their common conic envelope.
void taper(vec3 fromPoint,vec3 toPoint,float rootRadius,float tipRadius,vec3 pigment,float kind) {
    vec3 axis = toPoint-fromPoint;
    float span = length(axis);
    if (!visible(0.5*(fromPoint+toPoint),span*0.5+rootRadius)) { return; }
    axis /= span;
    ball(fromPoint,rootRadius,pigment,kind);
    ball(toPoint,tipRadius,pigment,kind);
    // Solve around the nearest point on the ray to preserve tiny tips.
    float station=dot(fromPoint-eye,ray);
    vec3 ro = cross(cross(fromPoint-eye,ray),ray);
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
    if (station+dist<=0.0001 || station+dist>=depth || y<rootRadius*slope || y>span+tipRadius*slope) { return; }
    depth = station+dist;
    vec3 d = ro+ray*dist;
    n = normalize(cost*d+axis*(slope*rootRadius-y));
    uvw = n;
    dye = pigment;
    finish = kind;
}

void pear(vec3 p,float r,float seed) {
    vec3 enamel=vec3(seed,0.0,0.0);
    taper(p,p+vec3(0.0,1.71*r,0.0),r,0.178*r,enamel,6.0);
}
void prism(vec3 p,float s,vec3 paint) {
    if (!visible(p,1.77*s)) { return; }
    float skin=8.0;
    if (p.x<0.0) { skin=5.0; }
    crate(p,vec3(s),paint,skin);
    crate(p+vec3(0.0,s*0.936,0.0),s*vec3(1.047,0.073,1.046),paint,0.0);
    for (int i=0;i<3;i++) {
        float v = float(i);
        vec3 c = p+s*vec3(0.62*(v-1.0),1.16,0.0);
        ball(c,s*0.201,palette(0.31*v),7.0);
    }
}
// Project directions before applying the sky frequency to keep cell boundaries stable.
float sparkleNoise(vec3 pos, float scale) {
    vec2 q = (pos.xy+pos.z*vec2(0.127,0.271))*scale*91.0;
    vec2 p = floor(q);
    vec2 w = fract(q);
    w = w*w*(vec2(3.0)-2.0*w);
    float k = p.x+83.0*p.y;
    float lo = mix(cellValue(k),cellValue(k+1.0),w.x);
    float hi = mix(cellValue(k+83.0),cellValue(k+84.0),w.x);
    return mix(lo,hi,w.y);
}
void surprise() {
    if (!meets(vec3(0.0,0.469,4.381),vec3(1.551,0.593,1.011))) { return; }
    for (int i=0;i<11;i++) {
        float k=float(i);
        float r=0.047+0.109*cellValue(k+0.61);
        float x=0.946*(cellValue(k+0.137)-0.5);
        vec3 p=vec3(x,0.317+0.191*cellValue(k+0.391),4.73+0.176*cellValue(k+0.817));
        if (!visible(p,r*2.31)) { continue; }
        vec3 tint=palette(k*0.413);
        crate(p,vec3(r),tint,8.0);
        vec3 tip=p+vec3(0.0,1.34*r,0.0);
        ball(tip,0.367*r,palette(k*0.713),0.0);
        if (i<4) { ribbonBow(tip+vec3(0.0,r*0.47,0.0),r*0.51,tint); }
    }
    for (int j=0;j<4;j++) {
        float k=float(j);
        float x=(k-1.36)*0.087;
        vec3 p=vec3(x,0.069,3.586+cellValue(k+0.641)*0.07);
        if (!visible(p,0.124)) { continue; }
        vec3 paint=palette(cellValue(k+0.31));
        ball(p,0.039,paint,15.0+floor(cellValue(k+0.431)*2.971));
        oval(p-vec3(0.0,0.046,0.0),vec3(0.031,0.027,0.028),paint,0.0);
        for (int i=0;i<2;i++) {
            ball(p+vec3((2.0*float(i)-1.0)*0.033,0.026+0.027*cellValue(k+0.481),0.0),0.014,paint,0.0);
        }
    }
    vec3 p=vec3(-0.541,0.131,3.693);
    if (visible(p,0.413)) {
        crate(p,vec3(0.119,0.131,0.101),vec3(0.93,0.14,0.56),8.0);
        pillar(p,0.33,0.026,vec3(0.193,0.11,0.59));
        ball(p+vec3(0.0,0.338,0.0),0.046,vec3(1.0,0.631,0.013),0.0);
        garland(p+vec3(0.0,0.184,0.0),0.041,0.229);
    }
}
void velvetPal(vec3 p,float s,vec3 coat,float typeId) {
    if (!visible(p,s*1.907)) { return; }
    vec3 c=p+vec3(0.0,0.063*s*bounce*(1.0+sin(phase*2.0+typeId)),0.0);
    oval(c,s*vec3(1.081,0.937,0.869),coat,0.0);
    vec3 cream = vec3(1.0,0.87,0.967);
    oval(c+s*vec3(0.0,-0.127,-0.57),s*vec3(0.746,0.617,0.391),cream,typeId);
    for (int i=0;i<2;i++) {
        float side=float(i)*2.0-1.0;
        vec3 ear=c+s*vec3(0.747*side,0.62,0.0);
        if (typeId==22.0) {
            oval(ear,s*vec3(0.403,0.279,0.331),vec3(1.0,0.764,0.021),0.0);
        } else if (typeId==23.0) {
            taper(ear,ear+s*vec3(0.124*side,0.766,0.0),s*0.207,s*0.191,coat,0.0);
        } else {
            ball(ear,0.323*s,coat,0.0);
            ball(ear-vec3(0.0,0.0,s*0.187),0.204*s,vec3(1.0,0.489,0.787),0.0);
        }
    }
    if (typeId==22.0 || typeId==21.0) {
        ribbonBow(c+s*vec3(-0.157,0.881,-0.383),s*0.819,vec3(1.0,0.041,0.439));
    }
}
vec3 palMask(float typeId) {
    vec2 q=vec2(abs(uvw.x),uvw.y);
    vec2 p=(q-vec2(0.422,0.141))*vec2(3.381,2.483);
    if (dot(p,p)<1.0) {
        vec3 iris=vec3(0.859,0.061,0.377);
        if (typeId==20.0) { iris=vec3(1.0,0.719,0.041); }
        if (typeId==23.0) { iris=vec3(0.23,0.61,1.0); }
        return eyes(p,iris)+iris*0.184;
    }
    if (length((q+vec2(0.0,0.399))*vec2(1.0,1.231))<0.218) {
        return mix(vec3(0.91,0.04,0.199),vec3(0.106,0.026,0.059),smoothstep(-0.43,-0.361,q.y));
    }
    if (length((q+vec2(0.0,0.151))*vec2(1.0,1.401))<0.071) { return vec3(0.137,0.011,0.037); }
    return dye;
}

void booth() {
    surprise();
    vec3 ticket=vec3(-0.741,0.159,4.311);
    if (visible(ticket,0.651)) {
        crate(ticket,vec3(0.261,0.161,0.257),vec3(0.333,0.081,0.751),9.0);
        oval(ticket+vec3(0.0,0.167,0.0),vec3(0.233,0.049,0.227),vec3(0.09,0.166,0.381),0.0);
        for(int j=0;j<2;j++) {
            float side=2.0*float(j)-1.0;
            ball(ticket+vec3(0.071*side,0.211,-0.157),0.053,vec3(1.0,0.817,0.39),0.0);
        }
    }
    vec3 lemon = vec3(1.0,0.913,0.023);
    vec3 pink = vec3(0.99,0.041,0.516);
    vec3 sea = vec3(0.04,0.86,0.92);
    vec3 lime = vec3(0.64,0.93,0.003);
    for (int i=0;i<2;i++) {
        float k = float(i);
        float side = k*2.0-1.0;
        vec3 d = vec3(-0.147+side*0.271,1.036-0.036*side,5.78-0.086*side);
        dolly(d,0.241+0.022*side,lemon,pink,k);
        for (int j=0;j<2;j++) {
            float x = 2.0*float(j)-1.0;
            oval(d+vec3(0.234*x,-0.131,0.069),vec3(0.144,0.392,0.137),lemon,0.0);
            ball(d+vec3(0.21*x,0.237,0.022),0.127,pink,0.0);
        }
        vec3 g = vec3(2.29*side,1.861,7.59);
        ball(g,1.349,lime,0.0);
        tuft(g+vec3(-0.74*side,-0.277,-0.94),0.589,side);
        pear(vec3(0.64+0.153*side,0.149,3.016-0.116*side),0.149,0.81+0.28*side);
        ball(vec3(side*1.451,0.67,5.18),0.517,pink,0.0);
        prism(vec3(0.939*side,0.361+0.071*side,4.716+0.156*side),0.361+0.071*side,pink);
    }
    ribbonBow(vec3(1.019,2.381,6.22),0.54,vec3(0.97,0.25,0.01));
    rainbow(vec3(-0.464,1.27,7.69),1.319,1.31,0.779,0.912);
    rainbow(vec3(-0.421,0.423,6.194),0.471,1.69,0.149,0.093);
    vec3 pupil = vec3(-1.186,1.279,5.91);
    ball(pupil,0.541,sea,0.0);
    peeper(pupil+vec3(0.129,-0.071,-0.381),0.238,pink);
    vec3 prize = vec3(0.471,1.48,6.14);
    dolly(prize,0.38,vec3(1.0,0.57,0.021),pink,1.17);
    crate(vec3(-1.054,0.093,3.28),vec3(0.428,0.093,1.17),vec3(0.19,0.071,0.51),9.0);
    if (meets(vec3(0.0,0.596,4.463),vec3(1.891,0.931,1.31))) {
    for (int j=0;j<14;j++) {
        float k = float(j);
        float h = cellValue(k+0.86);
        float s = 0.091+0.114*h;
        vec3 p = vec3(2.89*(cellValue(k+0.86)-0.5),1.08*s,3.91+1.38*cellValue(k+2.86));
        vec3 coat = palette(cellValue(k+3.22));
        if (j==0) { p=vec3(-0.094,0.23,3.86); s=0.189; coat=pink; }
        if (j==1) { p=vec3(0.293,0.233,3.932); s=0.224; coat=sea; }
        if (j==2) { p=vec3(0.951,1.018,4.86); s=0.266; coat=vec3(0.19,0.44,0.96); }
        if (j==0) { velvetPal(vec3(-0.129,0.206,3.831),0.215,coat,20.0); }
        else if (j==1) { velvetPal(vec3(0.307,0.216,3.931),0.227,coat,22.0); }
        else if (j==2) { velvetPal(vec3(0.981,1.107,4.869),0.264,coat,21.0); }
        else if (j==3) { velvetPal(vec3(-0.741,0.528,4.293),0.183,lemon,23.0); }
        else if (j==4) { velvetPal(vec3(-0.617,0.616,4.636),0.167,sea,20.0); }
        else { imp(p,s,k,coat); }
    }
    }
    crate(vec3(0.0,0.237,5.66),vec3(1.34,0.237,0.559),vec3(0.48,0.139,0.337),5.0);
    for (int j=0;j<22;j++) {
        float k = float(j);
        float h = cellValue(k+0.132);
        if (j<7) {
            float s = 0.109+0.163*h;
            prism(vec3(sign(h-0.5)*(0.64+0.97*cellValue(k+2.16)),s,4.49+1.31*cellValue(k+2.61)),s,palette(cellValue(k+0.231)));
        }
        if (ray.y<0.0 && eye.y<1.311) { continue; }
        float y = fract(cellValue(k+0.61)-advance);
        float r = (0.063+0.211*cellValue(k+0.421))*smoothstep(0.0,0.094,y)*(1.0-smoothstep(0.926,1.0,y));
        vec3 p = vec3(4.21*(h-0.5),2.191+y*(2.046+cascade*1.037),4.391+1.51*cellValue(k+0.47));
        if (!visible(p,1.21*r) || r<0.0001) { continue; }
        float shade = cellValue(k+0.377);
        if (shade<0.279) {
            ball(p,r*0.649,vec3(0.19,1.0,1.0),3.0);
            for (int i=0;i<8;i++) {
                float a=0.785398*float(i)+phase;
                vec3 c=p+r*vec3(0.653*cos(a),0.653*sin(a),0.0);
                ball(c,0.339*r,ribbon(a/6.2831853),0.0);
            }
        } else {
            ball(p,r,vec3(shade,0.0,0.0),6.0+step(0.619,shade));
        }
    }
}

vec3 aurora(vec3 v) {
    float x = v.x+0.113;
    float g = 0.41+0.38*cos(29.0*x);
    vec3 coat = mix(vec3(0.11,0.09,0.38),vec3(0.09,0.86,1.09),g);
    coat = mix(coat,vec3(0.84,0.06,0.563),smoothstep(-0.187,0.192,v.x));
    float ridge = 0.5+0.5*sin(28.0*v.x+1.51);
    ridge*=ridge;
    ridge*=ridge;
    return coat+vec3(0.48,0.42,0.39)*ridge+vec3(0.126)*glitter*sparkleNoise(v,2.709);
}
vec3 prizeCoat(vec3 p) {
    vec3 pigment = dye;
    if (finish==13.0) { pigment=dollface(dye); }
    if (finish==14.0) { pigment=gaze(dye,p); }
    if (finish>=15.0 && finish<20.0) { pigment=features(dye,p); }
    if (finish>=20.0) { pigment=palMask(finish); }
    if (finish==3.0) { return dye+gloss*glints(n,1.59); }
    if (finish==5.0) {
        float vein=cos(uvw.x*4.063+2.611*sin(uvw.y*5.081+uvw.z*2.0));
        vec3 ink=ribbon(0.811+0.363*vein+uvw.z*0.074);
        float edge=abs(uvw.y);
        if (edge>0.999) { edge=max(abs(uvw.x),abs(uvw.z)); }
        pigment=mix(dye,ink,0.36)+vec3(0.054,0.041,0.156);
        pigment+=vec3(0.671,0.349,0.111)*smoothstep(0.844,0.96,edge);
        pigment+=glitter*vec3(0.117)*sparkleNoise(4.53*p,1.0);
    }
    if (finish==6.0 || finish==7.0) {
        vec3 m = n;
        if (finish==7.0) { m=normalize(mix(n,floor(n*5.0+vec3(0.5))*0.2,0.817)); }
        vec3 r = normalize(reflect(ray,m));
        vec3 metal = mix(ribbon(dye.x),ribbon(0.241*r.x+0.318*r.z+dye.x),0.337);
        metal *= 0.161+0.747*abs(r.y);
        metal += 0.211*aurora(r)+vec3(0.43,0.077,0.249)*smoothstep(0.139,0.771,-r.y);
        metal += glints(m,gloss);
        vec3 lamp=vec3(-0.3589328585,0.6074248374,-0.7086623103);
        float facet=smoothstep(0.811,0.996,dot(lamp,r));
        metal+=gloss*vec3(0.69,0.48,0.57)*facet;
        vec2 pin=reflect(ray,n).xy-vec2(-0.187,0.244);
        float streak=exp(-47.0*dot(pin,pin));
        metal+=glitter*streak*vec3(1.71,1.39,1.51);
        float footLight=0.633+0.367*smoothstep(0.0,0.119,p.y);
        vec3 keyGlint=gloss*vec3(1.79,1.49,1.63)*windowGlint(max(0.0,dot(r,vec3(0.3419723781,0.8305043469,-0.4396787719))));
        return (metal+keyGlint)*footLight;
    }
    if (finish==8.0) {
        vec2 q = uvw.xy;
        if (abs(uvw.x)>0.99) { q=uvw.zy; }
        vec2 coord = q*vec2(2.9,3.31);
        coord.x+=0.329*sin(coord.y*2.08);
        vec2 grid = floor(coord);
        vec3 jelly = palette(cellValue(grid.x+17.0*grid.y));
        vec2 dotUV=fract(coord)-vec2(0.5);
        float dist=length(dotUV);
        pigment=mix(jelly,dye*0.719,smoothstep(0.39,0.64,dist));
        pigment+=vec3(0.217,0.091,0.121)*smoothstep(0.71,0.81,cos(17.7*dist));
        float bevel=max(abs(q.x),abs(q.y));
        pigment*=0.81+0.19*smoothstep(0.63,0.91,bevel);
        pigment+=vec3(0.619,0.391,0.119)*(1.0-smoothstep(0.0,0.041,abs(bevel-0.891)));
        pigment += vec3(0.084,0.064,0.083)+glitter*0.093*vec3(sparkleNoise(p,1.0));
    }
    if (finish==9.0 && abs(uvw.y)<0.39) { return vec3(0.33,1.39,1.73); }
    vec3 c = plastic(pigment,n,vec3(-0.3070226541,0.8022204834,-0.5120345554),1.149);
    if (finish==2.0) { c += vec3(0.174)*glitter*sparkleNoise(p,1.0); }
    c+=glints(n,gloss*0.671);
    float bounceLight=0.563+0.437*smoothstep(-0.486,0.547,n.y+0.17);
    return c*bounceLight*mix(0.269,1.0,smoothstep(0.0,0.181,p.y));
}
vec3 satin(vec3 p) {
    return vec3(0.234,0.161,0.167)+ribbon(0.78*p.x+0.719)*0.649+vec3(0.083,0.079,0.174)*cos(19.1*p.x);
}

vec3 frame() {
    vec3 base = vec3(0.0);
    float wet = 1.0;
    float distanceSoFar = 0.0;
    for (int bounceId=0;bounceId<2;bounceId++) {
        depth = 20.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        booth();
        vec3 sky = aurora(ray);
        vec3 p = eye+depth*ray;
        float mist = smoothstep(15.0,19.0,depth+distanceSoFar);
        if (finish>=0.0) {
            vec3 color = prizeCoat(p);
            if (bounceId>0) {
                float softness=0.426+0.547*smoothstep(0.079,0.649,p.y);
                vec3 reflected=mix(color,dye,0.459);
                if (finish==6.0 || finish==7.0) { reflected=color*0.93; }
                color=mix(reflected,satin(eye),softness);
            }
            return base+wet*mix(color,sky,mist);
        }
        if (depth>=20.0 || bounceId>0) { return base+wet*mix(sky,satin(eye),0.53*float(bounceId)); }
        p = vec3(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        wet=mirror*(0.479+0.41*smoothstep(2.67,4.03,p.z));
        base = (1.0-wet)*mix(satin(p),sky,mist);
        vec2 delta=p.xz-vec2(0.64,3.016);
        vec2 gap=vec2(0.153,-0.116);
        float contactRadius=min(length(delta+gap),length(delta-gap));
        float shade=0.49+0.51*smoothstep(0.014,0.19,contactRadius);
        base*=shade;
        wet*=shade;
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
        ray = normalize(ray+vec3(0.011*sin(9.91*p.z+2.13*cos(p.x*12.3)),0.0,0.0031*cos(6.21*p.x)));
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
    vec3 ahead = vec3(0.0,-0.0129989016,0.9999155107);
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.29,0.0)+shift*1.07;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    primary = vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead;
    ray = normalize(primary);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
