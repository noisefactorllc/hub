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
uniform float spires;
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
    float highlight = max(0.0,dot(r,sun));
    float h2 = highlight*highlight;
    float h4 = h2*h2;
    float h8 = h4*h4;
    float spot = h8*h8;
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
    vec3 col = base*(0.782+0.243*lit);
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
    vec3 col = base*vec3(1.024,0.966,1.022)+vec3(0.076,0.031,0.057)*(0.6+soft);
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
    float offset = sqrt(max(0.0,delta));
    float d = (dot(ray.xz,v.xz)-offset)/a;
    float y = ray.y*d-v.y;
    if (d < 0.001 || d >= h.depth || abs(y)>height) { return h; }
    // Recover the radial normal from the short chord, without subtracting long vectors.
    vec2 chord = (vec2(ray.z,-ray.x)*crossZ-ray.xz*offset)/(r*a);
    vec3 n = vec3(chord.x,0.0,chord.y);
    return Hit(d,n,tint,style,vec3(n.x,y/height,n.z));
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

// Evaluate the same reduced-angle series for the fine confetti and window trim.
float azimuth(vec2 p) {
    vec2 w = abs(p);
    float t = min(w.x,w.y)/max(0.000001,max(w.x,w.y));
    float x = t/(1.0+sqrt(1.0+t*t));
    float q = x*x;
    float f = 1.0/9.0-q*(1.0/11.0-q/13.0);
    float angle = 2.0*x*(1.0-q*(1.0/3.0-q*(1.0/5.0-q*(1.0/7.0-q*f))));
    if (w.x>w.y) { angle = 0.25*TAU-angle; }
    if (p.y<0.0) { angle = 0.5*TAU-angle; }
    if (p.x<0.0) { angle = -angle; }
    return angle/TAU;
}

vec3 enamel(Hit h, vec3 ray, float flecks) {
    vec3 n = h.normal;
    vec3 tint = h.tint;
    float u = azimuth(h.local.xz);
    float v = h.local.y;
    vec2 p = vec2(u,v);
    vec3 r = reflect(ray,n);
    vec3 sun = normalize(vec3(-0.66,0.65,0.36));
    vec3 col = glaze(tint,n,ray,sun);
    float wall = 0.0;
    if (h.material==2.0 || h.material==6.0 || h.material==7.0) {
        float arc = abs(fract(6.0*u+0.5+0.082*sin(5.0*v+4.0*n.x))-0.5);
        float bend = length(vec2(arc,max(0.0,0.67*v-0.151)));
        float jamb = smoothstep(0.279,0.324,bend);
        float glow = 1.0-smoothstep(-0.8,0.9,v);
        vec3 glass = mix(vec3(0.36,0.36,0.70),vec3(0.98,0.60,0.58),0.72*glow);
        glass += vec3(0.076,0.24,0.33)*stripe(arc-0.18,0.018);
        glass += vec3(0.36,0.121,0.112)*stripe(v+0.37,0.028);
        if (h.material == 7.0) { jamb = 1.0; }
        col = mix(glass,col,jamb);
        col += vec3(0.51,0.265,0.197)*stripe(bend-0.326,0.009);
        col += vec3(0.25,0.11,0.153)*stripe(abs(v)-0.83,0.05);
        col *= 0.95-0.18*(v*v)*(v*v);
        vec2 pane = vec2(3.0*u,v);
        float skylight = grain(pane*vec2(14.27,3.4));
        vec2 lamp = vec2(arc-0.072,0.33*sin(v*6.6));
        glass = gild(col,pane,6.0);
        col = mix(col,glass,0.573);
        col += vec3(0.069,0.42,0.432)*smoothstep(0.56,0.93,skylight)*(1.0-jamb);
        col += vec3(0.763,0.243,0.098)*stripe(length(lamp),0.041);
        col += vec3(0.228,0.113,0.069)*stripe(abs(v)-0.723,0.013);
        wall = 1.0;
    }
    if (h.material==4.0) {
        float drip = 0.19*sin(68.0*u)+0.111*cos(37.0*u);
        float border = 1.0-smoothstep(-0.28,0.07,v+drip);
        col = mix(col,mix(tint,vec3(0.06,0.87,0.873),0.59),border*0.84);
        col += stripe(v+0.21,0.017)*vec3(0.52,0.28,0.15);
    }
    if (h.material==3.0) {
        col += vec3(0.27,0.11,0.12)*stripe(v-0.263,0.063);
    }
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    float light = smoothstep(0.65,1.0,r.z*0.71+r.y*0.6-r.x*0.415);
    col += gloss*vec3(0.48,0.361,0.41)*light;
    col += vec3(0.078,0.503,0.617)*gloss*(edge*edge);
    col += vec3(0.42,0.086,0.168)*smoothstep(0.7,0.96,-r.y);
    float curl = sin(8.0*n.y+5.3*n.x+3.63*sin(5.0*n.x-1.62*n.z+4.3*sin(n.y*3.4)));
    col = mix(col,vec3(0.753,0.157,0.401),0.211*smoothstep(0.51,0.95,curl));
    col += vec3(0.03,0.254,0.283)*smoothstep(0.97,1.0,-curl);
    vec2 cell = p*vec2(15.0,3.69);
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
    col = polished(col*vec3(0.793,0.694,0.718),h,ray);
    if (wall<0.5) {
        vec2 uv = h.local.xy+vec2(h.local.z*0.62);
        float candy = grain(uv*4.6+vec2(curl*0.174));
        col += mix(vec3(0.851,0.243,0.095),vec3(0.007,0.541,0.411),smoothstep(0.21,0.62,grain(uv*3.15)))*smoothstep(0.598,0.931,candy);
        col += vec3(0.547,0.509,0.213)*dust(uv*10.0,0.119);
        col += vec3(0.529,0.233,0.194)*gloss*smoothstep(0.82,0.982,n.y-0.47*n.x);
    }
    float bounce = smoothstep(0.63,0.974,n.x+0.31*n.y);
    col += mix(vec3(0.243,0.091,0.084),vec3(0.128,0.054,0.197),edge)*bounce;
    return col+vec3(0.052,0.007,0.027);
}

