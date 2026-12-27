#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float ascend;
uniform float bankAngle;
uniform highp sampler2D poseTex;
uniform highp sampler2D boundsTex;
uniform highp sampler2D solarTex;
uniform highp sampler2D landTex;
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




// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
float procession(float z, float t) {
    float a = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}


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

vec3 authoredEye() {
    float t = 6.28318530718*fract(time);
    float z = 0.78*(approach-0.5);
    return vec3(0.53*procession(z,t)+0.197+0.82*(travel-0.5),0.961+0.539*altitude+0.023*sin(t*16.0),z);
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Follow the moving treads over the central valley. Outside the path
    // the track rises with the slip faces and clears the standing stones.
    float t = 6.28318530718*fract(time);
    float s = clamp(pos.z/0.81,-5.0,122.0);
    float riser = s*(0.171+0.031*ascend)+0.00311*sq(max(0.0,s-11.0));
    // Measure width across the path, including the bends where a tread
    // spans more of the x axis at a fixed depth.
    float slope = (procession(pos.z+0.405,t)-procession(pos.z-0.405,t))/0.81;
    float offset = abs(pos.x-procession(pos.z,t))/sqrt(1.0+slope*slope);
    float aisle = 1.0-smoothstep(1.9,3.71,offset);
    float flank = smoothstep(0.73,3.73,abs(pos.x-procession(pos.z,0.0)));
    float sand = -0.64+0.046*clamp(pos.z,-29.0,37.0);
    float swell = 3.61+1.69*smoothstep(5.11,12.0,pos.z)+0.39*smoothstep(3.0,5.0,pos.z);
    float crest = sand+flank*swell+0.461;
    // The banked outer edge and its finials rise above the tread center.
    float advance = clamp(pos.z,0.0,98.0);
    float guard = 0.871+0.005*advance+(0.20+0.0115*advance)*smoothstep(0.42,1.50,offset);
    float tread = mix(crest,max(crest,riser+guard),aisle);
    // The entrance spires in the pose pass stand proud of the dune envelope.
    vec2 gate = vec2(-5.019,5.727);
    if (pos.x>0.0) { gate = vec2(4.61,5.493); }
    float approachGate = 1.0-smoothstep(0.47,2.8,length(pos.xz-gate));
    tread = mix(tread,max(tread,6.58),approachGate);
    float change = length(pos-origin);
    float rise = max(0.0,tread-pos.y);
    float headroom = rise*rise/(0.241+rise);
    pos.y += headroom*smoothstep(0.0,1.37,change);
    return pos;
}
vec3 viewRay(vec2 uv, vec3 eye) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.064*bankAngle*sin(phase+0.37));
    vec2 yz = turn(vec2(film.y,0.947),-(0.214+0.033*sin(phase*2.0)));
    vec2 xz = turn(vec2(film.x,yz.y),0.021+0.019*cos(phase+0.71));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    // Compensate for lifting the eye over obstructions when circling
    // the procession. Keep the hand-held pitch on top of that correction.
    vec3 startEye = authoredEye();
    vec3 requested = rigOrigin(startEye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    float lift = eye.y-requested.y;
    vec3 ahead = vec3(-viewMatrix[0].z,-viewMatrix[1].z,viewMatrix[2].z);
    vec2 toward = startEye.xz+vec2(0.0,6.0)-eye.xz;
    float lateral = smoothstep(0.25,2.7,length(requested.xz-startEye.xz));
    float aim = sat(dot(toward,ahead.xz)/max(0.41,length(toward)));
    float pitch = atan(lift/max(5.81,length(toward)))*aim*lateral;
    vec2 sweep = turn(vec2(yz.x,xz.y),pitch);
    return rigDirection(normalize(vec3(xz.x,sweep.x,sweep.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// Clip the local ray against the slab and the inclined faces of its
// finial. The signed face pair includes the small horizontal end caps.
vec4 treadInterval(vec3 o, vec3 d, vec3 extent) {
    vec3 direction = 2.0*step(vec3(0.0),d)-vec3(1.0);
    vec3 inv = direction/max(abs(d),vec3(1e-9));
    vec3 a = (-direction*extent-o)*inv;
    vec3 b = (direction*extent-o)*inv;
    if (!rigChanged()) {
        vec3 invLocal = vec3(1.0)/(d+vec3(1e-8));
        vec3 m = -o*invLocal;
        vec3 r = abs(invLocal)*extent;
        a = m-r;
        b = m+r;
    }
    float nearT = max(a.x,max(a.y,a.z));
    float farT = min(b.x,min(b.y,b.z));
    float front = -direction.x;
    float rear = direction.x;
    if (a.y>a.x) { front = -2.0*direction.y; }
    if (a.z>max(a.x,a.y)) { front = -3.0*direction.z; }
    if (b.y<b.x) { rear = 2.0*direction.y; }
    if (b.z<min(b.x,b.y)) { rear = 3.0*direction.z; }
    if (extent.x<0.51 && nearT<farT) {
        for (int side = 0; side<4; side++) {
            float signX = 1.0-2.0*float(side%2);
            float face = 4.0*signX;
            vec3 n = vec3(signX,0.499*extent.x/extent.y,0.0);
            if (side>1) {
                face = 5.0*signX;
                n = vec3(0.0,0.499*extent.x/extent.y,signX);
            }
            float den = dot(d,n);
            float gap = extent.x*0.5-dot(o,n);
            if (rigChanged() && abs(den)<1e-9) {
                if (gap<0.0) { return vec4(1.0,-1.0,0.0,0.0); }
                continue;
            }
            float divisor = den;
            if (!rigChanged()) { divisor += 1e-8; }
            float cut = gap/divisor;
            if (den<0.0 && cut>nearT) { nearT = cut; front = face; }
            if (den>=0.0 && cut<farT) { farT = cut; rear = face; }
        }
    }
    return vec4(nearT,farT,front,rear);
}

vec3 trace(vec3 eye, vec3 ray, float limit) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = vec3(1.0)/(ray+vec3(1e-8));
    if (rigChanged()) { inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(1e-9)); }
    // An eye inside overlapping slabs sees the outside of their union.
    // Only that case needs to probe the next shared interface.
    vec3 shell = vec3(0.0,-1.0,0.0);
    for (int passIndex = 0; passIndex<37; passIndex++) {
        float prior = shell.x;
        vec3 probe = eye+ray*prior;
        for (int g = 0; g < 37; g++) {
            vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
            vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
            vec3 t0g = (lo.xyz-probe)*inv;
            vec3 t1g = (hi.xyz-probe)*inv;
            vec3 entry = min(t0g,t1g);
            vec3 exitT = max(t0g,t1g);
            float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
            if (start>=best.x || start>min(exitT.x,min(exitT.y,exitT.z))) { continue; }
            if (passIndex>0 && start>0.0) { continue; }
            // Keep the subtraction at the scale of a tread, even on
            // long sight lines across the winding flight.
            float advance = 0.0;
            if (rigChanged()) { advance = start; }
            vec3 localEye = probe+ray*advance;
            for (int i = int(lo.w); i < int(hi.w); i++) {
                vec3 rel = localEye-texelFetch(poseTex,ivec2(0,i),0).xyz;
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                vec4 span = treadInterval(o,d,vec3(u.w,v.w,w.w));
                if (span.x>=span.y || span.y+advance<=0.0) { continue; }
                if (rigChanged() && start==0.0 && span.x<=0.000003) {
                    if (prior+span.y>shell.x) { shell = vec3(prior+span.y,float(i),span.w); }
                } else if (passIndex==0 && advance+span.x>0.0 && advance+span.x<best.x) {
                    best = vec3(advance+span.x,float(i),span.z);
                    if (!rigChanged()) { best.z = span.y-span.x; }
                }
            }
        }
        if (shell.y<0.0) { return best; }
        if (shell.x>=limit) { return vec3(limit,-1.0,0.0); }
        if (shell.x<=prior+0.000003) { break; }
    }
    return shell;
}

vec3 sun() { return normalize(vec3(0.347,0.437,1.0)); }

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    ivec2 base = ivec2(floor(xy));
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.29));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}



vec2 nearFloor(vec2 p) {
    vec2 pixel = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).rb,texelFetch(landTex,i+ivec2(1,0),0).rb,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).rb,texelFetch(landTex,i+ivec2(1,1),0).rb,f.x),f.y);
}

vec2 valleyFloor(vec2 p) {
    vec2 pixel = clamp((p-vec2(0.0,14.28))/0.513+vec2(319.5,255.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).ga,texelFetch(landTex,i+ivec2(1,0),0).ga,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).ga,texelFetch(landTex,i+ivec2(1,1),0).ga,f.x),f.y);
}

float scopeChange() {
    float viewShift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float turnAngle = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    return smoothstep(0.0,0.11,max(viewShift,max(turnAngle,abs(rigFov()-1.0))));
}

// The second component drops the small wind ripples before they become
// narrower than a sample. Intersect the full field for contact with stone.
vec2 landProfile(vec2 p) {
    vec2 edge = abs(p-vec2(0.0,14.28));
    float border = min(26.74-edge.x,21.37-edge.y);
    if (border>=3.37 || !rigChanged()) { return nearFloor(p); }
    vec2 farValue = valleyFloor(p);
    float weight = scopeChange();
    if (border<=0.0 && weight>=1.0) { return farValue; }
    return mix(nearFloor(p),farValue,weight*(1.0-smoothstep(0.0,3.37,border)));
}

