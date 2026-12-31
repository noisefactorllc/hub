#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float phase;
uniform float flow;
uniform float glassiness;
uniform float gloss;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float LENS = 1.35;
const float STREET = -1.65;

struct Hit {
    float distanceTo;
    vec3 normal;
    float kind;
};

// The sweets are placed on depth planes relative to the opening lens.
Hit sweet(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind) {
    vec3 center = vec3(shape.xy * (shape.z / LENS), -shape.z);
    float radius = shape.w * shape.z / LENS;
    vec3 v = center - eye;
    float b = dot(v, ray);
    vec3 side = v - b * ray;
    float delta = radius * radius - dot(side, side);
    if (delta > 0.0) {
        float t = b - sqrt(delta);
        if (t > 0.001 && t < h.distanceTo) {
            return Hit(t, (ray * t - v) / radius, kind);
        }
    }
    return h;
}

// A lane repeats in world space. At the ray's entry into the vertical
// cylinder only the nearest bead and its next neighbor can be first.
// The next bead's equator either intersects the ray or lies past the exit.
Hit rising(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind, float pitch, float t) {
    float scale = shape.z / LENS;
    vec2 delta = vec2(shape.x*scale,-shape.z) - eye.xz;
    float radius = shape.w*scale;
    float lateral2 = dot(ray.xz,ray.xz);
    float crossDist = delta.x*ray.z-delta.y*ray.x;
    if (crossDist*crossDist > radius*radius*lateral2) { return h; }
    float inv = 1.0/max(lateral2,1e-10);
    float closest = dot(delta,ray.xz)*inv;
    vec2 side = delta - closest*ray.xz;
    float disc = radius*radius - dot(side,side);
    if (disc <= 0.0) { return h; }
    float extent = sqrt(disc*inv);
    float entry = max(0.0,closest-extent);
    if (entry >= h.distanceTo || closest+extent < 0.0) { return h; }
    float start = (eye.y+ray.y*entry)/scale;
    float origin = shape.y+pitch*(t/TAU);
    if (flow <= 0.0) { origin = shape.y + pitch*fract(phase); }
    vec4 bead = shape;
    bead.y = origin + pitch*floor((start-origin)/pitch+0.5);
    Hit first = sweet(h,eye,ray,bead,kind);
    float travel = (min(first.distanceTo,closest+extent)-entry)*abs(ray.y)/scale;
    if (travel + shape.w >= 0.5*pitch) {
        bead.y += sign(ray.y)*pitch;
        return sweet(first,eye,ray,bead,kind);
    }
    return first;
}

// Each lane advances one spacing per loop. Vary the spacing to set
// the travel distance without breaking phase at the end of a loop.
float spacing() {
    return 0.62 + 0.60 * flow;
}

// Intersect a stretched sweet in its local space. The shear lets the
// pulled sugar lean while its lower edge remains attached to the stalk.
Hit pulled(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind, vec2 stretch) {
    vec3 v = vec3(shape.xy * (shape.z / LENS), -shape.z) - eye;
    float radius = shape.w * shape.z / LENS;
    vec3 d = vec3(ray.x-ray.y*stretch.y, ray.y/stretch.x,ray.z);
    vec3 c = vec3(v.x-v.y*stretch.y, v.y/stretch.x,v.z);
    float inv = 1.0/dot(d,d);
    float b = dot(c,d)*inv;
    vec3 side = c-b*d;
    float delta = radius*radius-dot(side,side);
    if (delta > 0.0) {
        float t = b-sqrt(delta*inv);
        if (t > 0.001 && t < h.distanceTo) {
            vec3 n = d*t-c;
            return Hit(t,normalize(vec3(n.x,n.y/stretch.x-n.x*stretch.y,n.z)),kind);
        }
    }
    return h;
}

