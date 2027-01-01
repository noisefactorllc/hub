#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float tide;
uniform float bounce;
uniform float mirror;
uniform float neon;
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
    vec3 c = pigment*(vec3(0.437,0.247,0.563)+vec3(0.683,0.892,0.551)*smoothstep(-0.66,0.85,d));
    c += vec3(0.116,0.017,0.091)*max(0.0,-normal.y);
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

// Analytic cross sections of round cords follow the rising rainbow.
void rainbow(vec3 p, float radius,float slope,float width,float hue) {
    if (abs(ray.z)<0.001) { return; }
    float t = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    vec2 d = eye.xy+t*ray.xy-p.xy;
    if (d.y< -0.071) { return; }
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

void toyWall() {
    for (int i=0;i<2;i++) {
        float side = float(i)*2.0-1.0;
        vec3 norm = normalize(vec3(-side*0.75,0.0,-1.0));
        float div = dot(norm,ray);
        if (abs(div)>0.0001) {
            float t = dot(vec3(-0.48,0.0,8.17)-eye,norm)/div;
            vec3 p = eye+t*ray;
            if (t>0.0 && t<depth && (p.x+0.48)*side>=0.0) {
                depth = t;
                n = norm;
                uvw = p;
                finish = 6.0;
                dye = mix(vec3(0.97,0.27,0.01),vec3(0.08,0.13,0.98),float(i));
            }
        }
    }
    pillar(vec3(-0.46,0.0,7.93),8.61,0.132,vec3(0.13,0.036,0.21));
    rainbow(vec3(0.324,2.951,6.62),0.478,1.78,0.42,0.02);
    if (meets(vec3(0.79,3.761,6.553),vec3(1.18,1.137,1.029))) {
    for (int i=0;i<8;i++) {
        float k = float(i);
        ball(vec3(-0.137+0.151*k,2.951+0.067*sin(k*2.81),6.49),0.161,vec3(0.93,0.79,0.99),0.0);
        if (i<4) {
            float x = 0.039+0.517*k;
            vec3 p = vec3(x,3.89+0.12*k,7.44-0.91*x);
            oval(p,vec3(0.22,0.28,0.111),vec3(0.81,0.21,0.67),7.0);
        }
    }
    }
    if (meets(vec3(1.437,3.471,6.341),vec3(0.89,0.791,0.66))) {
        for(int i=0;i<3;i++) {
            float k=float(i);
            vec3 anchor=vec3(1.119+0.19*k,3.003+0.419*k,6.043);
            crate(anchor+vec3(0.461,0.0,0.207),vec3(0.453,0.133,0.091),palette(k*0.211+0.31),0.0);
            oval(anchor,vec3(0.193,0.233,0.149),vec3(0.994,0.904,0.891),0.0);
            oval(anchor-vec3(0.0,0.0,0.111),vec3(0.121,0.144,0.083),vec3(1.0,0.061,0.391),0.0);
        }
    }
    vec3 giant = vec3(-1.274,2.369,5.92);
    vec3 lime = vec3(0.079,1.09,0.017);
    vec3 magenta = vec3(1.0,0.031,0.55);
    vec3 orange = vec3(1.0,0.45,0.03);
    vec3 cream = vec3(0.99,0.78,0.82);
    if (visible(giant,1.97)) {
        oval(giant,vec3(1.037,1.311,0.874),lime,3.0);
        oval(giant+vec3(0.14,-0.395,-0.61),vec3(0.683,0.474,0.42),cream,0.0);
        oval(giant+vec3(0.211,-0.241,-0.991),vec3(0.217,0.359,0.15),magenta,0.0);
        for (int i=0;i<2;i++) {
            float side = float(i)*2.0-1.0;
            ball(giant+vec3(0.721*side,0.895,0.0),0.326,lime,0.0);
            oval(giant+vec3(1.06*side,-0.34,0.0),vec3(0.37,0.19,0.21),orange,0.0);
            peeper(giant+vec3(0.21+0.37*side,0.396+0.067*side,-0.751),0.234,vec3(0.29,0.14,0.47));
            ball(giant+vec3(0.156+0.487*side,-0.218,-0.939),0.155,vec3(0.056,0.03,0.61),0.0);
        }
        peeper(giant+vec3(0.027,0.88,-0.541),0.241,vec3(0.45,0.103,0.49));
        ribbonBow(giant+vec3(0.31,1.29,-0.16),0.53,magenta);
    }
    vec3 cat = vec3(1.064,1.711,5.21);
    if (visible(cat,1.367)) {
        oval(cat,vec3(0.721,0.499,0.71),cream,4.0);
        oval(cat-vec3(0.0,0.781,0.0),vec3(0.411,0.568,0.44),cream,0.0);
        oval(cat-vec3(0.0,0.501,0.0),vec3(0.341,0.081,0.356),orange,0.0);
        ball(cat+vec3(-0.131,-0.531,-0.351),0.091,magenta,0.0);
        ball(cat+vec3(-0.131,-0.681,-0.373),0.077,orange,0.0);
        bonnet(cat+vec3(-0.071,0.387,-0.219),0.41,0.741);
        oval(cat+vec3(-0.361,-0.720,-0.21),vec3(0.143,0.213,0.114),vec3(0.13,0.03,0.217),0.0);
        for (int i=0;i<2;i++) {
            float side = 2.0*float(i)-1.0;
            ball(cat+vec3(0.521*side,0.399,0.0),0.21,vec3(0.21,0.036,0.49),0.0);
            ball(cat+vec3(0.557*side-0.068,-0.102,-0.456-0.09*side),0.086,vec3(0.921,0.04,0.19),0.0);
        }
    }
    vec3 iris = vec3(0.47,2.326,6.06);
    ball(iris,0.414,lime,0.0);
    peeper(iris-vec3(0.073,0.0,0.203),0.353,vec3(0.28,0.081,0.31));
}
vec3 lacquerWall(vec3 p) {
    vec2 q = vec2(p.x*1.41,p.y);
    q.x += 0.419*sin(q.y*1.637+phase);
    q.y += 0.17*cos(q.x*2.91+phase);
    float k = floor(q.x*0.61);
    float river = abs(sin(q.x*1.91)+0.26*cos(q.y*5.15+2.0*phase));
    q.y += 1.39*cellValue(k+0.47)+advance*1.22;
    vec2 a = vec2(fract(q.x*0.61)-0.5,fract(q.y/1.22)-0.5);
    float d = length(a);
    vec3 c = dye*(0.223+neon*0.621*smoothstep(0.014,3.62,p.y));
    vec3 ink = palette(cellValue(k+0.76));
    c = mix(c,ink,neon*0.256*(1.0-smoothstep(0.081,0.358,d)));
    float contour = abs(d-0.318);
    c += neon*vec3(0.227,0.061,0.193)*(1.0-smoothstep(0.0,0.101,contour));
    c += neon*vec3(0.361,0.193,0.171)*(1.0-smoothstep(0.0,0.211,river));
    // Reflected color falls away behind the larger toys and wall buttons.
    vec2 center = vec2(-1.284,2.381);
    vec2 axes = vec2(1.364,1.619);
    if (p.x>= -0.48) { center=vec2(1.187,1.713); axes=vec2(1.29,0.921); }
    vec2 local = (p.xy-center)/axes;
    float blocked = 1.0-smoothstep(0.497,1.631,dot(local,local));
    float id = clamp(floor((p.x+0.163)/0.521),0.0,3.0);
    vec2 stripe = (p.xy-vec2(0.151+id*0.517,4.067+0.12*id))*vec2(4.9,3.617);
    float castShadow = 1.0-smoothstep(0.63,1.47,dot(stripe,stripe));
    float trim = 1.0-smoothstep(0.013,0.481,abs(p.x+0.459));
    float falloff=1.0/(1.0+0.119*dot(local,local));
    c+=neon*vec3(0.036,0.017,0.041)*falloff;
    return c*(1.0-0.586*blocked-0.328*castShadow-0.083*trim);
}
void bleachers() {
    if (meets(vec3(0.0,0.841,5.171),vec3(2.65,1.061,1.363))) {
    for (int i=0;i<4;i++) {
        float k = float(i);
        float y = 0.027+0.201*k;
        float z = 4.601+0.376*k;
        crate(vec3(0.0,0.5*y,z),vec3(2.64,y*0.5,0.241),palette(0.081+0.117*k)*0.57,8.0);
        float invZ=1.0/max(0.003,abs(ray.z));
        vec2 uv=eye.xy+ray.xy*(z-eye.z)*sign(ray.z)*invZ;
        float radius=0.67*invZ;
        if (abs(uv.y-y-0.206)>radius+0.092 || abs(uv.x)>2.125+radius) { continue; }
        float first=max(0.0,ceil((uv.x-0.159-radius)/0.39+5.0));
        float last=min(10.0,floor((uv.x+radius)/0.39+5.0));
        for (int j=int(first);j<=int(last);j++) {
            float u = float(j);
            float id = u+15.0*k;
            float r = 0.091+0.127*cellValue(id+0.17);
            vec3 p = vec3((u-5.0)*0.39+0.156*cellValue(id+0.36),y+0.987*r+0.069*cellValue(id+0.911),z+0.231*(cellValue(id+0.129)-0.5));
            vec3 paint = palette(cellValue(id+0.291));
            if (!visible(p,r*1.98+0.271)) { continue; }
            vec3 gift = p+vec3(0.143+0.041*cellValue(id),-r*0.71,-0.217);
            float a = 0.036+0.067*cellValue(id+3.129);
            crate(gift,vec3(a),palette(cellValue(id+0.167)),9.0);
            float tier = cellValue(id+0.876);
            if (tier>0.62) {
                garland(gift+vec3(0.0,0.116,-0.037),0.057,id);
            } else if (tier>0.24) {
                ball(gift+vec3(0.0,a*1.73,0.0),a*0.74,palette(tier),7.0);
            }
            if (cellValue(id+0.86)<0.26) {
                oval(p,r*vec3(1.09,1.13,1.0),paint,16.0);
                for(int b=0;b<2;b++) {
                    float s=2.0*float(b)-1.0;
                    oval(p+r*vec3(0.619*s,1.07,0.0),r*vec3(0.314,0.681,0.319),paint,0.0);
                }
            } else if (cellValue(id+0.86)<0.83) {
                imp(p,r,id,paint);
            } else {
                ball(p,r,paint,0.0);
                peeper(p+vec3(0.0,0.0,-r*0.64),r*0.611,paint);
            }
        }
    }
    }
    if (!meets(vec3(-2.38,0.99,4.061),vec3(1.079,1.163,1.48)) &&
        !meets(vec3(2.38,0.99,4.061),vec3(1.079,1.163,1.48))) { return; }
    for (int i=0;i<12;i++) {
        float k = float(i);
        float side = 2.0*step(5.5,k)-1.0;
        // Round the offset before adding the origin. The bound exceeds every cell offset.
        float offsetZ = min(2.31*cellValue(k+0.418),3.0*resolution.x);
        float z = 2.913+offsetZ;
        float h = 0.47+1.36*cellValue(k+0.83);
        vec3 p = vec3(side*(1.51+1.74*cellValue(k+0.314)),0.0,z);
        pillar(p,h,0.167,palette(k*0.413));
        p.y = h;
        ball(p,0.181,palette(k*0.517),0.0);
        if (visible(p,0.72)) {
            for (int j=0;j<5;j++) {
                float d=float(j);
                vec3 c=p+vec3(0.187*cos(d*1.541),0.099*d-0.25,0.172*sin(d*1.541));
                ball(c,0.117,palette(k+d*0.14),0.0);
            }
            garland(p+vec3(0.0,0.321,0.0),0.17,k);
        }
    }
}
void choir() {
    if (!meets(vec3(0.11,1.017,5.31),vec3(1.71,0.639,1.21))) { return; }
    for (int i=0;i<8;i++) {
        float k=float(i);
        float s=0.163+0.151*cellValue(k+1.13);
        vec3 c=vec3((k-3.5)*0.371,0.893+0.161*cellValue(k+0.771),5.51+0.32*cellValue(k+0.827));
        if (!visible(c,0.62)) { continue; }
        vec3 paint=palette(cellValue(k+0.179));
        oval(c,s*vec3(1.08,1.19,0.89),paint,16.0);
        for (int j=0;j<2;j++) {
            float side=2.0*float(j)-1.0;
            oval(c+s*vec3(side*0.843,-0.539,-0.17),s*vec3(0.371,1.241,0.413),palette(k*0.36),0.0);
        }
        bonnet(c+vec3(0.0,0.947*s,-0.081),s*0.81,k);
        vec3 center=c-vec3(0.0,0.97*s,0.0);
        oval(center,s*vec3(0.61,0.79,0.491),paint,0.0);
        garland(center-vec3(0.0,0.0,0.47*s),s*0.304,k);
    }
}


void playroom() {
    bleachers();
    choir();
    if (meets(vec3(0.0,0.271,4.146),vec3(1.647,0.36,0.421))) {
    for (int j=0;j<8;j++) {
        float k = float(j);
        float h = cellValue(k+1.71);
        float x = (k-3.5)*0.371+0.093*cellValue(k+2.39);
        float s = 0.061+0.101*cellValue(k+3.11);
        vec3 p = vec3(x,1.06*s,3.93+0.361*h);
        if (j==0) { p=vec3(-1.281,0.173,4.039); }
        if (j==1) { p=vec3(-0.861,0.177,4.11); }
        imp(p,s,k,palette(cellValue(k+0.32)));
    }
    }
    if (meets(vec3(0.0,0.151,3.431),vec3(3.33,0.159,1.107))) {
    for (int i=0;i<6;i++) {
        float k = float(i);
        float x = 6.32*(fract(k/6.0+advance+0.124)-0.5);
        float r = (0.072+0.059*cellValue(k+1.01))*(1.0-smoothstep(2.89,3.16,abs(x)));
        if (r<0.001) { continue; }
        vec3 p = vec3(x,r,2.979+0.713*cellValue(k+0.711));
        if (!visible(p,r*1.746)) { continue; }
        vec3 coat = palette(cellValue(k+0.473));
        ball(p,r,coat,5.0);
    }
    }
    toyWall();
    if (meets(vec3(0.0,0.137,4.226),vec3(1.86,0.231,0.681))) {
        for (int i=0;i<16;i++) {
            float k=float(i);
            float x=(k-7.5)*0.191+0.051*cellValue(k+0.316);
            float r=0.023+0.039*cellValue(k+1.671);
            vec3 p=vec3(x,r,3.873+0.284*cellValue(k+0.754));
            if (!visible(p,0.231)) { continue; }
            crate(p,vec3(r),palette(0.431*k),9.0);
            vec3 pin=p+vec3(0.0,0.136,0.0);
            pillar(p,0.141,0.005,vec3(0.969,0.54,0.21));
            ball(pin,0.031,palette(0.313*k),0.0);
        }
    }
}

vec3 dark(vec3 v) {
    return vec3(0.091,0.023,0.105)*(1.0-v.y);
}
vec3 roomShade(vec3 p) {
    vec3 pigment = dye;
    if (finish>=15.0) { pigment = features(dye,p); }
    if (finish==14.0) { pigment = gaze(dye,p); }
    if (finish==5.0) {
        vec3 r=reflect(ray,n);
        float v=max(0.0,dot(r,normalize(vec3(-0.31,0.719,-0.39))));
        float sparkleSpot=windowGlint(v);
        vec3 baseMetal=vec3(0.114,0.011,0.127)+0.179*ribbon(0.537*r.x+0.21*r.y);
        return baseMetal+gloss*vec3(1.131,0.991,0.537)*sparkleSpot;
    }
    if (finish==7.0) { pigment = ribbon(0.14*floor(4.1*(uvw.x-uvw.y))); }
    if (finish==6.0) {
        return lacquerWall(p);
    }
    if (finish==8.0) {
        vec2 cell=fract(uvw.xy*vec2(17.0,1.51))-vec2(0.5);
        pigment*=0.617;
        pigment+=neon*vec3(0.29,0.19,0.13)*(1.0-smoothstep(0.19,0.31,length(cell)));
    }
    if (finish==9.0) {
        float d=min(abs(uvw.x),abs(uvw.y));
        if (uvw.y>0.99) { d=min(abs(uvw.x),abs(uvw.z)); }
        pigment=mix(vec3(1.26,0.717,0.041),dye,smoothstep(0.091,0.163,d));
    }
    if (finish==3.0) { pigment=mix(dye,vec3(0.99,0.369,0.021),smoothstep(0.029,0.257,uvw.y+0.17*uvw.x)); }
    if (finish==4.0 && uvw.z<0.0) {
        vec2 pos = uvw.xy+vec2(0.231,-0.167);
        vec2 q = vec2(abs(pos.x),pos.y);
        vec2 lens = vec2(min(q.x,abs(q.x-0.421)),q.y)/vec2(0.163,0.219);
        if (length(lens)<1.0) { return eyes(lens,vec3(0.32,0.12,0.07)); }
        vec2 mouth = vec2(q.x,q.y+0.389);
        if (length(mouth*vec2(1.31,0.89))<0.122) {
            if (mouth.y>0.067 && mouth.x>0.031) { return vec3(1.0,0.98,0.89); }
            return mix(vec3(0.83,0.017,0.109),vec3(0.11,0.009,0.061),smoothstep(-0.084,-0.032,mouth.y));
        }
        if (length(mouth-vec2(0.0,0.183))<0.044) { return vec3(0.16,0.037,0.063); }
        if (q.y>0.331-0.073*cos(13.3*pos.x) && q.x<0.456) { pigment=vec3(0.97,0.34,0.017); }
    }
    vec3 c = plastic(pigment,n,normalize(vec3(-0.491,0.721,-0.511)),1.129);
    c += neon*vec3(0.159,0.036,0.183)*smoothstep(-0.61,0.39,n.x);
    c += neon*vec3(0.069,0.246,0.187)*max(0.0,n.y)*n.y*n.y;
    float ao=0.449+0.551*smoothstep(-0.476,0.461,n.y);
    c += glints(n,gloss*0.529);
    float r = 1.0-clamp(-dot(n,ray),0.0,1.0);
    c += neon*vec3(0.67,0.157,0.29)*r*r*smoothstep(0.02,0.74,-n.x);
    c=c*ao+neon*vec3(0.033,0.019,0.079)*smoothstep(2.81,6.51,p.z);
    // The liquid floor returns its color into the feet of the spectators.
    float lift = clamp(p.y*7.5,0.0,1.0);
    float transition = lift*lift*(3.0-2.0*lift);
    float low = 1.0-smoothstep(0.043,0.569,p.y);
    float facing = clamp(0.41-n.y,0.0,1.0);
    vec3 returnLight = mix(vec3(0.031,0.084,0.171),vec3(0.153,0.024,0.093),smoothstep(-1.17,0.79,p.x));
    return (c+returnLight*(low*facing*mirror))*(0.341+0.659*transition);
}
vec3 mercury(vec3 p) {
    // Smooth spectral bands remain continuous across the liquid fold.
    float m = p.x*3.6-phase;
    float a = 17.31*p.z+2.031*tide*sin(m+1.17*cos(3.71*p.z));
    vec3 spectral = cos(vec3(a)+vec3(0.031,-2.094,2.094));
    return vec3(0.207,0.143,0.276)+vec3(0.097,0.111,0.137)*spectral;
}

vec3 frame() {
    vec3 base = vec3(0.0);
    float wet = 1.0;
    float distanceSoFar = 0.0;
    for (int bounceId=0;bounceId<2;bounceId++) {
        depth = 19.0;
        finish = -1.0;
        if (eye.y>0.0 && ray.y< -0.0001) { depth = min(depth,-eye.y/ray.y); }
        playroom();
        vec3 sky = dark(ray);
        vec3 p = eye+depth*ray;
        float mist = smoothstep(12.0,18.0,depth+distanceSoFar);
        if (finish>=0.0) {
            vec3 color = roomShade(p);
            if (bounceId>0) {
                float softness=smoothstep(0.119,1.043,p.y);
                vec3 spill=0.277*ribbon(0.33+0.52*eye.x+0.094*eye.z);
                color=mix(0.847*color,spill,0.793*softness);
            }
            return base+wet*mix(color,sky,mist)+neon*vec3(0.071,0.027,0.091)/(1.0+2.19*dot(ray.xy,ray.xy));
        }
        if (depth>=19.0 || bounceId>0) { return base+wet*sky; }
        p = vec3(eye.x-eye.y*(ray.x/ray.y),0.0,eye.z-eye.y*(ray.z/ray.y));
        wet = mirror*0.731;
        base = (1.0-wet)*mix(mercury(p),sky,mist);
        distanceSoFar = depth;
        eye = p;
        eye.y = 0.0;
        ray.y = -ray.y;
        float angle = p.x*5.13-phase;
        float crest = p.z-3.446-0.287*p.x-0.107*tide*sin(angle*2.0);
        float d = abs(crest);
        float sweep = 1.0-smoothstep(0.419,0.521,d);
        float glaze = 1.0-smoothstep(0.0,0.063,abs(d-0.421));
        float wave = cos(crest*9.26);
        vec3 shifted=vec3(0.078*wave,0.163*sin(crest*6.17+0.71*cos(angle)),0.0);
        ray = normalize(ray+tide*sweep*shifted);
        vec3 sheen=ribbon(0.59+0.413*wave+0.136*sin(angle));
        base+=neon*(vec3(0.111,0.461,0.819)*glaze+sheen*0.173*sweep);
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
    vec3 ahead = normalize(vec3(0.0,-0.134,1.0));
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.36,0.0)+shift*1.01;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    ray = normalize(vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