float floorAt(vec2 p) {
    return landProfile(p).x;
}

float relief(vec2 p, float amount) {
    vec2 pair = landProfile(p);
    return mix(pair.x,pair.y,amount);
}

float terrain(vec3 eye, vec3 ray, float limit) {
    // Intersect the entire elevation band before marching. A descending
    // ray from above the ridge must enter the band before testing samples.
    float movement = scopeChange();
    float nearD = mix(0.35,0.019,movement);
    float spread = 0.00061*movement;
    float farD = min(limit,mix(38.0,119.0,movement));
    if (ray.y< -0.00001) {
        nearD = max(nearD,(8.11-eye.y)/ray.y);
        farD = min(farD,(-3.13-eye.y)/ray.y);
    } else if (ray.y>0.00001) {
        farD = min(farD,(8.11-eye.y)/ray.y);
    } else if (eye.y>8.11) { return 180.0; }
    if (nearD>=farD) { return 180.0; }
    float d = nearD;
    float last = 0.0;
    for (int i = 0; i<512; i++) {
        vec3 p = eye+ray*d;
        float height = p.y-floorAt(p.xz);
        if (height<0.00119) {
            for (int j = 0; j<7; j++) {
                float m = (last+d)*0.5;
                vec3 point = eye+ray*m;
                if (point.y>floorAt(point.xz)) { last = m; } else { d = m; }
            }
            return d;
        }
        if (d>=farD) { break; }
        last = d;
        float stride = max(0.004+spread*d,height/(2.55+max(0.0,-ray.y)));
        d = min(d+stride,farD);
    }
    return 180.0;
}

vec3 impacts(vec2 q, float seed) {
    vec2 grid = floor(q);
    vec2 f = fract(q)-vec2(0.5);
    vec2 jitter = vec2(hashCell(ivec2(grid+vec2(seed,0.0))),hashCell(ivec2(grid+vec2(0.0,seed))));
    vec2 r = f-0.227*(jitter-vec2(0.5));
    float radius = 0.067+0.211*sq(jitter.x);
    float d = length(r)/radius;
    float edge = exp(-sq((d-1.0)*7.3));
    float bowl = 1.0-smoothstep(0.39,1.02,d);
    float slope = (0.071+bowl-edge*0.71)*dot(r,vec2(0.413,0.891))/radius;
    float fade = 1.0-smoothstep(1.07,1.37,d);
    return vec3(edge,bowl,slope)*fade;
}
vec2 kintsugiVoronoi(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float d1 = 8.0;
    float d2 = 8.0;
    float cid = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 g = vec2(float(x), float(y));
            vec2 o = vec2(hashCell(ivec2(i + g + vec2(3.1, 7.7))), hashCell(ivec2(i + g + vec2(19.3, 11.9))));
            vec2 r = g + vec2(0.16) + 0.68 * o - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
                cid = hashCell(ivec2(i + g + vec2(41.0, 13.0)));
            } else if (d < d2) {
                d2 = d;
            }
        }
    }
    return vec2(sqrt(d2) - sqrt(d1), cid);
}

// The forward sky meets a stereographic dome before the projection
// reaches grazing incidence. Its pole is regular even directly overhead.
float skyWeight(vec3 ray) {
    // Bound the animated film corners after the bank, pitch and yaw.
    // A fixed direction keeps its projection as the camera pans.
    vec2 film = 0.5*resolution/min(resolution.y,resolution.x*1.29);
    float edge = min(0.55,(0.917-0.056*film.x-0.248*film.y)/length(vec3(film,0.947)));
    return 1.0-smoothstep(min(0.29,edge-max(0.14,0.38*edge)),edge,ray.z);
}

vec2 skyDome(vec3 ray) {
    return vec2(ray.x,-ray.z)*(1.46/(1.0+abs(ray.y)));
}

vec2 skyCloud(vec2 slope, float t) {
    vec2 q = vec2(slope.x, 1.8 * slope.y) * 2.4 + vec2(0.26 * cos(t), 0.19 * sin(t));
    float vapor = fbm(q + vec2(fbm(q * 1.36) * 1.25));
    float edge = fbm(q * vec2(2.6, 8.3) + vec2(vapor * 1.54));
    return vec2(vapor,edge);
}

// Integrate the starlight over the projected pixel. Include the neighboring
// cells so a bright point crosses a cell edge without clipping its halo.
vec3 domeStars(vec3 ray, float t) {
    vec2 coord = 382.0*skyDome(ray);
    vec2 grid = floor(coord);
    float focal = 0.947*min(resolution.y,resolution.x*1.29);
    float pixel = 382.0*1.46*rigFov()/(focal*(1.0+abs(ray.y)));
    float spread = 1.0+2.666667*min(2.25,sq(pixel));
    float light = 0.0;
    for (int j = -1; j<=1; j++) {
        for (int i = -1; i<=1; i++) {
            vec2 cell = grid+vec2(float(i),float(j));
            float seed = hashCell(ivec2(cell));
            if (seed<=0.984) { continue; }
            vec2 site = coord-cell-vec2(0.5);
            float r2 = dot(site,site);
            float star = smoothstep(0.984,1.0,seed)*exp(-16.0*r2/spread)/spread;
            star *= 1.0-smoothstep(1.69,2.25,r2);
            light += star*(0.68+0.32*cos(t*3.0+seed*93.0));
        }
    }
    return vec3(0.58,0.78,1.08)*light;
}

