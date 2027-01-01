#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float bend;
uniform float archHeight;
uniform float bounce;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
vec3 eye;
vec3 ray;
float phase;
float depth;
vec3 normal;
float dye;
float occlusion;
vec3 ground;
float contact;
float crownCoverage;
float valley;
vec3 glint;

float hash(uint k) {
    k = (k^(k>>16u))*2246822519u;
    k = (k^(k>>13u))*3266489917u;
    return float(k>>8u)/16777216.0;
}

float cellValue(float id) {
    return hash(uint(int(floor(id*64.0+0.3))));
}

vec3 candy(float c) {
    if (c < 0.0) { return vec3(1.0,0.97,0.84); }
    if (c < 0.18) { return vec3(0.19,0.74,1.0); }
    if (c < 0.34) { return vec3(1.0,0.51,0.70); }
    if (c < 0.49) { return vec3(0.98,0.19,0.34); }
    if (c < 0.64) { return vec3(1.0,0.69,0.055); }
    if (c < 0.77) { return vec3(0.98,0.84,0.91); }
    if (c < 0.88) { return vec3(0.47,0.40,0.90); }
    return vec3(1.0,0.43,0.21);
}

float course(float z) {
    return bend * (0.35*sin(z*2.3+1.3)+0.12*sin(z*4.9+0.41)) * smoothstep(0.6,3.4,abs(z));
}

float widthAt(float z) {
    return 0.605 + 0.14*cos(z*2.1) + 0.009*abs(z) + 0.15*(1.0-smoothstep(2.95,4.15,abs(z)));
}

float hill(float x,float z) {
    float d = max(0.0,abs(x-course(z))-widthAt(z));
    return min(d*0.92, 0.46+abs(z)*0.104+0.37*sin(x*1.8+z*0.61));
}

void pearl(vec3 center,float radius,float tint,float shade) {
    vec3 dif = center-eye;
    float b = dot(dif,ray);
    vec3 v = ray*b - dif;
    float h = radius*radius-dot(v,v);
    if (h>0.0 && b>0.0 && b-radius<depth) {
        float d = b-sqrt(h);
        if (d>0.0 && d<depth) {
            depth = d;
            normal = (v-ray*sqrt(h))/radius;
            dye = tint;
            occlusion = shade;
        }
    }
}

// At a grazing angle the curved shell hides the cords behind it.
// Follow the distance to the nearest cord inside its bounded depth.
void archSide(vec3 center,float size,float seed) {
    float tube = size*0.083;
    float limit = tube*1.24;
    vec3 p = eye-center;
    float start = 0.0;
    float stopAt = depth;
    if (abs(ray.z)>0.00001) {
        float mid = -p.z/ray.z;
        float span = limit/abs(ray.z);
        start = max(0.0,mid-span);
        stopAt = min(depth,mid+span);
    } else if (abs(p.z)>limit) { return; }
    if (abs(ray.x)>0.00001) {
        float mid = -p.x/ray.x;
        float span = (size+limit)/abs(ray.x);
        start = max(start,mid-span);
        stopAt = min(stopAt,mid+span);
    }
    if (start>=stopAt) { return; }
    for (int i=0;i<20;i++) {
        vec3 v = p+ray*start;
        vec2 q = vec2(v.x,max(0.0,v.y));
        float r = max(length(q),0.00001);
        float index = clamp(floor((size-r)/(tube*1.95)),0.0,4.0);
        float delta = r-size+tube*(index*1.95+1.0);
        float d = length(vec2(delta,v.z))-limit;
        if (d<0.0008) {
            depth = start;
            normal = normalize(vec3(q*delta/r,v.z));
            dye = 3.0+fract(seed+0.179*index);
            valley = smoothstep(0.06,0.88,1.0-abs(delta)/tube);
            crownCoverage = 1.0;
            occlusion = 1.0;
            return;
        }
        start += d;
        if (start>=stopAt) { return; }
    }
}

