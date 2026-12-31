#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float pupilSize;
uniform float striping;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;

struct Hit {
    float dist;
    vec3 normal;
    float pigment;
    float surface;
    float along;
};

float seed(vec2 cell) {
    uint a = uint(int(cell.x+8192.0))*374761393u + uint(int(cell.y+8192.0))*668265263u;
    a = (a ^ (a >> 13u))*1274126177u;
    return float((a ^ (a >> 16u)) & 65535u)/65536.0;
}

Hit fruit(Hit h, vec3 eye, vec3 ray, vec3 c, float radius, float dye, float layer) {
    vec3 v = c-eye;
    float t = dot(v,ray);
    vec3 p = v-ray*t;
    float k = radius*radius-dot(p,p);
    if (k>0.0) {
        float d = t-sqrt(k);
        if (d>0.01 && d<h.dist) { return Hit(d,(ray*d-v)/radius,dye,layer,0.0); }
    }
    return h;
}

// A cylindrical section with a rounded end. The distance along the center
// line lets the lacquer continue from one section to the next.
Hit tube(Hit h, vec3 eye, vec3 ray, vec3 a, vec3 b, float radius, float dye, float layer, float u) {
    vec3 v = a-eye;
    vec3 axis = normalize(b-a);
    vec3 r = ray-axis*dot(ray,axis);
    vec3 d = v-axis*dot(v,axis);
    float inv = 1.0/max(0.000001,dot(r,r));
    float at = dot(r,d)*inv;
    vec3 side = d-r*at;
    float k = radius*radius-dot(side,side);
    if (k<=0.0) { return h; }
    float t = at-sqrt(k*inv);
    if (t>=h.dist) { return h; }
    float axial = dot(t*ray-v,axis);
    if (t>0.01 && axial>=0.0 && axial<=length(b-a)) {
        return Hit(t,(r*t-d)/radius,dye,layer,u+axial);
    }
    Hit tip = fruit(h,eye,ray,b,radius,dye,layer);
    if (tip.dist<h.dist) { tip.along = u+length(b-a); }
    return tip;
}

Hit arc(Hit h, vec3 eye, vec3 ray, vec3 a, vec3 control, vec3 b, float radius, float dye, float layer) {
    vec3 ac = 0.5*(a+control);
    vec3 bc = 0.5*(b+control);
    vec3 lo = min(min(a,b),min(ac,bc))-vec3(radius);
    vec3 hi = max(max(a,b),max(ac,bc))+vec3(radius);
    vec3 invRay = vec3(1.0)/(max(abs(ray),vec3(0.0000001))*(step(vec3(0.0),ray)*2.0-vec3(1.0)));
    vec3 l = (lo-eye)*invRay;
    vec3 delHi = (hi-eye)*invRay;
    vec3 start = min(l,delHi);
    vec3 finish = max(l,delHi);
    if (min(min(finish.x,finish.y),min(finish.z,h.dist)) < max(0.0,max(start.z,max(start.x,start.y)))) { return h; }
    Hit result = fruit(h,eye,ray,a,radius,dye,layer);
    vec3 last = a;
    float u = 0.0;
    float at = -1.0;
    for (int i=1; i<=8; i++) {
        float f = float(i)/8.0;
        vec3 p = mix(mix(a,control,f),mix(control,b,f),f);
        float size = length(p-last);
        Hit next = tube(result,eye,ray,last,p,radius,dye,layer,u);
        if (next.dist<result.dist) {
            at = f-0.125*(1.0-clamp((next.along-u)/size,0.0,1.0));
            result = next;
        }
        u += size;
        last = p;
    }
    // Slide the contact onto the true curve, so that no joint shows. The
    // rounded caps at both ends are exact already.
    if (at<=0.0 || at>=1.0) { return result; }
    vec3 slope = 2.0*(control-a);
    vec3 turn = a-2.0*control+b;
    for (int i=0; i<2; i++) {
        vec3 tangent = slope+2.0*at*turn;
        float speed = length(tangent);
        vec3 axis = tangent/speed;
        vec3 v = a+at*(slope+at*turn)-eye;
        vec3 r = ray-axis*dot(ray,axis);
        vec3 d = v-axis*dot(v,axis);
        float inv = 1.0/max(0.000001,dot(r,r));
        float along = dot(r,d)*inv;
        vec3 side = d-r*along;
        float t = along-sqrt(max(0.0,radius*radius-dot(side,side))*inv);
        float moved = at+dot(t*ray-v,axis)/speed;
        if (moved<=0.0 || moved>=1.0) { return result; }
        at = moved;
        result.normal = normalize(r*t-d);
        if (t>0.01 && t<h.dist) { result.dist = t; }
    }
    return result;
}

