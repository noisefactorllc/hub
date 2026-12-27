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
uniform float flowers;
uniform float breeze;
uniform float sunlight;
uniform float petals;
uniform float wetness;
uniform float lamps;
uniform sampler2D woodTex;
uniform sampler2D binsTex;
uniform sampler2D mirrorTex;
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

float season() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float center(float z, float size) { return size*(fract(z/size+0.5)-0.5); }
float street(float z) {
    float a = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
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

vec3 rigFrame(vec3 p) {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3(1.0,1.0,-1.0);
}

vec3 authoredEye() {
    float z = 40.0*fract(travel);
    return vec3(street(z)-0.711+1.291*(approach-0.5),0.974+0.966*altitude+0.039*sin(4.0*season()),z);
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 eye = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    float grade = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    float lift = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = season();
    float tall = 1.0-smoothstep(0.67,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.137*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.017*sin(2.0*t+0.411));
    float angle = 0.005*cos(2.0*t)+(street(40.0*fract(travel)+18.0)-authoredEye().x)/18.0;
    vec2 yz = turn(vec2(p.y,1.061-0.291*tall),-0.062-0.012*cos(t)-0.071*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-angle);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sun() { return normalize(vec3(-0.319,0.424,1.0)); }

vec3 shadeTrunk(vec3 p, vec3 n, vec3 axis, vec3 ray) {
    vec3 t = normalize(cross(axis,vec3(0.271,0.211,0.837)));
    vec3 b = cross(t,axis);
    float s = dot(p,axis);
    float a = dot(t,p)+0.39*dot(b,p)+0.073*dot(b,n);
    a += 0.106*noise2(vec2(a*5.0,s*1.63))+0.039*sin(s*5.31+7.1*a);
    vec2 st = vec2(a,s);
    float groove = fbm(st*vec2(41.11,6.93));
    float hair = noise2(st*vec2(211.17,21.71));
    float ridges = sat(0.61*groove+0.41*hair+0.11*noise2(p.xz*127.1));
    float cleft = smoothstep(0.31,0.65,0.81*groove+0.19*hair);
    float fibre = noise2(vec2(97.0*a,s*7.531));
    vec3 gnarl = normalize(n+t*0.41*(cleft-0.481)+b*0.47*(fibre-0.41));
    float l = sat(dot(gnarl,sun())+0.61*(hair-0.461)+0.093);
    float rim = pow(1.0-sat(dot(-ray,n)),3.0);
    vec3 bark = mix(vec3(0.017,0.011,0.019),vec3(0.266,0.157,0.087),smoothstep(0.29,0.747,ridges));
    vec3 shade = vec3(0.703,0.719,0.901)*(0.791+0.31*n.y);
    vec3 highlight = vec3(3.719,2.313,1.317)*l*(0.19+0.81*smoothstep(0.27,0.61,groove));
    return bark*(shade+highlight)*(0.281+0.976*cleft)+vec3(0.371,0.171,0.071)*rim*l;
}
vec3 clusters(vec3 p, vec3 n, vec3 ray, float id, float depth) {
    vec2 uv = p.xy + p.z * vec2(-0.311, -0.71);
    vec2 layer = p.zy + p.x * vec2(0.391, 0.781);
    float spray = 0.56 * fbm(uv * 7.2) + 0.44 * fbm(layer * 6.0);
    float petal = 0.46 * noise2(uv * 82.0) + 0.54 * noise2(layer * 58.0);
    float floret = noise2(uv * 165.0 + vec2(3.1 * spray));
    float moss = noise2(uv * 2.55);
    float sunAlign = sat(dot(ray, sun()));
    float key = sat(dot(sun(), n) + 0.30 + 0.68 * (petal - 0.46));
    float hot = bell(3.3 * length(ray - sun()));
    vec3 deepPlum = vec3(0.071, 0.023, 0.179);
    vec3 richViolet = vec3(0.47, 0.159, 0.891);
    vec3 brightLilac = vec3(0.86, 0.54, 1.24);
    float k = smoothstep(0.32, 0.78, 0.48 * spray + 0.32 * petal + 0.20 * floret);
    vec3 c = mix(deepPlum, richViolet, smoothstep(0.0, 0.58, k));
    c = mix(c, brightLilac, smoothstep(0.45, 1.0, k));
    float sunLeafZone = smoothstep(0.867, 0.981, sunAlign) * smoothstep(0.441, 0.63, moss + 0.29 * hashCell(ivec2(vec2(id, 11.0))));
    float sparseTwig = smoothstep(0.84, 0.94, 0.62 * hashCell(ivec2(vec2(id, 11.0))) + 0.45 * moss);
    float green = sat(sunLeafZone*1.17+sparseTwig*0.41)*(1.0-smoothstep(6.391,14.71,depth));
    green *= 1.0-smoothstep(-0.19,0.11,ray.x);
    vec3 leafCol = mix(vec3(0.032, 0.072, 0.014), vec3(0.431, 0.529, 0.037), k);
    c = mix(c, leafCol, green);
    float hole = smoothstep(0.34, 0.60, spray);
    float f = 0.357+0.131*n.y+0.28*petal+0.27*sq(1.0-sat(dot(-ray,n)));
    vec3 sunlit = vec3(2.85, 1.74, 1.48) * key * (0.16 + 0.74 * hole);
    vec3 scatter = vec3(0.44, 0.24, 0.86) * hole * petal * (1.0 - 0.78 * green);
    vec3 glint = vec3(2.65, 1.18, 0.54) * hot * sq(petal) * hole;
    glint += leafCol*(vec3(1.761,1.517,0.41)*green*bell(3.13*length(ray-sun())));
    return c * (vec3(0.71, 0.73, 1.231) * f + sunlit) + scatter + glint;
}

// Ray entry into the envelope of the linearly varying radius.
// Use the closest station on the ray as the origin for the quadratic
// to preserve the silhouette of fine limbs in the distance.
vec2 limb(vec3 ray, vec3 a, vec3 axis, float base, float tip, float limit) {
    float t = dot(ray,a);
    float k = dot(ray,axis);
    vec3 p = a-ray*t;
    vec3 q = axis-ray*k;
    float h = base*base-dot(p,p);
    float endH = tip*tip-dot(p+q,p+q);
    vec2 best = vec2(limit,0.0);
    if (h>0.0 && t>0.0) { best.x = min(best.x,t-sqrt(h)); }
    if (endH>0.0 && t+k>0.0 && t+k-sqrt(endH)<best.x) { best = vec2(t+k-sqrt(endH),1.0); }
    float dr = tip-base;
    float b = base*dr-dot(p,q);
    float c = dot(q,q)-dr*dr;
    if (h<=0.0 && endH<=0.0) {
        if (b<=0.0 || b>=c) { return best; }
        float middle = b/c;
        vec3 nearestAxis = p+middle*q;
        float r = base+middle*dr;
        if (dot(nearestAxis,nearestAxis)>r*r) { return best; }
    }
    float denom = dot(axis,axis)-dr*dr;
    float disc = (b*b+h*c)*denom;
    if (denom>0.000001 && disc>0.0 && (k*b>=0.0 || c!=0.0)) {
        float root = sqrt(disc);
        float u = 0.0;
        if (k*b<0.0) { u = (b*k-root)/c; }
        else { u = -(denom*h+b*b)/max(root+k*b,0.0000001); }
        float s = (b+u*k)/denom;
        if (s>0.0 && s<1.0 && t+u>0.0 && t+u<best.x) { best = vec2(t+u,s); }
    }
    return best;
}

// Enter a lobe of a blossom spray. The silhouette cuts are evaluated
// on the surface in branch space so they track both the breeze and parallax.
vec4 panicle(vec3 dir, vec3 origin, float size, vec2 seed, vec4 hit) {
    float invLen = 1.0/dot(dir,dir);
    float along = dot(origin,dir)*invLen;
    if (along<0.0 || along-size*sqrt(invLen)>=hit.w) { return hit; }
    vec3 side = (dir*along-origin)/size;
    float h = 1.0-dot(side,side);
    if (h<0.0) { return hit; }
    float delta = sqrt(h*invLen);
    float depth = along-size*delta;
    if (depth<=0.0 || depth>=hit.w) { return hit; }
    vec3 n = side-dir*delta;
    vec2 plane = n.xy+n.z*vec2(0.687,-0.41);
    float spikes = noise2(plane*5.33+seed);
    float buds = noise2((n.zy+0.41*n.xy)*21.37+seed);
    if (h+spikes*0.51+buds*0.611<0.611 || spikes+buds<0.36) { return hit; }
    return vec4(n,depth);
}

vec4 canopy(vec3 ray, vec4 bg, int mirrorEye) {
    vec3 reflectionAxis = vec3(1.0,1.0-2.0*float(mirrorEye),1.0);
    vec3 localDir = rigFrame(ray*reflectionAxis)*reflectionAxis;
    if (localDir.z <= 0.0) { return bg; }
    vec2 q = localDir.xy/(abs(localDir.xy)+vec2(localDir.z));
    ivec2 cell = clamp(ivec2(floor((q+vec2(1.0))*vec2(28.0,23.0))),ivec2(0),ivec2(55,45));
    cell.y += 46*mirrorEye;
    float dy = 2.0*camera().y*float(mirrorEye);
    float nearest = bg.a;
    vec3 normal = vec3(0.0,1.0,0.0);
    vec3 point = vec3(0.0);
    vec3 tangent = vec3(0.0);
    float leaf = -1.0;
    for (int grove = 0; grove < 32; grove++) {
        if (grove>=16 && (rigFov()>=0.85 || nearest<64.0)) { break; }
        int i = grove%16;
        vec4 words = texelFetch(binsTex,cell+ivec2(56*i,0),0);
        if (dot(vec4(1.0),words)<0.5) { continue; }
        vec3 trunkBase = texelFetch(woodTex,ivec2(0,2*i),0).xyz;
        float wrapZ = 0.0;
        if (ray.z < 0.0 && trunkBase.z>8.0) { wrapZ = -80.0; }
        if (grove>=16) {
            wrapZ += 80.0*sign(ray.z);
            if (abs(trunkBase.z+wrapZ)>nearest*abs(ray.z)+8.0) { continue; }
        }
        for (int lane = 0; lane < 4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                int k = 24*lane+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(woodTex,ivec2(k,2*i),0);
                vec4 b = texelFetch(woodTex,ivec2(k,2*i+1),0);
                a.z += wrapZ;
                b.z += wrapZ;
                a.y += dy;
                b.y += dy;
                float tip = b.w;
                if (k >= 44 && k<90) { tip = min(0.013,a.w*0.371); }
                vec3 leafAxis = b.xyz-a.xyz;
                vec3 axis = leafAxis;
                vec2 contact = vec2(nearest,0.0);
                if (k>=44 && k<84) {
                    // The bent joint fits inside the hull of the base and
                    // bloom spheres, so the existing tile mask covers it.
                    vec4 mid = texelFetch(woodTex,ivec2(k,33+i),0);
                    mid.y += dy;
                    mid.z += wrapZ;
                    axis = mid.xyz-a.xyz;
                    contact = limb(ray,a.xyz,axis,a.w,mid.w,nearest);
                    vec2 outer = limb(ray,mid.xyz,b.xyz-mid.xyz,mid.w,tip,contact.x);
                    if (outer.x < contact.x) {
                        a = mid;
                        axis = b.xyz-mid.xyz;
                        contact = outer;
                    }
                } else { contact = limb(ray,a.xyz,axis,a.w,tip,nearest); }
                if (contact.x<nearest && contact.x>0.0) {
                    nearest = contact.x;
                    normal = normalize(ray*nearest-(a.xyz+axis*contact.y));
                    point = ray*nearest-a.xyz;
                    if (k<4 || k>=90) {
                        point = ray*nearest-trunkBase-vec3(0.0,dy,wrapZ);
                    }
                    tangent = normalize(axis);
                    if (k<4 || k>=90) { tangent = vec3(0.0,1.0,0.0); }
                    leaf = -1.0;
                }
                if (k < 44 || k>=90 || b.z-b.w*1.13 > nearest*max(0.0,ray.z)) { continue; }
                float radius = b.w*(0.73+0.391*flowers);
                vec3 scale = vec3(1.0,1.171,1.0);
                vec3 v = b.xyz*scale;
                vec3 dir = ray*scale;
                float u = dot(v,dir)/dot(dir,dir);
                if (u<0.0 || u-radius>=nearest) { continue; }
                vec3 off = u*dir-v;
                if (dot(off,off)>radius*radius) { continue; }
                vec2 seed = vec2(float(k),float(i%8));
                vec3 along = vec3(leafAxis.x,0.0,leafAxis.z);
                vec3 axisU = along*inversesqrt(max(0.001,dot(along,along)))*radius;
                vec3 axisV = vec3(axisU.z,0.0,-axisU.x);
                vec3 axisW = vec3(0.0,radius,0.0);
                vec4 hit = panicle(dir,v-0.071*axisW,0.611*radius,seed,vec4(0.0,0.0,0.0,nearest));
                hit = panicle(dir,v+0.511*axisU-0.053*axisW,0.461*radius,seed+vec2(5.71),hit);
                hit = panicle(dir,v+0.429*axisV+0.21*axisW,0.479*radius,seed+vec2(13.13),hit);
                hit = panicle(dir,v-0.51*axisV+0.109*axisU,0.417*radius,seed+vec2(11.39),hit);
                if (hit.w>=nearest) { continue; }
                nearest = hit.w;
                point = ray*nearest-b.xyz;
                normal = normalize(hit.xyz*scale);
                leaf = float(k+96*(i%8));
            }
        }
    }
    if (nearest >= bg.a) { return bg; }
    vec3 c = vec3(0.0);
    if (leaf < 0.0) {
        c = shadeTrunk(point,normal,tangent,ray);
        float h = camera().y*(1.0-2.0*float(mirrorEye))+nearest*ray.y;
        c *= 0.33+0.67*smoothstep(0.091,0.719,h);
    }
    else { c = clusters(point,normal,ray,leaf,nearest); }
    float detail = 1.0-smoothstep(0.36,0.85,rigFov());
    float amount = 1.0-smoothstep(49.0+44.0*detail,62.0+46.0*detail,nearest);
    return vec4(mix(bg.rgb,c,amount),mix(bg.a,nearest,amount));
}

vec3 sky(vec3 ray) {
    float d = length(ray-sun());
    vec3 light = vec3(19.71,8.11,2.471)*bell(d*31.31)+vec3(3.17,1.17,0.31)*bell(d*6.9);
    float cloudField = 0.0;
    if (ray.z >= 0.53) {
        cloudField = fbm(ray.xy*17.137);
    } else {
        vec3 w = ray*ray;
        w /= max(0.0001,w.x+w.y+w.z);
        float cXZ = fbm(ray.xz*12.2+vec2(43.19,27.61));
        float cZY = fbm(vec2(ray.z,ray.y)*15.6+vec2(19.37,7.13));
        float cXY = fbm(vec2(ray.x+0.19*ray.z,ray.y-0.17*ray.z)*16.4+vec2(61.73,13.91));
        float domeRaw = w.y*cXZ+w.x*cZY+w.z*cXY;
        float domeField = 0.505+(domeRaw-0.505)*inversesqrt(max(0.0001,dot(w,w)));
        float fwd = smoothstep(0.16,0.53,ray.z);
        if (fwd > 0.0) {
            float authored = fbm(ray.xy*17.137);
            float mixed = mix(domeField,authored,fwd);
            cloudField = 0.505+(mixed-0.505)*inversesqrt(fwd*fwd+(1.0-fwd)*(1.0-fwd));
        } else {
            cloudField = domeField;
        }
    }
    float cloud = smoothstep(0.337,0.617,cloudField);
    vec3 c = mix(vec3(0.241,0.471,0.713),vec3(1.419,1.39,1.371),cloud);
    c += light*sunlight;
    return c;
}

// Blend the two ends of the avenue before the origin is recycled.
float grainAt(vec2 p, float f) {
    vec2 q = vec2(p.x,40.0*fract(p.y/40.0));
    float a = noise2(q*f);
    if (q.y < 35.0) { return a; }
    return mix(a,noise2((q-vec2(0.0,40.0))*f),smoothstep(35.0,40.0,q.y));
}
float dapples(vec3 p) {
    vec2 s = p.xz+sun().xz*((5.57-p.y)/sun().y);
    s += breeze*vec2(0.171*cos(season()*3.0+0.12*s.x),0.089*sin(season()*4.0));
    float m = grainAt(s,0.657);
    float n = grainAt(s,1.71);
    float k = grainAt(s,7.73);
    return smoothstep(0.473,0.613,0.359*m+0.323*n+0.263*k+0.077*grainAt(s,15.73));
}
float bands(float d, float r, float aa) {
    return 1.0-smoothstep(max(0.0,r-aa),r+aa,abs(d));
}
// Shadows lock to the foot of each trunk and lamp, including at the loop join.
float rootShadow(vec3 p) {
    float side = 2.0*step(street(p.z),p.x)-1.0;
    float n = floor((p.z-9.73-0.761*side)/10.0+0.5);
    float id = 8.0*fract(n*0.25)+step(0.0,side);
    float z = 9.73+10.0*n+side*0.761+1.317*(hashCell(ivec2(vec2(id,11.0)))-0.5);
    float x = street(z)+side*(4.811+0.31*hashCell(ivec2(vec2(id,3.0))));
    vec2 s = p.xz-vec2(x,z);
    float a = bell(1.231*length(s));
    vec2 shadow = s+sun().xz*clamp(-dot(s,sun().xz),0.0,4.0);
    float b = bell(length(shadow)*1.211);
    float lz = 4.88+1.761*side;
    float dz = center(p.z-lz,10.0);
    float dx = p.x-street(p.z-dz)-side*4.27;
    float c = bell(3.31*length(vec2(dx,dz)));
    return 1.0-sat(0.91*a+0.57*b+0.97*c);
}
// Periodic, staggered debris layers. Keep each folded petal inside its cell.
// Blend subpixel petals into the local mean coverage along the avenue.
vec4 fallen(vec2 p, float density, float pixel, float f, float layer) {
    vec2 q = p*f+vec2(3.61,5.17)*layer;
    q.x += 0.5*floor(q.y);
    vec2 id = floor(q);
    id.x -= 0.5*id.y;
    id.y = floor(id.y)-40.0*f*floor(id.y/(40.0*f));
    float a = hashCell(ivec2(id+vec2(51.0,91.0)));
    float b = hashCell(ivec2(id));
    vec2 c = fract(q)-vec2(0.5)+0.221*(vec2(a,b)-vec2(0.5));
    vec2 st = turn(c,51.39*b+17.13*layer);
    float lobe = 0.061*sin(st.x*11.0);
    st.y = 1.41*(st.y+0.51*lobe+0.511*st.x*st.x);
    float d = length(st);
    float width = 0.19+0.169*a;
    float aa = max(0.011,pixel*f*0.213);
    float cup = bands(d,width,aa);
    float edge = smoothstep(0.063,width,d);
    float lit = sat(0.17+0.41*a+0.67*edge+1.91*st.y);
    vec3 color = mix(vec3(0.046,0.006,0.137),vec3(0.403,0.129,0.877),lit);
    color += vec3(0.216,0.109,0.319)*edge*edge;
    float survive = smoothstep(0.0,0.19,density-hashCell(ivec2(id+vec2(137.0,83.0))));
    float coverage = mix(cup*survive,0.019*density,smoothstep(0.21,0.81,aa));
    return vec4(color,coverage);
}

vec3 pave(vec3 p, vec3 ray, float d, vec3 reflected) {
    float x = abs(p.x - street(p.z));
    float pw = max(0.001, d / resolution.y);
    float footprint = pw / max(0.19, -ray.y);
    float wet = grainAt(p.xz, 1.391) * 0.48 + grainAt(p.xz, 5.91) * 0.141 + grainAt(p.xz, 0.59) * 0.381;
    float b = mix(grainAt(p.xz, 61.3), 0.5, smoothstep(0.013, 0.051, footprint));
    float aggregate = grainAt(p.xz, 21.71);
    float grain = mix(aggregate, 0.5, smoothstep(0.021, 0.09, footprint));
    float a = mix(grainAt(p.xz, 153.0), grain, smoothstep(0.005, 0.019, footprint));
    float mottling = smoothstep(0.311, 0.731, 0.097 * wet + 0.33 * b + 0.581 * a);
    float edge = smoothstep(2.551, 3.69, x);
    float puddle = smoothstep(0.63, 0.721, wet + 0.363 * edge) * (0.012+0.988*edge) * wetness;
    float soot = sat(0.193 + 0.319 * mottling + 0.167 * wet);
    vec3 base = mix(vec3(0.036, 0.026, 0.028), vec3(0.158, 0.148, 0.151), soot);
    float grit = 0.561 + 0.88 * a;
    if (p.y > 0.05) {
        float blocks = min(abs(center(p.z, 1.0)), abs(center(x, 0.71)));
        float seam = bands(blocks, 0.017, pw) * min(1.0, 0.027 / pw);
        base = mix(vec3(0.401, 0.299, 0.151), vec3(0.11, 0.091, 0.081), mottling) * grit * (1.0 - 0.87 * seam);
        puddle *= 0.08;
    }
    float curbBank = bell((x-4.031)*1.137)+0.57*bell((x-5.63)*1.391);
    float driftNoise = 0.44*wet+0.307*aggregate+0.249*grainAt(p.xz,3.3);
    float bank = sat(0.493*curbBank+driftNoise-0.241);
    float mat = smoothstep(0.833,1.117,bank+0.611*(aggregate-0.51)+0.431*(a-0.57));
    float loadFactor = smoothstep(0.241,0.691,bank);
    vec4 flake = fallen(p.xz,loadFactor,footprint,9.0,0.0);
    vec4 second = fallen(p.xz,loadFactor,footprint,17.0,1.0);
    float flakes = sat(mat+flake.w+second.w)*flowers*(0.53+0.69*sat(1.91*loadFactor-0.671));
    vec3 fleece = mix(vec3(0.071,0.011,0.149),vec3(0.419,0.151,0.917),sat(0.09+0.491*sq(a)+0.39*b));
    vec3 petalCol = mix(mix(fleece,flake.rgb,flake.w),second.rgb,second.w);
    float direct = dapples(p) * sunlight * (1.0 - smoothstep(30.0, 54.0, d));
    float fresnel = pow(1.0 - sat(-ray.y), 3.0);
    vec3 color = mix(base, petalCol, flakes);
    vec3 diffuse = vec3(0.32, 0.34, 0.56) + vec3(4.691, 3.131, 1.971) * direct;
    float shine = bell((ray.x + 0.22) * 6.8) * bell((ray.y + 0.27) * 3.5);
    float chroma = 0.291 + 0.79 * fresnel;
    float gloss = (0.417 + 0.69 * a) * (0.239+0.591*mottling) * (0.34 + 0.64 * wetness);
    vec3 spec = vec3(1.733, 1.237, 0.791) * direct * gloss * (shine + 0.134) * (1.0 - flakes*0.83);
    color = color * diffuse + spec + vec3(0.042, 0.046, 0.135) * wetness * fresnel;
    color = mix(color, reflected * reflected / (reflected+vec3(0.137,0.171,0.191)) * chroma, puddle * (1.0 - 0.85 * flakes));
    color *= 1.0 - 0.68 * bell((x - 3.81) * 9.1);
    float s = abs(x - 0.83);
    float groove = bands(s, 0.071, pw);
    float track = bands(s, 0.032, pw);
    float line = bands(s - 0.023, 0.0055, pw) * min(1.0, 0.011 / pw);
    float bright = smoothstep(0.18, 0.78, grainAt(vec2(x * 11.0, p.z), 0.71));
    float gold = 0.183 + 0.931 * direct + bright * 0.88;
    vec3 railBody = vec3(0.68, 0.34, 0.12) * gold * (0.32 + 1.15 * shine) + vec3(0.08, 0.06, 0.07) * grit;
    color = mix(color, color * 0.20, groove);
    color = mix(color, railBody, track) + line * vec3(2.85, 1.65, 0.58) * gold * (0.31 + 0.85 * shine);
    return color * rootShadow(p);
}

vec4 ground(vec3 eye, vec3 ray, vec4 bg, vec3 reflected) {
    if (ray.y>=-0.006) { return bg; }
    float d = -eye.y/ray.y;
    vec3 p = eye+ray*d;
    float h = (0.159-eye.y)/ray.y;
    vec3 q = eye+ray*h;
    if (abs(q.x-street(q.z)) > 3.81) {
        d = h;
        p = q;
    } else if (abs(p.x-street(p.z)) > 3.81) {
        for (int i = 0; i < 7; i++) {
            float mid = (d+h)*0.5;
            vec3 t = eye+ray*mid;
            if (abs(t.x-street(t.z)) > 3.81) { d = mid; } else { h = mid; }
        }
        if (d > bg.a) { return bg; }
        p = eye+ray*d;
        float join = bands(center(p.z,0.8),0.013,d/resolution.y);
        float level = smoothstep(0.0,0.161,p.y);
        vec3 stone = vec3(0.241,0.187,0.171)*(0.39+0.931*level)*(0.39+mix(grainAt(vec2(p.y,p.z),57.11),0.5,smoothstep(6.0,20.0,d)));
        return vec4(stone*(0.39+1.51*dapples(p))*(1.0-0.73*join),d);
    }
    if (d > bg.a) { return bg; }
    return vec4(pave(p,ray,d,reflected),d);
}

vec3 masonry(vec2 p, float side, float pw) {
    vec2 tile = vec2(0.371, 0.141);
    vec2 q = p / tile;
    q.x += 0.5 * floor(q.y);
    vec2 bond = abs(fract(q) - vec2(0.5)) * tile;
    float seam = min(0.5 * tile.x - bond.x, 0.5 * tile.y - bond.y) + 0.007 * noise2(p * 39.11);
    float value = hashCell(ivec2(floor(q)));
    vec3 sandstone = vec3(0.64, 0.44, 0.22);
    vec3 redBrick = vec3(0.46, 0.14, 0.055);
    vec3 tileCol = mix(sandstone, redBrick, sat(side));
    tileCol *= (0.56 + 0.56 * value) * (0.54 + 0.84 * noise2(p * 17.61));
    vec3 mortar = mix(vec3(0.36, 0.28, 0.19), vec3(0.28, 0.24, 0.21), sat(side));
    return mix(tileCol, mortar, bands(seam, 0.007, pw) * min(1.0, 0.013 / pw));
}

vec3 house(vec2 zy, float side, float aa) {
    float u = abs(center(zy.x,2.5));
    float v = center(zy.y-2.31,3.917);
    if (zy.y<1.017) { return masonry(zy*0.411,side,aa); }
    float bay = 16.0*fract(floor(zy.x/2.5+0.5)/16.0);
    float hue = hashCell(ivec2(vec2(bay,side)));
    vec3 c = masonry(zy,side,aa);
    float arch = length(vec2(u,max(0.0,v-0.53)));
    float bottom = -0.89;
    bool door = (zy.y<3.71 && fract(bay/4.0)<0.211);
    if (door) { bottom = -1.243; }
    float radius = max(arch,-v+bottom+0.69);
    if (radius < 0.89) {
        float trim = 0.57+0.29*cos(54.0*radius)+0.11*noise2(41.0*zy);
        c = vec3(0.891,0.691,0.451)*trim;
        if (radius < 0.671) {
            float mullion = max(bands(center(v-0.43,0.63),0.027,aa),bands(u,0.031,aa));
            c = mix(vec3(0.017,0.023,0.041),vec3(0.181,0.231,0.271),sq(noise2(zy*3.17)));
            c += vec3(0.971,0.371,0.113)*lamps*pow(hue,7.0);
            c = mix(c,vec3(0.41,0.29,0.173),mullion);
            if (door && v<0.61) {
                vec2 panel = abs(vec2(u-0.297,center(v-0.07,0.91)));
                float frame = max(panel.x*2.0,panel.y);
                c = mix(vec3(0.011,0.071,0.057),vec3(0.231,0.019,0.011),step(0.51,hue));
                c *= 0.81+0.47*cos(frame*37.0);
            }
            c *= 0.171+0.711*smoothstep(0.0,0.37,0.671-radius);
        }
    }
    c *= 0.31+0.79*smoothstep(0.0,0.711,1.67-v);
    return c;
}

// Intersect the tread, riser and cheek of each sandstone step independently.
// Along a flight this short a ray can meet at most one entrance per tread.
vec4 stoops(vec3 eye, vec3 ray, vec4 houseHit) {
    if (abs(ray.x)<0.117 || ray.y>0.051) { return houseHit; }
    float side = sign(ray.x);
    vec4 bg = houseHit;
    float run = 0.319;
    float rise = 0.133;
    float start = (6.839-eye.x*side)/abs(ray.x);
    float dw = run/abs(ray.x);
    float zEye = eye.z+side*0.87;
    for (int j = 0; j<9; j++) {
        float low = start+float(j)*dw;
        if (low>=bg.a || low>37.0) { break; }
        float high = low+dw;
        float z = center(zEye+(low+high)*0.5*ray.z,10.0);
        float front = (low+high)*0.5+(-0.957-z*sign(ray.z))/max(0.000001,abs(ray.z));
        float back = front+1.914/max(0.000001,abs(ray.z));
        if (abs(ray.z)<0.000001 && abs(z)>0.957) { continue; }
        float y = 0.159+rise*(1.0+float(j));
        float tread = (y-eye.y)/min(ray.y,-0.0001);
        float nearD = max(max(low,front),max(0.0001,tread));
        if (nearD>=min(min(back,high),bg.a) || eye.y+nearD*ray.y>y+0.00003) { continue; }
        vec3 p = eye+ray*nearD;
        vec2 q = vec2(p.x+p.y,center(p.z+side*0.87,10.0));
        float grain = 0.48+0.29*noise2(q*5.711)+0.47*noise2(q*51.117);
        float seam = bands(y-p.y,0.017,nearD/resolution.y);
        vec3 stone = vec3(0.311,0.171,0.107);
        if (nearD==tread) { stone = vec3(0.631,0.441,0.311); }
        else if (nearD==front) { stone = vec3(0.179,0.093,0.059); }
        else { stone *= 0.51+seam; }
        stone *= vec3(0.41,0.471,0.71)+vec3(2.17,1.47,0.71)*sunlight*dapples(p);
        float fade = 1.0-smoothstep(27.0,37.0,nearD);
        bg = mix(bg,vec4(stone*grain,nearD),fade);
        break;
    }
    return bg;
}
// Clumps of leaves grow through the iron fence. Work in the front
// strip of each bed, tracing the depth of each individual shrub.
vec4 garden(vec3 eye, vec3 ray, float side, vec4 backdrop) {
    float mid = (side*7.941-eye.x)/ray.x;
    float halfD = 0.637/abs(ray.x);
    if (mid+halfD<=0.0 || mid-halfD>=backdrop.w || mid-halfD>51.0 || eye.y+(mid-halfD)*ray.y>3.01) { return backdrop; }
    vec4 fg = backdrop;
    float z = eye.z+side*0.87;
    float row = floor((z+ray.z*mid-abs(ray.z)*halfD-0.71)*1.2);
    vec3 n = vec3(0.0);
    vec3 local = vec3(0.0);
    float tint = 0.0;
    for (int k = 0; k < 20; k++) {
        float label = row+float(k);
        float anchor = (label+0.5)/1.2;
        if (anchor-z>ray.z*mid+abs(ray.z)*halfD+0.93) { break; }
        if (abs(center(anchor,10.0))<1.0) { continue; }
        float id = 48.0*fract(label/48.0);
        vec2 seed = vec2(floor(id+0.5),side);
        float f = hashCell(ivec2(seed));
        float g = hashCell(ivec2(seed+vec2(31.0,3.0)));
        vec3 crown = vec3(side*(7.893+0.13*g)-eye.x,1.289+0.373*f-eye.y,anchor-z);
        vec3 axes = vec3(1.917,0.861+0.41*g,1.479);
        vec4 hit = panicle(ray*axes,crown*axes,1.01,seed,vec4(0.0,0.0,0.0,fg.w));
        if (hit.w>=fg.w) { continue; }
        fg.w = hit.w;
        n = normalize(hit.xyz*axes);
        local = hit.xyz;
        tint = f;
    }
    if (fg.w >= backdrop.w) { return backdrop; }
    vec3 p = eye+ray*fg.w;
    vec2 bed = local.zy+vec2(0.71,0.39)*local.x;
    float leaf = noise2(bed*vec2(11.21,19.13));
    float spray = noise2(bed*5.13);
    float edge = noise2(bed*41.717);
    float l = sat(0.19+0.57*n.y+0.531*dot(n,sun())+0.37*(edge-0.391));
    float sunlit = dapples(p)*sunlight;
    float light = 0.531*leaf+0.431*edge+0.211*spray;
    vec3 c = mix(vec3(0.0071,0.0231,0.0131),vec3(0.29,0.443,0.039),sq(sat(light)));
    float clustered = smoothstep(0.647,0.74,0.71*spray+0.29*tint);
    float floret = smoothstep(0.521,0.811,edge)*clustered;
    c = mix(c,vec3(0.53,0.149,1.179)*(1.171+leaf),floret);
    c *= vec3(0.15,0.19,0.25)+vec3(2.671,1.89,1.191)*(0.49+sunlit)*l;
    c += vec3(0.541,0.291,0.041)*pow(sat(light),11.0)*l;
    return mix(backdrop,vec4(c,fg.w),1.0-smoothstep(39.0,51.0,fg.w));
}

vec4 terrace(vec3 eye, vec3 ray, vec4 bg) {
    if (abs(ray.x)<0.07) { return bg; }
    float side = sign(ray.x);
    vec4 seen = bg;
    for (int layer = 0; layer<4; layer++) {
        float x = 9.71;
        if (layer == 1) { x = 8.45; }
        if (layer == 2) {
            seen = garden(eye,ray,side,seen);
            continue;
        }
        if (layer == 3) { x = 7.03; }
        float d = (x*side-eye.x)/ray.x;
        if (d<=0.0 || d>=seen.a || d>71.0) { continue; }
        vec3 p = eye+ray*d;
        // Meet at the dividing pier, away from the cut glass and panel paint.
        float z = 40.0*fract((p.z+side*0.87+1.25)/40.0)-1.25;
        float aa = max(0.002,d/resolution.y);
        vec2 zy = vec2(z,p.y);
        float col = abs(center(z-1.25,2.5));
        float gate = abs(center(z,10.0));
        float v = center(p.y-4.311,3.917);
        if (p.y<2.311) { v = p.y-4.311; }
        float cv = abs(v);
        vec3 c = vec3(0.0);
        float opacity = 1.0;
        if (layer==0) {
            if (p.y>8.23) { continue; }
            c = house(zy,side,aa)*(0.51+0.36*smoothstep(0.0,1.791,-v));
        } else if (layer==1) {
            if (p.y>8.37) { continue; }
            float post = bands(col,0.059+0.093*bell((cv-0.39)*7.7),aa);
            float cornice = bands(v,0.143,aa);
            float rail = max(bands(v-0.913,0.039,aa),bands(v-0.211,0.027,aa));
            float rod = bands(center(z,0.25),0.013,aa);
            float stem = center(z+0.125,0.25);
            float arch = abs(stem)-0.071*cos(11.41*(v-0.491));
            float curl = bands(arch,0.011,aa);
            float ring = length(vec2(center(z+0.125,0.25),center(v,0.297)));
            float scroll = bands(ring-0.089,0.012,aa);
            float lace = max(rod,max(scroll,curl))*bands(v-0.49,0.41,aa);
            float hem = 0.247+0.071*cos(31.416*z)+0.291*bell(col*4.13);
            float frieze = max(max(scroll,curl),rod)*bands(v+0.149,hem,aa);
            opacity = max(max(post,cornice),max(rail,max(lace,frieze)));
            c = vec3(0.93,0.811,0.711)*(0.79+0.171*cos(col*53.1)+0.151*sin(v*37.7));
            c *= 1.0-0.67*bands(v+0.073,0.031,aa);
            c *= 1.0-0.61*bands(v+0.191,0.017,aa);
            if (cv < 0.17) { c *= vec3(0.61,0.49,0.33); }
        } else {
            if (gate<0.91 || p.y>2.131) { continue; }
            float column = bands(col,0.17,aa);
            if (p.y < 0.917+0.51*column) {
                c = masonry(zy*0.47,side,aa)*vec3(1.19,1.571,1.93);
                float moss = noise2(zy*vec2(3.71,0.931));
                c *= (0.39+0.817*noise2(zy*51.31))*(0.57+0.911*moss);
                c *= 1.0-0.41*bell((col-0.179)*37.0)*column;
                c *= 0.59+0.831*bands(p.y-0.861,0.041,aa);
            } else {
                float tip = 0.019+0.041*bell((p.y-1.87)*13.0);
                opacity = max(bands(center(z,0.25),tip,aa),max(bands(p.y-1.73,0.039,aa),bands(p.y-1.19,0.027,aa)));
                opacity *= 1.0-smoothstep(1.811,2.131,p.y);
                c = vec3(0.013,0.013,0.017)+vec3(0.079,0.049,0.021)*bands(p.y-1.761,0.017,aa);
            }
        }
        if (opacity<0.01) { continue; }
        float light = 0.357+0.73*dapples(p);
        c *= vec3(0.251,0.261,0.419)+vec3(2.11,1.371,0.681)*light*sunlight*(0.67+0.17*side);
        opacity *= 1.0-smoothstep(51.0,71.0,d);
        seen = mix(seen,vec4(c,d),opacity);
    }
    return seen;
}

vec4 pedestal(float x, float h, float slope, float span, float d, vec4 bg) {
    float u = 1.0;
    float bevel = 0.0;
    float radius = 0.0;
    vec2 a = texelFetch(woodTex,ivec2(0,32),0).xy;
    for (int i = 1; i<16; i++) {
        vec2 b = texelFetch(woodTex,ivec2(i,32),0).xy;
        float gradient = (b.y-a.y)/(b.x-a.x);
        float r = a.y+gradient*(h-a.x);
        float v = slope*gradient;
        float den = 1.0-v*v;
        float disc = r*r-den*x*x;
        if (disc>=0.0 && (r*v>0.0 || den!=0.0)) {
            float root = sqrt(disc);
            float t = 0.0;
            if (r*v>0.0) { t = (x*x-r*r)/(r*v+root); }
            else { t = (r*v-root)/den; }
            float y = h+slope*t;
            if (y>=a.x-0.0000002 && y<=b.x+0.0000002 && t<u && abs(t)<0.29) {
                u = t;
                bevel = gradient;
                radius = max(0.001,r+v*t);
            }
        }
        a = b;
    }
    // Close both ends, including the view from below the reflected eye.
    if (abs(slope)>0.000001) {
        for (int end = 0; end<2; end++) {
            vec2 cap = texelFetch(woodTex,ivec2(end*15,32),0).xy;
            float t = (cap.x-h)/slope;
            if (t<u && t*t+x*x<=cap.y*cap.y) {
                u = t;
                bevel = (1.0-2.0*float(end))*100.0;
                radius = cap.y;
            }
        }
    }
    float depth = d+u/span;
    if (u>0.29 || depth>=bg.a) { return bg; }
    float h2 = h+u*slope;
    float r = x/radius;
    float facing = -u/radius;
    float edge = clamp(-bevel/sqrt(1.0+bevel*bevel),-1.0,1.0);
    float knobs = 0.5+0.5*sin(16.0*atan(r,facing+0.000001));
    float flutes = smoothstep(0.417,0.466,h2)*(1.0-smoothstep(0.849,0.897,h2));
    float ribs = 0.39+0.47*flutes*knobs;
    float gloss = bell((r+0.447+0.17*knobs*flutes)*17.1)+0.453*bell((r-0.767)*31.0);
    vec3 iron = vec3(0.057,0.063,0.089)*(ribs+0.43*abs(r))+vec3(0.59,0.371,0.149)*gloss;
    iron += max(0.0,edge)*(0.41+0.59*facing)*vec3(0.391,0.233,0.147);
    iron *= (1.0+min(0.0,edge)*0.81)*(0.211+0.789*smoothstep(0.151,0.271,h2));
    return vec4(iron,depth);
}

float lanternProfile(float y) {
    float body = 0.067+0.039*bell((y-0.39)*0.97);
    body += 0.111*(1.0-smoothstep(0.83,0.971,y))+0.071*bell(13.1*(y-0.21));
    body += 0.067*bell((y-1.03)*19.0)+0.079*bell((y-3.131)*17.0);
    if (y>3.191) {
        body = 0.171+0.121*sat((y-3.191)/0.57)+0.049*bell((y-3.79)*41.0);
        body *= 1.0-smoothstep(3.791,4.041,y);
        body += 0.043*bell((y-4.039)*19.1);
    }
    return body;
}
vec4 authoredLanterns(vec3 eye, vec3 ray, vec4 bg) {
    vec4 front = bg;
    float cosY = length(ray.xz);
    vec2 rd = ray.xz/max(0.001,cosY);
    for (int j = 0; j<8; j++) {
        float side = 2.0*float(j%2)-1.0;
        float z = 4.88+10.0*float(j/2)+1.761*side;
        vec2 pos = vec2(street(z)+4.27*side-eye.x,40.0*fract((z-eye.z+1.0)/40.0)-1.0);
        float along = dot(rd,pos);
        float crossX = pos.x*rd.y-pos.y*rd.x;
        if (abs(crossX)>1.11 || along<0.537) { continue; }
        float d = along/cosY;
        if (d-0.53 > front.a) { continue; }
        float h = eye.y+ray.y*d;
        if (h>4.77) { continue; }
        if (h<1.59 && abs(crossX)<0.28) {
            vec4 plinth = pedestal(crossX,h,ray.y/cosY,cosY,d,front);
            front = mix(front,plinth,1.0-smoothstep(31.0,37.71,d));
        }
        if (h<1.33) { continue; }
        float beam = lamps*bell(3.0*length(vec2(crossX,h-3.51)));
        vec3 fire = vec3(3.17,1.319,0.271);
        front = vec4(front.rgb+fire*0.19*beam*(1.0-smoothstep(32.0,37.71,d)),front.a);
        float w = lanternProfile(h);
        float r = crossX/max(0.001,w);
        float aa = 0.79*d/resolution.y;
        float occ = bands(crossX,w,aa);
        if (occ<0.01 || h>4.11) { continue; }
        float facing = sqrt(max(0.0,1.0-r*r));
        float gloss = bell((r+0.471)*19.0)+0.47*bell((r-0.73)*31.0);
        float ribs = 0.31+0.271*pow(abs(sin(r*14.17)),7.0);
        vec3 c = vec3(0.071,0.071,0.091)*(ribs+0.311*abs(r))+vec3(0.581,0.309,0.119)*gloss;
        if (h>3.247 && h<3.739) {
            float glass = smoothstep(0.041,0.147,abs(abs(r)-0.481))*smoothstep(0.017,0.159,1.0-abs(r));
            float core = bell(11.1*(h-3.471))*bell(2.67*r);
            c += glass*(vec3(0.271,0.161,0.091)*facing+fire*lamps*(0.29+core*3.111));
        }
        if (d-w*facing/cosY >= front.a) { continue; }
        float a = occ*(1.0-smoothstep(31.0,37.71,d));
        front = mix(front,vec4(c,d-w*facing/cosY),a);
    }
    return front;
}

// Continue the cast pedestal up through the shaft, flared glass,
// moulded shade and finial. Use closer sections around the rolled rims.
vec2 lampSection(int i) {
    if (i<16) { return texelFetch(woodTex,ivec2(i,32),0).xy; }
    float h = 1.95;
    if (i==17) { h = 2.41; }
    if (i==18) { h = 2.961; }
    if (i>=19) { h = 3.031+0.019875*float(i-19); }
    if (i==28) { h = 3.196; }
    if (i==29) { h = 3.739; }
    if (i>=30) { h = 3.753+0.0125*float(i-30); }
    if (i>=37) { h = 3.847+0.022*float(i-37); }
    if (i==49) { h = 4.11; }
    return vec2(h,lanternProfile(h));
}

// Intersect a conical section at a station near the axis to retain fine
// bevels at a distance. A vertical ray never needs a horizontal slope.
vec2 lampRoots(float qa, float qb, float qc) {
    if (abs(qa)<1e-8) {
        if (abs(qb)<1e-9) { return vec2(10000.0); }
        return vec2(-0.5*qc/qb,10000.0);
    }
    float disc = qb*qb-qa*qc;
    if (disc<0.0) { return vec2(10000.0); }
    float root = sqrt(disc);
    if (qb<0.0) { root = -root; }
    float q = -qb-root;
    if (abs(q)<1e-9) { return vec2(-qb/qa,10000.0); }
    return vec2(q/qa,qc/q);
}

vec4 streetLamp(vec3 o, vec3 ray, vec4 bg) {
    float limit = min(37.71,bg.a);
    float start = 0.0001;
    if (abs(ray.y)>1e-7) {
        float foot = (0.143-o.y)/ray.y;
        float cap = (4.11-o.y)/ray.y;
        start = max(start,min(foot,cap));
        limit = min(limit,max(foot,cap));
    } else if (o.y<0.143 || o.y>4.11) { return bg; }
    if (start>=limit) { return bg; }
    float horizontal = dot(ray.xz,ray.xz);
    float axisT = -dot(o.xz,ray.xz)/max(horizontal,1e-10);
    vec2 off = o.xz+ray.xz*clamp(axisT,start,limit);
    if (dot(off,off)>0.185) { return bg; }
    float nearest = 1000.0;
    float bevel = 0.0;
    float gap = 1.0;
    float tangentT = 0.0;
    float tangentSlope = 0.0;
    vec2 a = lampSection(0);
    for (int i = 1; i<=49; i++) {
        vec2 b = lampSection(i);
        float lo = start;
        float hi = limit;
        if (abs(ray.y)>1e-7) {
            float ta = (a.x-o.y)/ray.y;
            float tb = (b.x-o.y)/ray.y;
            lo = max(lo,min(ta,tb));
            hi = min(hi,max(ta,tb));
        } else if (o.y<a.x || o.y>b.x) {
            a = b;
            continue;
        }
        if (lo>hi) { a = b; continue; }
        float mid = clamp(axisT,lo,hi);
        vec2 p = o.xz+ray.xz*mid;
        float slope = (b.y-a.y)/(b.x-a.x);
        float w = a.y+slope*(o.y+mid*ray.y-a.x);
        float change = slope*ray.y;
        float qa = horizontal-change*change;
        float qb = dot(p,ray.xz)-w*change;
        float qc = dot(p,p)-w*w;
        vec2 roots = lampRoots(qa,qb,qc);
        for (int k = 0; k<2; k++) {
            float t = mid+roots[k];
            if (t>0.0001 && t>=lo-0.000002 && t<=hi+0.000002 && t<nearest) {
                nearest = t;
                bevel = slope;
            }
        }
        // Minimum clearance controls coverage at the silhouette, including
        // where adjacent sections share a rim.
        float s = lo-mid;
        if (qa>0.0000001) { s = clamp(-qb/qa,lo-mid,hi-mid); }
        else if (qa*(lo+hi-2.0*mid)+2.0*qb<0.0) { s = hi-mid; }
        float clearance = length(p+ray.xz*s)-(w+change*s);
        if (clearance<gap) {
            gap = clearance;
            tangentT = mid+s;
            tangentSlope = slope;
        }
        a = b;
    }
    if (abs(ray.y)>1e-7) {
        for (int i = 0; i<2; i++) {
            vec2 cap = lampSection(49*i);
            float t = (cap.x-o.y)/ray.y;
            if (t>0.0001 && t<nearest && length(o.xz+ray.xz*t)<=cap.y+0.000002) {
                nearest = t;
                bevel = 100.0-200.0*float(i);
            }
        }
    }
    if (nearest>=1000.0) {
        if (gap<0.0 || gap>0.079) { return bg; }
        nearest = tangentT;
        bevel = tangentSlope;
    }
    if (nearest>=bg.a || nearest>=37.71) { return bg; }
    float aa = clamp(0.79*rigFov()*nearest/min(resolution.y,1.137*resolution.x),0.00005,0.079);
    float cover = (1.0-smoothstep(-aa,aa,gap))*(1.0-smoothstep(31.0,37.71,nearest));
    if (cover<=0.0) { return bg; }
    vec3 hit = o+ray*nearest;
    vec2 radial = hit.xz/max(length(hit.xz),0.00001);
    vec2 viewSide = vec2(-ray.z,ray.x)/max(0.075,sqrt(horizontal));
    float r = clamp(dot(radial,viewSide),-1.0,1.0);
    float angle = atan(radial.x,radial.y+0.000001);
    float edge = -bevel/sqrt(1.0+bevel*bevel);
    float facing = sat(-dot(radial,ray.xz)/sqrt(1.0+bevel*bevel)-edge*ray.y);
    vec3 iron = vec3(0.0);
    if (hit.y<1.49) {
        float knobs = 0.5+0.5*sin(16.0*angle);
        float flutes = smoothstep(0.417,0.466,hit.y)*(1.0-smoothstep(0.849,0.897,hit.y));
        float ribs = 0.39+0.47*flutes*knobs;
        float gloss = bell((r+0.447+0.17*knobs*flutes)*17.1)+0.453*bell((r-0.767)*31.0);
        iron = vec3(0.057,0.063,0.089)*(ribs+0.43*abs(r))+vec3(0.59,0.371,0.149)*gloss;
        iron += max(0.0,edge)*(0.41+0.59*facing)*vec3(0.391,0.233,0.147);
        iron *= (1.0+min(0.0,edge)*0.81)*(0.211+0.789*smoothstep(0.151,0.271,hit.y));
    } else {
        float gloss = bell((r+0.471)*19.0)+0.47*bell((r-0.73)*31.0);
        float ribs = 0.31+0.271*pow(abs(sin(14.0*angle)),7.0);
        iron = vec3(0.071,0.071,0.091)*(ribs+0.311*abs(r))+vec3(0.581,0.309,0.119)*gloss;
        if (hit.y>3.247 && hit.y<3.739) {
            // Fixed muntins stay attached to the glass as the eye circles it.
            float glass = smoothstep(0.134,0.431,abs(cos(3.0*angle)))*smoothstep(0.017,0.159,1.0-abs(r));
            float core = bell(11.1*(hit.y-3.471))*bell(2.67*r);
            iron += glass*(vec3(0.271,0.161,0.091)*facing+vec3(3.17,1.319,0.271)*lamps*(0.29+core*3.111));
        } else {
            iron += max(0.0,edge)*(0.27+0.48*facing)*vec3(0.391,0.233,0.147);
            iron *= 1.0+0.69*min(0.0,edge);
        }
    }
    return mix(bg,vec4(iron,nearest),cover);
}

vec4 lanterns(vec3 eye, vec3 ray, vec4 bg) {
    if (!rigChanged()) { return authoredLanterns(eye,ray,bg); }
    vec4 front = bg;
    float heading = 1.0;
    if (ray.z<0.0) { heading = -1.0; }
    // Keep a halo's width behind the eye so a transverse ray samples
    // the same posts from either direction, including in puddles.
    for (int j = 0; j<8; j++) {
        float side = 2.0*float(j%2)-1.0;
        float station = 4.88+1.761*side;
        float index = heading*(ceil((heading*(eye.z-station)-1.12)/10.0)+float(3-j/2));
        float dz = station+10.0*index-eye.z;
        float z = 4.88+10.0*(index-4.0*floor(index*0.25))+1.761*side;
        vec3 post = vec3(street(z)+4.27*side-eye.x,3.51-eye.y,dz);
        float along = dot(post,ray);
        if (along>0.0 && along<front.a && along<37.71) {
            float radius = length(post-along*ray);
            float beam = lamps*bell(3.0*radius)*(1.0-smoothstep(0.96,1.11,radius));
            beam *= smoothstep(0.0,0.13,along)*(1.0-smoothstep(32.0,37.71,along));
            front = vec4(front.rgb+vec3(3.17,1.319,0.271)*0.19*beam,front.a);
        }
        front = streetLamp(vec3(-post.x,eye.y,-post.z),ray,front);
    }
    float turnAmount = max(length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)),length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)));
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float motion = smoothstep(0.0,0.095,max(turnAmount,max(0.32*shift,abs(1.0-rigFov()))));
    if (motion>=1.0) { return front; }
    return mix(authoredLanterns(eye,ray,bg),front,motion);
}

