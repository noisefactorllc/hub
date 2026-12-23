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
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D fieldTex;
uniform sampler2D grainTex;
uniform sampler2D cloudTex;
uniform sampler2D crestTex;
uniform sampler2D peakTex;
uniform sampler2D gateTex;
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

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

// Continue the inland columns past the edge of the authored plateau.
float fieldColumn(float x) {
    if (x<0.0 && rigChanged()) {
        float m = -x-1.0;
        m -= 16.0*floor(m/16.0);
        return min(m,15.0-m);
    }
    return clamp(x,0.0,47.0);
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

float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float course() {
    return 48.0*fract(travel)-3.2*sin(6.28318530718*fract(travel));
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

// Sweeping black-sand beach centerline curving gently along the sea-cave arcade
float coveCenterX(float pzLin) {
    float a = pzLin * (6.28318530718 / 24.0);
    return 0.72 * sin(a) - 0.24 * cos(2.0 * a + 0.4);
}

vec3 positionAt(float scroll, float t) {
    float dx = coveCenterX(scroll)+1.37*(drift-0.5)-0.33;
    return vec3(dx,1.29+0.044*cos(2.0*t),0.0);
}
// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span) {
    if (min(height,height+dy*span)>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

vec2 shoreHit(vec3 eye, vec3 ray, float limit, float scroll) {
    vec2 origin = (eye.xz+vec2(9.0,scroll))*12.0;
    vec2 velocity = ray.xz*12.0;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    float span = min(36.0,limit);
    float a = max(0.0,(eye.y-0.184)/max(0.000001,-ray.y));
    if (origin.x<0.0 && velocity.x>0.0) { a = max(a,-origin.x/velocity.x); }
    if (origin.x>=512.0 && velocity.x<0.0) { a = max(a,(512.0-origin.x)/velocity.x); }
    float checkTo = 0.0;
    int steps = 184;
    if (rigChanged()) { steps = 624; }
    for (int k = 0; k<steps; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        vec2 g = origin+velocity*(a+0.00002);
        if (g.x<0.0 || g.x>=512.0) { break; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-origin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = texelFetch(peakTex,ivec2(int(tile.x),(int(tile.y)%72+72)%72),0).x;
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.000015,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-origin)*inv;
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(int(cell.x),(int(cell.y)%576+576)%576);
        vec2 uv = origin+velocity*a-cell;
        float beach = cutPatch(texelFetch(crestTex,i+ivec2(0,576),0),uv,velocity,h,ray.y,b-a);
        float sea = cutPatch(texelFetch(crestTex,i,0),uv,velocity,h,ray.y,b-a);
        if (min(beach,sea)<99.0) { return vec2(a+min(sea,beach),step(sea,beach)); }
        a = max(a+0.000015,b);
    }
    return vec2(100.0,0.0);
}

float heightAt(vec2 p, float zScroll, int band) {
    vec2 q = (p+vec2(9.0,zScroll))*12.0;
    q.x = clamp(q.x,0.0,511.999);
    q.y = wrapMod(q.y,576.0);
    vec4 h = texelFetch(crestTex,ivec2(q)+ivec2(0,band),0);
    vec2 f = fract(q);
    return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
float surfHeight(vec2 xz, float scroll) { return heightAt(xz,scroll,0); }
float beachHeight(vec2 xz, float scroll) { return heightAt(xz,scroll,576); }
vec2 tilt() { return vec2(0.091,-0.057); }

vec2 cellOf(vec2 p) {
    vec2 stride = vec2(0.577350269,1.0);
    vec2 a = floor(p/stride+vec2(0.5))*stride;
    vec2 b = (floor(p/stride)+vec2(0.5))*stride;
    if (dot(p-b,p-b)<dot(p-a,p-a)) { return b; }
    return a;
}

vec4 stone(vec2 c) {
    float row = round(c.y*2.0);
    float col = round(c.x*1.732050808-fract(row*0.5))+24.0;
    return texelFetch(fieldTex,ivec2(vec2(fieldColumn(col),row-96.0*floor(row/96.0))),0);
}

vec2 dip(float key) {
    return (vec2(key,fract(key*19.43))-vec2(0.5))*0.91;
}

vec3 axes(vec2 q) {
    return vec3(q.x,0.5*q.x+0.866025404*q.y,-0.5*q.x+0.866025404*q.y);
}

// Clip the inset prism with a second set of bevels. The chip depth
// varies with the stress of each fracture and falls off below its lip.
vec4 facetCut(vec2 q, vec2 d, vec2 s, float y, float v, float bottom, float topY, float key, float beginT, float endT) {
    vec3 topN = vec3(s.x,1.0+dot(s,tilt()),s.y);
    float a = beginT;
    float b = endT;
    vec3 normal = -(2.0*step(0.0,v)-1.0)*topN;
    if (abs(v)>0.000001) {
        float roof = (topY-y)/v;
        float floorT = (bottom-y)/v;
        a = max(a,min(roof,floorT));
        b = min(b,max(roof,floorT));
    } else if (y<bottom || y>topY) {
        return vec4(0.0,0.0,0.0,100.0);
    }
    if (a>b) { return vec4(0.0,0.0,0.0,100.0); }
    float r = 0.288-0.033*key;
    float depth = 0.029+0.093*fract(key*71.11);
    // Clip all side planes together. Only enter the bevel solver if
    // the first point is actually cut away by an oblique end face.
    vec3 oriented = axes(d);
    vec3 speed = max(abs(oriented),vec3(0.0000001));
    vec3 lines = axes(q);
    vec3 advance = lines*(2.0*step(vec3(0.0),oriented)-vec3(1.0));
    vec3 nearT = (-vec3(r)-advance)/speed;
    vec3 farT = (vec3(r)-advance)/speed;
    float sideT = max(nearT.x,max(nearT.y,nearT.z));
    b = min(b,min(farT.x,min(farT.y,farT.z)));
    if (max(sideT,a)>b || (abs(oriented.x)<1e-7 && abs(lines.x)>r)
        || (abs(oriented.y)<1e-7 && abs(lines.y)>r)
        || (abs(oriented.z)<1e-7 && abs(lines.z)>r)) {
        return vec4(0.0,0.0,0.0,100.0);
    }
    if (sideT>a) {
        vec2 n = vec2(-(2.0*step(0.0,oriented.x)-1.0),0.0);
        if (nearT.y>nearT.x) { n = vec2(0.5,0.866025404)*(-(2.0*step(0.0,oriented.y)-1.0)); }
        if (nearT.z>max(nearT.x,nearT.y)) { n = vec2(-0.5,0.866025404)*(-(2.0*step(0.0,oriented.z)-1.0)); }
        normal = vec3(n.x,dot(n,tilt()),n.y);
        a = sideT;
    }
    float cutSlope = 0.61+0.79*fract(key*37.09);
    float atY = y+a*v;
    vec3 lateral = abs(lines+a*oriented);
    float edge = max(lateral.x,max(lateral.y,lateral.z));
    if (edge<=r-depth+cutSlope*min(topY-atY,atY-bottom)) {
        return vec4(normalize(normal),a);
    }
    for (int j = 0; j<3; j++) {
        vec2 axis = vec2(1.0,0.0);
        if (j==1) { axis = vec2(0.5,0.866025404); }
        if (j==2) { axis = vec2(-0.5,0.866025404); }
        vec3 side = vec3(axis.x,dot(axis,tilt()),axis.y);
        float o = dot(q,axis);
        float u = dot(d,axis);
        for (int i = 1; i<3; i++) {
            float dist = y-topY;
            float dy = v;
            vec3 cap = topN;
            if (i==2) { dist = bottom-y; dy = -v; cap = -topN; }
            float bevel = cutSlope;
            float intercept = r-depth-bevel*dist;
            float nearV = -abs(u)+bevel*dy;
            float farV = abs(u)+bevel*dy;
            float nearD = intercept+(2.0*step(0.0,u)-1.0)*o;
            float farD = intercept-(2.0*step(0.0,u)-1.0)*o;
            if (nearV<0.0) {
                float ta = nearD/nearV;
                if (ta>a) { a = ta; normal = cap*bevel-side*(2.0*step(0.0,u)-1.0); }
            } else { b = min(b,nearD/max(0.000001,nearV)); }
            if (farV>0.0) { b = min(b,farD/farV); }
            else {
                float tb = farD/min(-0.000001,farV);
                if (tb>a) { a = tb; normal = cap*bevel+side*(2.0*step(0.0,u)-1.0); }
            }
        }
    }
    if (b>=a) { return vec4(normalize(normal),a); }
    return vec4(0.0,0.0,0.0,100.0);
}

// A stack of separately fractured column drums. Use a common joint slope
// for contiguous faces and test them in front-to-back ray order.
vec4 fractured(vec2 q, vec2 d, vec2 s, float y, float v, float bottom, float topY, float key, float beginT, float endT) {
    float pitch = 0.62+1.29*fract(49.36*key);
    float dir = 2.0*step(0.0,v)-1.0;
    float band = floor((y+beginT*v)/pitch+key);
    // A steep ray can enter this cell several joints above or below the rock.
    if (rigChanged()) {
        if (dir>0.0) { band = max(band,floor(bottom/pitch+key)); }
        else { band = min(band,floor(topY/pitch+key)); }
    }
    for (int k = 0; k<6; k++) {
        float base = (band-key)*pitch;
        float j = fract(key*91.87+band*0.391);
        float lo = max(bottom,base+0.004);
        float hi = min(topY,base+pitch-0.003);
        if (hi>lo) {
            vec4 h = facetCut(q,d,s,y,v,lo,hi,j,beginT,endT);
            if (h.w<99.0) { return h; }
        }
        if ((band+0.5+0.5*dir-key)*pitch*dir>=(y+endT*v)*dir) { break; }
        band += dir;
    }
    return vec4(0.0,0.0,0.0,100.0);
}

// Walk actual prism boundaries in sheared coordinates. Within a cell,
// intersect the two oblique fault planes and the independent lower ledge.
vec4 traceRift(vec3 eye, vec3 ray, float limit, float scroll) {
    vec2 e = eye.xz+vec2(0.0,scroll)+tilt()*eye.y;
    vec2 d = ray.xz+tilt()*ray.y;
    float speed = length(d);
    float at = 0.0001;
    float stopT = limit;
    if (speed>0.001 && abs(ray.y)<1.999*speed) {
        float angle = atan(d.x,d.y)*0.159154943+0.5;
        vec2 tile = vec2(fract(angle)*256.0,64.0+32.0*ray.y/speed);
        vec2 bound = texelFetch(gateTex,ivec2(tile),0).xy;
        at = max(at,(bound.x-0.001)/speed);
        stopT = min(limit,(bound.y+0.001)/speed);
    }
    vec2 c = cellOf(e+d*at);
    vec3 facing = (2.0*step(vec3(0.0),axes(d))-vec3(1.0));
    vec3 inv = vec3(1.0)/max(abs(axes(d)),vec3(0.000001));
    vec2 face = vec2(0.0);
    for (int i = 0; i<112; i++) {
        if (rigChanged()) {
            if (at>=stopT || (c.x>13.2 && d.x>=0.0) || (ray.y>=0.0 && eye.y+at*ray.y>12.61)) { break; }
        } else if (at>=stopT || abs(c.x)>13.2 || eye.y+at*ray.y>12.61) { break; }
        vec2 q = e-c;
        vec3 ends = (vec3(0.288675135)-facing*axes(q))*inv;
        float farT = min(ends.x,min(ends.y,ends.z));
        vec4 k = stone(c);
        if (c.x<=13.2 && (k.y> -1.0 || k.z> -0.67)) {
            vec2 s = dip(k.w);
            float y = eye.y+dot(q,s);
            float v = ray.y+dot(d,s);
            float here = y+at*v;
            float nextY = y+farT*v;
            vec4 cut = vec4(0.0,0.0,0.0,100.0);
            if (max(here,nextY)>=k.x && min(here,nextY)<=k.y) {
                cut = fractured(q,d,s,y,v,k.x,k.y,k.w,at,min(limit,farT));
            }
            if (min(here,nextY)<=k.z && k.z> -0.67) {
                vec4 toe = fractured(q,d,s,y,v,-4.0,k.z,k.w,at,min(limit,farT));
                if (toe.w<cut.w) { cut = toe; }
            }
            if (cut.w<99.0) { return cut; }
        }
        face = -vec2(1.0,0.0)*facing.x;
        if (ends.y<ends.x) { face = -vec2(0.5,0.866025404)*facing.y; }
        if (ends.z<min(ends.x,ends.y)) { face = -vec2(-0.5,0.866025404)*facing.z; }
        c -= face*0.577350269;
        at = farT;
    }
    return vec4(0.0,0.0,0.0,100.0);
}

float clearance(vec3 p) {
    vec2 q = p.xz+tilt()*p.y;
    vec2 c = cellOf(q);
    vec4 k = stone(c);
    float y = p.y+dot(q-c,dip(k.w));
    return min(y-k.z,max(y-k.y,k.x-y));
}

// Foam and wet sand span multiple joints. Blend visibility at the three
// surrounding column centres so their cell boundaries cannot print on the water.
float contactAt(vec2 c, float height, vec2 interval) {
    vec4 k = stone(c);
    return smoothstep(interval.x,interval.y,min(height-k.z,max(height-k.y,k.x-height)));
}

float contactVisibility(vec3 q, vec2 interval) {
    vec2 xAxis = vec2(0.577350269,0.0);
    vec2 zAxis = vec2(0.288675135,0.5);
    vec2 xz = q.xz+tilt()*q.y;
    vec2 f = fract(vec2(xz.x*1.732050808-xz.y,xz.y*2.0));
    float side = 1.0;
    if (f.x+f.y>1.0) { f = vec2(1.0)-f; side = -1.0; }
    vec2 c = xz-side*(xAxis*f.x+zAxis*f.y);
    float a = contactAt(c,q.y,interval);
    float b = contactAt(c+xAxis*side,q.y,interval);
    float h = contactAt(c+zAxis*side,q.y,interval);
    return a+(b-a)*f.x+(h-a)*f.y;
}

float reflectionAperture(vec3 p, vec3 l) {
    float visibility = 1.0;
    for (int i = 0; i<8; i++) {
        float d = 0.39+float(i)*(0.21+0.161*float(i));
        vec3 q = p+d*l;
        float w = 0.39+0.19*d;
        float light = contactVisibility(q,vec2(-w,w));
        visibility = min(visibility,light);
    }
    return 0.053+0.947*smoothstep(0.04,0.97,visibility);
}

// Integrate penumbra through the opening, including the broken rim.
float opening(vec3 p, vec3 l) {
    float shadow = 1.0;
    for (int i = 0; i<9; i++) {
        float d = 0.19+float(i)*(0.25+float(i)*0.127);
        vec3 q = p+d*l;
        float w = 0.04+0.084*d;
        shadow = min(shadow,smoothstep(-w,w,clearance(q)));
    }
    return shadow;
}

vec4 mineral(vec2 p) {
    vec2 q = abs(fract(p*0.5)*2.0-vec2(1.0))*574.999;
    ivec2 i = ivec2(q);
    vec2 f = fract(q);
    return mix(mix(texelFetch(grainTex,i,0),texelFetch(grainTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(grainTex,i+ivec2(0,1),0),texelFetch(grainTex,i+ivec2(1,1),0),f.x),f.y);
}

vec3 stormAt(float az, float elevation) {
    vec2 q = clamp(vec2((az/3.6+0.5)*576.0,max(elevation+0.023*(1.0-smoothstep(0.7,0.94,elevation)*rigBlend()),0.0)*208.0)-vec2(0.5),vec2(-224.0,0.0),vec2(798.99,206.99));
    // Invert the upper rows of the sky map. The stable quadratic root
    // converges to the final texel centre at the pole.
    if (rigChanged() && elevation>0.67) {
        float bend = rigBlend();
        float h = elevation+0.023*(1.0-smoothstep(0.7,0.94,elevation)*bend);
        if (h>0.7) {
            float s = clamp((1.0-h)/0.3,0.0,1.0);
            float a = bend*(1.0-s);
            float b = 1.0-a;
            float u = 2.0*s/max(1e-8,b+sqrt(b*b+4.0*a*s));
            q.y = min(206.99998,207.5-0.5*bend-(62.4-0.5*bend)*u);
        }
    }
    ivec2 uv = ivec2(floor(q)) + ivec2(224,0);
    vec2 f = fract(q);
    vec3 sky = mix(mix(texelFetch(cloudTex,uv,0).rgb,texelFetch(cloudTex,uv+ivec2(1,0),0).rgb,f.x),
        mix(texelFetch(cloudTex,uv+ivec2(0,1),0).rgb,texelFetch(cloudTex,uv+ivec2(1,1),0).rgb,f.x),f.y);
    return sky;
}
vec3 evalCoveSky(vec3 rd, vec3 sun) {
    float az = atan(rd.x,max(rd.z,0.00001));
    vec3 sky = stormAt(az,rd.y);
    if (rigChanged() && rd.z<0.00001) {
        float around = 0.0;
        if (dot(rd.xz,rd.xz)>1e-16) { around = atan(rd.x,rd.z); }
        sky = mix(sky,stormAt(around,rd.y),rigBlend());
        az = around;
    }
    float solar = exp(-sq(length(rd-sun)*88.0));
    // Small breaks in the distant shelf stay sharp above the waterline.
    float slit = exp(-sq((rd.y-0.018)*184.0)-sq((az-0.569)*7.8));
    float shimmer = 0.0;
    if (slit>0.0002) {
        vec2 qSun = vec2(0.891*az+0.048*sin(6.28318530718*fract(time)),5.17*rd.y);
        shimmer = slit*smoothstep(0.34,0.63,mineral(qSun).x);
    }
    return sky+(vec3(3.0,2.06,1.1)*solar+vec3(8.27,4.11,0.66)*shimmer)*horizonGlow;
}

// Nested fluted talus and jointed spires. Heights are measured from
// the sea at the stack, in units of the distance to its axis.
float crag(vec3 p, float needle) {
    float h = max(0.0,p.y);
    vec2 q = p.xz+vec2(0.085*h,0.0);
    float flute = noise2(vec2(q.x-q.y*0.59,h*0.23)*163.0)-0.5;
    float shelf = noise2(vec2(q.x+q.y,h)*78.0)-0.5;
    float notch = noise2(vec2(q.x-q.y*0.34,h*0.51)*367.0)-0.5;
    float tiltY = h+0.34*q.x;
    float d = max(length(q*vec2(0.89,1.16))-0.043+0.34*h,tiltY-0.045);
    vec2 a = q+vec2(0.013,-0.007);
    vec2 b = q+vec2(-0.009,0.003);
    d = min(d,max(length(a)-0.026+0.239*h,h+0.43*a.x-0.086));
    d = min(d,max(length(b)-0.028+0.219*h,h-0.54*b.x-0.093));
    if (needle>0.5) {
        d = max(length(q)-0.0111+0.071*h,h+0.61*q.x-0.076);
        d = max(d,0.89*h-0.068+abs(q.x-0.002));
        d = min(d,max(length(q-vec2(0.006,0.004))-0.013+0.21*h,h-0.047));
        d = min(d,length(q)-0.021+0.82*h);
        d += 0.0021*sin(166.0*h+0.21);
    }
    float warp = 0.0097*flute+0.0051*shelf+0.0037*notch;
    return d+warp*(1.0-0.35*needle);
}
vec3 offshore(vec3 rd, vec3 sky, float t) {
    float az = atan(rd.x,max(rd.z,0.001));
    if (rigChanged() && rd.z<0.001) { az = atan(rd.x,rd.z); }
    float bearing = az+0.021*cos(t);
    float y = rd.y+0.024;
    vec2 p = vec2(bearing,y);
    float grain = mineral(p*vec2(2.93,1.77)).y;
    vec3 color = sky;
    if (bearing<0.071) {
        float scar = fbm(p*17.0)-0.5;
        float stria = fbm(p*vec2(131.0,59.0))-0.5;
        float top = 0.134-0.86*max(0.0,bearing+0.117)+0.047*scar+0.025*stria-0.023;
        top += 0.021*bell((bearing-0.021)*127.0)+0.031*bell((bearing+0.018)*111.0);
        float edge = smoothstep(-0.001,0.001,top-y)*smoothstep(-0.002,0.001,y);
        vec3 cape = vec3(0.039,0.051,0.069)*(0.42+0.84*grain+0.57*scar+0.84*stria);
        edge *= 1.0-smoothstep(2.63,3.12,abs(az));
        color = mix(color,cape+mist*vec3(0.023,0.034,0.049),edge);
    }
    float needle = step(0.21,bearing);
    float axis = mix(0.124,0.314,needle)-0.021*cos(t);
    if (abs(az-axis)>mix(0.063,0.031,needle) || y>0.108) { return color; }
    vec3 ray = vec3(sin(az-axis)*sqrt(1.0-rd.y*rd.y),rd.y,cos(az-axis)*sqrt(1.0-rd.y*rd.y));
    float spray = exp(-sq(201.0*y))*exp(-sq((az-axis)*mix(16.0,37.0,needle)));
    color = mix(color,vec3(0.54,0.63,0.76),spray*(0.15+0.48*grain));
    vec3 origin = vec3(0.0,0.024,-1.0);
    float len = 0.944;
    for (int i = 0; i<27; i++) {
        if (len>1.053) { break; }
        vec3 q = origin+ray*len;
        float dist = crag(q,needle);
        if (dist<0.00046) {
            vec2 e = vec2(0.00063,0.0);
            vec3 normal = normalize(vec3(crag(q+e.xyy,needle)-dist,crag(q+e.yxy,needle)-dist,crag(q+e.yyx,needle)-dist)+vec3(0.0,0.0000001,0.0));
            float light = sat(dot(normal,vec3(0.83,0.43,0.36)));
            vec3 stoneCol = vec3(0.007,0.014,0.021)*(0.52+0.79*grain+0.42*normal.y)+vec3(0.061,0.036,0.017)*light*light;
            stoneCol += vec3(0.046,0.069,0.091)*mist;
            float rim = sat(normal.x)*pow(sat(1.0+dot(ray,normal)),3.0);
            stoneCol += vec3(0.23,0.123,0.039)*rim+vec3(0.12,0.15,0.19)*spray*grain;
            float surfLine = exp(-sq(387.0*q.y))*smoothstep(0.44,0.75,grain);
            stoneCol += vec3(0.42,0.54,0.67)*surfLine;
            return mix(color,stoneCol,smoothstep(-0.002,0.0006,q.y));
        }
        len += max(0.00036,0.47*dist);
    }
    return color;
}
vec3 basaltLight(vec3 p, vec3 n, vec3 ray, vec3 sun, float depth) {
    vec2 xz = p.xz + tilt() * p.y;
    vec2 c = cellOf(xz - n.xz * 0.001);
    vec4 k = stone(c);
    vec2 q = xz - c;
    vec2 slope = dip(k.w);
    float y = p.y + dot(q, slope);
    float pitch = 0.62+1.29*fract(49.36*k.w);
    float seam = pitch*abs(fract(y/pitch+k.w+0.5)-0.5);
    float split = min(abs(k.z - y), min(abs(k.y - y), abs(k.x - y)));
    split = min(split,seam);
    vec3 h = abs(axes(q));
    float lip = max(max(h.x, h.y), h.z);
    float second = min(max(h.x, h.y), min(max(h.x, h.z), max(h.z, h.y)));
    float rim = min(0.285 - second, mix(split, 0.285 - lip, step(0.71, abs(n.y))));

    vec3 axis = vec3(0.0, 1.0, 0.0);
    if (abs(n.y) > 0.61) { axis = vec3(0.0, 0.0, 1.0); }
    vec3 side = normalize(cross(axis, n));
    vec3 up = cross(n, side);
    vec3 rel = vec3(q.x, p.y, q.y);
    vec2 uv = vec2(dot(rel, side), dot(rel, up)) + vec2(9.17, 3.631) * k.w;
    vec4 rock = mineral(uv * vec2(0.169, 0.061));
    vec2 grainUV = uv * vec2(0.393, 0.213);
    vec4 pore = mineral(grainUV);
    vec2 streakUV = vec2(uv.x * 0.227 + 0.013 * rock.x + 0.009 * pore.g, uv.y * 0.031);
    vec4 oxide = mineral(streakUV);

    float seep = smoothstep(0.46, 0.68, oxide.x + 0.10 * (rock.y - 0.48));
    float shell = 1.0 - smoothstep(0.0, 0.13, rock.z * 0.127 + 0.27 * (pore.y - 0.57));
    float band = y * (0.811 + 0.629 * k.w) + 0.123 * rock.x + 0.061 * pore.y + k.w * 8.31;
    float gap = abs(fract(band) - 0.5);
    float joint = smoothstep(0.004, 0.034 + 0.012 * rock.x, gap);

    float chip = 1.0 - smoothstep(0.0, 0.032, rim - 0.025 * (rock.y - 0.5));

    float size = min(depth * 0.0014, 0.021);
    vec2 offset = vec2(max(size, 0.0021), 0.0);
    float ex = mineral(grainUV + offset).y - pore.y;
    float ey = mineral(grainUV + offset.yx).y - pore.y;
    float sw = 1.0 - smoothstep(4.0, 23.0, depth);
    float strength = (0.21 + 0.93 * sw) * (0.55 + 0.75 * basalt);

    // Both sides of a rounded hit on the underside belong to the same cap.
    float cap = step(0.0, y - k.x);
    if (rigChanged()) { cap = mix(cap,step(-0.002, y - k.x),rigBlend()); }
    vec3 bevel = axis * mix(-1.0, 1.0, cap) * (-0.16) + side * mix(-1.0, 1.0, step(0.0, dot(side, rel))) * 0.20;
    float erode = sat((rock.x - 0.37) * 2.8);
    bevel += vec3(0.26, 0.44, -0.09) * (rock.y - 0.49) * 2.5;
    vec3 normal = normalize(n + bevel * (chip + 0.46 * erode) - (side * ex + up * ey) * strength + up * (joint - 1.0) * 0.42);
    float fault = (0.67 * shell + 0.371 * (1.0 - pore.z)) * sw;
    normal = normalize(normal + (0.44 * side * (oxide.y - 0.39) - 0.34 * up * (rock.y - 0.57)) * fault);

    vec4 plate = mineral(uv*vec2(0.113,0.039)+vec2(0.64,0.18));
    vec3 fissureN = side*(plate.g-0.495)+up*(rock.g-0.491);
    float gouge = smoothstep(0.29,0.66,0.56*rock.x+0.44*plate.x);
    float columnAge = smoothstep(0.217,0.811,k.w);
    float flute = oxide.g-0.49;
    normal = normalize(normal+fissureN*(0.53+1.47*columnAge*gouge)+side*flute*0.811);
    float wet = sat(0.22 + 0.82 * (1.0 - smoothstep(-0.25, 1.85, y + 0.30 * rock.x)) + 0.34 * rock.x - 0.16 * pore.y + 0.32 * seep * shell);
    float rough = clamp(0.36 + 0.30 * rock.y + 0.14 * pore.x - 0.34 * wet - 0.08 * chip, 0.095, 0.86);

    vec3 v = -ray;
    vec3 r = reflect(ray, normal);
    float nv = sat(dot(normal, v));
    float fresnel = 0.042 + 0.958 * pow(1.0 - nv, 4.6);
    float exposed = opening(p + n * 0.12, sun);
    float sky = smoothstep(-0.12, 1.0, clearance(p + n * 0.27 + vec3(0.11, 0.58, 0.14)));
    float occl = 0.53 + 0.68 * sat(0.58 * sky + 0.42 * exposed);

    vec3 light = vec3(0.46, 0.60, 0.74) * (0.44 + 0.56 * normal.y) + vec3(0.22, 0.34, 0.56) * sat(-normal.x);
    light += vec3(1.95, 1.28, 0.74) * sat(dot(sun, normal)) * exposed;
    vec3 albedo = mix(vec3(0.014, 0.015, 0.018), vec3(0.067, 0.059, 0.042), sat(rock.x * 1.48 - 0.42));
    albedo *= vec3(1.0) + vec3(0.75, 0.36, 0.06) * (1.0 - wet * 0.6) * seep * shell;

    float bounce = (0.38 + 0.62 * sat(-normal.y)) * (0.22 + 0.78 * sky);
    light += vec3(0.22, 0.28, 0.34) * bounce;
    vec3 albedoLit = light * albedo * (0.32 + 0.92 * rock.y + 0.24 * chip) * (1.0 - 0.34 * wet);

    float a2 = sq(sq(rough));
    float nh = sat(dot(normal, normalize(v + sun)));
    float spec = a2 / (0.008 + sq(nh * nh * (a2 - 1.0) + 1.0));
    float fill = sat(dot(r, normalize(vec3(0.21, 0.36, 1.0))));
    vec3 glossy = vec3(0.32, 0.48, 0.68) * (0.009 + 0.31*pow(fill, 10.5) + 0.064 * sat(r.y));
    glossy += vec3(1.18, 0.82, 0.48) * exposed * (0.055 * spec + 0.42 * pow(sat(dot(r, sun)), 14.0));

    float across = sat(0.5+0.5*normal.x);
    glossy += mix(vec3(0.187,0.336,0.543),vec3(0.464,0.303,0.162),across)*
        (0.19+2.47*chip+0.86*wet)*pow(sat(r.z+0.19*r.x),8.0)*(0.22+0.78*rock.z);
    albedoLit *= (0.72+0.56*plate.x+0.57*gouge)*(0.67+0.33*plate.b);
    float flake = smoothstep(0.0, 0.12, rock.z + 0.52 * rock.y - 0.41);
    float tideLight = sat(-n.x*0.8+0.61)*sat(0.9-0.14*y);
    float flash = pow(sat(dot(r,normalize(vec3(-0.33,0.48,0.82)))),5.0);
    glossy += vec3(0.39,0.58,0.81)*tideLight*(0.21+1.77*flash)*(0.19+0.81*rock.z);
    albedoLit += vec3(0.036,0.041,0.047)*chip*(0.19+0.81*flake)*sat(-n.x)*plate.y;
    albedoLit += vec3(0.031,0.024,0.017)*sat(n.x)*sat(1.0-normal.y)*rock.y*plate.z;
    vec3 result = albedoLit * (0.78 + 0.42 * joint * chip + 0.26 * rock.x)
                + glossy * (0.32 + 0.69 * wet) * min(fresnel, 0.54) * (1.0 - rough * 0.88);
    return result * (0.82 + 0.30 * flake) * occl * (0.47 + 0.53 * joint) * (1.0 - 0.31 * (1.0 - rock.z) * smoothstep(0.29, 0.71, rock.x)) * (0.49 + 0.88 * pore.y);
}

vec3 shadeSand(vec3 p, vec3 nIn, vec3 ray, float zScroll, float t, vec3 breakDir, float hitDepth) {
    float pzLin = p.z + zScroll;
    float cx = coveCenterX(pzLin);
    float dx = p.x - cx;
    float glowAmt = 0.38 + 1.08 * sat(horizonGlow);
    float fAmt = sat(foam);

    float sandFine = noise2Z(vec2(p.x * 16.0, pzLin * 14.0), 336.0);
    float pebble = noise2Z(vec2(p.x * 7.5 + 2.1, pzLin * 7.0), 168.0);
    float surfH = surfHeight(p.xz, zScroll);
    float waterEdge = p.y - surfH;
    vec4 silica = mineral(vec2(p.x * 0.217, pzLin * 0.25));

    float shoreGrain = noise2Z(vec2(p.x*121.7,pzLin*56.0),672.0);
    float shingle = smoothstep(0.74,0.94,shoreGrain)*smoothstep(0.42,0.55,silica.g);
    float inland = max(0.0, -dx);
    vec4 runnels = mineral(vec2(p.x * 0.041, pzLin * 0.125 + 0.018 * sin(p.x * 7.0)));
    float prior = surfH+0.035*cos(2.0*t+pzLin*0.26179939);
    float spray = 0.002 * silica.g + 0.027 * runnels.x + 0.003 * runnels.y;
    float ridge = 0.001 * sin(p.x * 38.0 + 16.0 * runnels.x) + 0.002 * (sandFine - 0.5);
    float drawdown = p.y - max(surfH, prior - 0.032) + ridge - spray;

    // Broad glassy mirror tide film across sweeping volcanic black sand slope
    float film = (1.0 - smoothstep(0.122, 0.143, drawdown)) * (1.0 - smoothstep(0.48, 1.29, inland));
    float wetness = 0.097 + 0.903 * (1.0 - smoothstep(0.122, 0.301, waterEdge - spray - 0.028 * sin(pzLin * 1.57079633)));

    float footprint = smoothstep(3.1, 10.7, mix(length(p),hitDepth,rigBlend()));
    vec3 n = normalize(nIn + vec3((sandFine - 0.5) * 0.042 * (0.55 - 0.48 * wetness), 0.0, (pebble - 0.5) * 0.036 * (0.55 - 0.48 * wetness)));
    float facet = (0.079 - 0.048 * film) * (1.0 - 0.92 * footprint);
    n = normalize(mix(n, vec3(0.023, 1.0, 0.0), 0.88 * film)
        + vec3(silica.w - 0.5, 0.0, runnels.w - 0.5) * facet
        + vec3(sandFine - 0.5, 0.0, runnels.x - 0.5) * 0.039);

    vec3 sandAlb = mix(vec3(0.009, 0.011, 0.014), vec3(0.038, 0.041, 0.046), sat(pebble * 0.52 + sandFine * 0.48));
    sandAlb = mix(sandAlb, sandAlb * 0.48, wetness);

    float bzS = wrapMod(pzLin + 20.97, 48.0) - 0.5 * 48.0;
    float underCave = (1.0 - smoothstep(2.4, 5.4, abs(bzS))) * (1.0 - smoothstep(1.2, 3.6, dx));

    vec3 reflDir = reflect(ray, n);
    reflDir.y = max(0.01, reflDir.y);
    vec3 reflSky = evalCoveSky(normalize(reflDir), breakDir) * reflectionAperture(p + vec3(0.0, 0.176, zScroll), reflDir);
    float fres = mix(0.019 + 0.231 * film, 0.127 + 0.333 * film, pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.0)) * wetness;
    vec3 col = mix(sandAlb * vec3(0.43, 0.46, 0.51) * mix(1.0, 0.82, underCave), mix(vec3(dot(reflSky,vec3(0.29,0.57,0.14))),reflSky,0.49+0.37*film) * (0.71 + 0.417 * film), fres);

    vec3 hVec = normalize(breakDir - ray);
    float sandGlint = pow(max(1e-4, sat(dot(n, hVec))), 42.0) * wetness * glowAmt * 0.042 * sat(2.2 * reflSky.r);
    float grazing = pow(sat(1.0 + dot(ray, n)), 3.0);
    float radiance = sat(reflSky.r * 3.4);
    float shards = smoothstep(0.74, 0.93, silica.w) * smoothstep(0.60, 0.76, runnels.w);
    float grains = mix((0.68 + 0.42 * silica.w + 0.28 * silica.y), 1.0, footprint);
    col *= mix(grains, 1.0, 0.76 * film);
    col += (0.001 + 0.008 * grazing) * shards * (1.0 - footprint) * vec3(0.82, 0.86, 0.96);
    col += vec3(1.08, 0.80, 0.46) * (sandGlint + film * radiance * 0.317 * pow(sat(dot(n, hVec)), 64.0));

    // Shear the two wrapping noise fields in opposite directions. Sand grains
    // break up aligned rows at grazing views without moving the wet film.
    float swashZone = exp(-sq((waterEdge - 0.032) * 26.0)) * smoothstep(-1.6, 0.45, dx);
    float laceA = fbm3Z(vec2(p.x * 3.8 + 0.16 * sin(t), pzLin * 3.5 + 1.76 * p.x + 0.38 * pebble), 84.0);
    float laceB = noise2Z(vec2(p.x * 11.5 + laceA * 2.4, pzLin * 11.0 - 4.73 * p.x + 0.62 * sandFine), 264.0);
    vec2 cell = vec2(p.x*0.413+0.059*sin(2.0*t),pzLin*0.375)+vec2(laceA,laceB)*0.071;
    vec4 bubbles = mineral(cell);
    vec4 dust = mineral(2.0*cell+vec2(laceB*0.109,laceA*0.044));
    float thread = max(1.0-bubbles.z,0.81*(1.0-dust.z));
    float laceWeb = sat(0.14+0.76*thread+0.15*bubbles.y+0.53*sat(1.0-73.0*waterEdge));
    float loss = smoothstep(-0.008,0.019,waterEdge-0.020*(laceA-0.52)-0.010*(laceB-0.5)-0.006*(thread-0.37));
    laceWeb *= (0.52+0.39*fAmt)*((1.0-loss)+0.52*loss*thread*swashZone*sat(3.7*(laceB-0.48)));
    float line = exp(-sq(129.0*(drawdown-0.091-0.009*laceA)));
    float schist = (0.496+0.31*silica.g+0.67*shoreGrain);
    col *= mix(schist,1.0,sat(0.38*film+footprint));
    col += vec3(0.011,0.012,0.013)*shingle*(1.0-footprint);
    float pattern = 0.013*(silica.w-0.5)+0.007*(pebble-0.5);
    float trace = exp(-sq(211.0*(drawdown-0.079-pattern-0.013*laceA)));
    col += vec3(0.91,0.67,0.46)*radiance*(trace+0.73*line)*(0.051+0.279*(1.0-dust.z))*film;
    vec3 foamCol = mix(vec3(0.52, 0.60, 0.66), vec3(0.92, 0.88, 0.82), sat(glowAmt * 0.58 + 0.35));
    col = mix(col, foamCol, sat(laceWeb * 0.68 * (1.0 - smoothstep(0.005, 0.085, waterEdge - 0.014 * (silica.a - 0.5)))));
    return col * (0.981 + (0.31 * (silica.g - 0.51) + 0.182 * (silica.a - 0.5)) * (1.0 - footprint));
}

vec4 shadeSurf(vec3 p, vec3 ray, float zScroll, float t, vec3 breakDir, float hitDepth) {
    float pzLin = p.z + zScroll;
    float glowAmt = 0.35 + 1.05 * sat(horizonGlow);
    float fAmt = sat(foam);

    float e = 0.052;
    float hC = surfHeight(p.xz, zScroll);
    float hL = surfHeight(p.xz - vec2(e, 0.0), zScroll);
    float hR = surfHeight(p.xz + vec2(e, 0.0), zScroll);
    float hD = surfHeight(p.xz - vec2(0.0, e), zScroll);
    float hU = surfHeight(p.xz + vec2(0.0, e), zScroll);
    vec3 n = normalize(vec3(hL - hR, 2.0 * e, hD - hU));

    float ripA = noise2Z(vec2(p.x * 6.5 + 0.22 * sin(t), pzLin * 6.0), 144.0) - 0.5;
    float ripB = noise2Z(vec2(p.x * 14.0 - 0.18 * cos(t), pzLin * 13.0), 312.0) - 0.5;
    n = normalize(n + vec3(ripA * 0.25 + ripB * 0.117, 0.0, ripA * 0.14 - ripB * 0.09));

    float bY = beachHeight(p.xz, zScroll);
    float wDepth = max(0.0, hC - bY);
    float crestH = sat((hC + 0.32) * 3.29);

    vec3 deepSlate = vec3(0.029, 0.049, 0.065);
    vec3 shallowTeal = vec3(0.061, 0.119, 0.131);
    vec3 waterBody = mix(deepSlate, shallowTeal, sat(crestH * 0.63 + exp(-wDepth * 4.5) * 0.35));

    vec3 reflDir = reflect(ray, n);
    // Keep the signed grazing angle for sun glitter. Clamping it to
    // the horizon before this test paints whole wave faces gold.
    float elevation = reflDir.y;
    reflDir.y = max(0.004,abs(elevation));
    vec3 reflSky = evalCoveSky(normalize(reflDir), breakDir);
    float fres = mix(0.08, 0.86, pow(max(1e-4, 1.0 - sat(dot(n, -ray))), 3.2));
    float capillary = noise2Z(vec2(2.31*p.x+0.173*sin(t),pzLin*21.5+2.31*ripA),516.0);
    float reflected = elevation+0.141*(capillary-0.5);
    float stroke = bell(49.0*(reflected-0.027));
    float facing = smoothstep(-0.101,0.127,reflected);
    float away = smoothstep(7.0,27.0,mix(p.z,hitDepth,rigBlend()));
    vec3 cloud = min(reflSky,vec3(0.503,0.571,0.651));
    float shine = mix(0.067+1.11*stroke*(0.19+capillary),0.26,away);
    vec3 filtered = cloud*mix(0.573,1.0,facing)+(reflSky-cloud)*shine*facing;
    vec3 col = mix(waterBody,filtered*0.38,fres);

    vec3 hVec = normalize(breakDir - ray);
    float glint = 0.61*pow(max(1e-4, sat(dot(n, hVec))), 44.0) * glowAmt * 0.071+glowAmt*stroke*pow(sat(dot(normalize(reflDir),breakDir)),73.0)*(0.161+1.53*capillary);
    col += vec3(1.05, 0.80, 0.48) * glint;

    // Perforated frothy breaking roller crests and swash lace webs
    float laceA = fbm3Z(vec2(p.x * 2.8 + 0.25 * sin(t), pzLin * 2.5), 60.0);
    float laceB = noise2Z(vec2(p.x * 9.0 + laceA * 2.6, pzLin * 8.5), 204.0);
    float cavities = smoothstep(0.28, 0.76, noise2Z(vec2(p.x * 15.0 - laceB * 1.8, pzLin * 14.0), 336.0));
    float pull = sin((13.0*6.28318530718/48.0)*pzLin+2.0*t+0.719*p.x);
    vec2 foamUV = vec2(p.x*0.397+0.093*sin(5.0*t+p.x+0.523598776*pzLin),pzLin*(10.0/48.0));
    foamUV += vec2(0.047*pull+0.081*ripA,0.059*pull+0.071*laceA);
    foamUV += vec2(0.029,-0.071)*sin(t+3.14159265*pzLin+laceA);
    vec4 aerated = mineral(foamUV+vec2(0.037*laceB,0.037*laceA));
    vec4 spume = mineral(foamUV*vec2(2.71,2.0)+vec2(laceB*0.091));
    float lace = sat((spume.y-0.45)*2.1+0.52*(1.0-aerated.z)+aerated.x*0.721+0.23*spume.w);
    // Broken aerated lip on the leading face of a crest.
    float lip = smoothstep(0.014,0.237,-n.x-0.71*n.z)*smoothstep(0.084,0.239,hC+0.34);
    float comb = smoothstep(0.32,0.82,0.81*lace+0.31*laceA);
    float shoreBreak = (1.0 - smoothstep(0.045, 0.137, wDepth)) * (0.56 + 0.44 * cavities);
    float rollerFoam = smoothstep(0.496, 0.873, crestH + (laceB - 0.5) * 0.36) * (0.45 + 0.60 * fAmt) * (0.38 + 0.62 * cavities);
    float webStreaks = smoothstep(0.62, 0.86, laceA * 0.45 + laceB * 0.55) * 0.42 * (0.45 + 0.65 * fAmt) * cavities;
    float foamMask = sat(max(shoreBreak * 0.92, max(rollerFoam, webStreaks)));

    vec3 foamCol = mix(vec3(0.48, 0.56, 0.60), vec3(0.88, 0.86, 0.82) + vec3(0.14, 0.09, 0.04) * glowAmt, sat(crestH * 0.55 + 0.45));
    float strike = smoothstep(0.437,0.826,crestH+0.29*(lace-0.61)+0.19*(laceA-0.51));
    float white = sat(0.91*foamMask+0.411*strike+(0.52+0.46*fAmt)*lip*comb+0.31*(1.0-smoothstep(0.0,0.019,wDepth)));
    white = sat(white*(0.301+0.921*lace+0.19*(1.0-aerated.z)));
    float froth = 0.24+0.51*aerated.y+0.24*laceA+0.38*spume.w;
    white *= froth*(1.0-0.56*smoothstep(0.021,0.117,wDepth)*(1.0-smoothstep(0.01,0.19,-n.x-n.z)));
    float depth = mix(length(p),hitDepth,rigBlend());
    float farFilter = smoothstep(5.0,19.0,depth);
    white = mix(white,sat(foamMask*0.81+0.59*lip*comb),0.17*farFilter);
    col = mix(col,waterBody+vec3(0.099,0.119,0.139),0.28*farFilter);
    float breakup = 0.79+0.29*sat(1.0-aerated.z)+0.17*(1.0-spume.z);
    white *= mix(breakup,1.0,farFilter);
    float border = (1.0-smoothstep(0.0,0.036,wDepth));
    float pores = max(1.0-aerated.z,0.76*(1.0-spume.z));
    white = mix(white,0.16+0.36*breakup+0.36*pores,border);
    white *= 1.0-0.18*(1.0-smoothstep(0.012,0.087,wDepth))*(1.0-pores);
    vec3 waterPoint = p+vec3(0.0,0.14,zScroll);
    float vis = opening(waterPoint,normalize(reflDir+vec3(0.0,0.26,0.0)));
    float wetStone = contactVisibility(waterPoint+vec3(0.37,0.0,0.29),vec2(0.0,0.73));
    col *= mix(vec3(0.419,0.52,0.59),vec3(1.0),vis);
    col = mix(col*(0.84+0.297*aerated.y),foamCol*(0.73+0.27*spume.a),white*(0.66+0.49*fAmt));
    col *= 0.49+0.51*wetStone;
    // Let the wet beach show through the thinning film. Bubbles reach
    // the sand first, with clear pockets between the strands.
    float film = smoothstep(0.0,0.021-0.012*pores,wDepth);
    return vec4(col,film);
}

// Beyond the solved breakers project the same swells onto the sea plane.
// Filter wavelengths smaller than a pixel along the grazing direction.
vec3 distantSea(vec3 eye, vec3 ray, vec3 sun, float scroll, float t) {
    float slope = max(0.0001,-ray.y);
    float d = max(0.0,eye.y+0.329)/slope;
    vec2 p = eye.xz+ray.xz*d+vec2(0.0,scroll);
    float footprint = d*rigFov()/(0.911*min(resolution.y,resolution.x*1.24)*slope);
    float longWave = 1.0-smoothstep(0.57,3.2,footprint);
    float chop = 1.0-smoothstep(0.12,1.3,footprint);
    float s = p.y*0.130899694;
    // Refract the wave fronts around slowly moving banks. A second
    // crossing swell breaks up the whitecaps down the length of each crest.
    float bank = noise2Z(vec2(0.093*p.x+0.29*sin(t),0.125*p.y),6.0)-0.5;
    float swellGroup = noise2Z(vec2(0.31*p.x-0.41*cos(t),0.375*p.y),18.0)-0.5;
    float v = 1.09+1.143*p.x+5.0*s+5.0*t-0.43*sin(2.0*s)+0.73*sin(0.72*p.x+3.0*s+t);
    v += 6.1*bank+0.71*swellGroup+0.47*sin(0.19*p.x-3.0*s+t);
    float w = 1.94*p.x+2.0*s+7.0*t+1.27+0.46*sin(s*8.0);
    float swell = sin(v+0.361*sin(v));
    float crossSea = sin(0.372*p.x-7.0*s+2.0*t+3.2*bank);
    float crest = 0.5+0.5*swell;
    float breaker = smoothstep(-0.27,0.47,swellGroup+0.22*crossSea+0.2*bank);
    vec2 grain = mineral(vec2(0.047*p.x+0.01*sin(t),p.y*0.125)).xy-vec2(0.5);
    vec2 grad = vec2(1.143,0.6545)*cos(v+0.361*sin(v))*(0.025+(0.09+0.15*breaker)*crest*crest*crest)*longWave;
    grad += vec2(0.013,-0.031)*crossSea*longWave;
    grad += (0.042*vec2(1.94,0.262)*cos(w)+grain*0.32)*chop;
    grad *= 0.42+0.79*sat(surf);
    vec3 n = normalize(vec3(-grad.x,1.0,-grad.y));
    vec3 mirrored = reflect(ray,n);
    float fresnel = 0.07+0.79*pow(1.0-sat(dot(n,-ray)),3.2);
    vec3 sky = stormAt(atan(mirrored.x,mirrored.z+0.000001),max(0.004,abs(mirrored.y)));
    float shine = pow(sat(dot(mirrored,sun)),mix(57.0,420.0,chop));
    vec3 sea = mix(vec3(0.038,0.065,0.084),min(sky,vec3(0.83))*0.46,fresnel);
    float spray = breaker*breaker*(0.26*longWave+0.74*chop)*smoothstep(0.82,1.05,crest+0.081*crossSea+grain.y*chop*0.29);
    sea += vec3(0.162,0.183,0.204)*spray + vec3(0.38,0.24,0.118)*shine;
    vec3 haze = vec3(0.125,0.166,0.215)+vec3(0.248,0.155,0.085)*pow(sat(dot(ray,sun)),21.0);
    return mix(sea,haze,1.0-exp(-0.014*max(0.0,d-24.0)));
}

vec4 draw(vec2 uv) {
    vec2 xy = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    float t = 6.28318530718*fract(time);
    float scroll = course();
    float turnA = 6.28318530718*fract(travel);
    vec3 eye = positionAt(scroll,t);
    float yaw = 0.307-0.061*cos(turnA)+0.241*sin(turnA);
    vec3 fwd = normalize(vec3(yaw,-0.067+0.041*cos(2.0*turnA),1.0));
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 ray = normalize(fwd*0.911+right*xy.x+cross(fwd,right)*xy.y);
    if (rigChanged()) {
        vec3 lateral = normalize(vec3(1.0,0.0,-yaw));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 ahead = cross(lateral,up);
        eye = rigOrigin(eye,lateral,up,ahead,1.2);
        xy *= rigFov();
        ray = rigDirection(normalize(fwd*0.911+right*xy.x+cross(fwd,right)*xy.y),lateral,up,ahead);
    }
    vec3 sun = normalize(vec3(0.639,0.022,1.0));
    vec3 sky = evalCoveSky(ray,sun);
    if (ray.y<0.27 && ray.y> -0.026) { sky = offshore(ray,sky,t); }
    float streak = mineral(vec2(ray.x*3.19+0.03*sin(t),ray.y*77.0+0.084*cos(t))).x;
    float sheen = bell((ray.x-0.532)*6.2)*(0.313+0.961*streak);
    if (rigChanged()) { sheen *= smoothstep(-0.32,0.0,ray.z); }
    vec3 seaway = vec3(0.111,0.153,0.206)*(0.57+0.92*streak)+sheen*vec3(0.31,0.197,0.099);
    float limit = min(36.0,(eye.y+0.74)/max(-ray.y,0.00001));
    vec4 hit = traceRift(eye,ray,limit,scroll);
    vec2 waterline = shoreHit(eye,ray,hit.w,scroll);
    float depth = min(hit.w,waterline.x);
    vec3 p = eye+ray*depth;
    float freeView = rigBlend();
    if (freeView>0.0 && ray.y< -0.021 && (depth>24.0 || p.x>26.0)) {
        seaway = mix(seaway,distantSea(eye,ray,sun,scroll,t),freeView);
    }
    vec3 back = mix(seaway,sky,smoothstep(-0.025,-0.021,ray.y));
    vec3 col = back;
    if (depth<91.0) {
        if (hit.w<=depth) {
            col = basaltLight(p+vec3(0.0,0.0,scroll),hit.xyz,ray,sun,depth);
        } else {
            vec4 wash = vec4(0.0);
            if (waterline.y>0.5) { wash = shadeSurf(p,ray,scroll,t,sun,depth); }
            col = wash.rgb;
            if (wash.a < 1.0) {
                vec3 sand = shadeSand(p,normalize(vec3(0.065,1.0,0.0)),ray,scroll,t,sun,depth);
                col = mix(sand,wash.rgb,wash.a);
            }
        }
        float lowMist = exp(-max(p.y,0.0)*0.43);
        float fog = 1.0-exp(-max(0.0,depth-3.51)*(0.001+0.008*mist)*(0.46+0.54*lowMist));
        vec3 haze = vec3(0.136,0.205,0.286)+vec3(0.311,0.138,0.053)*pow(sat(dot(sun,ray)),18.0);
        col = mix(col,haze,fog);
        float edge = smoothstep(24.0,35.0,depth);
        if (hit.w<=depth) {
            // Keep the far wall solid. Let sea mist soften its contrast
            // without putting the waves or the skyline over the stone.
            edge = smoothstep(27.0,36.0,depth);
            if (freeView>0.0) {
                edge = mix(edge,smoothstep(34.75,36.0,depth),freeView);
            }
            col = mix(col,haze,0.42*freeView*smoothstep(20.0,37.0,depth));
        } else {
            edge = max(edge,freeView*smoothstep(26.0,33.5,p.x));
        }
        col = mix(col,back,edge);
    }
    // Wind-blown spray in a shallow layer above the water. Each step
    // accounts for the length of the visible ray inside the cove.
    if (ray.y<0.15 && eye.x+max(0.0,ray.x)*min(19.0,depth)>0.51) {
        float path = min(19.0,depth);
        float tau = 0.0;
        for (int i = 0; i<6; i++) {
            vec3 q = eye+vec3(0.0,0.0,scroll)+ray*((float(i)+0.53)*path/6.0);
            float wave = mineral(vec2(0.13*q.x+0.075*sin(t*2.0),q.z*0.125+0.07*cos(t))).x;
            float spray = smoothstep(0.38,0.81,wave)*smoothstep(0.51,2.87,q.x);
            tau += spray*bell((q.y-0.04)/(0.21+0.25*wave));
        }
        vec3 halo = vec3(0.221,0.302,0.41)+vec3(0.691,0.392,0.146)*pow(sat(dot(ray,sun)),22.0);
        col = mix(col,halo,1.0-exp(-mist*0.006*path*tau));
    }
    return vec4(max(col,vec3(0.0)),1.0);
}

void main() { fragColor = draw(v_texCoord); }
