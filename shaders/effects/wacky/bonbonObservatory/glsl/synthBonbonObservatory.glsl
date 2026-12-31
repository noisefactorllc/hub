#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float drift;
uniform float gloss;
uniform float cheeks;
uniform float sprinkles;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;

struct Hit {
    float depth;
    vec3 normal;
    vec3 tint;
    float material;
    vec3 local;
};

vec3 rig(vec3 v) {
    return vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v));
}

float dice(float i) {
    uint v = uint(int(floor(i))) * 2246822519u;
    v = (v ^ (v >> 16u))*3266489917u;
    return float(v ^ (v >> 13u))*2.32830643654e-10;
}

float stripe(float p, float size) {
    return 1.0-smoothstep(size,size+0.016,abs(p));
}

float grain(vec2 p) {
    vec2 f = fract(p);
    float k = floor(p.x)+floor(p.y)*2731.0;
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(dice(k),dice(k+1.0),u.x),mix(dice(k+2731.0),dice(k+2732.0),u.x),u.y);
}

vec3 jelly(float k) {
    if (k < 0.17) { return vec3(1.0,0.12,0.49); }
    if (k < 0.32) { return vec3(1.0,0.41,0.09); }
    if (k < 0.49) { return vec3(0.035,0.82,0.91); }
    if (k < 0.68) { return vec3(0.91,0.19,0.56); }
    if (k < 0.79) { return vec3(1.0,0.74,0.15); }
    if (k < 0.86) { return vec3(0.51,0.78,0.19); }
    return vec3(0.52,0.25,0.71);
}

Hit gum(Hit h, vec3 eye, vec3 ray, vec3 center, vec3 axes, vec3 tint, float material) {
    vec3 q = (center-eye)/axes;
    vec3 dir = ray/axes;
    float inv = 1.0/dot(dir,dir);
    float b = dot(q,dir)*inv;
    vec3 off = q-b*dir;
    float span = 1.0-dot(off,off);
    if (span <= 0.0) { return h; }
    float d = b-sqrt(max(span*inv,0.0));
    if (d < 0.001 || d >= h.depth) { return h; }
    vec3 n = d*dir-q;
    return Hit(d,normalize(n/axes),tint,material,n);
}

vec3 glaze(vec3 tint, vec3 n, vec3 ray, vec3 sun) {
    float light = dot(n,sun);
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    vec3 r = reflect(ray,n);
    vec3 col = mix(tint*vec3(0.38,0.16,0.42)+vec3(0.13,0.012,0.121),tint,smoothstep(-0.54,0.63,light+0.19*n.y));
    col += vec3(0.18,0.20,0.21)*smoothstep(0.38,1.0,light);
    float strip = smoothstep(0.38,0.93,r.y-0.33*r.x)*smoothstep(-0.7,0.62,r.z);
    float spot = pow(max(0.0,dot(r,sun)),16.0);
    float rim = smoothstep(-0.09,0.89,n.y)*edge;
    col += gloss*vec3(0.79,0.82,0.95)*(strip*0.46+spot*0.85+0.75*rim);
    col += vec3(0.43,0.11,0.31)*smoothstep(0.51,1.0,-r.y)*edge;
    return col;
}
// A softbox highlight, a low fill and translucent body color in the glaze.
vec3 polished(vec3 base, Hit h, vec3 ray) {
    vec3 r = reflect(ray,h.normal);
    float facing = clamp(-dot(ray,h.normal),0.0,1.0);
    float rim = 1.0-facing;
    float lit = smoothstep(-0.7,0.2,h.normal.y+0.3*h.normal.x);
    // A studio softbox, its smaller fill and light carried through the candy.
    vec2 q = r.xy-vec2(-0.36,0.61);
    vec2 pane = max(abs(vec2(q.x+0.22*q.y,q.y))-vec2(0.20,0.11),vec2(0.0));
    float box = (1.0-smoothstep(0.0,0.075,length(pane)))*(0.72+0.9*q.y);
    float fill = 1.0-smoothstep(0.05,0.30,length(r.xy-vec2(0.67,0.05)));
    float glow = smoothstep(0.15,1.0,-0.72*h.normal.y+0.38*h.normal.x+0.35*facing);
    vec3 sky = mix(vec3(0.99,0.47,0.52),vec3(0.36,0.60,0.99),smoothstep(-0.46,0.46,r.y));
    vec3 col = base*(0.79+0.24*lit);
    col += base*base*vec3(0.44,0.33,0.38)*glow;
    col += (0.16+0.22*gloss)*sky*(0.16*lit+0.80*rim*rim);
    col += gloss*vec3(1.0,0.95,0.93)*(0.78*box+0.13*fill);
    return col;
}

// Irregular clusters of four-point glints on the confection's surface.
float dust(vec2 p, float density) {
    vec2 c = floor(p);
    float id = c.x+53.0*c.y;
    vec2 v = fract(p)-vec2(0.203)-0.594*vec2(dice(id),dice(id+289.0));
    float l = length(v);
    float size = 0.054+0.126*dice(id+11.0);
    float tail = max(0.0,1.0-2.86*l);
    float star = 1.0-smoothstep(0.009,0.049,min(abs(v.x),abs(v.y)));
    return smoothstep(1.0-density,1.043-density,dice(id+341.0))*(0.87*tail*star+0.68*(1.0-smoothstep(0.0,size,l)));
}

