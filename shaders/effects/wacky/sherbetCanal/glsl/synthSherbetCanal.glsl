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
uniform float rings;
uniform float ripples;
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

// Preserve the loop at every speed by varying the distance between successive blocks.
float blockLength() {
    return 1.0 + (drift - 0.55)*0.37;
}

float district(float tile) {
    return tile-floor(tile/14.0)*14.0;
}

// Layer the awnings and window bays over the receding shopfronts.
Hit shop(Hit h, vec3 eye, vec3 ray, vec3 inv, vec3 center, vec3 span, vec3 paint, float mark) {
    vec3 mid = (center-eye)*inv;
    vec3 radius = abs(inv)*span*vec3(1.0,1.0,blockLength());
    vec3 enter = mid-radius;
    vec3 leave = mid+radius;
    float d = max(enter.x,max(enter.y,enter.z));
    if (d<=0.001 || d>min(leave.x,min(leave.y,leave.z)) || d>=h.depth) { return h; }
    vec3 p = eye+ray*d-center;
    vec3 face = vec3(0.0,0.0,1.0);
    if (d == enter.x) { face = vec3(-sign(ray.x),0.0,0.0); }
    if (d == enter.y) { face = vec3(0.0,-sign(ray.y),0.0); }
    if (d == enter.z) { face.z = -sign(ray.z); }
    float u = p.z/blockLength()+district(center.z/blockLength());
    if (d == enter.z) { u = p.x+center.x; }
    return Hit(d,face,paint,3.0,vec3(u,p.y+span.y,mark));
}

Hit lantern(Hit h, vec3 eye, vec3 ray, vec3 c, float radius, float mark) {
    vec3 v = c-eye;
    vec3 y = normalize(vec3(0.178*cos(mark),1.0,-0.41-0.085*sin(mark)));
    vec3 x = normalize(cross(y,vec3(0.0,0.0,1.0)));
    vec3 z = cross(x,y);
    vec3 q = vec3(dot(v,x),dot(v,y),dot(v,z));
    vec3 d = vec3(dot(ray,x),dot(ray,y),dot(ray,z));
    Hit shell = gum(h,vec3(0.0),d,q,vec3(1.0,0.86,1.0)*radius,vec3(0.0),4.0);
    if (shell.depth >= h.depth) { return h; }
    vec3 p = shell.local;
    float ring = length(p.xz);
    float edge = 0.54+0.128*(rings-0.5);
    vec3 tint = vec3(0.98,0.052,0.296);
    if (sin(mark)>0.67) { tint = vec3(0.021,0.731,0.904); }
    vec3 band = mix(vec3(1.0,0.778,0.13),vec3(0.08,0.94,0.895),step(0.63,-cos(mark)));
    vec3 col = mix(tint,vec3(0.51,0.022,0.285),smoothstep(edge-0.1,edge,ring));
    col = mix(col,band,smoothstep(edge,edge+0.015,ring));
    col = mix(col,vec3(1.0,0.049,0.34),smoothstep(0.76,0.78,ring));
    col = mix(col,vec3(0.023,0.732,0.87),smoothstep(-0.44,-0.365,p.y));
    col = mix(col,vec3(0.993,0.457,0.134),smoothstep(0.08,0.15,p.y));
    col = mix(col,vec3(0.983,0.078,0.403),smoothstep(0.263,0.312,p.y));
    float lip = stripe(ring-(edge+0.033),0.036)+stripe(ring-0.75,0.047);
    vec3 n = shell.normal;
    if (p.y<0.0) {
        n = normalize(n+vec3(p.x,0.0,p.z)*((ring-edge-0.026)*17.0*lip-0.83*stripe(ring-edge,0.043)));
        col += band*lip*0.23;
    }
    if (mark == 10.0) { col = mix(col,vec3(0.012,0.961,0.865),stripe(ring-0.67,0.108)); }
    if (mark == 8.0) { col = mix(col,vec3(1.0,0.49,0.036),stripe(ring-0.702,0.106)); }
    return Hit(shell.depth,x*n.x+y*n.y+z*n.z,col,4.0,p);
}

