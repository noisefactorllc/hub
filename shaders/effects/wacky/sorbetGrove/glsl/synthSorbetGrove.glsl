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
uniform float petals;
uniform float breeze;
uniform float alpha;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
uniform sampler2D inputTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float LENS = 1600.0;

const vec4 CANOPY[27] = vec4[27](
    vec4(-0.24525, -0.340875, -3.6, 0.126),
    vec4(-0.1153125, -0.6169219, -3.69, 0.0530438),
    vec4(0.418, -0.5760562, -4.18, 0.0653125),
    vec4(0.0529375, -0.6099844, -3.85, 0.0601563),
    vec4(-0.4767, -0.4497437, -4.54, 0.051075),
    vec4(0.07525, -0.704375, -2.8, 0.0455),
    vec4(0.5635875, 0.4979062, -6.78, 0.3008625),
    vec4(-0.498675, 0.8578125, -7.32, 0.343125),
    vec4(0.0834812, -0.7344094, -3.61, 0.0406125),
    vec4(0.191, -0.7460938, -3.82, 0.04775),
    vec4(-0.83, 0.4539063, -8.3, 0.249),
    vec4(-0.063, -0.483525, -5.04, 0.063),
    vec4(0.2805313, 0.4983906, -9.55, 0.214875),
    vec4(0.8136625, 1.2820312, -10.94, 0.1982875),
    vec4(-0.17355, 0.9870656, -11.57, 0.1590875),
    vec4(0.313425, 1.7424937, -11.94, 0.3208875),
    vec4(1.0111562, 1.1848281, -12.35, 0.3010312),
    vec4(-0.0181875, 2.7326719, -14.55, 0.36375),
    vec4(0.58225, 3.0097188, -13.7, 0.667875),
    vec4(-0.8338, 3.3873125, -15.16, 0.28425),
    vec4(-1.1668125, 1.7502187, -12.7, 0.4206875),
    vec4(1.040175, 2.2860563, -12.42, 0.2484),
    vec4(1.0909813, 2.1598906, -10.09, 0.5423375),
    vec4(-0.618, -0.177, -9.6, 0.168),
    vec4(-0.62425, 2.457275, -18.16, 0.17025),
    vec4(-0.0520313, 1.9303594, -16.65, 0.1560937),
    vec4(-1.1664, 2.3076, -11.52, 0.3168));

const vec4 STRUCTURE[27] = vec4[27](
    vec4(1.0, 0.49, -0.718875, 0.82),
    vec4(3.0, 0.26, -0.7529906, 0.95),
    vec4(2.0, 0.35, -0.7798312, 1.02),
    vec4(6.0, 0.52, -0.7591719, 1.05),
    vec4(3.0, 0.29, -0.7278187, 0.74),
    vec4(3.0, 0.42, -0.772625, 0.87),
    vec4(2.0, 0.36, -0.6292688, 0.9),
    vec4(4.0, 0.39, -0.1669875, 0.79),
    vec4(5.0, 0.49, -0.8381969, 0.75),
    vec4(5.0, 0.4, -0.8463688, 0.6),
    vec4(8.0, 0.17, -0.7495938, 0.97),
    vec4(5.0, 0.37, -0.741825, 1.08),
    vec4(2.0, 0.45, -0.2238281, 0.8),
    vec4(6.0, 0.46, -0.1538437, 1.07),
    vec4(1.0, 0.37, -0.2928656, 0.61),
    vec4(7.0, 0.27, 0.4216313, 0.89),
    vec4(5.0, 0.44, 0.2585781, 0.99),
    vec4(8.0, 0.32, 0.6047344, 0.81),
    vec4(1.0, 0.3, 0.7149688, 0.92),
    vec4(1.0, 0.25, 1.2838625, 1.05),
    vec4(2.0, 0.25, 0.4802187, 0.72),
    vec4(3.0, 0.24, 0.5239687, 0.83),
    vec4(4.0, 0.23, 0.9617031, 1.09),
    vec4(2.0, 0.35, -0.441, 0.78),
    vec4(3.0, 0.23, 0.391575, 1.09),
    vec4(6.0, 0.44, 0.4734844, 1.13),
    vec4(3.0, 0.21, 1.1052, 0.82));

const vec4 FLOSS[19] = vec4[19](
    vec4(-0.2495812, -0.6435281, -2.61, 0.1582312),
    vec4(-0.28925, -0.5890625, -2.6, 0.07475),
    vec4(0.2336937, -0.6128156, -2.69, 0.1345),
    vec4(0.3245, -0.5706406, -2.95, 0.081125),
    vec4(-0.0544, -0.5219, -5.44, 0.272),
    vec4(-0.25335, -0.3536344, -5.63, 0.211125),
    vec4(0.11715, -0.392275, -5.68, 0.1349),
    vec4(0.3130875, -0.7283812, -4.14, 0.2147625),
    vec4(0.5061875, -0.2238906, -6.23, 0.171325),
    vec4(0.695625, -0.1927875, -6.36, 0.131175),
    vec4(-0.462, 0.0462, -7.04, 0.1628),
    vec4(-0.7128812, 0.3350969, -6.83, 0.2689313),
    vec4(0.6822687, 0.0847906, -6.31, 0.1262),
    vec4(-0.8596687, 1.6322469, -8.99, 0.4157875),
    vec4(-0.9978438, 1.5938531, -8.63, 0.3074438),
    vec4(-0.396375, 1.0428438, -15.1, 0.86825),
    vec4(0.6702375, 1.8074438, -17.58, 1.2415875),
    vec4(-0.3506562, -0.3613906, -11.45, 0.6225937),
    vec4(0.941175, -0.5974125, -10.68, 0.54735));