// Vertical syrup threads stretch between the floor and suspended clusters.
Hit syrupThread(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind) {
    vec2 v = vec2(shape.x * shape.z / LENS, -shape.z) - eye.xz;
    float radius = shape.w * shape.z / LENS;
    float inv = 1.0 / max(dot(ray.xz, ray.xz), 0.000001);
    float b = dot(v, ray.xz) * inv;
    vec2 side = v - b * ray.xz;
    float delta = radius * radius - dot(side, side);
    if (delta > 0.0) {
        float t = b - sqrt(delta * inv);
        vec2 n = (ray.xz * t - v) / radius;
        if (t > 0.001 && t < h.distanceTo && eye.y + ray.y * t < shape.y * shape.z / LENS) {
            return Hit(t, vec3(n.x, 0.0, n.y), kind + 10.0);
        }
    }
    return h;
}


Hit rolling(Hit h, vec3 eye, vec3 ray, vec4 shape, float kind, float pitch, float t) {
    Hit a = rising(h,eye.yxz,ray.yxz,shape.yxzw,kind,pitch,t);
    if (a.distanceTo < h.distanceTo) { return Hit(a.distanceTo,a.normal.yxz,kind); }
    return h;
}

vec3 dye(float kind) {
    if (kind==8.0) { return vec3(1.0,0.62,0.706); }
    if (kind<1.5) { return vec3(0.97,0.20,0.51); }
    if (kind<2.5) { return vec3(0.015,0.83,0.91); }
    if (kind<3.5) { return vec3(1.0,0.53,0.038); }
    if (kind<4.5) { return vec3(0.84,0.14,0.83); }
    if (kind<5.5) { return vec3(0.53,0.86,0.075); }
    if (kind<6.5) { return vec3(0.94,0.64,0.77); }
    return vec3(0.87,0.10,0.12);
}

// Restrict each vessel to its actual depth and silhouette.
bool visible(Hit h, vec3 eye, vec3 ray, vec3 lo, vec3 hi) {
    vec3 invRay = vec3(1.0)/(max(abs(ray),vec3(0.0000001))*(step(vec3(0.0),ray)*2.0-vec3(1.0)));
    vec3 a = (lo-eye)*invRay;
    vec3 b = (hi-eye)*invRay;
    vec3 entry = min(a,b);
    vec3 leave = max(a,b);
    return min(min(leave.x,leave.y),min(leave.z,h.distanceTo)) >= max(0.0,max(entry.z,max(entry.x,entry.y)));
}

// A flared stem is a clipped hyperboloid. Its two halves can have
// different slopes while sharing a tangent at the narrow waist.
Hit flare(Hit h, vec3 eye, vec3 ray, vec4 shape, vec3 limits, float kind) {
    float scale = shape.z/LENS;
    vec3 v = eye-vec3(shape.xy*scale,-shape.z);
    vec3 q = vec3(1.0,-limits.z*limits.z,1.0);
    float a = dot(ray*q,ray);
    float b = dot(v*q,ray);
    float c = dot(v*q,v)-shape.w*shape.w*scale*scale;
    float disc = b*b-a*c;
    if (disc<=0.0 || abs(a)<0.0000001) { return h; }
    float t = (-b-sqrt(disc))/a;
    if (t<0.001 || t>h.distanceTo) { return h; }
    vec3 p = v+t*ray;
    if (p.y<limits.x*scale || p.y>limits.y*scale) { return h; }
    return Hit(t,normalize(p*q),kind);
}