vec3 iris(vec3 n, float color, float size) {
    vec2 q = (n.xy - vec2(0.16,-0.09))/size;
    float rho = length(q);
    float az = atan(q.y,q.x);
    vec3 glass = mix(vec3(0.01,0.45,0.72),vec3(0.99,0.23,0.045),color);
    float filament = 0.71+0.28*sin(73.0*az+3.1*sin(14.0*az)+rho*3.7);
    vec3 ring = glass*filament*(1.0-smoothstep(0.48,0.68,rho));
    ring += vec3(0.07,0.12,0.03)*sin(6.0*rho);
    vec3 pupil = mix(vec3(0.008,0.018,0.064),ring,smoothstep(0.257,0.293,rho));
    return mix(pupil,vec3(0.98,0.921,0.83),smoothstep(0.65,0.72,rho));
}

vec3 pigments(float kind) {
    float f = fract(kind);
    if (f<0.12) { return vec3(0.08,0.26,0.65); }
    if (f<0.24) { return vec3(0.07,0.68,0.67); }
    if (f<0.33) { return vec3(0.96,0.26,0.055); }
    if (f<0.45) { return vec3(0.88,0.12,0.41); }
    if (f<0.53) { return vec3(0.53,0.14,0.71); }
    if (f<0.62) { return vec3(0.98,0.46,0.62); }
    if (f<0.72) { return vec3(0.951,0.71,0.45); }
    if (f<0.79) { return vec3(0.81,0.85,0.89); }
    if (f<0.91) { return vec3(1.0,0.57,0.04); }
    return vec3(0.13,0.51,0.04);
}

// The camera tracks along a repeating thicket. Bound the ray by its
// depth and height before looking up the spans it crosses horizontally.
const float TRACK = 3.84;

vec2 sections(vec3 eye, vec3 ray, float limit, vec3 lo, vec3 hi) {
    vec2 inv = vec2(1.0)/(max(abs(ray.yz),vec2(0.0000001))*(step(vec2(0.0),ray.yz)*2.0-vec2(1.0)));
    vec2 l = (lo.yz-eye.yz)*inv;
    vec2 u = (hi.yz-eye.yz)*inv;
    vec2 enter = min(l,u);
    vec2 leave = max(l,u);
    float begin = max(0.0,max(enter.x,enter.y));
    float endAt = min(limit,min(leave.x,leave.y));
    if (endAt<begin) { return vec2(1.0,0.0); }
    float a = eye.x+begin*ray.x;
    float b = eye.x+endAt*ray.x;
    return vec2(ceil((min(a,b)-hi.x)/TRACK),floor((max(a,b)-lo.x)/TRACK));
}

bool clusterVisible(Hit h, vec3 eye, vec3 ray, vec3 center, float radius) {
    vec3 delta = center-eye;
    vec3 closest = delta-ray*clamp(dot(delta,ray),0.0,h.dist);
    return dot(closest,closest)<radius*radius;
}

// Coral banks with lattice cells at several depths, each bearing curved
// stalks, ribbed buds, glass pupils and smaller spores around the root.
Hit bed(Hit h, vec3 eye, vec3 ray, vec2 cell, float gap, float depth, float column) {
    vec3 root = vec3(cell*gap,-depth);
    vec3 v = root-eye;
    float lateral = abs(v.x*ray.z-v.z*ray.x);
    if (lateral>1.017*gap*length(ray.xz)) { return h; }
    float lift = v.y*ray.z-v.z*ray.y;
    if (min(lift,lift+1.28*gap*ray.z)>gap*0.83 || max(lift,lift+1.28*gap*ray.z)< -0.83*gap) { return h; }
    vec2 idx = vec2(column+floor(depth*13.0),cell.y);
    float a = seed(idx);
    float b = seed(idx+vec2(11.0,9.0));
    float c = seed(idx+vec2(73.0,43.0));
    root += vec3(0.37*(b-0.5),0.33*(c-0.5),0.25*(a-0.5))*gap;
    float width = 0.072+0.173*a;
    float reach = 0.24+0.69*b;
    float curve = 0.386*(2.0*c-1.0);
    vec3 stem = root+vec3(curve*0.21,reach,0.187)*gap;
    vec3 lip = stem+vec3(curve,0.085+0.12*a,0.318)*gap;
    float r = width*gap;
    Hit best = h;
    if (clusterVisible(h,eye,ray,root+vec3(0.0,0.5*reach,0.26)*gap,1.13*gap)) {
        best = tube(best,eye,ray,root,stem,0.77*r,b,1.0,0.0);
        best = tube(best,eye,ray,stem,lip,0.77*r,b,1.0,reach);
        best = fruit(best,eye,ray,lip,r,b,3.0);
        if (a>0.61 && c<0.66) {
            best = fruit(best,eye,ray,lip+vec3(0.01,0.04,r*0.71),0.78*r,c,2.0);
        }
    }
    if (!clusterVisible(best,eye,ray,root,0.706*gap)) { return best; }
    best = fruit(best,eye,ray,root,(0.458+0.157*c)*gap,c,4.0);
    best = fruit(best,eye,ray,root+vec3(-0.239,0.07,0.363)*gap,(0.067+0.149*b)*gap,a,3.0);
    best = fruit(best,eye,ray,root+vec3(0.23,0.23,0.358)*gap,(0.083+0.149*c)*gap,b+0.81,0.0);
    if (b>0.49) {
        vec3 core = root+gap*vec3(-0.022,-0.052,0.337);
        vec3 feeler = core+gap*vec3(0.171,-0.302,0.092);
        best = tube(best,eye,ray,core,feeler,0.111*gap,c,1.0,0.0);
        best = fruit(best,eye,ray,feeler,0.155*gap,a+0.14,3.0);
    }
    best = fruit(best,eye,ray,root+vec3(0.312,0.045,0.416)*gap,0.082*gap,b,0.0);
    best = fruit(best,eye,ray,root+vec3(0.125,0.005,0.445)*gap,0.107*gap,a,3.0);
    best = fruit(best,eye,ray,root+vec3(-0.25,0.326,0.31)*gap,0.124*gap,a+0.27,0.0);
    best = fruit(best,eye,ray,root+vec3(-0.052,0.155,0.46)*gap,0.082*gap,b,0.0);
    best = fruit(best,eye,ray,root+vec3(0.162,-0.163,0.422)*gap,0.074*gap,c+0.2,0.0);
    return best;
}