const vec4 CLOUDS[19] = vec4[19](
    vec4(0.71, 1.0, -0.4, 0.0),
    vec4(0.92, 2.0, -0.42, 0.0),
    vec4(0.93, 1.0, -0.4, 0.0),
    vec4(0.95, 2.0, -0.2, 0.0),
    vec4(1.03, 1.0, 0.15, 0.0),
    vec4(0.95, 1.0, -0.35, 0.0),
    vec4(1.72, 2.0, 0.28, 0.0),
    vec4(0.47, 1.0, 0.35, 0.0),
    vec4(0.77, 1.0, -0.32, 0.0),
    vec4(1.41, 1.0, 0.09, 0.0),
    vec4(1.52, 1.0, -0.48, 0.0),
    vec4(0.72, 1.0, -0.49, 0.0),
    vec4(0.56, 1.0, 0.3, 0.0),
    vec4(1.12, 2.0, -0.41, 0.0),
    vec4(1.48, 1.0, -0.4, 0.0),
    vec4(0.67, 1.0, -0.35, 0.0),
    vec4(0.78, 1.0, 0.2, 0.0),
    vec4(0.52, 2.0, 0.1, 0.0),
    vec4(0.85, 1.0, -0.2, 0.0));

const vec4 SWEETS[34] = vec4[34](
    vec4(0.284275, -0.4328531, -5.69, 0.147025),
    vec4(0.337, -0.5231094, -4.35, 0.0874062),
    vec4(0.28305, -0.5369625, -4.44, 0.07215),
    vec4(0.200925, -0.5829469, -4.23, 0.0793125),
    vec4(0.258775, -0.4880875, -4.52, 0.081425),
    vec4(-0.029575, -0.7150812, -3.38, 0.088725),
    vec4(0.0648375, -0.7743094, -3.99, 0.1471313),
    vec4(0.3342625, -0.8052688, -4.42, 0.09945),
    vec4(-0.462275, -0.7286469, -4.51, 0.11275),
    vec4(-0.5262125, -0.6873281, -4.73, 0.153725),
    vec4(-0.4683, -0.5533187, -4.46, 0.1142875),
    vec4(-0.1248, -0.7452, -3.84, 0.0624),
    vec4(-0.094, -0.682675, -3.76, 0.04935),
    vec4(-0.3714187, -0.3426469, -8.37, 0.0732375),
    vec4(-0.587925, -0.3137062, -7.02, 0.043875),
    vec4(-0.329925, 0.3952875, -9.96, 0.068475),
    vec4(0.579025, 0.1775313, -8.74, 0.2021125),
    vec4(0.6210313, -0.1226406, -8.35, 0.1617812),
    vec4(0.62525, 0.0230625, -8.2, 0.1025),
    vec4(-0.42875, 0.6951875, -9.8, 0.116375),
    vec4(-0.5455687, 3.0315094, -16.47, 0.0514687),
    vec4(-0.7294625, 3.4567813, -17.42, 0.108875),
    vec4(-1.2682312, 3.5075906, -14.19, 0.0886875),
    vec4(-0.463775, 2.3233344, -14.27, 0.07135),
    vec4(-0.1718063, 2.6933156, -16.17, 0.0606375),
    vec4(-0.06025, -0.6702813, -4.82, 0.054225),
    vec4(0.0924, -0.79275, -3.36, 0.0399),
    vec4(-0.2588125, 0.3819062, -10.1, 0.1199375),
    vec4(-0.0767938, 0.8691656, -11.17, 0.16755),
    vec4(-0.13975, 0.7301937, -11.18, 0.1327625),
    vec4(-0.041925, 0.5764687, -11.18, 0.1467375),
    vec4(-0.1356125, 0.6530813, -11.42, 0.14275),
    vec4(-0.0416563, 1.7287344, -13.33, 0.1499625),
    vec4(0.0433563, 0.2942031, -9.91, 0.1858125));

const vec4 PEARLS[34] = vec4[34](
    vec4(5.0, 1.03, 0.0, 0.0),
    vec4(6.0, 2.5, 0.0, 0.0),
    vec4(6.0, 2.24, 0.0, 0.0),
    vec4(6.0, 1.39, 0.0, 0.0),
    vec4(6.0, 1.47, 0.0, 0.0),
    vec4(6.0, 0.82, 0.0, 0.0),
    vec4(5.0, 0.35, 0.0, 0.0),
    vec4(5.0, 0.78, 0.0, 0.0),
    vec4(6.0, 0.32, 0.0, 0.0),
    vec4(1.0, 0.32, 0.0, 0.0),
    vec4(1.0, 0.29, 0.0, 0.0),
    vec4(6.0, 0.29, 0.0, 0.0),
    vec4(1.0, 0.26, 0.0, 0.0),
    vec4(5.0, 0.95, 0.0, 0.0),
    vec4(5.0, 1.1, 0.0, 0.0),
    vec4(2.0, 1.62, 0.0, 0.0),
    vec4(5.0, 1.16, 0.0, 0.0),
    vec4(6.0, 0.37, 0.0, 0.0),
    vec4(1.0, 0.36, 0.0, 0.0),
    vec4(5.0, 1.39, 0.0, 0.0),
    vec4(1.0, 0.96, 0.0, 0.0),
    vec4(2.0, 1.04, 0.0, 0.0),
    vec4(2.0, 1.29, 0.0, 0.0),
    vec4(1.0, 1.28, 0.0, 0.0),
    vec4(6.0, 1.14, 0.0, 0.0),
    vec4(2.0, 1.02, 0.0, 0.0),
    vec4(5.0, 0.81, 0.0, 0.0),
    vec4(6.0, 0.62, 0.0, 0.0),
    vec4(1.0, 0.37, 0.0, 0.0),
    vec4(1.0, 0.42, 0.0, 0.0),
    vec4(6.0, 0.33, 0.0, 0.0),
    vec4(1.0, 1.6, 0.0, 0.0),
    vec4(6.0, 1.55, 0.0, 0.0),
    vec4(5.0, 0.71, 0.0, 0.0));