// Continue past the individual limb detail with a simpler second stand.
// Reuse the trunk anchors so a bend in the rails leads into the same street.
vec4 farGrove(vec3 ray, vec4 bg) {
    if (bg.w<47.0 || abs(ray.z)<0.91 || ray.y>0.209 || ray.y< -0.053 || abs(ray.x)>0.219) { return bg; }
    vec4 scene = bg;
    for (int t = 0; t<16; t++) {
        int tree = t%8;
        float side = 2.0*float(t%2)-1.0;
        vec3 base = texelFetch(woodTex,ivec2(0,tree*2),0).xyz;
        base.z = 47.0+40.0*fract((base.z*sign(ray.z)-47.0)/40.0)+40.0*float(t/8);
        if (base.z>113.0 || base.z-4.0>scene.w) { continue; }
        float cover = smoothstep(47.0,58.0,base.z)*(1.0-smoothstep(97.0,113.0,base.z));
        base.z *= sign(ray.z);
        float seed = hashCell(ivec2(vec2(float(tree),73.0)));
        vec3 bough = vec3(-side*(0.431+0.67*seed),3.37+seed,0.23);
        vec3 branch = base+bough;
        vec3 arch = vec3(-side*(3.47+1.61*seed),1.81+seed,0.57);
        float trunkD = limb(ray,base,bough,0.571,0.337,scene.w).x;
        trunkD = limb(ray,branch,arch,0.337,0.077,trunkD).x;
        trunkD = limb(ray,branch,vec3(side*1.77,2.17,-0.77),0.27,0.091,trunkD).x;
        if (trunkD<scene.w) {
            float g = 0.791+0.61*seed;
            scene = mix(scene,vec4(vec3(0.107,0.053,0.047)*g,trunkD),cover);
        }
        vec3 centerB = branch+0.79*arch;
        vec3 scale = vec3(0.77,1.339,0.73);
        vec3 dir = ray*scale;
        vec2 tile = vec2(13.37*side,seed*93.0);
        vec4 hit = panicle(dir,centerB*scale,2.471+0.31*seed,tile,vec4(0.0,0.0,0.0,scene.w));
        hit = panicle(dir,(branch+vec3(1.951*side,2.31,0.631))*scale,2.61,tile+vec2(11.0),hit);
        if (hit.w<scene.w) {
            float sunlit = sat(dot(sun(),normalize(hit.xyz*scale))*0.61+0.39);
            float light = noise2(hit.xy*14.31+tile)*0.63+0.61*sunlit;
            vec3 flowersFar = mix(vec3(0.151,0.063,0.317),vec3(0.951,0.551,1.091),light);
            scene = mix(scene,vec4(flowersFar,hit.w),cover);
        }
    }
    return scene;
}