vec3 gild(vec3 base, vec2 p, float seed) {
    float soft = grain(p*vec2(2.7,1.9)+vec2(seed));
    float level = fract(p.y*2.455);
    float scallop = 0.5+0.5*cos(TAU*7.0*p.x);
    float hem = 0.885-0.105*scallop*scallop;
    float icing = smoothstep(hem-0.018,hem+0.018,level);
    float under = smoothstep(hem-0.17,hem,level)*(1.0-icing);
    vec3 cream = mix(vec3(1.0,0.87,0.88),vec3(1.0,0.93,0.80),dice(seed*17.0));
    vec3 col = base*vec3(1.03,0.97,1.03)+vec3(0.078,0.030,0.058)*(0.6+soft);
    col *= 1.0-0.19*under;
    col = mix(col,cream*(0.80+0.20*smoothstep(hem,1.0,level)),0.86*icing);
    // Rounded sprinkles pressed into the plaster between the icing hems.
    vec2 spot = p*vec2(14.0,13.0);
    float id = floor(spot.x)+97.0*floor(spot.y)+seed;
    vec2 v = fract(spot)-vec2(0.5)-0.28*vec2(dice(id)-0.5,dice(id+31.0)-0.5);
    float bead = (1.0-smoothstep(0.12,0.17,length(v*vec2(1.0,1.6))))*step(0.80,dice(id+7.0));
    return mix(col,jelly(dice(id+3.0)),0.62*bead*(1.0-icing));
}
Hit drum(Hit h, vec3 eye, vec3 ray, vec3 c, float r, float height, vec3 tint, float style) {
    vec3 v = c-eye;
    float a = max(dot(ray.xz,ray.xz),0.000001);
    float crossZ = ray.x*v.z-ray.z*v.x;
    float delta = r*r*a-crossZ*crossZ;
    if (delta <= 0.0) { return h; }
    float d = (dot(ray.xz,v.xz)-sqrt(max(0.0,delta)))/a;
    vec3 p = ray*d-v;
    if (d < 0.001 || d >= h.depth || abs(p.y)>height) { return h; }
    vec3 n = vec3(p.x/r,0.0,p.z/r);
    return Hit(d,n,tint,style,vec3(n.x,p.y/height,n.z));
}

// Upper and lower rolled rims meet the glazed wall of the turret.
Hit turret(Hit h0, vec3 eye, vec3 ray, vec3 c, float r, float height, vec3 tint, vec3 roof) {
    Hit h = h0;
    vec3 v = c-eye;
    if (abs(ray.x*v.z-ray.z*v.x)>1.21*r || abs(ray.y*v.z-ray.z*v.y)>height+1.46*r) { return h; }
    h = drum(h,eye,ray,c,r,height,tint,2.0);
    vec3 eave = c+vec3(0.0,height,0.0);
    h = gum(h,eye,ray,eave,vec3(1.17,0.22,1.17)*r,tint,3.0);
    h = gum(h,eye,ray,eave+vec3(0.0,0.21*r,0.0),vec3(1.04,0.84,1.04)*r,roof,4.0);
    h = gum(h,eye,ray,c-vec3(0.0,height,0.0),vec3(1.081,0.181,1.081)*r,roof,3.0);
    return h;
}

vec3 enamel(Hit h, vec3 ray, float flecks) {
    vec3 n = h.normal;
    vec3 tint = h.tint;
    float u = atan(h.local.x,h.local.z+0.000001)/TAU;
    float v = h.local.y;
    vec2 p = vec2(u,v);
    vec3 r = reflect(ray,n);
    vec3 sun = normalize(vec3(-0.66,0.65,0.36));
    vec3 col = glaze(tint,n,ray,sun);
    float wall = 0.0;
    if (h.material==2.0 || h.material==6.0 || h.material==7.0) {
        float arc = abs(fract(9.0*u+0.5)-0.5);
        float bend = length(vec2(arc,max(0.0,0.67*v-0.151)));
        float jamb = smoothstep(0.279,0.324,bend);
        float glow = 1.0-smoothstep(-0.8,0.9,v);
        vec3 glass = mix(vec3(0.36,0.36,0.70),vec3(0.98,0.60,0.58),0.72*glow);
        glass += vec3(0.076,0.51,0.75)*stripe(arc-0.18,0.018);
        glass += vec3(0.75,0.217,0.179)*stripe(v+0.37,0.028);
        if (h.material == 7.0) { jamb = 1.0; }
        col = mix(glass,col,jamb);
        col += vec3(0.51,0.265,0.197)*stripe(bend-0.326,0.009);
        col += vec3(0.25,0.11,0.153)*stripe(abs(v)-0.83,0.05);
        col *= 0.95-0.18*pow(abs(v),4.0);
        wall = 1.0;
    }
    if (h.material==4.0) {
        float border = 1.0-smoothstep(-0.28,0.07,v);
        col = mix(col,mix(tint,vec3(0.06,0.87,0.873),0.59),border*0.84);
        col += stripe(v+0.21,0.017)*vec3(0.52,0.28,0.15);
    }
    if (h.material==3.0) {
        col += vec3(0.27,0.11,0.12)*stripe(v-0.263,0.063);
    }
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    float light = smoothstep(0.65,1.0,r.z*0.71+r.y*0.6-r.x*0.415);
    col += gloss*vec3(0.91,0.801,0.979)*light;
    col += vec3(0.078,0.503,0.617)*gloss*pow(edge,2.0);
    col += vec3(0.42,0.086,0.168)*smoothstep(0.7,0.96,-r.y);
    vec2 cell = p*vec2(24.0,4.73);
    float code = floor(cell.x)+57.0*floor(cell.y);
    float size = dice(code+481.0);
    vec2 center = 0.22*vec2(sin(code*4.72),cos(code));
    vec2 q = fract(cell)-vec2(0.5)-center;
    q.y += q.x*(size-0.5);
    float l = length(q*vec2(1.02,1.25+wall));
    float d = (0.12+0.15*size)*flecks;
    vec3 sweet = jelly(dice(code))*(0.69+0.88*smoothstep(-0.125,0.13,q.y));
    sweet += vec3(0.71)*stripe(length(q-vec2(-0.047,0.061)),0.025);
    col = mix(col,sweet,(1.0-smoothstep(d,d+0.015,l))*smoothstep(0.27,0.36,size));
    return col;
}

