#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float archHeight;
uniform float wake;
uniform float dawn;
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
    if (h>0.0 && t>0.0 && t-radius<depth) {
        float s = t-sqrt(h);
        if (s>0.0001 && s<depth) {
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

// Analytic cross sections of round cords follow the rising rainbow.
void rainbow(vec3 p, float radius,float slope,float width,float hue) {
    if (abs(ray.z)<0.001) { return; }
    float t = (p.z-eye.z)/ray.z;
    if (t<=0.0 || t>depth+width) { return; }
    vec2 d = eye.xy+t*ray.xy-p.xy;
    vec2 q = vec2(d.x,max(0.0,d.y)/slope);
    float r = length(q);
    if (radius>1.061) {
        // Round the crest while keeping the spring points fixed.
        float bevel = 0.143*r;
        vec2 arc = sqrt(q*q+vec2(bevel*bevel));
        r = mix(r,(arc.x+arc.y)/1.15317276,0.306);
    }
    float tube = width/7.0;
    float band = floor((radius-r)/tube);
    if (band<0.0 || band>6.0 || r<0.0001) { return; }
    vec2 u = q*((radius-(band+0.5)*tube)/r);
    vec2 c = p.xy+vec2(u.x,u.y*slope+min(0.0,d.y));
    float mixIn = 0.14+0.08*cos(band);
    vec3 coat = mix(ribbon(hue+0.117*band),vec3(1.0),mixIn);
    if (radius>1.061) { coat=mix(coat,vec3(1.0,0.501,0.267),0.441); }
    ball(vec3(c,p.z),0.63*tube*max(1.0,slope),coat,2.0);
}

float repeatLength() {
    return 11.80+5.0*travel;
}

float stream(float z) {
    float angle = 6.28318530718*z/repeatLength();
    return 0.10*sin(angle*3.0+1.10)+0.085*sin(angle*6.0-0.3);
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

void hood(vec3 p,float s,vec3 jacket,float id) {
    if (!visible(p,s*1.51)) { return; }
    float floatY = 0.12*s*wake*sin(phase*2.0+id);
    vec3 c = p+vec3(0.0,floatY,0.0);
    oval(c,s*vec3(1.0,0.93,0.97),jacket,4.0);
    if (id==4.0 || id==5.0) {
        for (int i=0;i<2;i++) {
            float side=2.0*float(i)-1.0;
            vec3 start=c+s*vec3(side*0.614,0.589,0.0);
            taper(start,start+s*vec3(side*0.194,0.523,0.0),s*0.264,s*0.046,jacket,0.0);
        }
    } else if (id==2.0 || id==6.0) {
        vec3 point=c+s*vec3(0.131,0.81,0.16);
        pillar(point,0.431*s,0.027*s,vec3(0.73,0.41,0.019));
        ball(point+vec3(0.0,0.389*s,0.0),0.106*s,vec3(1.0,0.67,0.13),0.0);
    }
    oval(c-vec3(0.0,0.69*s,0.0),s*vec3(0.68,0.54,0.73),jacket,0.0);
    for (int i=0;i<2;i++) {
        float side = 2.0*float(i)-1.0;
        vec3 knot = c+s*vec3(0.66*side,-0.65,-0.13);
        ball(knot,s*0.25,jacket,0.0);
        ball(knot+s*vec3(side*0.11,-0.21,-0.07),s*0.14,palette(id+0.41),0.0);
    }
}

// Each hillside is a series of little candy shops built into the slope.
void outcrop(vec3 p,float id,float s) {
    vec3 mid = p+vec3(0.0,s*0.81,0.0);
    if (!meets(mid,vec3(0.93,1.34,0.85)*s)) { return; }
    vec3 candy = palette(id);
    oval(p,s*vec3(0.86,0.52,0.77),vec3(0.28,0.13,0.22),0.0);
    for (int j=0;j<3;j++) {
        float k = float(j)+id*26.0;
        float height = 0.27+0.91*cellValue(k+0.39);
        vec3 base = p+s*vec3(1.15*(cellValue(k)-0.5),-0.06,1.10*(cellValue(k+3.14)-0.5));
        float size = (0.037+0.15*cellValue(k+15.7))*s;
        pillar(base,height*s,size,palette(k*0.35));
        vec3 tip = base+vec3(0.0,height*s,0.0);
        ball(tip,size*1.41,palette(k*0.68),0.0);
    }
    if (id>0.5) {
        vec3 bottom = p+vec3(0.0,0.60*s,0.0);
        for (int j=0;j<5;j++) {
            float h = float(j);
            vec3 a = bottom+s*vec3(0.24*sin(h*0.36),0.168*h,0.12*cos(h*0.36));
            oval(a,s*vec3(0.46-0.03*h,0.16,0.42-0.03*h),palette(id+h*0.15),0.0);
        }
    } else {
        pillar(p,s*1.41,s*0.051,candy);
        for (int j=0;j<4;j++) {
            float k = float(j);
            vec3 a = p+s*vec3(0.5*sin(2.4*k),1.35+0.36*cellValue(id*34.0+k),0.42*cos(2.4*k));
            ball(a,s*(0.26+0.167*cellValue(k+id)),vec3(1.0,0.86,0.80),0.0);
        }
    }
}

void confection(vec3 p,float seed,float scale) {
    if (!visible(p,scale*1.12)) { return; }
    ball(p,scale*0.467,palette(seed),0.0);
    for (int j=0;j<5;j++) {
        float id = 19.0*seed+float(j);
        vec3 offset = vec3(cellValue(id),cellValue(id+0.8),cellValue(id+3.3))-vec3(0.5);
        vec3 c = p+offset*scale*0.81;
        ball(c,(0.119+0.193*cellValue(id+6.42))*scale,palette(cellValue(id+7.8)),0.0);
        if (j<3) {
            vec3 bud=c+vec3(0.0,0.267*scale,-0.113*scale);
            ball(bud,(0.03+0.084*cellValue(id+1.39))*scale,palette(cellValue(id+0.731)),3.0);
        }
    }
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

void spindle(vec3 p,float id,float s) {
    if (abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>0.523*s) { return; }
    if (!visible(p,s*1.76)) { return; }
    float roll = id*6.28;
    vec3 candy = palette(id);
    pillar(p-vec3(0.0,s,0.0),s*1.86,s*0.17,candy);
    for (int j=0;j<9;j++) {
        float k = float(j);
        float a = k*1.19+roll;
        vec3 c = p+s*vec3(cos(a)*0.21,0.14*k-0.24,sin(a)*0.21);
        ball(c,s*(0.28-0.015*k),palette(id+0.044*k),0.0);
    }
    vec3 tip = p+vec3(0.0,1.05*s,0.0);
    ball(tip,0.39*s,candy,7.0);
}

void sprig(vec3 p,float id) {
    if (abs((p.x-eye.x)*ray.z-(p.z-eye.z)*ray.x)>0.406) { return; }
    if (!visible(p+vec3(0.0,0.819,0.0),1.089)) { return; }
    float h=0.537+0.741*cellValue(id+3.14);
    vec3 chalk=vec3(0.99,0.869,0.791);
    for (int j=0;j<4;j++) {
        float k=float(j);
        float f=h+0.117*k;
        vec3 c=p+vec3(0.067*k*sign(p.x),0.0,0.017*k);
        pillar(c,f,0.019+0.031*cellValue(id+k),palette(id*0.41+k*0.114));
        vec3 cap=c+vec3(0.0,f,0.0);
        ball(cap,0.053+0.061*cellValue(k+id),palette(id+k*0.31),0.0);
    }
    if (cellValue(id+0.71)>0.47) {
        vec3 cap=p+vec3(0.0,h+0.106,0.0);
        for (int j=0;j<9;j++) {
            float k=float(j)+id;
            vec3 c=cap+vec3(0.204*sin(k*2.36),0.24*cellValue(k)-0.106,0.17*cos(k*2.36));
            ball(c,0.071+0.117*cellValue(k+0.56),chalk,5.0);
        }
    }
}
void spray(vec3 p,float scale,float key) {
    if (!visible(p,scale*1.53)) { return; }
    for (int i=0;i<7;i++) {
        float k=key+float(i);
        vec3 c=p+scale*vec3(0.67*cos(2.396*k),0.229+0.307*cellValue(k+0.383),0.67*sin(2.396*k));
        ball(c,(0.23+0.11*cellValue(k+0.731))*scale,vec3(0.979,0.817,0.73),5.0);
    }
    ball(p+vec3(0.0,0.661*scale,0.0),0.49*scale,vec3(0.971,0.831,0.92),5.0);
}

void canyon() {
    float period = repeatLength();
    float origin = floor(eye.z/period+advance);
    for (int i=0;i<4;i++) {
        float base = (origin+float(i)-1.0-advance)*period;
        if (ray.z < 0.0) { base = (origin+1.0-float(i)-advance)*period; }
        float z = base+period*0.97;
        float nextArch = z+10.419;
        // On return sightlines, assign the offset bridge to the bay
        // containing it, and keep the entire visible reach of the haze.
        float limit = 20.0;
        if (ray.z<0.0) {
            nextArch-=period;
            limit=23.0;
        }
        if (min(abs(base-eye.z),abs(base+period-eye.z))>limit) { continue; }
        rainbow(vec3(0.04,1.16,z),1.817,1.963*archHeight,0.589,0.95);
        rainbow(vec3(0.141,1.31,nextArch),1.281,1.49*archHeight,0.411,0.03);
        rainbow(vec3(-1.49,0.32,base+4.23),1.02,0.74,0.42,0.01);
        rainbow(vec3(1.32,0.25,base+5.11),0.83,0.77,0.38,0.95);
        if (meets(vec3(0.0,0.911,base+7.14),vec3(2.19,1.11,4.17))) {
        hood(vec3(-0.92,0.66,base+4.416),0.386,vec3(0.06,0.12,0.51),0.0);
        hood(vec3(0.88,0.58,base+4.013),0.336,vec3(1.0,0.39,0.09),1.0);
        hood(vec3(-1.51,0.94,base+5.78),0.40,vec3(0.03,0.58,0.87),2.0);
        hood(vec3(1.37,0.67,base+6.39),0.33,vec3(0.97,0.23,0.49),3.0);
        hood(vec3(0.74,1.146,base+8.28),0.439,vec3(0.16,0.30,0.62),4.0);
        hood(vec3(-0.72,0.33,base+5.96),0.21,vec3(0.12,0.85,0.75),5.0);
        hood(vec3(-1.13,0.92,base+10.61),0.32,vec3(0.10,0.20,0.42),6.0);
        hood(vec3(1.67,0.90,base+7.83),0.34,vec3(0.51,0.89,0.49),7.0);
        }
        if (meets(vec3(0.0,0.111,base+period*0.493),vec3(0.391,0.217,period*0.31))) {
            spray(vec3(0.024,0.013,base+period*0.211),0.123,0.79);
            spray(vec3(-0.087,0.009,base+period*0.719),0.166,3.67);
        }
        if (abs(base+period*0.82-eye.z)<depth+4.0 && meets(vec3(0.0,2.65,base+period*0.77),vec3(6.79,2.067,period*0.16+1.03))) {
            for (int f=0;f<6;f++) {
                float v = float(f);
                float side = sign(v-2.5);
                float fluff = cellValue(v*3.7);
                vec3 p = vec3(side*(3.15+1.96*fluff),1.51+1.90*cellValue(v+0.531),base+period*(0.61+0.32*cellValue(v+0.173)));
                tuft(p,0.44+0.46*fluff,v*11.0);
            }
        }
        if (ray.y>0.01 && abs(base+period*0.69-eye.z)<depth+5.0 && meets(vec3(0.0,3.13,base+period*0.67),vec3(3.079,0.991,period*0.22+0.223))) {
        for (int j=0;j<20;j++) {
            float k = float(j);
            float h = cellValue(k+0.041);
            vec3 p = vec3(5.7*(h-0.5),2.36+1.54*cellValue(k+0.54),base+period*(0.45+0.44*cellValue(k+1.41)));
            ball(p,0.048+0.17*cellValue(k+3.93),palette(cellValue(k+3.1)),3.0);
        }
        }
    }
    // Intersect each row as a slab. At an oblique angle the ray can
    // cross several neighboring candy clusters and both hillside ridges.
    float stride = period/28.0;
    float flying = advance*28.0;
    float direction = 1.0;
    if (ray.z<0.0) { direction = -1.0; }
    float invZ = 1.0/max(0.000001,abs(ray.z));
    vec2 slope = abs(ray.xy)*invZ;
    vec2 reach = 1.38*slope;
    float start = ceil(direction*(eye.z/stride+flying)-1.38/stride);
    float nearX = eye.x+ray.x*0.00001;
    float farX = eye.x+ray.x*min(depth,23.0);
    int firstSide = int(step(0.0,min(nearX,farX)));
    int lastSide = int(step(0.0,max(nearX,farX)));
    for (int j=0;j<60;j++) {
        float row = direction*(start+float(j));
        float z = (row-flying)*stride;
        float delta = (z-eye.z)*direction;
        if (delta>min(depth,23.0)*abs(ray.z)+1.38) { break; }
        float t = clamp(delta*invZ,0.0,depth);
        vec2 p = eye.xy+t*ray.xy;
        if (p.y>4.02+reach.y) {
            if (ray.y>=0.0) { break; }
            continue;
        }
        if (p.y< -0.291-reach.y) { continue; }
        if (abs(p.x)>6.13+reach.x) {
            if (p.x*ray.x>0.0) { break; }
            continue;
        }
        if (p.y>=0.91+0.431*slope.y && abs(p.x)+reach.x<0.67) { continue; }
        float id = row-28.0*floor(row/28.0);
        for (int i=firstSide;i<=lastSide;i++) {
            float key = id+34.0*float(i);
            float side = 2.0*float(i)-1.0;
            float x = p.x*side;
            if (x+reach.x<0.0) { continue; }
            if (p.y<0.91+0.431*slope.y && x<2.34+0.431*slope.x && delta>= -0.431) {
                float shift = stream(id*stride);
                if (x<0.85+0.29*slope.x && p.y<0.31+0.29*slope.y) {
                    float radius = 0.041+0.083*cellValue(key*9.81);
                    vec3 p0 = vec3(shift+side*(0.313+0.204*cellValue(key+10.77)),radius*1.27,z-0.16);
                    ball(p0,radius,palette(cellValue(key+0.371)),3.0);
                }
                float cover = 0.431*(1.0+slope.x);
                float relative = x-side*shift-0.695;
                int firstCell = int(clamp(ceil((relative-cover)/0.51),0.0,3.0));
                int lastCell = int(clamp(floor((relative+cover)/0.51),-1.0,2.0));
                for (int cId=firstCell;cId<=lastCell;cId++) {
                    float cell = float(cId);
                    float k = key+cell*29.13;
                    vec3 c = vec3(shift+side*(0.695+cell*0.51),0.087+0.171*cell,z);
                    confection(c,cellValue(k+0.71),0.329+0.062*cell+0.12*cellValue(k+0.21));
                }
            }
            if (x>0.77-0.36*slope.x && x<1.99+0.36*slope.x && fract(id*0.25)<0.039 && p.y<2.01+0.36*slope.y && delta>= -0.36) {
                sprig(vec3(side*(1.17+0.41*cellValue(key+0.341)),0.251,z),key);
            }
            if (fract(id*0.5)>0.3) {
                if (x>0.68-0.74*slope.x && x<2.78+0.74*slope.x && delta>= -0.74) {
                    float s = 0.41+1.09*cellValue(key+8.39);
                    spindle(vec3(side*(1.42+0.61*cellValue(key+0.741)),s,z),cellValue(key+0.711),s);
                }
            } else if (x+reach.x>0.77) {
                int firstBand = int(step(3.85+reach.x,x));
                int lastBand = int(step(2.43,x+reach.x));
                for (int bId=firstBand;bId<=lastBand;bId++) {
                    float band = float(bId);
                    float k = key+band*71.0;
                    vec3 c = vec3(side*(1.96+0.69*cellValue(k+0.17)+1.97*band),0.58,z);
                    outcrop(c,cellValue(k+7.66),0.76+0.51*cellValue(k+8.8)+0.33*band);
                }
            }
        }
    }
}

vec3 daybreak(vec3 v) {
    float d = length(v-vec3(0.0299816568,0.0179889941,0.9993885612));
    vec3 col = mix(vec3(1.0,0.62,0.62),vec3(0.127,0.369,0.647),smoothstep(-0.02,0.32,v.y+0.19*v.x));
    col += vec3(0.31,0.391,0.296)*max(0.0,-v.x);
    col += dawn*vec3(1.32,1.12,0.43)*exp(-10.5*d);
    return col+vec3(1.6,1.5,0.9)*(1.0-smoothstep(0.04,0.050,d));
}

vec3 mirrorStream(vec3 p) {
    float lap = fract(p.z/repeatLength()+advance);
    float a = 6.28318530718*lap;
    float u = p.x-(0.10*sin(a*3.0+1.10)+0.085*sin(a*6.0-0.3));
    float fold = sin(a*6.0+0.63*cos(a*4.0));
    float crest = 1.0-smoothstep(0.081,0.361,abs(cos(a+0.31+0.307*abs(u))));
    float x = abs(u);
    float q = (x+0.068*fold+0.027*sin(u*12.0+a*9.0))*6.70;
    float cord = fract(q)*2.0-1.0;
    vec3 rubber = ribbon(floor(q)*0.14+0.98)*(1.0-0.56*cord*cord);
    rubber += gloss*vec3(0.81,0.49,0.62)*exp(-53.0*(cord+0.24)*(cord+0.24));
    // The staggered pebble beds run one full repeat along the valley.
    vec2 beds=vec2(14.0*u+0.196*cos(a*31.0),lap*162.0+0.157*cos(u*57.1+a*19.0));
    beds.x+=0.497*fract(floor(beds.y)*0.5)*2.0;
    vec2 cell=floor(beds);
    float id=cell.x+39.0*(cell.y-162.0*floor(cell.y/162.0));
    float tone=cellValue(id+2.718);
    vec2 d=fract(beds)-vec2(0.5);
    float r=length(d)*2.0;
    float bevel=1.0-smoothstep(0.51,1.047,r);
    float shine=1.0-smoothstep(0.029,0.284,abs(u+0.031*sin(a*14.0)));
    vec3 sand=mix(vec3(0.197,0.084,0.161),vec3(0.69,0.377,0.197),tone);
    vec3 water=sand*(0.421+0.579*bevel)+shine*vec3(0.459,0.214,0.106);
    float flash=1.0-smoothstep(0.057,0.47,length(d-vec2(0.01,0.179)));
    water+=dawn*vec3(1.086,0.751,0.417)*shine*(0.227+flash*(0.611+wake*gloss*tone));
    // Fade toward the mean of the pebble bed as the footprint spans stones.
    float footprint=2.0*viewTanHalfFov*depth/resolution.y;
    float span=footprint*max(14.0,162.0/(repeatLength()*max(0.01,-ray.y)));
    vec3 bedMean=vec3(0.302,0.16,0.134)+shine*vec3(0.459,0.214,0.106);
    bedMean+=dawn*vec3(1.086,0.751,0.417)*shine*(0.369+0.113*wake*gloss);
    water=mix(water,bedMean,smoothstep(0.61,1.41,span));
    water=mix(water,vec3(0.701,0.446,0.266),smoothstep(6.71,12.583,p.z)*0.901);
    return mix(water,rubber,max(crest,smoothstep(0.217,0.351,x)));
}

vec3 shadeShell() {
    vec3 key = vec3(0.47251098,0.7942205834,0.3820301541);
    vec3 pigment = dye;
    vec3 p = eye+depth*ray;
    if (finish==7.0) {
        vec2 q = uvw.xy;
        float a = 18.0*length(q);
        float spiral = (q.x*cos(a)+q.y*sin(a))/max(0.07,length(q));
        pigment = mix(dye,vec3(0.99,0.81,0.68),smoothstep(-0.05,0.25,spiral));
    }
    if (finish==4.0 && uvw.z<0.0) {
        vec2 q = vec2(uvw.x+0.31*sign(p.x),uvw.y-0.16);
        q.y += sign(p.x)*0.117*q.x;
        float edge = length(q*vec2(1.23,1.64));
        pigment = mix(vec3(1.0,0.85,0.70),dye,smoothstep(0.96,1.01,edge));
        vec2 lens = (vec2(abs(q.x),q.y)-vec2(0.34,0.11))/vec2(0.245,0.267);
        if (length(lens)<1.0) {
            return eyes(lens,vec3(0.30,0.15,0.13))+vec3(0.16,0.092,0.055)*smoothstep(0.1,0.98,-lens.y);
        }
        if (length((q+vec2(0.0,0.28))*vec2(1.3,1.0))<0.14) { return vec3(0.50,0.11,0.09)-q.y*vec3(0.51,0.10,0.13); }
        pigment += vec3(1.0,0.57,0.18)*exp(-54.0*abs(edge-1.0));
    }
    vec3 c = plastic(pigment,n,key,1.291);
    if (finish==2.0) { c+=0.376*dye+vec3(0.187,0.097,0.071); }
    float rim = 1.0-clamp(-dot(n,ray),0.0,1.0);
    c*=0.613+0.387*smoothstep(-0.49,0.517,n.y);
    c+=glints(n,gloss*0.543)*(1.0-0.51*smoothstep(5.13,12.81,depth));
    float toward = max(0.0,dot(n,normalize(vec3(-p.x,1.0,1.1))));
    c += vec3(1.0,0.491,0.157)*dawn*(rim*rim*1.391+0.23)*toward;
    float low=max(0.0,-n.y);
    float low2=low*low;
    c += gloss*vec3(0.29,0.13,0.083)*low2*low2*low;
    if (finish==3.0) { c += vec3(0.96,0.38,0.027)*smoothstep(-0.45,0.67,-n.y); }
    return c*mix(0.55,1.0,smoothstep(0.0,0.10,p.y));
}

vec3 frame() {
    depth = 44.0;
    finish = -1.0;
    if (eye.y>0.0 && ray.y< -0.001) { depth = min(depth,-eye.y/ray.y); }
    canyon();
    vec3 col = daybreak(ray);
    if (finish>=0.0) { col = shadeShell(); }
    else if (depth<44.0) {
        vec3 p = vec3(eye.x-eye.y*(primary.x/primary.y),0.0,eye.z-eye.y*(primary.z/primary.y));
        col = mirrorStream(p);
    }
    float halo = length(ray-vec3(0.0299816568,0.0179889941,0.9993885612));
    float haze = smoothstep(4.0,21.0,depth);
    col = mix(col,daybreak(ray),0.23*haze+0.77*smoothstep(15.0,23.0,depth));
    col += vec3(0.88,0.57,0.23)*dawn*exp(-18.0*halo);
    return col;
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
    vec3 ahead = vec3(0.0,-0.0827155752,0.9965731953);
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,1.58,0.0)+shift*1.15;
    vec3 local = vec3(uv*viewTanHalfFov*2.0,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    primary = vec3(dir.x,0.0,0.0)+dir.y*up-dir.z*ahead;
    ray = normalize(primary);
    vec3 color = frame();
    vec3 excess = max(color-vec3(0.82),vec3(0.0));
    color = min(color,vec3(0.82))+excess*0.18/(excess+vec3(0.18));
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