Hit wall(Hit h, vec3 eye, vec3 ray, float gap, float depth, float ceiling) {
    if (abs(ray.z)<0.001) { return h; }
    float d = (-depth-eye.z)/ray.z;
    if (d<0.0 || d>h.dist+gap/abs(ray.z)) { return h; }
    vec2 atWall = (eye.xy+d*ray.xy)/gap;
    vec2 row = floor(atWall+vec2(0.5,0.22));
    float span = floor(TRACK/gap+0.5);
    Hit best = h;
    for (int j=-1; j<=1; j++) {
        for (int i=-1; i<=1; i++) {
            vec2 tile = row+vec2(float(i),float(j));
            float column = tile.x-span*floor(tile.x/span+0.5);
            float crest = ceiling-0.39*sin(TAU*column/span)+0.39*sin(TAU*column*2.0/span);
            if (tile.y*gap>crest) { continue; }
            best = bed(best,eye,ray,tile,gap,depth,column);
        }
    }
    return best;
}

Hit orchard(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(40.0,vec3(0.0),0.0,0.0,0.0);
    // Low lacquered reeds are set among the glass eggs.
    vec2 banks = sections(eye,ray,h.dist,vec3(-2.118,-2.47,-6.147),vec3(2.59,0.176,-4.944));
    for (int k=0; k<12; k++) {
        float lane = banks.x+float(k);
        if (lane>banks.y) { break; }
        vec3 local = eye-vec3(lane*TRACK,0.0,0.0);
        for (int j=0; j<17; j++) {
            float id = float(j);
            float u = seed(vec2(3.0,id));
            float v = seed(vec2(id,71.0));
            float w = seed(vec2(11.0,id));
            float x = 0.227*id-1.61;
            vec3 root = vec3(x,-2.158+0.371*u,-5.937+0.583*v);
            float hgt = 0.683+0.952*w;
            vec3 high = root+vec3(0.24*u,hgt-0.21,0.038);
            vec3 end = high+vec3(-0.327+0.517*v,0.19+0.117*u,0.147);
            if (abs((x-local.x)*ray.z-(root.z-local.z)*ray.x)>0.66) { continue; }
            if (!clusterVisible(h,local,ray,root+vec3(0.09,hgt*0.5,0.086),hgt*0.5+0.287)) { continue; }
            float radius = 0.028+0.089*v;
            h = tube(h,local,ray,root,high,radius,u,1.0,0.0);
            h = tube(h,local,ray,high,end,0.76*radius,u,1.0,hgt);
            h = fruit(h,local,ray,end,radius*1.31,w,0.0);
            h = fruit(h,local,ray,end+radius*vec3(-0.51,0.643,0.783),radius*0.632,v,3.0);
            h = fruit(h,local,ray,high+vec3(-0.042,0.006,radius),radius*0.727,u+0.471,0.0);
        }
    }
    // A moving fringe carries glass eggs from left to right along the foot
    // of the bank. The pattern repeats in world coordinates.
    if (abs(ray.z)>0.0001) {
        for (int i=0; i<5; i++) {
            float j = float(i);
            float z = -4.21-0.34*j;
            float d = (z-eye.z)/ray.z;
            float u = eye.x + d*ray.x;
            float pitch = 1.04+0.134*j;
            float offsetX = (3.0*pitch-TRACK)*t;
            float x = offsetX+pitch*(0.316*j+floor((u-offsetX)/pitch-0.316*j+0.5));
            float y = -1.893+0.164*j;
            float above = (y-eye.y)*ray.z-(z-eye.z)*ray.y;
            if (abs(above)>0.31*abs(ray.z)+0.26*abs(ray.y)) { continue; }
            for (int k=-1; k<=1; k++) {
                vec3 q = vec3(x+float(k)*pitch,y,z);
                h = fruit(h,eye,ray,q,0.105+0.036*j,0.371*j,0.0);
                h = fruit(h,eye,ray,q+vec3(0.29,0.052,0.097),0.097,0.17+0.161*j,3.0);
                if (i==2) {
                    h = fruit(h,eye,ray,q+vec3(-0.06,0.073,0.129),0.103,0.16,2.0);
                    h = fruit(h,eye,ray,q+vec3(0.09,0.082,0.118),0.091,0.77,2.0);
                }
            }
        }
    }
    vec2 ribbons = sections(eye,ray,h.dist,vec3(-1.991,-2.45,-5.192),vec3(2.61,-0.999,-3.177));
    for (int k=0; k<12; k++) {
        float lane = ribbons.x+float(k);
        if (lane>ribbons.y) { break; }
        vec3 localEye = eye-vec3(lane*TRACK,0.0,0.0);
        for (int i=0; i<5; i++) {
            float j = float(i);
            float z = -3.717-0.195*j;
            float y = -1.801+0.038*j;
            float a = seed(vec2(j,29.0));
            float b = seed(vec2(47.0,j));
            // Symmetric handles give the ribbons a shared tangent at the
            // midpoint and where each strand joins the following repeat.
            vec3 knot = vec3(-1.61,y+0.166*a,z+0.061*b);
            vec3 crossAt = knot+vec3(0.5*TRACK,0.0,0.0);
            vec3 tangent = vec3(0.92+0.083*b,0.144+0.167*a-0.239*b,-0.245-0.052*b);
            float radius = 0.062+0.037*b;
            h = arc(h,localEye,ray,knot,crossAt-tangent,crossAt,radius,0.367*j,5.0);
            h = arc(h,localEye,ray,crossAt,crossAt+tangent,knot+vec3(TRACK,0.0,0.0),radius,0.367*j,5.0);
        }
        if (clusterVisible(h,localEye,ray,vec3(0.935,-1.391,-4.161),0.591)) {
            h = arc(h,localEye,ray,vec3(0.877,-1.73,-4.138),vec3(0.693,-1.012,-4.125),vec3(1.027,-1.274,-4.13),0.068,0.84,0.0);
            h = arc(h,localEye,ray,vec3(1.027,-1.274,-4.13),vec3(1.361,-1.536,-4.135),vec3(1.095,-1.705,-4.111),0.068,0.84,0.0);
            h = fruit(h,localEye,ray,vec3(0.827,-1.279,-4.082),0.044,0.881,0.0);
        }
    }
    vec2 flowers = sections(eye,ray,h.dist,vec3(-1.69,-2.11,-7.31),vec3(2.192,2.04,-4.968));
    for (int k=0; k<12; k++) {
        float lane = flowers.x+float(k);
        if (lane>flowers.y) { break; }
        vec3 localEye = eye-vec3(lane*TRACK,0.0,0.0);
        // The bow travels with the planting row. At the end of a glide the
        // neighboring row has taken its place at exactly the same inclination.
        float arcPhase = lane+t;
        float wave = sin(1.84*arcPhase);
        float drop = 1.0-cos(2.53*arcPhase);
        vec3 canopyEye = localEye-vec3(0.184*wave,0.553*wave-0.161*drop,-0.086*drop);
        vec3 seedEye = localEye-vec3(-0.171*wave,-0.283*wave+0.114*drop,0.0);
        vec3 vineEye = localEye-vec3(0.19*wave,0.43*sin(2.37*arcPhase)+0.132*drop,0.0);
        vec3 budEye = localEye-vec3(-0.114*wave,-0.535*wave-0.075*drop,0.0);
        // Monocular flowers nested in porcelain leaf cups.
        h = fruit(h,canopyEye,ray,vec3(-0.312,0.735,-6.61),0.458,0.19,1.0);
        h = fruit(h,canopyEye,ray,vec3(-0.235,0.725,-6.23),0.324,0.23+0.244*drop,2.0);
        if (clusterVisible(h,seedEye,ray,vec3(-0.953,-1.021,-5.544),0.846)) {
            h = fruit(h,seedEye,ray,vec3(-0.949,-1.083,-5.76),0.512,0.082,1.0);
            h = fruit(h,seedEye,ray,vec3(-0.953,-0.882,-5.39),0.243,0.87,2.0);
            h = arc(h,seedEye,ray,vec3(-1.247,-0.86,-5.27),vec3(-0.967,-0.577,-5.08),vec3(-0.682,-0.86,-5.25),0.062,0.71,0.0);
            h = arc(h,seedEye,ray,vec3(-1.24,-0.89,-5.24),vec3(-0.974,-1.115,-5.15),vec3(-0.671,-0.88,-5.268),0.056,0.71,0.0);
        }
        h = arc(h,canopyEye,ray,vec3(-0.697,0.14,-6.57),vec3(-0.55,1.72,-6.39),vec3(0.128,0.844,-6.43),0.099,0.85,1.0);
        if (clusterVisible(h,canopyEye,ray,vec3(-0.275,0.695,-6.179),0.752)) {
            // A gilded pearl comb embraces the main eye.
            h = arc(h,canopyEye,ray,vec3(-0.622,0.822,-6.155),vec3(-0.448,1.296,-6.117),vec3(-0.018,1.011,-6.146),0.053,0.179,1.0);
            h = arc(h,canopyEye,ray,vec3(-0.684,0.607,-6.058),vec3(-0.304,0.094,-6.094),vec3(0.051,0.588,-6.203),0.048,0.184,0.0);
            h = arc(h,canopyEye,ray,vec3(-0.712,0.604,-6.117),vec3(-0.341,0.021,-6.069),vec3(0.103,0.54,-6.146),0.032,0.878,1.0);
            for (int i=0; i<9; i++) {
                float j = float(i);
                float f = 0.125*j;
                vec3 q = vec3(-0.68+0.768*f,0.511-0.96*f*(1.0-f),-6.022+0.08*f);
                h = fruit(h,canopyEye,ray,q,0.033+0.037*seed(vec2(j,2.0)),0.17*j,0.0);
            }
        }
        if (clusterVisible(h,seedEye,ray,vec3(-0.949,-1.211,-5.431),0.657)) {
            h = arc(h,seedEye,ray,vec3(-1.349,-0.959,-5.572),vec3(-0.995,-1.603,-5.272),vec3(-0.493,-1.106,-5.43),0.066,0.182,1.0);
            h = arc(h,seedEye,ray,vec3(-1.341,-0.965,-5.598),vec3(-0.981,-1.698,-5.343),vec3(-0.482,-1.133,-5.421),0.04,0.095,1.0);
        }
        if (clusterVisible(h,vineEye,ray,vec3(0.625,-0.116,-5.958),0.624)) {
            // The snout and open lower jaw of a small chattering vine.
            h = fruit(h,vineEye,ray,vec3(0.491,-0.092,-6.09),0.261,0.51,0.0);
            h = fruit(h,vineEye,ray,vec3(0.609,0.046,-5.872),0.149,0.76,2.0);
            h = arc(h,vineEye,ray,vec3(0.449,-0.121,-5.841),vec3(0.593,0.017,-5.636),vec3(0.894,-0.077,-5.753),0.069,0.84,0.0);
            h = arc(h,vineEye,ray,vec3(0.453,-0.181,-5.822),vec3(0.666,-0.437,-5.697),vec3(0.911,-0.287,-5.762),0.065,0.30,1.0);
            for (int i=0; i<8; i++) {
                float j = float(i);
                h = fruit(h,vineEye,ray,vec3(0.579+0.042*j,-0.102-0.001*j*j,-5.694),0.027,0.74,0.0);
            }
        }
        if (clusterVisible(h,vineEye,ray,vec3(0.366,-0.753,-5.697),0.712)) {
            // A tiny climber on a curving shoot below the snapping flower.
            h = arc(h,vineEye,ray,vec3(0.161,-1.327,-5.783),vec3(0.084,-0.472,-5.643),vec3(0.531,-0.538,-5.714),0.042,0.87,0.0);
            h = arc(h,vineEye,ray,vec3(0.295,-1.248,-5.759),vec3(0.223,-0.743,-5.619),vec3(0.608,-0.604,-5.683),0.048,0.34,1.0);
            vec3 hips = vec3(0.486,-0.427,-5.587);
            vec3 neck = hips+vec3(-0.034,0.121,-0.015);
            h = tube(h,vineEye,ray,hips,neck,0.043,0.852,0.0,0.0);
            h = fruit(h,vineEye,ray,neck+vec3(-0.018,0.059,0.018),0.049,0.683,0.0);
            for (int i=0; i<2; i++) {
                float signSide = 2.0*float(i)-1.0;
                vec3 knee = hips+vec3(signSide*0.061,-0.049,0.012);
                h = tube(h,vineEye,ray,hips,knee,0.019,0.832,0.0,0.0);
                h = tube(h,vineEye,ray,knee,knee+vec3(-0.012,-0.063,0.018),0.017,0.827,0.0,0.0);
                h = tube(h,vineEye,ray,neck,neck+vec3(signSide*0.083,-0.079,0.021),0.017,0.829,0.0,0.0);
            }
        }
        if (clusterVisible(h,budEye,ray,vec3(1.658,0.211,-6.361),0.608)) {
            // A smaller flower faces the opening between the two larger pods.
            h = fruit(h,budEye,ray,vec3(1.66,0.14,-6.43),0.396,0.349,1.0);
            h = fruit(h,budEye,ray,vec3(1.62,0.204,-6.16),0.277,0.853-0.243*drop,2.0);
            h = arc(h,budEye,ray,vec3(1.284,0.188,-6.061),vec3(1.498,0.679,-5.917),vec3(1.989,0.226,-6.043),0.071,0.19,0.0);
            h = arc(h,budEye,ray,vec3(1.293,0.146,-6.092),vec3(1.712,-0.185,-5.959),vec3(1.979,0.194,-6.056),0.058,0.812,1.0);
        }
    }
    // Each bank repeats in the same world frame. Choose only the columns
    // whose enclosing cylinders intersect the horizontal projection.
    float inv = 1.0/max(length(ray.xz),0.00001);
    if ((eye.y>1.68 || ray.y>0.0) && h.dist>abs(eye.z+9.22)-1.1) {
        float span = TRACK/7.0;
        float reach = 0.78;
        vec2 rows = sections(eye,ray,h.dist,vec3(-reach,1.68,-10.30),vec3(TRACK+reach,5.34,-8.14));
        for (int k=0; k<12; k++) {
            float lane = rows.x+float(k);
            if (lane>rows.y) { break; }
            for (int i=0; i<7; i++) {
                float j = float(i);
                float x = span*j+TRACK*lane;
                if (abs((x-eye.x)*ray.z+(9.36+eye.z)*ray.x)*inv>1.41) { continue; }
                float a = seed(vec2(j,31.0));
                float b = seed(vec2(j,14.0));
                float c = seed(vec2(j,12.0));
                float y = 2.62-0.41*sin(TAU*j/7.0);
                vec3 q = vec3(x,y,-8.62-1.47*b);
                vec3 knob = q+vec3(0.73*(a-0.5),0.43+1.45*c,0.21);
                float r = 0.034+0.139*b;
                h = arc(h,eye,ray,q,q+vec3(0.89*(c-0.5),1.73*a,0.31),knob,r,a,1.0);
                h = fruit(h,eye,ray,knob,r*1.19,a,0.0);
                vec3 tip = q+vec3(0.169+0.161*b,0.22+1.26*a,0.142);
                h = tube(h,eye,ray,q,tip,r*0.37,b,1.0,0.0);
                h = fruit(h,eye,ray,tip,r*0.68,c,3.0);
            }
        }
    }
    vec2 rows = sections(eye,ray,h.dist,vec3(-3.041,-3.15,-8.286),vec3(3.29,4.35,-5.468));
    for (int k=0; k<12; k++) {
        float lane = rows.x+float(k);
        if (lane>rows.y) { break; }
        for (int i=0; i<9; i++) {
            float j = float(i)+6.0;
            float x = TRACK*(lane+(j-10.217)/9.0);
            if (abs((x+0.08-eye.x)*ray.z+(7.01+eye.z)*ray.x)*inv>1.412) { continue; }
            float a = seed(vec2(j,43.0));
            float b = seed(vec2(j,32.0));
            float lift = sin(1.97*(lane+t));
            b += 0.418*lift*b*(1.0-b)*cos(4.23*j);
            float c = seed(vec2(j,29.0));
            vec3 p = vec3(x,-2.41+2.36*b,-6.84-0.85*c);
            float side = 1.0;
            if (i%2==1) { side = -1.0; }
            float lengthUp = 1.16+2.32*b;
            float r = 0.094+0.186*a;
            vec3 apex = p+vec3(side*(0.083+0.284*c),lengthUp,0.243);
            vec3 crook = apex+vec3(side*(0.204+0.178*b),0.104-0.348*c,0.213);
            if (!clusterVisible(h,eye,ray,p+vec3(side*0.212,lengthUp*0.5,0.179),lengthUp*0.5+0.611)) { continue; }
            // The stalk sways left first and then curls over like a fiddlehead.
            vec3 knot = p+vec3(-0.639*side,0.67*lengthUp,0.371);
            vec3 arch = apex+vec3(side*0.271,0.29+0.206*a,0.106);
            h = arc(h,eye,ray,p,knot,apex,r,c,1.0);
            h = arc(h,eye,ray,apex,arch,crook,0.967*r,c,1.0);
            h = fruit(h,eye,ray,crook,r*1.16,b+0.44,3.0);
            h = fruit(h,eye,ray,crook+vec3(-r*0.393,-0.016,r*0.97),r*0.478,b+0.071,0.0);
            h = fruit(h,eye,ray,crook+vec3(r*0.45,-0.471*r,r*0.874),r*0.329,b+0.392,0.0);
            vec3 cord = vec3(-side*0.53*r,0.0,0.92*r);
            h = arc(h,eye,ray,p+cord,knot+cord,apex+cord,r*0.354,b,0.0);
            if (clusterVisible(h,eye,ray,apex,0.834)) {
                h = arc(h,eye,ray,apex+cord,arch+cord+vec3(0.0,0.07,0.0),crook+cord,r*0.334,b,0.0);
                vec3 sprig = apex+vec3(-0.093*side,0.312+0.211*b,0.142);
                h = tube(h,eye,ray,apex,sprig,r*0.224,a,0.0,0.0);
                h = fruit(h,eye,ray,sprig,r*0.412,a+0.186,0.0);
            }
        }
    }
    if (h.dist<7.36+eye.z && ray.z<0.0 && eye.z<2.58) { return h; }
    h = wall(h,eye,ray,0.48,7.87,2.31);
    h = wall(h,eye,ray,0.96,9.41,2.84);
    if (h.dist>abs(10.88+eye.z)-1.31) { h = wall(h,eye,ray,1.28,10.88,3.37); }
    h = wall(h,vec3(-eye.x,eye.y,-eye.z-12.8),vec3(-ray.x,ray.y,-ray.z),0.96,16.36,4.07);
    return h;
}

