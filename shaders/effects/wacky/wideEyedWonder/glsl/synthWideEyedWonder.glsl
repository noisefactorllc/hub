#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float stride;
uniform float bounce;
uniform float gaze;
uniform float neon;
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
void peeper(vec3 p,float r,vec3 iris) {
    oval(p,r*vec3(0.9,1.03,0.73),iris,14.0);
}
vec3 irisTone(vec3 iris,vec3 p) {
    vec2 q = vec2(uvw.x+0.173*sign(p.x),uvw.y-0.08)/vec2(0.61,0.68);
    vec3 white = vec3(1.0,0.92,0.91);
    if (length(q)>=1.0 || uvw.z>0.0) { return white; }
    return eyes(q,iris)+iris*smoothstep(0.441,0.864,length(q))*0.416;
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

void dolly(vec3 p,float s,vec3 hair,vec3 costume,float id) {
    if (!visible(p,s*2.09)) { return; }
    vec3 c = p+vec3(0.0,s*bounce*0.083*cos(phase+id),0.0);
    vec3 ivory = vec3(1.0,0.92,0.81);
    oval(c-vec3(0.0,s*1.04,0.0),s*vec3(0.71,0.77,0.60),costume,0.0);
    oval(c-s*vec3(0.0,1.16,0.16),s*vec3(0.57,0.62,0.5),ivory,0.0);
    oval(c,s*vec3(1.0,0.91,0.92),hair,0.0);
    oval(c-s*vec3(0.0,0.09,0.39),s*vec3(0.88,0.74,0.69),ivory,13.0);
    oval(c+s*vec3(0.0,0.656,-0.509),s*vec3(0.85,0.39,0.50),hair,0.0);
    oval(c+s*vec3(0.116,0.539,-0.694),s*vec3(0.37,0.36,0.32),hair,0.0);
    for (int j=0;j<2;j++) {
        float side = 2.0*float(j)-1.0;
        vec3 bun = c+s*vec3(side*0.771,0.269,0.19);
        oval(bun,s*vec3(0.46,0.701,0.711),hair,0.0);
        ball(bun+s*vec3(-side*0.19,0.37,-0.30),0.22*s,vec3(0.99,0.08,0.49),0.0);
        oval(c+s*vec3(0.71*side,-1.09+side*0.13*bounce*sin(phase*2.0+id),0.04),s*vec3(0.201,0.46,0.27),ivory,0.0);
        ball(c+s*vec3(0.43*side,-1.51,-0.48),0.28*s,costume,0.0);
    }
}
vec3 dollface(vec3 base) {
    if (uvw.z>0.0) { return base; }
    vec2 q = vec2(abs(uvw.x),uvw.y);
    vec2 eyeUV = (q-vec2(0.467,0.044))/vec2(0.289,0.391);
    if (length(eyeUV)<1.0) { return eyes(eyeUV,vec3(0.03,0.57,1.0))+vec3(0.0,0.29,0.551)*smoothstep(0.63,0.89,length(eyeUV)); }
    if (length((q-vec2(0.68,-0.30))*vec2(1.0,1.11))<0.15) { return vec3(1.0,0.19,0.37); }
    if (length((q+vec2(0.0,0.303))*vec2(6.261,3.471))<1.0 && q.y< -0.09-0.31*q.x) {
        return mix(vec3(1.0,0.09,0.21),vec3(0.17,0.02,0.04),smoothstep(-0.36,-0.26,q.y));
    }
    if (length((q+vec2(0.0,0.085))*vec2(1.0,1.52))<0.042) { return vec3(0.27,0.061,0.085); }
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
    float radius = 0.081+0.133*cellValue(key+0.54);
    float d = petal(q/radius);
    float star = (1.0-smoothstep(-0.034,0.061,d))+0.711*(1.0-smoothstep(0.0,0.059, dot(q,q)));
    return step(0.54,cellValue(key+0.813))*star*smoothstep(0.172,0.29,v.y);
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
void pilotCat(vec3 p,float s,vec3 coat) {
    if (!visible(p,s*1.93)) { return; }
    vec3 cream=vec3(0.993,0.883,0.859);
    oval(p,s*vec3(1.07,0.901,0.871),coat,0.0);
    catEars(p,s*0.831,coat);
    oval(p-s*vec3(0.0,1.061,0.0),s*vec3(0.64,0.732,0.517),coat,0.0);
    for(int i=0;i<2;i++) {
        float side=2.0*float(i)-1.0;
        peeper(p+s*vec3(0.419*side,0.011,-0.691),s*0.336,vec3(0.089,0.71,1.0));
        ball(p+s*vec3(0.623*side,-0.957,-0.097),s*0.291,cream,0.0);
        ball(p+s*vec3(0.113*side,-0.296,-0.821),s*0.151,cream,0.0);
    }
    oval(p+s*vec3(0.0,-0.204,-0.949),s*vec3(0.093,0.071,0.083),vec3(0.163,0.039,0.086),0.0);
}
void lookout(vec3 p,float r,vec3 coat) {
    if (!visible(p,1.63*r)) { return; }
    vec3 c = p+vec3(0.0,r*bounce*0.16*cos(phase*2.0+p.z),0.0);
    ball(c,r,coat,0.0);
    vec3 white = vec3(1.0,0.94,0.87);
    for (int j=0;j<2;j++) {
        float side = float(j)*2.0-1.0;
        oval(c+r*vec3(0.64*side,0.82,0.03),r*vec3(0.243,0.34,0.24),coat,0.0);
        ball(c+r*vec3(0.43*side,-0.906,0.01),r*0.214,white,0.0);
    }
    peeper(c-r*vec3(0.08*sign(p.x),0.0,0.643),r*gaze,mix(vec3(0.036,0.411,1.0),vec3(0.029,0.91,0.541),smoothstep(3.31,3.91,p.z)));
}
void toy(vec3 p,float s,float id) {
    if (!visible(p,1.94*s)) { return; }
    vec3 coat = palette(cellValue(id));
    float variant = cellValue(id+0.141);
    if (variant<0.326) {
        oval(p-s*vec3(0.0,0.237,0.0),s*vec3(1.381,0.619,0.836),coat,0.0);
        ball(p+vec3(0.0,0.41*s,0.0),0.719*s,palette(id*0.141),15.0+floor(2.99*cellValue(id+1.391)));
        for (int j=0;j<2;j++) {
            float side=2.0*float(j)-1.0;
            vec3 wheel=p+s*vec3(side*0.689,-0.626,-0.659);
            ball(p+s*vec3(side*0.483,0.966,0.0),0.243*s,palette(id*0.141),0.0);
            ball(wheel,0.368*s,vec3(0.137,0.037,0.119),0.0);
            ball(wheel-vec3(0.0,0.0,0.281*s),0.211*s,vec3(1.0,0.674,0.049),0.0);
        }
    } else if (variant<0.491) {
        pilotCat(p+vec3(0.0,0.31*s,0.0),s*0.711,coat);
    } else if (variant<0.77) {
        crate(p,vec3(s),coat,8.0);
    } else {
        ball(p,s,coat,0.0);
        ball(p+vec3(0.0,s*1.07,0.0),s*0.38,palette(cellValue(id+0.51)),0.0);
    }
}
void ribbons() {
    for (int j=0;j<4;j++) {
        float k=float(j);
        float side=sign(k-1.68);
        float x=side*(1.417+0.181*k);
        float height=2.16+0.37*cellValue(k);
        vec3 p=vec3(x,0.0,5.411+0.39*k);
        if (!meets(p+vec3(side*0.12,height*0.5,0.0),vec3(0.61,height*0.5+0.81,0.51))) { continue; }
        for (int i=0;i<7;i++) {
            float s=float(i);
            vec3 c=p+vec3(side*0.089*s,0.0,0.061*s);
            pillar(c,height+0.114*s,0.066,ribbon(s*0.139+side*0.091));
        }
        for (int i=0;i<17;i++) {
            float s=float(i);
            vec3 c=p+vec3(0.166*sin(s*0.73),0.89+0.087*s,0.181*cos(s*0.73));
            ball(c,0.119,ribbon(0.051*s+0.29),0.0);
        }
        bloom(p+vec3(0.0,height,-0.141),0.31,palette(k*0.321),k);
    }
}
void carnival() {
    if (!meets(vec3(0.0,0.61,3.74),vec3(1.57,0.739,1.121))) { return; }
    for (int j=0;j<7;j++) {
        float k=float(j);
        float z=3.17+0.27*k;
        float y=0.029+0.141*k;
        vec3 paint=palette(cellValue(k+0.17));
        for (int j=0;j<5;j++) {
            float u=float(j);
            float id=k*7.0+u;
            float side=sign(u-2.5);
            float r=0.033+0.041*cellValue(id+0.34);
            vec3 c=vec3(side*(0.114+cellValue(id+0.139)*0.567),y+r,z-0.037);
            if (j>2) { c.y=y*0.74+r; c.z+=0.061; }
            if (!visible(c,2.32*r)) { continue; }
            if (j==0 || j==4) { imp(c,r,id,palette(cellValue(id+0.37))); }
            else if (j==1) { garland(c,r,id); }
            else { toy(c,r,id); }
        }
        crate(vec3(-0.491,y*0.5,z),vec3(0.532,y*0.5,0.137),paint,8.0);
        crate(vec3(0.47,y*0.37,z+0.127),vec3(0.466,y*0.37,0.139),palette(k*0.397),8.0);
    }
    for (int j=0;j<34;j++) {
        float k=float(j);
        float r=0.046+0.093*cellValue(k+0.37);
        float u=cellValue(k+0.091);
        float z=2.814+u*1.86;
        float x=sign(cellValue(k+1.37)-0.5)*(0.29+0.681*cellValue(k+0.397));
        float y=r+max(0.0,z-3.14)*0.52;
        vec3 p=vec3(x,y,z);
        if (!visible(p,1.93*r)) { continue; }
        if (cellValue(k+0.17)<0.49) {
            imp(p,r,k,palette(cellValue(k+0.39)));
        } else {
            toy(p,r,k);
        }
    }
}

void cabinet() {
    if (!meets(vec3(0.0,1.91,5.711),vec3(2.76,2.071,1.629))) { return; }
    for (int j=0;j<2;j++) {
        float side=2.0*float(j)-1.0;
        vec3 p=vec3(side*1.389,1.721,5.911+side*0.361);
        if (!meets(p,vec3(1.11,2.34,0.69))) { continue; }
        for (int k=0;k<6;k++) {
            float v=float(k);
            vec3 c=p+vec3(v*0.19*side,0.0,0.107*v);
            float rise=0.73*cellValue(v+side*0.183);
            c.y=1.074+rise;
            crate(c,vec3(0.139,c.y,0.151),palette(v*0.363+0.081*side),3.0);
            c.y*=2.0;
            ball(c,0.113+0.127*cellValue(v+0.71),ribbon(0.381+0.417*v),0.0);
        }
        for (int k=0;k<11;k++) {
            float v=float(k);
            vec3 c=p+vec3(0.147*cos(2.31*v),0.154*v-0.63,-0.31);
            float r=0.066+0.094*cellValue(v*0.17+0.613);
            if (!visible(c,r*1.6)) { continue; }
            if (k==2 || k==7) { garland(c,r,v+side); }
            else { ball(c,r,palette(cellValue(v+0.19)),4.0); }
        }
    }
    for (int i=0;i<13;i++) {
        float k=float(i);
        float x=3.11*(cellValue(k+1.681)-0.5);
        vec3 c=vec3(x,1.67+1.71*cellValue(k+0.13),6.111+0.41*cellValue(k));
        if (abs(c.x)<0.39) { continue; }
        float r=0.061+0.11*cellValue(k+0.73);
        pillar(c-vec3(0.0,1.113,0.0),1.113,0.008,palette(k*0.217));
        ball(c,r,palette(k*0.581),4.0);
    }
    vec3 hub=vec3(0.136,0.891,4.431);
    if (visible(hub,0.471)) {
        for (int j=0;j<17;j++) {
            float k=float(j);
            float a=k*0.369599;
            vec3 p=hub+vec3(0.241*cos(a),0.137*sin(a),0.0);
            ball(p,0.078,ribbon(k/17.0),0.0);
        }
        for (int j=0;j<2;j++) {
            peeper(hub+vec3(0.149*float(j)-0.081,0.0,-0.054),0.069,vec3(0.031,0.93,0.79));
        }
    }
}
void arcade() {
    if (meets(vec3(-1.037,1.829,5.059),vec3(0.457,1.811,0.427))) {
        vec3 body=vec3(-1.231,1.633,5.18);
        crate(body,vec3(0.25,1.41,0.187),vec3(0.967,0.257,0.511),0.0);
        crate(body+vec3(0.0,1.089,-0.187),vec3(0.211,0.253,0.037),vec3(0.281,0.09,0.246),23.0);
        vec3 tower=body+vec3(0.323,0.23,0.146);
        crate(tower,vec3(0.129,1.437,0.107),vec3(0.93,0.213,0.749),24.0);
        ball(tower+vec3(0.0,1.479,0.0),0.181,vec3(1.0,0.719,0.031),0.0);
        for (int j=0;j<5;j++) {
            float k=float(j);
            vec3 corner=body+vec3(0.046*cos(k*3.14),0.641-0.286*k,-0.211);
            crate(corner,vec3(0.081,0.073,0.046),palette(0.271*k),0.0);
            ball(corner-vec3(0.0,0.0,0.041),0.051,vec3(1.0,0.661,0.019),0.0);
        }
    }
    if (meets(vec3(0.671,1.013,4.011),vec3(0.491,0.58,0.579))) {
        vec3 p=vec3(0.569,0.789,4.146);
        oval(p,vec3(0.203,0.217,0.166),vec3(0.313,0.031,0.209),25.0);
        pilotCat(p+vec3(0.139,0.41,0.079),0.14,vec3(1.0,0.59,0.147));
        for (int i=0;i<7;i++) {
            float k=float(i);
            vec3 d=p+vec3(0.211*cos(k*0.899),0.22*sin(k*0.899),-0.051);
            ball(d,0.033,palette(0.333*k),0.0);
        }
    }
    if (meets(vec3(-0.493,0.381,3.157),vec3(0.384,0.413,0.37))) {
        vec3 p=vec3(-0.611,0.307,3.086);
        pilotCat(p,0.113,vec3(1.0,0.883,0.873));
        crate(p-vec3(0.0,0.246,0.0),vec3(0.184,0.067,0.161),vec3(0.039,0.48,0.636),8.0);
    }
}

void displayCase() {
    arcade();
    ribbons();
    carnival();
    cabinet();
    vec3 pink = vec3(1.0,0.377,0.614);
    vec3 mint = vec3(0.06,0.79,0.84);
    vec3 gold = vec3(1.0,0.62,0.01);
    vec3 kitty = vec3(-0.218,1.569,5.189);
    dolly(kitty,0.497,pink,mint,2.0);
    if (visible(kitty,0.989)) {
        catEars(kitty,0.491,pink);
        for (int j=0;j<4;j++) {
            float x = float(j)-1.5;
            oval(kitty+vec3(0.154*x,0.351-0.036*abs(x),-0.339),vec3(0.129,0.176,0.17),palette(0.144+0.061*x),0.0);
        }
        bloom(kitty+vec3(-0.413,0.293,-0.417),0.091,mint,0.79);
    }
    if (meets(vec3(0.0,2.73,5.58),vec3(12.9,0.706,0.471))) {
        float t = clamp((5.58-eye.z)*sign(ray.z)/max(abs(ray.z),0.017),0.0,depth);
        float k = (eye.x+ray.x*t)/4.21-advance-0.044;
        float x = 4.21*(floor(k+0.5)+advance+0.044);
        vec3 saucer=vec3(x,2.427,5.58);
        oval(saucer,vec3(0.289,0.13,0.237),gold,0.0);
        vec3 pilot = saucer+vec3(0.0,0.297,0.0);
        pilotCat(pilot,0.194,pink);
        taper(saucer-vec3(0.0,0.077,0.0),saucer+vec3(-0.369,0.078,0.0),0.063,0.026,gold,0.0);
    }
    rainbow(vec3(0.22,2.009,7.42),1.81,0.941,0.578,0.011);
    if (meets(vec3(0.0,0.851,4.091),vec3(1.71,1.011,1.53))) {
    for (int j=0;j<6;j++) {
        float k = float(j);
        float h = cellValue(k*2.14);
        vec3 p = vec3(2.39*(h-0.5),0.58+0.63*cellValue(k+0.149),4.01+1.06*h);
        float s = 0.153+0.136*cellValue(k+0.37);
        vec3 coat = palette(cellValue(k+0.63));
        if (j==0) { p=vec3(-0.46,0.619,3.713); s=0.218; coat=pink; }
        if (j==1) { p=vec3(0.48,0.418,3.93); s=0.168; coat=mint; }
        if (j==2) { p=vec3(-0.131,0.276,3.071); s=0.14; coat=pink; }
        if (j==3) { p=vec3(-0.99,1.06,4.81); s=0.313; coat=mint; }
        if (j<3) { lookout(p,s,coat); }
        else { imp(p,s,k,coat); }
    }
    imp(vec3(0.767,1.21,4.91),0.263,2.0,pink);
    }
    for (int j=0;j<3;j++) {
        float k = float(j);
        vec3 p = vec3(0.521+0.191*k,0.963+0.327*k,4.831+0.253*k);
        bloom(p,0.24,palette(k*0.45),k);
    }
    if (meets(vec3(0.0,1.731,6.58),vec3(2.89,2.19,1.36))) {
    for (int j=0;j<19;j++) {
        float k = float(j);
        float h = cellValue(k+0.537);
        vec3 p = vec3(5.12*(cellValue(k+1.371)-0.5),0.0,5.78+1.81*cellValue(k+0.36));
        float height = 1.29+2.23*h;
        if (abs(p.x)<1.04) { height*=0.571; }
        vec3 coat = palette(cellValue(k+0.315));
        pillar(p,height,0.111+0.179*cellValue(k),coat);
        p.y = height;
        ball(p,0.141+0.173*cellValue(k+0.413),palette(h),0.0);
    }
    }
    if (!meets(vec3(0.0,0.131,3.32),vec3(10.0,0.298,1.063))) { return; }
    float period = 2.21+1.47*stride;
    for (int j=0;j<5;j++) {
        float k = float(j);
        float z = 2.526+0.329*k;
        float t = clamp((z-eye.z)/max(0.02,abs(ray.z))*sign(ray.z),0.0,depth);
        vec2 q = eye.xy+ray.xy*t;
        if (q.y>0.77) { continue; }
        float a = advance+0.367*k;
        float leading = q.x/period+a;
        for (int i=0;i<3;i++) {
            float row = floor(leading*7.0)+float(i)-1.0;
            float id = row-7.0*floor(row/7.0)+14.0*k;
            float x = (row/7.0-a)*period+0.08*cellValue(id+0.197);
            float r = (0.043+0.067*cellValue(id+0.319));
            if (k>1.5) { r*=1.0-smoothstep(0.216,0.731,abs(x)); }
            if (r<0.0001) { continue; }
            vec3 p = vec3(x,r,z+0.21*cellValue(id+0.239));
            if (cellValue(id+0.61)<0.36) { imp(p,r,id,palette(cellValue(id+0.661))); }
            else { toy(p,r,id); }
        }
    }
}

vec3 frame() {
    depth = 41.0;
    finish = -1.0;
    if (eye.y>0.0 && ray.y< -0.0001) { depth=min(depth,-eye.y/ray.y); }
    displayCase();
    vec3 c = mix(vec3(0.451,0.193,0.68),vec3(0.019,0.011,0.159),smoothstep(0.14,0.42,ray.y));
    c += vec3(0.69,0.46,0.31)*constellation(ray);
    vec3 p = eye+depth*ray;
    if (finish>=0.0) {
        vec3 pigment = dye;
        if (finish==14.0) { pigment=irisTone(dye,p); }
        if (finish==13.0) { pigment=dollface(dye); }
        if (finish>=15.0 && finish<18.0) { pigment=features(dye,p); }
        if (finish==23.0) {
            vec2 q=uvw.xy;
            float rim=max(abs(q.x),abs(q.y));
            vec3 screen=ribbon(0.671+q.x*0.21+0.117*cos(5.1*q.y+phase));
            if (rim<0.861) { return screen*(0.73+neon*0.49)+vec3(0.39,0.11,0.13)*(1.0-length(q)); }
        }
        if (finish==24.0) {
            vec2 v=fract(uvw.xy*vec2(6.0,64.0))-vec2(0.5);
            pigment+=neon*vec3(1.071,0.391,0.531)*(1.0-smoothstep(0.26,0.471,length(v)));
        }
        if (finish==25.0) {
            vec2 q=uvw.xy;
            float k=length(q);
            float a=atan(q.y,q.x);
            pigment=ribbon(0.491+0.79*k)*(0.718+0.27*cos(43.0*a+2.0*phase));
            pigment=mix(vec3(1.0,0.671,0.07),pigment,smoothstep(0.243,0.361,k));
        }
        if (finish==3.0) {
            vec2 q=fract(uvw.xy*vec2(1.5,13.5))-vec2(0.5);
            pigment=dye*0.467+neon*vec3(0.61,0.29,0.14)*(1.0-smoothstep(0.187,0.34,length(q)));
        }
        if (finish==4.0) {
            float a=19.0*length(uvw.xy);
            float swirl=uvw.x*cos(a)-uvw.y*sin(a);
            pigment=mix(dye,ribbon(0.69+0.31*uvw.x),smoothstep(0.021,0.147,swirl));
        }
        if (finish==8.0) {
            float d = length(uvw.xy);
            pigment += vec3(0.26,0.151,0.146)*smoothstep(0.51,0.97,cos(14.2*d));
            pigment*=0.631+0.369*smoothstep(0.72,0.94,max(abs(uvw.x),abs(uvw.y)));
        }
        vec3 key = vec3(0.4685171339,0.7707566183,-0.431770692);
        c=plastic(pigment,n,key,1.27)+glints(n,gloss);
        c+=neon*vec3(0.274,0.109,0.269)*smoothstep(0.28,0.81,-n.x);
        float underside=max(0.0,-n.y);
        underside*=underside;
        c+=neon*vec3(0.0,0.36,0.43)*underside*underside;
        float ao=0.448+0.552*smoothstep(-0.369,0.563,n.y+0.106);
        if (finish==14.0 || finish==13.0) { ao=0.93; }
        float haze=smoothstep(4.31,9.01,p.z);
        c*=ao*mix(0.39,1.0,smoothstep(0.0,0.071,p.y));
        c=mix(c,vec3(0.39,0.133,0.49),0.21*haze);
    } else if (depth<41.0) {
        p = vec3(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        float edge = p.z-2.436+0.091*cos(7.21*p.x)+0.061*cos(14.18*p.x);
        vec3 paper = vec3(0.979,0.59,0.694)+0.184*ribbon(p.x*0.717+0.43*p.z);
        vec3 floorTint = mix(vec3(0.11,0.197,0.42),vec3(0.05,1.51,1.37),neon*exp(-7.91*abs(edge+0.054)));
        c = mix(floorTint,paper,smoothstep(-0.011,0.011,edge));
        vec2 foot = vec2(p.x+0.131,p.z-3.071);
        float shadow = 0.41+0.59*smoothstep(0.0,0.067,dot(foot,foot));
        c*=shadow;
        float fringe=1.0-smoothstep(0.0,0.107,abs(edge-0.099));
        c+=gloss*vec3(0.401,0.293,0.369)*fringe;
        float strips=max(0.0,cos(14.37*p.x+0.23*p.z));
        c+=gloss*vec3(0.31,0.154,0.171)*strips*strips*strips*exp(-abs(edge)*6.2);
        float gleam=0.5+0.5*cos(12.9*p.x);
        c += gloss*vec3(0.37,0.169,0.286)*gleam*gleam*gleam*exp(-1.6*abs(edge));
        c *= 0.481+0.519/(1.0+0.619*abs(edge));
    }
    c += neon*vec3(1.09,0.79,0.35)*stars(ray.xy*21.0,0.34);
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
    vec3 ahead = vec3(0.0,-0.1318390609,0.9912711345);
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.76,0.0)+shift*1.06;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    primary = vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead;
    ray = normalize(primary);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
