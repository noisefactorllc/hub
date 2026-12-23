#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float swell;
uniform float squall;
uniform float horizonBreak;
uniform float spray;
uniform float basalt;
uniform float drift;
uniform float exposure;
uniform sampler2D squallTex;
uniform sampler2D pillarsTex;
uniform sampler2D soilTex;
uniform sampler2D peakTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
// The view is constant during traversal. Evaluate it once per ray.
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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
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

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x + 0.60 * q.y, -0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

float bell(float x) { return exp(-x*x); }
float centerX(float z) {
    float a = z*(TAU/36.0);
    return 0.57*sin(a)-0.23*cos(2.0*a+0.5);
}
vec3 camera(float z, float t) {
    float sway = (drift-0.5)*1.67+0.217*sin(t);
    return vec3(centerX(z)+sway,3.57+0.181*sin(2.0*t),z);
}
vec3 viewRay(vec2 uv, float t, vec3 eye) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.31);
    vec3 ahead = vec3(centerX(eye.z+16.0)+0.16*eye.x,-0.611+0.37*sin(t),eye.z+16.0);
    vec3 fwd = normalize(ahead-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    return normalize(0.731*fwd+film.x*right+film.y*up);
}
// The program view turns about a level frame at the heading of the shot.
// The tilt of the shot belongs to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station(float t) {
    vec3 eye = camera(fract(travel)*PERIOD_Z,t);
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5),t,eye));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],4.0);
    }
    return eye;
}
vec3 gaze(vec2 uv, float t) {
    vec3 eye = camera(fract(travel)*PERIOD_Z,t);
    if (!moved) { return viewRay(uv,t,eye); }
    mat3 axes = level(viewRay(vec2(0.5),t,eye));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5),t,eye),axes[0],axes[1],axes[2]);
}
// A high eye sees farther over the rocks and the swell.
float sight(vec3 eye) {
    if (!moved) { return 1.0; }
    return 1.0+0.07*max(0.0,eye.y-5.0);
}
vec3 skyTone(vec3 d) {
    float up = max(d.y,0.0);
    float gap = bell(2.11*(d.x-0.14))*exp(-6.3*up);
    // The storm breaks ahead only.
    if (moved) { gap *= smoothstep(-0.35,0.25,d.z); }
    vec3 cloud = mix(vec3(0.081,0.117,0.19),vec3(0.42,0.411,0.39),exp(-5.31*up));
    return cloud+vec3(0.91,0.59,0.31)*gap*horizonBreak;
}

// A staggered lattice with a common lean keeps the flutes interlocked.
vec2 columnAt(vec2 p) {
    vec2 size = vec2(0.433012702,0.75);
    vec2 a = floor(p/size+vec2(0.5))*size;
    vec2 b = (floor(p/size)+vec2(0.5))*size;
    if (dot(a-p,a-p)<dot(b-p,b-p)) { return a; }
    return b;
}
vec3 tilted(vec3 p) { return vec3(p.x+0.103*p.y,p.y,p.z-0.073*p.y); }
vec3 walls(vec2 u) {
    return vec3(u.x,0.5*u.x+0.866025404*u.y,-0.5*u.x+0.866025404*u.y);
}
vec4 pillar(vec2 center) {
    int x = int(floor(center.x/0.433012702+36.11));
    int y = int(wrapMod(floor(center.y/0.375+0.5),96.0));
    return texelFetch(pillarsTex,ivec2(clamp(x,0,71),y),0);
}