Hit town(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(18.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    float dir = 2.0*step(0.0,ray.z)-1.0;
    float start = floor(eye.z/blockLength());
    float overhang = 0.656*abs(inv.z);
    if (ray.y < -0.0001 && eye.y>0.0 && eye.y< -8.0*ray.y) {
        h.depth = min(h.depth,-eye.y/ray.y+0.015);
    }
    for (int j = -1; j < 18; j++) {
        float rowIndex = start+float(j)*dir;
        float z = (rowIndex+0.5)*blockLength();
        if (abs(z-eye.z)>h.depth+1.1) { break; }
        float along = (z-eye.z)*inv.z;
        float nearZ = max(0.0,along-overhang);
        float farZ = min(h.depth,along+overhang);
        if (nearZ>farZ) { continue; }
        vec2 first = eye.xy+ray.xy*nearZ;
        vec2 last = eye.xy+ray.xy*farZ;
        vec2 low = min(first,last);
        vec2 high = max(first,last);
        float key = district(rowIndex);
        float seed = key*17.0;
        if (high.y>0.961 && low.y<3.513 && low.x<0.817 && high.x> -0.817 && (key == 12.0 || key == 10.0 || key == 8.0 || key == 5.0 || key == 2.0 || key == 0.0)) {
            float radius = 0.27+0.215*dice(seed+6.0);
            float x = 0.181*sin(key*3.0+0.13)+0.031*sin(t+seed);
            float height = 1.99+0.69*dice(seed+2.0)+0.07*sin(t+key);
            if (key == 12.0) { height = 1.575+0.058*sin(t); radius = 0.245; x = -0.048; }
            if (key == 10.0) { height = 1.987+0.061*sin(t+1.0); radius = 0.396; x = -0.058; }
            if (key == 8.0) { height = 1.795+0.095*sin(t-0.6); radius = 0.51; x = -0.054; }
            h = lantern(h,eye,ray,vec3(x,height,z),radius,key);
            for (int m = 0; m < 5; m++) {
                float mark = seed+float(m)*4.0;
                vec3 bead = vec3(x+1.03*radius*sin(mark),height+radius*(0.6-1.82*dice(mark+2.0)),z+radius*cos(mark));
                h = gum(h,eye,ray,bead,vec3(radius*(0.06+0.145*dice(mark+3.0))),jelly(dice(mark)),1.0);
            }
        }
        for (int k = 0; k < 2; k++) {
            float side = 2.0*float(k)-1.0;
            float mark = seed+side*131.0;
            float dist = 0.944+0.285*dice(mark)+0.157*sin(0.8975979*key)*side;
            float upper = max(side*low.x,side*high.x);
            float lower = min(side*low.x,side*high.x);
            float bank = (side*(dist+0.31)-eye.x)*ray.z-(z-eye.z)*ray.x;
            if (upper>dist-0.568 && lower<dist+1.04 && abs(bank)<0.894*abs(ray.z)+0.652*abs(ray.x)) {
                float height = 1.046+dice(mark+2.0)*2.24;
                float level = dice(mark-19.0);
                float hinge = 0.27*(level-0.5);
                float scale = 0.68+0.47*dice(mark-41.0);
                vec3 paint = mix(vec3(0.97,0.50,0.62),vec3(1.0,0.79,0.68),dice(mark+6.0));
                vec3 base = vec3(side*(dist+0.43),0.5*height,z);
                h = shop(h,eye,ray,inv,base,vec3(0.49,0.5*height,0.5),paint,mark);
                vec3 honey = mix(paint,vec3(1.0,0.568,0.467),0.62);
                if (high.y>height-0.391) {
                    h = shop(h,eye,ray,inv,vec3(side*(dist+0.41),height,z),vec3(0.56,0.084,0.509),paint,mark);
                    if (level>0.48) {
                        h = gum(h,eye,ray,vec3(side*(dist+0.41),height+0.06,z),vec3(0.62,0.45*level,0.65),honey,1.0);
                    } else {
                        h = shop(h,eye,ray,inv,vec3(side*(dist+0.21),height+0.18,z+hinge),vec3(0.21,0.19,0.287),paint,mark+6.0);
                        h = gum(h,eye,ray,vec3(side*(dist+0.248),height+0.36,z+hinge),vec3(0.32,0.201,0.337),honey,1.0);
                    }
                }
                if (dice(mark+5.0)>0.52) {
                    h = shop(h,eye,ray,inv,vec3(side*(dist+0.78),height,z),vec3(0.19,height*0.88,0.23),paint,mark);
                    h = gum(h,eye,ray,vec3(side*(dist+0.78),height*1.88,z),vec3(0.24,0.46,0.23),paint,1.0);
                }
                if (low.y<2.194) {
                    h = shop(h,eye,ray,inv,vec3(side*(dist+0.31),0.038,z),vec3(0.551,0.047,0.501),paint,mark);
                    // Recessed shop doors and a rounded overhang, staggered along the quay.
                    float ledgeY = 0.485+0.615*dice(mark+13.0);
                    vec3 portico = vec3(side*(dist-0.139),ledgeY,z+hinge);
                    h = shop(h,eye,ray,inv,vec3(portico.x,ledgeY*0.5,portico.z),vec3(0.137,ledgeY*0.5,0.263*scale),paint,mark+17.0);
                    h = gum(h,eye,ray,portico,vec3(0.23,0.107*scale,0.379*scale),honey,5.0);
                    float balcony = min(height-0.115,1.093+0.902*dice(mark+41.0));
                    h = shop(h,eye,ray,inv,vec3(side*(dist-0.088),balcony,z+0.083),vec3(0.21,0.039,0.273),paint,mark+13.0);
                    h = shop(h,eye,ray,inv,vec3(side*(dist-0.266),balcony+0.082,z+0.083),vec3(0.022,0.089,0.273),paint,mark+12.0);
                    h = gum(h,eye,ray,vec3(side*(dist-0.217),0.211,z-0.252),vec3(0.179,0.205,0.176),mix(jelly(dice(mark+27.0)),vec3(0.98,0.44,0.08),0.36),1.0);
                    h = gum(h,eye,ray,vec3(side*(dist-0.31),0.201,z-0.113),vec3(0.062),vec3(1.0,0.56,0.12),1.0);
                    h = gum(h,eye,ray,vec3(side*(dist-0.212),0.403,z-0.238),vec3(0.045),vec3(1.0,0.428,0.089),1.0);
                    vec3 green = mix(vec3(0.42,0.70,0.36),vec3(1.0,0.43,0.60),smoothstep(0.18,0.46,dice(mark+11.0)));
                    vec3 bud = vec3(side*(dist-0.182),0.156+0.359*dice(mark+12.0),z-0.057);
                    float vertical = (bud.y-eye.y)*ray.z-(bud.z-eye.z)*ray.y;
                    if (abs(vertical)<0.619) {
                        h = gum(h,eye,ray,bud,vec3(0.238,0.276*scale,0.313),green,2.0);
                        for (int b = 0; b < 5; b++) {
                            float index = float(b);
                            float n = index*29.0+mark;
                            vec3 foliage = mix(green,vec3(1.0,0.539,0.166),0.53*dice(n+61.0));
                            vec3 center = bud+vec3(side*(-0.19+0.261*dice(n)),0.119*dice(n+7.0),0.137*(index-2.0));
                            float size = 0.086+0.084*dice(n+8.0);
                            h = gum(h,eye,ray,center,vec3(size,0.77*size,size),foliage,2.0);
                        }
                    }
                    if (level>0.392) {
                        h = gum(h,eye,ray,portico+vec3(0.014*side,0.079,0.0),vec3(0.218,0.233*scale,0.318*scale),green,2.0);
                        h = gum(h,eye,ray,portico+vec3(-0.055*side,0.104,-0.184),vec3(0.179,0.123,0.172),green,2.0);
                    } else {
                        h = shop(h,eye,ray,inv,portico+vec3(-0.046*side,0.123,0.056),vec3(0.116,0.112,0.143),paint,mark+67.0);
                        h = gum(h,eye,ray,portico+vec3(-0.052*side,0.232,0.056),vec3(0.182,0.081,0.201),honey,5.0);
                    }
                    h = gum(h,eye,ray,portico+vec3(-side*0.242,-0.024,0.22),vec3(0.052,0.071,0.052),vec3(1.0,0.417,0.029),1.0);
                    h = gum(h,eye,ray,vec3(side*(dist-0.107),0.19,z),vec3(0.174,0.2*scale,0.252),green,2.0);
                    h = gum(h,eye,ray,vec3(side*dist,0.352,z+0.168),vec3(0.198,0.19*level+0.113,0.183),green,2.0);
                }
            }
            if (lower>1.082 || upper< -0.081 || low.y>3.338) { continue; }
            float fleckY = 0.861+1.561*dice(mark+5.0);
            vec3 mote = vec3(side*0.574*dice(mark+113.0),fleckY+0.06*sin(mark+t),z-0.382);
            h = gum(h,eye,ray,mote,vec3(0.012+0.021*dice(mark+16.0)),jelly(dice(mark+96.0)),1.0);
            float lift = dice(mark+9.0)*3.14+0.11*sin(t+mark);
            h = gum(h,eye,ray,vec3(side*dice(mark+13.0),lift,z+0.2),vec3(0.016+0.061*dice(mark+4.0)),jelly(dice(mark+7.0)),1.0);
        }
    }
    return h;
}

vec3 evening(Hit h, vec3 ray) {
    vec3 sky = mix(vec3(1.0,0.823,0.779),vec3(0.31,0.419,0.764),smoothstep(0.04,0.49,ray.y));
    float clouds = grain(ray.xy*vec2(11.0,23.0))+0.46*grain(ray.xy*vec2(22.0,46.0));
    sky = mix(sky,vec3(1.0,0.824,0.909),smoothstep(0.75,1.22,clouds));
    float bell = 1.0-smoothstep(0.005,0.007,abs(ray.x+0.016));
    float steeple = 1.0-smoothstep(0.005,0.006,abs(ray.x+0.016)+max(0.0,ray.y-0.053)*0.277);
    float cloudBase = smoothstep(0.0,0.042,ray.y);
    sky = mix(sky,vec3(0.74,0.369,0.516),0.57*bell*steeple*cloudBase);
    float u = ray.x*98.0;
    float roof = 0.054+0.223*dice(floor(u));
    float peak = roof-max(0.0,abs(fract(u)-0.5)-0.17)*0.118;
    float city = (1.0-smoothstep(peak-0.008,peak,ray.y))*smoothstep(-0.007,0.08,ray.y);
    sky = mix(sky,vec3(0.692,0.373,0.561),0.42*city);
    sky += vec3(0.263,0.11,0.063)*stripe(fract(u)-0.26,0.028)*city;
    float sunspot = length(ray.xy-vec2(0.014,0.137));
    vec3 bloom = vec3(0.343,0.206,0.126)/(1.0+135.0*sunspot*sunspot);
    if (h.material<0.5) { return sky+bloom; }
    vec3 sun = normalize(vec3(0.61,0.72,-0.27));
    vec3 col = glaze(h.tint,h.normal,ray,sun);
    if (h.material == 3.0) {
        vec2 p = h.local.xy;
        vec2 cell = fract(p*vec2(3.0,1.89))-vec2(0.5);
        vec2 arch = vec2(cell.x,max(0.0,cell.y*1.49-0.201));
        float portal = (1.0-smoothstep(0.29,0.339,length(arch)))*smoothstep(-0.385,-0.349,cell.y);
        vec3 tint = h.tint*(0.80+0.18*abs(h.normal.z)-0.26*max(0.0,-h.normal.y));
        vec3 window = mix(vec3(0.53,0.34,0.62),vec3(1.0,0.73,0.50),smoothstep(0.35,0.86,dice(h.local.z+7.0*floor(p.x*3.0)+31.0*floor(p.y*1.89))));
        col = mix(tint,window,portal);
        col += stripe(abs(cell.y)-0.452,0.023)*vec3(0.302,0.122,0.128);
        col += stripe(cell.x,0.018)*vec3(0.178,0.076,0.075)*portal;
        col += stripe(length(arch)-0.35,0.01)*vec3(0.381,0.192,0.182);
        if (abs(h.normal.y)>0.5) { col = tint; } else { col = gild(col,p,h.local.z); }
        col += vec3(0.092,0.034,0.123)*smoothstep(-0.75,0.69,-h.normal.x);
        col *= mix(vec3(0.612,0.527,0.723),vec3(0.788,0.763,0.829),smoothstep(0.004,0.546,p.y));
        col += vec3(0.154,0.061,0.074)*portal*stripe(arch.x,0.036);
        col += vec3(0.367,0.187,0.128)*smoothstep(0.37,0.98,h.normal.y);
    }
    if (h.material == 2.0) {
        vec2 leaf = h.local.xy+vec2(0.56*h.local.z);
        float mass = grain(leaf*15.7)+0.62*grain(leaf*41.0);
        float petal = smoothstep(0.841,1.464,mass);
        col = mix(col,h.tint,0.47)*(0.639+0.356*mass);
        col *= 0.713+0.315*smoothstep(-0.448,0.745,h.normal.y);
        col += vec3(0.42,0.24,0.22)*petal;
        col += vec3(0.378,0.175,0.161)*petal*smoothstep(0.036,0.816,h.normal.y);
    }
    if (h.material == 4.0) {
        vec2 q = h.local.xz;
        float u = 25.0*atan(q.x,q.y+0.000001)/TAU;
        float ring = length(q);
        float dotDist = length(vec2((fract(u)-0.5)*0.188,ring-0.804));
        vec3 bulb = vec3(1.0,0.799,0.222);
        col = mix(col,h.tint*1.02+vec3(0.043,0.064,0.026),smoothstep(0.084,0.322,-h.local.y)*0.69);
        col += bulb*(0.64*exp(-dotDist*34.0)+0.84*stripe(dotDist,0.013));
        col += vec3(0.911,0.396,0.291)*pow(max(0.0,1.0-length(q-vec2(-0.231,0.149))),5.0);
        col += vec3(0.136,0.109,0.032)*smoothstep(0.25,0.97,-h.local.y);
        col += vec3(0.35,0.227,0.167)*pow(max(0.0,dot(h.normal,-ray)),9.0)*gloss;
    }
    if (h.material==4.0) {
            vec2 shell = h.local.xz;
            float radius = length(shell);
            float rim = 0.54+0.128*(rings-0.5);
            float iris = 1.0-smoothstep(rim-0.041,rim,radius);
            col *= 1.0-0.339*stripe(radius-rim+0.013,0.023);
            float vein = grain(8.0*shell+vec2(0.97*sin(shell.x*15.0)));
            col += vec3(0.798,0.442,0.362)*iris*(0.111*vein+0.329*dust(14.0*shell,0.183));
            col += vec3(0.469,0.221,0.184)*stripe(radius-0.931,0.003);
            col = polished(col,h,ray);
        } else if (h.material==1.0 || h.material==5.0) {
            col = polished(col,h,ray);
        }
    vec3 white = max(vec3(0.0),col-vec3(0.839));
    col = min(col,vec3(0.839))+white/(vec3(1.0)+white*4.78);
    float mist = smoothstep(0.88,16.64,h.depth);
    if (h.material==3.0 || h.material==2.0 || h.material==5.0) {
        float sunlit = smoothstep(-0.043,0.408,ray.y+ray.x*0.58);
        col += vec3(0.248,0.105,0.103)*sunlit;
        mist = mix(mist,1.0,0.24*smoothstep(0.68,5.32,h.depth));
    }
    if (h.material == 4.0) { mist *= 0.69+0.31*smoothstep(9.7,16.0,h.depth); }
    vec3 haze = mix(vec3(0.974,0.763,0.817),sky,smoothstep(0.0,0.36,ray.y));
    col += bloom*(0.461+0.32*mist);
    col += vec3(0.287,0.145,0.125)*max(0.0,h.normal.y)*smoothstep(0.59,0.9,clouds);
    return mix(col,haze+bloom*0.545,mist);
}

vec3 sceneColor(vec3 offset, vec2 p, float t) {
    vec3 eye = vec3(0.0,0.611,0.0)+0.67*offset;
    if (drift>0.0) { eye.z -= 14.0*blockLength()*t/TAU; }
    vec3 ray = rig(normalize(vec3((p+vec2(0.0,0.227))*(viewTanHalfFov/0.57735026919),-1.067)));
    // The eye and reflection traverse the same scene, up to the first opaque surface.
    float ground = 19.0;
    if (ray.y < -0.0001 && eye.y>0.0) { ground = -eye.y/ray.y; }
    vec3 pos = eye;
    vec3 direction = ray;
    float wave = 0.0;
    int passes = 1;
    vec3 distanceTint = vec3(0.0);
    Hit h = Hit(18.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    for (int j = 0; j < passes; j++) {
        h = town(pos,direction,t);
        if (j==0 && ground<h.depth) {
            if (ground>8.0) { distanceTint = evening(h,ray); }
            pos = eye+ray*ground;
            float a = TAU*pos.z/(14.0*blockLength());
            vec2 uv = vec2(pos.x,cos(a)*2.23);
            wave = 0.66*grain(uv*vec2(4.0,5.0)+vec2(0.0,sin(t)))+0.34*grain(uv*vec2(2.0,19.0));
            direction = normalize(vec3(ray.x+ripples*0.024*sin(8.0*wave),-ray.y+ripples*0.039*(wave-0.5),ray.z));
            passes = 2;
        }
    }
    vec3 color = evening(h,direction);
    // The outer field picks up the violet cast of the shaded quays.
    float edge = dot(p,p);
    vec3 glass = vec3(1.007,1.004,1.014)/(vec3(1.0)+edge*vec3(0.171,0.244,0.077));
    if (passes==1) { return color*glass; }
    vec3 pool = mix(vec3(0.343,0.164,0.49),color,0.29+0.47*gloss)+vec3(0.38,0.09,0.145)*wave;
    pool += vec3(0.747,0.34,0.103)*smoothstep(0.637,0.921,wave)*smoothstep(0.0,0.86,0.84-abs(pos.x));
    return mix(pool,distanceTint,smoothstep(8.0,18.0,ground))*glass;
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