// Sweeping a round cord around the crown and down each vertical leg
// keeps the color and lighting continuous at the spring line.
void arch(vec3 center,float size,float seed) {
    if (abs(ray.z)<0.37) { archSide(center,size,seed); return; }
    float t = (center.z-eye.z)/ray.z;
    if (t<0.0 || t>depth+size) { return; }
    vec2 offset = eye.xy + ray.xy*t - center.xy;
    if (offset.y>size || abs(offset.x)>size) { return; }
    vec2 q = vec2(offset.x,max(0.0,offset.y));
    float r = length(q);
    float tube = size*0.083;
    float index = floor((size-r)/(tube*1.95));
    if (index<0.0 || index>4.0 || r<0.001) { return; }
    vec2 dir = q/r;
    vec2 core = center.xy + dir*(size-tube*(index*1.95+1.0));
    core.y += min(0.0,offset.y);
    float previous = depth;
    pearl(vec3(core,center.z),tube*1.24,3.0+fract(seed+0.179*index),1.0);
    if (depth < previous) {
        float footprint = t*viewTanHalfFov*2.0/resolution.y;
        float edge = min(size-r,r-size+tube*9.75);
        crownCoverage = smoothstep(-0.18,0.94,edge/footprint);
        valley = smoothstep(0.06,0.88,1.0-abs(size-r-tube*(index*1.95+1.0))/tube);
    }
}

void stem(vec3 bottom,float lengthY,float r,float color) {
    float t = dot(bottom.xz-eye.xz,ray.xz)/max(0.00001,dot(ray.xz,ray.xz));
    vec3 core = bottom;
    core.y += clamp(eye.y+t*ray.y-bottom.y,0.0,lengthY);
    pearl(core,r,color,0.95);
}

// A softened drop spreads across the bank as it lands.
void pool(vec3 center,vec3 axes,float color) {
    vec3 v = ray/axes;
    vec3 q = (center-eye)/axes;
    float a = dot(v,v);
    float b = dot(v,q);
    float c = dot(q,q)-1.0;
    float disc = b*b-a*c;
    if (disc>0.0) {
        float t = (b-sqrt(disc))/a;
        if (t>0.0 && t<depth) {
            depth = t;
            normal = normalize((v*t-q)/axes);
            dye = color;
            occlusion = 0.91;
        }
    }
}

// Repeat the same procession in world space. The distance covered in
// one loop also sets the spacing, so every setting joins at the seam.
float reach() {
    return 2.9+5.7*travel;
}

void droplet(vec2 site,float size,float color,float ride) {
    if (size<0.0002) { return; }
    float wave = bounce*0.34*(1.0+sin(3.0*phase+5.0*site.y+17.0*color));
    pearl(vec3(site.x,(ride+wave)*size,site.y),size,color,1.0);
    if (abs(ground.z-site.y)>size*3.8) { return; }
    vec2 d = (ground.xz-site)/size;
    float ring = length(d);
    float shade = length(d-vec2(0.31,-0.18));
    contact = min(contact,0.49+0.51*smoothstep(0.71,1.90,shade));
    float shine = max(0.0,1.0-length(vec2(0.89,0.46)*d+vec2(0.0,0.70)));
    glint += (candy(color)-vec3(0.51))*shine*gloss;
    glint += vec3(1.0,0.68,0.45)*exp(-20.0*abs(ring-1.11))*gloss*(1.0-ride);
}

// Intersect the ray with the band of floating sweets, then visit only
// the rows crossed between the upper surface and the river bed.
void syrupFlow() {
    if (travel<=0.0) { return; }
    float lo = 0.0;
    float hi = depth;
    if (abs(ray.y)>0.00001) {
        float t0 = -eye.y/ray.y;
        float t1 = (0.62-eye.y)/ray.y;
        lo = max(lo,min(t0,t1));
        hi = min(hi,max(t0,t1));
    } else if (eye.y<0.0 || eye.y>0.62) { return; }
    if (hi<lo) { return; }
    vec2 a = eye.xz+ray.xz*lo;
    vec2 b = eye.xz+ray.xz*hi;
    if (min(a.x,b.x)>1.90 || max(a.x,b.x)< -1.90) { return; }
    float pitch = reach()/32.0;
    float advance = fract(time)*32.0;
    float strength = smoothstep(0.0,0.29,travel);
    float scale = strength*sqrt(pitch/0.19);
    float first = floor(max(-18.0,min(a.y,b.y)-0.54)/pitch+advance);
    float last = ceil(min(18.0,max(a.y,b.y)+0.54)/pitch+advance);
    for (int i=0;i<128;i++) {
        float row = first+float(i);
        if (row>last) { break; }
        float id = row-32.0*floor(row/32.0);
        float z = (row+0.56*cellValue(id+9.2)-advance)*pitch;
        float amount = scale*(1.0-smoothstep(13.0,17.5,abs(z)));
        if (amount<0.001) { continue; }
        float bendX = course(z);
        float halfWidth = widthAt(z);
        float lane = 1.54*(fract(id*0.40625+0.17)-0.5);
        float u = bendX+halfWidth*lane;
        float m = cellValue(id+0.63);
        float size = (0.043+0.083*m*m)*amount;
        float ride = 0.11+0.75*cellValue(id+7.1);
        droplet(vec2(u,z),size,cellValue(id+11.4),ride);
        float v = bendX+halfWidth*(0.86-1.72*cellValue(id+21.1));
        droplet(vec2(v,z+pitch*0.36),(0.018+0.035*cellValue(id+4.5))*amount,cellValue(id+13.3),0.75);
        // A pair of higher streams rolls just above the two lips.
        for (int j=0;j<2;j++) {
            float key = id+float(j)*13.01;
            float radius = (0.046+0.065*cellValue(key+3.14))*amount;
            float x = bendX+(float(j)*2.0-1.0)*(halfWidth+0.04+0.16*cellValue(key+5.1));
            float y = radius*(0.97+0.32*bounce*(1.0+sin(key+phase*2.0)))+0.92*(abs(x-bendX)-halfWidth);
            pearl(vec3(x,y,z),radius,cellValue(key+2.5),0.98);
        }
    }
}