vec3 colorOrchard(Hit h, vec3 eye, vec3 ray, float t) {
    vec3 n = normalize(h.normal);
    vec3 p = eye+h.dist*ray;
    float angle = atan(n.x,n.z);
    float v = h.along+0.12*n.y;
    vec3 base = pigments(h.pigment);
    vec3 gold = vec3(1.0,0.671,0.146);
    float trim = 0.0;
    float phaseAt = TAU*h.pigment;
    float fold = 1.92*sin(6.0*angle+4.6*n.y+phaseAt)+0.35*sin(17.0*angle-8.0*n.y);
    float filigree = sin(18.0*angle+fold+7.1*v);
    if (h.surface==1.0) {
        float bands = 0.5+0.5*sin(14.0*v-TAU*3.0*t+0.81*cos(3.0*angle));
        float threads = 12.0*angle+4.0*v-TAU*t+0.8*fold;
        float fibers = sin(threads);
        float edge = smoothstep(0.81,0.97,cos(threads*2.0));
        base = mix(base,pigments(h.pigment+0.214),0.79*bands*striping);
        base *= 0.772+0.108*fibers+0.024*edge;
        trim = smoothstep(0.88,1.0,bands)*edge*0.69;
        n = normalize(n+vec3(n.z*fibers,0.55*filigree,-n.x*fibers)*0.178*striping);
    }
    if (h.surface==2.0) {
        base = iris(n,smoothstep(0.48,0.68,h.pigment),pupilSize);
        float radius = length((n.xy-vec2(0.16,-0.09))/pupilSize);
        vec3 irisBlue = mix(vec3(0.09,0.305,0.98),vec3(1.0,0.27,0.033),smoothstep(0.48,0.68,h.pigment));
        base += irisBlue*smoothstep(0.27,0.42,radius)*(1.0-smoothstep(0.51,0.69,radius))*0.35;
        trim = 0.68*exp(-115.0*abs(radius-0.655));
    }
    if (h.surface==3.0) {
        float radial = length(n.xy);
        float thread = 37.0*radial-TAU*t+0.38*fold;
        float corrugation = 0.5+0.5*cos(thread);
        base = mix(base,pigments(h.pigment+0.26),0.49*corrugation);
        base *= 0.54+0.49*corrugation;
        trim = 0.69*smoothstep(0.86,1.0,cos(thread+1.9));
        n = normalize(n+vec3(n.xy,0.0)*(sin(thread)*0.37));
    }
    if (h.surface==4.0 || h.surface==0.0) {
        // Embedded grains catch the same lights as the larger glass buds.
        float row = 9.0*n.y+0.43*fold;
        vec2 bead = fract(vec2(20.0*angle/TAU+0.5*floor(row),row))-vec2(0.5);
        float d = dot(bead,bead);
        float weight = smoothstep(0.17,0.89,0.57+0.46*filigree-0.43*n.y);
        if (h.surface==0.0) { weight *= 0.3; }
        float relief = weight*(1.0-smoothstep(0.057,0.184,d));
        trim = relief*0.24;
        base = mix(base,pigments(h.pigment+0.15),weight*0.30);
        base *= 1.0-0.20*weight*exp(-19.0*abs(d-0.132));
        n = normalize(n+relief*(vec3(n.z,0.0,-n.x)*bead.x+vec3(0.0,bead.y,0.0))*1.14);
    }
    base = mix(base,gold,trim);
    vec3 r = reflect(ray,n);
    float key = max(0.0,dot(n,normalize(vec3(0.754,0.731,0.232))));
    float rim = pow(1.0-clamp(dot(n,-ray),0.0,1.0),2.0);
    float ambient = 0.283+0.717*smoothstep(-0.8,0.9,n.y);
    float blue = max(0.0,dot(r,normalize(vec3(-0.72,0.84,-0.4))));
    float warm = max(0.0,dot(r,normalize(vec3(0.88,0.68,0.3))));
    vec3 col = base*(ambient*vec3(0.86,0.80,0.98)+key*vec3(1.14,0.90,0.62));
    col += gloss*(vec3(1.46,1.23,0.92)*pow(warm,32.0)+vec3(0.77,0.95,1.32)*pow(blue,21.0));
    col += rim*vec3(0.44,0.26,0.35)*(0.31+0.59*n.y);
    col += vec3(0.21,0.15,0.27)*max(0.0,0.65*n.y-0.39*n.x);
    vec3 cool = vec3(0.213,0.588,1.0);
    float sunrise = pow(max(0.0,dot(r,normalize(vec3(0.72,0.49,-0.47)))),12.0);
    float sky = pow(max(0.0,dot(r,normalize(vec3(-0.16,0.85,0.2)))),18.0);
    col += gloss*(vec3(1.03,0.411,0.098)*sunrise+cool*0.91*sky);
    col += 0.21*gold*trim+0.27*cool*max(0.0,-0.49*n.x+0.89*n.y);
    col += 0.17*vec3(0.976,0.23,0.39)*pow(max(0.0,dot(n,normalize(vec3(-0.22,-0.58,0.69)))),5.0);
    if (h.surface==5.0) {
        col *= 0.57+0.274*smoothstep(0.44,0.93,n.y);
        col += gloss*vec3(0.38,0.291,0.314)*pow(warm,42.0);
    }
    if (h.surface==2.0) {
        col += 0.21*base+0.23*cool*pow(max(0.0,r.y),3.0);
        col += gloss*vec3(0.96,0.88,0.76)*pow(max(0.0,dot(r,normalize(vec3(0.53,0.29,0.54)))),91.0);
    }
    float bankShadow = smoothstep(6.11,8.35,h.dist);
    float lamp = max(0.0,dot(r,normalize(vec3(0.029,0.294,0.85))));
    col *= 1.0-0.211*bankShadow;
    col += gloss*vec3(1.0,0.77,0.518)*pow(lamp,58.0)*0.47;
    col += vec3(0.096,0.033,0.184)*rim*(1.0-key);
    col = max(vec3(0.0),col*1.12-vec3(0.048,0.041,0.045));
    vec3 over = max(vec3(0.0),col-vec3(0.742));
    col -= over*over/(over+vec3(0.47));
    col *= mix(1.0,0.96,smoothstep(7.16,10.3,h.dist));
    return mix(col,vec3(0.83,0.50,0.80),0.46*smoothstep(6.75,12.1,h.dist));
}