struct Hit {
    float range;
    vec3 n;
    float kind;
    float band;
};

// Anchor the fine strands to the candy instead of the viewport.
float fleck(vec2 p) {
    uvec2 a = uvec2(ivec2(floor(p)));
    uint k = a.x * 2246822519u + a.y * 3266489917u;
    k = (k ^ (k >> 16u)) * 2246822519u;
    return float(k ^ (k >> 13u)) * 2.32830643654e-10;
}

float vapor(vec2 p) {
    vec2 a = floor(p);
    vec2 r = fract(p);
    vec2 f = r*r*(vec2(3.0)-2.0*r);
    float b = mix(fleck(a), fleck(a+vec2(1.0,0.0)), f.x);
    float c = mix(fleck(a+vec2(0.0,1.0)), fleck(a+vec2(1.0)), f.x);
    return mix(b,c,f.y);
}

float fibers(vec2 p) {
    return 0.48*vapor(p)+0.27*vapor(p*2.08)+0.16*vapor(p*4.27)+0.09*vapor(p*8.81);
}

// Solve the near root in scaled coordinates to keep small distant caps stable.
float crossing(vec3 v, vec3 d) {
    float inv = 1.0/max(dot(d,d),0.000001);
    float b = dot(v,d)*inv;
    vec3 side = v-b*d;
    float q = 1.0-dot(side,side);
    if (q <= 0.0) { return -1.0; }
    return b-sqrt(max(q*inv,0.0));
}

Hit sweet(Hit h, vec3 eye, vec3 ray, vec4 p, float kind, float stretch) {
    vec3 axes = vec3(1.0,stretch,1.0)*p.w;
    vec3 v = p.xyz-eye;
    if (eye.z-p.z-axes.z > h.range || abs(v.x*ray.z-v.z*ray.x) > p.w) { return h; }
    float d = crossing(v/axes,ray/axes);
    if (d > 0.001 && d < h.range) {
        return Hit(d,normalize((ray*d-v)/(axes*axes)),kind,0.0);
    }
    return h;
}

Hit mushroom(Hit h, vec3 eye, vec3 ray, vec4 c, vec4 data) {
    vec3 v = c.xyz-eye;
    float horizontal = ray.x*v.z - ray.z*v.x;
    if (abs(horizontal) > c.w) { return h; }
    float radius = c.w*data.y;
    float a = max(dot(ray.xz,ray.xz),0.00001);
    float delta = radius*radius*a-horizontal*horizontal;
    if (delta > 0.0) {
        float d = (dot(ray.xz,v.xz)-sqrt(max(delta,0.0)))/a;
        float y = eye.y+ray.y*d;
        if (d > 0.001 && d < h.range && y <= c.y && y >= min(-0.83,data.z)) {
            vec2 n = (ray.xz*d-v.xz)/radius;
            float height = (c.y-y)/c.w;
            return Hit(d,vec3(n.x,0.0,n.y),10.0+data.x,height);
        }
    }
    return h;
}

// A flatter underside catches the bright up-light from the syrup path.
Hit canopy(Hit h, vec3 eye, vec3 ray, vec4 c, vec4 data) {
    vec3 v = c.xyz-eye;
    vec3 side = v-ray*dot(v,ray);
    if (dot(side,side) > 1.48*c.w*c.w) { return h; }
    vec3 axes = vec3(1.0,data.w,0.96)*c.w;
    float d = crossing(v/axes,ray/axes);
    if (d <= 0.001 || ray.y*d < v.y) {
        axes.y = axes.y*0.56;
        d = crossing(v/axes,ray/axes);
    }
    if (d > 0.001 && d < h.range) {
        vec3 n = normalize((ray*d-v)/(axes*axes));
        return Hit(d,n,data.x,0.0);
    }
    return h;
}

// Wisps crossing the envelope break the outline of each cotton tuft.
Hit cotton(Hit h, vec3 eye, vec3 ray, vec4 p, vec4 data, float t) {
    vec3 v = p.xyz-eye;
    float b = dot(v,ray);
    vec3 q = ray*b-v;
    if (b-p.w > h.range || dot(q,q)>6.0*p.w*p.w) { return h; }
    vec2 side = vec2(-ray.z,ray.x);
    if (dot(side,side) < 0.000001) { side = vec2(1.0,0.0); }
    side = normalize(side);
    vec2 profile = vec2(dot(q.xz,side)-data.z*q.y,q.y/data.x)/p.w;
    if (dot(profile,profile) > 1.0) { return h; }
    vec2 u = profile*4.22 + p.xy*3.18;
    u.x += 0.32*breeze*sin(t+u.y*0.91+p.z);
    float textureField = fibers(u);
    vec2 tuft = profile+0.058*vec2(textureField-0.5,vapor(u*0.91)-0.5);
    float angle = p.z*1.63+data.z+0.08*breeze*sin(t+p.y);
    vec2 arm = vec2(cos(angle),sin(angle));
    float front = 0.0;
    vec3 normal = vec3(0.0);
    // Fuse the overlapping tufts in depth and let light follow their rounded crowns.
    for (int bud = 0; bud < 9; bud++) {
        float radius = 0.315+0.071*arm.x*arm.y+0.085*(textureField-0.5);
        vec2 delta = tuft-arm*(0.453+0.063*arm.x);
        if (bud == 0) {
            radius = 0.478;
            delta = tuft;
        }
        float disc = radius*radius-dot(delta,delta);
        if (disc > 0.0) {
            float z = sqrt(disc);
            float depth = z+0.10*arm.x*arm.x;
            float blend = smoothstep(-0.084,0.084,depth-front);
            normal = mix(normal,vec3(delta,z)/radius,blend);
            front = max(front,depth);
        }
        arm = vec2(arm.x-arm.y,arm.x+arm.y)*0.70710678;
    }
    float d = b-p.w*front*0.73;
    if (front > 0.0 && d > 0.001 && d < h.range) {
        return Hit(d,normalize(normal+vec3(tuft*0.59,0.0)),20.0+data.y,textureField);
    }
    return h;
}

