#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D bedTex;
uniform sampler2D waveTex;
uniform sampler2D rootTex;
uniform sampler2D stemTex;
uniform sampler2D boxTex;
uniform sampler2D tileTex;
uniform sampler2D shadeTex;
uniform sampler2D schoolTex;
uniform sampler2D fluxTex;
uniform sampler2D raysTex;
uniform sampler2D crestTex;
uniform sampler2D cellTex;
in vec2 v_texCoord;
out vec4 fragColor;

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

vec4 waveLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(waveTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(waveTex,a,0),texelFetch(waveTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(waveTex,a+ivec2(0,1),0),texelFetch(waveTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 bedLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(bedTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(bedTex,a,0),texelFetch(bedTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(bedTex,a+ivec2(0,1),0),texelFetch(bedTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 fluxLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(fluxTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(fluxTex,a,0),texelFetch(fluxTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(fluxTex,a+ivec2(0,1),0),texelFetch(fluxTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 raysLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(raysTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(raysTex,a,0),texelFetch(raysTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(raysTex,a+ivec2(0,1),0),texelFetch(raysTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

vec4 shadeLinear(vec2 uv) {
    vec2 extent = vec2(textureSize(shadeTex,0));
    vec2 p = clamp(uv*extent-vec2(0.5),vec2(0.0),extent-vec2(1.001));
    ivec2 a = ivec2(floor(p));
    vec2 f = fract(p);
    vec4 lo = mix(texelFetch(shadeTex,a,0),texelFetch(shadeTex,a+ivec2(1,0),0),f.x);
    vec4 hi = mix(texelFetch(shadeTex,a+ivec2(0,1),0),texelFetch(shadeTex,a+ivec2(1),0),f.x);
    return mix(lo,hi,f.y);
}

float rigBlend() {
    // Ease from the authored reef to the extended bed as the
    // camera departs the rail. Keep the first touch continuous.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }
float bend(float z) {
    float p = z*0.3490658504;
    return 0.303*sin(p)+0.188*cos(2.0*p+1.34)+0.043*sin(5.0*p);
}
vec3 rail() {
    float z = 18.0*fract(travel);
    return vec3(bend(z)+(drift-0.5)*0.93,1.837+1.13*(altitude-0.5),z);
}
vec3 camera() {
    if (!rigChanged()) { return rail(); }
    return rigOrigin(rail(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.32);
}
vec3 sight(vec2 uv) {
    float aspect = resolution.x/resolution.y;
    vec2 slope = (uv-vec2(0.5))*vec2(aspect,1.0)*1.029*max(1.0,min(1.71,1.22/aspect));
    if (rigChanged()) { slope *= rigFov(); }
    vec3 eye = rail();
    return normalize(vec3(turn(slope,0.019*sin(phase()+0.84))+vec2((bend(eye.z+5.8)-eye.x)*0.147,-0.086+0.187*(1.84-eye.y)),1.0));
}
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

vec4 bedAt(vec2 p) {
    if (!rigChanged() || abs(p.x)<=4.8) { return bedLinear(vec2(clamp(0.5+p.x/9.6,0.001,0.999),(fract(p.y/18.0)*1080.0+1.0)/1082.0)); }
    return bedLinear(vec2(clamp(1.0-abs(wrapMod(0.5+p.x/9.6,2.0)-1.0),0.001,0.999),(fract(p.y/18.0)*1080.0+1.0)/1082.0));
}

// Traverse the conservative height envelope first. Only occupied
// sections need sub-texel tests against individual corallites.
float terrain(vec3 eye, vec3 ray) {
    vec2 v = ray.xz*5.0;
    vec2 dir = step(vec2(0.0),v);
    vec2 delta = vec2(1.0)/max(abs(v),vec2(0.000001));
    vec2 slope = dir*2.0-vec2(1.0);
    float d = 0.15;
    vec2 origin = vec2(24.0,0.0)+eye.xz*5.0+d*v;
    vec2 cell = floor(origin);
    vec2 edge = vec2(d)+abs(dir-fract(origin))*delta;
    vec2 speed = 12.0*v;
    vec2 stepT = delta/12.0;
    float crossRate = speed.x*speed.y;
    for (int j = 0; j<119; j++) {
        if (d>14.1 || (eye.y+d*ray.y>2.55 && ray.y>=0.0) || (!rigChanged() && (cell.x<0.0 || cell.x>=48.0))) { break; }
        float endT = min(edge.x,edge.y);
        ivec2 index = ivec2(int(cell.x),(int(cell.y)%90+90)%90);
        int strip = (index.x%96+96)%96;
        index.x = min(strip,95-strip);
        float peak = texelFetch(crestTex,index,0).x;
        if (min(d*ray.y,endT*ray.y)+eye.y <= peak+0.0001) {
            // On each bilinear patch the signed clearance is quadratic.
            // Find the ascending root even when both ends are in water.
            vec2 pos = (origin+v*(d-0.15)-cell)*12.0+vec2(0.5);
            vec2 ij = floor(pos);
            vec2 nextD = vec2(d)+abs(dir-fract(pos))*stepT;
            float inner = d;
            for (int k = 0; k<27; k++) {
                ivec2 at = index*12+ivec2(ij);
                if (strip>=48) { at.x = index.x*12+12-int(ij.x); }
                vec4 coeff = texelFetch(cellTex,at,0);
                if (strip>=48) { coeff = vec4(coeff.x+coeff.y,-coeff.y,coeff.z+coeff.w,-coeff.w); }
                float stop = min(endT,min(nextD.x,nextD.y));
                vec2 f = pos+(inner-d)*speed-ij;
                float c = coeff.x+dot(coeff.yz,f)+coeff.w*f.x*f.y-(eye.y+inner*ray.y);
                if (c>=0.0) { return inner; }
                float b = dot(coeff.yz+coeff.w*f.yx,speed)-ray.y;
                float a = coeff.w*crossRate;
                float det = b*b-4.0*a*c;
                if (det>=0.0 && (b>0.0 || a>0.0)) {
                    float root = 0.0;
                    if (b<0.0) { root=(sqrt(det)-b)/(2.0*a); }
                    else { root=-2.0*c/(b+sqrt(det)); }
                    if (root<=stop-inner) { return inner+root; }
                }
                if (stop>=endT) { break; }
                if (nextD.x<nextD.y) { nextD.x+=stepT.x; ij.x+=slope.x; }
                else { nextD.y+=stepT.y; ij.y+=slope.y; }
                inner=stop;
            }
        }
        if (edge.x<edge.y) { edge.x+=delta.x; cell.x+=slope.x; }
        else { edge.y+=delta.y; cell.y+=slope.y; }
        d = endT;
    }
    return 24.0;
}
// The closest visible joint or shaft is selected in physical depth.
// Test in the ray's normal plane before solving the cylinder entry.
vec4 garden(vec3 eye, vec3 ray, vec2 uv, float d) {
    vec4 best = vec4(d,-1.0,0.0,0.0);
    vec3 localRay = sight(uv);
    vec2 q = localRay.xy/localRay.z;
    // The same colony can appear ahead of and behind the swimmer.
    // Trace the preceding period against the same cached branches.
    for (int bank = 0; bank<2; bank++) {
        if (bank>0 && (!rigChanged() || ray.z*best.x>=0.0)) { break; }
        vec3 origin = eye+vec3(0.0,0.0,18.0*float(bank));
        vec4 bits = texelFetch(tileTex,ivec2(uv*vec2(192.0,112.0))+ivec2(0,112*bank),0);
        for (int group = 0; group<4; group++) {
            uint mask = uint(bits[group]);
            for (int n = 0; n<24; n++) {
                if (mask==0u) { break; }
                uint first = mask&(~mask+1u);
                int i = group*24+int(floatBitsToUint(float(first))>>23u)-127;
                mask = mask&(mask-1u);
                vec4 base = texelFetch(rootTex,ivec2(0,i),0);
                if (base.z-origin.z>max(0.0,ray.z*best.x)+1.61*base.w || base.z-origin.z<min(0.0,ray.z*best.x)-1.61*base.w) { continue; }
                float kind = texelFetch(rootTex,ivec2(1,i),0).z;
                for (int arm = 0; arm<12; arm++) {
                    vec4 box = texelFetch(boxTex,ivec2(arm,i+96*bank),0);
                    if (q.x<box.x || q.x>box.z || q.y<box.y || q.y>box.w) { continue; }
                    for (int j = 0; j<8; j++) {
                        int ix = 16*arm+2*j;
                        vec4 a = texelFetch(stemTex,ivec2(ix,i),0);
                        vec3 b = texelFetch(stemTex,ivec2(ix+1,i),0).xyz;
                        if (kind<0.235 && arm>0) {
                            vec2 tilt = (texelFetch(rootTex,ivec2(1,i),0).xy-vec2(0.5))*0.243;
                            vec3 local = origin-b;
                            local.y = (local.y-dot(local.xz,tilt))*7.56;
                            vec3 r = vec3(ray.x,(ray.y-dot(ray.xz,tilt))*7.56,ray.z);
                            float dotR = dot(r,r);
                            float t = -dot(local,r)/dotR;
                            vec3 closest = local+r*t;
                            float delta = a.w*a.w-dot(closest,closest);
                            if (delta>0.0) {
                                float hit = t-sqrt(delta/dotR);
                                if (hit>0.0 && hit<best.x) { best = vec4(hit,float(i+96*bank),float(ix),1.0); }
                            }
                            break;
                        }
                        vec3 v = b-a.xyz;
                        vec3 w = a.xyz-origin;
                        vec3 va = v-dot(v,ray)*ray;
                        vec3 wa = w-dot(w,ray)*ray;
                        float side = max(0.0000000001,dot(va,va));
                        float extension = -dot(wa,va)/side;
                        float s = sat(extension);
                        vec3 gap = wa+va*s;
                        float disc = a.w*a.w-dot(gap,gap);
                        if (disc>0.0) {
                            float chord = disc+side*sq(extension-s);
                            float u = sat(extension-dot(ray,v)*sqrt(chord/(side*max(0.0000000001,dot(v,v)))));
                            vec3 dx = wa+va*u;
                            float h = dot(ray,w+v*u)-sqrt(max(0.0,a.w*a.w-dot(dx,dx)));
                            if (h>0.0 && h<best.x) { best = vec4(h,float(i+96*bank),float(ix),u); }
                        }
                        if (kind<0.394 && arm>0) { break; }
                    }
                }
            }
        }
    }
    return best;
}

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
vec3 airSun() { return normalize(vec3(0.527,0.807,1.0)); }
vec3 sunlight() { return -refract(-airSun(),vec3(0.0,1.0,0.0),0.75); }
vec2 slopeSun() { return sunlight().xz/sunlight().y; }
vec2 seaUV(vec2 p) {
    return (fract(p/vec2(6.0,9.0))*vec2(384.0,576.0)+vec2(1.0))/vec2(386.0,578.0);
}

vec4 waveAt(vec2 p) { return waveLinear(seaUV(p)); }

float causticAt(vec2 p, float depth) {
    vec2 uv = (fract(p/vec2(6.0,9.0))*vec2(192.0,288.0)+vec2(1.0))/vec2(194.0,290.0);
    vec2 flux = fluxLinear(uv).xy;
    return mix(flux.x,flux.y,smoothstep(1.38,3.20,depth));
}

// Search across the visible displacement interval before refining the
// first crossing. A nearer crest can hide the underside of the next one.
float seaHit(vec3 eye, vec3 ray, float startD) {
    if (ray.y<0.035 && eye.y<2.5) { return 25.0; }
    float extent = 0.308*(0.48+0.82*surface);
    float nearD = max(0.0,(3.456-extent-eye.y)/max(0.0001,ray.y));
    float farD = min(14.1,(3.456+extent-eye.y)/max(0.0001,ray.y));
    if (ray.y<0.0001) {
        if (eye.y<3.456-extent) { return 25.0; }
        nearD = 0.0;
        farD = min(14.1,(eye.y-3.456+extent)/max(-ray.y,0.0001));
    }
    if (startD>0.0) { nearD = max(nearD,startD); }
    if (nearD>farD) { return 25.0; }
    float a = nearD;
    float b = nearD;
    bool found = false;
    // The swell spectrum bounds curvature even at maximum surface height.
    // Limit each advance by the local slope and worst intervening crest.
    for (int j = 0; j<192; j++) {
        vec3 p = eye+ray*b;
        vec3 g = waveAt(p.xz).xyz;
        float gap = 3.456+g.x-p.y;
        if (gap<0.0) { found = true; break; }
        if (b>=farD) { break; }
        float closing = ray.y-dot(g.yz,ray.xz);
        float reach = (sqrt(closing*closing+21.4*max(0.0,gap-0.0014))-closing)/10.7;
        a = b;
        b = min(farD,b+max(0.0032,reach));
    }
    if (!found) { return 25.0; }
    for (int j = 0; j<6; j++) {
        float mid = (a+b)*0.5;
        vec3 p = eye+ray*mid;
        if (p.y>3.456+waveAt(p.xz).x) { b = mid; } else { a = mid; }
    }
    return 0.5*(a+b);
}

vec3 seaColor(vec3 ray) {
    float sun = sat(dot(ray,sunlight()));
    return vec3(0.002,0.171,0.333)*(0.38+0.87*sat(2.6*ray.y+0.39))+vec3(0.0041,0.12,0.168)*sunbeams*pow(sun,5.0);
}

vec3 seaRoof(vec3 p, vec3 ray, float reach) {
    vec4 g = waveAt(p.xz);
    // Capillary normals modulate the short glints. The longer slopes
    // determine refraction, total internal reflection and the contact point.
    vec4 cap = waveAt(p.xz*4.0+vec2(0.131,-0.074));
    vec4 micro = waveAt(p.xz*11.0+vec2(1.18,0.057));
    float grazing = smoothstep(0.14,0.57,ray.y);
    vec2 slope = g.yz+0.436*cap.yz+(0.181+0.18*grazing)*micro.yz;
    float aperture = 0.0;
    if (rigChanged()) {
        // Filter capillary slopes that fall inside one projected pixel.
        float footprint = reach*1.029*rigFov()*clamp(1.22*resolution.y/resolution.x,1.0,1.71)/(resolution.y*max(0.14,ray.y));
        float moved = rigBlend()*smoothstep(0.19,0.55,ray.y);
        float small = smoothstep(0.002,0.021,footprint);
        float medium = smoothstep(0.011,0.049,footprint);
        slope -= moved*(0.436*medium*cap.yz+(0.181+0.18*grazing)*small*micro.yz);
        aperture = moved*length(vec2(0.17*small,0.21*medium));
    }
    vec3 down = normalize(vec3(slope.x,-1.0,slope.y));
    vec3 reflection = reflect(ray,down);
    float back = sat(-dot(down,ray));
    float c2 = 1.0-1.7777778*(1.0-back*back);
    vec3 outRay = refract(ray,down,1.3333333);
    float skyView = smoothstep(-0.013,0.047,c2);
    float ca = sqrt(max(0.0,c2));
    if (aperture>0.0) {
        // Average the critical-angle transition over the unresolved slopes.
        skyView = smoothstep(-0.013-aperture,0.047+aperture,c2);
        ca = sqrt(sat(0.5*(c2+sqrt(c2*c2+aperture*aperture))));
    }
    float fresnel = 0.0204+0.9796*pow(1.0-ca,5.0);
    float shine = sat(dot(outRay,airSun()));
    float zenith = sat(outRay.y);
    vec3 incoming = mix(vec3(0.57,0.657,0.716),vec3(0.157,0.352,0.58),zenith);
    incoming += vec3(1.03,0.94,0.81)*(0.58*pow(shine,34.0)+3.6*pow(shine,580.0));
    float band = 0.076+0.89*sat(-reflection.y);
    float d = min(18.0,p.y/max(0.057,-reflection.y));
    vec3 receiver = p+d*reflection;
    float field = causticAt(receiver.xz+3.456*slopeSun(),3.456);
    float channel = 1.0-smoothstep(0.61,2.27,abs(receiver.x-bend(receiver.z)));
    vec3 returns = mix(vec3(0.018,0.073,0.096),vec3(0.173,0.256,0.257),channel*band)*(0.41+0.49*field);
    returns = mix(returns,seaColor(reflection),smoothstep(4.0,16.0,d));
    float sheen = pow(sat(dot(ray,sunlight())),8.0);
    returns += vec3(0.39,0.79,0.84)*(0.039+0.253*sheen)*sq(1.0-back);
    float sparkle = bell((8.6+3.7*grazing)*(dot(slope,ray.xz)+0.298));
    float glint = sat(dot(ray,normalize(vec3(0.447,0.542,1.0))));
    returns += vec3(0.94,0.92,0.83)*sunbeams*(0.062+0.76*pow(glint,11.0))*sparkle*(0.41+1.49*cap.w);
    float flash = pow(sat(1.0-abs(dot(ray.xz,cap.yz)+0.131)),26.0);
    float caustic = pow(sat(0.5+dot(ray.xz,micro.yz)),4.0);
    returns += vec3(0.73,0.847,0.931)*flash*caustic*(0.46+1.07*sheen);
    return mix(returns,incoming*(0.28+0.86*sunbeams),skyView*(1.0-fresnel));
}
vec3 waterPath(vec3 rgb, vec2 uv, vec3 ray, float depth) {
    float dist = depth*smoothstep(1.25,8.8,depth)*(1.31-0.89*clarity);
    dist *= 1.0-0.81*smoothstep(0.124,0.317,ray.y);
    vec3 trans = exp(-dist*vec3(0.185,0.134,0.121))*(1.0-smoothstep(10.1,14.1,depth));
    vec3 sun = sunlight();
    vec4 light = raysLinear(uv);
    vec4 segment = (vec4(depth)-vec4(0.0,1.875,4.3125,7.3125))/vec4(1.875,2.4375,3.0,3.5625);
    float scatter = dot(light,clamp(segment,vec4(0.0),vec4(1.0)))*sunbeams*(0.003+0.374*pow(sat(dot(ray,sun)),4.0));
    return rgb*trans+seaColor(ray)*(vec3(1.0)-trans)+vec3(0.5,0.79,0.85)*scatter;
}


vec4 shoal(vec3 eye, vec3 ray, float depth) {
    vec4 fish = vec4(0.0,0.0,0.0,depth);
    for (int i = 0; i<12; i++) {
        vec3 group = texelFetch(schoolTex,ivec2(0,i*11),0).xyz-eye;
        // Use the preceding shoal period behind the swimmer, including groups split at the seam.
        if (ray.z<0.0 && group.z>2.0) { group.z -= 18.0; }
        float t = dot(group,ray);
        vec3 ab = group-ray*t;
        if (t<0.0 || t>fish.w+1.53 || dot(ab,ab)>2.21) { continue; }
        for (int j = 1; j<11; j++) {
            vec4 pp = texelFetch(schoolTex,ivec2(0,i*11+j),0);
            vec3 rel = pp.xyz-eye;
            if (ray.z<0.0 && rel.z>2.0) { rel.z -= 18.0; }
            float d = dot(rel,ray);
            vec3 delta = (ray*d-rel)/pp.w;
            if (d<0.61 || d>fish.w || dot(delta,delta)>2.51) { continue; }
            vec4 ff = texelFetch(schoolTex,ivec2(1,i*11+j),0);
            vec3 right = normalize(cross(vec3(0.0,1.0,0.0),ff.xyz));
            vec3 up = cross(ff.xyz,right);
            vec3 q = vec3(dot(ff.xyz,delta),dot(up,delta),dot(right,delta));
            vec3 v = vec3(dot(ff.xyz,ray),dot(up,ray),dot(right,ray));
            vec3 axis = vec3(1.0,2.58,4.84);
            vec3 line = v*axis;
            vec3 loc = q-v*(dot(q*axis,line)/dot(line,line));
            float x = loc.x;
            float y = loc.y;
            float z = loc.z;
            float r = dot(loc*axis,loc*axis);
            float tail = abs(y)-(-x-0.64)*0.56;
            bool fin = x< -0.64 && x> -1.29-abs(y)*0.74 && tail<0.02 && abs(z)<0.22;
            if (r<1.0 || fin) {
                float h = sqrt(max(0.0,1.0-r));
                vec3 body = vec3(0.021,0.201,0.331);
                if (ff.w>0.812) { body = vec3(0.267,0.137,0.043); }
                vec3 tint = body*(0.13+0.65*h)+vec3(0.126,0.183,0.191)*bell((y+0.16)*12.0)*h;
                if (sq(x-0.64)+sq(y-0.069)<0.006) { tint = vec3(0.005); }
                tint *= 0.49+0.61*smoothstep(-0.17,0.19,-y)+0.14*cos(31.0*x);
                tint += vec3(0.11,0.21,0.177)*bell(22.0*(y-0.13))*h;
                fish = vec4(tint,d);
            }
        }
    }
    return fish;
}

// Individual silver bubbles rise through each shoal's depth interval.
// Their centers wander in world space, fading where they reach the roof.
vec3 bubbles(vec3 eye, vec3 ray, float depth) {
    if (ray.y< -0.26 || ray.y>0.75) { return vec3(0.0); }
    float t = phase();
    vec3 add = vec3(0.0);
    if (abs(ray.z)<0.00001) { return add; }
    float start = floor(eye.z/1.5)-1.0;
    if (ray.z<0.0) { start -= 5.0; }
    for (int k = 0; k<8; k++) {
        float layer = start+float(k);
        float key = wrapMod(layer,12.0);
        float z = 1.5*layer+0.761;
        float d = (z-eye.z)/ray.z;
        if (d<0.48 || d>depth || d>9.0) { continue; }
        vec2 at = eye.xy+ray.xy*d;
        float g = 1.26*sin(2.49*key)+0.36*cos(t+key);
        float x = at.x-g+0.067*sin(at.y*4.65+t+key)+0.043*sin(7.17*at.y+key-2.0*t);
        float y = at.y-0.087*sin(key+3.0*t);
        if (abs(x)>0.392 || y<0.339 || y>3.493) { continue; }
        float fade = smoothstep(0.51,1.61,d)*(1.0-smoothstep(6.1,8.2,d))*smoothstep(0.61,1.42,y)*(1.0-smoothstep(3.0,3.44,y));
        vec2 u = vec2(x,y)*9.0;
        vec2 id = floor(u);
        float seed = hashCell(ivec2(vec2(id.x,key)));
        u.y -= 22.0*fract(fract(time)+seed);
        id = floor(u);
        id.y = wrapMod(id.y,22.0)+22.0*key;
        float rnd = hashCell(ivec2(id));
        vec2 local = (fract(u)-vec2(0.5)-0.534*vec2(fract(83.0*rnd)-0.5,fract(121.0*rnd)-0.5))/9.0;
        float uSlope = 0.31155*cos(at.y*4.65+t+key)+0.30831*cos(7.17*at.y+key-2.0*t);
        local.x -= uSlope*local.y;
        float size = 0.0007+0.0043*sq(rnd);
        float blur = 0.00073*d+0.00032;
        float l = length(local);
        float halo = bell((l-size)/blur);
        float gleam = bell(length(local-vec2(0.21,0.61)*size)/(0.61*size+blur));
        float shine = 0.193*halo+0.867*gleam+0.052*bell(l/(0.012+blur));
        add += vec3(0.61,0.84,0.98)*shine*fade*sat(size*0.58/blur)*bell(x*9.47)*smoothstep(0.16,0.68,rnd);
    }
    return add;
}

vec3 papilla(vec2 u, float count) {
    vec2 p = u*count+vec2(0.13*sin(26.0*u.y),0.19*cos(17.0*u.x));
    p.x += 0.5*floor(p.y);
    vec2 q = floor(p);
    vec2 f = fract(p)-vec2(0.5);
    float rnd = hashCell(ivec2(q));
    vec2 xy = f-vec2(0.32*rnd-0.16,0.32*fract(37.0*rnd)-0.16);
    return vec3(xy,sqrt(max(0.0,0.195-dot(xy,xy))));
}
vec3 lightSurface(vec3 p, vec3 n, vec3 ray, vec3 color, float ao, float rough) {
    vec3 sun = sunlight();
    vec2 ground = p.xz-sun.xz/sun.y*p.y;
    vec2 at = (vec2(clamp(ground.x+5.0,0.0,10.0),fract(ground.y/18.0)*18.0)*20.0+vec2(1.0))/vec2(202.0,362.0);
    vec4 oc = shadeLinear(at);
    float cover = oc.w*smoothstep(0.013,0.26,oc.y-p.y);
    float diff = sat(dot(n,sun)*0.74+0.29);
    float depth = 3.456-p.y;
    vec2 focusUV = (fract((p.xz+depth*slopeSun())/vec2(6.0,9.0))*vec2(192.0,288.0)+vec2(1.0))/vec2(194.0,290.0);
    vec2 gain = fluxLinear(focusUV).xy;
    float f = mix(gain.x,gain.y,smoothstep(1.38,3.20,depth));
    float spec = pow(sat(dot(n,normalize(sun-ray))),mix(68.0,7.0,rough));
    f = f*0.83+gain.x*0.21;
    float focusGain = smoothstep(0.79,2.57,f);
    float caustic = caustics*(0.127+0.126*f+0.157*pow(min(3.51,f),2.41)*focusGain);
    vec3 light = (0.12+0.88*ao)*(0.132+0.993*diff)*(0.34+caustic)*mix(vec3(1.19,1.0,0.91),vec3(0.829,1.018,1.061),focusGain);
    vec3 ambient = vec3(0.044,0.097,0.137)*(0.61+0.39*n.y)*ao;
    return color*(ambient+(1.0-0.51*cover)*light)+vec3(spec*ao*0.17*(1.0-rough)*(1.0-cover));
}

vec3 reefColor(vec3 p, vec3 ray, float t) {
    vec4 data = bedAt(p.xz);
    float eps = 0.008+0.0016*t;
    vec2 off = vec2(eps,0.0);
    vec3 n = normalize(vec3(bedAt(p.xz-off.xy).x-bedAt(p.xz+off.xy).x,2.0*eps,bedAt(p.xz-off.yx).x-bedAt(p.xz+off.yx).x));
    vec2 q = vec2(p.x+0.381*p.y,p.z+0.698*p.y);
    float pores = noise2Z(q*98.0,1764.0);
    float grit = noise2Z(q*219.0,3942.0);
    float bio = fbm3Z(q*10.0,180.0);
    // Blend another projection on steep rock to keep pore size in world space.
    float flankWeight = smoothstep(0.13,0.57,abs(dot(n,normalize(vec3(-0.381,1.0,-0.698)))));
    vec2 side = vec2(p.x-p.y*0.74,p.z-p.y*0.89);
    float rockGrit = noise2Z(side*87.0,1566.0);
    pores = mix(pores,rockGrit,0.81*(1.0-flankWeight));
    float cover = smoothstep(0.047, 0.841, max(data.g,0.9*smoothstep(0.031,0.139,p.y)));
    vec3 coralSand = vec3(0.841,0.894,0.832) * (0.84 + 0.34 * grit);
    vec3 darkReef = vec3(0.11, 0.10, 0.11);
    vec3 warmLimestone = vec3(0.54, 0.46, 0.32);
    vec3 corallinePink = vec3(0.57, 0.371, 0.341);
    vec3 rock = mix(darkReef, warmLimestone, clamp(0.30 + bio * 0.78, 0.0, 1.0)) * (0.52 + 0.92 * pores);
    rock = mix(rock, corallinePink * (0.58 + 0.85 * data.w), data.b * smoothstep(0.32, 0.74, bio) * 0.75);
    float grain = noise2Z(q*72.0,1296.0);
    float stain = smoothstep(0.37,0.72,bio+0.21*(pores-0.5));
    float chip = smoothstep(0.583,0.75,grain)*smoothstep(0.39,0.76,0.3*pores+0.71*bio);
    coralSand *= 0.630+0.26*grit+0.16*pores+0.134*bio;
    coralSand = mix(coralSand,vec3(0.341,0.276,0.21),0.51*chip);
    rock *= (0.38+1.27*grain)*(0.72+0.36*stain);
    float flank = noise2Z(vec2(p.x+0.83*p.y,p.z-0.37*p.y)*38.0,684.0);
    rock = mix(rock,rock*vec3(1.17,0.821,0.66),smoothstep(0.43,0.61,flank));
    vec3 color = mix(coralSand,rock,cover);
    n = normalize(n+vec3(pores-0.49,0.0,grit-0.5)*(0.063+0.77*cover));
    float occlusion = mix(0.83,0.53+0.47*data.w,cover);
    return lightSurface(p,n,ray,color,occlusion,0.94-0.26*pores);
}

vec3 bloomColor(vec3 p, vec3 ray, vec4 hit) {
    int i = int(hit.y)%96;
    int j = int(hit.z);
    vec4 a = texelFetch(stemTex,ivec2(j,i),0);
    vec4 b = texelFetch(stemTex,ivec2(j+1,i),0);
    vec4 root = texelFetch(rootTex,ivec2(0,i),0);
    vec4 gene = texelFetch(rootTex,ivec2(1,i),0);
    vec3 dp = (p-root.xyz)/root.w;
    vec3 n = normalize(p-mix(a.xyz,b.xyz,hit.w));
    vec2 s = vec2(dp.x+dp.z*0.67,dp.y+dp.z*0.59);
    float polyp = noise2(s*88.0+vec2(0.3*noise2(dp.zy*24.0)));
    float ridge = noise2(dp.zy*77.0);
    polyp = mix(polyp,ridge,0.41);
    float toe = noise2(s*31.0);
    vec3 parent = vec3(0.971,0.649,0.227);
    if (gene.y>0.279) { parent=vec3(0.691,0.41,0.879); }
    if (gene.y>0.509) { parent=vec3(0.96,0.366,0.35); }
    if (gene.y>0.744) { parent=vec3(0.891,0.57,0.218); }
    if (gene.y>0.927) { parent=vec3(0.58,0.73,0.461); }
    if (j<16 && (gene.z>=0.235 || j>0)) {
        vec3 head = normalize(p-b.xyz);
        vec2 cells = vec2(head.x+0.53*head.z,head.y-0.36*head.z);
        vec3 bump = papilla(cells,18.0);
        float fold = 0.5+0.5*sin(24.0*noise2(cells*6.23)+8.83*noise2(cells*11.81));
        float growth = smoothstep(0.083,0.4,bump.z);
        vec3 stone = mix(vec3(0.221,0.171,0.149),vec3(0.617,0.517,0.393),gene.x);
        stone = mix(stone,parent,0.194)*(0.41+0.47*polyp+0.31*fold+0.27*growth);
        n = normalize(n+vec3(bump.x,0.0,bump.y)*bump.z*6.1+vec3(toe-0.5,polyp-0.5,fold-0.5)*0.46);
        return lightSurface(p,n,ray,stone,0.61+0.39*sat(n.y),0.83);
    }
    if (gene.z>=0.235 && gene.z<0.394) {
        vec2 st = vec2(dp.x+0.61*dp.y,dp.z-0.71*dp.y);
        float maze = noise2(st*8.5)+0.4*noise2(st*17.0);
        float flow = 22.0*maze+14.0*noise2(st*12.0+vec2(maze*2.4));
        float ridgeH = smoothstep(0.09,0.91,0.5+0.5*cos(flow));
        vec3 tissue = mix(vec3(0.317,0.23,0.137),vec3(0.816,0.63,0.297),ridgeH);
        tissue = mix(tissue,tissue*vec3(1.271,0.811,1.083),gene.y);
        n = normalize(n+vec3(sin(flow),0.0,cos(flow))*(0.21+0.57*polyp));
        return lightSurface(p,n,ray,tissue*(0.54+0.91*polyp),0.49+0.45*sat(dp.y),0.721);
    }
    vec3 col = parent;
    float h = clamp(dp.y * 1.38, 0.0, 1.0);
    float outer = clamp(length(dp.xz) * 0.94 + dp.y * 0.65, 0.0, 1.0);
    float cap = pow(clamp(hit.w, 0.0, 1.0), 3.4) * step(0.34,b.w);
    if (gene.z<0.235 && j>=16) {
        vec2 tilt = (gene.xy-vec2(0.5))*0.243;
        vec3 off = p-b.xyz;
        float dy = (off.y-dot(off.xz,tilt))*57.1536;
        n = normalize(vec3(off.x-dy*tilt.x,dy,off.z-dy*tilt.y));
        vec3 bump = papilla(dp.xz-0.022*ray.xz*(1.0-n.y),36.0);
        float rad = length(dp.xz);
        float rings = 0.5 + 0.5 * sin(rad * 42.0 + polyp * 3.5);
        float rimEdge = smoothstep(0.631,0.931,rad+0.071*toe);
        n = normalize(n + vec3(bump.x, 0.0, bump.y) * bump.z * 9.5);
        vec3 plateBase = mix(col, vec3(0.76, 0.394, 0.267), 0.55);
        plateBase *= (0.21 + 1.29 * bump.z) * (0.84 + 0.24 * rings);
        col = mix(plateBase, vec3(1.0, 0.894, 0.701), rimEdge * 0.62 + bump.z * 0.22);
        h = clamp(0.45 + n.y * 0.55, 0.0, 1.0);
    } else {
        n = normalize(n + vec3(polyp - 0.5, toe - 0.5, 0.0) * 0.52);
        vec3 paleTip = mix(vec3(0.98, 0.90, 0.80), vec3(0.88, 0.84, 0.98), step(0.22, gene.y) * (1.0 - step(0.48, gene.y)));
        col = mix(col, paleTip, clamp(0.52 * cap + 0.06 * h, 0.0, 0.82));
        col *= (0.34 + 1.12 * polyp) * (0.44 + 0.78 * h);
    }

    float ao = (0.31+0.69*h)*(0.49+0.51*outer);
    if (gene.z>=0.235) {
        vec3 uvw = (p-a.xyz)/a.w;
        vec2 skin = vec2(uvw.x+0.37*uvw.z,uvw.y+0.83*uvw.z);
        vec3 cup = papilla(skin,1.87);
        col *= 0.71+0.96*cup.z;
        n = normalize(n+vec3(cup.xy,0.0)*cup.z*4.71);
    }
    vec3 light = lightSurface(p,n,ray,col,ao,0.63+0.22*toe);
    vec3 scatter = col*ao*sq(1.0-abs(dot(n,ray)))*0.163;
    return light*vec3(1.29,1.03,0.903)+scatter;
}

vec3 daylight(vec3 ray) {
    float shine = sat(dot(ray,airSun()));
    vec3 sky = mix(vec3(0.57,0.657,0.716),vec3(0.157,0.352,0.58),sat(ray.y));
    return (sky+vec3(1.03,0.94,0.81)*(0.58*pow(shine,34.0)+3.6*pow(shine,580.0)))*(0.28+0.86*sunbeams);
}

vec3 overWater(vec3 eye, vec3 ray) {
    // Use the same displaced interface and sun on both sides of the water.
    float extent = 0.308*(0.48+0.82*surface);
    if (eye.y>3.456+extent && ray.y>=0.0) { return daylight(ray); }
    float slope = max(0.00001,-ray.y);
    float d = max(0.0,(eye.y-3.456-extent)/slope);
    if (d>350.0) { return daylight(ray); }
    float last = d;
    float width = 0.0;
    for (int n = 0; n<48; n++) {
        vec3 sampleP = eye+d*ray;
        if (ray.y>=0.0 && sampleP.y>3.456+extent) { return daylight(ray); }
        vec3 g = waveAt(sampleP.xz).xyz;
        float gap = sampleP.y-3.456-g.x;
        if (gap<0.0) { width = d-last; break; }
        last = d;
        float approach = dot(g.yz,ray.xz)-ray.y;
        d += max(0.004,(sqrt(approach*approach+21.4*max(0.0,gap-0.0014))-approach)/10.7);
    }
    if (width==0.0) {
        if (ray.y>=0.0) { return daylight(ray); }
        d = max(0.0,(eye.y-3.456)/slope);
    } else {
        for (int n = 0; n<5; n++) {
            width *= 0.5;
            vec3 sampleP = eye+(d-width)*ray;
            if (sampleP.y<3.456+waveAt(sampleP.xz).x) { d -= width; }
        }
    }
    vec3 p = eye+ray*d;
    // Suppress only wave slopes smaller than a pixel at grazing incidence.
    float footprint = d*1.029*rigFov()*clamp(1.22*resolution.y/resolution.x,1.0,1.71)/(resolution.y*max(0.02,-ray.y));
    vec2 grad = waveAt(p.xz).yz*(1.0-smoothstep(0.4,2.0,footprint))
        +0.436*(1.0-smoothstep(0.1,0.5,footprint))*waveAt(p.xz*4.0+vec2(0.131,-0.074)).yz;
    // Decorrelate the distant patches with a second swell. The phase
    // closes over the camera's full travel along the reef.
    float t = phase();
    float offshore = smoothstep(5.3,18.0,d);
    vec2 wake = vec2(noise2Z(vec2(p.x*0.103+0.153*sin(t),p.z/6.0),3.0),
                     noise2Z(vec2(p.x*0.187+0.21*cos(t),p.z*(5.0/18.0)),5.0))-vec2(0.5);
    vec2 swellUV = vec2(p.x*0.63,p.z*0.5)+wake+vec2(0.06*cos(t),0.09*sin(t));
    vec2 swell = waveAt(swellUV).yz;
    grad = mix(grad,0.64*grad+0.76*swell*(1.0-smoothstep(0.8,3.6,footprint)),offshore);
    vec3 normal = normalize(vec3(-grad.x,1.0,-grad.y));
    vec3 transmitted = refract(ray,normal,0.75);
    float side = sat(-dot(normal,ray));
    float reflection = 0.0204+0.9796*pow(1.0-side,5.0);
    vec3 floorP = p+transmitted*(3.456/max(0.31,-transmitted.y));
    float depth = max(0.1,3.456-bedAt(floorP.xz).x);
    depth = mix(depth,2.0,smoothstep(4.2,9.0,abs(floorP.x)));
    vec2 lens = floorP.xz+depth*slopeSun();
    float focus = causticAt(lens+offshore*wake,depth);
    // Average the light over the expanding footprint of a refracted ray.
    float spread = smoothstep(0.017,0.19,footprint);
    focus = mix(focus,1.0,spread);
    vec3 sea = mix(vec3(0.027,0.34,0.37),vec3(0.006,0.15,0.23),smoothstep(1.3,3.3,depth));
    sea *= 0.74+0.24*focus;
    vec3 color = mix(sea,daylight(reflect(ray,normal)),reflection);
    return mix(color,daylight(ray),smoothstep(42.0,320.0,d));
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = sight(uv);
    if (rigChanged()) { ray = rigDirection(ray,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0)); }
    // A spherical lens port puts each ray on its own side of the wave.
    // The two optical paths meet only across the meniscus on the glass.
    float dome = 0.2;
    float side = -2.0;
    float startD = 0.0;
    vec3 port = eye+dome*ray;
    if (rigChanged() && eye.y>3.456-0.308*(0.48+0.82*surface)-dome) {
        side = (port.y-3.456-waveAt(port.xz).x)/(0.006*dome);
        if (side>=1.0) { return vec4(overWater(port,ray),1.0); }
        // Continue each ray from its own medium throughout the blend.
        // At either edge the remaining path uses the unshifted port.
        eye.y -= max(0.0,0.25+side)*(0.006*dome);
        port.y += max(0.0,0.25-side)*(0.006*dome);
        startD = dome;
    }
    float rock = terrain(eye,ray);
    float top = seaHit(eye,ray,startD);
    vec4 hit = garden(eye,ray,uv,min(rock,top));
    vec3 p = eye+ray*hit.x;
    vec3 color = seaColor(ray);
    if (hit.y>=0.0) {
        color = bloomColor(p+vec3(0.0,0.0,18.0*floor(hit.y/96.0)),ray,hit);
    } else if (top<rock) {
        color = seaRoof(p,ray,hit.x);
    } else if (rock<17.0) {
        color = reefColor(p,ray,hit.x);
        // The authored reef ends in open water. Bring in its continuation
        // through the same water column as the view leaves the rail.
        if (abs(p.x)>4.8 && rigChanged()) {
            float coverage = rigBlend();
            if (coverage<1.0) {
                color = mix(seaColor(ray),color,coverage);
                hit.x = mix(24.0,hit.x,coverage);
            }
        }
    }
    vec4 fish = shoal(eye,ray,hit.x);
    if (fish.w<hit.x) {
        float fade = smoothstep(0.65,1.49,fish.w)*(1.0-smoothstep(9.0,12.5,fish.w));
        color = mix(color,fish.rgb,fade);
        hit.x = mix(hit.x,fish.w,fade);
    }
    vec3 wet = waterPath(color,uv,ray,hit.x)+bubbles(eye,ray,hit.x);
    if (side> -1.0) {
        wet = mix(wet,overWater(port,ray),smoothstep(-1.0,1.0,side))*(1.0-0.45*sq(1.0-side*side)*(1.0-side*side));
    }
    return vec4(wet,1.0);
}

void main() { fragColor = draw(v_texCoord); }