void friendAt(vec3 site,float radius,float color,float id) {
    float lift = 0.19*bounce*(1.0-cos(phase*2.0+id));
    vec3 p = site+vec3(0.0,lift*radius,0.0);
    vec3 axis = p-eye;
    vec3 nearPoint = dot(axis,ray)*ray-axis;
    if (dot(nearPoint,nearPoint)>12.0*radius*radius) { return; }
    pearl(p,radius,color+2.0,1.0);
    if (id==0.0) {
        stem(p+vec3(0.075,0.30,-0.08),0.32,0.055,5.25);
        vec3 foot = site-vec3(0.0,0.49,0.0);
        pool(foot,vec3(0.41,0.18,0.40),0.72);
        pool(foot+vec3(0.21,-0.06,-0.19),vec3(0.22,0.15,0.24),0.72);
        pool(foot+vec3(-0.09,-0.19,-0.09),vec3(0.54,0.18,0.61),0.11);
        for (int i=0;i<4;i++) {
            float u = (float(i)-1.5)*0.54;
            float v = sqrt(1.0-u*u);
            float h = 0.99+cellValue(float(i)+4.3)*0.47;
            vec3 start = p+radius*vec3(0.85*u,-h,-0.81*v);
            stem(start,radius*(h-0.12),radius*0.168,color);
        }
        return;
    }
    for (int j=0;j<2;j++) {
        float s = float(j)*2.0-1.0;
        pearl(p+radius*vec3(s*0.50,0.80,-0.05),radius*0.31,color,0.98);
        pearl(p+radius*vec3(s*0.42,-0.75,-0.37),radius*0.34,color,0.83);
        pearl(p+radius*vec3(s*0.83,-0.26,-0.20),radius*0.32,color,0.93);
    }
}