vec3 teleHill(vec3 c, vec3 goldenHaze, float dist, vec3 ray) {
    float y = ray.y / max(0.01, ray.z);
    if (dist <= 93.0 || y >= 0.34) { return c; }
    float hill = 0.199+0.029*sin(9.2*ray.x+0.41)+0.051*fbm(vec2(ray.x*22.0,4.71))+0.019*noise2(vec2(ray.x*171.0,8.31));
    if (y >= hill+0.003) { return c; }
    float tall = 1.0-smoothstep(0.67,1.51,resolution.x/resolution.y);
    float px = rigFov()/((1.061-0.291*tall)*min(resolution.y,1.137*resolution.x));
    vec2 slope = vec2(ray.x,y);
    float foliage = fbm(slope*vec2(84.0,68.0));
    float blossom = fbm(slope*vec2(38.0,34.0)+vec2(1.3,0.0));

    // Break the broad patches into overlapping crowns, lit from the
    // upper left. Filter the leaf clusters as the view draws back.
    float leaf = noise2(slope*vec2(613.0,719.0));
    leaf = mix(leaf,0.5,smoothstep(0.00059,0.00172,px));
    float tuft = noise2(slope*vec2(331.0,271.0)+vec2(3.1,9.7));
    vec2 grove = slope*vec2(173.0,206.0)+vec2(tuft,leaf)*0.39;
    vec2 root = floor(grove-vec2(0.5));
    float sunlit = 0.0;
    float canopy = 0.0;
    for (int i = 0; i<4; i++) {
        vec2 cell = root+vec2(float(i%2),float(i/2));
        float seed = hashCell(ivec2(cell+vec2(9.0,23.0)));
        float size = hashCell(ivec2(cell+vec2(41.0,19.0)));
        vec2 bough = grove-cell-vec2(0.29)-0.42*vec2(seed,fract(17.41*seed));
        vec2 n = bough/(0.42+0.24*size);
        float crown = 1.0-smoothstep(0.21,1.0,dot(n,n));
        canopy = max(canopy,crown);
        sunlit = max(sunlit,crown*sat(0.47+dot(n,vec2(-0.62,0.79))+0.41*(seed-0.5)));
    }
    float fleck = 0.19*(leaf-0.5)+0.16*(tuft-0.5);
    float light = sat(foliage+fleck+0.49*sunlit-0.115*canopy-0.048);
    float bloomPatch = smoothstep(0.54,0.76,blossom+0.36*fleck+0.079*(canopy-0.45));
    vec3 green = mix(vec3(0.051,0.101,0.089),vec3(0.57,0.541,0.171),light);
    vec3 jacaranda = vec3(0.56,0.36,0.86)*(0.51+0.81*light);
    vec3 ridge = mix(green,jacaranda,bloomPatch*0.91);

    // Use the same terrace lots as the wider view. The eave shades the
    // plaster, and the crowns in front interrupt the base of the wall.
    vec2 township = vec2(ray.x*67.0,y*144.0);
    vec2 lot = floor(township);
    float blocks = hashCell(ivec2(lot));
    if (blocks>0.79 && y<hill-0.003) {
        float style = hashCell(ivec2(lot+vec2(17.0,41.0)));
        float tint = hashCell(ivec2(lot+vec2(3.0,91.0)));
        float scale = 0.74+0.28*style;
        if (blocks<0.871) { scale *= 0.66; }
        vec2 offset = (vec2(tint,fract(style*37.71))-vec2(0.5))*vec2(0.263,0.111);
        vec2 p = (fract(township)-vec2(0.5)-offset)*vec2(1.0,67.0/144.0)/scale;
        float aa = clamp(42.0*px/scale,0.0001,0.052);
        float gable = 0.124-0.53*max(0.0,abs(p.x+0.014)-0.092);
        float eave = 0.038+0.093*max(0.0,p.x-0.076);
        float wall = 1.0-smoothstep(-aa,aa,max(abs(p.x)-0.19,abs(p.y+0.022)-0.072));
        float roof = 1.0-smoothstep(-aa,aa,max(abs(p.x)-0.214,max(p.y-gable,eave-p.y)));
        float side = smoothstep(0.076-aa,0.076+aa,p.x);
        vec3 stucco = mix(vec3(0.71,0.461,0.314),vec3(0.884,0.771,0.609),tint);
        stucco *= (1.0-0.39*side)*(1.0-0.27*smoothstep(eave-0.041,eave,p.y));
        vec2 pane = vec2(abs(center(p.x+0.042,0.108))-0.021,abs(p.y+0.018)-0.031);
        float window = 1.0-smoothstep(-aa,aa,max(pane.x,pane.y));
        stucco = mix(stucco,vec3(0.111,0.079,0.131),0.8*window*(1.0-smoothstep(0.024,0.07,aa)));
        vec3 tile = mix(vec3(0.218,0.094,0.081),vec3(0.581,0.206,0.113),style);
        tile *= 1.0-0.37*smoothstep(0.105-aa,0.105+aa,p.x+0.67*(p.y-0.121));
        tile += vec3(0.253,0.141,0.073)*bell((p.y-gable)/(0.009+aa));
        float hedge = smoothstep(-0.111,-0.034,p.y-0.062*(tuft+leaf-1.0)-0.031*canopy);
        float show = hedge*(1.0-smoothstep(hill-0.021,hill-0.003,y));
        ridge = mix(ridge,stucco,wall*show*0.92);
        ridge = mix(ridge,tile,roof*show*0.96);
    }
    vec3 hillCol = mix(goldenHaze,ridge,0.79+0.191*smoothstep(-0.026,0.14,y));
    return mix(c,hillCol,smoothstep(93.0,111.0,dist)*(1.0-smoothstep(hill,hill+0.003,y)));
}