// The rays sample a ring of curved petals on either side of the eye of the flower.
Hit flower(Hit prior, vec3 eye, vec3 ray, vec3 heart, float size, float t, float kind) {
    vec3 v = heart-eye;
    vec3 q = ray*dot(v,ray)-v;
    if (dot(q,q)>1.62*size*size) { return prior; }
    Hit h = prior;
    vec2 screen = vec2(q.x, q.y*1.29);
    float azimuth = atan(screen.y,screen.x+0.0000001);
    for (int i = 0; i < 3; i++) {
        float layer = float(i);
        float stepAngle = TAU/(18.0-3.0*layer);
        float twist = layer*0.62+0.068*breeze*sin(t+layer);
        float bend = 0.118*sin(layer+1.87*length(screen)/size);
        float angle = floor((azimuth-twist-bend)/stepAngle+0.5)*stepAngle+twist+bend;
        float wave = breeze*sin(t*2.0+angle*3.0+layer);
        vec2 axis = vec2(cos(angle),sin(angle));
        vec2 across = vec2(-axis.y,axis.x);
        float span = 0.55 + petals*0.38 + wave*0.066 - 0.193*layer;
        float reach = size*span;
        vec3 axes = vec3(reach*0.506,size*(0.15-layer*0.012),size*0.112);
        vec3 center = v+vec3(axis*vec2(1.0,0.77)*(reach*0.66),size*(layer*0.128+wave*0.025-0.046*cos(3.0*angle)));
        vec2 s = center.xy*vec2(1.0,1.29);
        vec2 u = ray.xy*vec2(1.0,1.29);
        vec3 delta = vec3(dot(s,axis),dot(s,across),center.z);
        vec3 dir = vec3(dot(u,axis),dot(u,across),ray.z);
        float d = crossing(delta/axes,dir/axes);
        if (d > 0.001 && d < h.range) {
            vec3 local = (dir*d-delta)/(axes*axes);
            vec2 n = (axis*local.x+across*local.y)*vec2(1.0,1.29);
            h = Hit(d,normalize(vec3(n,local.z)),kind,layer);
        }
    }
    return sweet(h,eye,ray,vec4(heart+vec3(0.0,0.0,0.278*size),0.248*size),32.0,0.82);
}

// Travel a whole planting interval, retaining depth-dependent parallax.
// The spacing sets the tracking distance. A zero drift locks the camera.
float intervalWidth() {
    return 4.35+drift*4.1;
}

// Fold each projected row near its own center. A grazing view instead
// visits every overlapping bed and keeps these offsets at zero.
vec3 localView(vec3 eye, float slope, float period, vec3 center, float fold) {
    float x = eye.x+(center.z-eye.z)*slope-center.x;
    return eye-vec3(floor(x*fold+0.5)*period,0.0,0.0);
}

