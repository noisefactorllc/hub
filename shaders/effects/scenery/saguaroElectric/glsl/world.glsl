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
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D basinTex;
uniform sampler2D bedTex;
uniform sampler2D tilesTex;
uniform sampler2D budsTex;
uniform sampler2D ribsTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float flash() {
    float t = tau();
    float a = pow(sat(0.5+0.5*cos(t)),41.0);
    float b = pow(sat(0.5+0.5*cos(t-2.74)),74.0);
    float c = pow(sat(0.5+0.5*cos(t-4.22)),35.0);
    return (a+0.83*b+0.51*c)*lightning;
}
vec3 camera() {
    float t = tau();
    float x = 1.61*(travel-0.5)+0.067*sin(2.0*t);
    float z = 1.88*(approach-0.5)+0.118*cos(3.0*t);
    return vec3(x,0.653+1.52*altitude+0.027*sin(3.0*t),z);
}
vec3 viewRay(vec2 uv) {
    float t = tau();
    float up = 1.0-smoothstep(0.56,1.43,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    p = turn(p,0.019*sin(2.0*t)-0.016*sin(t));
    vec2 yz = turn(vec2(p.y,0.971-0.289*up),0.032+0.088*altitude-0.014*cos(3.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.19*(travel-0.5)-0.026*sin(t)-0.102*up);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
vec3 heading() {
    float angle = 0.19*(travel-0.5)-0.026*sin(tau());
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 steer(vec3 ray) {
    vec3 h = heading();
    return rigDirection(ray,vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h);
}
vec3 station() {
    vec3 h = heading();
    return rigOrigin(camera(),vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h,5.0);
}
// Widen the far end of the fan for panoramic lenses.
float fanSlope() {
    return 0.0042+0.00284*max(0.0,resolution.x/resolution.y*rigFov()-1.86);
}
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
// The bed is a logarithmic fan. Rotate its axes under the eye,
// but sample relief and moisture at their world positions.
vec2 terrainAxis() {
    vec3 f = steer(vec3(0.0,0.0,1.0));
    vec3 u = steer(vec3(0.0,1.0,0.0));
    vec2 h = f.xz-f.y*u.xz;
    if (dot(h,h)<0.000001) { return vec2(0.0,1.0); }
    return normalize(h);
}
float reach() {
    return 1.0+max(station().y-4.0,0.0)*0.125;
}
vec2 fanCenter() {
    float down = -steer(vec3(0.0,0.0,1.0)).y;
    float setback = smoothstep(0.46,0.92,down)*max(0.0,station().y)*1.22*rigFov()/reach();
    return camera().xz+vec2(0.0,setback);
}
vec2 inFan(vec2 v) {
    vec2 h = terrainAxis();
    return vec2(dot(v,vec2(h.y,-h.x)),dot(v,h));
}
vec2 fanPoint(vec2 p) {
    return fanCenter()+inFan(p-station().xz)/reach();
}
vec2 worldPoint(vec2 q) {
    vec2 h = terrainAxis();
    vec2 v = (q-fanCenter())*reach();
    return station().xz+v.x*vec2(h.y,-h.x)+v.y*h;
}
float valley(float z) {
    float u = abs(z+1.4);
    if (u<1.0) { return 0.5*(u*u+1.0)-1.4; }
    return u-1.4;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    return steer(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)));
}
vec3 film(vec3 p) {
    if (!moved) { return p; }
    vec3 x = steer(vec3(1.0,0.0,0.0));
    vec3 y = steer(vec3(0.0,1.0,0.0));
    vec3 z = steer(vec3(0.0,0.0,1.0));
    return vec3(dot(p,x),dot(p,y),dot(p,z));
}

vec3 sun() { return normalize(vec3(-0.263,0.052+0.061*sunset,1.0)); }

vec4 bedSample(vec2 p) {
    vec2 g = vec2(319.5+p.x/(0.01572+fanSlope()*p.y),log2(max(0.001,0.5*(p.y+3.5)))*(0.69314718056/0.005936)-0.5);
    g = clamp(g,vec2(0.0),vec2(638.99,638.99));
    ivec2 a = ivec2(floor(g));
    vec2 f = fract(g);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}
vec4 silt(vec2 p) {
    if (!moved) { return bedSample(p); }
    vec2 q = fanPoint(p);
    q.y = max(-1.5,q.y);
    vec4 field = bedSample(q);
    field.x *= reach();
    return field;
}

vec3 desertHaze(vec3 color, float d) {
    float air = sat(1.0-exp(-0.00037*sq(max(0.0,d-5.08))));
    return mix(color,vec3(0.167,0.064,0.133)*(0.84+0.33*flash()),air);
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.

// Perspective-spaced columns and exponential rows are monotone along
// the view ray. Use their actual boundary times for empty-space skips.

float wash(float z) {
    return 0.73+0.159*z+(0.21+0.043*z)*sin(1.23*z-0.11)+0.291*sin(0.614*z+0.71)+0.084*sin(3.23*z+0.27);
}

vec4 giants(vec3 eye, vec3 ray, vec4 bg) {
    vec3 view = film(ray);
    ivec2 tile = clamp(ivec2(floor(32.0*view.xy/max(0.00001,view.z*rigFov())))+ivec2(48,40),ivec2(0),ivec2(95,79));
    float depth = bg.a;
    vec3 local = vec3(0.0);
    vec3 vegeAxis = vec3(0.0);
    float coord = 0.0;
    float fuzz = 0.0;
    int which = -1;
    int groups = 6;
    if (moved) { groups = 12; }
    for (int g = 0; g < groups; g++) {
        int halfIndex = g/6;
        int page = g+2*halfIndex;
        vec4 mask = texelFetch(tilesTex,tile+ivec2(96*page,0),0);
        for (int k = 0; k < 4; k++) {
            uint bits = uint(mask[k]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = g*96+k*24+slot;
                vec4 start = texelFetch(ribsTex,ivec2(0,i),0);
                vec4 end = texelFetch(ribsTex,ivec2(1,i),0);
                vec3 a = start.xyz-eye;
                vec3 axis = end.xyz-start.xyz;
                float len = max(0.0001,length(axis));
                vec3 dir = axis/len;
                float cosine = dot(ray,dir);
                float axial = dot(dir,a);
                float along = dot(a,ray);
                float inv = 1.0/max(0.000001,1.0-cosine*cosine);
                float h = (cosine*along-axial)*inv;
                float height = clamp(h,0.0,len);
                vec3 foot = a+dir*height;
                float mid = dot(foot,ray);
                float rad = start.w;
                if (mid < 0.0 || mid-1.21*rad*sqrt(inv) > depth) { continue; }
                vec3 sep = ray*mid-foot;
                float d2 = dot(sep,sep);
                if (d2 > sq(1.19*rad)) { continue; }
                float cap = sqrt(max(0.0,rad*rad-d2));
                float d = mid-cap;
                if (h >= 0.0 && h <= len) {
                    d = mid-cap*sqrt(inv);
                    float u = cosine*d-axial;
                    if (u < 0.0 || u > len) {
                        vec3 pole = a+dir*clamp(u,0.0,len);
                        float at = dot(ray,pole);
                        vec3 v = ray*at-pole;
                        d = at-sqrt(max(0.0,rad*rad-dot(v,v)));
                    }
                }
                if (d >= depth || d < 0.01 || (which>=0 && d>=depth-0.00002*depth)) { continue; }
                float u = clamp(cosine*d-axial,0.0,len);
                vec3 normal = (ray*d-a-u*dir)/rad;
                if (d2 > rad*rad) {
                    float gap = sqrt(d2)/rad;
                    float strand = noise2(vec2((u+end.w)*162.19,64.1*normal.x+191.43*normal.y));
                    if (gap > 1.016+0.174*sq(strand)*spines) { continue; }
                }
                fuzz = sat(19.07*(sqrt(d2)/rad-0.974));
                depth = d;
                local = normal;
                coord = u+end.w;
                vegeAxis = dir;
                which = i;
            }
        }
    }
    if (which < 0) { return bg; }
    vec3 n = normalize(local);
    vec3 basis = normalize(cross(vegeAxis,vec3(-0.227,0.38,1.0)));
    vec3 side = cross(basis,vegeAxis);
    float a = 1.570796327*(2.0*step(0.0,dot(n,side))-1.0);
    if (abs(dot(n,basis)) > 0.0000001) { a = atan(dot(n,side),dot(n,basis)); }
    float flute = 17.0*a+0.291*sin(coord*7.383);
    float rib = 0.5+0.5*cos(flute);
    vec3 tangent = cross(n,vegeAxis);
    vec3 normal = normalize(n+tangent*0.537*sin(flute));
    float pleat = noise2(vec2(12.27*a,41.83*coord));
    float dotline = 0.5+0.5*cos(coord*167.27+sin(a*3.0));
    float bud = pow(rib,11.0)*sq(sq(dotline));
    float warm = sat(dot(normal,sun())+0.41);
    float edge = pow(1.0-sat(-dot(ray,n)),2.07);
    vec3 jade = vec3(0.057,0.047,0.027)*(0.18+0.71*pleat+0.716*warm);
    jade += vec3(0.056,0.131,0.023)*sq(rib)*warm;
    jade *= 0.115+0.867*sq(rib);
    jade += vec3(0.461,0.237,0.051)*bud*spines*(0.227+0.835*warm);
    jade += vec3(1.713,0.848,0.211)*(edge+0.491*fuzz)*sq(warm)*(0.441+1.36*pleat);
    jade += vec3(0.417,0.163,0.366)*flash()*(0.019+edge)*(0.101+0.23*pleat);
    return vec4(desertHaze(jade,depth),depth);
}
// Solve the ray against a cupped corolla in its own moving frame.
// Evaluate both roots so a near notch can reveal the opposite petal.
vec4 poppy(vec3 eye, vec3 ray, vec4 tip, vec4 pose, vec4 back, float t) {
    vec3 axis = pose.xyz;
    vec3 right = normalize(cross(axis,vec3(0.0,0.0,1.0)));
    vec3 up = cross(axis,right);
    vec3 v = eye-tip.xyz;
    vec3 o = vec3(dot(v,right),dot(v,up),dot(v,axis))/tip.w;
    vec3 d = vec3(dot(ray,right),dot(ray,up),dot(ray,axis));
    float cup = 1.14-0.483*blossoms+0.11*sin(3.0*t+pose.w*7.1);
    float aa = max(0.000001,cup*dot(d.xy,d.xy));
    float ab = cup*dot(o.xy,d.xy)-0.5*d.z;
    float ac = cup*dot(o.xy,o.xy)-o.z;
    float det = ab*ab-aa*ac;
    vec4 hit = back;
    if (det > 0.0) {
        for (int j = 0; j < 2; j++) {
            float root = (-ab+(1.0-2.0*float(j))*sqrt(det))/aa;
            if (root <= 0.01 || tip.w*root > hit.a) { continue; }
            vec3 p = o+d*root;
            // Tilt neighbouring petals and slide along the ray to the folded surface.
            float len = length(p.xy);
            if (len > 1.18) { continue; }
            vec2 uv = p.xy/max(0.001,len);
            float fluteZ = 0.057*sin(7.1*uv.x+5.71*uv.y+t)+0.041*cos(11.0*uv.y+pose.w*14.1);
            float jacobian = d.z-2.0*cup*dot(d.xy,p.xy);
            if (abs(jacobian) > 0.081) {
                root += clamp(fluteZ*len*len/jacobian,-0.083,0.083);
                if (root <= 0.01 || root*tip.w >= hit.a) { continue; }
                p = o+d*root;
            }
            float r = length(p.xy);
            if (r > 1.13) { continue; }
            vec2 radial = turn(p.xy/max(0.0001,r),pose.w*5.9+wind*0.11*sin(3.0*t+11.0*pose.w));
            float lobe = sq(2.0*radial.x*radial.y);
            float flute = noise2(radial*17.0+vec2(2.81*r));
            float flutter = 0.049*sin(11.1*radial.x+6.4*radial.y+2.0*t);
            float lip = 0.876+0.09*sqrt(sat(lobe))+0.088*flute+flutter-0.113*pow(sat(1.0-lobe),16.0);
            if (r > lip) { continue; }
            float crease = fbm(p.xy*5.9+radial*4.2);
            vec2 silkUV = radial+vec2(0.064*crease,0.036*flute);
            vec2 petal = 0.76*p.xy+0.24*silkUV;
            float tissue = fbm(petal*6.31+p.xy*2.71);
            float wrinkle = noise2(petal*61.3+vec2(2.73*crease));
            float strand = noise2(petal*82.1+vec2(2.81*tissue+r*2.0));
            float groove = 1.0-smoothstep(0.003,0.036,lobe);
            vec3 tangent = right*radial.y-up*radial.x;
            vec3 normal = normalize(axis-2.0*cup*(right*p.x+up*p.y)+tangent*(0.51*(flute-0.5)+1.71*(crease-0.5)+0.417*(tissue-0.5)));
            float trans = sat(-dot(normal,sun()));
            float fold = (0.14+0.91*sq(trans)+0.43*sat(normal.y))*(0.41+1.27*crease);
            fold *= 0.54+0.64*lobe;
            float speck = sq(sat(1.0-abs(dot(ray,normal))));
            float edge = exp(-61.0*(lip-r));
            vec3 silk = mix(vec3(0.331,0.019,0.001),vec3(4.23,0.427,0.008),sq(r)*0.83+0.28*tissue);
            silk *= (0.502+1.17*sq(tissue)+0.21*sq(strand)+0.161*wrinkle)*fold*(1.0-0.63*groove);
            silk += vec3(1.27,0.13,0.037)*(0.26*speck+edge*0.91+0.13*pow(wrinkle,4.0))*trans;
            silk *= 0.22+0.78*smoothstep(0.11,0.31,r+0.057*flute);
            vec2 bead = petal*8.19+vec2(3.3*pose.w);
            vec2 center = fract(bead)-vec2(0.5);
            float seedD = hashCell(ivec2(floor(bead)));
            center += 0.41*vec2(seedD-0.5,hashCell(ivec2(floor(bead)+vec2(71.0)))-0.5);
            float radiusD = 0.041+0.137*seedD;
            vec2 lens = center/radiusD;
            float drop = smoothstep(0.71,0.83,seedD)*(1.0-smoothstep(0.73,1.17,dot(lens,lens)));
            float dew = drop*(0.073+1.17*bell(3.1*length(lens-vec2(-0.41,0.21))));
            silk *= 1.0+0.51*drop*lens.y;
            silk *= vec3(1.0,0.491+1.137*pose.w,0.81);
            silk += vec3(2.861,1.617,1.092)*dew*rain;
            silk += vec3(0.621,0.118,0.078)*flash()*sat(normal.y)*sq(crease);
            hit = vec4(silk,root*tip.w);
        }
    }
    // Fluted capsule with a crown of anthers.
    vec3 seed = o-vec3(0.0,0.0,0.139);
    float mid = -dot(seed,d);
    vec3 projected = seed+mid*d;
    float r2 = dot(projected,projected);
    if (mid > 0.0 && mid*tip.w < hit.a && r2 < 0.081) {
        float rho = sqrt(r2);
        vec2 dir = projected.xy/max(length(projected.xy),0.0001);
        float pods = noise2(dir*31.0);
        float spikes = noise2(dir*79.0+vec2(rho*6.1));
        float rim = 0.161+0.087*pods;
        if (rho < 0.127) {
            float cap = sqrt(0.016129-r2);
            vec3 normal = (projected-d*cap)/0.127;
            float flutes = 2.0*dir.x*dir.y;
            float ribs = sq(1.0-2.0*sq(flutes));
            vec3 velvet = vec3(0.54,0.34,0.061)*(0.11+0.951*noise2(projected.xy*371.0)*pods+0.36*ribs)*(0.31+0.81*sat(normal.y-normal.x));
            velvet += vec3(1.1,0.54,0.21)*pow(sat(-normal.x),6.0)*ribs;
            hit = vec4(velvet,(mid-cap)*tip.w);
        } else if (rho < rim && spikes > 0.29) {
            float dust = smoothstep(rim-0.041,rim,rho)*sq(spikes);
            hit = vec4(vec3(0.019,0.006,0.004)+vec3(2.61,1.24,0.16)*dust,mid*tip.w);
        }
    }
    return hit;
}

vec4 stalk(vec3 eye, vec3 ray, vec3 a, vec3 b, vec4 behind, float width, float headZ) {
    vec3 seg = b-a;
    vec3 perp = seg-ray*dot(seg,ray);
    vec3 p = a-eye;
    float u = sat(-dot(perp,p)/max(0.000001,dot(perp,perp)));
    vec3 pos = p+seg*u;
    float dist = dot(pos,ray);
    vec3 separation = ray*dist-pos;
    float r = length(separation);
    float pixel = max(0.0001,dist/resolution.y);
    if (r > width+pixel || dist >= behind.a || dist < 0.12) { return behind; }
    float light = dot(separation,sun())/width;
    vec3 hue = mix(vec3(0.011,0.024,0.001),vec3(0.213,0.136,0.033),sq(sat(0.61+light)));
    float cover = 1.0-smoothstep(width-pixel,width+pixel,r);
    cover *= smoothstep(0.12,0.33,dist)*(1.0-smoothstep(7.4,9.41,headZ));
    return vec4(mix(behind.rgb,hue,cover),mix(behind.a,dist,step(0.5,cover)));
}

vec4 lupine(vec3 eye, vec3 ray, vec4 tip, vec4 joint, vec4 behind) {
    vec4 result = behind;
    // Project the whole flowering spike before intersecting individual
    // florets. Include the lateral offset and the longest petal axis.
    vec3 top = tip.xyz-eye;
    vec3 span = joint.xyz-tip.xyz;
    vec3 lateral = span-ray*dot(span,ray);
    float u = sat(-dot(lateral,top)/max(0.000000001,dot(lateral,lateral)));
    vec3 offset = top+span*u;
    vec3 miss = offset-ray*dot(offset,ray);
    if (dot(miss,miss)>sq(1.47*tip.w+0.0002)) { return result; }
    vec3 dir = normalize(tip.xyz-joint.xyz);
    vec3 a = normalize(cross(dir,vec3(0.0,0.0,1.0)));
    vec3 b = cross(dir,a);
    float l = length(tip.xyz-joint.xyz);
    for (int i = 0; i < 21; i++) {
        float f = float(i);
        float h = f*0.049;
        float theta = f*2.39996+joint.w*43.67;
        vec3 side = a*cos(theta)+b*sin(theta);
        vec3 flower = tip.xyz-dir*(h*l*0.893)+side*tip.w*(0.184+h*0.683);
        vec3 rel = flower-eye;
        float radius = tip.w*(0.133+0.173*h);
        vec3 longV = normalize(dir*0.977+side*0.674);
        vec3 d = ray-0.49*dot(ray,longV)*longV;
        vec3 p = rel-0.49*dot(rel,longV)*longV;
        float z = dot(p,d)/dot(d,d);
        vec3 q = d*z-p;
        float r = dot(q,q);
        if (r > sq(radius)) { continue; }
        z -= sqrt((sq(radius)-r)/dot(d,d));
        if (z < 0.0 || z > result.a) { continue; }
        vec3 n = normalize(d*z-p);
        float key = sat(0.32+dot(n,sun()));
        float rim = pow(1.0-sat(-dot(n,ray)),2.46);
        float v = hashCell(ivec2(vec2(f,51.0)));
        vec3 base = mix(vec3(0.86,0.547,0.23),vec3(0.124,0.009,0.308),smoothstep(0.0,0.294,h));
        base *= 0.121+0.59*sat(dot(n,side))+1.08*key+0.336*v;
        base += vec3(0.771,0.331,0.271)*rim*key;
        base += vec3(0.437,0.193,0.481)*flash()*sat(n.y);
        float throat = pow(sat(dot(n,longV)+0.08),6.0);
        float vein = noise2(vec2(33.7*n.x+9.14*n.z,17.11*n.y));
        base *= 0.551+0.694*vein;
        base += vec3(0.538,0.279,0.171)*throat;
        base += vec3(0.271,0.142,0.211)*pow(vein,6.0)*rain;
        result = vec4(base,z);
    }
    return result;
}

// Side-lit prickly pear pads with a waxy bloom and fruit on new growth.
vec4 pear(vec3 rel, vec3 ray, vec4 bg, float radius, vec4 pose, float id) {
    vec4 hit = bg;
    vec3 up = pose.xyz;
    vec3 side = normalize(cross(up,vec3(0.57*sin(id*3.51),0.0,1.0)));
    vec3 norm = cross(side,up);
    vec3 d = vec3(dot(side,ray),dot(up,ray),dot(norm,ray));
    vec3 o = vec3(dot(side,rel),dot(up,rel),dot(norm,rel));
    for (int k = 0; k < 2; k++) {
        vec3 scale = vec3(1.641,1.0,3.49);
        vec3 p = o;
        if (k > 0) {
            if (pose.w < 1.9 || sin(5.83*id) < -0.37) { break; }
            p.y += radius*1.139;
            scale = vec3(6.19,4.1,6.19);
        }
        vec3 dir = d*scale;
        vec3 pos = p*scale;
        float len = dot(dir,dir);
        float z = dot(dir,pos)/len;
        vec3 t = z*dir-pos;
        float gap = radius*radius-dot(t,t);
        if (gap <= 0.0) { continue; }
        float dist = z-sqrt(gap/len);
        if (dist <= 0.0 || dist >= hit.a) { continue; }
        vec3 q = (dist*dir-pos)/radius;
        vec3 n = normalize(side*q.x*scale.x+up*q.y*scale.y+norm*q.z*scale.z);
        float rim = pow(sat(1.0+dot(n,ray)),1.2);
        float warm = sat(0.43+dot(n,sun()));
        vec2 cell = vec2(4.83*q.x,7.726*q.y);
        cell.x += 0.5*floor(cell.y);
        vec2 center = fract(cell)-vec2(0.5);
        float needle = exp(-26.0*dot(center,center));
        float fleck = noise2(q.xy*51.81);
        vec3 jade = mix(vec3(0.021,0.018,0.006),vec3(0.193,0.213,0.054),fleck*0.41+warm*0.57);
        if (k > 0) { jade = vec3(0.713,0.008,0.122)*(warm+fleck*0.573); }
        jade += vec3(0.731,0.39,0.129)*needle*(spines*fleck+0.07);
        jade += vec3(2.371,0.99,0.079)*rim*warm*(0.31+fleck);
        jade += vec3(0.143,0.051,0.112)*flash()*sat(n.y);
        hit = vec4(jade,dist);
    }
    return hit;
}
// Lanceolate rosette leaves. Match the swept bounds of the stem cluster.
vec4 rosette(vec3 eye, vec3 ray, vec3 root, float s, float t, vec4 back) {
    vec4 result = back;
    vec3 rel = root-eye+vec3(0.0,0.136,0.0);
    if (dot(rel,rel)-sq(dot(rel,ray)) > 0.099) { return result; }
    float a = 43.1*s+0.491*wind*sin(2.0*t+5.6*s);
    for (int k = 0; k < 3; k++) {
        a += 2.3999;
        vec3 axis = normalize(vec3(cos(a),1.618-0.261*float(k),sin(a)));
        vec3 normal = normalize(vec3(-cos(a),1.0/axis.y-0.52,-sin(a)));
        vec3 side = cross(axis,normal);
        float l = dot(normal,ray);
        if (abs(l) < 0.009) { continue; }
        float dist = dot(root-eye,normal)/l;
        if (dist <= 0.0 || dist >= result.a) { continue; }
        vec3 q = eye+dist*ray-root;
        float h = dot(q,axis)/(0.241+0.116*s);
        if (h < 0.0 || h > 1.0) { continue; }
        float x = dot(side,q)*29.31;
        float width = sin(3.14159*h)*(0.777+0.149*sin(h*53.71+abs(x)*4.67));
        if (abs(x) > width) { continue; }
        vec3 n = normalize(normal-side*x);
        float warm = sat(dot(n,sun())+0.37);
        float ridge = bell(x*12.0);
        vec3 sage = vec3(0.231,0.216,0.046)*(0.36+0.72*warm+0.49*ridge+0.414*noise2(vec2(x*1.693,h*36.71)))*h;
        sage += vec3(0.316,0.163,0.028)*bell((abs(x)-width)*6.51)*warm;
        result = vec4(sage,dist);
    }
    return result;
}
vec4 wildflowers(vec3 eye, vec3 ray, vec4 behind, float t) {
    vec4 hit = behind;
    if (ray.y > 0.521 && !moved) { return hit; }
    vec3 view = film(ray);
    ivec2 tile = clamp(ivec2(floor(32.0*view.xy/max(0.00001,view.z*rigFov())))+ivec2(48,40),ivec2(0),ivec2(95,79));
    int groups = 2;
    if (moved) { groups = 4; }
    for (int g = 0; g < groups; g++) {
        int halfIndex = g/2;
        int page = g+6*halfIndex;
        vec4 mask = texelFetch(tilesTex,tile+ivec2(96*(page+6),0),0);
        for (int k = 0; k < 4; k++) {
            uint bits = uint(mask[k]);
            for (int j = 0; j < 24; j++) {
                if (bits == 0u) { break; }
                uint first = bits & (~bits+1u);
                int slot = int(floatBitsToUint(float(first)) >> 23u)-127;
                bits = bits & (bits-1u);
                int i = g*96+k*24+slot;
                vec4 tip = texelFetch(budsTex,ivec2(0,i),0);
                vec3 rel = tip.xyz-eye;
                vec3 q = vec3(0.0);
                vec3 center = rel-vec3(0.0,0.45,0.0);
                float nearT = dot(center,ray);
                if (nearT< -1.3 || nearT>hit.a+1.3 || dot(center,center)-nearT*nearT>1.69) { continue; }
                q = ray*dot(rel,ray)-rel;
                float flowerZ = tip.z;
                if (halfIndex>0) { flowerZ = -2.8-tip.z; }
                if (i-192*halfIndex >= 138) {
                    vec4 orient = texelFetch(budsTex,ivec2(1,i),0);
                    hit = pear(rel,ray,hit,tip.w,orient,float(i));
                    continue;
                }
                vec4 joint = texelFetch(budsTex,ivec2(2,i),0);
                vec4 root = texelFetch(budsTex,ivec2(3,i),0);
                if (flowerZ < 3.51) { hit = rosette(eye,ray,root.xyz,root.w,t,hit); }
                hit = stalk(eye,ray,root.xyz,joint.xyz,hit,0.009,flowerZ);
                hit = stalk(eye,ray,joint.xyz,tip.xyz,hit,0.007,flowerZ);
                if (i-192*halfIndex < 108) {
                    if (dot(q,q) > sq(2.16*tip.w)) { continue; }
                    vec4 pose = texelFetch(budsTex,ivec2(1,i),0);
                    hit = poppy(eye,ray,tip,pose,hit,t);
                } else {
                    hit = lupine(eye,ray,tip,joint,hit);
                }
            }
        }
    }
    return hit;
}

// Wind bends the crown of each brittle bush while its feet follow the wet ground.
vec4 brushRows(vec3 eye, vec3 ray, vec4 back, float t, bool lateral) {
    vec4 hit = back;
    if (ray.y > 0.16) { return back; }
    float sense = 2.0*step(0.0,ray.z)-1.0;
    float along = max(0.001,abs(ray.z));
    float shift = viewShift;
    float tilt = smoothstep(0.42,0.98,-ray.y)*shift;
    float run = along-tilt*ray.y*0.43;
    int rows = 21;
    if (moved) { rows = 42; }
    for (int i = 0; i < rows; i++) {
        float row = (20.0-float(i))*sense+min(sense,0.0);
        float j = max(row,-1.0-row);
        float z = 0.72+j*(0.21+j*0.0281);
        if (row<0.0) { z = -2.8-z; }
        float dist = sense*(z-eye.z)/along;
        if (tilt>0.0) {
            float approx = max(0.0,eye.y/max(0.01,-ray.y));
            dist = (sense*(z-eye.z)-tilt*0.43*ray.y*approx)/run;
        }
        if (dist < 0.13 || dist >= hit.a) { continue; }
        float depth = mix(valley(z),max(valley(z),dist),shift);
        if (depth>=17.1) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float at = eye.z+ray.z*dist;
        if (!moved) { at = z; }
        vec2 site = vec2(p.x,at);
        if (lateral) { site = site.yx; }
        if (p.y > 1.312+0.17*abs(site.x)+0.019*valley(site.y)) { continue; }
        vec4 soil = silt(site);
        float h = p.y-soil.x;
        if (h < -0.06 || h > 0.526 || soil.y > 0.2) { continue; }
        float w = sin(p.x*1.73+z*2.81+2.0*t)*wind;
        float wet = noise2(vec2(1.43*p.x+0.087*z,1.162*z));
        float bush = sat((wet-0.25)*1.94-0.073*p.x);
        float cluster = sin(11.82*p.x+j*3.67);
        float hedge = 0.093+0.219*bush+0.031*cluster;
        float path = abs(site.x-wash(valley(site.y)));
        if (path < 0.118 && j < 12.0) { continue; }
        float y = h/max(0.035,hedge);
        if (y > 1.53) { continue; }
        float x = p.x+h*(h*(0.55*w+0.23*cluster)+0.137*sin(j*3.57));
        float u = x*47.0+2.23*j;
        vec2 cell = vec2(floor(u),j);
        float a = hashCell(ivec2(cell));
        float b = hashCell(ivec2(cell+vec2(12.0,41.0)));
        float top = 0.23+0.91*a+0.34*b;
        float v = y/top;
        float dx = (fract(u)-0.5)+(b-0.5)*0.991*v+0.204*sin(3.12*v+6.01*b);
        float foot = min(0.39,14.92*dist/resolution.y);
        float leaflet = sin(14.71*v+3.16*b);
        dx += 0.112*(1.0-v)*leaflet;
        float width = (0.087+0.149*b+0.152*sq(leaflet))*sat(1.18-v)+0.047;
        float stem = (1.0-smoothstep(width-foot,width+foot,abs(dx)))*(1.0-smoothstep(0.89,1.12,v));
        float clusterLight = noise2(vec2(0.69*p.x,0.28*z)+vec2(0.381,0.71));
        float daisy = smoothstep(0.291,0.561,bush+0.25*(a-0.5))*step(0.36,b);
        daisy *= smoothstep(0.32,0.56,clusterLight+0.193*(wet-0.51));
        float disk = length(vec2(dx,(v-1.0)*6.41));
        float flower = daisy*(1.0-smoothstep(0.263-foot,0.423+foot,disk+0.035*sin(v*136.1)));
        float side = sat(0.33+0.47*a+0.33*wet+0.129*w-dx);
        float light = (0.11+sq(side))*(0.16+0.92*sat(v))*(0.44+0.98*soil.w);
        vec3 leaf = mix(vec3(0.037,0.051,0.008),vec3(0.291,0.274,0.067),sq(b))*light;
        leaf += vec3(0.461,0.237,0.057)*sq(sq(side))*sq(sat(v));
        vec3 gold = mix(vec3(2.031,0.156,0.002),vec3(2.09,0.919,0.006),a);
        if (wet > 0.69) { gold = vec3(0.35,0.023,0.733); }
        vec3 color = mix(leaf,gold*(0.216+0.882*light*blossoms),sat(flower*1.89));
        float cover = smoothstep(0.063,0.39,wet)*max(stem,flower)*smoothstep(0.381,1.28,dist)*(1.0-smoothstep(12.33,17.1,depth));
        cover *= smoothstep(-0.06,0.048,h)*smoothstep(0.112,0.552,path+0.21*wet+0.13*max(0.0,j-7.0));
        cover *= (1.0-smoothstep(0.156,0.2,soil.y))*(1.0-smoothstep(0.49,0.526,h));
        cover *= 1.0-smoothstep(1.44,1.53,y);
        if (j<12.0) { cover *= smoothstep(0.118,0.16,path); }
        hit = vec4(mix(hit.rgb,color,cover),mix(hit.a,dist,step(0.591,cover)));
    }
    return hit;
}

// Two fixed sets of stems meet smoothly on the diagonals.
vec4 scrub(vec3 eye, vec3 ray, vec4 back, float t) {
    float side = viewShift*smoothstep(-0.14,0.14,abs(ray.x)-abs(ray.z));
    vec4 result = back;
    if (side<1.0) { result = brushRows(eye,ray,back,t,false); }
    if (side>0.0) {
        vec4 other = brushRows(eye.zyx,ray.zyx,back,t,true);
        result = mix(result,other,side);
    }
    return result;
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    float t = tau();
    vec3 eye = station();
    vec3 ray = gaze(uv);
    ivec2 px = ivec2(uv*vec2(textureSize(basinTex,0)));
    if (moved && eye.y<silt(eye.xz).x) { return vec4(0.012,0.004,0.009,0.0); }
    vec4 hit = giants(eye,ray,texelFetch(basinTex,px,0));
    hit = scrub(eye,ray,hit,t);
    hit = wildflowers(eye,ray,hit,t);
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