Hit sculpture(vec3 eye, vec3 ray, float t) {
    Hit h = Hit(50.0,vec3(0.0,1.0,0.0),0.0);
    if (visible(h,eye,ray,vec3(-0.9,-1.77,-8.38),vec3(0.361,0.43,-7.091))) {
        // Rose goblet. A glass meniscus meets the waist above a rolled foot.
        h = pulled(h,eye,ray,vec4(-0.048,-0.054,7.73,0.099),1.0,vec2(1.115,0.0));
        h = flare(h,eye,ray,vec4(-0.048,-0.214,7.73,0.0037),vec3(-0.061,0.066,0.064),8.0);
        h = flare(h,eye,ray,vec4(-0.048,-0.185,7.73,0.00418),vec3(0.0,0.041,0.772),8.0);
        h = flare(h,eye,ray,vec4(-0.048,-0.246,7.73,0.00426),vec3(-0.041,0.0,0.684),8.0);
        h = pulled(h,eye,ray,vec4(-0.048,-0.283,7.73,0.034),8.0,vec2(0.261,0.0));
        h = pulled(h,eye,ray,vec4(-0.048,-0.278,7.73,0.027),8.0,vec2(0.167,0.0));
    }
    if (visible(h,eye,ray,vec3(-1.869,-1.916,-8.713),vec3(0.751,4.429,-6.319))) {
        h = flare(h,eye,ray,vec4(-0.19,-0.153,7.58,0.0116),vec3(-0.168,0.188,0.224),8.0);
        h = pulled(h,eye,ray,vec4(-0.188,0.046,7.58,0.053),6.0,vec2(1.24,0.176));
        h = pulled(h,eye,ray,vec4(-0.191,-0.081,7.491,0.013),6.0,vec2(4.61,0.094));
        h = sweet(h,eye,ray,vec4(-0.177,-0.103,7.391,0.012),8.0);
        h = pulled(h,eye,ray,vec4(-0.141,-0.138,7.99,0.041),4.0,vec2(1.55,0.46));
        h = pulled(h,eye,ray,vec4(-0.16,0.087,7.76,0.033),1.0,vec2(4.37,0.19));
        h = pulled(h,eye,ray,vec4(0.01,0.464,8.37,0.023),1.0,vec2(8.23,0.081));
        h = pulled(h,eye,ray,vec4(-0.076,0.282,8.27,0.047),1.0,vec2(0.91,1.22));
        h = pulled(h,eye,ray,vec4(0.018,0.306,8.22,0.052),1.0,vec2(1.27,-0.25));
        h = pulled(h,eye,ray,vec4(-0.124,0.181,7.42,0.099),6.0,vec2(1.08,0.21));
        h = sweet(h,eye,ray,vec4(-0.135,0.237,6.71,0.042),1.0);
        h = sweet(h,eye,ray,vec4(-0.071,0.148,6.83,0.032),1.0);
        h = sweet(h,eye,ray,vec4(-0.109,0.116,6.77,0.019),2.0);
        h = pulled(h,eye,ray,vec4(-0.182,-0.014,7.62,0.022),6.0,vec2(5.42,0.031));
        h = pulled(h,eye,ray,vec4(-0.172,0.018,7.44,0.031),1.0,vec2(1.35,0.28));
        h = sweet(h,eye,ray,vec4(-0.148,0.056,7.54,0.029),6.0);
        h = sweet(h,eye,ray,vec4(0.038,0.239,7.85,0.022),1.0);
        h = sweet(h,eye,ray,vec4(0.002,0.213,7.82,0.014),1.0);
        h = sweet(h,eye,ray,vec4(-0.034,0.221,7.66,0.021),6.0);
        h = pulled(h,eye,ray,vec4(0.020,0.286,7.73,0.049),1.0,vec2(1.39,-0.08));
        h = sweet(h,eye,ray,vec4(-0.115,-0.165,7.532,0.042),6.0);
        h = sweet(h,eye,ray,vec4(-0.137,-0.185,7.478,0.022),1.0);
        h = pulled(h,eye,ray,vec4(-0.006,0.641,8.286,0.062),1.0,vec2(0.38,0.01));
        h = flare(h,eye,ray,vec4(-0.006,0.419,8.286,0.022),vec3(-0.144,0.239,0.24),1.0);
        h = pulled(h,eye,ray,vec4(-0.147,0.029,7.63,0.024),6.0,vec2(3.04,0.42));
        h = pulled(h,eye,ray,vec4(0.066,0.298,8.35,0.015),6.0,vec2(3.2,-0.17));
        h = pulled(h,eye,ray,vec4(0.043,0.303,8.31,0.018),6.0,vec2(3.44,-0.42));
        h = pulled(h,eye,ray,vec4(-0.025,0.35,8.068,0.015),6.0,vec2(2.79,-0.14));
        h = sweet(h,eye,ray,vec4(0.037,0.372,8.098,0.009),6.0);
        h = sweet(h,eye,ray,vec4(0.013,0.264,7.651,0.008),8.0);
        h = sweet(h,eye,ray,vec4(-0.147,0.072,7.018,0.016),8.0);
        h = sweet(h,eye,ray,vec4(-0.181,0.171,7.027,0.018),3.0);
        h = sweet(h,eye,ray,vec4(-0.164,0.154,6.981,0.013),6.0);
    }
    if (visible(h,eye,ray,vec3(0.321,-1.736,-7.816),vec3(1.323,2.752,-6.407))) {
        h = sweet(h,eye,ray,vec4(0.182,0.488,6.791,0.021),3.0);
        h = sweet(h,eye,ray,vec4(0.126,0.469,6.848,0.014),6.0);
        h = pulled(h,eye,ray,vec4(0.164,0.291,6.957,0.047),6.0,vec2(0.38,-0.17));
        h = flare(h,eye,ray,vec4(0.164,0.375,6.957,0.0057),vec3(-0.087,0.089,0.478),6.0);
        h = flare(h,eye,ray,vec4(0.164,0.371,6.957,0.0071),vec3(0.023,0.092,0.613),6.0);
        h = pulled(h,eye,ray,vec4(0.163,0.464,6.957,0.061),6.0,vec2(0.329,0.053));
        // Blown-glass neck and stem supporting a tiny cluster above the bowl.
        h = sweet(h,eye,ray,vec4(0.172,0.451,6.674,0.024),4.0);
        h = sweet(h,eye,ray,vec4(0.163,0.416,6.630,0.016),4.0);
        h = sweet(h,eye,ray,vec4(0.132,0.448,6.738,0.018),1.0);
        h = pulled(h,eye,ray,vec4(0.089,-0.194,7.439,0.0014),1.0,vec2(66.8,0.002));
        h = pulled(h,eye,ray,vec4(0.09,-0.109,7.438,0.014),7.0,vec2(1.42,-0.19));
        h = pulled(h,eye,ray,vec4(0.145,0.118,7.514,0.012),6.0,vec2(3.2,0.33));
        h = sweet(h,eye,ray,vec4(0.152,0.096,7.152,0.019),1.0);
        h = sweet(h,eye,ray,vec4(0.139,0.135,7.37,0.011),3.0);
        h = sweet(h,eye,ray,vec4(0.089,-0.265,7.452,0.012),7.0);
        h = pulled(h,eye,ray,vec4(0.131,0.064,7.32,0.013),6.0,vec2(2.14,-0.75));
        h = sweet(h,eye,ray,vec4(0.127,0.071,7.264,0.012),1.0);
        h = sweet(h,eye,ray,vec4(0.155,0.079,7.279,0.014),2.0);
    }
    float pitch = spacing();
    float down = TAU*(1.0-t);
    h = rising(h,eye,ray,vec4(0.157,0.226,6.39,0.073),2.0,pitch,down);
    h = rising(h,eye,ray,vec4(0.174,-0.013,6.95,0.081),3.0,1.08*pitch,down);
    h = rising(h,eye,ray,vec4(-0.165,0.405,6.38,0.061),2.0,0.891*pitch,down);
    h = rising(h,eye,ray,vec4(0.075,-0.088,6.12,0.016),1.0,0.64*pitch,down);
    h = rising(h,eye,ray,vec4(0.164,0.418,7.98,0.031),4.0,0.86*pitch,down);
    h = rising(h,eye,ray,vec4(-0.16,0.278,7.32,0.031),4.0,0.68*pitch,down);
    h = rolling(h,eye,ray,vec4(-0.087,-0.433,4.62,0.056),2.0,0.46*pitch,TAU*t);
    h = rolling(h,eye,ray,vec4(0.102,-0.455,4.62,0.033),3.0,0.46*pitch,TAU*t);
    h = rolling(h,eye,ray,vec4(0.141,-0.414,4.92,0.031),2.0,0.58*pitch,TAU*t);
    h = rolling(h,eye,ray,vec4(-0.018,-0.353,5.92,0.026),1.0,0.35*pitch,TAU*t);
    h = rolling(h,eye,ray,vec4(0.204,-0.355,5.54,0.046),4.0,0.35*pitch,TAU*t);
    // Shallow runnels pick up the same highlights as the moving sweets.
    h = pulled(h,eye,ray,vec4(-0.035,-0.377,5.84,0.019),2.0,vec2(0.244,-0.413));
    h = pulled(h,eye,ray,vec4(0.123,-0.413,5.33,0.025),3.0,vec2(0.261,0.481));
    h = pulled(h,eye,ray,vec4(-0.175,-0.402,5.49,0.019),1.0,vec2(0.187,0.274));
    for (int i=0; i<19; i++) {
        float q = float(i);
        float x = (fract(q*0.6573)-0.5)*0.484;
        h = rising(h,eye,ray,vec4(x,0.96*fract(q*0.9413),7.98+1.07*fract(q*0.6352),0.004+0.006*fract(q*0.742)),6.0,pitch*(0.429+0.503*fract(q*0.279)),down);
    }
    for (int i=0; i<21; i++) {
        float j = float(i);
        float a = fract(0.61803*j);
        float b = fract(0.4518*j);
        float c = fract(0.2477*j);
        float dir = 1.0;
        if (i>12) { dir=-1.0; }
        vec4 cluster = vec4((0.115+0.113*a)*dir,-0.33+0.145*c,6.07+1.01*b,0.007+0.041*a);
        h = sweet(h,eye,ray,cluster,1.0+floor(7.0*b));
        h = rising(h,eye,ray,vec4((0.096+0.33*a)*dir,0.67*c,6.97+1.33*b,0.005+0.019*c),1.0+floor(6.0*a),pitch*(0.39+0.72*b),down);
    }
    // Side bays curve around the opening view with taller, off-axis
    // vessels. Their flared feet sit on the same plane as the goblet.
    for (int i=0; i<12; i++) {
        float j = float(i);
        float side = 1.0;
        if (i%2==0) { side=-1.0; }
        float a = fract(0.71716*j+0.26);
        float b = fract(0.56419*j);
        float c = fract(0.31458*j);
        float x = (0.402+0.127*floor(0.5*j)+0.061*a)*side;
        float d = 5.09+1.64*a;
        float foot = STREET*LENS/d;
        float r = 0.061+0.082*b;
        float y = -0.156+0.46*c;
        if (abs((x*d/LENS-eye.x)*ray.z-(-d-eye.z)*ray.x)>1.91*r*d/LENS) { continue; }
        h = syrupThread(h,eye,ray,vec4(x,y,d,r*0.115),6.0);
        h = pulled(h,eye,ray,vec4(x,foot,d,r*0.59),1.0,vec2(0.37,a));
        h = pulled(h,eye,ray,vec4(x,y,d,r),1.0+floor(5.49*b),vec2(1.15+0.27*c,0.5*(b-0.5)));
        h = sweet(h,eye,ray,vec4(x+0.59*r,y+1.08*r,d,0.41*r),1.0+floor(5.9*a));
        h = rising(h,eye,ray,vec4(x+0.66*r,y+1.51*r,d-0.13,0.21*r),3.0,pitch*(0.62+0.41*c),down);
    }
    return h;
}