vec2 ridgeWave(vec3 phase, float base, float u) {
    float ridge = base+0.029-0.051*abs(sin(phase.x+0.31*sin(phase.y+u)))+0.019*sin(phase.z+0.371*u);
    float light = smoothstep(-0.73,0.96,cos(phase.x)+0.931*cos(phase.y+0.371*u));
    return vec2(ridge,light);
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    vec2 slope = ray.xy / max(0.15, ray.z);
    float h = max(0.0, ray.y);
    float radius = length(ray - sun());
    float dome = skyWeight(ray);
    vec2 layers = vec2(0.0);
    vec3 stars = vec3(0.0);
    if (dome<1.0) {
        layers = skyCloud(slope,t);
        vec2 index = vec2(floor(382.0 * slope.x), floor(382.0 * slope.y));
        float seed = hashCell(ivec2(index));
        vec2 site = fract(382.0 * slope) - vec2(0.5);
        float star = smoothstep(0.984, 1.0, seed) * exp(-16.0 * dot(site, site));
        stars = vec3(0.58, 0.78, 1.08) * star * (0.68 + 0.32 * cos(t * 3.0 + seed * 93.0));
    }
    if (dome>0.0) {
        layers = mix(layers,skyCloud(skyDome(ray),t),dome);
        stars = mix(stars,domeStars(ray,t),dome);
    }
    float edge = layers.y;
    float cloud = smoothstep(0.44, 0.80, layers.x * 0.72 + edge * 0.34);

    vec3 color = mix(vec3(0.002, 0.005, 0.021), vec3(0.047, 0.111, 0.271), exp(-4.6 * h));
    color = mix(color, color * 0.38 + vec3(0.039, 0.117, 0.429) * (0.23 + 0.56 * edge) * exp(-4.0 * radius), cloud * 0.78);
    color += stars;

    vec3 moon = normalize(vec3(0.397,0.509,1.0));
    vec3 east = normalize(vec3(moon.z,0.0,-moon.x));
    vec3 north = cross(moon,east);
    vec2 orbit = vec2(dot(ray,east),dot(ray,north))/0.161;
    float edgeD = length(orbit);
    if (dot(ray,moon)>0.0 && edgeD < 1.35) {
        float heightD = sqrt(max(0.0, 1.0 - min(1.0, dot(orbit, orbit))));
        vec3 moonN = vec3(orbit, heightD);
        float mariaNoise = fbm(orbit * 3.6 + vec2(0.22 * heightD));
        float craters = fbm(orbit * 11.5 - vec2(mariaNoise * 1.4));
        vec2 coords = orbit*1.031+vec2(0.11,-0.177)*heightD;
        vec3 scars = impacts(coords*6.3,3.0)+0.54*impacts(coords*17.0,19.0)+0.37*impacts(coords*51.0,37.0);
        float dust = noise2(coords*151.0);
        float upland = fbm(coords*34.91+vec2(0.73*craters));
        float mare = smoothstep(0.441,0.589,0.53*mariaNoise+0.311*craters+0.173*upland);
        vec3 lamp = normalize(vec3(0.317,0.83,0.419));
        float incidence = smoothstep(-0.37,0.891,dot(moonN,lamp)+(dust-0.5)*0.11+0.217*scars.z);
        float crust = dot(scars,vec3(0.33,-0.117,0.31))+0.13*dust+0.83*upland;
        float ejecta = max(0.0,sin(coords.x*31.0+upland*37.0))*smoothstep(0.571,0.721,craters);
        vec3 low = vec3(0.491,0.089,0.041);
        vec3 high = vec3(1.77,0.63,0.193);
        vec3 moonCol = mix(low,high,mare);
        moonCol *= max(0.017,0.339+crust+0.517*ejecta)*((0.133+1.511*incidence)*(0.41+0.63*smoothstep(-0.39,0.211,dot(lamp,moonN))));
        moonCol += vec3(2.31,1.111,0.411)*exp(-55.0*abs(edgeD-0.983))*incidence;
        float moonMask = (1.0 - smoothstep(0.986, 1.002, edgeD)) * (1.0 - 0.10 * cloud);
        color = mix(color, moonCol, moonMask);
        color += vec3(1.55, 0.58, 0.18) * 0.16 * exp(-7.5 * abs(edgeD - 1.0));
    }

    // At elevation each crest falls by its own perspective angle.
    // The tangent of the arc carries the sideways parallax of the ridge.
    vec3 travelDelta = eye-authoredEye();
    float elevation = travelDelta.y;
    if (ray.y>0.31+max(0.0,-elevation)/53.0) { return color; }
    float vista = max(dome,smoothstep(0.0,8.0,length(travelDelta)));
    float haze = smoothstep(0.0,18.0,elevation);
    float angle = 0.0;
    float lateral = eye.x;
    float height = slope.y;
    vec2 bearing = vec2(0.0,1.0);
    if (vista>0.0) {
        float horizontal = length(ray.xz);
        if (horizontal>0.00001) {
            bearing = ray.xz/horizontal;
            angle = atan(bearing.x,bearing.y);
            lateral = dot(eye.xz,vec2(bearing.y,-bearing.x));
        }
        height = ray.y/mix(max(0.15,ray.z),max(0.00001,horizontal),vista);
    }
    vec3 harmonic = vec3(1.0,1.831,1.113);
    for (int j = 0;j<4;j++) {
        float u = float(j);
        float base = 0.189-0.039*u;
        float range = 92.0-13.0*u;
        float x = (eye.x+slope.x*range)*0.137+u*3.47;
        vec2 wave = ridgeWave(x*harmonic,base,u);
        vec2 crest = eye.xz+range*bearing;
        if (vista>0.0) {
            // Wind carves the silhouette in world space. Integer
            // harmonics keep the meridian closed behind the stairs.
            float wind = noise2(crest*0.123)-0.5;
            float spur = noise2(crest*0.371+vec2(0.49,-0.71)*wind)-0.5;
            float tooth = noise2(crest*0.913+vec2(spur))-0.5;
            vec3 cycles = floor(0.137*range*harmonic+vec3(0.5));
            vec3 phase = angle*cycles+(0.137*lateral+3.47*u)*harmonic;
            phase += vec3(1.81,-1.37,3.171)*wind+vec3(0.63,1.37,0.31)*spur;
            vec2 bank = ridgeWave(phase,base,u);
            bank.x += 0.054*wind+0.029*spur+0.011*tooth;
            wave = mix(wave,bank,vista);
        }
        float ridge = wave.x-elevation/range;
        if (height>=ridge+0.0011) { continue; }
        vec3 sand = mix(vec3(0.002,0.004,0.039),vec3(0.047,0.093,0.417),wave.y);
        if (vista>0.0) {
            // Light rakes the lip then fades into the lee of each dune.
            // Air between the ridges softens the distant faces from above.
            float drop = min(14.0,max(0.0,ridge-height)*range);
            vec2 slip = crest+vec2(0.61,-1.27)*drop;
            float grit = noise2(slip*0.59)+0.41*noise2(slip*1.27);
            float shade = exp(-drop*(0.31+0.17*grit))*(1.0-smoothstep(8.0,14.0,drop));
            vec3 lee = vec3(0.009,0.018,0.097);
            vec3 face = mix(lee,sand*(0.73+0.37*grit),shade);
            face = mix(face,vec3(0.049,0.074,0.161),haze*(0.61-0.107*u));
            sand = mix(sand,face,vista);
        }
        sand += vec3(0.023,0.051,0.191)*exp(-abs(height-ridge)*191.0)*(1.0-0.61*haze);
        color = mix(color,sand,smoothstep(-0.0011,0.0011,ridge-height));
    }
    return color;
}
// Dune surface, footprint-filtered wind strata, and rear valley details.
// Preserves the authored view when the program camera is at rest.
float duneMove() {
    if (!rigChanged()) { return 0.0; }
    float travelDist = length(camera() - authoredEye());
    float turnAng = length(viewMatrix[2].xyz - vec3(0.0, 0.0, 1.0));
    return smoothstep(0.0, 0.42, max(travelDist, max(turnAng, abs(rigFov() - 1.0))));
}

float duneFootprint(float dist, vec3 ray, vec3 baseN) {
    float focal = 0.947 * min(resolution.y, resolution.x * 1.29);
    float pixelWorld = dist * rigFov() / max(1.0, focal);
    float ndv = max(0.16, abs(dot(baseN, -ray)));
    return pixelWorld / ndv;
}

vec3 duneRearPaving(vec2 xz, vec3 baseN, vec3 ray, float foot, float sunlit, float ambient, float macroB, float drift, vec3 sandCol) {
    float zFade = smoothstep(-28.0, -19.0, xz.y) * (1.0 - smoothstep(-2.4, -0.4, xz.y));
    if (zFade <= 0.001) { return sandCol; }

    float axisX = procession(clamp(xz.y, -24.0, 0.0), 0.0);
    float pathDist = abs(xz.x - axisX);
    float trailMask = 1.0 - smoothstep(1.35, 3.15, pathDist);

    vec2 courtCenter = vec2(procession(-7.4, 0.0), -7.4);
    vec2 relCourt = xz - courtCenter;
    float courtR = length(relCourt);
    float courtMask = 1.0 - smoothstep(4.6, 6.8, courtR);

    float flatMask = smoothstep(0.84, 0.965, baseN.y);
    float sandCover = smoothstep(0.30, 0.72, drift * 0.66 + macroB * 0.34 + 0.18 * smoothstep(2.0, 5.8, pathDist));
    float reveal = zFade * max(trailMask, courtMask) * flatMask * (1.0 - 0.82 * sandCover);
    if (reveal <= 0.002) { return sandCol; }

    float seamAA = max(0.012, foot * 0.95);
    vec2 slabUV = vec2((xz.x - axisX) * 0.62, xz.y * 0.54);
    float rowIdx = floor(slabUV.y);
    vec2 tileCoord = vec2(slabUV.x + 0.5 * (rowIdx - 2.0 * floor(rowIdx * 0.5)), slabUV.y);
    vec2 tileFrac = abs(fract(tileCoord) - vec2(0.5));
    float jointGap = max(tileFrac.x, tileFrac.y);
    float vorAA = exp(-sq(foot * 5.2));
    float jointLine = smoothstep(0.455 - seamAA * 0.5, 0.495 + seamAA * 0.5, jointGap) * vorAA;
    float slabSeed = hashCell(ivec2(floor(tileCoord) + vec2(17.0, 43.0)));

    float ringA = exp(-sq((courtR - 3.35) / (0.11 + seamAA * 1.4))) * courtMask;
    float ringB = exp(-sq((courtR - 5.15) / (0.13 + seamAA * 1.4))) * courtMask;
    float spokeDist = min(abs(relCourt.x), abs(relCourt.y));
    float spokeLine = exp(-sq(spokeDist / (0.085 + seamAA * 1.2))) * smoothstep(1.1, 2.2, courtR) * (1.0 - smoothstep(4.8, 5.5, courtR));
    float inlay = sat(ringA + ringB + 0.75 * spokeLine);

    vec2 vor = kintsugiVoronoi(slabUV * 1.35 + vec2(drift * 0.42, -macroB * 0.38));
    float goldVein = (1.0 - smoothstep(0.0, 0.032 + seamAA * 0.8, vor.x)) * vorAA;
    float goldMask = sat(inlay * 0.85 + goldVein * 0.62) * (1.0 - 0.55 * jointLine);

    vec3 moonDir = sun();
    float moonDiff = sat(dot(baseN, moonDir)) * sunlit;
    float stoneSpec = pow(sat(dot(reflect(ray, baseN), moonDir)), 14.0) * sunlit * vorAA;
    vec3 lapisSlab = mix(vec3(0.005, 0.015, 0.072), vec3(0.015, 0.052, 0.245), sat(0.28 + 0.48 * slabSeed + 0.24 * vor.y));
    lapisSlab *= (0.52 + 0.72 * moonDiff) * (0.68 + 0.32 * ambient);
    lapisSlab += vec3(0.055, 0.11, 0.29) * stoneSpec * 0.42;
    lapisSlab *= 1.0 - 0.48 * jointLine;

    vec3 goldInlay = vec3(0.72, 0.34, 0.065) * (0.34 + 0.78 * moonDiff + 1.15 * stoneSpec);
    vec3 stoneCol = mix(lapisSlab, goldInlay, goldMask);
    return mix(sandCol, stoneCol, reveal * 0.78);
}

