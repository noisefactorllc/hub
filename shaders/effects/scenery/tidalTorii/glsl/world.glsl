#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float tide;
uniform float dusk;
uniform float lanterns;
uniform float mist;
uniform float ripple;
uniform float weathering;
uniform float drift;
uniform sampler2D rockTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float season() { return 6.28318530718*fract(time); }
float bell(float a) { return exp(-a*a); }
float hills(vec2 q) {
    float a = noise2(q);
    vec2 v = vec2(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    float b = noise2(v+vec2(7.1,11.9));
    float c = noise2(q*4.139+vec2(3.81,2.93));
    float d = noise2(v*4.133+vec2(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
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

// The avenue is traced along its axis. A ray that looks back runs through
// the mirror image of the avenue, so heading is 1 ahead and -1 astern. All
// of this is neutral while the program view is at rest.
bool moved = false;
float heading = 1.0;
float shift = 0.0;
float already = 0.0;
float trail = 0.0;
float lift = 0.0;

float channel() { return 18.9*fract(travel)+shift; }
float waterline() { return 0.129*tide-0.071; }
vec3 eyePoint() {
    float t = season();
    return vec3(0.51*(drift-0.5)+0.097*sin(t),1.411+0.061*sin(t)+0.097*tide,0.0);
}
vec3 primary(vec2 uv) {
    float ar = resolution.x/resolution.y;
    float portrait = 1.0-smoothstep(0.61,1.33,ar);
    vec2 film = (uv-vec2(0.5))*resolution/max(min(resolution.y,resolution.x*1.032),resolution.x*0.481);
    vec2 yz = turn(vec2(film.y,0.947-0.129*portrait),-0.063-0.009*cos(season())-0.051*portrait);
    vec2 xz = turn(vec2(film.x,yz.y),eyePoint().x*0.059);
    return vec3(xz.x/xz.y,yz.x/xz.y,1.0);
}
// The axes of the original shot.
vec3 pose(vec3 v) {
    float portrait = 1.0-smoothstep(0.61,1.33,resolution.x/resolution.y);
    vec2 yz = turn(v.yz,-0.063-0.009*cos(season())-0.051*portrait);
    vec2 xz = turn(vec2(v.x,yz.y),eyePoint().x*0.059);
    return vec3(xz.x,yz.x,xz.y);
}
// Axial steps stand for the distance in the original shot. Abeam a step is
// long. Count it by its length there. The air thins out from the height of
// the rail up to a higher eye.
float paces(vec3 d) { return max(1.0,0.62*length(d)); }
float aside(vec3 d) {
    if (!moved) { return d.x; }
    return d.x/paces(d);
}
float gone(vec3 d, float z) {
    if (!moved) { return z; }
    float thin = exp(-lift/6.0);
    float air = z*thin;
    if (-d.y*z>0.001) {
        air = 6.0*(exp(-max(0.0,lift+d.y*z)/6.0)-thin)/(-d.y)+max(0.0,z+lift/d.y);
    }
    return already+air*paces(d);
}
float handed(float x) { return 2.0*step(0.0,x)-1.0; }
float wrap(float x,float y) { return x-y*floor(x/y); }
vec3 keyLight() { return normalize(vec3(0.899,0.167+0.061*dusk,0.137)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.000001));
}
// The length of the outward normal carries the surface id. All distances
// are measured along the axis of the channel, including reflected hits.
vec4 timber(vec4 hit,vec3 q,vec3 inv,vec3 size,float low,float material) {
    vec3 middle = -q*inv;
    vec3 extent = abs(inv)*size;
    vec3 a = middle-extent;
    vec3 b = middle+extent;
    float z = max(max(a.x,a.y),a.z);
    float endZ = min(min(b.x,b.y),b.z);
    if (z>=hit.w || z<=low || z>endZ) { return hit; }
    vec3 n = vec3(0.0,0.0,-1.0);
    if (z==a.y) { n = vec3(0.0,-handed(inv.y),0.0); }
    if (z==a.x) { n = vec3(-handed(inv.x),0.0,0.0); }
    return vec4(n*material,z);
}
vec4 post(vec4 hit,vec3 q,vec3 d,vec2 section,vec2 radii,float lean,float low,float material) {
    float m = (radii.y-radii.x)/(section.y-section.x);
    float r = radii.x+(q.y-section.x)*m;
    vec2 p = vec2(q.x-q.y*lean,q.z);
    vec2 v = vec2(d.x-d.y*lean,1.0);
    float a = dot(v,v)-sq(m*d.y);
    float b = dot(v,p)-r*m*d.y;
    float c = dot(p,p)-r*r;
    float delta = b*b-a*c;
    if (delta<0.0) { return hit; }
    float z = (-b-sqrt(delta))/a;
    float y = q.y+d.y*z;
    if (z>low && z<hit.w && y>=section.x && y<=section.y) {
        vec2 n = p+v*z;
        return vec4(material*normalize(vec3(n.x,-m*(r+m*d.y*z)-lean*n.x,n.y)),z);
    }
    return hit;
}
// Clip against a gently curved beam. At each end the roof sweeps
// upward. The curved upper and lower faces share the same quadratic.
vec4 lintel(vec4 hit,vec3 q,vec3 d,vec3 inv,vec3 size,float bend,float low,float material) {
    float mid = -q.x*inv.x;
    float width = size.x*abs(inv.x);
    float first = max(mid-width,-q.z-size.z);
    float stop = min(min(mid+width,-q.z+size.z),hit.w);
    if (stop<=max(first,low)) { return hit; }
    float entryX = q.x+d.x*first;
    float y = q.y+d.y*first-bend*entryX*entryX;
    if (first>low && abs(y)<=size.y) {
        vec3 normal = vec3(0.0,0.0,-1.0);
        if (first==mid-width) { normal = vec3(handed(entryX),0.0,0.0); }
        return vec4(normal*material,first);
    }
    float a = bend*d.x*d.x;
    float b = 2.0*entryX*bend*d.x-d.y;
    float side = handed(y);
    float c = side*size.y-y;
    float disc = b*b-4.0*a*c;
    if (disc<0.0) { return hit; }
    float f = -0.5*(b+handed(b)*sqrt(disc));
    float u = c/(handed(f)*max(0.0000001,abs(f)));
    float v = f/max(0.0000001,a);
    if (u<0.0 || (v>0.0 && v<u)) { u = v; }
    float z = first+u;
    if (z<=max(first,low) || z>=stop) { return hit; }
    vec3 normal = normalize(vec3(-2.0*bend*(q.x+d.x*z),1.0,0.0));
    return vec4(material*side*normal,z);
}
vec4 portals(vec3 eye,vec3 way,float near,vec4 under) {
    vec3 d = vec3(way.xy,way.z*heading);
    float low = near;
    if (moved && d.y<0.0) { low = max(low,(6.0-eye.y)/d.y); }
    vec3 inv = inverseRay(d);
    vec4 hit = under;
    float first = heading*(9.411-channel());
    first += 9.45*ceil((low-first-0.371)/9.45);
    for (int i = 0; i<12; i++) {
        float site = first+9.45*float(i);
        if (site-0.371>=hit.w) { break; }
        vec3 q = eye-vec3(0.0,0.0,site);
        vec2 center = eye.xy+site*d.xy;
        float x = abs(center.x);
        if (x>3.773+0.371*abs(d.x)) {
            if (center.x*d.x<0.0) { continue; }
            break;
        }
        if (center.y>5.957+0.371*abs(d.y)) {
            if (d.y<0.0) { continue; }
            break;
        }
        // Abeam the ray crosses the timbers well before or after this plane.
        float slack = 0.0;
        if (moved) { slack = 0.371*abs(d.y); }
        float side = handed(center.x);
        if (abs(x-1.991)<0.441+0.371*abs(d.x)) {
            vec3 root = q-vec3(2.087*side,0.0,0.0);
            hit = post(hit,root,d,vec2(-0.351,5.187),vec2(0.291,0.211),-0.033*side,low,1.0);
            if (center.y<1.421+slack) {
                hit = post(hit,root,d,vec2(-0.35,1.017),vec2(0.319,0.291),-0.033*side,low,3.0);
                hit = post(hit,root,d,vec2(0.991,1.047),vec2(0.297,0.291),-0.033*side,low,3.0);
            }
            if (center.y>4.421-slack) {
                hit = post(hit,root,d,vec2(4.931,5.137),vec2(0.289,0.309),-0.033*side,low,1.0);
            }
        }
        if (center.y>3.49-slack) {
            hit = timber(hit,q-vec3(0.0,4.251,0.0),inv,vec3(3.239,0.171,0.123),low,2.0);
            hit = timber(hit,q-vec3(0.0,4.721,0.0),inv,vec3(0.191,0.333,0.097),low,2.0);
            if (abs(x-1.947)<0.711) {
                float s = 1.947+0.291*handed(x-1.947);
                hit = timber(hit,q-vec3(s*side,4.459,0.0),inv,vec3(0.109,0.067,0.171),low,2.0);
            }
            hit = lintel(hit,q-vec3(0.0,5.057,0.0),d,inv,vec3(3.317,0.151,0.173),0.013,low,2.0);
            hit = lintel(hit,q-vec3(0.0,5.289,0.0),d,inv,vec3(3.419,0.097,0.211),0.014,low,2.0);
            hit = lintel(hit,q-vec3(0.0,5.471,0.0),d,inv,vec3(3.719,0.129,0.311),0.014,low,4.0);
        }
        if (hit.w<under.w) { break; }
    }
    return hit;
}
// Clip a ray against a course of dressed stone. The slope changes
// between courses to make the waisted shaft and flared hipped cap.
vec4 course(vec4 hit,vec3 o,vec3 d,float y,float h,float a,float b,float low,float material) {
    float dy = handed(d.y)/max(abs(d.y),0.000001);
    float rise = y*dy-o.y*dy;
    float fall = rise+h*dy;
    float start = min(rise,fall);
    float stop = min(max(rise,fall),hit.w);
    if (stop<=max(low,start)) { return hit; }
    float m = (b-a)/h;
    float radius = a+m*(o.y-y);
    vec3 normal = vec3(0.0,-handed(d.y),0.0);
    for (int i = 0; i<3; i++) {
        vec2 axis = vec2(0.0,1.0);
        if (i==1) { axis = vec2(0.8660254,0.5); }
        if (i==2) { axis = vec2(-0.8660254,0.5); }
        float p = dot(axis,o.xz);
        float v = dot(axis,d.xz);
        for (int j = 0; j<2; j++) {
            float s = 2.0*float(j)-1.0;
            float rate = s*v-m*d.y;
            float f = radius-s*p;
            float t = f*handed(rate)/max(0.000001,abs(rate));
            if (rate<0.0) {
                if (t>start) {
                    start = t;
                    normal = vec3(s*axis.x,-m,s*axis.y);
                }
            } else { stop = min(stop,t); }
        }
    }
    if (start>low && start<stop) { return vec4(normalize(normal)*material,start); }
    return hit;
}
// A bent eave rises on each hip of the lantern. Intersect the
// upturned wedges in a local frame along each corner of the roof.
vec4 eaves(vec4 under,vec3 q,vec3 d,float low) {
    vec4 hit = under;
    for (int i = 0; i<6; i++) {
        float signum = 2.0*step(3.0,float(i))-1.0;
        vec2 u = vec2(1.0,0.0);
        if (i%3==1) { u = vec2(0.5,0.8660254); }
        if (i%3==2) { u = vec2(-0.5,0.8660254); }
        u *= signum;
        vec2 v = vec2(-u.y,u.x);
        float f = dot(d.xz,u);
        float g = dot(d.xz,v);
        float x = dot(q.xz,u)-0.421;
        float y = q.y-1.901-0.431*x;
        vec3 pos = vec3(x,y,dot(q.xz,v));
        vec3 rate = vec3(f,d.y-0.431*f,g);
        vec4 face = timber(hit,pos,inverseRay(rate),vec3(0.079,0.023,0.051),low,5.0);
        if (face.w<hit.w) {
            vec2 normal = u*(face.x-0.431*face.y)+v*(-5.0*handed(g)*step(0.1,abs(face.z)));
            hit = vec4(5.0*normalize(vec3(normal.x,face.y,normal.y)),face.w);
        }
    }
    return hit;
}
vec4 lantern(vec4 under,vec3 origin,vec3 ray,vec3 inverseDir,float low) {
    vec3 q = vec3(origin.x,origin.y*0.939,origin.z);
    vec3 d = vec3(ray.x,ray.y*0.939,ray.z);
    vec3 inv = vec3(inverseDir.x,inverseDir.y/0.939,inverseDir.z);
    float y = q.y-q.z*d.y;
    float stretch = 0.517*abs(d.y);
    vec4 hit = under;
    if (y<0.719+stretch) {
        hit = timber(hit,q-vec3(0.0,0.269,0.0),inv,vec3(0.321,0.201,0.321),low,5.0);
        hit = course(hit,q,d,0.463,0.147,0.311,0.301,low,5.0);
        hit = course(hit,q,d,0.603,0.081,0.289,0.217,low,5.0);
    }
    if (y>0.619-stretch && y<1.473+stretch) {
        hit = course(hit,q,d,0.677,0.311,0.211,0.131,low,5.0);
        hit = course(hit,q,d,0.981,0.291,0.131,0.171,low,5.0);
        hit = course(hit,q,d,1.261,0.091,0.161,0.289,low,5.0);
        hit = course(hit,q,d,1.347,0.107,0.291,0.293,low,5.0);
    }
    if (y>1.409-stretch && y<1.839+stretch) {
        hit = timber(hit,q-vec3(0.0,1.601,0.0),inv,vec3(0.189,0.161,0.189),low,6.0);
    }
    if (y>1.69-stretch) {
        if (y<1.991+stretch && y>1.811-stretch) { hit = eaves(hit,q,d,low); }
        hit = course(hit,q,d,1.757,0.061,0.251,0.311,low,5.0);
        hit = course(hit,q,d,1.811,0.063,0.361,0.419,low,5.0);
        hit = course(hit,q,d,1.871,0.089,0.419,0.233,low,5.0);
        hit = course(hit,q,d,1.957,0.157,0.239,0.091,low,5.0);
        hit = course(hit,q,d,2.111,0.059,0.069,0.101,low,5.0);
        hit = course(hit,q,d,2.161,0.071,0.101,0.083,low,5.0);
        hit = course(hit,q,d,2.227,0.061,0.083,0.009,low,5.0);
    }
    if (hit.w<under.w) {
        hit = vec4(length(hit.xyz)*normalize(hit.xyz*vec3(1.0,0.939,1.0)),hit.w);
    }
    return hit;
}
vec4 lampRow(vec3 eye,vec3 d,float low,vec4 under,float s,float x) {
    float v = max(0.000001,abs(d.x));
    float first = max(low,(x-0.551)/v);
    float stop = min(under.w,(x+0.551)/v);
    if (stop<=first) { return under; }
    float anchor = heading*(5.693-channel());
    float pitch = 2.3625;
    float site = anchor+pitch*ceil((first-0.551-anchor)/pitch);
    vec3 inv = inverseRay(d);
    for (int i = 0; i<42; i++) {
        float z = site+float(i)*pitch;
        if (z>stop+0.551) { break; }
        float y = eye.y+d.y*z;
        if (y>2.501+0.551*abs(d.y)) {
            if (d.y<0.0) { continue; }
            break;
        }
        if (y<0.051-0.551*abs(d.y)) { continue; }
        vec3 q = eye-vec3(4.191*s,0.0,z);
        vec4 hit = lantern(under,q,d,inv,low);
        if (hit.w<under.w) { return hit; }
    }
    return under;
}
vec4 avenue(vec3 eye,vec3 way,float near,vec4 under) {
    vec3 d = vec3(way.xy,way.z*heading);
    float low = near;
    if (moved && d.y<0.0) { low = max(low,(2.52-eye.y)/d.y); }
    float s = handed(d.x);
    vec4 hit = under;
    // An eye outside the avenue meets the near row first.
    for (int i = moved ? 0 : 1; i<2; i++) {
        float side = s;
        float x = 4.191-s*eye.x;
        if (i==0) {
            side = -s;
            x = -4.191-s*eye.x;
        }
        hit = lampRow(eye,d,low,hit,side,x);
    }
    return hit;
}
// A shelf of wind-sheared cloud with a lit underside, above the
// tree line on successively more distant promontories.
vec3 duskSky(vec3 d) {
    vec3 ray = normalize(d);
    float x = ray.x;
    float y = max(0.0,ray.y);
    float east = smoothstep(-0.231,0.731,x);
    float rim = bell((y-0.093)*5.317)*east;
    vec3 pale = mix(vec3(0.119,0.119,0.181),vec3(0.29,0.217,0.231),east);
    vec3 base = mix(pale,vec3(0.033,0.047,0.101),smoothstep(0.031,0.589,y));
    vec3 sky = base+vec3(1.121,0.407,0.053)*rim*(0.49+dusk);
    vec2 driftUV = vec2(cos(season()),sin(season()));
    vec2 coord = ray.xz/(0.067+y)+0.133*driftUV;
    float cloud = hills(coord*vec2(1.11,1.871));
    float curl = hills(coord*vec2(2.31,4.79)+vec2(0.47*cloud)-0.193*driftUV);
    float fine = noise2(coord*vec2(11.391,31.713)+vec2(3.191*curl));
    float v = 0.591*cloud+0.329*curl+0.08*fine;
    float amount = smoothstep(0.471,0.719,v)*smoothstep(0.031,0.171,y);
    sky *= 1.0-0.291*amount*(1.0-0.611*smoothstep(0.241,0.491,y));
    sky += vec3(0.279,0.131,0.071)*bell((y-0.173)*5.771)*(0.29+east)*(0.29+cloud)*(1.0-0.57*amount);
    sky += vec3(0.067,0.029,0.017)*bell((v-0.439)*17.1)*bell((y-0.17)*7.731)*(east+0.11);
    if (y>0.211) { return sky; }
    float angle = atan(d.x,1.0);
    float aa = 1.0/resolution.y;
    if (moved) {
        // Astern the same shores close the bay, mirrored at the beam.
        angle = atan(d.x,abs(d.z));
        aa *= rigFov();
    }
    for (int i = 0; i<4; i++) {
        float k = float(i);
        float az = angle+eyePoint().x*(0.00051+k*0.00197);
        float t = az*9.31+17.31*k;
        float vPeak = hills(vec2(t,7.31+k));
        float headland = smoothstep(0.291+0.097*k,0.781,abs(az));
        float peak = max(0.001,0.021-0.011*k+0.069*(vPeak-0.391));
        peak += headland*(0.047+0.097*(vPeak-0.5)-0.011*k);
        peak += 0.014*(noise2(vec2(t*4.49,2.11))-0.5);
        float leaf = 0.0;
        if (i==3) {
            peak = mix(-0.071,0.079,smoothstep(0.437,0.773,-az))+0.071*(vPeak-0.5);
            peak += 0.011*noise2(vec2(71.1*az,1.7));
            float crown = 0.011*noise2(vec2(169.0*az,93.0));
            peak += crown+0.007*noise2(vec2(391.9*az,71.7));
            vec2 slope = vec2(az*83.0,(y-0.01*az)*109.0);
            leaf = hills(slope+vec2(0.61,0.77));
        }
        float tree = smoothstep(-aa,aa,peak-ray.y);
        vec3 ridge = mix(vec3(0.133,0.103,0.159),vec3(0.011,0.013,0.021),k*0.333);
        ridge += vec3(0.137,0.077,0.041)*(east*(1.0-0.237*k));
        ridge *= 0.81+0.31*vPeak;
        ridge += vec3(0.097,0.083,0.051)*leaf*leaf*leaf*headland;
        ridge += vec3(0.171,0.093,0.063)*bell(y*43.1)*(0.27+east)*sat(1.0-0.219*k);
        sky = mix(sky,ridge,tree);
    }
    return sky;
}
vec3 saltyAir(vec3 color,vec3 d,float z) {
    float haze = 1.0-exp(-max(0.0,z-4.7)*(0.006+0.013*mist));
    vec3 air = mix(vec3(0.071,0.061,0.091),vec3(0.279,0.179,0.147),sat(aside(d)+0.511));
    return mix(color,air,haze);
}
// Advected swell and short wind ripples. Each wave fits a whole
// number of cycles into the channel. Attenuate the short wavelengths
// first with distance and retain concentric waves around the piers.
vec3 waves(vec3 p,float away) {
    float x = p.x;
    float z = p.z+channel();
    float t = season();
    float k = (6.28318530718/18.9)*z;
    float a = (0.0039+0.0091*ripple)*(0.81+0.379*tide);
    float swell = sin(2.371*x+6.0*k-t)+0.611*cos(-3.731*x+11.0*k+2.0*t);
    float wind = sin(x*5.19+23.0*k+swell-3.0*t)+0.531*sin(x*7.711-49.0*k+swell+t);
    float fade = 1.0/(1.0+0.0093*away*away);
    float shortWave = sin(x*17.131+117.0*k+2.11*wind-4.0*t)+0.791*sin(x*21.131-177.0*k+wind+5.0*t);
    float capillary = cos(31.71*x+293.0*k+1.91*shortWave-5.0*t);
    vec2 slope = vec2(0.49*swell-0.419*wind,0.43*swell+0.729*wind);
    slope += vec2(shortWave*0.49+0.411*capillary,0.79*shortWave+0.49*capillary)*fade;
    slope *= a/(1.0+0.0031*away*away);
    // Wind on the exposed water breaks the long reflections into fine scales.
    vec2 gust = vec2(4.71*sin(k)+x*4.11,4.71*cos(k)+0.931*cos(t));
    float gusts = noise2(gust);
    float weave = noise2(gust*vec2(2.71,4.71)+vec2(wind,shortWave));
    float crest = sin(73.17*x+419.0*k+9.1*weave-7.0*t);
    slope += a*fade*vec2(weave-0.5,crest+0.731*capillary)*(0.23+gusts);
    vec2 fromPost = vec2(abs(p.x)-2.087,wrap(z-9.411+4.725,9.45)-4.725);
    float r = length(fromPost);
    if (r<1.931) {
        float ring = 0.061*cos(21.19*r-3.0*t+wind*0.17)+0.033*sin(43.73*r-5.0*t);
        float envelope = (1.0-smoothstep(0.291,1.931,r))*(0.43+tide);
        slope -= fromPost*vec2(handed(x),1.0)*(envelope*ring*fade/max(0.29,r));
    }
    return normalize(vec3(slope.x,1.0,slope.y));
}
// Integrate the broad lobe of the lantern reflection separately
// from the sharp mirror. Vary its width with ripples and distance.
float lanternGlint(vec3 p,vec3 r,float away) {
    if (abs(p.x)<1.19 || abs(p.x)>3.09 || away>37.0) { return 0.0; }
    float x = 4.191*handed(p.x)-p.x;
    float y = 1.701-p.y;
    float base = heading*(5.693-channel()-p.z);
    float dz = abs(x)/max(0.001,abs(r.x));
    float site = base+2.3625*floor((dz-base+1.18125)/2.3625);
    float glow = 0.0;
    for (int i = 0; i<3; i++) {
        float gap = site+2.3625*(float(i)-1.0);
        float f = 0.141+0.017*gap;
        if (gap>0.41) {
            float across = (x-gap*r.x)/f;
            float up = (y-gap*r.y)/(f+gap*(0.019+0.061*ripple));
            glow += bell(across)*bell(up)/(1.0+gap*0.079);
        }
    }
    return glow*smoothstep(1.191,1.719,abs(p.x))*(1.0-smoothstep(2.77,3.09,abs(p.x)))*(1.0-smoothstep(27.0,37.0,away));
}
// Interlocking calcareous rings with recessed apertures around the
// tide line. Filter each scale against its projected pixel footprint.
vec3 oysters(vec2 st,float footprint) {
    vec2 uv = st*vec2(37.71,31.97);
    vec2 center = floor(uv);
    float dist = 3.0;
    float lit = 0.0;
    float value = 0.0;
    for (int i = 0; i<9; i++) {
        vec2 id = center+vec2(float(i%3)-1.0,float(i/3)-1.0);
        float a = hashCell(ivec2(id));
        float b = hashCell(ivec2(id+vec2(37.0,9.0)));
        vec2 delta = uv-id-vec2(0.159)-vec2(a,b)*0.671;
        float r = length(delta)/(0.251+0.381*b);
        if (r<dist) {
            dist = r;
            value = a;
            lit = sat(0.417+dot(delta,vec2(1.37,0.491)));
        }
    }
    float edge = 0.091+26.0*footprint;
    float shell = (1.0-smoothstep(0.911-edge,0.991+edge,dist))*smoothstep(0.21-edge,0.33+edge,dist);
    float rim = bell((dist-0.43)/(0.107+edge));
    vec3 bone = mix(vec3(0.037,0.029,0.017),vec3(0.171,0.179,0.163),value);
    vec3 outCol = vec3(0.004,0.006,0.003)+bone*(shell*lit+0.291*rim);
    return mix(outCol,vec3(0.031,0.039,0.033),smoothstep(0.009,0.039,footprint));
}
vec3 lacquer(vec3 p,vec3 n,vec3 d,float id,float joint,float axial,float f,float wind) {
    float side = handed(p.x);
    float angle = atan(abs(p.x)-2.087+0.033*p.y,-joint)+wind;
    float mark = wrap(floor((axial-9.411+4.725)/9.45),2.0);
    vec2 uv = vec2(p.x,p.y+0.13*joint);
    if (id==1.0 || id==3.0) { uv = vec2(p.y,angle*0.291); }
    if (id==1.0 || id==3.0) { uv.x += 1.37*side; }
    uv.y += 0.271*mark;
    float sag = hills(uv*vec2(2.31,5.19));
    uv.y += 0.0091*sag;
    float grain = hills(uv*vec2(1.91,21.39));
    float chip = hills(uv*vec2(7.91,39.19));
    float fiber = noise2(uv*vec2(7.31,117.0)+vec2(1.39*grain));
    float visibility = 1.0-smoothstep(0.0071,0.031,f);
    float fissure = (1.0-smoothstep(0.033,0.167,abs(fract(37.19*uv.y+0.29*grain)-0.5)))*smoothstep(0.53,0.631,sag);
    float ring = min(abs(p.y-4.247),abs(p.y-5.11));
    float age = weathering*(0.119+0.079*bell(ring*4.13)+0.091*bell((p.y-1.03)*2.0));
    float wear = smoothstep(0.821,0.929,chip+age+0.061*fiber);
    float wood = sat(0.091+0.37*sag+0.371*grain+0.24*visibility*(fiber-0.5));
    vec3 c = mix(vec3(0.069,0.006,0.0029),vec3(0.213,0.029,0.013),wood);
    c = mix(c,vec3(0.077,0.043,0.027),wear);
    c *= 1.0-0.417*visibility*fissure;
    vec3 sun = keyLight();
    float key = sat(dot(n,sun));
    float contact = 1.0;
    if (id==1.0) {
        float split = fract(uv.y*9.19+0.093*sag+0.037*chip+0.019*fiber)-0.5;
        float dark = (1.0-smoothstep(0.003,0.021+f*7.71,abs(split)))*smoothstep(0.31,0.673,grain);
        float pale = bell((split-0.061)*39.1)*smoothstep(0.47,0.69,sag);
        c = mix(c,vec3(0.131,0.113,0.091),visibility*pale*0.719);
        c *= 1.0-0.961*visibility*dark;
        contact = 0.541+0.459*smoothstep(0.0,0.239,ring);
        contact *= 0.711+0.289*smoothstep(1.031,1.991,p.y);
    }
    if (id>=2.5) { c = vec3(0.013,0.013,0.017)*(0.37+grain); }
    if (id==3.0 && p.y<0.747) {
        float cover = 1.0-smoothstep(0.179,0.529,p.y-waterline()-0.917*(sag-0.481)+0.171*(fiber-0.5));
        float patchy = smoothstep(0.221,0.491,grain+0.53*(fiber-0.5));
        c = mix(c*0.491,oysters(uv,f),cover*patchy);
    }
    if (id==4.0) {
        float edge = abs(p.y-5.471-0.014*p.x*p.x);
        float weld = bell((fract(1.91*p.x+0.5)-0.5)*47.0);
        c += vec3(0.063,0.061,0.059)*(0.19+grain)*bell((edge-0.113)*61.0);
        c *= 0.61+0.79*chip+0.461*visibility*weld;
    }
    vec3 light = vec3(0.41,0.473,0.571)+vec3(1.17,0.691,0.351)*key;
    vec3 gloss = vec3(0.059,0.039,0.027)*pow(sat(dot(reflect(normalize(d),n),sun)),13.17);
    return (c*light+gloss)*contact*(0.311+0.689*smoothstep(-0.97,0.0,n.y));
}
vec3 granite(vec3 p,vec3 n,vec3 d,float z,float rockID) {
    // Project in the dominant plane to retain the grain down the steep faces.
    // Centre the wrap on this rock so a seam cannot cross a face.
    float key = wrap(rockID-7.0,24.0);
    float site = 5.693+0.7875*key;
    float along = wrap(p.z+channel()-site+9.45,18.9)-9.45+0.917*rockID;
    vec2 uv = vec2(p.x+0.37*p.y,along+0.37*p.y);
    if (abs(n.x)>max(abs(n.z),abs(n.y))) { uv.x = p.y+0.37*p.x; }
    if (abs(n.z)>max(abs(n.x),abs(n.y))) { uv.y = p.y+0.37*along; }
    uv *= vec2(4.17,4.91);
    float clod = hills(uv);
    float flake = hills(uv*7.71+vec2(clod));
    float pores = mix(noise2(uv*31.91),0.51,smoothstep(6.1,23.0,z));
    float soaked = 1.0-smoothstep(0.021,0.111,p.y-waterline()-0.091*flake);
    vec3 normal = normalize(n+vec3(clod-0.5,pores-0.5,flake-0.5)*0.719);
    float sun = sat(dot(normal,keyLight()));
    float sky = sat(0.5+0.5*normal.y);
    float moss = smoothstep(0.591,0.719,clod+0.37*(flake-0.5)+0.131*normal.y-0.071*soaked);
    vec3 color = mix(vec3(0.037,0.031,0.029),vec3(0.027,0.031,0.013),moss);
    color *= (0.23+1.17*flake+0.711*(pores-0.5))*(0.129+0.517*sky+0.513*sun);
    vec3 reflected = reflect(normalize(d),normal);
    float glint = pow(sat(dot(keyLight(),reflected)),29.0);
    float damp = 1.0-0.83*moss;
    float sheen = bell((reflected.y-0.217)*6.391);
    color += damp*sheen*vec3(0.043,0.037,0.031)*(0.49+0.81*flake)*(0.141+0.857*soaked);
    color += soaked*vec3(0.259,0.19,0.147)*(glint+0.271*pow(sat(1.0+dot(n,normalize(d))),3.1));
    float lampZ = wrap(p.z+channel()-5.693+1.18125,2.3625)-1.18125;
    float pool = bell(1.51*(abs(p.x)-4.191))*bell(1.39*lampZ);
    color += vec3(0.019,0.009,0.003)*sat(normal.y)*pool*lanterns*(0.57+flake);
    return color*(0.57+0.43*smoothstep(0.0,0.17,p.y-waterline()));
}
vec3 archColor(vec3 p,vec3 n,float id,vec3 d,float z) {
    vec3 sun = keyLight();
    float lit = sat(dot(n,sun));
    if (id>6.5) { return granite(p,n,d,gone(d,z),id); }
    float axial = p.z+channel();
    float end = wrap(axial-9.411+4.725,9.45)-4.725;
    float side = handed(p.x);
    float under = 1.0-smoothstep(0.139,0.317,p.y);
    float f = max(0.001,z/resolution.y);
    if (moved) { f = max(0.001,rigFov()*(trail+z*paces(d))/resolution.y); }
    vec3 c = vec3(0.0);
    if (id<4.5) {
        // The wood grain meets itself at the back of the post.
        float a = atan(abs(p.x)-2.087+0.033*p.y,-end);
        float back = 0.0;
        if (moved && (id==1.0 || id==3.0)) { back = smoothstep(2.86,3.1415927,abs(a)); }
        for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
            if (i==0 || back>0.0) {
                float seam = 0.0;
                if (i==1) { seam = -6.28318530718*handed(a); }
                vec3 coat = lacquer(p,n,d,id,end,axial,f,seam);
                if (i==1) { coat = mix(c,coat,0.5*back); }
                c = coat;
            }
        }
    } else {
        float localZ = wrap(axial-5.693+1.18125,2.3625)-1.18125;
        vec3 q = vec3(p.x-4.191*side,p.y*0.939,localZ);
        vec2 surface = vec2(q.x,q.z);
        if (abs(n.y)<0.731) { surface = vec2(n.z*q.x-n.x*q.z,q.y); }
        surface += vec2(3.19,1.71)*side;
        float fleck = hills(surface*19.71);
        float stain = hills(surface*3.71+vec2(3.27*side));
        float pits = mix(noise2(surface*71.7),0.5,smoothstep(0.007,0.043,f));
        c = vec3(0.057,0.049,0.041)*(0.487+0.611*fleck);
        c *= vec3(0.711,0.779,0.881)+vec3(1.391,0.931,0.679)*lit;
        c = mix(c,vec3(0.019,0.023,0.011)*(0.61+lit),smoothstep(0.581,0.819,stain+0.511*(fleck-0.5)+0.127*sat(n.y)));
        float lip = min(abs(q.y-1.327),abs(q.y-0.671));
        float crease = (1.0-0.51*bell(lip*31.91))*(0.73+0.27*smoothstep(0.19,0.47,q.y));
        c *= (0.641+0.671*pits)*crease;
        c *= 0.361+0.639*smoothstep(-0.931,-0.091,n.y);
        c += vec3(0.097,0.033,0.009)*(0.341+lanterns)*bell((q.y-1.591)*4.19)*sat(n.y*handed(1.59-q.y));
        if (id==6.0) {
            float u = max(abs(n.z*q.x),abs(n.x*q.z));
            float v = abs(q.y-1.601);
            float edge = min(0.097-u,0.117-v);
            float bars = abs(u-0.039);
            float paper = smoothstep(-f,f,edge)*smoothstep(0.006-f,0.006+f,bars);
            float glow = bell(8.37*u)*bell(8.97*(q.y-1.579));
            vec3 amber = mix(vec3(0.379,0.091,0.017),vec3(1.391,0.541,0.171),glow)*(0.21+lanterns);
            amber *= 0.931+0.151*fleck;
            c = mix(c*0.31,amber,paper);
        }
    }
    return c*(1.0-0.49*under);
}
vec4 shoal(vec3 eye,vec3 d,float low,vec4 under,float s,float inner,float outer) {
    float dx = max(0.000001,abs(d.x));
    float first = max(low,inner/dx);
    float stop = min(under.w,outer/dx);
    if (stop<=first) { return under; }
    if (min(eye.y+d.y*first,eye.y+d.y*stop)>0.611) { return under; }
    vec4 best = under;
    float pitch = 0.7875;
    float anchor = heading*(5.693-channel());
    int base = int(ceil((first-anchor-1.131)/pitch));
    int bank = 0;
    if (s>0.0) { bank = 3; }
    for (int j = 0; j<88; j++) {
        int row = base+j;
        float center = anchor+float(row)*pitch;
        if (center-0.819>=min(stop,best.w)) { break; }
        int key = (int(heading)*row+960)%24;
        for (int layer = 0; layer<3; layer++) {
            vec4 b = texelFetch(rockTex,ivec2(key,layer+bank),0);
            vec3 root = vec3(b.x*s,-0.073,center+heading*b.y);
            vec3 scale = vec3(b.z,b.z*b.w,b.z*0.939);
            vec3 q = (eye-root)/scale;
            vec3 v = d/scale;
            float t = -dot(q,v)/dot(v,v);
            vec3 c = q+v*t;
            float disc = 1.0-dot(c,c);
            if (disc<=0.0) { continue; }
            float reach = sqrt(disc/dot(v,v));
            float z = t-reach;
            if (z>=best.w) { continue; }
            // Intersect the ellipsoid with the bedding plane and its
            // fractures. Clip both ends, so the cracks open in reflection.
            float top = 0.51+0.371*fract(b.x*37.19);
            if (layer==0 && key%3==0) { top = 0.819; }
            float stopZ = min(best.w,t+reach);
            vec3 n = c-v*reach;
            vec2 face = vec2(0.871,0.491);
            if (key%2==1) { face = vec2(0.619,-0.781); }
            float shape = fract(b.x*11.31+b.y*13.91);
            for (int i = 0; i<5; i++) {
                vec3 plane = vec3(0.73*(shape-0.5),1.0,heading*(b.z-0.511)*1.39);
                float h = top;
                if (i!=0) {
                    shape = fract(shape*3.71+0.117);
                    plane = vec3(face.x,0.19+0.571*shape,heading*face.y);
                    h = 0.649+0.263*fract(b.z*97.1+shape);
                    if (layer==0 && key%3==0) { h += 0.163; }
                    face = vec2(-face.y,face.x);
                }
                float slope = dot(plane,v);
                float cut = (h-dot(q,plane))*handed(slope)/max(0.000001,abs(slope));
                if (slope>=0.0) { stopZ = min(stopZ,cut); }
                if (slope<0.0 && cut>z) {
                    n = plane;
                    z = cut;
                }
            }
            if (z<stopZ && z>low) {
                float rockID = float(7+key+24*layer);
                best = vec4(rockID*normalize(n/scale),z);
            }
        }
    }
    return best;
}
vec4 stones(vec3 eye,vec3 way,float near,vec4 under) {
    vec3 d = vec3(way.xy,way.z*heading);
    float low = near;
    if (moved && d.y<0.0) { low = max(low,(0.63-eye.y)/d.y); }
    float s = handed(d.x);
    vec4 hit = under;
    if (moved) { hit = shoal(eye,d,low,hit,-s,-5.261-s*eye.x,-2.471-s*eye.x); }
    return shoal(eye,d,low,hit,s,2.471-s*eye.x,5.261-s*eye.x);
}
// Integrate a shallow layer of sea smoke between the rocks, including
// the warm light where a wisp crosses the lantern path.
vec3 steam(vec3 color,vec3 origin,vec3 d,float near,float stop) {
    float low = near;
    float pace = 1.0;
    if (moved) {
        // A high eye looks for the smoke below the height of the rail.
        pace = paces(d);
        if (d.y<0.0) { low = max(low,lift/(-d.y)); }
    }
    float reach = min(stop,low+51.0/pace);
    float depth = reach-low;
    if (depth<0.01 || min(origin.y+d.y*low,origin.y+d.y*reach)>0.97) { return color; }
    float t = season();
    float vapor = 0.0;
    float warmth = 0.0;
    float interval = 0.2*depth*pace;
    for (int i = 0; i<5; i++) {
        float u = (float(i)+0.61)*0.2;
        float z = low+depth*u*(2.0-u);
        vec3 p = origin+z*d;
        float a = (6.28318530718/18.9)*(p.z+channel());
        vec2 curl = vec2(1.91*sin(a),2.171*cos(a));
        vec2 q = curl+vec2(1.181*p.x+0.27*cos(t),3.79*p.y+0.173*sin(t));
        float n = noise2(q);
        float nearBank = bell((abs(p.x)-3.19)*1.17);
        float up = max(0.0,p.y-waterline());
        float mask = bell((up-0.171*n)*(4.69-1.39*nearBank));
        float detail = noise2(q*vec2(4.79,2.191)+vec2(0.73*n+0.371*sin(t)));
        float wisp = mask*smoothstep(0.379,0.819,0.69*n+0.31*detail);
        float v = 2.0*(1.0-u)*interval*wisp*(0.139+1.321*nearBank)*smoothstep(3.9,7.1,gone(d,z));
        vapor += v;
        warmth += v*nearBank;
    }
    vec3 glow = vec3(0.431,0.319,0.319)+vec3(0.161,0.071,0.019)*lanterns*warmth/max(vapor,0.01);
    return mix(color,glow,1.0-exp(-0.191*mist*vapor));
}
// The colour, and how far away it is.
vec4 scene(vec3 eye,vec3 d,float low,float top,float fog,bool sky) {
    vec4 hit = portals(eye,d,low,vec4(0.0,0.0,0.0,top));
    hit = avenue(eye,d,low,hit);
    hit = stones(eye,d,low,hit);
    vec4 seen = vec4(0.0,0.0,0.0,top);
    if (hit.w<top) {
        float id = floor(length(hit.xyz)+0.5);
        vec3 n = normalize(vec3(hit.xy,heading*hit.z));
        vec3 c = archColor(eye+d*hit.w,n,id,d,hit.w);
        seen = vec4(steam(saltyAir(c,d,gone(d,hit.w)),eye,d,fog,hit.w),hit.w);
    } else if (sky) {
        seen = vec4(duskSky(d),top);
    }
    return seen;
}
vec4 draw(vec2 uv) {
    vec3 eye = eyePoint();
    vec3 d = primary(uv);
    float low = 0.001;
    float far = 97.0;
    float veil = 0.0;
    if (rigChanged()) {
        moved = true;
        float railY = eye.y;
        float portrait = 1.0-smoothstep(0.61,1.33,resolution.x/resolution.y);
        vec2 film = (uv-vec2(0.5))*resolution/max(min(resolution.y,resolution.x*1.032),resolution.x*0.481);
        vec3 right = pose(vec3(1.0,0.0,0.0));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 ahead = cross(right,up);
        eye = rigOrigin(eye,right,up,ahead,3.2);
        vec3 ray = rigDirection(normalize(pose(vec3(film*rigFov(),0.947-0.129*portrait))),right,up,ahead);
        if (eye.y<waterline()+0.004) { return vec4(0.011,0.012,0.017,1.0); }
        shift = eye.z;
        eye.z = 0.0;
        heading = handed(ray.z);
        d = vec3(ray.xy/max(0.0001,abs(ray.z)),heading);
        low = 0.001/length(d);
        // From higher up the bay melts into its horizon instead of ending
        // at an edge.
        lift = max(0.0,eye.y-railY);
        far = 97.0/paces(d)+lift/max(0.02,-d.y);
        veil = smoothstep(0.0,3.0,lift);
    }
    float t = min(far,(eye.y-waterline())/max(0.0001,-d.y));
    vec3 mistCol = mix(vec3(0.071,0.061,0.091),vec3(0.279,0.179,0.147),sat(aside(d)+0.511));
    // The view and the three rays that the water mirrors meet the avenue by
    // the same call. Direct3D would write out a loop whose length it knows.
    bool sea = t<far;
    vec3 p = eye+d*t;
    float away = t;
    if (moved) { away = t*paces(d); }
    vec3 n = vec3(0.0,1.0,0.0);
    vec3 r = d;
    float width = 0.0;
    float left = 97.0;
    bool plain = false;
    float height = lift;
    vec4 seen = vec4(0.0);
    vec3 image = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        if (i==0 || !plain || i==2) {
            vec3 root = eye;
            vec3 ray = d;
            float start = low;
            float stop = t;
            float fog = low;
            if (sea) { fog = 0.0; }
            if (i>0) {
                ray = r+vec3(0.523*width,1.31*width,0.0)*(float(i)-2.0);
                ray.y = max(0.001,ray.y);
                root = p-t*ray;
                start = t+0.0001;
                stop = 97.0;
                if (moved) {
                    root = vec3(p.xy,0.0);
                    start = 0.0001/length(ray);
                    stop = left/paces(ray);
                }
                fog = start;
            }
            vec4 c = scene(root,ray,start,stop,fog,i>0 || !sea);
            if (i>0) {
                float weight = 0.291;
                if (i==2) { weight = 0.418; }
                if (plain) { weight = 1.0; }
                image += weight*c.rgb;
            } else {
                seen = c;
                if (!sea || c.w<t) { break; }
                n = waves(p,away);
                vec3 reflection = reflect(d,n);
                float along = max(0.0001,heading*reflection.z);
                r = vec3(reflection.x,max(0.001,reflection.y),heading*along)/along;
                // Integrate the reflected edge over a small anisotropic footprint.
                width = 0.0021+0.0047*ripple+0.0037*smoothstep(3.0,15.0,away);
                if (moved) {
                    // Start the image at the water. The path to it still counts.
                    already = gone(d,t);
                    left = max(9.0,97.0-already);
                    trail = away;
                    shift += p.z;
                    width *= paces(r);
                }
                // From steeply above the image is faint. One ray will do.
                plain = moved && dot(normalize(d),n)<-0.54;
                lift = 0.0;
            }
        }
    }
    if (!sea) {
        if (veil>0.0 && d.y<0.0) { seen = mix(seen,vec4(mistCol,0.0),veil*smoothstep(0.0,0.02,-d.y/length(d))*smoothstep(0.55,1.0,seen.a/far)); }
        return vec4(seen.rgb,1.0);
    }
    if (seen.w<t) {
        vec3 c = seen.rgb;
        if (veil>0.0) { c = mix(c,mistCol,veil*smoothstep(0.55,1.0,seen.w/far)); }
        return vec4(c,1.0);
    }
    if (moved) {
        already = 0.0;
        trail = 0.0;
        shift -= p.z;
        lift = height;
    }
    float fresnel = 0.131+0.861*pow(sat(1.0+dot(normalize(d),n)),3.719);
    vec3 deep = mix(vec3(0.023,0.023,0.029),vec3(0.039,0.037,0.033),sat(0.49+aside(d)));
    float rough = sat(23.7*abs(n.z)+19.1*abs(n.x));
    deep += vec3(0.027,0.023,0.019)*rough;
    vec3 water = mix(deep,image,fresnel);
    float line = lanternGlint(p,r,away)*(0.57+0.63*rough)*lanterns;
    water += vec3(0.107,0.043,0.013)*line;
    float spec = pow(sat(dot(n,normalize(normalize(vec3(0.39,0.167,1.0))-normalize(d)))),291.0);
    water += vec3(0.131,0.073,0.031)*spec;
    water = steam(saltyAir(water,d,gone(d,t)),eye,d,0.0,t);
    if (veil>0.0) { water = mix(water,mistCol,veil*smoothstep(0.55,1.0,t/far)); }
    return vec4(water,1.0);
}

void main() { fragColor = draw(v_texCoord); }