vec3 wrapEye(vec3 eye, vec3 ray, vec3 center, float width) {
    float slope = ray.x/max(0.12,abs(ray.z));
    float x = eye.x+abs(center.z-eye.z)*slope-center.x;
    return eye-vec3(width*floor(x/width+0.5),0.0,0.0);
}

// A tapered sugar cap with a plump rolled edge and a rounded finial.
Hit finial(Hit prior, vec3 eye, vec3 ray, vec3 c, float radius, float height, vec3 tint, vec3 trim) {
    vec3 q = eye-c;
    if (abs(q.x*ray.z-q.z*ray.x)>1.19*radius) { return prior; }
    Hit h = gum(prior,eye,ray,c,vec3(1.14,0.391,1.14)*radius,trim,3.0);
    h = gum(h,eye,ray,c+vec3(0.0,height,0.0),vec3(0.17,0.216,0.17)*radius,tint,1.0);
    // Move the quadratic's origin to the closest point to the cone base.
    float center = -dot(q,ray);
    vec3 local = q+ray*center;
    float taper = 0.856*radius/height;
    float r = radius-local.y*taper;
    float dy = taper*ray.y;
    float a = dot(ray.xz,ray.xz)-dy*dy;
    float b = dot(local.xz,ray.xz)+dy*r;
    float delta = b*b-a*(dot(local.xz,local.xz)-r*r);
    if (delta<=0.0 || abs(a)<0.00001) { return h; }
    float stepT = (-b-sqrt(delta))/a;
    float d = center+stepT;
    vec3 p = local+stepT*ray;
    if (d<0.001 || d>=h.depth || p.y<0.0 || p.y>height) { return h; }
    vec3 n = normalize(vec3(p.x,taper*(radius-p.y*taper),p.z));
    return Hit(d,n,tint,1.0,vec3(n.x,2.0*p.y/height-1.0,n.z));
}