vec3 wrapEye(vec3 eye, vec3 ray, vec3 center, float width) {
    float slope = ray.x/max(0.12,abs(ray.z));
    float x = eye.x+abs(center.z-eye.z)*slope-center.x;
    return eye-vec3(width*floor(x/width+0.5),0.0,0.0);
}

// A turned golden support flaring into the two balcony rims.
Hit support(Hit h, vec3 eye, vec3 ray, vec3 c, vec3 gold) {
    vec3 q = eye-c;
    vec3 curvature = vec3(1.0,-0.139,1.0);
    float a = dot(ray,ray*curvature);
    float b = dot(ray,q*curvature);
    float surface = dot(q,q*curvature)-0.0164;
    float delta = b*b-a*surface;
    if (delta<=0.0 || abs(a)<0.000001) { return h; }
    float d = (-b-sqrt(delta))/a;
    vec3 p = q+d*ray;
    if (d<=0.001 || d>=h.depth || abs(p.y)>0.539) { return h; }
    vec3 n = normalize(p*curvature);
    return Hit(d,n,gold,15.0,vec3(n.x,p.y/0.539,n.z));
}

// Recess the cylindrical lantern panes behind a scalloped turquoise shell.
Hit lanternDome(Hit h, vec3 eye, vec3 ray, vec3 c, vec3 tint) {
    Hit shell = gum(h,eye,ray,c,vec3(0.431,0.462,0.431),tint,16.0);
    if (shell.depth>=h.depth) { return h; }
    vec3 p = shell.local;
    float arc = fract(5.0*atan(p.x,p.z+0.000001)/TAU+0.121)-0.5;
    float distanceToTrim = length(vec2(arc,max(0.0,p.y-0.326)));
    if (distanceToTrim>0.383) { return shell; }
    Hit glass = gum(h,eye,ray,c,vec3(0.386,0.408,0.386),tint,9.0);
    if (glass.depth<h.depth) { return glass; }
    return Hit(shell.depth,shell.normal,vec3(0.204,0.385,0.688),16.0,p);
}

Hit balcony(Hit prior, vec3 view, vec3 ray, float x, vec3 gold, vec3 teal, vec3 pink) {
    Hit h = prior;
    if (abs((x-view.x)*ray.z-(-4.24-view.z)*ray.x)<0.553) {
        h = support(h,view,ray,vec3(x,0.119,-4.24),gold);
        h = drum(h,view,ray,vec3(x,-1.086,-4.24),0.39,0.572,pink,6.0);
        h = gum(h,view,ray,vec3(x,-0.54,-4.24),vec3(0.485,0.138,0.475),gold,3.0);
        h = gum(h,view,ray,vec3(x,-0.468,-4.24),vec3(0.411,0.134,0.409),pink,3.0);
        h = drum(h,view,ray,vec3(x,0.878,-4.24),0.412,0.18,pink,7.0);
        h = gum(h,view,ray,vec3(x,0.757,-4.24),vec3(0.44,0.189,0.434),gold,3.0);
        h = gum(h,view,ray,vec3(x,0.996,-4.24),vec3(0.541,0.132,0.544),gold,3.0);
        h = drum(h,view,ray,vec3(x,1.113,-4.24),0.409,0.112,teal,6.0);
        h = lanternDome(h,view,ray,vec3(x,1.198,-4.24),teal);
        h = gum(h,view,ray,vec3(x,1.173,-4.24),vec3(0.433,0.039,0.433),pink,3.0);
        h = gum(h,view,ray,vec3(x,1.664,-4.24),vec3(0.124,0.026,0.127),teal,3.0);
        h = gum(h,view,ray,vec3(x,1.641,-4.24),vec3(0.079,0.041,0.081),pink,3.0);
        h = gum(h,view,ray,vec3(x,1.103,-4.24),vec3(0.493,0.017,0.493),teal,3.0);
        h = gum(h,view,ray,vec3(x,0.881,-4.24),vec3(0.474,0.031,0.461),pink,3.0);
        h = gum(h,view,ray,vec3(x,0.619,-4.24),vec3(0.296,0.117,0.33),gold,3.0);
        h = gum(h,view,ray,vec3(x,-0.345,-4.24),vec3(0.234,0.113,0.276),gold,3.0);
        h = gum(h,view,ray,vec3(x,-0.598,-4.24),vec3(0.468,0.024,0.468),pink,3.0);
        vec3 anchor = vec3(x,1.073,-4.24)-view;
        float edge = abs(anchor.x*ray.z-anchor.z*ray.x);
        float top = abs(anchor.y*ray.z-anchor.z*ray.y);
        float base = abs((anchor.y-1.542)*ray.z-anchor.z*ray.y);
        float range = 0.084*abs(ray.z)+0.51*abs(ray.y);
        if (edge<0.512 && min(top,base)<range) {
            for (int j = 0; j < 15; j++) {
                float angle = TAU*float(j)/15.0;
                vec3 p = vec3(x+0.441*cos(angle),1.073,-4.24+0.441*sin(angle));
                if (top<range) { h = gum(h,view,ray,p,vec3(0.047,0.082,0.047),jelly(dice(float(j))),1.0); }
                if (base<range) { h = gum(h,view,ray,p-vec3(0.0,1.542,0.0),vec3(0.061),jelly(dice(float(j)+4.0)),1.0); }
            }
        }
    }
    return h;
}