void bankCell(float k,float rowZ,float z,float cell,float scale,float offset,vec2 p) {
    float seed = k*5.3125+cell*1.46875;
    float x = (cell+0.5-offset)*scale;
    float r = scale*(0.26+cellValue(seed)*0.216)/clamp(0.87*sqrt(1.0+x*x/(rowZ*rowZ)),1.0,1.19);
    float h = hill(x,z);
    float roll = smoothstep(3.65,6.0,abs(x))*(1.0-smoothstep(8.0,12.4,rowZ));
    h *= 1.0-0.75*roll;
    r *= 1.0-0.25*roll;
    if (h>0.0 && z<4.61 && x<0.0) { h *= smoothstep(0.0,0.75,length(vec2(x+1.09,z-4.15))); }
    if (h>r*0.03 || rowZ>16.0) {
        float y = h+(cellValue(seed+4.1)-0.42)*scale*(1.0-0.7*roll);
        if (p.y>y+r && p.y>h+0.74*scale && abs(ray.z)>0.54) { return; }
        float dz = scale*0.63*(cellValue(seed+6.2)-0.5)*smoothstep(2.70,4.90,abs(x));
        pearl(vec3(x,y,z+dz),r,cellValue(seed+2.31),0.97);
        pearl(vec3(x,y-r*1.68,z-dz*0.42),r*0.90,cellValue(seed+5.84),0.62);
        // Grazing rays cross several cells. Anchor each sprinkle to its own cell.
        if (abs(y-p.y)<scale*1.8 && scale>0.23 && abs(ray.z)>0.01) {
            float u = floor((abs(ray.z)>0.54 ? p.x-0.12*ray.x*scale/ray.z : x)*3.0/scale);
            float cx = (u+0.5)*scale/3.0;
            float cy = h+(cellValue(seed+u)-0.39)*scale*(1.0-0.68*roll);
            pearl(vec3(cx,cy,z-scale*0.12),scale*0.13,cellValue(seed+u+5.33),0.93);
        }
    } else if ((p.y<0.69*scale || abs(ray.z)<0.54) && cellValue(seed+1.73)>0.72) {
        float radius = r*mix(0.47,0.13,smoothstep(0.0,0.29,travel));
        float lift = radius*0.55*bounce*(1.0+sin(phase*2.0+seed));
        float pigment = cellValue(seed+4.0);
        pearl(vec3(x,radius*0.84+lift,z),radius,pigment,1.0);
        if (abs(ground.z-z)>radius*4.0) { return; }
        vec2 feet = (ground.xz-vec2(x,z))/radius;
        float shadow = max(0.0,1.0-length(0.55*feet-vec2(0.62,-0.24)));
        contact = min(contact,1.0-0.45*shadow);
        float shine = max(0.0,1.0-length(vec2(0.92,0.47)*feet+vec2(0.0,0.78)));
        glint += (candy(pigment)-vec3(0.64))*shine*gloss;
    }
}

// The two reaches join behind the opening shot. Each follows its own
// spacing outward from the join, with independent bead placement.
void banks(float along) {
    float eyeZ = 2.035+along*(eye.z-2.035);
    float stepZ = along*ray.z;
    // On the return reach, reject rays above the entire bank envelope.
    if (stepZ < -0.001 && eye.y + min(ray.y,0.0)*min(depth,max(0.0,eyeZ-1.1)/(-stepZ)) > 1.04 + 0.167*eyeZ) { return; }
    if (stepZ<=0.0 && eyeZ<1.8) { return; }
    if (stepZ>=0.0 && eyeZ>28.4) { return; }
    float zEnd = eyeZ+depth*stepZ;
    float startZ = max(2.07,min(eyeZ,zEnd)-0.95);
    if (stepZ>0.0) {
        float above = eye.y-1.04-0.167*eyeZ;
        float middle = eye.y-abs(eye.x)-0.35-0.11*eyeZ;
        float enter = max(above/max(0.00001,0.167*stepZ-ray.y),middle/max(0.00001,0.11*stepZ+abs(ray.x)-ray.y));
        startZ = max(startZ,eyeZ+max(enter,0.0)*stepZ);
        if (enter>depth+1.2 || startZ>27.4) { return; }
    }
    float q = 0.069/0.0052;
    float row = sqrt(q*q+max(startZ-2.07,0.0)/0.0026)-q;
    int first = int(max(row-1.0,0.0));
    float invZ = 1.0/max(0.00001,abs(stepZ));
    if (stepZ<0.0) { invZ = -invZ; }
    for (int i=first;i<87;i++) {
        float k = float(i);
        float rowZ = 2.07+k*(0.069+0.0026*k);
        if (rowZ>max(eyeZ,eyeZ+depth*stepZ)+0.95) { break; }
        float z = 2.035+along*(rowZ-2.035);
        float t = (rowZ-eyeZ)*invZ;
        float id = k+97.0*(1.0-along);
        float m = cellValue(id+0.9);
        float scale = (0.081+rowZ*0.025)*(0.5+2.23*m*m);
        float offset = cellValue(id+7.1);
        vec2 p = eye.xy+t*ray.xy;
        if (abs(stepZ)>0.54) {
            if (t<=0.0 || t>depth+1.2 || p.y>rowZ*0.167+1.04 || p.y < -0.55) { continue; }
            float cell = floor(p.x/scale+offset);
            bankCell(id,rowZ,z,cell,scale,offset,p);
        } else {
            // A grazing ray can cross multiple cells in the thickness of
            // a row. Intersect the whole slab so the sides stay round.
            float halfSpan = scale*0.78*abs(invZ);
            float lo = max(0.0,t-halfSpan);
            float hi = min(depth,t+halfSpan);
            if (hi<lo || min(eye.y+ray.y*lo,eye.y+ray.y*hi)>rowZ*0.167+1.04) { continue; }
            float nearCell = floor((eye.x+lo*ray.x)/scale+offset);
            float farCell = floor((eye.x+hi*ray.x)/scale+offset);
            int steps = int(min(64.0,abs(farCell-nearCell)+1.0));
            for (int j=0;j<steps;j++) {
                float cell = nearCell+float(j)*sign(ray.x);
                bankCell(id,rowZ,z,cell,scale,offset,p);
            }
        }
    }
}