vec3 avenueHill(vec3 c, vec3 goldenHaze, float dist, vec3 ray) {
    float y = ray.y / max(0.01, ray.z);
    if (dist > 36.0 && y < 0.34) {
        // Distant sunlit leafy hillside dotted with pastel terrace roofs & distant jacaranda domes.
        float hill = 0.199+0.029*sin(9.2*ray.x+0.41)+0.051*fbm(vec2(ray.x*22.0,4.71))+0.019*noise2(vec2(ray.x*171.0,8.31));
        float foliage = fbm(vec2(ray.x * 84.0, y * 68.0));
        float bloomPatch = smoothstep(0.54, 0.76, fbm(vec2(ray.x * 38.0 + 1.3, y * 34.0)));
        vec3 hillGreen = mix(vec3(0.051, 0.101, 0.089), vec3(0.57, 0.541, 0.171), foliage);
        vec3 farJacaranda = vec3(0.56, 0.36, 0.86) * (0.65 + 0.55 * foliage);
        vec3 ridge = mix(hillGreen, farJacaranda, bloomPatch * 0.91);
        // Subtle sunlit distant villa walls tucked into the hillside.
        vec2 township = vec2(ray.x*67.0,y*144.0);
        float blocks = hashCell(ivec2(floor(township)));
        vec2 house = abs(fract(township)-vec2(0.5));
        float houses = step(0.871,blocks)*(1.0-smoothstep(0.31,0.421,max(house.x,house.y+0.31*house.x)));
        ridge = mix(ridge, vec3(0.92, 0.84, 0.74), houses * 0.93);
        vec3 hillCol = mix(goldenHaze, ridge, 0.79+0.191*smoothstep(-0.026, 0.14, y));
        return mix(c, hillCol, smoothstep(93.0, 111.0, dist) * (1.0 - smoothstep(hill, hill + 0.003, y)));
    }
    return c;
}