Hit garden(Hit prior, vec3 eye, vec3 ray, float t, float period, float fold, float slope) {
    Hit h = prior;
    float intercept = eye.x-eye.z*slope;
    float rayZ = abs(ray.z);
    for (int i = 0; i < 27; i++) {
        vec4 c = CANOPY[i];
        float offset = intercept+c.z*slope-c.x;
        float shift = floor(offset*fold+0.5)*period;
        if (rayZ*abs(offset-shift)>c.w || eye.z-c.z>h.range+c.w) { continue; }
        c.x += shift;
        h = mushroom(h,eye,ray,c,STRUCTURE[i]);
        h = canopy(h,eye,ray,c,STRUCTURE[i]);
    }
    for (int j = 0; j < 34; j++) {
        vec4 p = SWEETS[j];
        float offset = intercept+p.z*slope-p.x;
        float shift = floor(offset*fold+0.5)*period;
        if (rayZ*abs(offset-shift)>p.w || eye.z-p.z>h.range+p.w) { continue; }
        p.x += shift;
        if (j >= 19 && j <= 24) {
            p.y += p.w*breeze*0.54*sin(t*2.0+float(j));
        }
        h = sweet(h,eye,ray,p,PEARLS[j].x,PEARLS[j].y);
    }
    // Groups of blue buttons fill the hollows between the taller stems.
    for (int band = 0; band<3; band++) {
        float zBand = -6.9-2.58*float(band);
        vec3 nearEye = localView(eye,slope,period,vec3(0.0,0.0,zBand),fold);
        for (int seed = 0; seed<6; seed++) {
            float k0 = float(seed+6*band);
            vec3 root = vec3(0.29*sin(2.4*k0)+0.14*float(seed)-0.39,-0.61+0.41*sin(4.47*k0),zBand);
            float size = 0.081+0.043*cos(k0*2.19);
            h = sweet(h,nearEye,ray,vec4(root,size),5.0+floor(0.5+0.41*sin(k0*6.65)+0.48*cos(k0)),1.18);
        }
    }
    for (int k = 0; k < 19; k++) {
        vec4 puff = FLOSS[k];
        float offset = intercept+puff.z*slope-puff.x;
        float shift = floor(offset*fold+0.5)*period;
        if (rayZ*abs(offset-shift)>1.93*puff.w || eye.z-puff.z>h.range+2.61*puff.w) { continue; }
        vec3 local = eye-vec3(shift,0.0,0.0);
        h = cotton(h,local,ray,puff,CLOUDS[k],t);
    }
    vec3 bloom = localView(eye,slope,period,vec3(0.05,0.0,-7.78),fold);
    h = flower(h,bloom,ray,vec3(0.059,-0.057,-7.78),0.376,t,30.0);
    h = flower(h,bloom,ray,vec3(0.041,-0.31,-7.65),0.249,t+0.7,31.0);
    // Short stems rise through the low beds between the taller stands.
    for (int ring = 0; ring < 4; ring++) {
        float row = float(ring);
        float z = 3.77+1.66*row;
        if (ray.z<=0.0 && eye.z+z > h.range+0.38) { break; }
        if (ray.z>0.0 && eye.z+z > 0.38) { continue; }
        float count = 11.0+row;
        float gap = period/count;
        float bias = 0.53+0.28*sin(2.1*row);
        float center = (intercept-z*slope)/gap-bias;
        float wing = 0.62/max(rayZ,0.0001);
        float lo = ceil(center-wing);
        float hi = floor(center+wing);
        if (fold==0.0) {
            lo = -floor(0.5*count);
            hi = lo+count-1.0;
        }
        for (int m = 0; m < 14; m++) {
            float index = lo+float(m);
            if (index > hi) { break; }
            float wrap = index-count*floor(index/count+0.501);
            float x = (index+bias)*gap;
            float relative = abs(wrap+bias)*gap;
            if (min(relative,period-relative)<0.72) { continue; }
            float r0 = fleck(vec2(wrap,row+6.0));
            float r1 = fleck(vec2(wrap+121.0,row+19.0));
            float radius = (0.185+0.173*r0)*gap;
            float height = -0.711+0.261*row+0.437*r1;
            vec4 cap = vec4(x,height,-z,radius);
            vec4 shape = vec4(1.0+floor(7.0*r1),0.241+0.171*r0,-0.85,0.79+0.23*r1);
            h = mushroom(h,eye,ray,cap,shape);
            h = canopy(h,eye,ray,cap,shape);
            if (ring < 2) {
                float button = gap*(0.062+0.068*r1);
                vec4 pin = vec4(x-0.29*gap,-0.724+0.127*r0,-z+0.17,button);
                vec4 form = vec4(1.0+floor(7.0*r0),0.54,-0.84,0.91);
                h = mushroom(h,eye,ray,pin,form);
                h = canopy(h,eye,ray,pin,form);
            }
            vec4 bead = vec4(x+0.35*gap,height-0.208+0.08*r1,-z,radius*0.71);
            h = sweet(h,eye,ray,bead,3.0+floor(4.0*r0),1.29);
        }
    }
    for (int bud = 1; bud < 4; bud++) {
        float number = float(bud);
        vec3 heart = vec3(period*(number*0.25-0.012),0.25+0.22*sin(number*1.83),-6.41+0.61*cos(2.7*number));
        if (heart.x>0.5*period) { heart.x -= period; }
        vec3 local = localView(eye,slope,period,heart,fold);
        h = flower(h,local,ray,heart,0.26+0.088*cos(number*2.88),t+number,30.0+float(bud%2));
    }
    // Bound the full interval of possible hits in each planting bed.
    // A side view sees several crowns in the same row along one ray.
    for (int j = 0; j < 14; j++) {
        float fi = float(j);
        float z = 3.22+fi*1.36;
        float depth = z+eye.z;
        float scale = z/LENS;
        float margin = 208.0*scale;
        if (ray.z <= 0.0 && depth-margin > -ray.z*h.range) { break; }
        if (ray.z >= 0.0 && depth > margin) { break; }
        if (ray.z <= 0.0 && depth < -margin) { continue; }
        if (ray.z >= 0.0 && depth+margin < -ray.z*h.range) { continue; }
        float x0 = eye.x-slope*depth;
        float extent = min(LENS*1.35,0.5*period/scale);
        float stretch = 1.0/max(abs(ray.z),0.00001);
        float edge = 193.0+21.0*sin(fi*7.04);
        float space = 174.0+131.0*sin(3.11*fi+1.12);
        float patchWidth = 168.0+6.0*fi;
        float offset = 143.0+51.0*sin(fi*1.88);
        if (j > 8) { offset = -0.5*patchWidth; }
        for (int k = 0; k < 2; k++) {
            float side = 1.0-2.0*float(k);
            float mid = side*(extent+edge)*0.5*scale;
            float shift = floor((x0-mid)*fold+0.5)*period;
            vec3 local = eye-vec3(shift,0.0,0.0);
            float point = (x0-shift)*side/scale;
            float reach = 0.37*space*stretch;
            float first = ceil((max(0.0,point-reach)-edge)/space-0.5);
            float last = floor((min(extent,point+reach)-edge)/space-0.5);
            for (int l = int(max(0.0,first)); l <= int(last); l++) {
                float id = float(l);
                float cx = side*(edge+(id+0.5)*space);
                float seed = fi*7.18+id*19.17+step(0.0,side)*61.73;
                float width = space*(0.256+0.112*sin(seed*1.41));
                width /= sqrt(1.0+(cx*cx)/(LENS*LENS));
                float height = -158.0+37.0*fi+176.0*sin(seed*3.71);
                float hue = 1.0+floor(8.0*fract(0.85674*seed));
                vec4 c = vec4(cx*scale,height*scale,-z,width*scale);
                vec4 data = vec4(hue,0.31+0.137*sin(seed),-0.84,0.94+0.152*sin(seed*0.53));
                h = mushroom(h,local,ray,c,data);
                h = canopy(h,local,ray,c,data);
            }
            float axis = offset+0.5*patchWidth;
            float farEdge = axis+floor((extent-axis)/patchWidth)*patchWidth;
            if (axis == 0.0 && k == 1) { axis = patchWidth; }
            float center = side*(axis+farEdge)*0.5*scale;
            float moveBy = floor((x0-center)*fold+0.5)*period;
            local = eye-vec3(moveBy,0.0,0.0);
            point = (x0-moveBy)*side/scale;
            float spread = 141.0*stretch;
            float startId = ceil((max(0.0,point-spread)-offset)/patchWidth-0.5-0.001);
            float endId = floor((min(extent,point+spread)-offset)/patchWidth-0.5);
            for (int l = int(max(0.0,startId)); l <= int(endId); l++) {
                float patchId = float(l);
                float anchor = (patchId+0.5)*patchWidth+offset;
                if (anchor == 0.0 && k == 1) { continue; }
                float mark = patchId*11.19+fi*6.871+step(0.0,side)*23.17;
                float radius = (82.0+14.0*sin(mark))*scale;
                float altitude = -0.769+0.33*radius+0.043*cos(mark);
                if (j > 2) { altitude = scale*(-233.0+37.0*fi+110.0*sin(mark*4.1)); }
                vec4 puff = vec4(side*anchor*scale,altitude,-z,radius);
                vec4 tuft = vec4(1.12+0.35*sin(mark*1.15),1.0+step(0.65,sin(mark*5.382)),0.21*sin(mark),0.0);
                h = cotton(h,local,ray,puff,tuft,t);
            }
        }
    }
    // The same planting interval extends behind the track for reverse views.
    if (eye.z+max(0.0,ray.z*h.range) > 0.18) {
        for (int j = 0; j < 9; j++) {
            float fi = float(j);
            float z = 1.26+1.87*fi;
            if (eye.z+max(0.0,ray.z*h.range)<z-1.1) { break; }
            float count = 7.0-floor(fi*0.43);
            float spacing = period/count;
            float lead = 0.5+0.27*sin(fi*2.41);
            float plane = ray.z*eye.x+ray.x*(z-eye.z);
            float x = 0.0;
            if (abs(ray.z)>0.00001) { x = plane/ray.z; }
            float reach = 1.35*spacing/max(abs(ray.z),0.00001);
            float first = ceil((x-reach+0.5*period)/spacing-lead);
            float last = floor((x+reach+0.5*period)/spacing-lead);
            for (int k = int(max(first,0.0)); k <= int(min(last,count-1.0)); k++) {
                float cx = (float(k)+lead)*spacing-0.5*period;
                float seed = fi*9.31+float(k)*17.17;
                float height = 0.327*fi+(0.97+0.106*fi)*sin(seed*2.594);
                float width = spacing*(0.257+0.145*sin(seed*7.621));
                float hue = 1.0+floor(8.0*fract(0.1973*seed));
                vec4 c = vec4(cx,max(-0.47,height),z,width);
                vec4 data = vec4(hue,0.28+0.106*sin(seed),-0.84,0.85+0.16*cos(seed*1.32));
                h = mushroom(h,eye,ray,c,data);
                h = canopy(h,eye,ray,c,data);
                float top = -0.58+0.31*fi+0.43*spacing*sin(1.713*seed);
                vec4 puff = vec4(cx+spacing*0.23,max(-0.69,top),z,spacing*0.53);
                vec4 form = vec4(1.24+0.28*sin(seed),1.0+step(0.66,cos(seed*2.845)),0.18*sin(seed),0.0);
                h = cotton(h,eye,ray,puff,form,t);
            }
        }
    }
    return h;
}