Hit citadel(vec3 eye, vec3 ray, float t, float period) {
    Hit h = Hit(24.0,vec3(0.0),vec3(0.0),0.0,vec3(0.0));
    for (int j = 0; j < 7; j++) {
        float i = float(j);
        float x = i*0.51-1.53;
        float z = -5.48+0.33*cos(2.71*i);
        float top = 0.47+1.38*dice(i+7.0);
        if (j==3) { top = 1.89; z = -4.45; }
        vec3 anchor = vec3(x,top*0.5-0.87,z);
        vec3 view = wrapEye(eye,ray,anchor,period);
        if (eye.y+min(0.0,ray.y*h.depth) < -1.51) {
            h = drum(h,view,ray,vec3(x,-2.42,z),0.503,0.86,vec3(0.647,0.166,0.396),2.0);
        }
        if (abs((anchor.x-view.x)*ray.z-(anchor.z-view.z)*ray.x)>1.248) { continue; }
        h = turret(h,view,ray,anchor,0.51,top*0.5+0.84,jelly(dice(i+67.0)),jelly(dice(i+11.0)));
        for (int m = 0; m < 5; m++) {
            float k = float(m);
            float s = i*349.0+k*19.0;
            float level = 1.71+top;
            float y = -1.71+level*(k+0.49+0.285*dice(s+4.0))/5.0;
            vec3 c = vec3(x+0.196*sin(s+0.5),y,z+0.599+0.106*dice(s+93.0));
            float w = 0.239+0.118*dice(s+11.0);
            h = turret(h,view,ray,c,w,level*0.086,jelly(dice(s+3.0)),jelly(dice(s+6.0)));
        }
    }
    vec3 pink = vec3(1.0,0.151,0.486);
    vec3 teal = vec3(0.053,0.786,0.85);
    vec3 gold = vec3(1.0,0.56,0.03);
    vec3 plum = vec3(0.48,0.13,0.373);
    vec3 a = wrapEye(eye,ray,vec3(0.0,0.0,-3.56),period);
    h = turret(h,a,ray,vec3(0.072,1.216,-3.81),0.379,0.355,pink,pink);
    h = turret(h,a,ray,vec3(-0.344,0.145,-3.45),0.187,0.107,pink,teal);
    h = turret(h,a,ray,vec3(0.311,0.193,-3.53),0.153,0.141,teal,pink);
    h = turret(h,a,ray,vec3(0.0,0.015,-3.37),0.122,0.105,gold,teal);
    h = turret(h,a,ray,vec3(0.015,0.367,-3.43),0.132,0.164,teal,pink);
    h = turret(h,a,ray,vec3(0.031,0.649,-3.76),0.272,0.171,pink,gold);
    h = gum(h,a,ray,vec3(0.073,0.915,-3.613),vec3(0.383,0.091,0.404),teal,3.0);
    h = finial(h,a,ray,vec3(-0.379,0.719,-3.027),0.119,0.131+0.119*spires,gold,pink);
    h = finial(h,a,ray,vec3(0.013,0.669,-3.128),0.105,0.092+0.097*spires,gold,teal);
    h = turret(h,a,ray,vec3(-0.278,-0.334,-3.011),0.118,0.323,plum,teal);
    h = gum(h,a,ray,vec3(-0.259,-0.172,-2.982),vec3(0.138,0.033,0.139),gold,3.0);
    h = turret(h,a,ray,vec3(0.341,-0.358,-3.12),0.133,0.285,teal,pink);
    h = gum(h,a,ray,vec3(0.353,-0.192,-3.092),vec3(0.183,0.039,0.166),gold,3.0);
    h = gum(h,a,ray,vec3(-0.283,0.494,-3.321),vec3(0.128,0.152,0.126),vec3(0.103,0.641,0.291),1.0);
    h = gum(h,a,ray,vec3(0.282,0.479,-3.067),vec3(0.172,0.187,0.175),vec3(0.573,0.943,0.059),1.0);
    h = turret(h,a,ray,vec3(-0.058,-0.478,-3.051),0.214,0.187,pink,gold);
    h = turret(h,a,ray,vec3(0.118,-1.03,-2.95),0.196,0.147,plum,pink);
    h = gum(h,a,ray,vec3(0.146,-0.621,-2.87),vec3(0.369,0.071,0.236),teal,3.0);
    h = gum(h,a,ray,vec3(0.14,-0.56,-2.89),vec3(0.33,0.091,0.24),pink,4.0);
    h = gum(h,a,ray,vec3(-0.444,-0.801,-2.61),vec3(0.202,0.124,0.208),pink,4.0);
    h = gum(h,a,ray,vec3(0.442,-1.012,-2.634),vec3(0.233,0.136,0.229),teal,4.0);
    h = gum(h,a,ray,vec3(-0.295,-0.073,-2.801),vec3(0.154,0.141,0.164),pink,4.0);
    h = gum(h,a,ray,vec3(0.317,-0.133,-2.846),vec3(0.167,0.159,0.19),gold,4.0);
    h = turret(h,a,ray,vec3(0.007,0.535,-3.128),0.083,0.109,plum,teal);
    h = drum(h,a,ray,vec3(-0.379,0.355,-3.027),0.085,0.367,teal,2.0);
    h = gum(h,a,ray,vec3(-0.379,0.37,-3.027),vec3(0.114,0.038,0.116),gold,3.0);
    // Projecting confectionery shops break up the central tower.
    h = turret(h,a,ray,vec3(-0.074,-0.344,-2.667),0.156,0.181,plum,teal);
    h = finial(h,a,ray,vec3(-0.074,-0.123,-2.667),0.142,0.092,gold,pink);
    h = turret(h,a,ray,vec3(0.222,-0.324,-2.582),0.079,0.144,pink,gold);
    h = finial(h,a,ray,vec3(0.222,-0.146,-2.582),0.091,0.132,teal,gold);
    h = drum(h,a,ray,vec3(0.145,-0.724,-2.828),0.273,0.11,plum,2.0);
    h = drum(h,a,ray,vec3(0.056,-1.171,-2.65),0.159,0.29,pink,2.0);
    h = drum(h,a,ray,vec3(0.222,-0.516,-2.582),0.072,0.088,plum,2.0);
    h = drum(h,a,ray,vec3(-0.074,-0.586,-2.667),0.139,0.084,teal,2.0);
    h = finial(h,a,ray,vec3(-0.325,-0.716,-2.516),0.111,0.154,teal,plum);
    h = drum(h,a,ray,vec3(-0.325,-1.038,-2.516),0.092,0.327,pink,2.0);
    h = gum(h,a,ray,vec3(-0.293,-0.113,-2.823),vec3(0.175,0.035,0.173),teal,3.0);
    h = gum(h,a,ray,vec3(0.315,-0.182,-2.86),vec3(0.193,0.056,0.195),teal,3.0);
    h = gum(h,a,ray,vec3(0.057,-0.812,-2.641),vec3(0.186,0.112,0.136),pink,4.0);
    h = gum(h,a,ray,vec3(0.057,-0.882,-2.641),vec3(0.192,0.046,0.142),plum,3.0);
    h = gum(h,a,ray,vec3(-0.236,-0.551,-2.701),vec3(0.073,0.092,0.091),gold,1.0);
    for (int j = 0; j < 6; j++) {
        float i = float(j);
        float x = i*0.615-1.475;
        float s = 31.0*i;
        float z = -2.93-0.51*dice(s+13.0);
        vec3 base = vec3(x,0.0,z);
        vec3 view = wrapEye(eye,ray,base,period);
        if (abs((base.x-view.x)*ray.z-(base.z-view.z)*ray.x)>0.67) { continue; }
        float level = 0.324+0.463*dice(s+17.0);
        for (int k = 0; k < 5; k++) {
            float code = s+71.0*float(k);
            float radius = 0.027+0.037*dice(code+111.0);
            vec3 center = vec3(x+0.128*sin(code),0.044-0.199*float(k)+0.121*dice(code+53.0),z+0.261);
            if (abs((center.y-view.y)*ray.z-(center.z-view.z)*ray.y)>0.268) { continue; }
            h = gum(h,view,ray,center,vec3(radius*1.68,radius*0.528,radius),jelly(dice(code+281.0)),3.0);
            h = gum(h,view,ray,center-vec3(0.016,0.069,0.0),vec3(0.583,0.856,0.497)*radius,gold,1.0);
            h = gum(h,view,ray,center+vec3(0.041,0.061,0.0),vec3(0.694,0.759,0.637)*radius,jelly(dice(code+19.0)),1.0);
        }
        vec3 pos = vec3(x,level,z);
        if (j != 2 && j != 3) {
            h = turret(h,view,ray,vec3(x,-0.445,z),0.248,0.615,pink,jelly(dice(s+5.0)));
        }
        h = gum(h,view,ray,pos,vec3(0.123,0.118,0.122),jelly(dice(s+9.0)),4.0);
        float high = 0.164+0.27*spires;
        if (j!=2 && j!=3) {
            h = finial(h,view,ray,pos+vec3(0.0,0.106,0.0),0.102,high*0.697,gold,teal);
            h = turret(h,view,ray,vec3(x,(level+0.082)*0.5,z),0.119,(level-0.078)*0.5,plum,teal);
        }
        for (int k = 0; k < 9; k++) {
            float code = s+13.0*float(k);
            float r = 0.022+0.073*dice(code+18.0);
            vec3 bead = vec3(x+0.254*sin(code*1.55),-1.37+2.861*dice(code+1.0)+0.046*sin(code+t),z+0.31);
            h = gum(h,view,ray,bead,vec3(r,r*(0.31+dice(code+51.0)),r),jelly(dice(code+19.0)),1.0);
        }
    }
    // A stepped arcade in front of the tall glazed towers.
    for (int j = 0; j < 10; j++) {
        float index = float(j);
        float mark = index*83.0;
        float x = (index-4.5)*(period*0.1);
        if (abs(x)<0.453) { continue; }
        float y = -0.468+0.781*dice(mark+18.0);
        float z = -2.842+0.243*dice(mark+33.0);
        vec3 c = vec3(x,y,z);
        vec3 view = wrapEye(eye,ray,c,period);
        float edge = abs((c.x-view.x)*ray.z-(c.z-view.z)*ray.x);
        if (edge>0.271) { continue; }
        float w = 0.115+0.069*dice(mark+87.0);
        vec3 fruit = jelly(dice(mark+71.0));
        vec3 sugar = jelly(dice(mark+79.0));
        float h0 = 0.5*(y+1.43);
        h = drum(h,view,ray,c-vec3(0.0,h0,0.0),w,h0,fruit,2.0);
        h = gum(h,view,ray,c,vec3(1.21,0.29,1.21)*w,sugar,3.0);
        vec3 crown = c+vec3(0.24*w,0.66*w,0.079);
        h = drum(h,view,ray,crown,w*0.732,w*0.65,plum,2.0);
        h = finial(h,view,ray,crown+vec3(0.0,w*0.61,0.0),0.884*w,w*(0.74+spires),fruit,teal);
        h = gum(h,view,ray,c-vec3(0.0,0.367,0.0),vec3(1.176,0.166,1.176)*w,gold,3.0);
        h = gum(h,view,ray,c-vec3(0.0,0.632,0.0),vec3(1.181,0.42,1.181)*w,sugar,4.0);
        h = gum(h,view,ray,c+vec3(-0.081,-0.137,0.096),vec3(0.119,0.033,0.129),sugar,3.0);
    }
    // Overlapping glazed storefronts run beneath the staggered towers.
    if (eye.y+min(ray.y*h.depth,0.0) < -0.459) {
        for (int j = 0; j < 12; j++) {
            float index = float(j);
            float x = (index-5.5)*(period/12.0);
            float mark = index*23.0;
            float z = -2.728-0.157*dice(mark+71.0);
            float crest = -1.219+0.388*dice(mark+53.0);
            vec3 c = vec3(x,crest-0.928,z);
            vec3 view = wrapEye(eye,ray,c,period);
            if (abs((x-view.x)*ray.z-(z-view.z)*ray.x)>0.322) { continue; }
            vec3 paint = mix(plum,jelly(dice(mark+97.0)),0.581);
            vec3 cap = mix(pink,jelly(dice(mark+89.0)),0.819);
            float w = 0.146+0.078*dice(mark+181.0);
            h = drum(h,view,ray,c,w,0.928,paint,2.0);
            vec3 roof = vec3(x,crest,z);
            if (dice(mark+14.0)<0.542) {
                h = finial(h,view,ray,roof,w,w*(0.804+0.684*spires),cap,gold);
            } else {
                h = gum(h,view,ray,roof,vec3(1.071,0.564,1.071)*w,cap,4.0);
                h = gum(h,view,ray,roof,vec3(1.181,0.137,1.181)*w,teal,3.0);
            }
            vec3 ledge = vec3(x,crest-0.099,z);
            h = gum(h,view,ray,ledge,vec3(1.142,0.141,1.142)*w,teal,3.0);
            h = gum(h,view,ray,ledge+vec3(0.117,0.091,0.191),vec3(0.071,0.073,0.054),gold,1.0);
            h = gum(h,view,ray,ledge+vec3(-0.062,0.196,0.137),vec3(0.048,0.073,0.041),cap,1.0);
        }
    }
    if (h.depth>6.12) {
        for (int j = 0; j < 9; j++) {
            float index = float(j);
            float y = 1.049+0.561*dice(91.0*index);
            vec3 tower = vec3(index*period/9.0,y-0.6,-7.119-0.86*dice(index*11.0));
            vec3 view = wrapEye(eye,ray,tower,period);
            h = turret(h,view,ray,tower,0.239,y+0.173,plum,jelly(dice(19.0*index)));
        }
    }
    return h;
}