vec3 salon(vec3 p, float phi) {
    float az = atan(p.x,p.z+5.3);
    float post = fract(az*5.092958);
    float groove = abs(post-0.5);
    float glaze = cos(41.0*groove);
    float wash = sin(az*11.0+0.8*sin(p.y*0.73));
    vec3 wall = mix(vec3(0.40,0.028,0.17),vec3(0.97,0.23,0.50),0.5+0.49*wash);
    wall += vec3(0.08,0.21,0.43)*smoothstep(0.71,1.0,cos(4.0*az+0.73*p.y));
    wall *= 1.0-0.56*smoothstep(0.33,0.46,groove);
    wall += vec3(0.72,0.46,0.45)*smoothstep(0.949,1.0,glaze)*smoothstep(0.22,0.47,groove);
    float fluting = smoothstep(0.25,0.44,groove);
    float beams = 0.53+0.47*cos(43.0*az+1.39);
    wall += fluting*vec3(0.218,0.177,0.278)*pow(beams,3.0);
    wall += vec3(0.23,0.16,0.324)*pow(max(0.0,cos(7.0*az+0.92*sin(0.83*p.y))),6.0);
    wall += vec3(0.036,0.21,0.312)*smoothstep(0.42,0.94,cos(3.0*az-0.23*p.y))*smoothstep(-1.78,0.23,p.y);
    wall += vec3(0.22,0.18,0.25)*smoothstep(0.0,3.0,p.y);
    float sunlit = smoothstep(-0.16,1.51,p.x);
    float mist = smoothstep(-1.31,1.92,p.y);
    wall = mix(wall,vec3(0.46,0.39,0.66),0.65*(1.0-mist)*(1.0-smoothstep(0.12,1.91,abs(p.x))));
    wall = mix(wall,vec3(1.0,0.673,0.651),0.27*sunlit+0.12*mist);
    wall *= 1.0-0.34*pow(max(0.0,1.0-abs(p.y-STREET-0.26)*9.1),3.0);
    float base = max(0.0,1.0-abs(p.y-STREET-0.097)*8.9);
    wall *= 1.0-0.59*base;
    return wall+vec3(0.024,0.026,0.027)*pow(max(0.0,sin(16.0*p.y+phi+18.0*az)),18.0);
}