// Traverse the copies touched by this ray in front-to-back order.
// The margin admits crowns and foliage rooted across the cell boundary.
Hit woodland(vec3 eye, vec3 ray, float t) {
    float period = intervalWidth();
    Hit h = Hit(26.0,vec3(0.0),0.0,0.0);
    if (ray.y < -0.0001 && eye.y > -0.775) {
        h.range = min(h.range,(-0.775-eye.y)/ray.y+0.3);
    }
    float slope = 0.0;
    if (abs(ray.z)>0.00001) { slope = ray.x/ray.z; }

    float direction = 1.0;
    if (ray.x<0.0) { direction = -1.0; }
    float first = floor((eye.x-2.61*direction)/period+0.5);
    float fold = 0.0;
    int beds = 10;
    if (ray.z*period < -4.31) {
        first = 0.0;
        fold = 1.0/period;
        beds = 1;
    }
    for (int j = 0; j < beds; j++) {
        float center = (first+direction*float(j))*period;
        vec3 localEye = eye-vec3(center,0.0,0.0);
        float limit = -direction*localEye.x-0.5*period;
        if (beds > 1 && limit > 2.61+abs(ray.x)*h.range) { break; }
        h = garden(h,localEye,ray,t,period,fold,slope);
    }
    return h;
}

float wrapX(float x) {
    float period = intervalWidth();
    return x-period*floor(x/period+0.5);
}

// Color and grain join smoothly across the repeating grove.
vec2 waterUV(vec2 p) {
    float width = intervalWidth()/TAU;
    float angle = p.x/width;
    return vec2(width*sin(angle),p.y+0.19*(1.0-cos(angle)));
}

vec3 syrup(float kind) {
    if (kind < 1.5) { return vec3(1.0,0.126,0.55); }
    if (kind < 2.5) { return vec3(1.0,0.39,0.05); }
    if (kind < 3.5) { return vec3(1.0,0.67,0.025); }
    if (kind < 4.5) { return vec3(0.47,0.81,0.024); }
    if (kind < 5.5) { return vec3(0.036,0.76,0.83); }
    if (kind < 6.5) { return vec3(0.34,0.27,0.69); }
    if (kind < 7.5) { return vec3(1.0,0.39,0.03); }
    if (kind < 8.5) { return vec3(0.95,0.103,0.47); }
    if (kind < 30.5) { return vec3(1.0,0.31,0.65); }
    return vec3(1.0,0.56,0.046);
}