vec3 sceneColor(vec3 offset, vec2 p, float t) {
    float period = 3.582+0.57*drift;
    vec3 eye = 0.43*offset;
    if (drift > 0.0) { eye.x += period*t/TAU; }
    vec3 ray = rig(normalize(vec3(p*(viewTanHalfFov/0.57735026919),-1.12)));
    Hit h = citadel(eye,ray,t,period);
    vec3 sky = mix(vec3(0.957,0.584,0.801),vec3(0.01,0.894,0.917),smoothstep(0.17,0.49,ray.y));
    if (h.material<0.5) { return sky; }
    vec3 color = enamel(h,ray,sprinkles);
    color = mix(color,color*vec3(0.67,0.43,0.694)+vec3(0.08,0.028,0.062),smoothstep(0.02,0.6,-ray.y));
    color *= vec3(0.792,0.649,0.81)+vec3(0.218,0.31,0.205)*smoothstep(-0.371,0.531,ray.y);
    float mist = 0.479*smoothstep(2.83,6.07,h.depth)+0.285*smoothstep(6.12,7.57,h.depth);
    vec3 air = mix(vec3(0.682,0.316,0.479),sky,smoothstep(-0.18,0.294,ray.y));
    vec3 sun = vec3(0.397,0.178,0.147)/(1.0+22.0*dot(ray.xy-vec2(-0.254,0.231),ray.xy-vec2(-0.254,0.231)));
    vec3 finalColor = mix(color,air,mist)+sun*0.67;
    // A warm shoulder on the brightest glaze, with violet reflected into the shadows.
    vec3 grading = mix(vec3(0.991,0.986,1.046),vec3(1.021,1.008,0.944),smoothstep(0.24,0.88,finalColor.r));
    vec3 enamelColor = max(vec3(0.0),finalColor*grading);
    vec3 bright = max(vec3(0.0),enamelColor-vec3(0.747));
    return min(enamelColor,vec3(0.747))+bright/(vec3(1.0)+3.143*bright);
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
