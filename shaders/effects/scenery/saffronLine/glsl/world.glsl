#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float curve;
uniform float snowline;
uniform float sunburst;
uniform float gold;
uniform float windage;
uniform float needles;
uniform float focus;
uniform sampler2D tilesTex;
uniform sampler2D rootsTex;
uniform sampler2D routeTex;
in vec2 v_texCoord;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float clockPhase() { return 6.28318530718*fract(time); }
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float saffronView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float lineZ() {
    if (!rigChanged()) { return 48.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(travel+advance/48.0);
}
float curveX(float z) {
    return 0.0043*z*z*(0.58+0.89*curve);
}

// Behind the camera, the same root record lies one period earlier.
// Convert its x coordinate back to rail space before bending it again.
vec4 rearTree(vec4 tree) {
    vec4 other = tree;
    if (tree.z>2.26) {
        other.z -= 48.0;
        other.x += curveX(other.z)-curveX(tree.z);
    }
    return other;
}


vec3 shotOrigin() {
    float t = clockPhase();
    float sway = sin(6.0*t+0.61)*0.025+sin(t*4.0)*0.037;
    return vec3(-0.218+0.38*(approach-0.5)+sway,1.34+0.51*(altitude-0.5)+0.013*sin(t*8.0),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Leave space for the catenary on the lake side. On the uphill
    // side climb over the cut before the camera reaches the larches.
    float dx = max(0.0,abs(eye.x)-0.79);
    float shoulder = mix(0.65,1.44,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.79)+dx/(1.0+dx/shoulder));
    float uphill = smoothstep(0.97,1.95,eye.x);
    eye.y = max(0.41,eye.y)+uphill*(1.62+1.09*max(0.0,eye.x-1.32));
    eye.z = 0.0;
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float up = 1.0-smoothstep(0.56,1.53,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.26);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.011*sin(4.0*t)+0.004*cos(6.0*t));
    vec2 yz = turn(vec2(p.y,1.04-0.172*up),0.066+0.023*sin(2.0*t+0.36));
    vec2 xz = turn(vec2(p.x,yz.y),0.15-0.116*up+0.048*sin(t)-0.06*(approach-0.5));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

float ridge(float p, float width) { return exp(-sq(p/width)); }

// Ridged limestone spines and bowls with a high snow line. Displace
// the snow boundary down the shadowed gullies and expose bare crests.

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.

// Grid X follows the parabolic rail cut. Solve the exit on either
// side of its apex, then intersect a short chord in the finest cell.

// The fallen needles lie at different angles on the ballast and sleepers.

// Rail, rail head, rack, fastenings and ties each have their own depth.
// Fade tooth and sleeper contrast before the gaps go subpixel.

// Approximate a whorl of drooping larch boughs in cylindrical coordinates.
// The individual sprays are resolved at several depths in the tree.
// Keep the nearest fragments in each pass. If a crown needs more,
// resume at the last depth and break ties by a stable branch index.
vec4 leavesAt[8];
vec2 branchAt[8];
int filled;
vec2 afterKey;

void placeLeaf(vec3 color, float opacity, float depth, int serial) {
    if (opacity<=0.0) { return; }
    vec2 key = vec2(depth,float(serial));
    if (depth<afterKey.x || (depth==afterKey.x && key.y<=afterKey.y)) { return; }
    int pos = min(filled,8);
    filled++;
    for (int stepId = 0; stepId<8; stepId++) {
        if (pos==0) { break; }
        vec2 prev = branchAt[pos-1];
        if (prev.x<depth || (prev.x==depth && prev.y<=key.y)) { break; }
        if (pos<8) {
            branchAt[pos] = prev;
            leavesAt[pos] = leavesAt[pos-1];
        }
        pos--;
    }
    if (pos<8) {
        branchAt[pos] = key;
        leavesAt[pos] = vec4(color,opacity);
    }
}

// Clip the tapered trunk to the root and tip before solving its
// surface. This also handles an axial ray through the top cap.
float trunkDepth(vec3 rel, vec3 rd, float height, float limit) {
    float lower = rel.y-0.017*height;
    float upper = rel.y+0.921*height;
    float nearD = 0.0001;
    float farD = limit;
    if (abs(rd.y)>0.0000001) {
        float a = lower/rd.y;
        float b = upper/rd.y;
        nearD = max(nearD,min(a,b));
        farD = min(farD,max(a,b));
    } else if (lower>0.0 || upper<0.0) { return -1.0; }
    if (farD<nearD) { return -1.0; }
    vec3 p = rd*nearD-rel;
    float r = 0.0288*height-0.027*p.y;
    float dr = 0.027*rd.y;
    float c = dot(p.xz,p.xz)-r*r;
    if (c<=0.0) { return nearD; }
    float b = dot(p.xz,rd.xz)+r*dr;
    vec2 v = r*rd.xz+dr*p.xz;
    float det = dot(v,v)-sq(p.x*rd.z-p.z*rd.x);
    if (det<0.0) { return -1.0; }
    float den = sqrt(det)-b;
    if (den<=0.0) { return -1.0; }
    float d = nearD+c/den;
    if (d>farD) { return -1.0; }
    return d;
}

void bole(vec3 ro, vec3 rd, float limit, vec4 axis, float seed, float t, bool sentinel, int idTree, float fade) {
    int serialBase = idTree*40;
    float height = axis.w;
    float r = 0.223*height;
    vec3 rel = axis.xyz-ro;
    float motion = saffronView();
    float horizontal = dot(rd.xz,rd.xz);
    float slope2 = max(0.01,horizontal);
    if (motion>0.0) {
        vec3 crown = rel+vec3(0.0,0.49*height,0.0);
        float closest = clamp(dot(crown,rd),max(0.0,afterKey.x),limit);
        vec3 gap = crown-rd*closest;
        if (dot(gap,gap)>sq(0.561*height)) { return; }
        slope2 = max(0.00000001,horizontal);
    }
    float mid = dot(rel.xz,rd.xz)/slope2;
    vec3 local = (rd*mid-rel)/height;
    float span = length(local.xz);
    float q = mid/height;
    if (motion<=0.0 && (span > 0.224 || q < -0.21 || mid-r*1.72 > limit || local.y < -0.24 || local.y > 1.22)) { return; }
    if (horizontal>0.00000001 && span>0.225) { return; }
    // Reject the whole crown outside the current depth interval. All
    // forks and shells lie inside the lateral bound of the tree.
    if (horizontal>0.011) {
        float extent = height*0.225/sqrt(horizontal)+0.0001;
        if (mid+extent<afterKey.x) { return; }
        if (filled>8 && mid-extent>branchAt[7].x) { return; }
    }
    float barkR = 0.0018+0.027*sat(1.0-local.y);
    float d = mid-height*sqrt(max(0.0,sq(barkR)-sq(span))/max(0.02,dot(rd.xz,rd.xz)));
    bool barkHit = span < barkR && local.y < 0.921 && local.y > -0.017;
    float barkFade = fade;
    if (motion>0.0) {
        float cone = trunkDepth(rel,rd,height,limit);
        if (barkHit && d>0.0 && cone>0.0) { d = mix(d,cone,motion); }
        else if (cone>0.0) { d = cone; barkHit = true; barkFade *= motion; }
        else { barkFade *= 1.0-motion; }
    }
    if (barkHit && d >= afterKey.x && d < limit && d > 0.0) {
        vec3 p = rd*d-rel;
        vec2 n = vec2(1.0,0.0);
        if (dot(p.xz,p.xz)>0.0) { n = normalize(p.xz); }
        float light = sat(dot(n,normalize(vec2(-0.846,0.54))));
        float detail = fbm(vec2(14.01*n.x+5.77*n.y,5.216*p.y));
        float groove = noise2(vec2(46.19*n.x+8.7*n.y,15.87*p.y)+vec2(detail*3.18));
        vec3 bark = vec3(0.289,0.181,0.093)*sq(0.471+detail)*(0.126+groove*1.061);
        bark *= vec3(0.336,0.389,0.453)+vec3(1.944,1.24,0.538)*light;
        float knot = noise2(vec2(162.3*n.x+115.77*n.y,69.11*p.y)+vec2(groove*4.36));
        bark *= 0.308+knot*1.023+0.391*detail;
        bark += vec3(0.153,0.138,0.098)*sq(knot)*smoothstep(0.5,0.74,groove);
        float curl = noise2(vec2(33.3*n.x+27.19*n.y,9.11*p.y)+vec2(2.71*detail));
        bark *= 0.23+1.18*smoothstep(0.19,0.63,curl);
        bark += vec3(0.26,0.233,0.171)*ridge(curl-0.41,0.049)*groove;
        placeLeaf(bark,barkFade,d,serialBase);
    }

    // Forks grow out on radial axes. Successive ranks alternate sides
    // and bend under the weight of the finer pendulous shoots.
    if (sentinel) {
        for (int j = 0; j < 17; j++) {
            float k = float(j);
            float a = 2.4*k+seed*10.37+0.34*sin(k*5.12+seed*91.0);
            vec2 axisB = vec2(cos(a),sin(a));
            vec2 plane = vec2(-axisB.y,axisB.x);
            float c = dot(plane,rd.xz);
            if (abs(c) < 0.029) { continue; }
            float d0 = dot(plane,rel.xz)/c;
            if (d0 < 0.128 || d0 > limit || d0<afterKey.x) { continue; }
            if (filled>8 && d0>branchAt[7].x) { continue; }
            vec3 p = (rd*d0-rel)/height;
            float s = dot(p.xz,axisB);
            if (s < 0.0 || s > 0.222 || p.y < 0.12 || p.y > 1.0) { continue; }
            float id = hashCell(ivec2(vec2(87.0,k)));
            float sway = windage*sin(2.0*t+6.0*seed+9.1*p.y+2.13*k)*s*(0.31+2.91*s);
            float arch = s*(0.73-1.19*id)-s*s*(2.03-3.01*id);
            float tier = (p.y+arch)*5.11+0.637*k+0.38*cos(k*2.7+seed*18.1)+0.103*k*p.y+sway;
            float rank = floor(tier);
            float h = hashCell(ivec2(vec2(k,rank)));
            float tip = 0.054+0.237*(1.071-p.y)*(0.48+0.52*h);
            float v = s/min(tip,0.22);
            if (v > 1.0) { continue; }
            float x = s*(61.0+51.6*h);
            float kink = noise2(vec2(0.71*x,h*67.21));
            float offset = fract(tier)-0.5+0.029*sin(0.67*x+6.28*h)+0.069*(kink-0.5);
            float aa = clamp(4.7*d0/(height*min(resolution.y,1.26*resolution.x)),0.0017,0.022);
            float stem = abs(offset)-0.0173*sq(1.0-v)-0.0011;
            float stick = (1.0-smoothstep(-aa,aa,stem))*(1.0-smoothstep(0.81,1.04,v));
            float side = 2.0*step(0.0,offset)-1.0;
            float len = abs(offset);
            float fork = x+0.83*kink+0.39*side-len*(3.71+3.17*kink);
            float sprig = floor(fork);
            float jitter = hashCell(ivec2(vec2(sprig+31.0*rank,k)));
            float reach = (0.07+0.26*jitter)*(0.27+0.73*sin(v*3.14159))*(0.79-0.21*side);
            float u = len/max(0.017,reach);
            float rachis = fract(fork)-0.33-0.21*jitter;
            float small = 1.0-smoothstep(0.0,0.047+aa*8.0,abs(rachis));
            float flux = 12.3*len+0.31*jitter+abs(rachis)*(0.47+0.28*h);
            float tuft = abs(fract(4.31*flux+0.37*side+0.39*rachis)-0.5);
            float fuzz = noise2(vec2(x*5.91,offset*53.7)+vec2(21.14*h));
            float spread = (0.10+0.41*fuzz)*(1.0-smoothstep(0.31,1.13,u));
            float comb = 1.0-smoothstep(0.03,0.44,tuft+0.47*abs(rachis)-0.19*fuzz);
            float axisTip = 0.51*(1.0-smoothstep(0.0,0.037,len));
            float leaf = max(small,smoothstep(-0.07,0.13,spread-abs(rachis))*comb);
            leaf = max(leaf,axisTip);
            leaf *= 1.0-smoothstep(0.77,1.04,u);
            float opacity = max(stick,leaf)*smoothstep(0.029,0.32,abs(c));
            opacity *= (1.0-smoothstep(0.911,0.996,p.y))*smoothstep(0.12,0.28,p.y)*(1.0-smoothstep(0.91,1.0,v));
            if (opacity < 0.01) { continue; }
            float key = sat(0.62+0.234*axisB.y-0.27*axisB.x+0.43*offset+0.21*jitter);
            vec3 leafCol = mix(vec3(0.291,0.091,0.003),vec3(2.48,1.04,0.021),sq(key)*(0.21+1.19*kink))*(0.44+0.85*fuzz);
            leafCol += vec3(1.37,0.81,0.17)*sq(key)*sq(fuzz)*v;
            vec3 barkCol = vec3(0.121,0.061,0.021)*(kink+0.17)*(0.31+key);
            vec3 lit = mix(leafCol,barkCol,stick);
            placeLeaf(lit,opacity*fade,d0,serialBase+1+j);
        }
    }
    // Sample along a chord of the conifer. Use tree-local coordinates
    // for the shadowed bark, stalks, branching sprays and sunlit tips.
    float span2 = sq(span);
    // Steep rays are nearly parallel to the cylindrical shells.
    // Resolve the same wind-driven sprays at successive crown heights.
    float overhead = motion*smoothstep(0.52,0.96,abs(rd.y));
    for (int layer = 0; layer < 20; layer++) {
        bool crosscut = layer>=10;
        if (crosscut && overhead<=0.0) { break; }
        if (!crosscut && overhead>=1.0) { continue; }
        int i = 9-layer;
        float side = 1.0;
        if (i >= 5) { side = -1.0; }
        float shell = 0.023+0.038*abs(float(i)-4.5);
        shell *= 1.0-0.175*sq(sin(57.1*seed+float(i)*0.42));
        if (!crosscut && span2 > sq(shell)) { continue; }
        float along = side*sqrt(max(0.0,sq(shell)-span2)/slope2);
        float z = mid+along*height;
        if (crosscut) {
            i = layer;
            float level = 0.158+0.083*float(layer-10)+0.016*sin(seed*37.1+float(layer)*2.71);
            z = (rel.y+level*height)/rd.y;
        }
        if (z >= limit || z < 0.17 || z<afterKey.x) { continue; }
        if (filled>8 && z>branchAt[7].x) { continue; }
        vec3 u = local+rd*along;
        if (crosscut) { u = (rd*z-rel)/height; }
        float l = length(u.xz);
        if (l>0.214 || l<0.0000001 || u.y < 0.111 || u.y > 1.0 || l > 0.222*(1.0-u.y)+0.067) { continue; }
        float a = 1.570796327*(2.0*step(0.0,u.z)-1.0);
        if (abs(u.x)>0.0000001) { a = atan(u.z,u.x); }
        float bough = sin(4.0*a+seed*15.3);
        float sway = 0.024*windage*cos(2.0*t+seed*17.0+u.y*8.6)*l;
        vec2 needleUV = vec2(u.x+0.79*u.z,u.y+0.211*u.z+sway)*height;
        float mass = noise2(needleUV*5.39);
        float whorl = (u.y+sway+0.21*l-0.456*l*l)*15.31+0.31*bough;
        float ring = floor(whorl);
        float phase = a*1.273239545+ring*0.618+seed;
        float twist = fract(phase)-0.5;
        float serial = floor(phase);
        float tip = 0.611+0.481*hashCell(ivec2(vec2(ring,serial-8.0*floor(serial/8.0))));
        float reach = 0.185*(1.039-u.y)*tip+0.019*mass+0.029;
        float v = l/reach;
        if (v > 1.07) { continue; }
        float lane = fract(whorl)-0.501-0.118*twist;
        float twig = sin(34.0*twist+1.21*ring);
        float branch = abs(lane);
        float bark = 1.0-smoothstep(0.013,0.046+0.16*z/71.0,branch);
        float spine = abs(lane-0.157*abs(twig));
        float spray = noise2(needleUV*23.77+vec2(seed*21.0));
        float fine = mix(noise2(needleUV*95.72),0.51,smoothstep(3.17,13.71,z));
        float leaflets = 0.552*mass+0.38*spray+0.332*fine-0.288*abs(twist);
        // Separate leaning needles with soft coverage as their spacing
        // approaches the footprint of one pixel on the crown.
        float tuft = 31.37*needleUV.x+7.39*needleUV.y+3.41*twist+0.37*fine;
        float filament = fract(tuft)-0.5;
        float blur = clamp(19.0*z/min(resolution.x,resolution.y),0.027,0.43);
        float split = 1.0-smoothstep(0.19-blur,0.19+blur,abs(filament));
        float nearby = 1.0-smoothstep(2.9,10.7,z);
        leaflets += nearby*0.274*(split-0.45);
        float fill = leaflets-0.162*v-0.184-1.19*min(spine,branch);
        float opacity = smoothstep(-0.061,0.103,fill)*smoothstep(0.0,0.23,1.065-v);
        opacity *= smoothstep(0.122,0.26,u.y+0.122*mass-0.079);
        float stick = bark*sat(1.17-1.46*abs(twist))*(1.0-smoothstep(0.43,0.98,v));
        opacity = max(stick,opacity);
        opacity *= (0.53+0.47*smoothstep(0.013,0.104,l));
        if (crosscut) { opacity *= (1.0-smoothstep(0.189,0.214,l))*overhead; }
        else { opacity *= smoothstep(0.0,0.031,shell-span)*(1.0-overhead); }
        opacity *= 1.0-smoothstep(0.883,1.0,u.y);
        opacity *= 1.0-smoothstep(0.28,0.501,abs(twist));
        if (sentinel) { opacity *= mix(0.219+0.63*smoothstep(6.0,14.0,z),1.0,overhead); }
        if (opacity < 0.029) { continue; }
        float direct = sat(0.321+0.538*dot(normalize(u.xz),vec2(-0.881,0.466))+0.232*mass+0.27*v);
        float glow = sat(0.103+0.63*direct+0.281*v+0.381*(spray-0.51)+0.31*(fine-0.5));
        float sun = smoothstep(0.934,1.032,seed+gold);
        vec3 spruce = vec3(0.063,0.075,0.026)*(0.127+2.75*sq(glow));
        vec3 autumn = mix(vec3(0.114,0.044,0.007),vec3(2.267,1.037,0.025),sq(glow)*glow);
        vec3 leaf = mix(spruce,autumn,sun);
        leaf += vec3(0.34,0.172,0.044)*pow(fine,6.0)*sun;
        leaf *= 1.0+nearby*0.51*(split-0.45);
        leaf *= (0.26+1.31*v)*(0.14+1.17*mass);
        leaf = mix(leaf,vec3(0.045,0.022,0.012),stick);
        float mist = smoothstep(10.0,43.0,z);
        leaf = mix(leaf,vec3(0.228,0.343,0.511),mist*0.31);
        placeLeaf(leaf,opacity*fade,z,serialBase+18+i);
    }
}

vec4 forest(vec3 ro, vec3 rd, vec4 bg, float t) {
    vec3 result = vec3(0.0);
    float trans = 1.0;
    float depth = bg.a;
    float motion = saffronView();
    afterKey = vec2(-1.0);
    ivec2 tile = clamp(ivec2(floor(32.0*rd.xy/max(0.00001,abs(rd.z))))+ivec2(48,40),ivec2(0),ivec2(95,79));
    vec4 masks = texelFetch(tilesTex,tile,0);
    int start = (int(floor((lineZ()+45.74)*0.5)))%24;
    // The mask covers at most the full tree set. The bound includes
    // every bark, fork and shell even if all enter the same ray.
    for (int batch = 0; batch<336; batch++) {
        filled = 0;
        for (int group = 0; group < 4; group++) {
            uint bits = uint(masks[group]);
            for (int k = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int rank = group*6+slot/4;
                int j = (slot%4)*24+(start+rank)%24;
                vec4 axis = texelFetch(rootsTex,ivec2(0,j),0);
                float z = axis.z;
                if (rd.z<0.0) { axis = rearTree(axis); z = -axis.z; }
                float forward = max(0.00001,abs(rd.z));
                if (z < -2.26 || z > 44.0 || z > bg.a*forward+2.76) { continue; }
                if (z+0.229*axis.w < afterKey.x*forward) { continue; }
                if (filled>8 && z-0.229*axis.w>branchAt[7].x*forward) { continue; }
                vec3 p = ro+rd*(z/forward);
                if ((!rigChanged() || forward>0.67) && (abs(p.x-axis.x) > 0.39*axis.w || p.y > axis.y+axis.w*1.32 || p.y < axis.y-0.32*axis.w)) { continue; }
                float seed = hashCell(ivec2(vec2(float(j),29.0)));
                float fade = mix(smoothstep(-1.87,-0.56,z),1.0,motion)*(1.0-smoothstep(35.0,44.0,z));
                bole(ro,rd,bg.a,axis,seed,t,j/24==2 && j%8==1,j,fade);
            }
        }
        for (int i = 0; i<8; i++) {
            if (i>=filled) { break; }
            vec4 sampleLeaf = leavesAt[i];
            result += trans*sampleLeaf.a*sampleLeaf.rgb;
            float next = trans*(1.0-sampleLeaf.a);
            if (trans>0.5 && next<=0.5) { depth = branchAt[i].x; }
            trans = next;
            if (trans<=0.0) { break; }
        }
        if (filled<=8 || trans<0.0000002) { break; }
        afterKey = branchAt[7];
    }
    return vec4(result+trans*bg.rgb,depth);
}

// Each bank follows the rail parabola. Intersect it in camera space,
// then resolve the taper and wind bend of the blades along its contour.
vec4 draw(vec2 uv) {
    vec4 hit = texelFetch(routeTex,ivec2(uv*vec2(textureSize(routeTex,0))),0);
    return forest(camera(),viewRay(uv),hit,clockPhase());
}

void main() { fragColor = draw(v_texCoord); }