vec3 hillDetail(vec3 c, vec3 goldenHaze, float dist, vec3 ray) {
    if (rigFov()>=0.85) { return avenueHill(c,goldenHaze,dist,ray); }
    vec3 ridge = teleHill(c,goldenHaze,dist,ray);
    return mix(ridge,avenueHill(c,goldenHaze,dist,ray),smoothstep(0.36,0.85,rigFov()));
}

vec3 avenueVista(vec3 srcRgb, float dist, vec3 ray) {
    float d = length(ray - sun());
    float mist = 1.0 - exp(-0.0115 * max(0.0, dist - 6.5));
    vec3 goldenHaze = vec3(0.691, 0.51, 0.571) + vec3(0.38, 0.24, 0.08) * bell(d * 3.8);
    vec3 c = mix(srcRgb, goldenHaze, mist * 0.221);
    vec3 eyePos = camera();
    float fwdHill = smoothstep(0.62, 0.86, ray.z) * smoothstep(-0.065, -0.018, ray.y)
        * (1.0 - smoothstep(2.2, 5.0, eyePos.y))
        * (1.0 - smoothstep(2.6, 5.2, abs(eyePos.x)));
    if (fwdHill >= 1.0) {
        c = hillDetail(c, goldenHaze, dist, ray);
    } else if (dist > 36.0) {
        float horiz = length(ray.xz);
        float elev = atan(ray.y, max(0.0001, horiz));
        if (elev < 0.34) {
            vec2 dirXZ = ray.xz / max(0.0001, horiz);
            vec2 bw = dirXZ * dirXZ;
            float bNorm = inversesqrt(max(0.0001, dot(bw, bw)));
            // Broad, grounded rolling ridge silhouette with gentle tree-lined profile.
            float hill360 = 0.156 + 0.028 * sin(2.6 * dirXZ.x + 1.8 * dirXZ.y + 0.41)
                + 0.056 * fbm(dirXZ * 2.4 + vec2(4.71, 2.13))
                + 0.018 * fbm(dirXZ * 7.8 + vec2(13.9, 6.41))
                + 0.006 * noise2(dirXZ * 28.0 + vec2(8.31, 19.7));
            // Broad wooded slope texture + sweeping jacaranda grove drifts (zero speckling).
            float fA = fbm(vec2(dirXZ.x * 38.0 + dirXZ.y * 4.1, elev * 44.0));
            float fB = fbm(vec2(dirXZ.y * 38.0 - dirXZ.x * 4.1 + 37.3, elev * 44.0 + 11.7));
            float foliage360 = sat(0.5 + (bw.y * fA + bw.x * fB - 0.5) * bNorm);
            float gA = fbm(vec2(dirXZ.x * 15.0 + dirXZ.y * 2.7 + 1.3, elev * 18.0));
            float gB = fbm(vec2(dirXZ.y * 15.0 - dirXZ.x * 2.7 + 29.7, elev * 18.0 + 17.3));
            float groveField = sat(0.5 + (bw.y * gA + bw.x * gB - 0.5) * bNorm);
            float bloom360 = smoothstep(0.42, 0.72, groveField * 0.72 + foliage360 * 0.28);
            // Sunlit wooded foothills with soft canopy depth at the base of the slope.
            float slopeShade = 0.78 + 0.22 * smoothstep(-0.02, 0.12, elev);
            vec3 hillGreen360 = mix(vec3(0.056, 0.106, 0.089), vec3(0.49, 0.47, 0.165), foliage360) * slopeShade;
            vec3 farJaca360 = vec3(0.54, 0.35, 0.84) * (0.65 + 0.50 * foliage360) * slopeShade;
            vec3 ridge360 = mix(hillGreen360, farJaca360, bloom360 * 0.82);
            // Quiet, sparse distant terracotta and sandstone roofs nestled in clearings.
            float az01 = fract(atan(ray.x, ray.z) * 0.1591549431);
            float cols = 192.0;
            vec2 tv = vec2(az01 * cols, elev * 116.0);
            vec2 tid = floor(tv);
            tid.x = tid.x - cols * floor(tid.x / cols);
            float tb = hashCell(ivec2(tid + vec2(17.0, 29.0)));
            float ttint = hashCell(ivec2(tid + vec2(71.0, 43.0)));
            vec2 th = abs(fract(tv) - vec2(0.5));
            float townBand = smoothstep(0.015, 0.052, elev) * (1.0 - smoothstep(0.085, 0.145, elev));
            float roofMask = step(0.952, tb)
                * (1.0 - smoothstep(0.16, 0.32, max(th.x * 1.15, th.y * 1.35 + 0.20 * th.x)))
                * townBand * smoothstep(0.38, 0.72, 1.0 - groveField)
                * (1.0 - smoothstep(hill360 - 0.035, hill360 - 0.008, elev));
            vec3 villaCol = mix(vec3(0.58, 0.38, 0.30), vec3(0.74, 0.65, 0.55), ttint);
            ridge360 = mix(ridge360, villaCol, roofMask * 0.40);
            // Balanced golden-lilac valley mist: crisp foliage in reverse archways, soft separation behind roofs.
            float sunWarm = 0.90 + 0.18 * bell(d * 2.6);
            vec3 valleyHaze = mix(vec3(0.55, 0.47, 0.56), goldenHaze * 1.04, 0.58 + 0.42 * bell(d * 2.2));
            float valleyMist = 0.22 * (1.0 - smoothstep(-0.025, 0.085, elev));
            float crestMist = 0.16 * smoothstep(hill360 - 0.055, hill360, elev);
            float hazeAmt = clamp(0.16 + valleyMist + crestMist, 0.0, 0.54);
            vec3 hillCol360 = mix(ridge360 * sunWarm, valleyHaze, hazeAmt);
            float mask360 = smoothstep(93.0, 111.0, dist) * (1.0 - smoothstep(hill360, hill360 + 0.005, elev));
            vec3 c360 = mix(c, hillCol360, mask360);
            if (fwdHill > 0.0) {
                vec3 cAuth = hillDetail(c, goldenHaze, dist, ray);
                c = mix(c360, cAuth, fwdHill);
            } else {
                c = c360;
            }
        }
    }
    c += vec3(0.44, 0.19, 0.046) * bell(d * 8.9) * sunlight;
    return c;
}