// The glass sees the ridges and colors of the rose colonnade. Refraction
// draws a second, compressed reflection along the inside of each rim.
vec3 atelier(vec3 p, vec3 direction, float phi) {
    float az = atan(direction.x,direction.z);
    float y = direction.y;
    float arch = 0.43*cos(7.0*az+0.29*p.y)+0.19*sin(5.8*y);
    float panel = smoothstep(0.84,0.97,cos(19.0*az+arch));
    float high = smoothstep(0.31,0.93,y);
    float foot = smoothstep(0.21,0.79,-y);
    float chandelier = smoothstep(0.83,1.0,cos(24.0*az))*smoothstep(0.52,0.91,y);
    float glassLevel = smoothstep(0.71,1.0,cos(9.3*y+2.4*arch+phi));
    vec3 pink = vec3(0.966,0.163,0.352);
    vec3 env = mix(pink,vec3(0.13,0.121,0.381),0.55+0.45*sin(4.0*az+p.x));
    env += panel*vec3(0.28,0.214,0.348);
    env += high*(vec3(0.46,0.27,0.326)+chandelier*vec3(0.43,0.47,0.58));
    env += foot*(0.38*pink+vec3(0.37,0.262,0.139)*glassLevel);
    return env;
}

vec3 blownSugar(Hit h, vec3 eye, vec3 ray, float phi) {
    vec3 n = normalize(h.normal);
    vec3 p = eye + ray * h.distanceTo;
    float id = h.kind;
    if (id>10.0) { id -= 10.0; }
    float optical = 0.0;
    if (id==6.0) { optical = 1.0; }
    vec3 paint = dye(id);
    float facing = clamp(dot(-ray,n),0.0,1.0);
    float edge = 1.0-facing;
    float ripple = 1.25*sin(6.1*n.x+3.1*n.z)+0.84*sin(9.9*n.y+1.1*cos(5.6*n.x-phi));
    float silk = 26.0*n.y+1.89*ripple+phi;
    float thread = sin(silk);
    n = normalize(n+vec3(cos(12.1*n.y+2.4*ripple),thread,sin(5.3*n.x+2.71*ripple))*(0.009+0.024*optical+0.024*edge));
    vec3 r = reflect(ray,n);
    vec3 inward = refract(ray,n,0.71);
    vec3 mirror = atelier(p,r,phi);
    vec3 inner = atelier(p,-reflect(inward,normalize(n+0.82*inward)),phi);
    float key = max(0.0,dot(n,normalize(vec3(0.794,0.63,0.33))));
    float fill = max(0.0,dot(n,normalize(vec3(-0.29,0.54,0.37))));
    float lamp = max(0.0,dot(r,normalize(vec3(0.72,0.63,0.11))));
    float west = max(0.0,dot(r,normalize(vec3(-0.69,0.62,-0.7))));
    float back = max(0.0,dot(r,normalize(vec3(0.39,-0.63,-0.71))));
    vec3 col = paint*(vec3(0.49,0.19,0.39)+vec3(0.62,0.87,0.88)*key+vec3(0.17,0.26,0.29)*fill);
    col += paint*vec3(0.19,0.14,0.16)*smoothstep(-0.36,0.86,n.y);
    col += vec3(0.211,0.013,0.029)*smoothstep(0.0,0.79,-n.y);
    col += vec3(0.013,0.074,0.194)*max(0.0,-n.x);
    // Saturated absorption in the center and clean Fresnel highlights.
    vec3 clear = inner*(0.53*paint+vec3(0.373,0.414,0.611));
    vec3 refracted = (inner+mirror)*0.5*paint;
    col = mix(col,mix(refracted,clear,optical),glassiness*(0.134+0.58*optical+0.148*edge));
    col = mix(col,mirror,glassiness*(0.047+0.54*pow(edge,1.83)));
    vec3 area = abs(r-normalize(vec3(0.71,0.73,0.07)));
    float windowLight = 1.0-smoothstep(0.59,1.19,max(area.x/0.32,max(area.y/0.28,area.z/0.41)));
    float upper = smoothstep(0.65,0.99,thread)*smoothstep(0.14,0.76,n.y);
    float lower = smoothstep(0.48,0.98,cos(11.8*n.y+1.13*ripple))*smoothstep(0.15,0.59,-n.y);
    float rim = 0.68*exp(-26.0*abs(facing-0.225-0.024*thread))+0.32*exp(-42.0*abs(facing-0.281));
    col += gloss*vec3(0.98,0.93,1.0)*(0.49*windowLight+0.39*pow(lamp,11.0)+0.26*pow(edge,3.0));
    col += gloss*vec3(0.996,0.762,0.771)*(0.23*pow(key,7.0)+0.83*pow(west,28.0));
    col += glassiness*vec3(0.817,0.55,0.716)*(upper*0.49+lower*0.26+rim*0.49)*smoothstep(0.04,0.54,edge);
    col += glassiness*vec3(1.0,0.48,0.174)*(0.41*pow(back,12.0)+0.107*lower);
    col += glassiness*optical*mirror*0.29;
    // Long arched window reflections along the upper third of the glass.
    float sheet = 1.0-smoothstep(0.16,0.29,abs(r.x-0.61+0.084*sin(5.2*r.y)));
    float glow = sheet*smoothstep(0.43,0.71,r.y)*(1.0-smoothstep(0.25,0.74,r.z));
    col += gloss*vec3(0.429,0.381,0.308)*glow;
    col += vec3(0.131,0.154,0.169)*smoothstep(-0.9,0.92,n.x+0.41*n.y);
    float broad = max(0.0,dot(r,normalize(vec3(0.784,0.561,0.121))));
    col += gloss*vec3(0.19,0.17,0.107)*pow(broad,4.0);
    if (id==8.0) {
        col = mix(col,vec3(1.0,0.58,0.676),0.32+0.25*facing);
        col += vec3(0.149,0.237,0.231)*smoothstep(0.21,0.79,n.x);
    }
    if (optical>0.0) {
        vec3 reflectedHall = salon(p+2.31*inward+0.41*n,phi);
        col = mix(col,reflectedHall,glassiness*(0.43+0.36*facing));
        col += glassiness*rim*vec3(0.39,0.31,0.236);
    }
    vec3 above = max(vec3(0.0),col-vec3(0.807));
    col -= above*above/(above+vec3(0.378));
    return col*(0.64+0.36*smoothstep(STREET,STREET+0.145,p.y));
}