// A rolling, glazed base joins the candy piles below the loose beads.
float glazeHeight(vec2 p) {
    float x = abs(p.x);
    float row = abs(p.y-2.035)+2.035;
    float rise = smoothstep(3.65,6.0,x)*(1.0-smoothstep(8.0,12.4,row));
    float h = hill(p.x,p.y)*(1.0-0.75*rise);
    float swirl = sin(6.1*p.x+2.63*p.y+sin(p.y*2.8))+0.45*sin(7.8*p.y-5.4*p.x);
    return (0.86*h+0.041*swirl-0.064)*smoothstep(0.95,1.75,x);
}

void glaze() {
    vec3 tip = eye+depth*ray;
    if (max(abs(tip.x),abs(eye.x))<0.95) { return; }
    float high = 0.718+0.09*abs(eye.z);
    float rate = 0.09*abs(ray.z)-ray.y;
    if (eye.y>high && rate<=0.0) { return; }
    float t = max(0.0,(eye.y-high)/max(0.00001,rate));
    float stepSize = 0.85/max(0.001,1.33*abs(ray.x)+1.86*abs(ray.z)-ray.y);
    for (int i=0;i<44;i++) {
        if (t>=depth) { break; }
        vec3 p = eye+t*ray;
        float h = glazeHeight(p.xz);
        float gap = p.y-h;
        if (gap<0.0035 && h>0.002) {
            vec2 e = vec2(0.007,0.0);
            float dx = glazeHeight(p.xz+e.xy)-glazeHeight(p.xz-e.xy);
            float dz = glazeHeight(p.xz+e.yx)-glazeHeight(p.xz-e.yx);
            normal = normalize(vec3(-dx,0.014,-dz));
            depth = t;
            dye = 6.0;
            occlusion = 0.84;
            break;
        }
        t += max(0.018,gap*stepSize);
    }
}

void scene() {
    arch(vec3(-4.56,3.56*archHeight,19.0),2.0,0.65);
    arch(vec3(0.96,3.13*archHeight,21.0),1.86,0.09);
    arch(vec3(-1.85,2.97*archHeight,16.0),0.69,0.02);
    arch(vec3(-3.18,1.25*archHeight,10.0),1.35,0.79);
    arch(vec3(2.05,1.52*archHeight,12.1),0.54,0.27);
    arch(vec3(1.53,1.14*archHeight,6.17),0.375,0.54);
    arch(vec3(-1.01,0.66*archHeight,7.21),0.375,0.82);
    arch(vec3(-1.67,1.15*archHeight,5.42),0.62,0.12);
    arch(vec3(3.64,1.98*archHeight,13.55),1.22,0.30);
    arch(vec3(-1.14,1.42*archHeight,17.3),1.29,0.03);
    arch(vec3(0.86,1.29*archHeight,17.5),0.96,0.23);
    pearl(vec3(1.54,4.67+0.14*bounce*sin(phase),16.2),0.17,0.56,1.0);
    arch(vec3(-4.83,2.00*archHeight,8.91),1.13,0.61);
    arch(vec3(-6.83,3.51*archHeight,10.92),1.54,0.23);
    arch(vec3(-2.25,1.33*archHeight,4.17),0.67,0.32);
    arch(vec3(3.15,1.92*archHeight,7.03),0.36,0.16);
    arch(vec3(5.33,2.24*archHeight,8.71),0.92,0.74);
    arch(vec3(8.95,3.38*archHeight,15.13),1.61,0.10);
    arch(vec3(2.23,1.17*archHeight,3.93),0.56,0.62);
    pool(vec3(1.04,0.13,3.81),vec3(0.40,0.18,0.37),0.39);
    pearl(vec3(0.96,0.51,4.32),0.32,4.12,1.0);
    friendAt(vec3(-1.09,0.84,4.31),0.39,0.07,0.0);
    friendAt(vec3(1.18,0.78,5.81),0.25,0.70,2.0);
    friendAt(vec3(1.05,0.51,3.81),0.20,0.56,1.5);
    friendAt(vec3(-1.56,1.35,7.84),0.30,0.24,2.2);
    friendAt(vec3(-1.03,1.18,11.21),0.23,0.21,3.5);
    syrupFlow();
    banks(1.0);
    banks(-1.0);
    glaze();
}