vec3 glimmer(vec2 uv, vec3 eye, vec3 ray) {
    vec2 offset = vec2(0.0);
    if (ray.y < -0.017) {
        vec2 p = eye.xz-ray.xz*(eye.y/ray.y);
        offset = vec2(grainAt(p,57.0),grainAt(p,21.0))-vec2(0.5);
    }
    ivec2 size = ivec2(textureSize(mirrorTex,0));
    vec2 p = clamp(uv*vec2(size)-vec2(0.5)+offset*vec2(1.1,3.1),vec2(0.0),vec2(size)-vec2(1.01));
    ivec2 v = ivec2(floor(p));
    vec2 f = fract(p);
    return mix(mix(texelFetch(mirrorTex,v,0).rgb,texelFetch(mirrorTex,v+ivec2(1,0),0).rgb,f.x),
               mix(texelFetch(mirrorTex,v+ivec2(0,1),0).rgb,texelFetch(mirrorTex,v+ivec2(1),0).rgb,f.x),f.y);
}
// The back of the terrace is solid. The hip planes cut the same
// wall volume, keeping the ridges and the eaves together at a grazing view.
vec4 villaSlab(vec3 o, vec3 d, vec3 inv, vec3 b, vec2 pitch, float limit) {
    float cap = min(pitch.x*b.x,pitch.y*b.z)+0.001;
    vec3 t0 = (-b-o)*inv;
    vec3 t1 = (vec3(b.x,cap,b.z)-o)*inv;
    vec3 nearT = min(t0,t1);
    vec3 farT = max(t0,t1);
    float start = max(nearT.x,max(nearT.y,nearT.z));
    float stop = min(limit,min(farT.x,min(farT.y,farT.z)));
    if (start>=stop) { return vec4(0.0,0.0,0.0,limit); }
    vec3 n = vec3(-sign(d.x),0.0,0.0);
    if (nearT.z>nearT.x) { n = vec3(0.0,0.0,-sign(d.z)); }
    if (nearT.y>max(nearT.x,nearT.z)) { n = vec3(0.0,-sign(d.y),0.0); }
    if (pitch.x>0.0) {
        vec4 m = vec4(pitch.x,-pitch.x,pitch.y,-pitch.y);
        vec4 v = vec4(d.y)+m*d.xxzz;
        vec4 extent = pitch.xxyy*b.xxzz-vec4(o.y)-m*o.xxzz;
        vec4 crossing = extent*(2.0*step(vec4(0.0),v)-vec4(1.0))/max(abs(v),vec4(1e-7));
        for (int k = 0; k < 4; k++) {
            if (v[k]>=0.0) {
                stop = min(stop,crossing[k]);
            } else if (crossing[k]>start) {
                start = crossing[k];
                n = vec3(m[k],1.0,0.0);
                if (k>=2) { n = vec3(0.0,1.0,m[k]); }
            }
        }
    }
    if (start<=0.0001 || start>=stop) { return vec4(0.0,0.0,0.0,limit); }
    return vec4(normalize(n),start);
}