Hit observatory(Hit prior, vec3 eye, vec3 ray, float t, float width) {
    vec3 view = wrapEye(eye,ray,vec3(0.076,0.0,-4.24),width);
    float x = 0.179;
    vec3 gold = vec3(1.0,0.472,0.036);
    vec3 teal = vec3(0.049,0.784,0.971);
    vec3 pink = vec3(0.932,0.17,0.412);
    Hit h = prior;
    h = balcony(h,view,ray,x,gold,teal,pink);
    // A smaller glass lantern across the garden rises behind the procession.
    float scale = 0.81;
    vec3 lamp = vec3(0.461*width,0.036,-4.26);
    vec3 smallEye = (wrapEye(eye,ray,lamp,width)-lamp)/scale+vec3(0.0,0.0,-4.24);
    Hit lantern = h;
    lantern.depth = h.depth/scale;
    lantern = balcony(lantern,smallEye,ray,0.0,vec3(1.0,0.61,0.102),vec3(0.064,0.96,0.81),vec3(0.704,0.14,0.761));
    if (lantern.depth < h.depth/scale) {
        h = lantern;
        h.depth *= scale;
    }
    // Floating companions at alternating heights pass in front of the domes.
    for (int visitor = 0; visitor < 3; visitor++) {
        float i = float(visitor);
        vec3 center = vec3(width*(0.247+0.266*i),0.199-0.557*cos(2.79*i)+0.066*sin(2.0*t+i),-3.031-0.133*i);
        if (visitor == 1) { center.y -= 0.427; }
        vec3 frontEye = wrapEye(eye,ray,center,width);
        vec3 v = center-frontEye;
        vec3 nearRay = v-ray*dot(ray,v);
        if (dot(nearRay,nearRay)>0.41) { continue; }
        vec3 candy = mix(vec3(0.986,0.279,0.483),vec3(0.518,0.134,0.68),0.39*i);
        if (visitor == 1) { candy = vec3(1.0,0.484,0.692); }
        float size = 0.199+0.052*sin(1.82*i);
        h = gum(h,frontEye,ray,center,size*vec3(1.0,0.97,0.91),candy,10.0);
        vec3 belly = center-vec3(0.0,1.13*size,0.025);
        h = gum(h,frontEye,ray,belly,size*vec3(0.677,0.793,0.62),candy,4.0);
        h = gum(h,frontEye,ray,belly+size*vec3(0.0,-0.08,0.404),size*vec3(0.54,0.493,0.27),vec3(0.997,0.709,0.229),3.0);
        for (int wing = 0; wing < 2; wing++) {
            float signX = float(wing)*2.0-1.0;
            vec3 offset = center+size*vec3(signX*0.616,0.76,-0.18);
            h = gum(h,frontEye,ray,offset,size*vec3(0.338,0.475,0.31),candy,1.0);
            h = gum(h,frontEye,ray,offset+vec3(0.0,0.015,0.196*size),size*vec3(0.209,0.343,0.166),gold,3.0);
            vec3 fin = belly+size*vec3(signX*0.701,0.187+0.194*sin(t+i+signX),0.031);
            h = gum(h,frontEye,ray,fin,size*vec3(0.421,0.191,0.241),pink,1.0);
            h = gum(h,frontEye,ray,belly+size*vec3(signX*0.388,-0.638,0.143),size*vec3(0.342,0.239,0.338),candy,1.0);
        }
    }
    vec3 lollipop = vec3(0.424,0.052+0.055*sin(t+0.57),-3.418);
    vec3 nearView = wrapEye(eye,ray,lollipop,width);
    h = gum(h,nearView,ray,lollipop,vec3(0.094),teal,12.0);
    h = gum(h,nearView,ray,lollipop-vec3(0.0,0.111,0.027),vec3(0.007,0.094,0.007),gold,1.0);
    vec3 fruit = vec3(0.429,-0.214,-3.597);
    h = gum(h,nearView,ray,fruit,vec3(0.126,0.122,0.107),vec3(0.978,0.601,0.057),13.0);
    h = gum(h,nearView,ray,fruit-vec3(0.098,0.029,0.023),vec3(0.119,0.058,0.055),vec3(0.198,0.533,0.16),5.0);
    h = gum(h,nearView,ray,fruit+vec3(0.042,-0.107,0.014),vec3(0.071,0.044,0.052),pink,1.0);
    vec3 floaty = vec3(-0.211,0.172+0.062*sin(t),-3.36);
    vec3 faceView = wrapEye(eye,ray,floaty,width);
    h = gum(h,faceView,ray,floaty,vec3(0.301,0.303,0.244),vec3(1.0,0.41,0.612),10.0);
    // A pear-shaped body, bent arms and little tucked feet below the floating head.
    vec3 body = floaty+vec3(0.0,-0.401,0.003);
    vec3 rose = vec3(0.917,0.097,0.301);
    vec3 glove = vec3(1.0,0.886,0.59);
    h = gum(h,faceView,ray,body,vec3(0.143,0.188,0.121),rose,1.0);
    h = gum(h,faceView,ray,body+vec3(0.0,-0.015,0.078),vec3(0.102,0.111,0.074),glove,17.0);
    h = gum(h,faceView,ray,body+vec3(-0.141,0.029,0.021),vec3(0.076,0.055,0.061),rose,1.0);
    h = gum(h,faceView,ray,body+vec3(-0.21,0.075,0.071),vec3(0.043,0.077,0.042),pink,1.0);
    h = gum(h,faceView,ray,body+vec3(-0.229,0.147,0.104),vec3(0.061,0.062,0.059),glove,17.0);
    h = gum(h,faceView,ray,body+vec3(-0.18,0.131,0.135),vec3(0.026,0.035,0.031),glove,17.0);
    h = gum(h,faceView,ray,body+vec3(0.147,0.021,0.021),vec3(0.073,0.066,0.066),rose,1.0);
    h = gum(h,faceView,ray,body+vec3(0.192,-0.039,0.046),vec3(0.044,0.085,0.051),pink,1.0);
    h = gum(h,faceView,ray,body+vec3(0.197,-0.097,0.092),vec3(0.059,0.071,0.056),glove,17.0);
    h = gum(h,faceView,ray,body+vec3(0.154,-0.078,0.117),vec3(0.028,0.031,0.024),glove,17.0);
    h = gum(h,faceView,ray,body+vec3(-0.097,-0.136,0.052),vec3(0.074,0.053,0.093),pink,1.0);
    h = gum(h,faceView,ray,body+vec3(0.092,-0.149,0.051),vec3(0.071,0.063,0.088),pink,1.0);
    h = gum(h,faceView,ray,body+vec3(-0.097,-0.164,0.081),vec3(0.073,0.025,0.091),gold,1.0);
    h = gum(h,faceView,ray,body+vec3(0.092,-0.183,0.08),vec3(0.071,0.027,0.081),gold,1.0);
    h = gum(h,faceView,ray,floaty+vec3(0.025,0.286,0.0),vec3(0.055,0.058,0.053),pink,1.0);
    vec3 violet = vec3(0.101,-0.791,-3.063);
    vec3 front = wrapEye(eye,ray,violet,width);
    h = gum(h,front,ray,violet,vec3(0.189,0.188,0.155),vec3(0.752,0.22,0.676),11.0);
    h = gum(h,front,ray,violet+vec3(-0.108,0.006,0.0),vec3(0.108,0.061,0.104),pink,1.0);
    h = gum(h,front,ray,violet-vec3(0.0,0.198,0.0),vec3(0.121,0.116,0.112),teal,4.0);
    h = gum(h,front,ray,violet+vec3(-0.096,-0.282,0.058),vec3(0.076,0.043,0.072),gold,1.0);
    h = gum(h,front,ray,violet+vec3(0.085,-0.285,0.056),vec3(0.073,0.04,0.081),gold,1.0);
    h = gum(h,front,ray,violet+vec3(0.112,-0.13,0.075),vec3(0.046,0.079,0.058),pink,1.0);
    h = gum(h,front,ray,violet+vec3(0.047,0.158,0.014),vec3(0.056,0.067,0.063),pink,1.0);
    h = gum(h,front,ray,violet+vec3(-0.063,-0.129,0.065),vec3(0.049,0.052,0.058),pink,1.0);
    // Darker fruit behind the gilded stem separates its contour from the bright garden.
    vec3 spray = vec3(-0.044,0.025,-4.017);
    vec3 rearView = wrapEye(eye,ray,spray,width);
    if (abs((spray.x-rearView.x)*ray.z-(spray.z-rearView.z)*ray.x)<0.654) {
        for (int j = 0; j < 7; j++) {
            float i = float(j);
            vec3 bud = spray+vec3(0.139*cos(1.866*i),0.143*(i-3.0),-0.226+0.057*sin(i));
            vec3 tone = mix(vec3(0.023,0.178,0.197),vec3(0.509,0.082,0.263),dice(73.0*i));
            h = gum(h,rearView,ray,bud,vec3(0.198,0.147,0.16),tone,5.0);
            h = gum(h,rearView,ray,bud+vec3(0.017,-0.061,0.129),vec3(0.064),jelly(dice(83.0*i)),1.0);
        }
    }
    // A loose spray of waxy leaves curls around the lollipop and golden column.
    if (abs((fruit.x-nearView.x)*ray.z-(fruit.z-nearView.z)*ray.x)<0.46) {
        for (int j = 0; j < 8; j++) {
            float i = float(j);
            float u = 0.16+0.084*sin(2.39*i);
            vec3 center = fruit+vec3(u,0.102*i,-0.225-0.089*sin(3.31*i));
            vec3 leaf = mix(vec3(0.023,0.39,0.224),vec3(0.414,0.633,0.096),dice(i+105.0));
            h = gum(h,nearView,ray,center,vec3(0.133,0.064+0.081*dice(i+311.0),0.099),leaf,5.0);
            h = gum(h,nearView,ray,center+vec3(-0.093,0.063,0.041),vec3(0.073),jelly(dice(i+181.0)),1.0);
        }
    }
    return h;
}