vec3 spun(Hit h, vec3 pos) {
    vec2 cloth = waterUV(pos.xy);
    float wool = fibers(cloth*13.7+pos.zy*4.2+1.27*h.n.xy);
    float refraction = h.band*0.37+0.39*h.n.y+0.09*h.n.x+0.43*wool+0.16*h.n.z;
    float dust = fleck(cloth*551.0)-0.5;
    vec3 low = vec3(0.469,0.058,0.331);
    vec3 high = vec3(1.0,0.487,0.585);
    if (h.kind > 21.5) {
        high = vec3(1.0,0.569,0.29);
        low = vec3(0.79,0.113,0.204);
    }
    float amber = 0.14+0.86*smoothstep(-0.89,0.51,pos.y)*smoothstep(-0.038,0.54,-cloth.x);
    low = mix(low,vec3(0.89,0.118,0.182),amber);
    high = mix(high,vec3(1.0,0.68,0.245),amber);
    vec3 body = mix(low,high,smoothstep(-0.02,1.01,refraction));
    body += vec3(0.16,0.17,0.17)*smoothstep(0.78,1.17,refraction);
    float fuzz = smoothstep(0.42,0.93,wool)*smoothstep(0.07,0.97,h.n.y+0.41);
    body = mix(body,vec3(1.0,0.63,0.61),0.33*fuzz);
    float rim = 1.0-smoothstep(0.0,0.46,h.n.z);
    return mix(body,high,0.51*rim)+vec3(dust*0.049);
}

vec3 chrome(Hit h, vec3 pos) {
    float kind = h.kind-10.0;
    float angle = atan(h.n.x,h.n.z);
    float flute = sin(angle*25.0+0.36*sin(4.0*h.band));
    float bounce = sin(angle*4.0+flute+sin(1.4*h.band));
    float glitter = pow(max(0.0,flute),8.0);
    vec3 tint = syrup(kind);
    if (kind == 4.0) { tint = vec3(0.99,0.69,0.28); }
    if (pos.z < -10.0) { tint = vec3(0.566,0.41,0.72); }
    float root = smoothstep(0.28,1.17,h.band);
    vec3 col = tint*(0.48+0.067*flute+0.128*bounce+0.136*h.n.z)+vec3(0.105,0.037,0.17);
    vec3 shine = mix(tint,vec3(0.83,1.0,0.96),0.65);
    col += shine*(0.12+0.209*glitter)*(0.68+0.34*bounce)*gloss;
    col += vec3(0.191,0.305,0.37)*smoothstep(0.52,1.0,bounce)*root*gloss;
    float groundBounce = smoothstep(0.56,0.8,-pos.y);
    col = mix(col,vec3(0.379,0.086,0.265),groundBounce*0.59);
    return col*(0.42+root*0.58);
}

vec3 candied(Hit h, vec3 pos, vec3 ray) {
    vec3 n = h.n;
    float rough = 0.0;
    if (h.kind == 7.0 || h.kind == 8.0 || h.kind == 32.0) {
        rough = 0.25;
        vec2 sugar = n.xy+vec2(0.12,-0.18)*n.z;
        n = normalize(n+rough*vec3(vapor(sugar*41.0)-0.5,fleck(sugar*97.0)-0.5,vapor(sugar*83.0)-0.5));
    }
    vec3 tint = syrup(h.kind);
    vec3 light = normalize(vec3(0.52,0.83,0.32));
    float lit = dot(light,n);
    vec3 base = tint*vec3(0.46,0.23,0.37)+vec3(0.156,0.028,0.13);
    vec3 col = mix(base,tint,smoothstep(-0.53,0.59,lit));
    col += vec3(0.251,0.079,0.128)*smoothstep(0.59,1.0,-n.y)*(0.56+0.44*cos(11.0*n.x));
    col += vec3(0.07,0.19,0.29)*smoothstep(0.56,1.0,n.y);
    col += vec3(0.13,0.21,0.25)*smoothstep(0.22,0.97,lit);
    vec3 reflection = reflect(ray,n);
    float edge = 1.0-clamp(dot(n,-ray),0.0,1.0);
    float sky = smoothstep(0.48,1.0,reflection.y-0.31*reflection.x);
    vec3 strip = normalize(vec3(-0.55,0.76,-0.31));
    float shine = pow(max(0.0,dot(reflection,strip)),20.0);
    float hot = pow(max(0.0,dot(reflection,light)),7.0);
    vec3 glints = vec3(0.63,0.73,0.91)*(0.35*sky+0.53*shine);
    glints += vec3(1.0,0.86,0.81)*hot*0.64;
    glints += vec3(1.5,1.4,1.3)*smoothstep(0.51,1.0,n.y)*edge*edge;
    glints += vec3(0.45,0.067,0.176)*smoothstep(0.66,1.0,-reflection.y)*edge;
    if (h.kind >= 30.0) {
        glints *= 0.33;
        col *= 0.83+0.072*h.band;
        col += vec3(0.135,0.046,0.045);
    }
    vec2 facet = n.xy*13.0+n.z*vec2(1.6,1.3);
    vec2 offset = floor(facet);
    float dust = fract(dot(fract(offset*vec2(0.444,0.739)),vec2(6.19,3.67)));
    float bead = length(fract(facet)-vec2(0.31+0.33*dust,0.5));
    float grain = (1.0-smoothstep(0.015,0.092+0.078*dust,bead))*smoothstep(0.64,0.85,dust);
    float ribs = sin(29.0*n.x+11.0*n.z+0.69*sin(n.y*24.0));
    if (h.kind==4.0) {
        vec3 lime = mix(vec3(0.99,0.66,0.037),vec3(0.39,0.87,0.034),smoothstep(-0.74,0.17,n.y+0.3*n.x));
        col = mix(col,lime,0.52+0.12*lit);
    }
    if (h.kind<7.0) {
        float pane = smoothstep(0.65,0.75,reflection.y)*smoothstep(0.17,0.42,reflection.z);
        glints += vec3(0.40,0.33,0.28)*pane*(0.72+0.28*reflection.x);
        col = mix(col,vec3(0.89,0.19,0.33),0.29*smoothstep(0.36,0.92,-n.y));
        col += vec3(0.32,0.13,0.05)*grain;
        col *= 0.88+0.14*smoothstep(-0.76,0.31,n.y);
        glints += vec3(0.61,0.83,0.91)*smoothstep(0.52,0.68,reflection.y)*(0.58*grain+0.13*smoothstep(0.93,0.99,ribs));
        col += vec3(0.19,0.095,0.074)*smoothstep(0.57,0.92,-n.y)*(0.5+0.5*ribs);
    }
    if (h.kind>=30.0) {
        col *= 0.86+0.17*smoothstep(-0.89,0.33,ribs);
        glints += vec3(0.39,0.14,0.26)*smoothstep(0.91,0.99,ribs);
    }
    return col+gloss*glints;
}