vec3 sky(vec3 d) {
    vec3 color = mix(vec3(1.0,0.83,0.87),vec3(0.185,0.525,0.78),smoothstep(-0.054,0.381,d.y+0.26*d.x));
    float glow = length(d-vec3(-0.19,0.065,0.98));
    color += vec3(0.27,0.16,0.07)*exp(-8.0*glow);
    vec3 solar = normalize(vec3(0.358,0.025,1.0));
    float sun = length(d-solar);
    color += vec3(0.42,0.16,0.11)*exp(-31.0*abs(sun-0.208));
    if (sun>0.207) { return color; }
    vec3 transverse = (d*dot(d,solar)-solar)/0.206;
    vec3 n = transverse-d*sqrt(max(0.0,1.0-dot(transverse,transverse)));
    float light = dot(n,normalize(vec3(-0.77,0.54,-0.10)));
    vec3 disc = mix(vec3(1.03,0.31,0.22),vec3(1.40,0.89,0.34),smoothstep(-0.04,0.71,light));
    disc += vec3(0.19,0.23,0.40)*pow(max(0.0,light),3.0);
    return mix(color,disc,1.0-smoothstep(0.205,0.207,sun));
}

vec3 syrup(vec3 p) {
    float x = abs(p.x-course(p.z))/widthAt(p.z);
    vec3 color = mix(vec3(0.47,0.41,0.91),vec3(1.0,0.25,0.41),smoothstep(2.78,3.52,p.z+0.51*p.x));
    color = mix(color,vec3(1.0,0.69,0.19),smoothstep(3.21,4.07,p.z+0.26*p.x));
    color = mix(color,vec3(0.98,0.35,0.52),smoothstep(4.45,6.25,p.z));
    float flow = phase+TAU*p.z/reach();
    float strength = smoothstep(0.0,0.29,travel);
    float curl = 0.67*sin(x*3.6+flow*2.0)+x*x*2.1;
    float ripple = sin(p.z*31.0+sin(p.x*18.0))*sin(p.z*14.2);
    ripple += strength*0.92*sin(flow*18.0+curl+sin(p.x*24.0));
    color = mix(color,vec3(0.26,0.58,0.95)+vec3(0.35,0.19,0.18)*(sin(p.x*15.0+ripple*0.43)+ripple)*0.49,smoothstep(5.01,7.92,p.z));
    // A broad ribbon of pigment, thin wakes and reflected light travel
    // downstream together, while the banks keep their authored shape.
    float ribbon = 0.5+0.5*sin(2.0*flow+curl);
    vec3 paint = mix(vec3(0.95,0.21,0.52),vec3(1.0,0.75,0.21),ribbon);
    color = mix(color,paint,strength*0.43*(1.0-smoothstep(4.8,7.5,p.z)));
    float shine = 0.5+0.5*cos(7.0*flow+curl*2.0+sin(x*6.8));
    color += strength*gloss*vec3(0.25,0.20,0.15)*pow(shine,16.0);
    color = mix(color,vec3(0.33,0.57,0.92),smoothstep(0.82,0.997,x));
    color += vec3(0.5,0.37,0.35)*exp(-90.0*abs(x-0.991));
    color = mix(color,vec3(0.80,0.24,0.43),smoothstep(1.05,1.09,x));
    float lightBand = 0.72+0.28*smoothstep(-0.12,0.32,p.x);
    color += vec3(0.26,0.20,0.06)*gloss*lightBand*exp(-4.0*abs(p.z-4.04));
    return (color+glint)*contact*(1.0-0.48*smoothstep(0.99,1.42,x));
}