// Project the pixel along and across each pitch separately. The standing
// seams cast narrow shadows and break up the wet reflection on metal roofs.
vec4 awningTile(vec3 p, vec3 n, vec3 d, vec3 light, vec3 b, vec2 pitch, float seed, float width) {
    vec2 rise = b.xz-abs(p.xz);
    float seam = abs(rise.x*pitch.x-rise.y*pitch.y)/length(pitch);
    float across = rise.x*sqrt(1.0+sq(pitch.x));
    vec3 rail = vec3(0.0,0.0,1.0);
    if (abs(n.z)>0.01) {
        rail = vec3(1.0,0.0,0.0);
        across = rise.y*sqrt(1.0+sq(pitch.y));
        seam = min(seam,abs(p.z));
    } else {
        seam = min(seam,abs(p.x));
    }
    float along = dot(p,rail);
    vec3 slope = cross(n,rail);
    float incidence = max(0.14,-dot(n,d));
    float du = max(0.001,width*sqrt(1.0+sq(dot(rail,d)/incidence)));
    float dv = max(0.001,width*sqrt(1.0+sq(dot(slope,d)/incidence)));
    float tin = step(0.67,seed);
    float course = mix(0.361,1.79,tin);
    float span = mix(0.284,0.763,tin);
    vec2 cell = vec2(along/span,across/course);
    cell.x += (1.0-tin)*floor(cell.y)*0.5;
    float fade = 1.0-smoothstep(0.291,1.1,du/span);
    float grain = noise2(vec2(along*3.71,across*1.61)+vec2(31.7*seed));
    float patina = noise2(vec2(along*0.83,across*0.691)+vec2(19.0*seed));
    float fleck = mix(noise2(vec2(along,across)*21.17),0.5,smoothstep(0.016,0.079,width));
    float shade = mix(0.5,hashCell(ivec2(floor(cell))),fade);
    float rib = center(cell.x,1.0)*span;
    float roll = cos(6.2831853*cell.x)*fade;
    float lap = bands(center(across,course),0.024,dv)*min(1.0,0.071/dv);
    float groove = bands(rib,0.023+0.021*tin,du)*min(1.0,(0.059+0.071*tin)/du);
    float glint = bands(rib-0.054,0.014,du)*min(1.0,0.057/du);
    float fold = sin(25.13274*cell.x)*(1.0-smoothstep(0.047,0.203,du));
    vec3 rust = mix(vec3(0.196,0.043,0.024),vec3(0.561,0.152,0.059),sat(0.91*shade+0.31*seed));
    vec3 slate = mix(vec3(0.047,0.051,0.078),vec3(0.256,0.294,0.331),shade);
    vec3 roof = mix(rust,slate,smoothstep(0.397,0.462,seed));
    roof *= (0.37+0.54*grain+0.31*fleck+0.41*patina)*(1.0-0.143*roll+0.111*fold*tin);
    roof *= (1.0-0.63*lap)*(1.0-0.71*groove);
    roof += vec3(0.171,0.157,0.124)*glint*(0.24+0.76*tin);
    float ridge = bands(seam,0.132,width);
    vec3 lead = mix(vec3(0.397,0.126,0.046),vec3(0.231,0.251,0.299),step(0.431,seed));
    roof = mix(roof,lead*(0.37+0.43*grain+0.82*bell(seam*18.0)),ridge);
    roof *= 1.0-0.47*bands(min(rise.x,rise.y),0.071,width);
    vec3 wet = normalize(n+rail*(0.073*fold+0.096*(shade-0.5))+slope*(0.157*(grain-0.5)+0.13*lap));
    float shine = pow(sat(dot(reflect(d,wet),light)),31.0);
    shine *= (0.13+0.37*shade+0.16*patina)*(1.0-0.82*groove)*(1.0-0.67*lap);
    return vec4(roof,shine);
}

vec4 courtLimb(vec3 d, vec3 root, vec3 axis, float crown, float tip, vec4 best) {
    vec2 entry = limb(d,root,axis,crown,tip,best.w);
    if (entry.x<=0.0001 || entry.x>=best.w) { return best; }
    vec3 n = normalize(d*entry.x-root-axis*entry.y);
    return vec4(n,entry.x);
}