Hit garden(Hit prior, vec3 eye, vec3 ray, float t, float width) {
    Hit h = prior;
    for (int j = 0; j < 15; j++) {
        float i = float(j);
        float x = (i-7.0)*width/15.0;
        float y = 0.413+0.803*dice(i+91.0);
        float z = -5.099-0.67*dice(i+13.0);
        vec3 c = vec3(x,y*0.5-0.8,z);
        vec3 view = wrapEye(eye,ray,c,width);
        if (abs((x-view.x)*ray.z-(z-view.z)*ray.x)<0.735) {
            h = turret(h,view,ray,c,0.374,y*0.5+0.83,jelly(dice(i)),jelly(dice(i+41.0)));
            float altitude = view.y*ray.z+(z+0.516-view.z)*ray.y;
            float band = 0.431*abs(ray.z)+0.352*abs(ray.y);
            for (int k = 0; k < 8; k++) {
                if (abs(0.176*(float(k)-2.0)*ray.z-altitude)>band) { continue; }
                float code = i*37.0+float(k)*19.0;
                float size = 0.096+0.274*dice(code+11.0);
                vec3 p = vec3(x+0.17*sin(code),0.176*(float(k)-2.0),z+0.516);
                vec3 leaf = mix(vec3(0.073,0.43,0.124),vec3(0.331,0.821,0.148),dice(code+13.0));
                h = gum(h,view,ray,p,vec3(0.59,1.16,0.68)*size,leaf,5.0);
                h = gum(h,view,ray,p+vec3(-0.037,0.112,0.19),vec3(size*0.291),jelly(dice(code+97.0)),1.0);
                h = gum(h,view,ray,p+vec3(0.124,0.0,0.12),vec3(size*0.618),jelly(dice(code+22.0)),1.0);
            }
        }
        float mark = 73.0*i;
        vec3 orb = vec3(x,0.837+1.07*dice(mark+18.0)+0.081*sin(t+mark),-3.824);
        h = gum(h,wrapEye(eye,ray,orb,width),ray,orb,vec3(0.051+0.135*dice(mark+3.0)),jelly(dice(mark+1.0)),1.0);
        vec3 stem = vec3(x,-1.407+0.26*dice(mark+37.0),-3.412+0.33*sin(mark));
        float edge = smoothstep(0.19,0.64,abs(x))*smoothstep(0.27,0.87,abs(abs(x)-0.461*width));
        vec3 front = wrapEye(eye,ray,stem,width);
        float low = (stem.y+0.509-front.y)*ray.z-(stem.z-front.z)*ray.y;
        if (abs((stem.x-front.x)*ray.z-(stem.z-front.z)*ray.x)<0.417 && abs(low)<0.779*abs(ray.z)+0.25*abs(ray.y)) {
            h = gum(h,front,ray,stem,vec3(0.16,0.249,0.246),jelly(dice(mark+6.0)),4.0);
            for (int l = 0; l < 6; l++) {
                float code = mark+7.0*float(l);
                float r = 0.047+0.127*dice(code+139.0);
                float height = dice(code+56.0)*edge;
                if (abs(low+(height-0.41)*ray.z)>0.259*abs(ray.z)+0.246*abs(ray.y)) { continue; }
                vec3 pos = stem+vec3(0.164*cos(code),height+0.099,0.067*sin(code));
                h = gum(h,front,ray,pos,vec3(r),jelly(dice(code+12.0)),1.0);
                h = gum(h,front,ray,pos-vec3(0.021,0.045,0.09),vec3(0.094,0.21,0.039),vec3(0.317,0.641,0.063),5.0);
            }
        }
    }
    // Low glazed mounds and paired leaves overlap the hanging fruit.
    if (eye.y+min(ray.y*h.depth,0.0) < -0.844) {
        for (int j = 0; j < 13; j++) {
            float index = float(j);
            float key = index*53.0;
            float x = (index-6.0)*width/13.0;
            float y = -1.981+0.108*dice(key+7.0);
            vec3 bed = vec3(x,y,-3.025+0.099*sin(index*4.62));
            vec3 view = wrapEye(eye,ray,bed,width);
            vec3 hue = mix(vec3(1.0,0.288,0.234),jelly(dice(key+48.0)),0.71);
            vec3 mound = bed-vec3(0.0,0.029,0.717);
            h = gum(h,wrapEye(eye,ray,mound,width),ray,mound,vec3(0.419,0.905,0.484),hue,4.0);
            if (abs((x-view.x)*ray.z-(bed.z-view.z)*ray.x)>0.571) { continue; }
            h = gum(h,view,ray,bed,vec3(0.403,0.723,0.519),hue,4.0);
            vec3 c = bed+vec3(0.061,0.731,0.067);
            h = gum(h,view,ray,c,vec3(0.201,0.116,0.221),jelly(dice(key+17.0)),4.0);
            h = gum(h,view,ray,c+vec3(-0.139,0.042,0.019),vec3(0.072,0.149,0.041),vec3(0.289,0.614,0.051),5.0);
            h = gum(h,view,ray,c+vec3(-0.077,0.063,0.102),vec3(0.047,0.119,0.054),vec3(0.492,0.753,0.096),5.0);
            h = gum(h,view,ray,c+vec3(-0.117,0.048,0.184),vec3(0.056),hue,1.0);
            for (int k = 0; k < 4; k++) {
                float code = key+float(k)*63.0;
                vec3 berry = c+vec3(-0.164+0.092*float(k),0.102*dice(code+31.0),0.242);
                h = gum(h,view,ray,berry,vec3(0.033+0.039*dice(code+19.0)),jelly(dice(code+77.0)),1.0);
            }
        }
    }
    if (h.depth>6.08) {
        for (int j = 0; j < 8; j++) {
            float index = float(j);
            vec3 c = vec3(width*index/8.0,0.454+0.943*dice(index*57.0),-7.639);
            vec3 view = wrapEye(eye,ray,c,width);
            h = gum(h,view,ray,c,vec3(0.578,1.097,0.601),jelly(dice(index+43.0)),4.0);
            h = gum(h,view,ray,c+vec3(0.221,1.011,0.0),vec3(0.184),jelly(dice(index+17.0)),1.0);
        }
    }
    return h;
}