vec3 ground(vec3 p, vec3 ray, float t, float sunlit) {
    float motion = duneMove();
    float dist = length(p - camera());
    float farStep = smoothstep(9.0, 30.0, dist);
    float dSpan = mix(0.081, clamp(0.081 + 0.0072 * dist, 0.081, 0.34), motion * farStep);
    float smoothing = motion*(0.61+0.39*smoothstep(3.0,12.0,dist));
    vec2 d = vec2(dSpan, 0.0);
    vec3 baseN = normalize(vec3(
        relief(p.xz - d,smoothing) - relief(p.xz + d,smoothing),
        2.0 * dSpan,
        relief(p.xz - d.yx,smoothing) - relief(p.xz + d.yx,smoothing)
    ));

    float foot = duneFootprint(dist, ray, baseN);
    float ripAA = exp(-sq(foot * 26.0));
    float fluteAA = exp(-sq(foot * 7.5));
    float grainAA = exp(-sq(foot * 6.0));
    float sparkAA = exp(-sq(foot * 15.0));

    float stairX = procession(clamp(p.z, -24.0, 42.0), 0.0);
    float sideZone = smoothstep(3.6, 10.2, abs(p.x - stairX));
    float rearZone = 1.0 - smoothstep(-3.2, 1.8, p.z);
    float farZone = smoothstep(14.0, 28.0, dist);
    float viewAside = 1.0 - smoothstep(0.18, 0.62, ray.z);
    float expanse = motion * sat(max(max(sideZone, rearZone), max(farZone, viewAside * 0.88)));

    // Multi-scale non-aligned domain-warped desert strata to break up periodic dune bands.
    float field = fbm(p.xz * 1.45);
    float macroA = fbm(turn(p.xz * 0.068, 0.57) + vec2(3.17, -4.83));
    float macroB = fbm(turn(p.xz * 0.165, -0.79) + vec2(macroA * 2.35, -macroA * 1.85));
    float drift = fbm(p.xz * 0.44 + vec2(macroB * 1.65, -macroA * 1.35));

    // Authored foreground ripples damped smoothly by distance and projected footprint.
    float authFade = 1.0 - smoothstep(7.0, 17.0, p.z);
    float distFade = 1.0 - smoothstep(5.5, 16.5, dist);
    float ripEnv = mix(authFade, min(distFade, ripAA) * (1.0 - 0.72 * expanse), motion);
    float tempShift = 0.73 * sin(t) * mix(1.0, ripAA, motion);
    float ripPhase = p.x * 47.91 + p.z * 21.13 + tempShift + 1.491 * field + 9.31 * sin(p.x * 1.071 + p.z * 0.73);
    float ripWave = sin(ripPhase) * ripEnv;
    float ripSlope = cos(ripPhase) * ripEnv;

    // Cross-angled, contour-curved soft wind flutes in side and rear dunes.
    vec2 windA = turn(p.xz, 0.42 + 1.35 * (macroA - 0.5));
    vec2 windB = turn(p.xz, -0.78 + 1.15 * (macroB - 0.5));
    float flutePhaseA = windA.x * 11.4 + 3.6 * drift + 2.1 * baseN.x + 0.18 * sin(t) * fluteAA;
    float flutePhaseB = windB.x * 7.8 - 2.9 * macroB + 1.7 * baseN.z - 0.14 * cos(t) * fluteAA;
    float fluteBlend = smoothstep(0.28, 0.74, macroA * 0.58 + macroB * 0.42);
    float fluteWave = mix(sin(flutePhaseA), sin(flutePhaseB), fluteBlend) * fluteAA * expanse;
    float fluteSlope = mix(cos(flutePhaseA), cos(flutePhaseB), fluteBlend) * fluteAA * expanse;

    float fineRaw = fbm(p.xz * 14.2);
    float fine = mix(0.49, fineRaw, mix(1.0, grainAA, motion));

    vec3 ripPerturb = vec3(ripSlope * 0.22, 0.0, ripSlope * 0.11);
    vec3 flutePerturb = vec3(fluteSlope * 0.075, 0.0, fluteSlope * 0.055);
    vec3 norm = normalize(baseN + ripPerturb + flutePerturb);

    vec3 sandLight = normalize(vec3(0.371, 0.29, 0.791));
    vec3 moonDir = sun();
    float light = sat(dot(norm, sandLight)) * sunlit;
    float facing = sat(dot(baseN, sandLight) * 1.31);

    float strideScale = mix(1.0, 1.0 + 0.85 * farStep, motion);
    float horizonSlope = -1.0;
    for (int j = 0; j < 7; j++) {
        float i = float(j);
        float stride = (0.173 + 0.101 * i * i) * strideScale;
        float dune = floorAt(p.xz + stride * sandLight.xz);
        horizonSlope = max(horizonSlope, (dune - p.y) / stride);
    }
    float ambient = 1.0 - smoothstep(0.21, 0.61, horizonSlope);
    float crest = pow(sat(1.0 - mix(dot(baseN, -ray), abs(dot(baseN, -ray)), motion)), 4.1);
    float glare = pow(max(0.0, dot(reflect(ray, norm), sun())), 18.0) * mix(1.0, fluteAA, motion);

    vec3 deepDune = mix(vec3(0.006, 0.018, 0.105), vec3(0.003, 0.009, 0.046), expanse * (0.45 + 0.55 * (1.0 - macroA)));
    vec3 royalDune = mix(vec3(0.038, 0.125, 0.520), vec3(0.025, 0.082, 0.335), expanse * (0.35 + 0.45 * (1.0 - macroB)));
    float soilField = mix(
        smoothstep(0.24, 0.78, field),
        smoothstep(0.20, 0.82, macroB * 0.52 + drift * 0.34 + field * 0.14),
        expanse
    );
    vec3 soil = mix(deepDune, royalDune, sat(0.25 + 0.55 * soilField + 0.20 * ripWave + 0.07 * fluteWave));

    // Exposed wind-scoured lapis-slate bedrock shelves on steeper flank ridges.
    float steepness = 1.0 - baseN.y;
    float scour = expanse * smoothstep(0.56, 0.85, macroA * 0.48 + steepness * 1.25 + 0.16 * drift);
    if (scour > 0.01) {
        vec2 rockUV = turn(p.xz * 0.38, 0.41) + vec2(drift * 0.65, -macroB * 0.55);
        vec2 rockVor = kintsugiVoronoi(rockUV);
        float rockVein = (1.0 - smoothstep(0.0, 0.022 + foot * 0.55, rockVor.x)) * fluteAA;
        vec3 slateCol = mix(vec3(0.005, 0.011, 0.040), vec3(0.014, 0.028, 0.088), rockVor.y);
        slateCol += vec3(0.032, 0.055, 0.125) * rockVein * (0.35 + 0.65 * sunlit);
        soil = mix(soil, slateCol, scour * 0.72);
    }

    vec3 col = soil * (0.77 + 0.37 * fine * fine) * (0.39 + 1.37 * light) + vec3(0.047, 0.131, 0.47) * glare * fine * sunlit;

    // Replace rigid parallel blue bands with domain-warped organic strata in side/rear/far dunes.
    float authoredBand = 0.59 + 0.311 * sin(0.571 * p.x - 0.29 * p.z + 1.49 * baseN.z);
    float organicBand = 0.28 + 0.46 * smoothstep(0.22, 0.82, macroB * 0.58 + drift * 0.42) * (0.55 + 0.45 * baseN.y);
    float band = mix(authoredBand, organicBand, expanse);
    float bandWave = mix(0.537 + 0.477 * ripWave, 0.48 + 0.16 * fluteWave, expanse);
    float bandGain = mix(1.0, 0.52, expanse);

    col *= mix(0.871 + 1.13 * facing, 0.68 + 1.05 * facing, expanse);
    col += vec3(0.061, 0.091, 0.361) * band * bandWave * (0.417 + 0.831 * facing) * bandGain;
    col += (0.3 + 0.67 * facing) * vec3(0.071, 0.147, 0.63) * crest * (0.37 + 0.311 * ripWave + 0.08 * fluteWave) * mix(1.0, 0.64, expanse);
    col *= mix(0.91 + 0.411 * ambient, 0.58 + 0.68 * ambient, expanse);
    col += vec3(0.031, 0.057, 0.217) * (1.0 - ambient) * crest * mix(1.0, 0.72, expanse);

    // Warm crimson-amber blood-moon rim and subtle cool zenith fill in expanse valleys.
    float moonFace = pow(sat(dot(norm, moonDir)), 2.2) * ambient * sunlit;
    float moonRim = pow(sat(1.0 - abs(dot(baseN, -ray))), 3.2) * sat(dot(baseN, moonDir) + 0.22) * ambient;
    col += expanse * (vec3(0.062, 0.024, 0.012) * moonFace + vec3(0.118, 0.048, 0.022) * moonRim) * (0.65 + 0.35 * macroB);
    col += expanse * vec3(0.008, 0.022, 0.068) * sat(baseN.y) * (0.35 + 0.65 * (1.0 - ambient));

    // Half-buried lapis-and-gold processional paving and sunken ritual court in the rear valley.
    if (motion>0.0) { col = mix(col,duneRearPaving(p.xz, baseN, ray, foot, sunlit, ambient, macroB, drift, col),motion); }

    // Luminous azure stardust river: exact in foreground, organically braided into dune hollows behind/aside.
    float dustAA = exp(-sq(foot * 8.0));
    float riverWarp = expanse * (2.6 * (macroA - 0.5) + 1.45 * (macroB - 0.5));
    float riverPath = p.x - (1.311 * sin(p.z * 0.337 + 1.13) + 2.53 + riverWarp);
    float riverFade = mix(1.0, smoothstep(-16.0, 4.0, p.z), expanse * 0.78);
    float riverBand = exp(-sq(riverPath / mix(0.61, 0.92, expanse))) * riverFade;

    float hollowPool = expanse * smoothstep(0.56, 0.86, 1.0 - macroA) * smoothstep(0.84, 0.98, baseN.y) * smoothstep(0.45, 0.85, drift);
    float basinGlow = hollowPool * (0.35 + 0.65 * rearZone);

    float dustNoiseRaw = noise2(p.xz * 18.5 + vec2(0.35 * sin(t), -0.65 * cos(t)));
    float dustNoise = mix(0.5, dustNoiseRaw, mix(1.0, dustAA, motion));
    float sparkRaw = pow(sat(noise2(p.xz * 42.0 + vec2(dustNoise * 3.1, 0.45 * sin(t)))), 8.0);
    float spark = sparkRaw * mix(1.0, sparkAA, motion);
    float coreDust = exp(-sq(riverPath / mix(0.291, 0.46, expanse))) * (0.35 + 0.65 * dustNoise);
    col += vec3(0.089, 0.419, 2.97) * riverBand * (0.053 * coreDust + 0.019 * spark);
    col += vec3(0.068, 0.31, 1.85) * basinGlow * (0.026 * (0.4 + 0.6 * dustNoise) + 0.012 * spark);

    // Soft ambient corridor shade beneath the elevated staircase in moved views.
    float stairSpan = smoothstep(-5.6, -2.2, p.z) * (1.0 - smoothstep(28.0, 44.0, p.z));
    float underStair = motion * 0.24 * exp(-sq((p.x - procession(clamp(p.z, -5.0, 38.0), t)) / 2.25)) * stairSpan;
    col *= 1.0 - underStair;

    // Obelisk contact shadow and warm golden ground bounce.
    float baseShade = 0.0;
    float bounce = 0.0;
    for (int j = 192; j < 222; j++) {
        vec3 center = texelFetch(poseTex, ivec2(0, j), 0).xyz;
        vec2 offset = p.xz - center.xz;
        if (abs(offset.y) > 2.91 || abs(offset.x) > 2.81) { continue; }
        float span = texelFetch(poseTex, ivec2(1, j), 0).w;
        float along = max(0.0, -dot(offset, vec2(0.471, 0.882)));
        float radial = length(offset + along * vec2(0.471, 0.882));
        baseShade = max(baseShade, exp(-sq(radial / (span + 0.093 + along * 0.117)) - sq(along * 0.67)));
        bounce += exp(-dot(offset, offset) * 2.71);
    }
    col += vec3(0.079, 0.037, 0.017) * bounce;
    return col * (1.0 - 0.83 * baseShade);
}