// Advance from face to face. A narrow shoulder below the lip closes the
// joints, while the irregular exposed columns have individual widths.
vec4 cliff(vec3 eye, vec3 ray, float bound) {
    vec3 origin = tilted(eye);
    vec3 d = tilted(ray);
    vec3 speed = walls(d.xz);
    vec3 side = step(vec3(0.0),speed)*2.0-vec3(1.0);
    vec3 inv = side/max(vec3(0.000001),abs(speed));
    float vy = (2.0*step(0.0,d.y)-1.0)/max(abs(d.y),0.000001);
    float nearT = max(0.0,2.04-abs(origin.x))/max(0.00001,abs(d.x));
    float limit = min(bound,33.0);
    if (moved) {
        // Meet the rocks at their tops, or at their outer edge.
        limit = min(bound,33.0*sight(eye));
        if (origin.y>14.5) { nearT = max(nearT,(origin.y-14.5)/max(0.000001,-d.y)); }
        float beside = abs(origin.x)-15.2;
        if (beside>0.0) {
            nearT = max(nearT,beside/max(0.000001,abs(d.x)));
            if (origin.x*d.x>=0.0) { nearT = limit; }
        }
    }
    vec2 center = columnAt(origin.xz+d.xz*min(nearT,bound));
    for (int k = 0; k<211; k++) {
        if (nearT>=limit) { break; }
        if (abs(center.x)>14.71 && (!moved || (abs(center.x)>15.3 && center.x*d.x>0.0))) { break; }
        vec3 diff = walls(origin.xz-center);
        vec3 ends = (0.216506351*side-diff)*inv;
        float endT = min(ends.x,min(ends.y,ends.z));
        vec4 shape = pillar(center);
        vec2 tilt = vec2(shape.w-0.51,fract(shape.w*9.71)-0.5)*1.93;
        float angle = d.y-dot(tilt,d.xz);
        float a = (shape.y-origin.y)*vy;
        float top = shape.x-origin.y+dot(tilt,origin.xz-center);
        float b = top*(2.0*step(0.0,angle)-1.0)/max(abs(angle),0.000001);
        float floorT = nearT;
        float ceilT = min(limit,endT);
        if (d.y>=0.0) { floorT=max(floorT,a); } else { ceilT=min(ceilT,a); }
        if (angle>=0.0) { ceilT=min(ceilT,b); } else { floorT=max(floorT,b); }
        if (shape.x>shape.y && shape.x> -1.61 && floorT<ceilT) {
            vec3 first = (-shape.z*side-diff)*inv;
            vec3 last = (shape.z*side-diff)*inv;
            float faceT = max(floorT,max(first.x,max(first.y,first.z)));
            float next = min(ceilT,min(last.x,min(last.y,last.z)));
            if (faceT>=next) { faceT=limit; }
            float shoulder = (top-0.27-0.59*shape.w)*(2.0*step(0.0,angle)-1.0)/max(abs(angle),0.000001);
            float start = floorT;
            float stop = min(ceilT,shoulder);
            if (angle<0.0) { start = max(floorT,shoulder); stop = ceilT; }
            if (start<stop) { faceT=min(faceT,start); }
            if (faceT<limit) { return vec4(faceT,center,shape.w); }
        }
        if (ends.x<=min(ends.y,ends.z)) {
            center.x += 0.433012702*side.x;
        } else if (ends.y<=ends.z) {
            center += vec2(0.216506351,0.375)*side.y;
        } else {
            center += vec2(-0.216506351,0.375)*side.z;
        }
        nearT = max(nearT,endT);
    }
    return vec4(bound,0.0,0.0,-1.0);
}
vec2 lattice(vec2 p) { return vec2(192.0,0.0)+p*12.0; }
// The swell lies down with the distance.
float swellAt(float far) {
    if (!moved) { return 1.0; }
    return mix(1.0,1.0-smoothstep(24.0,35.0,far),viewShift);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float hill(vec3 eye, vec3 ray, float limit, float miss, bool wrapped) {
    vec2 origin = lattice(eye.xz);
    vec2 velocity = ray.xz/0.08333333333;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float span = min(35.39/max(0.1,ray.z),limit);
    float a = (eye.y-1.19)/max(0.000001,-ray.y);
    float checkTo = 0.0;
    float calm = 1.0;
    float level_ = 1.0;
    if (wrapped) {
        // The map repeats both ways along the channel.
        level_ = length(ray.xz)/sight(eye);
        a = max(0.0,a);
        span = mix(span,min(limit,35.39/max(0.0001,level_)),viewShift);
        if (origin.x<0.0) { a = max(a,0.001-origin.x*inv.x); }
        if (origin.x>=383.0) { a = max(a,0.001+(382.99-origin.x)*inv.x); }
        // Outside it the open sea lies flat, and the eye may meet that first.
        if ((origin.x<0.0 && velocity.x<=0.0) || (origin.x>=383.0 && velocity.x>=0.0) || (a>miss && (origin.x<0.0 || origin.x>=383.0))) { return miss; }
    }
    for (int k = 0; k<417; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;

        vec2 g = origin+velocity*(a+0.000015);
        if (g.x<0.0 || g.x>=383.0) { break; }
        if ((g.y<0.0 || g.y>=431.0) && !wrapped) { break; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-origin)*inv;
            // A ray along a grid line must not wait at it.
            if (wrapped) { boundary += step(boundary,vec2(a+0.00003*viewShift))*8.0*abs(inv); }
            checkTo = min(span,min(boundary.x,boundary.y));
            ivec2 block = ivec2(tile);
            if (wrapped) { block.y = int(wrapMod(tile.y,54.0)); }
            float ceiling = texelFetch(peakTex,block,0).x;
            if (wrapped) {
                if (block.y==53) { ceiling = max(ceiling,texelFetch(peakTex,ivec2(block.x,0),0).x); }
                ceiling = max(ceiling,0.0);
            }
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        if (wrapped) { next += step(next,vec2(a+0.00003*viewShift))*abs(inv); }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        ivec2 j = i+ivec2(0,1);
        if (wrapped) {
            i.y = int(wrapMod(cell.y,432.0));
            j.y = int(wrapMod(cell.y+1.0,432.0));
            calm = swellAt(a*level_);
        }
        float h00 = calm*texelFetch(soilTex,i,0).x;
        float h10 = calm*texelFetch(soilTex,i+ivec2(1,0),0).x;
        float h01 = calm*texelFetch(soilTex,j,0).x;
        float h11 = calm*texelFetch(soilTex,j+ivec2(1,0),0).x;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = origin+velocity*a-cell;
            vec2 sl = vec2(h10-h00,h01-h00);
            float twist = h00-h10-h01+h11;
            float c = h-h00-dot(uv,sl)-twist*uv.x*uv.y;
            if (c<=0.0) { return a; }
            float m = ray.y-dot(velocity,sl)-twist*dot(uv,velocity.yx);
            float q = -twist*velocity.x*velocity.y;
            float disc = m*m-4.0*q*c;
            if (disc>=0.0) {
                float denom = sqrt(disc)-m;
                if (denom>0.0000001) {
                    float root = a+2.0*c/denom;
                    if (root<=b) { return root; }
                }
            }
        }
        a = max(a+0.00001,b);
    }
    if (wrapped) { return miss; }
    return limit-12.0;
}
float ocean(vec3 eye, vec3 ray, float shift) {
    vec3 local = vec3(eye.xy,eye.z-shift);
    if (ray.y>=0.0) {
        // Between the waves a crest can stand above the eye.
        if (moved && eye.y<1.19) { return hill(local,ray,(1.19-eye.y)/max(0.0001,ray.y),10000.0,true); }
        if (moved) { return 10000.0; }
        return 4096.0;
    }
    float level = eye.y/(-ray.y);
    if (moved && eye.y<1.19) { return hill(local,ray,(eye.y+1.19)/(-ray.y),max(0.0,level),true); }
    // Specialize the inner cell walk before entering the water grid.
    if (!moved) { return hill(local,ray,level+12.0,level,false); }
    return hill(local,ray,level+12.0,level,true);
}
vec4 seaPatch(vec2 q) {
    ivec2 cell = ivec2(q);
    ivec2 next = cell+ivec2(0,1);
    if (next.y>431) { next.y = 0; }
    vec2 f = fract(q);
    vec4 a = texelFetch(soilTex,cell,0);
    vec4 b = texelFetch(soilTex,cell+ivec2(1,0),0);
    vec4 c = texelFetch(soilTex,next,0);
    vec4 d = texelFetch(soilTex,next+ivec2(1,0),0);
    return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);
}
vec4 seaData(vec2 p) {
    vec2 uv = lattice(p);
    vec2 edge = clamp(uv,vec2(0.0),vec2(382.999,430.999));
    if (!moved || (uv.x==edge.x && uv.y==edge.y)) { return seaPatch(edge); }
    // Blend the two heights, never the addresses on opposite shores.
    vec2 q = lattice(vec2(16.0-abs(wrapMod(p.x+16.0,64.0)-32.0),p.y));
    q = vec2(clamp(q.x,0.0,382.999),min(wrapMod(q.y,432.0),431.999));
    vec4 swellData = seaPatch(q);
    float weight = viewShift;
    if (weight>=1.0) { return swellData; }
    return mix(seaPatch(edge),swellData,weight);
}
vec3 oceanLight(vec3 eye, vec3 p, vec3 ray, float range, float shift, float t) {
    float depth = range/sight(eye);
    vec2 local = vec2(p.x,p.z-shift);
    vec4 h = seaData(local);
    float calm = swellAt(length(p.xz-eye.xz)/sight(eye));
    h.x *= calm;
    float lull = 0.0;
    if (moved && eye.y>4.5) {
        // From above, groups of crests stand out from the regular swell.
        float group = 0.61*noise2Z(p.xz*vec2(0.071,3.0/36.0),3.0)+0.39*noise2Z(p.xz*vec2(0.19,7.0/36.0),7.0);
        lull = viewShift*smoothstep(4.5,15.0,eye.y)*(1.0-smoothstep(0.31,0.71,group));
        h.x -= 0.61*lull;
        h.w -= 0.83*lull;
    }
    vec2 off = vec2(0.059,0.0);
    vec2 slope = vec2(seaData(local-off).x-seaData(local+off).x,seaData(local-off.yx).x-seaData(local+off.yx).x)/0.118*calm*(1.0-0.57*lull);
    vec2 a = vec2(0.23*sin(t),0.41*cos(t));
    float lace = fbm3Z(vec2(p.x*2.61,p.z*2.5)+a+vec2(0.31*h.x),90.0);
    float fine = noise2Z(vec2(p.x*6.8+lace*1.91,p.z*7.0-lace*1.13),252.0);
    float web = noise2Z(vec2(p.x*14.0-fine*1.47,p.z*14.0)+a,504.0);
    float grains = noise2Z(p.xz*39.0+vec2(fine)+a,1404.0);
    slope += vec2(lace+0.49*web-0.721,fine+0.39*grains-0.693)*(0.41+0.34*swell);
    vec3 n = normalize(vec3(slope.x,1.0,slope.y));
    vec3 refl = reflect(ray,n);
    float fresnel = 0.089+0.371*pow(1.0-sat(dot(n,-ray)),4.1);
    vec3 albedo = mix(vec3(0.007,0.019,0.027),vec3(0.014,0.087,0.092),smoothstep(0.09,0.51,h.x));
    vec3 sky = skyTone(refl)*(0.41+0.41*lace);
    float coast = 1.0-smoothstep(2.71,7.71,abs(p.x+refl.x*3.1-centerX(p.z)));
    float offing = 0.0;
    if (moved) {
        // Outside the rocks the sea lies open to the sky again.
        offing = viewShift*smoothstep(12.9,17.3,abs(p.x)+3.1*(lace-0.5)+5.7*(noise2Z(p.xz*vec2(0.37,16.0/36.0),16.0)-0.5));
        coast = max(coast,offing);
    }
    vec3 color = mix(albedo,sky,fresnel*(0.19+0.81*coast));
    vec3 sun = normalize(vec3(0.14,0.121,1.0));
    float blaze = pow(sat(dot(refl,sun)),28.0)*(0.29+0.67*grains);
    color += vec3(0.271,0.241,0.211)*blaze*horizonBreak*coast*(1.0-0.83*lull);
    float side = 2.0*step(0.0,p.x)-1.0;
    float x = abs(p.x-centerX(p.z));
    float z = wrapMod(p.z-13.11-side*1.37+18.0,36.0)-18.0;
    float arch = length(vec2(x-5.1-0.57*side,z))-1.13;
    float ledge = 7.6+1.13*sin(p.z*TAU/36.0+side*1.27)-x;
    float nearRock = min(ledge,arch);
    float edge = 0.0;
    if (x>2.51 && abs(p.x)<14.0 && depth<31.0) {
        vec2 u = tilted(p).xz;
        for (int k = 0; k<7; k++) {
            float theta = float(k)*2.39996;
            float r = 0.147+0.21*float(k);
            vec2 pos = columnAt(u+r*vec2(cos(theta),sin(theta)));
            vec4 shelf = pillar(pos);
            edge += smoothstep(-0.29,0.17,shelf.x-p.y)*step(shelf.y,p.y+0.47)*(0.53-0.27*r);
        }
    }
    float white = 1.0-smoothstep(0.0,2.31,nearRock+0.87*(lace-0.5));
    edge *= 1.0-smoothstep(27.0,31.0,depth);
    white = sat(white*0.79*(1.0-offing)+edge);
    float filament = 1.0-smoothstep(0.013,0.081,abs(lace+0.39*fine+0.17*web+0.131*grains-0.89));
    float foam = white*(0.39+0.79*filament+0.41*web);
    foam += smoothstep(0.51,1.01,h.w+0.67*(fine-0.47))*(0.11+0.81*filament);
    foam += 0.51*filament*smoothstep(0.47,0.89,lace+0.31*web);
    foam *= (0.36+0.69*spray+0.37*grains);
    vec3 froth = vec3(0.317,0.411,0.49)*(0.51+0.49*n.y)*(0.47+0.63*web);
    color = mix(color,froth,sat(foam));
    float farMix = smoothstep(19.0,47.0,depth);
    return mix(color,vec3(0.131,0.159,0.19)*(0.81+0.39*lace),farMix);
}