vec3 mascot(Hit h, vec3 ray) {
    vec3 col = glaze(h.tint,h.normal,ray,normalize(vec3(-0.491,0.77,0.39)));
    vec2 p = h.local.xy;
    float side = 2.0*step(0.0,p.x)-1.0;
    vec2 q = vec2(abs(p.x)-0.461,p.y-0.038-side*0.089);
    if (h.material == 11.0) { q = p-vec2(0.407,0.31); }
    float d = length(q*vec2(1.0,0.79));
    vec3 ink = vec3(0.097,0.035,0.174);
    col = mix(col,ink,1.0-smoothstep(0.213,0.227,d));
    col = mix(col,vec3(1.0,0.971,0.919),1.0-smoothstep(0.194,0.206,d));
    vec2 pupil = q-vec2(-0.079*side,0.034);
    col = mix(col,ink,1.0-smoothstep(0.111,0.129,length(pupil)));
    col += vec3(0.947)*(1.0-smoothstep(0.022,0.037,length(pupil-vec2(-0.05,0.043))));
    if (h.material == 10.0) {
        float smile = length(vec2(abs(p.x)-0.066,p.y+0.118));
        col = mix(col,ink,stripe(smile-0.073,0.009)*(1.0-smoothstep(-0.158,-0.109,p.y)));
        col = mix(col,ink,stripe(length(p*vec2(1.0,1.729)),0.036));
        col = mix(col,vec3(1.0,0.188,0.366),0.71*cheeks*(1.0-smoothstep(0.108,0.229,length(vec2(abs(p.x)-0.518,p.y+0.347)))));
    }
    return col;
}

