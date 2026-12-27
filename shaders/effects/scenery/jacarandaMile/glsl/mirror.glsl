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

float bands(float d, float r, float aa) {
    return 1.0-smoothstep(max(0.0,r-aa),r+aa,abs(d));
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

vec4 draw(vec2 uv) {
    vec3 ray = viewRay(uv)*vec3(1.0,-1.0,1.0);
    if (ray.y < 0.0) { return vec4(0.0); }
    vec4 bg = vec4(sky(ray),111.0);
    return lanterns(camera()*vec3(1.0,-1.0,1.0),ray,canopy(ray,bg,1));
}

void main() { fragColor = draw(v_texCoord); }