vec3 rockLight(vec3 p, vec3 ray, vec4 hit, float t) {
    vec2 u = tilted(p).xz-hit.yz;
    vec3 f = walls(u);
    vec3 g = abs(f);
    vec4 data = pillar(hit.yz);
    float radius = data.z;
    vec2 tilt = vec2(hit.w-0.51,fract(hit.w*9.71)-0.5)*1.93;
    float crest = data.x+dot(tilt,u);
    float shoulder = crest-0.27-0.59*hit.w;
    if (p.y<shoulder-0.0001) { radius=0.216506351; }
    vec3 side = 2.0*step(vec3(0.0),f)-vec3(1.0);
    vec3 weight = max(g-vec3(radius-0.021),vec3(0.0))*side;
    vec2 across = vec2(weight.x+0.5*(weight.y-weight.z),0.8660254*(weight.y+weight.z));
    float up = max(0.0,0.026-crest+p.y)-max(0.0,0.02+data.y-p.y);
    if (max(g.x,max(g.y,g.z))>data.z+0.002) { up += max(0.0,0.026-abs(shoulder-p.y)); }
    across -= tilt*max(0.0,up);
    vec3 face = vec3(across.x,up+dot(across,vec2(0.103,-0.073)),across.y);
    vec3 n = normalize(face-ray*0.000001);
    float z = wrapMod(hit.z,36.0);
    vec2 base = vec2(u.x+0.81*u.y+hit.w*12.0,p.y+0.26*u.x-0.41*u.y);
    if (n.y>0.67) { base = u+vec2(hit.w*63.0); }
    float stria = fbm4(base*vec2(29.41,3.11));
    float flake = fbm4(base*vec2(8.71,19.01)+vec2(stria*0.39));
    float grain = noise2(base*131.1);
    float band = p.y*1.137+0.17*p.x+0.12*z+0.097*flake+0.31*hit.w;
    float joint = abs(fract(band)-0.5);
    float crack = smoothstep(0.003,0.059,joint);
    float ore = sat(0.31*hit.w+0.611*stria+0.51*flake);
    vec3 albedo = mix(vec3(0.004,0.006,0.009),vec3(0.161,0.143,0.13),sq(ore));
    albedo *= (0.23+1.21*flake+0.41*grain)*(0.19+0.81*crack);
    vec3 rough = vec3(stria-0.5,flake-0.5,grain-0.5);
    vec3 normal = normalize(n+rough*(0.83+0.69*basalt));
    vec3 sun = normalize(vec3(0.23,0.21,1.0));
    float direct = sat(dot(sun,normal));
    float occlusion = 0.0;
    for (int j = 0; j<3; j++) {
        vec2 q = hit.yz+vec2(float(j-1)*0.81,0.631);
        vec4 h = pillar(columnAt(q));
        occlusion += sat(h.x-p.y-0.19)*sat(p.y+0.57-h.y);
    }
    float exposed = exp(-occlusion*0.39);
    vec3 light = vec3(0.237,0.331,0.457)*(0.71+0.37*n.y);
    light += vec3(1.49,1.031,0.721)*direct*horizonBreak;
    vec3 col = albedo*light*(0.31+0.69*exposed);
    vec3 bounce = reflect(ray,normal);
    float wet = (1.0-smoothstep(0.31,3.741,p.y))*(0.261+0.73*stria)+0.13*grain;
    float sheen = pow(1.0-sat(-dot(normal,ray)),4.0);
    col += skyTone(bounce)*(0.011+0.261*sheen)*wet*sat(bounce.y+0.19)*exposed;
    float splash = sin(t*5.0+1.0471975512*z+0.83*p.x);
    float run = fbm3Z(vec2(base.x*19.0+2.0*flake,base.y*5.91+9.0*fract(time)),9.0);
    float fall = smoothstep(0.33,0.79,run+0.31*stria);
    float spill = 1.0-smoothstep(0.11,0.79,abs(p.y)+0.37*splash-0.39*stria);
    col += vec3(0.111,0.153,0.191)*sq(fall)*spill*(0.39+0.79*spray);
    return col;
}
vec3 cloudsAt(vec2 uv) {
    vec2 dims = vec2(textureSize(squallTex,0));
    vec2 q = clamp(uv*dims-vec2(0.5),vec2(0.0),dims-vec2(1.001));
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    vec4 a = mix(texelFetch(squallTex,i,0),texelFetch(squallTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(squallTex,i+ivec2(0,1),0),texelFetch(squallTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y).rgb;
}
// Looking straight at a shore, the surf is one long sheet at its foot.
float surf(vec3 ray, vec3 eye, float t, float depth) {
    float side = 2.0*step(0.0,ray.x)-1.0;
    float r = (side*7.41-eye.x)/(side*max(0.000001,abs(ray.x)));
    if (r<=0.0 || r>=min(depth+0.7,24.0)) { return 0.0; }
    vec3 p = eye+ray*r;
    if (p.y>=3.13 || p.y<= -0.87) { return 0.0; }
    float burst = 0.67+0.33*cos(t*4.0+p.z*TAU/9.0+0.37*p.x);
    float shear = max(0.0,p.y)*0.273;
    vec2 q = vec2(p.y*1.91-0.57*burst+7.0*side,(p.z-shear)*1.5);
    float curl = noise2Z(q+vec2(0.31*sin(t),0.0),54.0)-0.5;
    float v = fbm3Z(q+vec2(-shear*curl,0.0),54.0);
    float top = 1.73+0.83*burst+0.679*curl;
    float fringe = smoothstep(-0.87,-0.17,p.y)*(1.0-smoothstep(top-1.33,top,p.y));
    float feather = smoothstep(0.0,1.0,depth+0.7-r)*smoothstep(1.1,2.3,r)*(1.0-smoothstep(17.0,23.0,r));
    return 1.7*feather*fringe*smoothstep(0.23,0.69,v)*bell(max(0.0,p.y-0.17)/(0.19+1.13*burst));
}
vec3 atmosphere(vec3 ray, vec3 eye, float t, float depth, vec3 color) {
    vec3 col = color;
    float rainX = (ray.x-0.131*ray.y)/ray.z-0.093*sin(t);
    if (moved && ray.z<0.42) {
        // More curtains hang around the horizon, off both quarters.
        float a = atan(ray.x,ray.z+0.000001*step(abs(ray.z),0.0000005));
        rainX = mix(9.0,1.17*(abs(a)-2.03)-0.131*ray.y-0.093*sin(t),viewShift);
    }
    float streak = fbm4(vec2(rainX*19.1,ray.y*1.51+0.121*cos(t)));
    float rain = bell(4.91*(rainX+0.19))*smoothstep(0.29,1.11,streak+0.19)*(1.0-smoothstep(0.031,0.219,abs(ray.y-0.07)));
    col = mix(col,vec3(0.081,0.097,0.131),sat(1.59*squall*rain)*smoothstep(26.0,56.0,depth));
    if (abs(ray.y)<0.79 && spray>0.0) {
        float layer = floor(eye.z/2.0);
        float plume = 0.0;
        float sense = 1.0;
        float weight = 1.0;
        if (moved) {
            // The sheets of spray stand on both sides of a turned eye.
            if (ray.z<0.0) { sense = -1.0; layer += 1.0; }
            weight = mix(1.0,smoothstep(0.08,0.33,abs(ray.z)),viewShift);
            plume = surf(ray,eye,t,depth)*(1.0-weight);
        }
        for (int j = 0; j<13; j++) {
            float z = (layer+sense*(float(j)+1.0))*2.0;
            float r = (z-eye.z)/ray.z;
            if (weight<=0.0) { break; }
            if (r>=depth) { break; }
            vec3 p = eye+ray*r;
            if (p.y>=3.13 || p.y<= -0.87) { continue; }
            float dx = abs(p.x-centerX(z));
            float width = 7.91+1.13*sin(z*TAU/36.0+(2.0*step(0.0,p.x)-1.0)*1.27);
            float arch = bell((wrapMod(z+4.89,36.0)-18.0)*0.391);
            float coast = max(bell((dx-width)*0.991),bell((dx-5.1)*1.11)*arch);
            if (coast<=0.005) { continue; }
            coast *= smoothstep(0.005,0.079,coast);
            float burst = 0.67+0.33*cos(t*4.0+z*TAU/9.0+0.37*p.x);
            // Wind shears the upwash. Its upper fringe breaks into wisps
            // before the slice bounds, including at the peak of a surge.
            float shear = max(0.0,p.y)*0.273;
            vec2 q = vec2(p.x*1.731+0.311*cos(t)-shear,p.y*1.91-0.57*burst+wrapMod(z,36.0));
            float curl = noise2(q*1.731+vec2(sin(t),cos(t)))-0.5;
            float v = fbm4(q+vec2(0.31*curl,-shear*curl));
            float plumeTop = 1.73+0.83*burst+0.679*curl;
            float fringe = smoothstep(-0.87,-0.17,p.y)*(1.0-smoothstep(plumeTop-1.33,plumeTop,p.y));
            float feather = smoothstep(0.0,1.0,depth-r)*smoothstep(1.1,2.3,r)*(1.0-smoothstep(17.0,23.0,r));
            plume += weight*feather*coast*fringe*smoothstep(0.23,0.69,v)*bell(max(0.0,p.y-0.17)/(0.19+1.13*burst));
        }
        col = mix(col,vec3(0.471,0.537,0.641),1.0-exp(-plume*spray*2.67*(1.0-smoothstep(0.591,0.79,abs(ray.y)))));
    }
    return col;
}

// An eye under the water or inside a column.
bool sunk(vec3 eye, float shift) {
    if (eye.y<1.19 && eye.y<seaData(vec2(eye.x,eye.z-shift)).x) { return true; }
    vec2 u = tilted(eye).xz;
    if (abs(u.x)>15.3) { return false; }
    vec2 center = columnAt(u);
    vec4 shape = pillar(center);
    vec2 tilt = vec2(shape.w-0.51,fract(shape.w*9.71)-0.5)*1.93;
    return eye.y>shape.y && eye.y<shape.x+dot(tilt,u-center);
}

vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    float t = TAU*fract(time);
    vec3 eye = station(t);
    vec3 ray = gaze(uv,t);
    float shift = fract(travel)*PERIOD_Z;
    float s = sight(eye);
    float rise = 1.0;
    if (moved) {
        // One dark tone under the water and in the rock.
        if (sunk(eye,shift)) { return vec4(0.006,0.010,0.014,1.0); }
        rise = mix(1.0,max(1.0,eye.y/3.57),viewShift);
    }
    float seaT = ocean(eye,ray,shift);
    vec4 hit = cliff(eye,ray,seaT);
    vec3 sky = cloudsAt(uv);
    if (ray.y>0.0) {
        vec2 air = ray.xz/(0.18+ray.y);
        float turbulence = fbm4(air*vec2(9.17,17.71)+vec2(0.57*sin(t),0.69*cos(t)));
        float lowCloud = smoothstep(0.0,0.13,ray.y);
        sky *= 1.0+1.19*(turbulence-0.47)*lowCloud;
        float wisp = smoothstep(0.61,0.83,turbulence)*bell((ray.y-0.069)*15.7);
        sky = mix(sky,vec3(0.21,0.211,0.213),wisp*0.47*smoothstep(0.0,0.05,ray.y));
    }
    vec3 col = sky;
    if (seaT<207.0*rise && (hit.w<0.0 || hit.x>28.0*s)) { col = mix(oceanLight(eye,eye+seaT*ray,ray,seaT,shift,t),sky,smoothstep(156.0*rise,207.0*rise,seaT)); }
    if (hit.w>=0.0) {
        vec3 rock = rockLight(eye+hit.x*ray,ray,hit,t);
        float fog = 1.0-exp(-max(0.0,hit.x/s-6.1)*(0.0037+0.0057*squall));
        float farHaze = smoothstep(13.0,29.0,hit.x/s);
        vec3 p = eye+ray*hit.x;
        float cloud = fbm3Z(vec2(0.69*p.x+0.511*p.y+0.141*sin(t),p.z*0.5),18.0);
        float veil = bell((p.y-1.51+0.61*cloud)*0.51);
        vec3 haze = mix(vec3(0.131,0.151,0.19),vec3(0.113,0.131,0.161),farHaze);
        haze *= 0.571+0.731*cloud+0.51*veil;
        rock = mix(rock,haze,max(fog,farHaze*(0.451+0.291*cloud+0.209*veil)));
        float fade = smoothstep(28.0,33.0,hit.x/s);
        col = mix(rock,col,fade);
    }
    return vec4(atmosphere(ray,eye,t,hit.x,col),1.0);
}

void main() { fragColor = draw(v_texCoord); }