vec3 sceneColor(vec3 offset, vec2 p, float t) {
    float width = 3.613+0.69*drift;
    vec3 eye = 0.518*offset;
    if (drift>0.0) { eye.x += width*t/TAU; }
    vec3 ray = rig(normalize(vec3(p*(viewTanHalfFov/0.57735026919),-1.142)));
    Hit h = Hit(28.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    h = observatory(h,eye,ray,t,width);
    h = garden(h,eye,ray,t,width);
    vec3 sky = mix(vec3(0.973,0.276,0.456),vec3(0.193,0.139,0.379),smoothstep(-0.1,0.502,ray.y));
    if (h.material < 0.5) { return sky; }
    vec3 col = enamel(h,ray,sprinkles*(0.42+0.58*smoothstep(0.49,0.91,h.tint.r)));
    if (h.material==10.0 || h.material==11.0) {
        col = mascot(h,ray);
        float light = length((h.local.xy-vec2(-0.258,0.611))*vec2(0.781,1.42));
        col += gloss*vec3(0.861,0.713,0.627)*(1.0-smoothstep(0.057,0.173,light));
        float rim = smoothstep(0.58,0.978,length(h.local.xy));
        col = mix(col,polished(col,h,ray),0.904*rim);
        col += vec3(0.276,0.214,0.179)*smoothstep(0.617,0.976,h.normal.y-0.337*h.normal.x);
    } else if (h.material==12.0 || h.material==13.0) {
        float phaseU = atan(h.local.y,h.local.x+0.000001)/TAU;
        float radius = length(h.local.xy);
        float turn = 2.0*phaseU+3.796*radius;
        if (h.material==13.0) { turn = phaseU*3.0; }
        float braid = sin(turn*TAU);
        vec3 sugar = mix(h.tint,vec3(1.0,0.846,0.532),smoothstep(-0.089,0.117,braid));
        if (h.material==13.0) {
            sugar = mix(vec3(0.954,0.319,0.616),h.tint,smoothstep(-0.057,0.073,braid));
        }
        col = glaze(sugar,h.normal,ray,normalize(vec3(-0.51,0.672,0.62)));
        col *= 0.781+0.236*smoothstep(-0.42,0.78,cos(turn*TAU+0.89));
        col = polished(col,h,ray);
    } else if (h.material==5.0) {
        vec2 q = h.local.xy;
        float vein = stripe(q.x+0.132*sin(3.44*q.y),0.017);
        float rib = stripe(fract(5.0*q.y-2.23*abs(q.x))-0.51,0.063);
        col = col*vec3(0.631,0.847,0.674)+vec3(0.207,0.227,0.044)*(0.614*vein+0.393*rib);
    } else if (h.material==2.0 || h.material==6.0) {
        vec2 wall = vec2(atan(h.local.x,h.local.z+0.000001)*0.311,h.local.y);
        col = gild(col,wall,8.0);
        col += vec3(0.643,0.417,0.213)*dust(wall*15.0,0.157);
    } else {
        col = polished(col,h,ray);
    }
    if (h.material == 7.0) {
        float k = atan(h.local.x,h.local.z+0.000001)/TAU;
        float glow = stripe(abs(h.local.y)-0.436,0.034);
        float shine = 0.061*cos(16.0*k+2.193*h.local.y);
        float filigree = stripe(fract(10.0*k+0.52*h.local.y)-0.5,0.052);
        col = mix(col,col*vec3(0.306,0.38,0.457),0.64*smoothstep(0.033,0.71,abs(h.local.y)));
        col += vec3(0.549,0.244,0.147)*(0.31*filigree+0.23*glow+shine);
    }
    if (h.material == 17.0) {
        col = glaze(h.tint,h.normal,ray,normalize(vec3(-0.49,0.914,0.214)));
        col = col*vec3(0.916,0.829,0.727)+vec3(0.186,0.076,0.031);
    }
    if (h.material == 15.0) {
        vec3 n = h.normal;
        col = glaze(h.tint,n,ray,normalize(vec3(-0.53,0.63,0.41)));
        col += vec3(0.966,0.753,0.377)*gloss*stripe(n.x+0.219,0.076);
        col += vec3(0.673,0.336,0.107)*smoothstep(0.687,0.923,n.x);
        col *= 1.0-0.39*smoothstep(0.414,0.931,abs(h.local.y));
    }
    if (h.material == 16.0) {
        vec3 r = reflect(ray,h.normal);
        col = mix(col,vec3(0.014,0.832,0.941),0.408);
        col += vec3(0.452,0.698,0.756)*smoothstep(0.348,0.993,h.normal.y);
        col += vec3(0.556,0.762,0.898)*stripe(r.x+0.154,0.079);
    }
    if (h.material == 9.0) {
        vec2 u = vec2(5.0*atan(h.local.x,h.local.z+0.000001)/TAU+0.121,h.local.y);
        vec2 q = vec2(fract(u.x)-0.5,max(0.0,u.y-0.248));
        float arch = length(q);
        vec3 pane = vec3(0.188,0.061,0.264)+vec3(0.39,0.227,0.373)*smoothstep(-0.06,0.664,u.y);
        float panel = abs(fract(10.0*q.x)-0.5);
        float bulb = length((vec2(q.x,u.y)-vec2(0.042,0.286))*vec2(1.22,1.0));
        pane += vec3(0.626,0.277,0.087)*smoothstep(0.11,0.79,1.0-2.17*bulb);
        pane *= 0.71+0.39*smoothstep(0.063,0.433,panel);
        pane += stripe(u.y-0.247,0.009)*vec3(0.204,0.063,0.176);
        pane += vec3(0.236,0.674,0.846)*stripe(bulb-0.151,0.009);
        pane += vec3(0.74,0.423,0.117)*stripe(bulb,0.101);
        pane += vec3(0.371,0.742,0.869)*stripe(q.x+0.261,0.013);
        pane += vec3(0.761,0.392,0.183)*stripe(abs(q.x)-0.164,0.008)*stripe(u.y-0.091,0.144);
        pane += vec3(0.81,0.381,0.191)*stripe(u.y-0.067,0.009);
        col = mix(pane,col,0.26*smoothstep(0.34,0.372,arch));
        col += vec3(0.42,0.51,0.541)*stripe(arch-0.387,0.009);
        col += vec3(0.557,0.772,0.947)*stripe(u.y-0.489+0.277*q.x,0.017);
        col += vec3(0.794,0.481,0.163)*stripe(length(q-vec2(-0.146,0.107)),0.035);
        col += vec3(0.542,0.417,0.232)*dust(u*vec2(7.81,5.21),0.448);
    }
    if (h.material==5.0 || h.material==6.0 || h.material==2.0) {
        col *= mix(vec3(0.512,0.477,0.649),vec3(0.976,0.813,0.926),smoothstep(-0.283,0.74,h.normal.y+0.24*h.normal.x));
    }
    float sunbeam = length(ray.xy-vec2(-0.13,0.313));
    col += vec3(0.257,0.176,0.156)/(1.0+33.0*sunbeam*sunbeam);
    vec3 bright = max(vec3(0.0),col-vec3(0.636));
    col = min(vec3(0.636),col)+bright/(vec3(1.0)+2.42*bright);
    col *= vec3(0.993,0.907,0.949);
    float mist = 0.347*smoothstep(3.22,6.67,h.depth)+0.315*smoothstep(6.08,7.35,h.depth);
    return mix(col,sky,mist);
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
    float t = TAU * fract(fract(time)+phase);
    vec2 p = (gl_FragCoord.xy-0.5*fullResolution)/(fullResolution.y*zoom);
    vec3 v = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz,v),dot(viewMatrix[1].xyz,v),dot(viewMatrix[2].xyz,v))-vec3(0.0,0.0,5.0);
    fragColor = nmCompositeAlpha(vec4(sceneColor(eye,p,t),1.0));
}