// Traverse the lots in ray order. The street-facing row shares the
// dividing piers of house(). In the courts, lower wings leave room for trees.
vec4 rooftops(vec3 eye, vec3 ray, vec4 bg) {
    if (!rigChanged()) { return bg; }
    float turnAmount = max(length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)),length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)));
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float skyline = smoothstep(0.0,0.095,max(turnAmount,max(0.32*shift,abs(1.0-rigFov()))));
    if (eye.y>11.9 && ray.y>=0.0) { return bg; }
    vec4 best = bg;
    vec2 lot = vec2(15.8,10.0);
    float pixel = rigFov()/min(resolution.y,1.137*resolution.x);
    for (int hand = 0; hand < 2; hand++) {
        float side = 2.0*float(hand)-1.0;
        vec3 o = vec3(side*eye.x-9.71,eye.y,eye.z+side*0.87+1.25);
        vec3 d = vec3(side*ray.x,ray.y,ray.z);
        if (o.x<0.0 && d.x<=0.0) { continue; }
        vec3 signs = 2.0*step(vec3(0.0),d)-vec3(1.0);
        vec3 inv = signs/max(abs(d),vec3(1e-7));
        float floorT = (0.173-o.y)*inv.y;
        float highT = (11.9-o.y)*inv.y;
        float first = max(0.0,min(floorT,highT));
        float stop = min(best.a,max(floorT,highT));
        if (o.x<0.0) {
            float atFront = -o.x*inv.x;
            if (atFront<50.0 && o.y+d.y*atFront<=8.23) { continue; }
            first = max(first,atFront);
        } else if (d.x<0.0) { stop = min(stop,-o.x*inv.x); }
        if (stop<=first) { continue; }
        vec2 tile = floor((o.xz+d.xz*first)/lot);
        tile.x = max(0.0,tile.x);
        vec2 edge = ((tile+step(vec2(0.0),d.xz))*lot-o.xz)*inv.xz;
        vec2 strideXZ = lot*abs(inv.xz);
        for (int lotIndex = 0; lotIndex < 20; lotIndex++) {
            if (first>=stop || tile.x<0.0) { break; }
            float last = min(min(edge.x,edge.y),stop);
            vec2 id = vec2(tile.x+side*271.0,4.0*fract(0.25*tile.y));
            float key = hashCell(ivec2(id));
            float h = hashCell(ivec2(id+vec2(78.0,39.0)));
            float style = hashCell(ivec2(id+vec2(14.0,71.0)));
            float flank = 2.0*step(0.5,style)-1.0;
            vec3 base = vec3(o.x-lot.x*tile.x,o.y,o.z-lot.y*(tile.y+0.5));
            float halfX = 3.49+0.952*h;
            float halfZ = 3.33+1.11*key;
            float height = 3.77+3.91*step(0.361,h)+0.34*style;
            float cx = 5.201+0.613*key;
            float cz = 0.73*(h-0.5);
            if (tile.x == 0.0) {
                halfX = 4.691;
                halfZ = 5.0;
                cx = halfX;
                cz = 0.0;
                height = 8.23;
            }
            vec2 slopes = vec2(0.313+0.142*key,0.592+0.57*h);
            float ridge = height+min(halfX*slopes.x,halfZ*slopes.y);
            vec3 chimney = vec3(cx+0.791*(h-0.5),ridge+0.691,cz+flank*1.417);
            vec3 tree = vec3(13.039+0.234*key,4.13+1.96*h,-flank*(1.13+0.743*style));
            float level = min(base.y+d.y*first,base.y+d.y*last);
            float depth = min(best.a,last+0.0004);
            int kind = -1;
            vec3 normal = vec3(0.0);
            vec3 local = vec3(0.0);
            vec3 extent = vec3(0.0);
            vec2 slope = vec2(0.0);
            if (level<max(8.63,ridge+1.172)) {
                for (int k = 0; k < 6; k++) {
                    vec3 c = vec3(cx,height,cz);
                    vec3 b = vec3(halfX,height,halfZ);
                    vec2 roof = slopes;
                    if (k == 1) {
                        c = vec3(cx+halfX+1.042,3.43+0.913*key,cz+1.76*flank);
                        b = vec3(1.379,c.y,2.284);
                        roof = vec2(0.413,0.51);
                    }
                    if (k >= 2 && k <= 5) {
                        c = chimney;
                        b = vec3(0.352,2.614,0.427);
                        roof = vec2(0.0);
                        if (k == 3) { c.y += 0.137; b = vec3(0.427,0.173,0.49); }
                        if (k >= 4) {
                            c.y += 0.441;
                            c.z += 0.201*float(2*k-9);
                            b = vec3(0.144,0.318,0.126);
                        }
                    }
                    vec3 rel = base-c;
                    vec4 probe = villaSlab(rel,d,inv,b,roof,depth);
                    if (probe.a >= depth) { continue; }
                    depth = probe.a;
                    kind = k;
                    normal = probe.xyz;
                    local = rel+d*depth;
                    extent = b;
                    slope = roof;
                }
                // A tapered trunk branches into sprays. Clip the entire crown
                // to its court before tracing the individual limbs and leaves.
                vec3 treeRel = tree-base;
                vec3 boxA = (treeRel-vec3(2.519,tree.y,2.57))*inv;
                vec3 boxB = (treeRel+vec3(2.519,2.47,2.57))*inv;
                vec3 enter = min(boxA,boxB);
                vec3 leave = max(boxA,boxB);
                if (max(first,max(enter.x,max(enter.y,enter.z)))<min(depth,min(leave.x,min(leave.y,leave.z)))) {
                    vec3 root = treeRel+vec3(0.216*flank,0.079-tree.y,0.15);
                    vec3 fork = treeRel+vec3(0.123-h*0.26,-1.731,-0.191);
                    vec4 stem = courtLimb(d,root,fork-root,0.419,0.231,vec4(0.0,0.0,0.0,depth));
                    stem = courtLimb(d,fork,treeRel-fork,0.236,0.137,stem);
                    vec3 scale = vec3(1.0,1.39,1.0);
                    vec4 leafHit = vec4(0.0,0.0,0.0,depth);
                    leafHit = panicle(d*scale,treeRel*scale,1.491,id,leafHit);
                    for (int j = 0; j<6; j++) {
                        float f = float(j);
                        float seed = hashCell(ivec2(id+vec2(41.0,f+37.0)));
                        float angle = f*2.39996+6.283185*style;
                        vec3 dir = vec3(cos(angle),0.0,sin(angle));
                        vec3 branch = treeRel+dir*(0.962+0.246*seed)+vec3(0.0,1.71*seed-0.81,0.0);
                        vec3 twig = branch+dir*0.478+vec3(0.0,0.39-0.681*seed,0.0);
                        stem = courtLimb(d,fork,branch-fork,0.143,0.071,stem);
                        stem = courtLimb(d,branch,twig-branch,0.081,0.037,stem);
                        vec2 tuft = id+vec2(f*6.71,seed*117.0);
                        leafHit = panicle(d*scale,branch*scale,1.011+0.191*seed,tuft,leafHit);
                        leafHit = panicle(d*scale,twig*scale,0.633+0.177*seed,tuft+vec2(21.73),leafHit);
                    }
                    if (stem.w<depth) {
                        kind = 6;
                        depth = stem.w;
                        normal = stem.xyz;
                        local = d*depth-treeRel;
                    }
                    if (leafHit.w<depth) {
                        kind = 7;
                        depth = leafHit.w;
                        normal = normalize(leafHit.xyz*scale);
                        local = d*depth-treeRel;
                    }
                }
            }

            // The service lane and paving close the ground between houses.
            if (kind<0 && d.y<0.0 && floorT>=first && floorT<=last && floorT<best.a) {
                depth = floorT;
                normal = vec3(0.0,1.0,0.0);
                local = base+d*depth;
                kind = 10;
            }
            if (kind>=0) {
                vec3 p = base+d*depth;
                vec3 n = vec3(side*normal.x,normal.y,normal.z);
                float px = max(0.001,pixel*depth/max(0.23,-dot(n,ray)));
                float direct = sat(dot(n,sun()));
                vec3 light = vec3(0.279,0.291,0.417)+vec3(2.83,1.91,1.13)*sunlight*direct;
                vec3 shaft = sun()*vec3(side,1.0,1.0);
                vec3 toTree = tree-p;
                vec3 occluder = toTree-shaft*max(0.0,dot(toTree,shaft));
                float shadow = bell(length(occluder)*0.517);
                shadow = max(shadow,0.71*bell(length(toTree.xz)*0.406)*smoothstep(0.0,1.71,toTree.y));
                vec3 c = vec3(0.0);
                if (kind==10) {
                    vec2 v = p.xz;
                    float path = abs(v.x-14.931);
                    float joint = min(abs(center(v.x,0.71)),abs(center(v.y,1.0)));
                    float line = bands(joint,0.019,px)*min(1.0,0.039/px);
                    float grit = noise2(v*17.3)*0.37+noise2(v*3.4)*0.63;
                    vec3 sandstone = mix(vec3(0.133,0.079,0.071),vec3(0.419,0.277,0.146),grit)*(1.0-0.71*line);
                    vec3 leaf = mix(vec3(0.037,0.063,0.011),vec3(0.259,0.293,0.097),sq(grit));
                    c = mix(leaf,sandstone,1.0-smoothstep(0.89,1.16,path));
                    float scatter = smoothstep(0.58,0.76,grit)*bell(0.32*length(v-tree.xz));
                    c = mix(c,vec3(0.449,0.154,0.717),scatter*flowers);
                    float roots = bell(length(v-tree.xz-vec2(0.216*flank,0.15))*1.761);
                    c *= light*(0.86-0.81*shadow)*(1.0-0.83*roots)*(0.43+0.57*smoothstep(0.0,2.1,v.x-cx-halfX));
                } else if (kind>=7) {
                    vec3 spray = clusters(local,n,ray,id.x+id.y,depth);
                    float leaf = noise2(local.zy*6.36+local.xy*5.71);
                    float mist = noise2(local.xz*17.31+local.zy*9.11);
                    float k = smoothstep(0.26,0.78,0.47*leaf+0.53*mist);
                    vec3 green = mix(vec3(0.021,0.048,0.011),vec3(0.39,0.417,0.046),k);
                    green *= light*(0.51+0.72*k+0.311*leaf);
                    float bloom = smoothstep(0.271,0.551,key+0.39*flowers+0.33*leaf-0.328);
                    float interior = 0.47+0.53*smoothstep(-0.71,0.89,local.y+0.781*k);
                    c = mix(green,spray,bloom)*interior;
                } else if (kind==6) {
                    float bark = noise2(local.zy*vec2(19.1,2.1)+local.xy*vec2(23.7,0.7));
                    c = mix(vec3(0.041,0.023,0.019),vec3(0.281,0.157,0.073),bark)*light;
                    c *= 0.61+0.39*smoothstep(-2.9,-1.1,local.y);
                } else if (kind<=1 && n.y>0.1) {
                    vec4 finish = awningTile(local,normal,d,shaft,extent,slope,style,pixel*depth);
                    vec2 stack = (p-chimney).xz+shaft.xz*clamp((chimney.y-p.y)/shaft.y,0.0,4.1);
                    float shadowX = abs(stack.x)-0.356;
                    float shadowZ = abs(stack.y)-0.462;
                    float occlusion = bands(max(0.0,max(shadowX,shadowZ)),0.093,px+0.031);
                    float shade = 1.0-0.71*occlusion;
                    if (kind==1) { shade *= 0.51+0.49*smoothstep(0.0,1.43,p.x-cx-halfX); }
                    shade *= 1.0-0.713*shadow;
                    c = (finish.rgb*light+vec3(1.01,0.719,0.491)*wetness*sunlight*finish.w)*shade;
                } else if (kind>=2) {
                    vec2 u = local.zy;
                    if (abs(normal.z)>0.71) { u = local.xy; }
                    c = masonry(u+vec2(0.71,2.3),1.0,px);
                    if (kind==3) { c = vec3(0.487,0.28,0.141); }
                    if (kind>=4) {
                        c = vec3(0.473,0.166,0.053)*(0.73+0.27*bands(local.y+0.089,0.038,px));
                        if (n.y>0.5) { c *= 1.0-0.93*bands(length(local.xz),0.109,px); }
                    }
                    c *= light;
                } else {
                    float span = local.z;
                    if (abs(normal.z)>0.71) { span = local.x; }
                    vec2 u = vec2(span+1.25,p.y);
                    float stone = step(0.38,h);
                    if (tile.x==0.0) { stone = side; u = vec2(span+3.75,p.y); }
                    c = house(u,stone,px);
                    float band = bands(local.y+0.269,0.111,px);
                    float cornice = bands(local.y+0.061,0.069,px);
                    c = mix(c,vec3(0.623,0.431,0.241),band);
                    c = mix(c,vec3(0.137,0.068,0.041),cornice);
                    c *= light*(0.41+0.49*smoothstep(0.0,1.62,-local.y))*(1.0-0.74*shadow);
                }
                best = vec4(c,depth);
                break;
            }
            if (edge.x < edge.y) {
                first = edge.x;
                edge.x += strideXZ.x;
                tile.x += signs.x;
            } else {
                first = edge.y;
                edge.y += strideXZ.y;
                tile.y += signs.z;
            }
        }
    }
    return mix(bg,best,skyline);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec4 bg = vec4(sky(ray),111.0);
    bg = canopy(ray,bg,0);
    bg = rooftops(eye,ray,bg);
    if (abs(ray.x)*bg.a+abs(eye.x)>6.81) { bg = stoops(eye,ray,terrace(eye,ray,bg)); }
    if (ray.y < -0.006 && eye.y+ray.y*bg.a<=0.159) {
        bg = ground(eye,ray,bg,glimmer(uv,eye,ray));
    }
    vec4 src = lanterns(eye,ray,bg);
    if (rigFov()>0.36) {
        src = mix(src,farGrove(ray,src),smoothstep(0.36,0.85,rigFov()));
    }
    return vec4(avenueVista(src.rgb,src.a,ray),src.a);
}

void main() { fragColor = draw(v_texCoord); }