vec3 sweet(vec3 p) {
    vec3 n = normal;
    vec3 refl = reflect(ray,n);
    vec3 key = normalize(vec3(-0.77,0.60,0.26));
    float diffuse = dot(n,key);
    float edge = pow(1.0-clamp(dot(n,-ray),0.0,1.0),3.0);
    vec3 base = candy(fract(dye));
    if (dye>=4.0 && dye<5.0) {
        base = mix(vec3(1.0,0.20,0.36),vec3(1.0,0.97,0.90),smoothstep(-0.09,-0.06,n.y+0.46*n.x));
    }
    if (dye>=6.0) {
        float swirls = sin(3.7*p.x+2.2*p.z+1.7*sin(p.x*3.1-p.z*1.32)+p.y*5.5);
        base = mix(vec3(0.42,0.39,0.84),vec3(1.0,0.43,0.56),0.5+0.5*swirls);
        base += vec3(0.22,0.12,0.09)*exp(-19.0*abs(swirls-0.61));
    }
    if (dye>=5.0 && dye<6.0) { base = vec3(1.0,0.78,0.73); }
    if (dye>1.5 && dye<3.0) {
        vec2 q = vec2(abs(n.x+0.26*n.z*sign(-p.x)),n.y+0.23*n.z);
        float ear = length(q-vec2(0.57,-0.24));
        base = mix(base,vec3(1.0,0.30,0.58),1.0-smoothstep(0.09,0.21,ear));
        float face = length(q-vec2(0.36,0.07));
        float hood = smoothstep(0.49,0.69,q.y+0.04*sin(14.0*q.x));
        if (dye>2.31) {
            base = mix(base,vec3(0.86,0.13,0.32),hood);
            base += vec3(0.25,0.21,0.10)*smoothstep(0.61,0.72,q.y)*smoothstep(0.49,0.84,cos(23.0*q.x));
        }
        float mouth = length(vec2(q.x-0.076,q.y+0.14));
        float ink = min(face-0.123,max(0.15+q.y,abs(mouth-0.079)-0.018));
        if (ink<0.0 && n.z<0.0) {
            base = vec3(0.14,0.02,0.16);
            if (q.y>0.15-0.31*q.x && face<0.123) { base += vec3(0.064,0.031,0.10); }
            if (length(q-vec2(0.329,0.107))<0.046 || length(q-vec2(0.397,0.066))<0.016) { base = vec3(1.0); }
        }
    }
    vec3 lit = base*(vec3(0.64,0.44,0.62)+vec3(0.61,0.73,0.58)*smoothstep(-0.43,0.85,diffuse));
    lit += vec3(0.39,0.23,0.12)*smoothstep(0.2,1.0,diffuse);
    lit += vec3(0.17,0.014,0.08)*max(0.0,-n.y);
    float archFactor = 1.0;
    if (dye>=3.0 && dye<4.0) {
        archFactor = 0.42+0.52*valley;
        lit *= 0.93+0.17*valley;
        lit += vec3(0.25,0.21,0.19)*max(0.0,-n.x)*valley;
    }
    float sideLight = smoothstep(-0.25,0.36,ray.x);
    lit *= mix(vec3(0.88,0.81,0.87),vec3(1.05,1.00,0.95),sideLight);
    lit += vec3(0.32,0.19,0.06)*pow(max(0.0,dot(n,key)),4.0);
    lit += gloss*edge*archFactor*(vec3(0.90,0.48,0.50)*max(0.0,diffuse)+vec3(0.11,0.31,0.43));
    lit += gloss*archFactor*vec3(1.0,0.94,0.85)*pow(max(0.0,dot(refl,normalize(vec3(-0.49,0.78,-0.43)))),37.0);
    lit += gloss*archFactor*vec3(0.57,0.73,0.96)*pow(max(0.0,dot(refl,normalize(vec3(0.92,0.35,0.11)))),61.0);
    lit += gloss*archFactor*vec3(0.18,0.15,0.17)*smoothstep(0.69,0.85,refl.y);
    if (dye>=5.0 && dye<6.0) { lit += vec3(0.44,0.29,0.18); }
    float sweep = 0.5+0.5*sin(2.0*(phase+TAU*p.z/reach())+0.9*p.x);
    float reflected = gloss*smoothstep(0.0,0.29,travel)*sweep*sweep;
    lit += reflected*vec3(0.18,0.105,0.075)*(0.48+max(0.0,n.y));
    float distanceToFeet = length((p.xz-vec2(-1.09,4.31))*vec2(1.0,0.86));
    float under = 1.0-smoothstep(0.33,0.51,p.y);
    lit *= 1.0-0.55*under*(1.0-smoothstep(0.18,0.55,distanceToFeet));
    vec2 gems = n.xy*8.5+vec2(7.1*n.z,3.81*fract(dye));
    vec2 beadXY = fract(gems)-vec2(0.5);
    float fleck = length(beadXY*vec2(1.0,1.24));
    float motif = fract(dot(floor(gems),vec2(0.372,0.712)));
    if (dye<1.5) {
        float pearls = (1.0-smoothstep(0.084,0.15,fleck))*smoothstep(0.77,0.91,motif);
        lit = mix(lit,vec3(1.0,0.74,0.51),0.83*pearls);
        float filling = 1.0-smoothstep(0.035,0.063,abs(n.y-0.33*n.x+0.07*sin(n.x*19.0)));
        lit = mix(lit,base*0.45+vec3(0.61,0.43,0.48),filling*smoothstep(0.46,0.79,fract(dye)));
    }
    if (dye>=3.0 && dye<4.0) {
        float arc = sin(n.z*21.7+2.0*n.x+0.9*n.y);
        lit += vec3(0.12,0.11,0.16)*valley*smoothstep(0.87,0.98,arc);
        lit *= 0.76+0.21*valley;
    }
    if (dye>1.5 && dye<3.0 && n.z<0.0) {
        vec2 muzzle = vec2(abs(n.x+0.26*n.z*sign(-p.x)),n.y+0.23*n.z);
        float cheek = length((muzzle-vec2(0.48,-0.16))*vec2(1.0,1.63));
        lit = mix(lit,vec3(0.97,0.14,0.36),0.48*(1.0-smoothstep(0.04,0.20,cheek)));
        float pupil = length(muzzle-vec2(0.39,0.024));
        lit += vec3(0.42,0.63,0.81)*(1.0-smoothstep(0.012,0.028,pupil));
    }
    lit += gloss*vec3(0.64,0.71,0.91)*smoothstep(0.95,0.991,dot(refl,normalize(vec3(-0.64,0.29,-0.64))));
    return lit*occlusion*(0.65+0.35*smoothstep(0.0,0.075,p.y));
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
    phase = TAU*fract(time);
    vec2 uv = (gl_FragCoord.xy-0.5*resolution)/resolution.y;
    vec3 offset = -viewMatrix[3].xyz;
    vec3 rig = vec3(dot(viewMatrix[0].xyz,offset),dot(viewMatrix[1].xyz,offset),dot(viewMatrix[2].xyz,offset));
    vec3 ahead = normalize(vec3(0.0,-0.18,1.0));
    vec3 up = vec3(0.0,ahead.z,-ahead.y);
    vec3 shift = vec3(rig.x,0.0,0.0)+rig.y*up+(5.0-rig.z)*ahead;
    eye = vec3(0.0,2.4,0.0)+shift*1.38;
    vec2 lens = uv*viewTanHalfFov*2.0;
    vec3 local = vec3(lens,-1.0);
    vec3 dir = vec3(dot(viewMatrix[0].xyz,local),dot(viewMatrix[1].xyz,local),dot(viewMatrix[2].xyz,local));
    // Round the forward term separately so the camera rotation contracts consistently.
    vec3 bound = vec3(resolution.x*1e20);
    vec3 forward = clamp(dir.z*ahead,-bound,bound);
    ray = normalize(vec3(dir.x,0.0,0.0)+dir.y*up-forward);
    depth = 120.0;
    if (ray.y < -0.00001 && eye.y>0.0) { depth = min(depth,-eye.y/ray.y); }
    ground = eye+ray*depth;
    contact = 1.0;
    glint = vec3(0.0);
    dye = -1.0;
    scene();
    vec3 p = eye+ray*depth;
    vec3 color = sky(ray);
    if (depth<119.0) {
        if (dye<0.0) { color = syrup(p); }
        else { color = sweet(p); }
        color = mix(color,vec3(1.0,0.77,0.72),smoothstep(3.0,35.0,depth)*0.64);
    }
    if (dye>=3.0 && dye<4.0 && p.y>2.35) {
        color = mix(sky(ray),color,crownCoverage);
    }
    float kicker = length(ray-normalize(vec3(-0.24,0.15,1.0)));
    color += vec3(0.33,0.21,0.08)*exp(-9.4*kicker);
    vec3 cap = vec3(0.89,0.84,0.85);
    vec3 light = max(color-cap,vec3(0.0));
    vec3 room = vec3(1.0)-cap;
    color = min(color,cap)+light*room/(light+room);
    fragColor = nmCompositeAlpha(vec4(color,1.0));
}