// Filter the shadows over the water while keeping a dark core where each root meets it.
float shadePool(vec2 p) {
    float contact = 1.0;
    for (int j = 0; j < 27; j++) {
        vec4 c = CANOPY[j];
        vec2 q = p-c.xz;
        q.x = wrapX(q.x);
        float r = c.w*STRUCTURE[j].y;
        contact = min(contact,smoothstep(0.0,0.045+0.39*c.w,length(q)-r));
    }
    for (int i = 0; i < 3; i++) {
        float fi = float(i);
        float z = 3.22+1.36*fi;
        float scale = z/LENS;
        float x = abs(p.x)/scale;
        float edge = 193.0+21.0*sin(fi*7.04);
        float space = 174.0+131.0*sin(3.11*fi+1.12);
        float id = floor((x-edge)/space);
        if (id >= 0.0) {
            float cx = edge+(id+0.5)*space;
            float d = length(vec2(scale*(x-cx),p.y+z));
            contact = min(contact,smoothstep(0.024,space*scale*0.43,d));
        }
    }
    return contact;
}

vec3 grove(vec3 eye, vec3 ray, float t) {
    Hit h = woodland(eye,ray,t);
    vec3 sky = mix(vec3(0.86,0.64,0.854),vec3(0.061,0.694,0.907),smoothstep(-0.04,0.22,ray.y));
    float halo = max(0.0, dot(ray,normalize(vec3(-0.055,0.258,-1.0))));
    sky += vec3(0.11,0.103,0.072)*pow(halo,240.0);
    vec3 haze = mix(vec3(0.654,0.168,0.46),vec3(0.536,0.654,0.955),smoothstep(0.042,0.358,ray.y));
    if (ray.y < -0.0001) {
        float d = (-0.775-eye.y)/ray.y;
        if (d > 0.0 && d < h.range) {
            vec2 world = (eye+ray*d).xz;
            world.x = wrapX(world.x);
            vec2 p = waterUV(world);
            float lace = fibers(p*vec2(6.0,11.0)+vec2(0.0,0.17*sin(t)));
            float ribbon = abs(0.61*sin(world.x*TAU*2.0/intervalWidth())+0.055*sin(p.y*9.0)+lace*0.08);
            vec3 floorCol = mix(vec3(0.99,0.54,0.56),vec3(0.46,0.14,0.42),smoothstep(0.012,0.344,ribbon));
            float pool = vapor(p*vec2(8.0,0.6)+2.45*vec2(lace,0.0));
            floorCol += vec3(0.6,0.59,0.33)*gloss*smoothstep(0.46,0.75,lace);
            floorCol += vec3(0.28,0.22,0.39)*(pool-0.59);
            if (h.kind > 20.0 && h.kind < 30.0) {
                floorCol *= 0.52+0.48*smoothstep(0.0,0.21,h.range-d);
            }
            floorCol *= vec3(0.83,0.70,0.79);
            floorCol = mix(vec3(0.274,0.048,0.225),floorCol,0.14+0.86*shadePool(world));
            return mix(floorCol,haze,0.86*smoothstep(4.2,10.0,d));
        }
    }
    if (h.kind == 0.0) { return sky; }
    vec3 pos = eye+ray*h.range;
    pos.x = wrapX(pos.x);
    vec3 color = vec3(0.0);
    if (h.kind >= 20.0 && h.kind < 30.0) {
        color = spun(h,pos);
    } else if (h.kind >= 10.0 && h.kind < 20.0) {
        color = chrome(h,pos);
    } else {
        color = candied(h,pos,ray);
    }
    float veil = 0.23*smoothstep(2.08,7.3,h.range)+0.39*smoothstep(8.8,18.0,h.range);
    if (h.kind >= 30.0) { veil *= 0.51; }
    float rose = smoothstep(0.022,0.18,-ray.y);
    color = mix(color,color*vec3(0.74,0.64,0.75)+vec3(0.12,0.034,0.093),rose);
    color *= vec3(0.72,0.58,0.73)+vec3(0.28,0.42,0.27)*smoothstep(-0.783,-0.672,pos.y);
    return mix(color,haze,veil+(1.0-veil)*smoothstep(23.0,26.0,h.range));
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
    eye *= 0.76;
    if (drift > 0.0) { eye.x += intervalWidth()*fract(fract(time)+phase); }
    vec3 localRay = normalize(vec3(855.0*p*(viewTanHalfFov/0.57735026919),-LENS));
    vec3 ray = vec3(dot(viewMatrix[0].xyz,localRay),dot(viewMatrix[1].xyz,localRay),dot(viewMatrix[2].xyz,localRay));
    fragColor = nmCompositeAlpha(vec4(grove(eye,ray,t),1.0));
}