// Refracted light bends the fine seams on the pink crystal tiles.
vec3 tileColor(vec2 p,float phi) {
    vec2 q = 3.6*p+0.34*vec2(sin(4.1*p.y+phi),cos(4.2*p.x+0.63*sin(3.2*p.y+phi)));
    q += 0.094*vec2(cos(12.3*q.y),sin(11.3*q.x));
    float row = floor(q.y);
    q.x += 0.28*cos(row*1.7);
    vec2 tile = floor(q);
    vec2 uv = abs(fract(q)-vec2(0.5));
    float glint = smoothstep(0.44,0.497,max(uv.x,uv.y));
    float shade = 0.45+0.34*sin(3.0*tile.x+5.6*tile.y);
    vec3 col = mix(vec3(0.80,0.12,0.32),vec3(0.96,0.39,0.38),shade);
    col += vec3(0.22,0.24,0.26)*glint;
    col += vec3(0.13,0.22,0.27)*pow(max(0.0,cos(7.2*p.x+5.5*p.y+phi)),12.0);
    float ripple = 4.5*p.y+2.8*sin(1.7*p.x-phi)+0.89*sin(6.9*p.y);
    float caustic = smoothstep(0.63,1.0,sin(2.14*ripple+2.41*sin(3.3*p.x+1.38*ripple)));
    col += vec3(0.18,0.132,0.092)*caustic;
    col += vec3(0.25,0.135,0.041)*smoothstep(-7.4,-4.0,p.y);
    vec2 basin = p-vec2(-0.277,-7.73);
    float depth = length(basin*vec2(1.0,0.83));
    float seam = sin(14.0*depth+0.8*sin(phi+6.0*basin.x));
    col += vec3(0.141,0.18,0.152)*smoothstep(0.76,1.0,seam)*exp(-0.87*depth);
    return col;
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
    float phi = TAU*t;
    vec3 eye = rigEye(vec3(0.0,0.0,0.0),6.8);
    vec3 ray = rigRay(coord,LENS,0.0);
    Hit h = sculpture(eye,ray,t);
    vec2 fromCenter = eye.xz+vec2(0.0,5.3);
    float inv = 1.0/max(0.0001,dot(ray.xz,ray.xz));
    float b = -dot(fromCenter,ray.xz)*inv;
    float wallAt = b+sqrt(max(0.0,b*b+(31.36-dot(fromCenter,fromCenter))*inv));
    if (wallAt<0.03) { wallAt=30.0; }
    float ground = 100.0;
    if (ray.y<0.0 && eye.y>STREET) { ground=(STREET-eye.y)/ray.y; }
    vec3 wall = salon(eye+ray*wallAt,phi);
    if (ground<min(wallAt,h.distanceTo)) {
        vec3 p = eye+ground*ray;
        vec3 nextRay = normalize(vec3(ray.x+0.01*cos(21.0*p.z+phi),-ray.y,ray.z+0.03*sin(6.3*p.x+phi)));
        Hit mirror = sculpture(p,nextRay,t);
        vec3 reflectance = wall;
        if (mirror.kind>0.0) {
            float kind = mirror.kind;
            if (kind>10.0) { kind -= 10.0; }
            vec3 n = normalize(mirror.normal);
            float shine = pow(max(0.0,dot(reflect(nextRay,n),normalize(vec3(0.91,0.82,0.13)))),14.0);
            reflectance = dye(kind)*(0.74+0.29*n.y)+vec3(0.64,0.51,0.46)*shine;
        }
        vec3 tile = mix(tileColor(p.xz,phi),reflectance,0.127+glassiness*0.263);
        float shade = min(length(p.xz-vec2(-0.275,-7.73)),length(p.xz-vec2(-1.04,-7.58)));
        return tile*(0.53+0.47*smoothstep(0.097,0.61,shade));
    }
    if (h.kind<0.5 || h.distanceTo>wallAt) { return wall; }
    return blownSugar(h,eye,ray,phi);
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