vec3 rigEye(vec3 eye, float distanceToSubject) {
    vec3 v = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
    return eye+(position-vec3(0.0,0.0,5.0))*(distanceToSubject/5.0);
}

vec3 rigRay(vec2 coord, float lens, float pitch) {
    vec2 uv = (coord-0.5*fullResolution)/(fullResolution.y*zoom);
    vec3 d = normalize(vec3(uv*(viewTanHalfFov/0.57735026919),-lens));
    vec3 v = vec3(dot(viewMatrix[0].xyz,d),dot(viewMatrix[1].xyz,d),dot(viewMatrix[2].xyz,d));
    float c = cos(pitch);
    float s = sin(pitch);
    return vec3(v.x, c*v.y-s*v.z, s*v.y+c*v.z);
}

vec3 renderAt(vec2 coord) {
    float t = fract(fract(time)+phase);
    vec3 eye = rigEye(vec3(-TRACK*t,0.0,0.0),6.4);
    vec3 ray = rigRay(coord,1.0,0.0);
    Hit h = orchard(eye,ray,t);
    if (h.dist>37.0) {
        return mix(vec3(1.0,0.70,0.62),vec3(0.42,0.40,0.98),smoothstep(0.12,0.46,ray.y));
    }
    return colorOrchard(h,eye,ray,t);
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
    fragColor = nmCompositeAlpha(vec4(renderAt(gl_FragCoord.xy), 1.0));
}
