#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float irisSize;
uniform float foam;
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

bool overlaps(float limit, vec3 eye, vec3 ray, vec3 lo, vec3 hi) {
    vec3 invRay = vec3(1.0)/(max(abs(ray),vec3(0.0000001))*(step(vec3(0.0),ray)*2.0-vec3(1.0)));
    vec3 l = (lo-eye)*invRay;
    vec3 u = (hi-eye)*invRay;
    vec3 entry = min(l,u);
    vec3 exitAt = max(l,u);
    return min(min(exitAt.x,exitAt.y),min(exitAt.z,limit)) >= max(0.0,max(entry.z,max(entry.x,entry.y)));
}

Hit arc(Hit h, vec3 eye, vec3 ray, vec3 a, vec3 control, vec3 b, float radius, float dye, float layer) {
    vec3 ac = 0.5*(a+control);
    vec3 bc = 0.5*(b+control);
    vec3 lo = min(min(a,b),min(ac,bc))-vec3(radius);
    vec3 hi = max(max(a,b),max(ac,bc))+vec3(radius);
    if (!overlaps(h.dist,eye,ray,lo,hi)) { return h; }
    Hit result = fruit(h,eye,ray,a,radius,dye,layer);
    vec3 last = a;
    float u = 0.0;
    float at = -1.0;
    for (int i=1; i<=6; i++) {
        float f = float(i)/6.0;
        vec3 p = mix(mix(a,control,f),mix(control,b,f),f);
        float size = length(p-last);
        // Most spans project outside the ray even inside the overall box.
        vec3 v = last-eye;
        vec3 side = v-dot(ray,v)*ray;
        vec3 along = p-last;
        vec3 projected = along-ray*dot(ray,along);
        float extent = max(0.0000001,dot(projected,projected));
        vec3 nearest = side-projected*clamp(dot(projected,side)/extent,-1.0,0.0);
        if (dot(nearest,nearest)>radius*radius) {
            u += size;
            last = p;
            continue;
        }
        Hit next = tube(result,eye,ray,last,p,radius,dye,layer,u);
        if (next.dist<result.dist) {
            at = f-(1.0/6.0)*(1.0-clamp((next.along-u)/size,0.0,1.0));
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
    if (f<0.62) { return vec3(0.09,0.21,0.39); }
    if (f<0.72) { return vec3(0.951,0.71,0.45); }
    if (f<0.79) { return vec3(0.81,0.85,0.89); }
    if (f<0.91) { return vec3(1.0,0.57,0.04); }
    return vec3(0.13,0.51,0.04);
}

Hit beak(Hit h, vec3 eye, vec3 ray) {
    if (!overlaps(h.dist,eye,ray,vec3(-1.35,-1.15,-7.2),vec3(0.54,0.84,-5.25))) { return h; }
    Hit best = fruit(h,eye,ray,vec3(-0.52,-0.113,-6.47),0.71,0.82,1.0);
    best = fruit(best,eye,ray,vec3(-0.521,-0.512,-6.289),0.53,0.852,1.0);
    // Gold mount around a pair of wet, protruding eyes.
    best = fruit(best,eye,ray,vec3(0.006,0.068,-6.087),0.316,0.85,1.0);
    best = fruit(best,eye,ray,vec3(0.021,0.068,-5.988),0.248,0.17,2.0);
    best = fruit(best,eye,ray,vec3(0.311,-0.015,-6.12),0.213,0.88,1.0);
    best = fruit(best,eye,ray,vec3(0.34,-0.003,-6.033),0.154,0.10,2.0);
    best = fruit(best,eye,ray,vec3(-0.124,0.43,-6.08),0.166,0.67,2.0);
    best = fruit(best,eye,ray,vec3(-0.305,0.368,-6.096),0.128,0.81,2.0);
    best = fruit(best,eye,ray,vec3(-0.397,-0.492,-5.872),0.325,0.51,4.0);
    best = fruit(best,eye,ray,vec3(-0.215,-0.489,-5.872),0.262,0.51,4.0);
    best = arc(best,eye,ray,vec3(-0.573,-0.652,-5.714),vec3(-0.130,-0.434,-5.598),vec3(0.122,-0.862,-5.636),0.106,0.36,0.0);
    if (overlaps(best.dist,eye,ray,vec3(-0.51,-0.87,-5.675),vec3(0.36,-0.16,-5.33))) {
        for (int i=0; i<12; i++) {
            float j = float(i)/11.0;
            float r = 0.074-0.031*j;
            vec3 tooth = vec3(-0.356+0.656*j,-0.312-0.091*j*j,-5.569+0.115*j);
            float lengthTooth = 0.028+0.064*abs(sin(13.0*j));
            best = tube(best,eye,ray,tooth+vec3(0.0,r,0.0),tooth,r,0.73,3.0,0.0);
            if (i==2 || i==8) {
                best = tube(best,eye,ray,tooth,tooth+vec3(0.016,-lengthTooth,0.006),0.68*r,0.75,3.0,0.0);
                best = fruit(best,eye,ray,tooth+vec3(0.021,-1.24*lengthTooth,0.005),0.42*r,0.75,3.0);
            }
            best = fruit(best,eye,ray,vec3(-0.428+0.586*j,-0.606-0.208*j,-5.566+0.143*j),r,0.72,3.0);
        }
    }
    best = arc(best,eye,ray,vec3(-0.574,-0.422,-5.595),vec3(-0.421,-0.088,-5.518),vec3(0.339,-0.323,-5.474),0.079,0.81,0.0);
    best = arc(best,eye,ray,vec3(-0.583,-0.402,-5.59),vec3(-0.763,-0.624,-5.492),vec3(-0.42,-0.72,-5.499),0.065,0.81,0.0);
    best = arc(best,eye,ray,vec3(-0.47,-0.707,-5.565),vec3(-0.239,-0.735,-5.537),vec3(0.195,-0.928,-5.494),0.069,0.84,0.0);
    for (int i=0; i<7; i++) {
        float a = float(i);
        float d = 0.073*a;
        best = arc(best,eye,ray,vec3(-0.724-d,-0.62,-5.86),vec3(-0.767-d,0.468+0.51*d,-5.92),vec3(-0.456,0.122+d,-5.87),0.063,0.213*a,1.0);
    }
    if (overlaps(best.dist,eye,ray,vec3(-0.91,-0.11,-6.19),vec3(0.43,0.62,-5.74))) {
        for (int i=0; i<15; i++) {
            float j = float(i)/14.0;
            vec3 knot = vec3(-0.79+1.13*j,0.36-0.35*j*j+0.13*sin(3.14*j),-6.07+0.15*sin(3.14*j));
            best = fruit(best,eye,ray,knot,0.087,0.04+0.76*j,1.0);
            best = fruit(best,eye,ray,knot+vec3(0.034,0.042,0.081),0.033,0.861,0.0);
        }
    }
    best = arc(best,eye,ray,vec3(-0.72,-0.88,-5.63),vec3(-0.78,0.28,-5.92),vec3(-0.13,0.31,-5.998),0.049,0.842,1.0);
    best = arc(best,eye,ray,vec3(-0.77,-0.75,-5.67),vec3(-0.92,0.39,-5.88),vec3(-0.11,0.37,-6.041),0.033,0.218,1.0);
    if (overlaps(best.dist,eye,ray,vec3(-1.17,-0.566,-6.11),vec3(-0.096,0.691,-5.26))) {
        // Nested loops and pearl berries along the brow.
        best = arc(best,eye,ray,vec3(-1.014,-0.326,-5.626),vec3(-0.901,0.257,-5.802),vec3(-0.812,-0.127,-5.599),0.039,0.379,1.0);
        best = arc(best,eye,ray,vec3(-0.792,-0.356,-5.57),vec3(-0.722,0.386,-5.519),vec3(-0.424,0.393,-5.727),0.042,0.177,1.0);
        best = arc(best,eye,ray,vec3(-0.598,-0.131,-5.64),vec3(-0.483,0.294,-5.522),vec3(-0.241,0.202,-5.609),0.034,0.129,1.0);
        best = fruit(best,eye,ray,vec3(-0.916,0.26,-5.578),0.154,0.511,6.0);
        best = fruit(best,eye,ray,vec3(-0.724,0.397,-5.731),0.103,0.339,6.0);
        for (int i=0; i<21; i++) {
            float j = float(i);
            float a = seed(vec2(49.0,j));
            float b = seed(vec2(j,17.0));
            float f = j/20.0;
            vec3 center = vec3(-0.978+0.645*f,0.083-0.32*f+0.42*a,-5.662+0.113*b);
            float r = 0.029+0.073*b;
            best = fruit(best,eye,ray,center,r,0.164+0.69*a,6.0);
            best = fruit(best,eye,ray,center+vec3(0.036,0.054,r*0.73),r*0.43,0.168+b,0.0);
        }
    }
    best = arc(best,eye,ray,vec3(-0.221,0.204,-5.839),vec3(0.042,0.571,-5.844),vec3(0.331,0.04,-5.931),0.035,0.815,0.0);
    best = arc(best,eye,ray,vec3(-0.312,0.122,-5.923),vec3(-0.179,0.681,-5.914),vec3(0.207,0.315,-5.898),0.026,0.17,0.0);
    best = arc(best,eye,ray,vec3(-0.601,-0.361,-5.612),vec3(-0.466,-0.041,-5.529),vec3(0.321,-0.245,-5.489),0.026,0.871,0.0);
    best = arc(best,eye,ray,vec3(-0.568,-0.343,-5.629),vec3(-0.413,-0.026,-5.536),vec3(-0.127,-0.126,-5.489),0.018,0.147,0.0);
    return best;
}

// Porcelain river seahorse with an ivory crest and overlapping scales.
Hit silverCrest(Hit h, vec3 eye, vec3 ray) {
    if (!overlaps(h.dist,eye,ray,vec3(-0.621,-0.44,-10.59),vec3(1.751,2.22,-9.167))) { return h; }
    Hit best = arc(h,eye,ray,vec3(-0.21,-0.21,-10.19),vec3(0.973,0.357,-10.11),vec3(1.021,1.371,-10.09),0.257,0.746,1.0);
    best = fruit(best,eye,ray,vec3(1.058,1.445,-10.014),0.337,0.71,1.0);
    best = fruit(best,eye,ray,vec3(1.264,1.338,-9.922),0.199,0.612,1.0);
    best = fruit(best,eye,ray,vec3(0.948,1.477,-9.763),0.195,0.649,6.0);
    best = fruit(best,eye,ray,vec3(1.151,1.503,-9.713),0.128,0.804,1.0);
    best = fruit(best,eye,ray,vec3(1.176,1.484,-9.671),0.103,0.169,2.0);
    best = fruit(best,eye,ray,vec3(1.355,1.318,-9.781),0.087,0.834,6.0);
    best = arc(best,eye,ray,vec3(1.021,1.613,-10.057),vec3(1.329,1.784,-9.997),vec3(1.372,1.994,-10.041),0.024,0.84,0.0);
    best = fruit(best,eye,ray,vec3(1.375,1.991,-10.041),0.069,0.82,1.0);
    best = arc(best,eye,ray,vec3(1.33,1.203,-9.93),vec3(1.49,1.02,-10.03),vec3(1.261,0.972,-10.094),0.029,0.177,1.0);
    for (int i=0; i<16; i++) {
        float f = float(i)/15.0;
        vec3 origin = vec3(0.22+1.67*f-0.67*f*f,-0.03+1.203*f,-9.94+0.07*f);
        float r = 0.041+0.034*seed(vec2(float(i),47.0));
        best = fruit(best,eye,ray,origin,r,0.868-0.39*f,1.0);
        best = fruit(best,eye,ray,origin+vec3(-0.197,0.068,0.034),0.79*r,0.572+f,6.0);
    }
    return best;
}

Hit canopy(Hit h, vec3 eye, vec3 ray) {
    if (!overlaps(h.dist,eye,ray,vec3(-2.30,0.44,-10.1),vec3(1.23,4.18,-8.32))) { return h; }
    // Sweeping necks bend in front of the distant canopy.
    Hit best = arc(h,eye,ray,vec3(-1.853,1.528,-8.641),vec3(-1.65,4.43,-8.681),vec3(0.12,3.19,-8.612),0.151,0.846,0.0);
    best = fruit(best,eye,ray,vec3(0.124,3.173,-8.568),0.178,0.84,0.0);
    best = fruit(best,eye,ray,vec3(0.167,3.151,-8.432),0.081,0.25,4.0);
    best = fruit(best,eye,ray,vec3(0.196,3.197,-8.366),0.021,0.72,3.0);
    best = arc(best,eye,ray,vec3(0.212,3.221,-8.47),vec3(0.341,3.236,-8.456),vec3(0.344,3.104,-8.448),0.035,0.849,0.0);
    best = arc(best,eye,ray,vec3(-1.62,2.41,-8.555),vec3(-1.408,3.397,-8.449),vec3(-1.817,3.547,-8.446),0.042,0.38,1.0);
    best = arc(best,eye,ray,vec3(-1.271,0.651,-9.627),vec3(-0.024,0.738,-9.54),vec3(0.348,2.063,-9.627),0.195,0.58,1.0);
    best = arc(best,eye,ray,vec3(0.206,1.833,-9.61),vec3(0.498,2.808,-9.68),vec3(0.947,2.207,-9.61),0.234,0.71,1.0);
    best = fruit(best,eye,ray,vec3(0.767,2.326,-9.308),0.126,0.64,2.0);
    best = arc(best,eye,ray,vec3(0.408,2.455,-9.7),vec3(0.222,2.976,-9.84),vec3(0.543,2.971,-9.741),0.078,0.312,0.0);
    best = arc(best,eye,ray,vec3(0.541,2.968,-9.741),vec3(0.883,3.011,-9.68),vec3(0.611,3.257,-9.824),0.076,0.311,0.0);
    if (overlaps(best.dist,eye,ray,vec3(-0.61,1.46,-9.65),vec3(0.31,2.55,-9.46))) {
        for (int i=0; i<16; i++) {
            float a = float(i)/15.0;
            vec3 q = vec3(0.32*a-0.077+0.081*a*a,1.49+a*0.81,-9.611);
            float fringe = 0.057*sin(7.7*a);
            vec3 tip = q + vec3(-0.292-fringe,0.041+0.143*a-fringe,0.114);
            best = tube(best,eye,ray,q,tip,0.016,0.779,0.0,0.0);
            best = fruit(best,eye,ray,tip,0.036,0.295,0.0);
        }
    }
    best = arc(best,eye,ray,vec3(-1.81,1.59,-8.50),vec3(-1.55,4.45,-8.49),vec3(0.12,3.27,-8.47),0.073,0.831,0.0);
    best = arc(best,eye,ray,vec3(-1.58,1.56,-8.54),vec3(-1.55,4.18,-8.49),vec3(0.12,3.11,-8.47),0.053,0.84,0.0);
    best = arc(best,eye,ray,vec3(0.23,2.22,-9.44),vec3(0.19,2.67,-9.29),vec3(-0.014,2.754,-9.44),0.023,0.313,0.0);
    best = arc(best,eye,ray,vec3(0.63,2.381,-9.55),vec3(0.771,2.71,-9.41),vec3(0.995,2.879,-9.45),0.014,0.83,0.0);
    best = fruit(best,eye,ray,vec3(0.995,2.879,-9.45),0.051,0.84,0.0);
    if (overlaps(best.dist,eye,ray,vec3(-0.291,1.127,-9.82),vec3(1.315,2.916,-9.021))) {
        best = fruit(best,eye,ray,vec3(0.632,2.381,-9.279),0.136,0.36,6.0);
        best = arc(best,eye,ray,vec3(0.982,2.174,-9.466),vec3(1.108,2.239,-9.471),vec3(1.085,2.171,-9.461),0.042,0.708,0.0);
        best = arc(best,eye,ray,vec3(0.211,1.681,-9.446),vec3(0.197,2.42,-9.369),vec3(0.705,2.564,-9.334),0.032,0.313,1.0);
        for (int i=0; i<18; i++) {
            float f = float(i)/17.0;
            vec3 spine = vec3(0.064+0.4*f*f,1.321+1.003*f,-9.43+0.054*f);
            best = fruit(best,eye,ray,spine,0.045+0.034*f,f,6.0);
            best = fruit(best,eye,ray,spine+vec3(0.074,0.03,-0.042),0.03,0.869,0.0);
        }
    }
    return best;
}

Hit ropeBridge(Hit h, vec3 eye, vec3 ray) {
    if (!overlaps(h.dist,eye,ray,vec3(-0.10,-1.55,-7.8),vec3(2.18,-0.53,-6.25))) { return h; }
    Hit best = h;
    for (int i=0; i<22; i++) {
        float f = float(i)/21.0;
        float height = -1.041-0.242*sin(f*3.14159265);
        vec3 q = vec3(0.028+1.92*f,height,-7.45+1.07*f);
        best = tube(best,eye,ray,q, q+vec3(0.11,0.0,-0.27),0.033,0.68+0.016*sin(f*21.0),0.0,0.0);
        if (i%3==0) {
            best = tube(best,eye,ray,q,q+vec3(0.0,0.34,0.0),0.017,0.625,0.0,0.0);
            best = fruit(best,eye,ray,q+vec3(0.0,0.34,0.0),0.028,0.84,0.0);
        }
    }
    for (int j=0; j<3; j++) {
        float y = -0.945+0.097*float(j);
        best = arc(best,eye,ray,vec3(0.028,y,-7.45),vec3(0.99,y-0.457,-6.915),vec3(1.948,y,-6.38),0.012,0.84,0.0);
    }
    return best;
}

// Tiny birds have a copper breast, a fan of long primaries and
// a second row of golden feathers catching the sunlight.
Hit firetail(Hit h, vec3 eye, vec3 ray, vec3 center, float scale, float tilt) {
    vec3 delta = center-eye;
    vec3 contact = delta-ray*clamp(dot(ray,delta),0.0,h.dist);
    if (dot(contact,contact)>scale*scale*0.249) { return h; }
    vec3 head = center+scale*vec3(0.079,0.062,0.032);
    Hit best = fruit(h,eye,ray,center,scale*0.084,0.291,0.0);
    best = fruit(best,eye,ray,head,scale*0.047,0.85,0.0);
    best = fruit(best,eye,ray,head+scale*vec3(0.012,0.013,0.041),scale*0.016,0.38,4.0);
    best = tube(best,eye,ray,head,head+scale*vec3(0.118,0.05,0.006),scale*0.009,0.86,0.0,0.0);
    for (int i=0; i<8; i++) {
        float f = float(i)/7.0;
        float feather = 0.267+0.146*f;
        vec3 wing = vec3(-0.274+0.091*f,0.041+0.266*f+tilt,0.114*f);
        vec3 fork = center+scale*vec3(-0.077,0.081*f,0.08);
        best = tube(best,eye,ray,fork,center+scale*wing,scale*0.021,0.251+0.4*f,7.0,0.0);
        best = tube(best,eye,ray,center,center+scale*vec3(0.11*f,feather*0.66-tilt,-0.193*f),scale*0.022,0.812,7.0,0.0);
        best = tube(best,eye,ray,center,center+scale*vec3(-0.217+0.143*f,-0.111-0.143*f,0.02*f),scale*0.019,0.29+0.19*f,7.0,0.0);
    }
    best = tube(best,eye,ray,center,center+scale*vec3(-0.156,-0.126,0.041),scale*0.03,0.82,0.0,0.0);
    return best;
}

Hit roost(Hit h, vec3 eye, vec3 ray, float t) {
    Hit best = firetail(h,eye,ray,vec3(1.732,1.952,-8.485),1.12,0.028*sin(4.0*t));
    best = firetail(best,eye,ray,vec3(1.188,3.32,-10.01),0.522,0.082*sin(8.0*t));
    best = firetail(best,eye,ray,vec3(2.397,2.765,-9.43),0.62,0.062*sin(7.0*t));
    if (!overlaps(best.dist,eye,ray,vec3(0.733,-1.47,-9.102),vec3(2.59,2.07,-8.03))) { return best; }
    vec3 root = vec3(1.406,-1.334,-8.613);
    vec3 branch = vec3(1.583,0.544,-8.517);
    vec3 tip = vec3(1.754,1.768,-8.414);
    best = arc(best,eye,ray,root,vec3(0.927,0.121,-8.581),branch,0.098,0.191,1.0);
    best = arc(best,eye,ray,branch,vec3(2.389,1.192,-8.568),tip,0.071,0.363,1.0);
    best = arc(best,eye,ray,tip,vec3(2.012,1.63,-8.224),vec3(2.07,1.87,-8.226),0.052,0.862,1.0);
    best = arc(best,eye,ray,branch,vec3(2.001,0.37,-8.412),vec3(1.906,-0.243,-8.263),0.023,0.532,1.0);
    best = arc(best,eye,ray,tip,vec3(1.998,0.89,-8.413),vec3(1.182,0.811,-8.217),0.014,0.58,0.0);
    best = fruit(best,eye,ray,tip,0.167,0.192,6.0);
    for (int i=0; i<19; i++) {
        float f = float(i)/18.0;
        float angle = 19.0*f;
        vec3 curlicue = mix(mix(branch,vec3(2.389,1.192,-8.568),f),mix(vec3(2.389,1.192,-8.568),tip,f),f);
        vec3 spiral = curlicue+vec3(0.087*cos(angle),0.0,0.094*sin(angle));
        best = fruit(best,eye,ray,spiral,0.062,0.16+0.81*f,1.0);
        best = fruit(best,eye,ray,spiral+vec3(0.044,0.031,0.023),0.038,0.891,0.0);
    }
    return best;
}

Hit riverBank(Hit h, vec3 eye, vec3 ray) {
    Hit best = h;
    // A pair of low lacquered roots frames the mouth of the rapids.
    if (overlaps(best.dist,eye,ray,vec3(-1.85,-2.54,-4.75),vec3(2.19,-1.14,-3.41))) {
        for (int i=0; i<5; i++) {
            float f = float(i)/4.0;
            best = arc(best,eye,ray,vec3(-1.634,-1.37-f*0.46,-4.5),vec3(-0.044,-1.44-0.7*f,-4.39),vec3(-0.106,-2.4,-3.64),0.094,0.098+f*0.62,1.0);
            best = arc(best,eye,ray,vec3(1.78,-1.29-f*0.56,-4.16),vec3(0.47,-1.49-f*0.65,-4.13),vec3(0.34,-2.38,-3.61),0.097,0.91-0.12*f,0.0);
        }
    }
    // Restrict bank work to the depth reached before the first hit.
    float reach = -eye.z-min(0.0,best.dist*ray.z)+0.842;
    float lateral = length(ray.xz);
    for (int i=0; i<23; i++) {
        float j = float(i);
        float d = 2.94+0.568*j;
        if (d>reach || -d+0.84<eye.z+min(0.0,best.dist*ray.z)) { break; }
        if (abs(eye.z+d)>0.84+max(0.0,-sign(eye.z+d)*ray.z*best.dist)) { continue; }
        float s = 1.0;
        if (i%2==0) { s=-1.0; }
        float a = seed(vec2(j,32.0));
        float b = seed(vec2(j,11.0));
        float x = (1.36+0.19*sin(1.73*j)+b*0.53)*s;
        if (s>0.0) { x += 0.194*smoothstep(3.0,5.0,d)*(1.0-smoothstep(7.0,9.0,d)); }
        float horizontal = abs((x-eye.x)*ray.z+(d+eye.z)*ray.x);
        if (horizontal>1.271*abs(ray.z)+0.819*abs(ray.x)) { continue; }
        float height = -1.86+0.098*d+0.42*a;
        if (s>0.0) { height -= 0.39+0.19*sin(7.0*j)+0.321*smoothstep(3.8,5.82,d)*(1.0-smoothstep(7.13,8.75,d)); }
        if (s<0.0) { height += 0.46*d-1.55; }
        vec3 root = vec3(x,-2.62,-d);
        vec3 top = vec3(x+0.53*(b-0.5),height,-d);
        if (!overlaps(best.dist,eye,ray,vec3(x-1.53,-3.39,-d-0.81),vec3(x+1.53,height+2.41,-d+0.83))) { continue; }
        if (horizontal<0.861*lateral) {
            best = tube(best,eye,ray,root,top,0.58,0.93,5.0,0.0);
            best = fruit(best,eye,ray,top,0.594,0.97,5.0);
        }
        // Painted shells and balled roots break through the moss.
        if (overlaps(best.dist,eye,ray,top-vec3(0.833,0.619,0.351),top+vec3(0.833,0.884,0.815))) {
            for (int k=0; k<14; k++) {
                float q = float(k);
                float yaw = q*2.39;

                float u = 0.42-0.061*q;
                vec3 node = top+vec3(-s*(0.31+0.21*sin(yaw)),u,0.414+0.124*cos(yaw));
                vec3 off = node-eye;
                vec3 nearLine = off-ray*clamp(dot(off,ray),0.0,best.dist);
                if (dot(nearLine,nearLine)>0.156) { continue; }
                float radius = 0.09+0.135*seed(vec2(j+4.0,q));
                best = fruit(best,eye,ray,node,radius,b+q*0.179,6.0);
                best = fruit(best,eye,ray,node+radius*vec3(-0.5*s,0.49,0.683),radius*0.42,a+q*0.291,0.0);
                if (k%3==0) {
                    best = tube(best,eye,ray,node,node+vec3(-0.108*s,0.282,0.081),0.023,0.859,0.0,0.0);
                    best = fruit(best,eye,ray,node+vec3(-0.108*s,0.282,0.081),0.069,a+q*0.132,1.0);
                }
            }
        }
        if (overlaps(best.dist,eye,ray,top-vec3(0.89,0.51,0.39),top+vec3(0.899,2.32,0.69))) {
            vec3 vine = top+vec3(0.27*s,0.53+1.56*b,0.16);
            best = arc(best,eye,ray,top,vine+vec3(-0.712*s,0.22,0.36),vine,0.065,a,1.0);
            best = fruit(best,eye,ray,vine,0.128,a+0.12,1.0);
            best = fruit(best,eye,ray,vine+vec3(0.011,0.01,0.104),0.077,a,2.0);
            vec3 crooked = vine+vec3(-0.831*s,-0.36,0.143);
            best = arc(best,eye,ray,vine,vine+vec3(-0.62*s,0.24,0.11),crooked,0.018,0.85,0.0);
            best = tube(best,eye,ray,crooked,crooked-vec3(0.045,0.55,0.025),0.011,0.644,0.0,0.0);
            if (overlaps(best.dist,eye,ray,crooked-vec3(0.27,0.61,0.067),crooked+vec3(0.236,0.19,0.134))) {
                for (int k=0; k<11; k++) {
                    float f = float(k)/10.0;
                    float u = seed(vec2(j,float(k)));
                    float v = seed(vec2(float(k),j));
                    vec3 leaf = crooked-vec3(0.045,0.55,0.025)*f;
                    float side = 1.0;
                    if (k%2==1) { side = -1.0; }
                    best = tube(best,eye,ray,leaf,leaf+vec3(side*(0.049+0.127*v),0.035+0.102*u,0.069),0.025,0.965,5.0,0.0);
                    if (v>0.77) {
                        best = fruit(best,eye,ray,leaf+vec3(0.012,0.033,0.049),0.054,0.82+0.16*u,0.0);
                    }
                }
            }
        }
        float axis = x-0.55*s;
        if (!overlaps(best.dist,eye,ray,vec3(axis-0.755,-2.93,-d-0.67),vec3(axis+0.755,height+0.51,-d+0.66))) { continue; }
        for (int k=0; k<11; k++) {
            float f = float(k)/10.0;
            vec3 branch = mix(root,top,f);
            vec3 shift = branch-eye;
            float slope = shift.y*ray.z-shift.z*ray.y;
            if (abs(slope)>0.5*abs(ray.z)+0.67*abs(ray.y)) { continue; }
            float u = seed(vec2(j,float(k)));
            float v = seed(vec2(float(k),j));
            vec3 head = branch+vec3(-s*(0.37+0.294*u),0.17*v,0.47-0.84*v);
            float radius = 0.097+0.182*v;
            best = fruit(best,eye,ray,head,radius,u,1.0);
            best = fruit(best,eye,ray,head+radius*vec3(-s*0.72,0.39,0.52),0.456*radius,v,0.0);
            if (u>0.87) {
                best = fruit(best,eye,ray,head+vec3(-s*0.069,0.0,0.79*radius),0.624*radius,v,2.0);
            }
            vec3 bloom = head+vec3(-0.081*s,0.24,0.022);
            best = tube(best,eye,ray,head,bloom,0.013,0.97,0.0,0.0);
            best = fruit(best,eye,ray,bloom,0.079,0.826+v*0.094,1.0);
        }
    }
    return best;
}

vec3 varnish(Hit h, vec3 eye, vec3 ray) {
    vec3 n = normalize(h.normal);
    vec3 p = eye+ray*h.dist;
    float az = atan(n.x,n.z);
    vec3 base = pigments(h.pigment);
    float curls = sin(9.0*az+4.0*sin(3.0*az+7.0*n.y)+29.0*n.y);
    float plate = smoothstep(0.78,0.97,curls);
    float spots = smoothstep(0.89,0.99,sin(26.0*az+5.0*n.y)*cos(38.0*n.y+sin(11.0*az)));
    if (h.surface==1.0) {
        float a = 18.0*az+7.0*n.y+10.0*h.along;
        float vein = sin(a+2.0*sin(4.0*az));
        base = mix(base,pigments(h.pigment+0.187),0.33+0.26*vein);
        base = mix(base,vec3(0.99,0.64,0.12),0.33*plate+0.64*spots);
        n = normalize(n+0.184*vein*vec3(n.z,0.66,-n.x)+0.163*curls*vec3(n.y,-n.x,n.z));
    }
    if (h.surface==2.0) {
        base=iris(n,0.072,irisSize);
        float rho = length((n.xy-vec2(0.16,-0.09))/irisSize);
        base += vec3(0.05,0.29,0.31)*smoothstep(0.31,0.573,rho)*(1.0-smoothstep(0.57,0.692,rho));
        base += vec3(1.0,0.67,0.16)*exp(-63.0*abs(rho-0.68));
    }
    if (h.surface==6.0) {
        float rho = length(n.xy);
        float angle = atan(n.y,n.x);
        float line = 30.0*rho-angle*2.0;
        float groove = cos(line);
        base = mix(base,pigments(h.pigment+0.27),0.38+0.21*groove);
        base *= 0.73+0.25*groove;
        base = mix(base,vec3(1.0,0.589,0.118),0.63*smoothstep(0.84,1.0,sin(line)));
        n = normalize(n+vec3(n.xy,0.0)*sin(line)*0.49);
    }
    if (h.surface==7.0) {
        float quill = sin(89.0*h.along+1.57*az);
        base = mix(vec3(0.969,0.08,0.016),vec3(1.0,0.891,0.119),smoothstep(0.049,0.268,h.along));
        base *= 0.93+0.069*quill;
    }
    if (h.surface==3.0) { base=vec3(1.0,0.897,0.736)*(0.738+0.262*n.z); }
    if (h.surface==4.0) { return vec3(0.11,0.021,0.057); }
    if (h.surface==5.0) {
        float big = sin(11.64*p.y+12.8*p.x+2.3*sin(6.1*p.z))*sin(19.35*p.x+1.47*cos(12.9*p.y));
        float relief = sin(28.0*p.x+6.0*sin(11.0*p.z)+3.4*big)*sin(39.0*p.y+2.5*cos(13.0*p.x));
        float pores = sin(41.0*p.x+1.78*sin(31.0*p.y))*sin(54.0*p.z+1.7*big);
        float spores = 0.73*sin(81.0*p.z+1.83*relief)*sin(116.0*p.y+1.84*cos(77.0*p.x))+0.42*pores;
        base = mix(vec3(0.018,0.127,0.077),vec3(0.41,0.71,0.095),0.53+0.29*relief+0.27*spores+0.23*big);
        base = mix(base,vec3(0.982,0.722,0.091),smoothstep(0.76,1.1,spores+0.42*big));
        n = normalize(n+vec3(0.32*spores,0.49*relief,0.38*big));
    }
    vec3 r = reflect(ray,n);
    float rim = 1.0-clamp(dot(-ray,n),0.0,1.0);
    float lit = max(0.0,dot(n,normalize(vec3(0.811,0.722,0.257))));
    float sun = max(0.0,dot(r,normalize(vec3(0.67,0.75,-0.18))));
    float blue = max(0.0,dot(r,normalize(vec3(-0.64,0.7,-0.31))));
    vec3 color = base*(vec3(0.289,0.328,0.362)+vec3(1.275,1.13,0.791)*lit);
    color += vec3(0.053,0.112,0.166)*max(n.y,0.0);
    color += vec3(0.87,0.571,0.162)*pow(rim,2.6)*smoothstep(0.0,0.65,n.x+n.y);
    color += gloss*(vec3(1.5,1.36,1.11)*pow(sun,31.0)+vec3(0.52,0.76,0.88)*pow(blue,57.0));
    if (h.surface==7.0) { color += base*0.42; }
    if (h.surface==2.0) {
        color += base*0.29+vec3(0.081,0.118,0.17)*max(0.0,n.y);
        color += gloss*vec3(0.79,0.83,0.91)*pow(max(0.0,dot(r,normalize(vec3(0.19,0.56,0.84)))),32.0);
    }
    color += vec3(0.32,0.17,0.042)*pow(max(0.0,dot(r,normalize(vec3(0.54,-0.51,0.81)))),9.0);
    color += vec3(0.09,0.34,0.56)*gloss*pow(max(0.0,dot(r,normalize(vec3(-0.373,-0.631,0.462)))),11.0);
    color += vec3(0.83,0.421,0.071)*pow(max(0.0,dot(n,normalize(vec3(0.69,0.48,-0.561)))),7.0);
    color += vec3(0.061,0.09,0.14)*max(0.0,-n.x-0.26*n.y);
    color *= 0.81+0.19*smoothstep(-2.1,-1.38,p.y);
    vec3 bloom = max(vec3(0.0),color-vec3(0.759));
    color -= bloom*bloom/(bloom+vec3(0.48));
    return mix(color,vec3(0.26,0.57,0.64),0.75*smoothstep(7.7,16.0,h.dist));
}

float crest(vec2 p,float t) {
    float f = 4.34*p.y-3.0*t;
    float tilt = 1.61*sin(3.37*p.x+1.9*p.y-t)+0.31*cos(5.9*p.x+7.3*p.y-4.0*t);
    return 0.081*sin(f+tilt)+0.012*sin(10.71*p.y+3.0*p.x-8.0*t)
        +0.005*sin(21.6*p.y+tilt-13.0*t);
}

vec3 river(vec3 eye,vec3 ray,float t,float d) {
    vec2 p = eye.xz+ray.xz*d;
    float h = crest(p,t);
    float x = crest(p+vec2(0.008,0.0),t)-h;
    float z = crest(p+vec2(0.0,0.008),t)-h;
    vec3 n = normalize(vec3(-x,0.008,-z));
    vec3 r = reflect(ray,n);
    float shine = max(0.0,dot(r,normalize(vec3(0.25,0.44,-0.73))));
    float sweep = 0.31*sin(7.12*p.x+3.16*p.y-2.0*t);
    vec2 comb = vec2(16.3*p.x+1.42*sin(8.4*p.y-5.0*t),28.6*p.y-16.0*t);
    float ribbon = sin(comb.y+sin(1.82*comb.x+sweep)+1.11*sin(1.92*28.6*p.y-31.0*t+sin(comb.x)));
    float mist = smoothstep(0.7,0.96,sin(2.34*28.6*p.y-37.0*t+sin(2.91*comb.x)+1.62*ribbon));
    float turbulence = sin(14.2*p.x+t+sin(32.0*p.y-TAU*3.0*h))*sin(19.0*p.y-10.0*t);
    float speckle = sin(93.0*p.y-51.0*t+3.45*sin(31.0*p.x-2.0*t))*sin(58.0*p.x+1.25*sin(44.0*p.y-22.0*t));
    float froth = smoothstep(0.043,0.117,h+0.047*turbulence+0.027*speckle);
    // Flowing white water curls around the feet of each bank.
    float bank = abs(p.x+0.117*sin(3.16*p.y))+0.051*speckle+0.127*turbulence;
    float shore = smoothstep(0.28,0.89,bank)*(1.0-smoothstep(1.68,3.11,bank));
    float wash = smoothstep(6.73,8.26,-p.y)*(1.0-smoothstep(1.27,3.18,bank))+shore;
    vec3 water = mix(vec3(0.007,0.126,0.206),vec3(0.012,0.556,0.574),0.54+3.92*h-0.194*n.z);
    water += vec3(0.051,0.122,0.109)*(turbulence+0.54*speckle);
    water += vec3(0.79,0.81,0.59)*pow(shine,26.0)*(0.47+0.27*speckle);
    water += vec3(0.37,0.49,0.38)*(0.11*ribbon+0.23*mist*(0.49+froth));
    water += vec3(0.66,0.51,0.24)*pow(max(0.0,dot(r,normalize(vec3(0.31,0.14,-0.61)))),58.0)*(0.57+0.37*ribbon);
    water += vec3(0.79,0.71,0.51)*foam*smoothstep(0.081,0.112,h+0.027*turbulence+0.014*speckle);
    float foamLine = smoothstep(0.44,0.91,bank+0.174*speckle+0.089*ribbon);
    float surge = 0.91*exp(-1.97*abs(7.71+p.y+0.23*turbulence+0.31*speckle));
    float lace = 0.64+0.21*speckle+0.14*ribbon;
    water = mix(water,vec3(1.0,0.967,0.843),foam*clamp(0.97*foamLine*lace+surge,0.0,1.0)*(1.0-smoothstep(1.63,3.21,bank)));
    return mix(water,vec3(1.0,0.95,0.78),clamp(foam*(0.18+wash)*froth,0.0,1.0));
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
    float phi = t*TAU;
    vec3 eye = rigEye(vec3(0.0),6.35);
    vec3 ray = rigRay(coord,1.13,0.0);
    Hit h = Hit(35.0,vec3(0.0,1.0,0.0),0.0,0.0,0.0);
    // The surface hides all submerged roots before the banks are traced.
    float surfaceDist = 50.0;
    if (ray.y< -0.01 && eye.y> -2.1) {
        surfaceDist = (-2.1-eye.y)/ray.y;
        surfaceDist += crest(eye.xz+ray.xz*surfaceDist,phi)/ray.y;
        if (surfaceDist>0.01 && surfaceDist<h.dist) {
            h.dist = surfaceDist;
            h.surface = -1.0;
        }
    }
    h = beak(h,eye,ray);
    h = ropeBridge(h,eye-vec3(0.0,-0.084,0.693),ray);
    h = riverBank(h,eye,ray);
    h = canopy(h,eye,ray);
    h = silverCrest(h,eye,ray);
    h = roost(h,eye,ray,phi);
    // A stream of jewel-like pollen rises past the high branches.
    if (overlaps(h.dist,eye,ray,vec3(-1.75,-0.91,-9.5),vec3(1.87,4.43,-6.76))) {
        for (int i=0; i<30; i++) {
            float j = float(i);
            float a = seed(vec2(18.0,j));
            float horizontal = -1.25+2.92*seed(vec2(j,86.0));
            if (abs((horizontal-eye.x)*ray.z+(8.14+eye.z)*ray.x)>0.095+1.181*abs(ray.x)) { continue; }
            float b = seed(vec2(j,93.0));
            float u = fract(t+b);
            float r = (0.022+0.071*a)*smoothstep(0.0,0.16,u)*(1.0-smoothstep(0.86,1.0,u));
            vec3 bead = vec3(horizontal,-0.76+4.98*u,-9.32+2.36*b);
            if (r>0.00001) { h = fruit(h,eye,ray,bead,r,0.03+0.89*a,0.0); }
        }
    }
    // Foam rises off the falls and the broad wave crests pass underneath.
    if (overlaps(h.dist,eye,ray,vec3(-0.85,-2.28,-7.49),vec3(1.28,-0.88,-5.63))) {
        for (int i=0; i<41; i++) {
            float j = float(i);
            float a = seed(vec2(81.0,j));
            if (abs((-0.71+1.83*a-eye.x)*ray.z+(6.62+eye.z)*ray.x)>0.066+0.73*abs(ray.x)) { continue; }
            float b = seed(vec2(j,72.0));
            float u = fract(t*2.0+b);
            float size = 0.062*sin(3.14159265*u)*(0.23+0.75*b);
            vec3 drop = vec3(-0.71+1.83*a,-2.15+u*1.14,-7.33+1.03*b+0.38*u);
            h = fruit(h,eye,ray,drop,max(size,0.00001),0.79,3.0);
        }
    }
    // A far sill at the head of the rapids, seen under the bridge.
    if (ray.z< -0.01 && eye.y> -2.09) {
        float falls = (-8.41-eye.z)/ray.z;
        if (falls>0.01 && falls<h.dist) {
            vec3 shelf = eye+ray*falls;
            float crestY = -1.309+0.065*sin(6.7*shelf.x)+0.029*sin(19.4*shelf.x+0.83)-1.22*smoothstep(1.03,2.39,abs(shelf.x));
            if (shelf.y<crestY && shelf.y> -2.095+crest(shelf.xz,phi)) {
                float flow = shelf.y*17.0+phi*8.0;
                float channel = 31.0*shelf.x+0.62*cos(flow+9.0*shelf.x);
                float splash = sin(3.18*channel+1.17*sin(7.3*channel+flow))*cos(flow+0.33*channel);
                float stream = 0.322*sin(channel)+0.123*splash+0.437*sin(0.094*channel);
                vec3 fallsColor = mix(vec3(0.018,0.174,0.217),vec3(0.427,0.784,0.671),0.61+0.47*stream);
                float froth = smoothstep(0.11,0.97,0.33+stream+0.18*splash);
                float plume = 1.0-smoothstep(-2.19,-1.51,shelf.y+0.143*splash);
                vec3 white = mix(vec3(0.661,0.83,0.841),vec3(1.0,0.962,0.81),plume);
                float edge = 1.0-smoothstep(0.0,0.078,abs(crestY-shelf.y));
                return mix(fallsColor,white,clamp(foam*(0.63*froth+plume+0.49*edge),0.0,1.0));
            }
        }
    }
    if (h.surface<0.0) {
        return mix(river(eye,ray,phi,surfaceDist),vec3(0.091,0.354,0.394),smoothstep(10.0,33.0,surfaceDist));
    }
    if (h.dist<34.0) { return varnish(h,eye,ray); }
    vec3 sky = mix(vec3(0.723,0.927,1.0),vec3(0.005,0.326,0.834),smoothstep(-0.23,0.51,ray.y));
    float cloud = 0.64*sin(18.0*ray.y+sin(8.0*ray.x-phi))+0.23*sin(49.0*ray.y+2.1*sin(19.0*ray.x-2.0*phi));
    float detail = sin(137.0*ray.x-9.0*phi+sin(142.0*ray.y))*sin(181.0*ray.y);
    float folds = sin(97.0*ray.x-6.0*phi+3.0*sin(32.0*ray.y))*cos(74.0*ray.y);
    sky = mix(sky,vec3(1.0,0.94,0.804),smoothstep(0.26,0.96,cloud+0.071*detail+0.17*folds));
    float ridge = 0.038+0.022*sin(21.0*ray.x+1.72*sin(7.4*ray.x))+0.084*cos(5.7*ray.x+1.11*sin(19.3*ray.x))+0.013*sin(97.0*ray.x)+0.014*cos(131.0*ray.x);
    float crag = sin(134.0*ray.x+sin(36.0*ray.y))*sin(84.0*ray.x+0.31*sin(95.0*ray.y));
    crag += 0.53*sin(22.0*ray.y+2.72*sin(63.0*ray.x))+0.35*sin(133.0*ray.y+0.81*sin(178.0*ray.x));
    vec3 hills = mix(vec3(0.114,0.31,0.367),vec3(0.336,0.598,0.607),0.49+0.24*crag);
    hills += vec3(0.31,0.28,0.062)*smoothstep(ridge-0.07,ridge,ray.y);
    vec3 world = mix(hills,sky,smoothstep(ridge-0.009,ridge+0.012,ray.y));
    return mix(vec3(0.091,0.354,0.394),world,smoothstep(-0.052,0.181,ray.y));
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