vec3 objectLight(vec3 p, vec3 ray, vec3 hit, float t, float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex, ivec2(0, i), 0);
    vec4 u = texelFetch(poseTex, ivec2(1, i), 0);
    vec4 v = texelFetch(poseTex, ivec2(2, i), 0);
    vec4 w = texelFetch(poseTex, ivec2(3, i), 0);
    vec3 rel = p - origin.xyz;
    vec3 q = vec3(dot(u.xyz, rel), dot(v.xyz, rel), dot(w.xyz, rel));
    vec3 size = vec3(u.w, v.w, w.w);
    float key = origin.w;

    vec3 edge = size - abs(q);
    vec3 normal = u.xyz * sign(q.x);
    if (edge.y < edge.x) { normal = v.xyz * sign(q.y); }
    if (edge.z < min(edge.x, edge.y)) { normal = w.xyz * sign(q.z); }
    if (key > 40.0) {
        float taperSlope = 0.499 * size.x / max(0.01, size.y);
        if (abs(q.x) >= abs(q.z)) {
            normal = normalize(u.xyz * sign(q.x) + v.xyz * taperSlope);
        } else {
            normal = normalize(w.xyz * sign(q.z) + v.xyz * taperSlope);
        }
    }

    if (rigChanged()) {
        float face = abs(hit.z);
        float side = sign(hit.z);
        float slope = 0.499*size.x/size.y;
        if (face==1.0) { normal = u.xyz*side; }
        if (face==2.0) { normal = v.xyz*side; }
        if (face==3.0) { normal = w.xyz*side; }
        if (face==4.0) { normal = normalize(u.xyz*side+v.xyz*slope); }
        if (face==5.0) { normal = normalize(w.xyz*side+v.xyz*slope); }
        if (dot(normal,ray)>0.0) { normal = -normal; }
    }
    float d = hit.x;
    float aa = max(0.001,d/max(151.0,resolution.y));
    vec2 tile = vec2(q.x+0.31*q.z,q.z+q.y)+vec2(key*0.731,key*0.171);
    float warp = fbm(tile*2.8);
    vec2 uv = tile*1.391+vec2(0.49*warp,-0.45*warp);
    vec2 vor = kintsugiVoronoi(uv);
    float grain = mix(noise2(tile*97.0),0.47,smoothstep(2.49,8.931,d));
    float fine = fbm(tile*7.17);
    if (key>40.0) {
        vec2 facUV = vec2(q.x+q.z,q.y*0.97);
        if (rigChanged() && abs(hit.z)==2.0) { facUV = q.xz; }
        float scar = fbm(facUV*6.7);
        vec2 fVor = kintsugiVoronoi(facUV*11.0+vec2(1.79*scar));
        float fac = (fVor.y-0.5)*0.47+(scar-0.5)*1.23;
        vec3 goldN = normalize(normal+fac*u.xyz+w.xyz*(warp-0.5)*0.71+v.xyz*(fine-0.5)*0.71);
        vec3 refl = reflect(ray,goldN);
        vec3 sunDir = normalize(vec3(0.017,0.317,-0.961));
        float spec = pow(sat(dot(refl,sunDir)),39.0);
        float broad = smoothstep(0.131,0.95,dot(goldN,sunDir));
        float stripe = sq(sat(1.0-abs(refl.x+0.37*refl.z)*2.471));
        float sheen = 0.16+0.81*sat(dot(normal,sunDir));
        vec3 col = mix(vec3(0.011,0.003,0.001),vec3(1.57,0.597,0.081),broad*sheen);
        col *= (0.67+0.51*sunlit)*(0.131+1.09*scar);
        col += vec3(3.73,1.99,0.611)*(stripe*(0.29+fVor.y)*sheen+spec);
        float fill = sat(dot(goldN,normalize(vec3(-0.761,0.317,-0.59))));
        float creased = sq(sat(0.317+1.11*scar+0.41*(fVor.y-0.53)));
        col += vec3(0.331,0.117,0.049)*sq(fill)*creased*sat(-normal.x);
        col += vec3(0.13,0.19,0.41)*sat(refl.y)*0.171;
        col *= 0.089+0.497*abs(normal.z);
        float seams = exp(-sq(fVor.x*15.0));
        float bruise = smoothstep(0.33,0.76,0.53*warp+0.47*scar);
        float streak = smoothstep(0.41,0.77,0.31*scar+0.69*fVor.y);
        col *= 0.231+0.931*bruise+0.431*streak;
        col *= (1.0-0.319*seams+0.731*(fVor.y-0.5));
        col += vec3(0.611,0.331,0.113)*pow(sat(1.0-abs(dot(ray,normal))),3.7);
        float point = smoothstep(0.411,0.993,q.y/size.y);
        float rivermark = smoothstep(0.0,0.43,0.43+q.y/size.y+0.71*(scar-0.5));
        col *= 0.47+0.53*rivermark;
        col += vec3(3.31,1.97,1.49)*point*point*sat(-normal.z);
        // Return a cool valley reflection from the unlit facets. The
        // gold flecks pick up the warm light behind the staircase.
        if (rigChanged() && ray.z<0.31) {
            float sideLight = sat(dot(goldN,normalize(vec3(0.619,0.47,0.83))));
            float reflected = smoothstep(-0.31,0.53,refl.y);
            float dusk = 1.0-smoothstep(-0.31,0.31,ray.z);
            col += dusk*(vec3(0.071,0.091,0.243)*reflected+vec3(0.391,0.137,0.029)*sideLight)*(0.27+0.83*scar)*(0.51+creased);
            col += dusk*vec3(1.317,0.731,0.243)*sq(point)*sat(normal.z);
        }
        if (key>41.5) {
            float contact = smoothstep(-0.023,0.531,p.y-floorAt(p.xz));
            col = col*(0.23+0.77*contact)+vec3(0.011,0.021,0.071)*(1.0-abs(normal.z));
        }
        return mix(col,vec3(0.79,0.411,0.121)*sheen,smoothstep(11.0,29.0,d));
    }
    float fissure = 1.0-smoothstep(0.0,0.021+aa,vor.x);
    float secondary = 1.0-smoothstep(0.0,0.029+aa,kintsugiVoronoi(uv*3.1+vec2(fine*0.713)).x);
    float metal = sat(fissure+0.319*secondary)*mix(0.173,0.931,grain)*exp(-0.0029*d*d);
    float calcite = smoothstep(0.667,0.763,0.43*fine+0.57*vor.y)*smoothstep(0.327,0.679,warp);
    float pyrite = smoothstep(0.819,0.94,grain)*0.49;
    vec3 stone = mix(vec3(0.001,0.003,0.029),vec3(0.011,0.091,0.797),sat(0.29+0.61*(vor.y-0.35)+1.41*(fine-0.421)));
    stone = mix(stone,vec3(0.471,0.417,0.37)*(0.611+0.631*grain),calcite);
    stone *= 0.47+0.61*grain+0.39*warp;
    vec3 stoneN = normalize(normal+vec3(grain-0.5,fine-0.5,warp-0.5)*0.311);
    float illum = 0.471+0.21*sunlit+0.43*sat(stoneN.y);
    float sheen = pow(sat(dot(reflect(ray,stoneN),sun())),7.0);
    float lateral = smoothstep(0.71,1.0,abs(dot(normal,u.xyz)));
    float fillet = exp(-sq(max(edge.y,edge.z)/(0.012+0.43*aa)));
    float rim = exp(-sq((q.y-size.y)/(0.013+0.39*aa)))*exp(-sq((q.z+size.z)/(0.027+0.39*aa)));
    vec3 gold = vec3(2.311,1.119,0.191)*(0.23+grain*0.91+0.931*sheen*sunlit);
    vec3 col = stone*illum+vec3(0.117,0.091,0.171)*sheen;
    col = mix(col,gold,sat(metal+pyrite*0.37));
    col += vec3(0.931,0.671,0.411)*rim*(0.241+0.69*grain);
    col += vec3(0.231,0.271,0.413)*fillet*0.391;
    col += vec3(0.071,0.037,0.019)*lateral;
    if (rigChanged()) {
        float below = smoothstep(0.07,0.51,dot(ray,v.xyz));
        float rear = smoothstep(0.31,0.83,-dot(ray,w.xyz));
        float bevel = exp(-sq(edge.y/(0.015+0.39*aa)))*exp(-sq(edge.z/(0.027+0.39*aa)));
        col += vec3(0.021,0.047,0.179)*below*(0.37+0.61*warp)*sat(-stoneN.y);
        col += vec3(0.391,0.219,0.113)*bevel*max(below,rear)*(0.241+0.69*grain);
    }
    float goldEdge = smoothstep(0.953,1.0,abs(q.x/size.x));
    lateral = max(lateral,goldEdge);
    vec3 farStone = mix(vec3(0.02,0.061,0.197),vec3(0.029,0.039,0.099),lateral);
    farStone += vec3(0.211,0.117,0.047)*goldEdge*smoothstep(0.47,0.97,q.y/size.y);
    return mix(col,farStone,smoothstep(9.0,31.0,d));
}
// Ceremonial rear departure sanctuary and portal gateway behind z <= -5.20.
// Keeps the ascending procession stairs floating and leaves !rigChanged() untouched.
vec4 rearBox(vec3 eye, vec3 inv, vec3 lo, vec3 hi, float limit) {
    vec3 t0 = (lo - eye) * inv;
    vec3 t1 = (hi - eye) * inv;
    vec3 tmin = min(t0, t1);
    vec3 tmax = max(t0, t1);
    float nearT = max(tmin.x, max(tmin.y, tmin.z));
    float farT = min(tmax.x, min(tmax.y, tmax.z));
    if (nearT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    vec3 n = vec3(0.0, 0.0, inv.z > 0.0 ? -1.0 : 1.0);
    if (tmin.x >= tmin.y && tmin.x >= tmin.z) {
        n = vec3(inv.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0);
    } else if (tmin.y >= tmin.z) {
        n = vec3(0.0, inv.y > 0.0 ? -1.0 : 1.0, 0.0);
    }
    return vec4(nearT, n);
}

vec4 rearPylon(vec3 eye, vec3 ray, vec3 inv, vec3 basePos, float halfBase, float height, float limit) {
    float hy = height * 0.5;
    vec3 center = basePos + vec3(0.0, hy, 0.0);
    vec3 o = eye - center;
    vec3 ext = vec3(halfBase, hy, halfBase);
    vec3 t0 = (-ext - o) * inv;
    vec3 t1 = (ext - o) * inv;
    vec3 tmin = min(t0, t1);
    vec3 tmax = max(t0, t1);
    float nearT = max(tmin.x, max(tmin.y, tmin.z));
    float farT = min(tmax.x, min(tmax.y, tmax.z));
    if (farT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    vec3 n = vec3(0.0, 0.0, inv.z > 0.0 ? -1.0 : 1.0);
    if (tmin.x >= tmin.y && tmin.x >= tmin.z) {
        n = vec3(inv.x > 0.0 ? -1.0 : 1.0, 0.0, 0.0);
    } else if (tmin.y >= tmin.z) {
        n = vec3(0.0, inv.y > 0.0 ? -1.0 : 1.0, 0.0);
    }
    float slope = 0.48 * halfBase / hy;
    float rhs = 0.52 * halfBase;
    for (int side = 0; side < 4; side++) {
        float sgn = (side == 0 || side == 2) ? 1.0 : -1.0;
        vec3 pn = (side < 2) ? vec3(sgn, slope, 0.0) : vec3(0.0, slope, sgn);
        float den = dot(ray, pn);
        float gap = rhs - dot(o, pn);
        if (abs(den) < 0.0000001) {
            if (gap < 0.0) { return vec4(limit, 0.0, 1.0, 0.0); }
            continue;
        }
        float cut = gap / den;
        if (den < 0.0) {
            if (cut > nearT) {
                nearT = cut;
                n = normalize(pn);
            }
        } else {
            farT = min(farT, cut);
        }
        if (nearT >= min(farT, limit)) {
            return vec4(limit, 0.0, 1.0, 0.0);
        }
    }
    if (nearT <= 0.001 || nearT >= min(farT, limit)) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    return vec4(nearT, n);
}

vec4 rearRingZ(vec3 eye, vec3 ray, vec3 inv, vec3 c, float rOut, float rIn, float hz, float yMin, float limit) {
    float tzA = (c.z - hz - eye.z) * inv.z;
    float tzB = (c.z + hz - eye.z) * inv.z;
    float tz0 = min(tzA, tzB);
    float tz1 = max(tzA, tzB);
    if (tz1 <= 0.001 || tz0 >= limit) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    vec2 o = eye.xy - c.xy;
    vec2 d = ray.xy;
    float a = dot(d, d);
    float b = dot(o, d);
    float cOut = dot(o, o) - rOut * rOut;
    float to0 = -100000.0;
    float to1 = 100000.0;
    if (a > 0.0000001) {
        float disc = b * b - a * cOut;
        if (disc < 0.0) { return vec4(limit, 0.0, 1.0, 0.0); }
        float sqD = sqrt(disc);
        to0 = (-b - sqD) / a;
        to1 = (-b + sqD) / a;
    } else if (cOut > 0.0) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    float t0 = max(tz0, to0);
    float t1 = min(tz1, to1);
    if (t0 >= t1 || t1 <= 0.001 || t0 >= limit) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    if (t0 > 0.001) {
        vec3 p0 = eye + ray * t0;
        vec2 rp = p0.xy - c.xy;
        if (p0.y >= yMin && dot(rp, rp) >= rIn * rIn) {
            vec3 n = vec3(0.0, 0.0, inv.z > 0.0 ? -1.0 : 1.0);
            if (to0 > tz0) {
                float rLen = max(0.0001, length(rp));
                n = vec3(rp / rLen, 0.0);
            }
            return vec4(t0, n);
        }
    }
    if (a > 0.0000001) {
        float cIn = dot(o, o) - rIn * rIn;
        float discI = b * b - a * cIn;
        if (discI > 0.0) {
            float ti1 = (-b + sqrt(discI)) / a;
            if (ti1 > max(0.001, t0) && ti1 < min(t1, limit)) {
                vec3 pi = eye + ray * ti1;
                if (pi.y >= yMin) {
                    vec2 ri = c.xy - pi.xy;
                    float rLen = max(0.0001, length(ri));
                    return vec4(ti1, vec3(ri / rLen, 0.0));
                }
            }
        }
    }
    return vec4(limit, 0.0, 1.0, 0.0);
}

vec4 rearSphere(vec3 eye, vec3 ray, vec3 c, float rad, float limit) {
    vec3 o = eye - c;
    float b = dot(o, ray);
    float disc = b * b - (dot(o, o) - rad * rad);
    if (disc < 0.0) { return vec4(limit, 0.0, 1.0, 0.0); }
    float tHit = -b - sqrt(disc);
    if (tHit <= 0.001 || tHit >= limit) {
        return vec4(limit, 0.0, 1.0, 0.0);
    }
    vec3 p = eye + ray * tHit;
    return vec4(tHit, (p - c) / rad);
}

vec3 rearBrazierPos(int idx) {
    if (idx == 0) { return vec3(-3.35, 1.04, -7.85); }
    if (idx == 1) { return vec3(5.65, 1.04, -7.85); }
    if (idx == 2) { return vec3(-0.84, 2.38, -11.35); }
    return vec3(3.14, 2.38, -11.35);
}

vec3 rearTangent(vec3 n) {
    if (abs(n.y) > 0.5) { return vec3(1.0, 0.0, 0.0); }
    vec3 t = vec3(n.z, 0.0, -n.x);
    float lenT = length(t);
    if (lenT < 0.0001) { return vec3(1.0, 0.0, 0.0); }
    return t / lenT;
}

vec3 rearBrazierGlow(vec3 p, vec3 n, vec3 viewDir, float t) {
    vec3 acc = vec3(0.0);
    float pulse = 0.88 + 0.12 * sin(t * 2.0 + p.x * 0.45);
    for (int i = 0; i < 4; i++) {
        vec3 lp = rearBrazierPos(i);
        vec3 toL = lp - p;
        float d2 = dot(toL, toL);
        float d = sqrt(d2);
        vec3 ldir = toL / max(0.001, d);
        float ndl = sat(dot(n, ldir));
        float atten = 1.0 / (1.0 + 0.62 * d + 0.72 * d2);
        vec3 hvec = normalize(ldir + viewDir);
        float spec = pow(sat(dot(n, hvec)), 22.0);
        vec3 lampCol = (i < 2) ? vec3(1.35, 0.58, 0.14) : vec3(0.32, 0.68, 1.95);
        float power = (i < 2) ? 0.52 : 0.44;
        acc += lampCol * power * pulse * atten * (0.18 + 0.82 * ndl + 0.42 * spec);
    }
    return acc;
}

vec3 rearShade(vec3 p, vec3 n, vec3 ray, float dist, int mat, float t) {
    vec3 viewDir = -ray;
    vec3 moonDir = sun();
    vec3 backKey = normalize(vec3(-0.34, 0.48, -0.81));
    float focal = 0.947 * min(resolution.y, resolution.x * 1.29);
    float foot = dist * rigFov() / max(1.0, focal);
    float detailAA = exp(-sq(foot * 6.5));
    float veinAA = exp(-sq(foot * 4.5));

    // Local architectural ambient occlusion: portal tunnel recess, ground contact, and lintel soffit.
    float groundAO = smoothstep(-0.041, 1.31, p.y-floorAt(p.xz));
    float inPortal = smoothstep(-13.8, -12.6, p.z) * (1.0 - smoothstep(-11.2, -10.0, p.z));
    float portalWidth = 1.0 - smoothstep(1.1, 2.4, abs(p.x - 1.15));
    float soffitAO = 1.0 - 0.38 * inPortal * portalWidth * smoothstep(3.3, 5.1, p.y);
    float ao = (0.46 + 0.54 * groundAO) * soffitAO;

    if (mat == 3) {
        // Jewel-like sanctuary brazier orb & portal jamb stardust crystal.
        float fres = pow(sat(1.0 - abs(dot(n, viewDir))), 2.2);
        float shimmer = 0.86 + 0.14 * sin(t * 2.0 + p.y * 8.0 + p.x * 3.1);
        float isJamb = 1.0 - smoothstep(-10.5, -9.0, p.z);
        vec3 coreA = vec3(2.35, 1.02, 0.24);
        vec3 rimA = vec3(0.28, 0.68, 2.35);
        vec3 coreB = vec3(0.62, 1.28, 3.10);
        vec3 rimB = vec3(1.85, 0.82, 0.18);
        vec3 core = mix(coreA, coreB, isJamb);
        vec3 rim = mix(rimA, rimB, isJamb);
        return mix(core, rim, fres * 0.76) * shimmer;
    }

    vec3 tang = rearTangent(n);
    vec3 bitang = cross(n, tang);
    vec2 uv = vec2(dot(p, tang), dot(p, bitang));

    if (mat == 2) {
        // Hammered antique bronze-gold matching the scene's tapered obelisks.
        float warp = fbm(uv * 1.45 + vec2(-1.3, 2.1));
        float scar = fbm(uv * 3.2 + vec2(3.1, -1.7));
        vec2 fVor = kintsugiVoronoi(uv * 5.6 + vec2(1.55 * scar, -1.15 * scar));
        float fine = mix(0.5, fbm(uv * 10.5), detailAA);
        float fac = ((fVor.y - 0.5) * 0.48 + (scar - 0.5) * 1.05) * detailAA;
        vec3 goldN = normalize(n + tang * fac * 0.58 + bitang * (fine - 0.5) * 0.48 * detailAA);

        vec3 refl = reflect(ray, goldN);
        float moonDiff = sat(dot(goldN, moonDir));
        float moonSpec = pow(sat(dot(refl, moonDir)), 34.0);
        float backDiff = sat(dot(goldN, backKey));
        float backSpec = pow(sat(dot(refl, backKey)), 22.0);
        float fres = pow(sat(1.0 - abs(dot(goldN, viewDir))), 3.5);
        float seams = exp(-sq(fVor.x * 14.0)) * veinAA;
        float bruise = smoothstep(0.32, 0.76, 0.52 * warp + 0.48 * scar);
        float streak = smoothstep(0.40, 0.78, 0.32 * scar + 0.68 * fVor.y);

        vec3 baseGold = mix(vec3(0.011, 0.003, 0.001), vec3(1.12, 0.41, 0.052), sat(0.16 + 0.56 * scar + 0.28 * fVor.y));
        vec3 col = baseGold * (0.20 + 0.92 * moonDiff + 0.34 * backDiff) * ao;
        col *= 0.24 + 0.86 * bruise + 0.34 * streak;
        col *= 1.0 - 0.38 * seams + 0.42 * (fVor.y - 0.5) * detailAA;
        col += vec3(1.95, 0.96, 0.24) * (moonSpec * 0.88 + 0.24 * backSpec) * (0.45 + 0.55 * scar);
        col += vec3(0.14, 0.22, 0.52) * sat(refl.y) * 0.16;
        col += vec3(0.58, 0.26, 0.075) * fres * (0.35 + 0.65 * moonDiff);
        col += rearBrazierGlow(p, goldN, viewDir, t) * 0.26;
        float tipGleam = smoothstep(5.8, 7.9, p.y);
        col += vec3(0.82, 0.42, 0.14) * tipGleam * tipGleam * (0.18 + 0.45 * moonDiff);
        return col;
    }

    // Material 1: Deep royal ultramarine kintsugi lapis masonry matching the ascending stairs.
    float warp = fbm(uv * 1.45 + vec2(1.9, -2.3));
    float fineRaw = fbm(uv * 5.6);
    float fine = mix(0.49, fineRaw, detailAA);
    float grain = mix(0.48, noise2(uv * 28.0), detailAA);

    // Staggered cyclopean ashlar courses with dark recessed joints.
    vec2 blockUV = vec2(uv.x * 0.78, uv.y * 1.18);
    float rowId = floor(blockUV.y);
    vec2 cellCoord = vec2(blockUV.x + 0.5 * (rowId - 2.0 * floor(rowId * 0.5)), blockUV.y);
    vec2 cellFrac = abs(fract(cellCoord) - vec2(0.5));
    float joint = smoothstep(0.455 - foot * 0.25, 0.496 + foot * 0.25, max(cellFrac.x, cellFrac.y)) * veinAA;
    float blockTone = hashCell(ivec2(floor(cellCoord) + vec2(23.0, 59.0)));

    // Fine molten-gold kintsugi fissures matching the tread fracture scale.
    vec2 vor = kintsugiVoronoi(uv * 1.18 + vec2(0.44 * warp, -0.40 * warp));
    float veinA = 1.0 - smoothstep(0.0, 0.017 + foot * 0.62, vor.x);
    float veinB = 1.0 - smoothstep(0.0, 0.024 + foot * 0.80, kintsugiVoronoi(uv * 2.85 + vec2(fine * 0.62)).x);
    float goldVein = sat(veinA + 0.28 * veinB) * mix(0.20, 0.94, grain) * veinAA;
    float pyrite = smoothstep(0.82, 0.94, grain) * 0.44 * detailAA;
    float calcite = smoothstep(0.68, 0.78, 0.44 * fine + 0.56 * vor.y) * smoothstep(0.36, 0.70, warp);

    vec3 stone = mix(
        vec3(0.001, 0.003, 0.028),
        vec3(0.010, 0.082, 0.740),
        sat(0.22 + 0.34 * blockTone + 0.44 * (vor.y - 0.35) + 0.92 * (fine - 0.43))
    );
    stone = mix(stone, vec3(0.32, 0.29, 0.27) * (0.58 + 0.52 * grain), calcite * 0.26);
    stone *= 0.46 + 0.54 * grain + 0.34 * warp;
    stone *= 1.0 - 0.54 * joint;

    // Subtle wind-drifted cobalt sand dusting only the lowest terrace steps.
    float topDust = sat(n.y) * (1.0 - smoothstep(-1.4, 0.85, p.y)) * smoothstep(0.38, 0.76, warp * 0.65 + fine * 0.35);
    stone = mix(stone, vec3(0.009, 0.036, 0.19), topDust * 0.46);

    vec3 stoneN = normalize(n + tang * (grain - 0.5) * 0.24 * detailAA + bitang * (fine - 0.5) * 0.24 * detailAA);
    float moonDiff = sat(dot(stoneN, moonDir));
    float backDiff = sat(dot(stoneN, backKey));
    float skyFill = 0.32 + 0.68 * sat(stoneN.y);
    float sheen = pow(sat(dot(reflect(ray, stoneN), moonDir)), 9.0) * detailAA;
    float rim = pow(sat(1.0 - abs(dot(n, viewDir))), 4.0);

    vec3 lit = stone * (0.26 * skyFill + 0.82 * moonDiff + 0.22 * backDiff) * ao;
    lit += vec3(0.028, 0.048, 0.145) * sheen * 0.48;
    lit += vec3(0.045, 0.032, 0.055) * rim * (0.35 + 0.65 * moonDiff);

    vec3 goldCol = vec3(2.10, 0.98, 0.16) * (0.24 + 0.86 * grain + 0.78 * moonDiff + 0.85 * sheen);
    lit = mix(lit, goldCol, sat(goldVein + pyrite * 0.34) * (1.0 - 0.75 * topDust));

    // Localized sconce & brazier pool tinted by the dark lapis surface so it never washes out chroma.
    vec3 lampPool = rearBrazierGlow(p, stoneN, viewDir, t);
    lit += lampPool * (stone * 0.75 + vec3(0.012, 0.018, 0.042)) * (0.55 + 0.45 * ao);

    float corniceEdge = smoothstep(5.45, 6.25, p.y) * sat(dot(n, moonDir) + 0.20);
    lit += vec3(0.045, 0.022, 0.012) * corniceEdge;
    return lit;
}

vec4 rearSanctuary(vec3 eye, vec3 ray, float limit, float t) {
    if (!rigChanged()) {
        return vec4(0.0, 0.0, 0.0, limit);
    }

    vec3 safeRay = vec3(
        abs(ray.x) > 0.0000001 ? ray.x : 0.0000001,
        abs(ray.y) > 0.0000001 ? ray.y : 0.0000001,
        abs(ray.z) > 0.0000001 ? ray.z : 0.0000001
    );
    vec3 inv = vec3(1.0) / safeRay;

    // Coarse bounding volume covering the entire rear departure sanctuary.
    vec3 bLo = vec3(-7.15, -4.60, -16.40);
    vec3 bHi = vec3(9.45, 8.65, -5.20);
    vec3 bt0 = (bLo - eye) * inv;
    vec3 bt1 = (bHi - eye) * inv;
    vec3 bMin = min(bt0, bt1);
    vec3 bMax = max(bt0, bt1);
    float bNear = max(0.0, max(bMin.x, max(bMin.y, bMin.z)));
    float bFar = min(bMax.x, min(bMax.y, bMax.z));
    if (bNear > bFar || bNear >= limit) {
        return vec4(0.0, 0.0, 0.0, limit);
    }

    float bestT = limit;
    vec3 bestN = vec3(0.0, 1.0, 0.0);
    int bestMat = 0;
    vec4 h = vec4(limit, 0.0, 1.0, 0.0);

    // Compact stepped lapis departure terrace anchored deeply down to y = -4.50.
    h = rearBox(eye, inv, vec3(-4.45, -4.50, -15.60), vec3(6.75, -1.38, -5.40), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-3.95, -4.50, -14.90), vec3(6.25, -0.82, -7.80), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-3.55, -4.50, -14.10), vec3(5.85, -0.28, -9.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Compact flanking wing plinths anchored deeply into the dunes.
    h = rearBox(eye, inv, vec3(-4.35, -4.50, -10.80), vec3(-2.15, 0.44, -7.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-4.46, 0.44, -10.90), vec3(-2.04, 0.62, -7.00), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    h = rearBox(eye, inv, vec3(4.45, -4.50, -10.80), vec3(6.65, 0.44, -7.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(4.34, 0.44, -10.90), vec3(6.76, 0.62, -7.00), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Monumental twin gateway towers, recessed jamb pilasters, corbelled arch & entablature.
    h = rearBox(eye, inv, vec3(-3.55, -4.50, -13.25), vec3(-0.95, 5.05, -10.65), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-1.25, -0.30, -12.80), vec3(-0.84, 4.58, -11.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-3.25, 5.05, -13.00), vec3(-1.12, 6.25, -10.90), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    h = rearBox(eye, inv, vec3(3.25, -4.50, -13.25), vec3(5.85, 5.05, -10.65), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(3.14, -0.30, -12.80), vec3(3.55, 4.58, -11.10), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(3.42, 5.05, -13.00), vec3(5.55, 6.25, -10.90), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Stepped corbelled portal haunches.
    h = rearBox(eye, inv, vec3(-0.95, 4.10, -12.95), vec3(-0.32, 4.75, -10.95), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(2.62, 4.10, -12.95), vec3(3.25, 4.75, -10.95), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-0.52, 4.65, -12.85), vec3(0.16, 5.12, -11.05), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(2.14, 4.65, -12.85), vec3(2.82, 5.12, -11.05), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Main portal lintel, hammered gold frieze band, crown cornice & attic parapets.
    h = rearBox(eye, inv, vec3(-3.75, 5.05, -13.35), vec3(6.05, 5.82, -10.55), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-3.40, 5.30, -13.42), vec3(5.70, 5.56, -10.48), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearBox(eye, inv, vec3(-3.95, 5.82, -13.48), vec3(6.25, 6.16, -10.42), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(-3.12, 6.16, -12.88), vec3(-0.32, 6.68, -11.02), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(2.62, 6.16, -12.88), vec3(5.42, 6.68, -11.02), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Rear masonry buttresses anchoring the back silhouette into the dunes.
    h = rearBox(eye, inv, vec3(-3.95, -4.50, -15.80), vec3(-1.85, 3.25, -13.20), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }
    h = rearBox(eye, inv, vec3(4.15, -4.50, -15.80), vec3(6.25, 3.25, -13.20), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 1; }

    // Crown celestial gold eclipse ring, central plinth needle & suspended gold lunar orb.
    h = rearRingZ(eye, ray, inv, vec3(1.15, 6.96, -11.95), 1.38, 1.04, 0.24, 6.14, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearBox(eye, inv, vec3(1.07, 6.12, -12.04), vec3(1.23, 6.66, -11.86), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3(1.15, 7.00, -11.95), 0.33, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

    // Four tapered faceted bronze-gold guardian pylons (all tips inside turn180 & deeply anchored).
    h = rearPylon(eye, ray, inv, vec3(-3.35, -4.50, -9.25), 0.56, 10.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3(5.65, -4.50, -9.25), 0.56, 10.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3(-6.20, -4.50, -12.60), 0.62, 9.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearPylon(eye, ray, inv, vec3(8.50, -4.50, -12.60), 0.62, 9.75, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }

    // Sleek bronze brazier chalices, floating sanctuary orbs & recessed portal jamb crystals.
    h = rearBox(eye, inv, vec3(-3.60, 0.62, -8.10), vec3(-3.10, 0.78, -7.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3(-3.35, 1.04, -7.85), 0.21, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    h = rearBox(eye, inv, vec3(5.40, 0.62, -8.10), vec3(5.90, 0.78, -7.60), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 2; }
    h = rearSphere(eye, ray, vec3(5.65, 1.04, -7.85), 0.21, bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    h = rearBox(eye, inv, vec3(-0.90, 2.12, -11.48), vec3(-0.78, 2.64, -11.22), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }
    h = rearBox(eye, inv, vec3(3.08, 2.12, -11.48), vec3(3.20, 2.64, -11.22), bestT);
    if (h.x < bestT) { bestT = h.x; bestN = h.yzw; bestMat = 3; }

    if (bestMat == 0 || bestT >= limit) {
        return vec4(0.0, 0.0, 0.0, limit);
    }

    vec3 hitPos = eye + ray * bestT;
    vec3 col = rearShade(hitPos, bestN, ray, bestT, bestMat, t);
    return vec4(col, bestT);
}

vec3 mist(vec3 eye, vec3 ray, vec3 col, float depth, float t, float land) {

    vec2 slope = ray.xy/max(0.14,ray.z);
    vec2 windUV = vec2(cos(t),sin(t));
    float vapor = noise2(slope*vec2(9.1,17.0)+windUV*0.32);
    float dome = skyWeight(ray);
    if (dome>0.0) { vapor = mix(vapor,noise2(skyDome(ray)*vec2(9.1,17.0)+windUV*0.32),dome); }
    float path = 1.0-exp(-min(depth,52.0)*0.013*(0.22+veil)*(0.56+0.84*vapor));
    vec3 color = mix(col,vec3(0.003,0.017,0.097)*(0.5+vapor),path);

    float fade = smoothstep(53.0,93.0,depth);
    if (land>0.0) {
        float reach = smoothstep(0.0,6.0,length(eye-authoredEye())+6.0*dome);
        fade = smoothstep(mix(28.0,64.0,reach),mix(37.0,108.0,reach),depth);
    }
    if (fade > 0.0 && depth < 179.0) { color = mix(color,horizon(eye,ray,t)*(1.0-path)+path*vec3(0.003,0.017,0.097)*(0.5+vapor),fade); }
    return color;
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    vec3 ray = viewRay(uv,eye);
    vec3 hit = trace(eye,ray,180.0);
    float landT = terrain(eye,ray,hit.x);
    float depth = min(hit.x,landT);
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    if (landT < hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y >= 0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    float land = 1.0-step(hit.x,landT);
    if (rigChanged()) {
        vec4 sanctuary = rearSanctuary(eye,ray,depth,t);
        if (sanctuary.w<depth) {
            color = sanctuary.rgb;
            depth = sanctuary.w;
            land = 0.0;
        }
    }
    return vec4(mist(eye,ray,color,depth,t,land),depth);
}

void main() { fragColor = draw(v_texCoord); }
