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
uniform float sundial;
uniform float moon;
uniform float brine;
uniform float polish;
uniform float encounter;
uniform float exposureLevel;
uniform sampler2D chalkTex;
uniform sampler2D rimTex;
uniform sampler2D profileTex;
uniform sampler2D fanTex;
uniform sampler2D saltTex;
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
    // The four corners at once. Direct3D copies this into every place that calls it.
    vec2 j = i+vec2(1.0);
    uvec4 h = (uvec4(ivec4(vec4(i.x,j.x,i.x,j.x)))*1597334677u) ^ (uvec4(ivec4(vec4(i.y,i.y,j.y,j.y)))*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    vec4 v = vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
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

float phase() { return 6.28318530718*fract(time); }

float mile() { return 144.0*fract(time); }
vec3 camera() {
    float t = phase();
    return vec3(0.51*(travel-0.5)+0.087*sin(4.0*t),1.473+0.57*(altitude-0.5)+0.029*sin(8.0*t),mile());
}
vec3 viewRay(vec2 uv) {
    float t = phase();
    vec2 film = (uv-vec2(0.5))*resolution/max(resolution.x*0.369,min(resolution.y,resolution.x*1.21));
    film = turn(film,0.008*sin(3.0*t)+0.009*(travel-0.5));
    vec2 yz = turn(vec2(film.y,0.982+0.09*approach),0.027+0.027*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),-0.406-0.105*(travel-0.5)+0.079*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}

// Keep the observation car and train in railway coordinates.
// Only the eye and its angular culling table follow the rig.
vec3 heading(float t) {
    float angle = -0.406-0.105*(travel-0.5)+0.079*sin(t);
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 carriageEye() {
    vec3 eye = camera();
    if (!rigChanged()) { return eye; }
    vec3 ahead = heading(phase());
    vec3 right = vec3(ahead.z,0.0,-ahead.x);
    return rigOrigin(eye,right,vec3(0.0,1.0,0.0),ahead,2.4);
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    vec3 ahead = heading(phase());
    vec3 right = vec3(ahead.z,0.0,-ahead.x);
    vec3 ray = viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5));
    return rigDirection(ray,right,vec3(0.0,1.0,0.0),ahead);
}

float wrap(float x, float period) { return period*(fract(x/period+0.5)-0.5); }
float stripe(float x, float period) { return abs(wrap(x,period)); }
float pulse(float x) { return sq(sq(x)); }
vec3 sunRay() { return normalize(vec3(-0.531,1.0,-0.681+0.37*(sundial-0.5))); }

vec3 alloy(vec3 n, vec3 rd, float gloss) {
    vec3 r = reflect(rd, n);
    float key = sat(dot(r, sunRay()));
    float edge = pulse(1.0 - sat(-dot(rd, n)));
    // Bright stainless reflection: warm ivory concrete deck below, turquoise salt horizon, deep cobalt sky above.
    vec3 deckRefl = vec3(0.68, 0.64, 0.58) * (0.55 + 0.45 * smoothstep(-0.85, -0.05, r.y));
    vec3 skyRefl = mix(vec3(0.38, 0.68, 0.96), vec3(0.06, 0.24, 0.64), smoothstep(0.05, 0.72, r.y));
    vec3 c = mix(deckRefl, skyRefl, smoothstep(-0.06, 0.08, r.y));
    c += vec3(0.18, 0.62, 0.72) * brine * exp(-18.0 * abs(r.y + 0.04));
    c += vec3(1.55, 1.46, 1.32) * (0.48 * exp(-14.0 * abs(r.y - 0.02)) + 0.52 * smoothstep(0.62, 0.96, -r.y));
    return c * (0.56 + gloss * 0.52 + 0.48 * edge) + vec3(24.0, 21.0, 16.5) * pow(key, 240.0);
}

vec4 box(vec3 eye, vec3 rd, vec3 center, vec3 halfSize) {
    vec3 inv = mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),rd))/max(abs(rd),vec3(0.000001));
    vec3 m = (center-eye)*inv;
    vec3 h = halfSize*abs(inv);
    vec3 a = m-h;
    vec3 b = m+h;
    float d = max(a.x,max(a.y,a.z));
    if (d < 0.0001 || d > min(b.x,min(b.y,b.z))) { return vec4(0.0,0.0,0.0,200.0); }
    return vec4(-mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),rd))*step(vec3(d),a),d);
}

// Clip a ray from the interior against nested profiles of the vault.
// The resulting interval spans the only possible pier crossings, including reflected rays.
vec4 bound(vec2 eye, vec2 dir, vec2 n, float k, float w, vec4 pair) {
    vec4 hit = pair;
    float d = dot(dir,n);
    if (d > 0.00001) {
        float a = (k-dot(eye,n))/d;
        if (a < hit.z) { hit = vec4(-n,a,hit.w); }
        hit.w = min(hit.w,a+w/d);
    }
    return hit;
}
vec4 family(vec3 eye, vec3 rd, vec4 hit, float tilt, float offset) {
    float x = eye.z-5.17-tilt*(eye.x-2.31)-offset;
    float k = rd.z-tilt*rd.x;
    float local = wrap(x+hit.z*k,12.0);
    if (abs(local) <= 0.497) { return vec4(hit.xy,0.0,hit.z); }
    if (abs(k) < 0.00001) { return vec4(0.0,0.0,0.0,200.0); }
    float reach = (12.0*step(0.0,local*k)-sign(k)*local-0.497)/abs(k);
    if (reach+hit.z > hit.w) { return vec4(0.0,0.0,0.0,200.0); }
    return vec4(normalize(vec3(tilt,0.0,-1.0))*sign(k),hit.z+reach);
}
// Outside the soffit the ray can see the near rib and the opposite
// wall. Clip the outer profile, then subtract the clear inner span.
vec4 trimSpan(vec2 q, vec2 dir, vec2 n, float extent, vec4 span) {
    float speed = dot(dir,n);
    float gap = extent-dot(q,n);
    if (abs(speed)<0.000001) {
        if (gap<0.0) { return vec4(0.0,0.0,200.0,-1.0); }
        return span;
    }
    float d = gap/speed;
    if (speed>0.0) { return vec4(span.xyz,min(span.w,d)); }
    if (d>span.z) { return vec4(n,d,span.w); }
    return span;
}
vec4 profileSpan(vec2 q, vec2 dir, float extra) {
    vec4 h = vec4(0.0,0.0,-300.0,186.0);
    h = trimSpan(q,dir,vec2(0.0,1.0),7.481+extra,h);
    h = trimSpan(q,dir,vec2(0.0,-1.0),3.72,h);
    for (int j = 0; j<2; j++) {
        float side = 2.0*float(j)-1.0;
        h = trimSpan(q,dir,vec2(0.891*side,0.454),7.572+extra,h);
        if (h.z>h.w) { return h; }
        vec2 pos = q-vec2(3.656*side,5.801);
        for (int i = 1; i<9; i++) {
            float theta = float(i)*0.12216;
            vec2 n = vec2(side*sin(theta),cos(theta));
            h = trimSpan(pos,dir,n,1.68+extra,h);
        }
    }
    return h;
}
vec4 acrossVault(vec3 eye, vec3 rd, vec4 span) {
    if (span.z>span.w || span.z>=177.0) { return vec4(0.0,0.0,0.0,200.0); }
    vec4 a = family(eye,rd,span,0.797,0.0);
    vec4 b = family(eye,rd,span,-0.869,5.18);
    if (b.a<a.a) { return b; }
    return a;
}

vec4 arcade(vec3 eye, vec3 rd) {
    vec2 q = eye.xy-vec2(2.31,0.0);
    bool inside = true;
    if (rigChanged()) {
        vec2 corner = max(vec2(abs(q.x)-3.656,q.y-5.801),vec2(0.0));
        inside = q.y>= -3.72 && dot(corner,corner)<=2.77 && abs(q.x)*0.891+q.y*0.454<7.57;
    }
    // The stretches of the ray inside the shell: one from within, up to two from outside.
    vec4 h = vec4(0.0,0.0,200.0,200.0);
    vec4 second = vec4(0.0);
    bool twice = false;
    if (inside) {
        h = bound(q,rd.xy,vec2(0.0,1.0),7.481,0.599,h);
        for (int j = 0; j < 2; j++) {
            float s = 2.0*float(j)-1.0;
            h = bound(q,rd.xy,vec2(s*0.891,0.454),7.572,0.599,h);
            // Exact tangent fillet between the inclined wall and the soffit.
            vec2 delta = q-vec2(3.656*s,5.801);
            float vv = max(0.0000001,dot(rd.xy,rd.xy));
            float mid = -dot(delta,rd.xy)/vv;
            vec2 foot = delta+rd.xy*mid;
            for (int j2 = 0; j2 < 2; j2++) {
                float r = 1.68+0.599*float(j2);
                float disc = r*r-dot(foot,foot);
                if (disc < 0.0) { continue; }
                float at = mid+sqrt(disc/vv);
                vec2 n = (delta+rd.xy*at)/r;
                if (n.y <= 0.454 || n.x*s < 0.0 || at < 0.0) { continue; }
                if (j2 == 0 && at < h.z) { h = vec4(-n,at,h.w); }
                if (j2 == 1) { h.w = min(h.w,at); }
            }
        }
        if (rd.y < -0.00001) { h.w = min(h.w,(-3.72-eye.y)/rd.y); }
    } else {
        // From outside: the outer profile, the inner one, and the inner one
        // from behind. Direct3D would write out a loop whose length it knows.
        vec4 outer = vec4(0.0);
        vec4 inner = vec4(0.0);
        for (int i = resolution.x<0.0 ? 1 : 0; i<3; i++) {
            vec2 dir = rd.xy;
            float extra = 0.0;
            if (i==0) { extra = 0.599; }
            if (i==2) { dir = -rd.xy; }
            vec4 slice = profileSpan(q,dir,extra);
            if (i==0) {
                outer = slice;
                h = vec4(outer.xy,max(0.0,outer.z),outer.w);
                if (h.w<h.z) { break; }
            } else if (i==1) {
                inner = slice;
                if (inner.z>=inner.w || inner.w<=h.z || inner.z>=outer.w) { break; }
                // The ray crosses the shell twice, or starts below it.
                h.w = -1.0;
                if (inner.z>h.z) { h.w = inner.z; }
            } else {
                second = vec4(-slice.xy,inner.w,outer.w);
                twice = true;
            }
        }
    }
    vec4 found = vec4(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1) {
            if (found.a<180.0 || !twice) { break; }
            h = second;
        }
        found = acrossVault(eye,rd,h);
    }
    return found;
}

float casting(vec2 q, float span, float cone) {
    float silt = fbm(q * vec2(12.37, 2.13));
    float pore = mix(noise2(q * 117.0),0.51,smoothstep(0.002,0.014,cone));
    float pit = 1.0 - smoothstep(0.021, 0.054, length(vec2(stripe(q.x + 0.21, 0.651), stripe(q.y, 1.451))));
    float divide = 1.0 - smoothstep(0.001, 0.012, stripe(q.y + 0.144, 1.451));
    float age = (0.691 + 0.391 * silt + 0.259 * pore) * (1.0 - (0.58 * pit + 0.28 * divide)*(1.0-smoothstep(0.012,0.121,cone)));
    float hairline = 1.0 - smoothstep(0.0, 0.013, stripe(q.x, 0.463));
    float patina = noise2(13.0 * q + vec2(0.49 * silt));
    float edge = 1.0 - smoothstep(0.0, 0.036, 0.501 - abs(span));
    age *= 0.794 + 0.396 * patina - 0.15 * hairline + edge * 0.14;
    age *= 1.0 - 0.34 * smoothstep(0.64, 0.791, silt * 0.61 + pore * 0.39);
    return age;
}

vec3 concrete(vec3 p, vec3 n, vec3 rd) {
    float lift = p.y + 0.46 * abs(p.x - 2.31);
    // Cross the soffit fillet in material space without stretching the grain.
    if (abs(n.y)>=0.62) { lift = p.x; }
    float span = wrap(p.z - 5.17 - 0.797 * (p.x - 2.31), 12.0);
    if (abs(span) > 0.498) { span = wrap(p.z - 5.17 + 0.869 * (p.x - 2.31) - 5.18, 12.0); }
    vec2 q = vec2(span, lift);
    if (abs(n.z) > 0.36) { q.x = abs(p.x - 2.31) + 0.47 * p.y; }
    float cone = length(p-carriageEye())*rigFov()/(resolution.y*max(0.127,abs(dot(rd,n))));
    float lamp = sat(dot(n, sunRay()));
    float age = casting(q,span,cone);
    if (abs(n.y)>0.49 && abs(n.y)<0.62) {
        age = mix(age,casting(vec2(q.x,p.x),span,cone),smoothstep(0.49,0.62,abs(n.y)));
    }
    // Crisp cool cobalt-sky shadow fill vs warm travertine sunlit faces & turquoise salt bounce.
    vec3 under = mix(vec3(0.303, 0.347, 0.481), vec3(0.661, 0.557, 0.477), sat(-n.y));
    under += vec3(0.02, 0.14, 0.19) * brine * sat(0.24 - n.y) * (1.0 - 0.45 * sat(0.14 * p.y));
    vec3 col = under + vec3(2.181, 1.821, 1.64) * lamp;
    col *= vec3(1.08,0.947,0.88);
    col *= 0.74 + 0.26 * smoothstep(-3.62, 0.34, p.y);
    return col * age * (0.94 + 0.14 * sat(1.0 + dot(n, rd)));
}

float station() {
    float u = fract(time+0.5+0.059*(encounter-0.5))-0.5;
    return 4.541-346.0*(u-0.153*sin(6.28318531*u));
}

vec3 air(vec3 rd) {
    float h = max(rd.y,0.0);
    vec3 c = mix(vec3(0.054,0.438,1.194),vec3(0.002,0.082,0.351),smoothstep(0.014,0.381,h));
    c = mix(c,vec3(0.003,0.033,0.153),smoothstep(0.381,0.89,h));
    c += vec3(0.59,0.621,0.672)*exp(-41.0*h);
    return c;
}

// Ease the extra horizon into the reflections as the camera turns.
float sweep(float x) {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))
        +length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(x-1.0));
}

vec3 mesas(vec3 rd, float softness) {
    float h = rd.y;
    vec3 c = air(rd);
    // Translucent crescent moon in the deep azure sky (upper-right).
    vec3 axis = normalize(vec3(1.253, 0.421, 1.0));
    c += vec3(0.062, 0.11, 0.18) * moon * pow(sat(dot(rd, axis)), 13.0);
    if (h > 0.15) {
        vec3 orbit = axis;
        vec3 v = rd - orbit * dot(orbit, rd);
        float radius = 0.036 + 0.051 * moon;
        float d = dot(v, v) / (radius * radius);
        if (d < 1.0 && dot(orbit, rd) > 0.0) {
            vec3 n = normalize(v / radius - orbit * sqrt(1.0 - d));
            float phaseLit = smoothstep(-0.08, 0.42, dot(n, normalize(vec3(-0.34, 0.746, 0.588))));
            float marble = fbm(n.xy * 7.21 + vec2(fbm(n.yz * 19.0) * 2.61));
            float limb = 1.0 - smoothstep(0.955, 1.0, d);
            c += vec3(0.536, 0.661, 0.91) * phaseLit * (0.34 + 1.15 * marble) * limb;
        }
        return c;
    }
    float angle = atan(rd.x,rd.z);
    float skyBlend = 1.0;
    if (abs(angle-0.39)>1.22 && rigChanged()) {
        skyBlend = sweep(rigFov());
        float offset = wrap(angle-0.39,6.28318530718);
        angle = 0.39+sign(offset)*1.22*(3.14159265-abs(offset))/1.92159265;
    }
    if (abs(angle-0.39)>1.22 || h< -0.03) { return c; }
    float x = clamp((0.5+(angle-0.39)/2.44)*2048.0-0.5,0.0,2046.999);
    int col = int(x);
    float f = fract(x);
    for (int j = 0; j<4; j++) {
        vec4 maxH = mix(texelFetch(rimTex,ivec2(col,j),0),texelFetch(rimTex,ivec2(col+1,j),0),f);
        for (int k = 0; k<4; k++) {
            if (maxH[k]<h) { continue; }
            int row = 32*j+8*k;
            for (int m = 0; m<=8; m++) {
                int id = row+m;
                vec4 b = texelFetch(chalkTex,ivec2(col,id),0);
                vec4 d = texelFetch(chalkTex,ivec2(col+1,id),0);
                vec4 q = mix(b,d,f);
                if (q.x<h) { continue; }
                int prev = max(id-1,0);
                vec4 l = texelFetch(chalkTex,ivec2(col,prev),0);
                vec4 r = texelFetch(chalkTex,ivec2(col+1,prev),0);
                vec4 bottom = mix(l,r,f);
                float rise = q.x-bottom.x;
                float v = sat((h-bottom.x)/max(0.00001,rise));
                float across = mix(r.x-l.x,d.x-b.x,v);
                vec4 stone = mix(bottom,q,v);
                vec3 n = normalize(vec3(-across*399.0,1.0,-rise*164.0));
                vec3 sunlight = normalize(vec3(-0.897,0.527,-0.181));
                float lambert = smoothstep(0.16,0.96,dot(n,sunlight));
                vec3 fill = vec3(0.065,0.158,0.391)*mix(0.76,1.63,n.y);
                vec3 gypsum = fill+vec3(1.691,1.663,1.553)*lambert;
                float layer = 0.5+0.5*cos(h*411.0+stone.z*2.13+sin(14.1*angle));
                float line = 0.89+0.14*layer+0.076*stone.w;
                gypsum *= line*stone.y;
                float haze = 0.049+0.227*float(id)/128.0+0.25*softness;
                return mix(c,mix(gypsum,vec3(0.381,0.714,1.0),haze),skyBlend);
            }
        }
    }
    return c;
}

vec4 sediment(vec2 pos) {
    vec2 q = pos-576.0*floor(pos/576.0);
    return texelFetch(saltTex,ivec2(q),0);
}

// Traverse the crust from the highest shelf down to the brine plane.
// Within each cell the height along a ray is a quadratic.
vec4 shoreHit(vec3 eye, vec3 ray, float plane) {
    float d = plane-0.355/(-ray.y);
    vec2 v = ray.xz*4.0;
    vec2 inv = vec2(1.0)/max(vec2(0.0000001),abs(v));
    vec2 side = step(vec2(0.0),v);
    vec2 base = eye.xz*4.0;
    vec2 cell = floor(base+d*v);
    for (int i = 0; i<102; i++) {
        vec2 uv = base+v*d-cell;
        vec2 leave = abs(side-uv)*inv;
        float span = min(leave.x,leave.y);
        vec4 a = sediment(cell);
        vec4 b = sediment(cell+vec2(1.0,0.0));
        vec4 c = sediment(cell+vec2(0.0,1.0));
        vec4 f = sediment(cell+vec2(1.0));
        float bend = f.x-c.x-b.x+a.x;
        vec2 g = vec2(b.x,c.x)-vec2(a.x);
        float y = ray.y*(d-plane)-a.x-dot(uv,g)-bend*uv.x*uv.y;
        float slope = ray.y-dot(g,v)-bend*dot(uv,v.yx);
        float disc = slope*slope+4.0*y*bend*v.x*v.y;
        float den = sqrt(max(0.0,disc))-slope;
        if (y<=0.0 || (disc>=0.0 && den*span>=2.0*y) || d+span>=plane) {
            float t = 0.0;
            if (y>0.0) { t = min(plane-d,2.0*y/max(0.0000001,den)); }
            vec2 u = clamp(uv+t*v,vec2(0.0),vec2(1.0));
            vec4 field = mix(mix(a,b,u.x),mix(c,f,u.x),u.y);
            return vec4(min(d+t,plane),4.0*(g+bend*u.yx),field.y);
        }
        cell += step(leave,leave.yx)*sign(v);
        d += span;
    }
    return vec4(plane,0.0,0.0,0.0);
}

vec2 brineCoord(vec2 p) {
    float theta = p.y*0.0436332313;
    return vec2(0.12*p.x+2.74*sin(theta),2.74*cos(theta)+0.041*p.x);
}
vec3 lake(vec3 p, vec3 rd, vec4 bank) {
    vec2 q = brineCoord(p.xz);
    float tide = bank.w;
    vec2 wav = vec2(0.73*sin(phase()),0.32*cos(phase()));
    float wave = noise2(q*vec2(13.4,68.1)+wav);
    float fine = fbm(q*19.7);
    float wet = p.y+3.68;
    float edge = smoothstep(0.506,0.651,tide);
    vec3 waterN = normalize(vec3(0.019*(fine-0.5),1.0,0.023*(wave-0.5)));
    vec3 r = reflect(rd,waterN);
    vec3 env = mesas(r,0.63);
    vec3 water = mix(vec3(0.004,0.231,0.384),vec3(0.061,0.918,0.989),sat(0.281*brine+0.69*edge+0.06*fine));
    water *= 0.789+0.44*wave;
    float fresnel = 0.047+0.501*pulse(1.0+rd.y);
    water = mix(water,env,fresnel);
    vec3 n = normalize(vec3(-bank.y,1.0,-bank.z));
    float light = sat(dot(n,sunRay()));
    float stripeEdge = 0.76+0.24*smoothstep(0.021,0.044,stripe(wet+fine*0.02,0.071));
    float crystal = noise2(q*231.0);
    vec3 salt = vec3(0.311,0.551,0.701)+vec3(2.4,2.11,1.81)*light;
    salt *= (0.44+0.49*fine+0.631*crystal)*stripeEdge;
    salt = mix(vec3(0.023,0.347,0.39),salt,smoothstep(0.009,0.087,wet+0.012*crystal));
    water += vec3(0.026,0.291,0.348)*sq(edge);
    float shadow = 0.38+0.62*smoothstep(2.71,5.11,abs(p.x-3.71));
    return mix(water,salt,smoothstep(0.006,0.019,wet))*shadow;
}
vec4 panorama(vec3 eye, vec3 rd) {
    bool above = rd.y>=-0.021;
    float d = 0.0;
    if (!above) { d = (-3.68-eye.y)/rd.y; }
    // Lift the extinction range with the eye. At grazing angles keep the
    // salt pans below the mesas instead of cutting to an opaque veil.
    float lift = smoothstep(3.0,11.0,eye.y);
    float span = 1.0+0.071*max(0.0,eye.y-3.0);
    bool hazy = lift>0.0 && d>121.0*span;
    vec3 rim = vec3(0.0);
    if (above || hazy) { rim = mesas(vec3(rd.x,max(-0.021,rd.y),rd.z),0.0); }
    if (above) { return vec4(rim,186.0); }
    vec4 shore = shoreHit(eye,rd,d);
    vec3 p = eye+shore.x*rd;
    vec3 sea = lake(p,rd,shore);
    vec3 haze = vec3(0.69,0.791,0.991);
    if (hazy) { haze = mix(haze,rim,lift*smoothstep(-0.091,-0.021,rd.y)); }
    sea = mix(sea,haze,smoothstep(121.0*span,225.0*span,d));
    return vec4(sea,min(183.0,shore.x));
}

// Clip the box entry to a circular fillet in its cross-section.
// The exposed shoulders use the cylinder normal for the mirror ray.
vec4 eased(vec2 eye, vec2 ray, vec2 center, vec2 radius, float bevel, vec4 initial) {
    vec2 a = eye-center;
    vec2 at = a+initial.a*ray;
    vec2 inner = radius-vec2(bevel);
    if (abs(at.x)<=inner.x || abs(at.y)<=inner.y) { return initial; }
    vec2 delta = a-sign(at)*inner;
    float vv = max(dot(ray,ray),0.0000001);
    float mid = -dot(delta,ray)/vv;
    vec2 q = delta+ray*mid;
    float discr = bevel*bevel-dot(q,q);
    if (discr<0.0) { return vec4(0.0,0.0,0.0,200.0); }
    float d = mid-sqrt(discr/vv);
    if (d<0.0) { return vec4(0.0,0.0,0.0,200.0); }
    return vec4(normalize(delta+ray*d),0.0,d);
}

// Intersect both shoulders of a flared concrete shoe. The cap and
// the shaft share a pitch and narrow toward the bearing plate.
vec4 buttress(vec3 p, vec3 rd, vec2 ext, float span, float slope, vec4 initial) {
    vec4 hit = initial;
    for (int j = 0; j<2; j++) {
        float s = 2.0*float(j)-1.0;
        vec3 n = vec3(s,slope,0.0);
        float outside = dot(n,p)-ext.x+abs(slope)*ext.y;
        float rate = dot(n,rd);
        if (outside+rate*hit.a<=0.0) { continue; }
        if (rate>=-0.000001) { return vec4(0.0,0.0,0.0,200.0); }
        hit = vec4(normalize(n),-outside/rate);
    }
    vec3 q = abs(p+rd*hit.a);
    if (q.y>ext.y+0.00002 || q.z>span+0.00002 || q.x>ext.x+0.00002) { return vec4(0.0,0.0,0.0,200.0); }
    return hit;
}

vec4 tube(vec2 p, vec2 v, float radius, vec4 initial) {
    vec2 point = p+v*initial.a;
    if (dot(point,point)<=radius*radius && abs(initial.z)>0.5) { return initial; }
    float vv = max(dot(v,v),0.0000001);
    float mid = -dot(p,v)/vv;
    vec2 foot = p+v*mid;
    float delta = radius*radius-dot(foot,foot);
    if (delta<=0.0) { return vec4(0.0,0.0,0.0,200.0); }
    float d = mid-sqrt(delta/vv);
    if (d<initial.a-0.0001) { return vec4(0.0,0.0,0.0,200.0); }
    return vec4(normalize(p+v*d),0.0,d);
}

// Intersect a continuous extrusion, then select the next support along its length.
vec4 beam(vec3 eye, vec3 rd, vec2 c, vec2 radius, float repeatZ, float halfSpan) {
    vec4 bar = box(eye,rd,vec3(c,eye.z),vec3(radius,186.0));
    if (bar.a >= 186.0 || repeatZ < 0.01) { return bar; }
    float z = eye.z+rd.z*bar.a;
    float at = wrap(z,repeatZ);
    if (abs(at) <= halfSpan) { return bar; }
    return box(eye,rd,vec3(c,z-at+repeatZ*(step(0.0,at)-step(0.000001,-rd.z))),vec3(radius,halfSpan));
}
vec4 railbed(vec3 eye, vec3 rd, vec4 other) {
    if (rd.y >= 0.0 && eye.y > 1.185) { return other; }
    vec4 hit = other;
    vec3 n = vec3(0.0);
    int surface = 0;
    if (dot(rd.xy,rd.xy)<0.0000001) { return other; }
    float angle = atan(rd.x,-rd.y);
    int column = int(clamp((angle/6.28318530718+0.5)*2048.0,0.0,2047.0));
    vec4 bits = texelFetch(fanTex,ivec2(column,0),0);
    uint mask = uint(bits.x) | (uint(bits.y)<<16u);
    while (mask!=0u) {
        uint bit = mask & (~mask+1u);
        int k = int(floatBitsToUint(float(bit))>>23u)-127;
        mask ^= bit;
        vec4 profileData = texelFetch(profileTex,ivec2(k,0),0);
        vec2 c = profileData.xy;
        vec2 r = profileData.zw;
        vec2 repeatData = texelFetch(profileTex,ivec2(k,1),0).xy;
        float pitch = repeatData.x;
        float halfSpan = repeatData.y;
        // One way through the loop. A miss is a hit at 200, which the last test
        // refuses. A continue for every miss makes the compile time explode.
        vec4 beamHit = vec4(0.0,0.0,0.0,200.0);
        if (!(rd.y < 0.0 && eye.y+rd.y*hit.a > c.y+r.y+0.00001)) {
            vec3 origin = eye;
            if (k > 13 && k <= 20) { origin.z = eye.z-mile(); }
            beamHit = beam(origin,rd,c,r,pitch,halfSpan);
            if (k > 13 && k <= 20 && abs(eye.z-mile()+beamHit.a*rd.z) > 5.863) { beamHit.a = 200.0; }
        }
        if (beamHit.a < hit.a) {
            if (k == 17) {
                vec2 rel = eye.xy-c;
                float den = max(0.000001,dot(rd.xy,rd.xy));
                float at = -dot(rel,rd.xy)/den;
                vec2 q = rel+at*rd.xy;
                float det = r.x*r.x-dot(q,q);
                beamHit.a = 200.0;
                if (det >= 0.0) {
                    beamHit.a = at-sqrt(det/den);
                    beamHit = vec4(normalize(rel+beamHit.a*rd.xy),0.0,beamHit.a);
                    if (beamHit.a > hit.a || abs(eye.z-mile()+beamHit.a*rd.z) > 5.863) { beamHit.a = 200.0; }
                }
            } else if (k == 14 || k == 16) {
                beamHit = eased(eye.xy,rd.xy,c,r,0.048,beamHit);
                if (abs(eye.z-mile()+beamHit.a*rd.z)>5.863) { beamHit.a = 200.0; }
            } else if (k == 26) {
                beamHit = box(vec3(eye.xy,eye.z-mile()),rd,vec3(c,2.299),vec3(r,0.167));
                if (beamHit.a < hit.a) {
                    vec4 seat = eased(vec2(eye.y,eye.z-mile()),rd.yz,vec2(c.y,2.299),vec2(r.y,0.167),0.114,vec4(beamHit.yzx,beamHit.a));
                    if (abs(eye.x+seat.a*rd.x-c.x)>r.x) { seat.a = 200.0; }
                    beamHit = vec4(seat.zxy,seat.a);
                }
            } else if (k == 15 || k == 19) {
                float along = pitch*floor((eye.z-mile()+beamHit.a*rd.z)/pitch+0.5);
                vec4 post = tube(vec2(eye.x-c.x,eye.z-mile()-along),rd.xz,r.x,vec4(beamHit.xzy,beamHit.a));
                if (abs(eye.y+post.a*rd.y-c.y)>r.y+0.00001) { post.a = 200.0; }
                beamHit = vec4(post.xzy,post.a);
            } else if (k==10 || k==30 || k==31) {
                float zc = eye.z+rd.z*beamHit.a;
                float tilt = 0.083;
                if (k==30) { tilt = 0.393; }
                if (k==31) { tilt = -0.481; }
                beamHit = buttress(eye-vec3(c,zc-wrap(zc,pitch)),rd,r,halfSpan,tilt,beamHit);
            } else if ((k == 6 || k == 7 || k == 3 || k==9 || k==24 || k==25 || k == 21 || k == 22 || k == 27 || k == 28 || k==29) && abs(beamHit.z)<0.5) {
                beamHit = eased(eye.xy,rd.xy,c,r,min(0.039,r.y*0.73),beamHit);
                if (pitch>0.0 && abs(wrap(eye.z+beamHit.a*rd.z,pitch))>halfSpan) { beamHit.a = 200.0; }
            }
        }
        if (beamHit.a < hit.a) {
            n = beamHit.xyz;
            surface = k+1;
            hit.a = beamHit.a;
        }
    }
    if (surface == 0) { return other; }
    vec3 p = eye+rd*hit.a;
    // The vault towards the sun, then in the polish, by one call.
    // Direct3D would write out a loop whose length it knows.
    bool polished = surface==4 || surface==7 || surface==8 || (surface>=15 && surface<=19 && surface!=16) || surface==22 || surface==23;
    vec4 mirrored = vec4(0.0);
    float solar = 0.0;
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1 && !polished) { break; }
        vec3 way = sunRay();
        if (i==1) { way = reflect(rd,n); }
        mirrored = arcade(p,way);
        if (i==0) { solar = smoothstep(121.0,169.0,mirrored.a); }
    }
    if (surface==11 || surface==31 || surface==32) {
        vec3 lit = p+sunRay()*((-0.326-p.y)/sunRay().y);
        float gap = max(abs(lit.x-5.18)-1.462,stripe(lit.z,2.25)-0.183);
        solar *= 0.387+0.613*smoothstep(-0.052,0.044,gap);
    }
    if (p.x > 3.1 && p.y < 0.51) {
        vec3 s = sunRay();
        vec3 caster = p+s*((1.671-p.y)/s.y);
        float zDist = abs(wrap(caster.z-mile()-station()-56.0,346.0));
        solar *= smoothstep(-0.039,0.019,max(abs(caster.x-5.18)-1.387,zDist-54.681));
    }
    float z = wrap(p.z,144.0);
    if ((surface >= 15 && surface <= 21) || surface==27) { z = p.z-mile(); }
    vec2 uv = vec2(p.x+p.y,z);
    // Fade to the next length of rail at the wrap. Repeat only the
    // grain lookups inside the overlap, keeping fasteners in rail space.
    float joinWeight = smoothstep(68.0,72.0,z);
    float endFace = smoothstep(0.41,0.59,abs(n.z));
    if (endFace>=1.0) { uv = p.xy; }
    vec2 across = vec2(p.x+p.y,z-144.0);
    float brushed = noise2(uv*vec2(191.0,0.37));
    float cone = hit.a*rigFov()/max(0.15,abs(dot(n,rd)))/resolution.y;
    if (joinWeight>0.0 && endFace<1.0) { brushed = mix(brushed,noise2(across*vec2(191.0,0.37)),joinWeight); }
    if (endFace>0.0 && endFace<1.0) { brushed = mix(brushed,noise2(p.xy*vec2(191.0,0.37)),endFace); }
    brushed = mix(brushed,0.5,smoothstep(0.001,0.03,cone));
    float sand = noise2(uv*131.0);
    if (joinWeight>0.0 && endFace<1.0) { sand = mix(sand,noise2(across*131.0),joinWeight); }
    if (endFace>0.0 && endFace<1.0) { sand = mix(sand,noise2(p.xy*131.0),endFace); }
    sand = mix(sand,0.5,smoothstep(0.002,0.021,cone));
    float pinRow = stripe(z,1.125);
    float sidePin = 1.0-smoothstep(0.009,0.021,length(vec2(stripe(p.x+p.y,0.221),pinRow)));
    float facePin = 1.0-smoothstep(0.009,0.021,length(vec2(stripe(p.x,0.221),pinRow)));
    float pin = mix(sidePin,facePin,endFace);
    vec3 steel = alloy(n,rd,0.81);
    vec3 color = steel*(0.71+0.49*brushed);
    if (surface == 1 || surface == 14) {
        float joint = min(stripe(uv.x,0.71),stripe(z,2.25));
        float seam = smoothstep(0.001,0.013,joint);
        float aging = fbm(uv*vec2(3.0,2.41));
        if (joinWeight>0.0 && endFace<1.0) { aging = mix(aging,fbm(across*vec2(3.0,2.41)),joinWeight); }
        if (endFace>0.0 && endFace<1.0) { aging = mix(aging,fbm(p.xy*vec2(3.0,2.41)),endFace); }
        vec3 concreteColor = vec3(1.53,1.34,1.169)*(0.26+0.93*aging+0.52*sand);
        color = concreteColor*(0.199+0.801*seam);
        if (p.x > 1.19 && surface == 1) {
            color = steel*(0.041+0.076*mix(smoothstep(0.002,0.011,stripe(z,0.03125)),0.67,smoothstep(1.9,6.9,hit.a)));
        }
        if (abs(p.x-0.223) < 0.039 && surface == 1) { color *= mix(0.17+0.56*smoothstep(0.004,0.014,stripe(z,0.03125)),0.42,smoothstep(1.3,5.61,hit.a)); }
        color *= 0.47+0.53*sat(n.y);
    } else if (surface == 15 || surface == 17 || surface == 19) {
        vec3 polishRay = reflect(rd,n);
        vec4 frame = mirrored;
        vec3 reflectedSpan = air(polishRay)*0.47;
        if (frame.a<120.0) {
            reflectedSpan = vec3(1.04,0.91,0.84)*(0.19+1.493*sat(dot(sunRay(),frame.xyz)));
        }
        float gloss = 0.029+0.341*pulse(1.0-sat(-dot(n,rd)));
        vec3 enamel = vec3(0.593,0.009,0.011)*(0.228+0.401*sand+0.617*n.y);
        color = enamel+gloss*reflectedSpan;
        color += vec3(1.23,0.861,0.73)*pow(sat(dot(n,vec3(0.821,0.571,0.0))),44.0);
        color *= 0.54+0.46*smoothstep(0.0,0.013,stripe(z,1.41));
        if (abs(p.y-0.837)<0.003) { color *= 0.08; }
        if (p.y<0.82 && surface!=19) { color *= vec3(0.72,0.206,0.161);
            float strip = smoothstep(0.79,0.997,cos(13.41*p.y-1.61*polishRay.y));
            vec3 lacquer = vec3(0.427,0.021,0.018)*(0.37+0.54*sand);
            color += (0.47+0.46*strip)*lacquer+vec3(0.046,0.021,0.018)*strip; }
        if (surface==19) { color *= 0.16+0.17*sat(n.y); }
    } else if (surface==27) {
        vec2 seat = vec2(p.x,z-2.299);
        float grain = noise2(seat*397.0);
        float thread = min(abs(abs(seat.y)-0.093),abs(seat.x+0.743));
        float welt = exp(-261.0*thread);
        float stitch = (1.0-smoothstep(0.0011,0.0032,thread))*step(0.003,stripe(seat.x,0.013));
        color = vec3(0.501,0.071,0.047)*(0.361+0.941*grain)*(0.23+0.77*n.y);
        color *= 1.0-0.71*welt;
        color += stitch*vec3(1.071,0.618,0.27);
        color += vec3(0.231,0.053,0.021)*exp(-10731.0*sq(thread-0.011));
        color += vec3(0.67,0.439,0.316)*pow(sat(dot(n,normalize(vec3(0.0,0.776,-0.62)))),27.0);
    } else {
        if (surface == 10 || surface == 26 || surface == 9 || surface == 13) { color *= 0.36; }
        if (stripe(z,4.5) < 0.016) { color *= 0.113; }
        if (surface < 15 && n.y < 0.01) { color *= 0.711+0.19*mix(sq(sin(91.0*p.y)),0.5,smoothstep(0.004,0.034,cone)); }
    }
    float fastener = length(vec2(p.y-0.031,stripe(z,1.125)));
    if (surface == 4 && fastener < 0.059) {
        color = vec3(0.048)*(0.69+2.13*step(0.041,fastener));
    }
    if (surface == 14) {
        float bandZ = stripe(z,4.5);
        vec2 side = vec2(p.x+bandZ,p.y);
        float run = fbm(side*vec2(19.0,1.79));
        color *= 0.981+0.37*noise2(51.0*side)-0.67*smoothstep(0.411,0.741,run);
        color *= 1.0-0.39*exp(-7.3*abs(p.y+0.847));
    }
    if (surface == 4 || surface == 6 || surface == 7 || (surface >= 22 && surface!=27)) {
        color *= 0.721+0.51*mix(mix(noise2(vec2(78.3*p.y,2.1*z)),noise2(vec2(78.3*p.y,2.1*across.y)),joinWeight),0.5,smoothstep(0.003,0.036,cone));
        color *= 1.0-0.36*exp(-247.0*stripe(z,1.125));
        float lamp = pow(sat(dot(rd,normalize(vec3(4.09,-1.44,3.2+0.71*sin(phase()))))),97.0);
        color += vec3(1.371,1.201,1.01)*lamp*sq(brushed);
    }
    if (surface == 4 || surface == 7 || surface == 8 || surface == 22 || surface == 23) {
        float track = abs(stripe(p.x-4.161,2.038));
        float groove = 1.0-smoothstep(0.029,0.041,track);
        vec3 r = reflect(rd,n);
        vec4 canopy = mirrored;
        vec3 sky = air(r);
        if (canopy.a<148.0) { sky = mix(vec3(0.481,0.41,0.311)*(0.42+sat(dot(sunRay(),canopy.xyz))),sky,smoothstep(56.0,148.0,canopy.a)); }
        color = 0.224*color+0.389*mix(sky,vec3(dot(sky,vec3(0.21,0.61,0.18))),0.536);
        color *= (0.31+0.782*smoothstep(0.0,0.41,abs(n.y)))*(1.0-0.89*groove);
        float rust = noise2(vec2(p.y*29.0,z*2.431));
        if (joinWeight>0.0) { rust = mix(rust,noise2(vec2(p.y*29.0,across.y*2.431)),joinWeight); }
        color *= 0.56+0.56*rust+0.41*brushed;
        float shine = sat(dot(n,normalize(vec3(-0.776,0.67,0.0))));
        color += vec3(1.6,1.29,1.12)*pow(shine,38.0);
    }
    if (surface == 28 || surface == 29) {
        vec2 base = vec2(p.y-0.101,stripe(z,2.25));
        if (surface==29) { base.x += 0.37; }
        float bolt = max(abs(base.x),abs(base.x)*0.5+0.866*base.y);
        color *= vec3(0.287,0.279,0.271)*(0.46+sand);
        color *= 0.18+0.82*smoothstep(0.031,0.051,bolt);
        if (bolt<0.022) { color = vec3(0.476,0.461,0.439)*(0.71+brushed); }
    }
    if (surface == 2 || surface == 3 || surface == 13 || surface==10 || surface==26) {
        color *= 0.16+0.37*smoothstep(0.02,0.14,n.y);
        color *= vec3(1.0,0.887,0.762);
        float row = stripe(z,1.125);
        float bead = length(vec2(row,abs(p.y-0.073)));
        color *= 0.22+0.78*smoothstep(0.014,0.026,bead);
        if (bead<0.013) { color += vec3(0.431,0.398,0.353); }
    }
    if (surface==11 || surface==31 || surface==32) {
        float height = p.y+1.051;
        float joint = min(stripe(height-0.097,0.473),stripe(p.x+0.13,0.636));
        float cap = stripe(z,4.5);
        vec2 st = vec2(cap+p.x,p.y);
        float fluting = fbm(st*vec2(31.0,1.761));
        float streak = smoothstep(0.393,0.735,fluting);
        float slurry = noise2(st*57.0);
        float bedding = stripe(p.y-0.071,0.061);
        float screw = length(vec2(stripe(st.x,0.294),stripe(p.y+0.023,0.363)));
        float scale = (0.72+0.36*slurry+0.22*sand-0.51*streak);
        float occlusion = 0.421+0.521*smoothstep(0.0,0.391,abs(height+0.151));
        float wear = 0.461+0.539*smoothstep(0.0,0.007,joint);
        wear *= 0.287+0.71*smoothstep(0.012,0.021,screw);
        wear *= 0.73+0.27*smoothstep(0.0,0.006,bedding);
        color = vec3(1.521,1.248,0.993)*scale*wear*occlusion*(0.46+0.89*sat(dot(n,sunRay())));
        color += vec3(0.048,0.126,0.148)*brine;
    }
    if (surface==10 || surface==25 || surface==26 || surface==30) {
        float zeta = wrap(z,4.5);
        float bolt = length(vec2(stripe(zeta-0.06,0.158),p.y+0.581));
        float treads = 0.5+0.5*cos(p.y*131.0);
        color *= vec3(0.231,0.238,0.249)*(0.48+0.79*brushed+0.19*treads);
        float cutEdge = 1.0-smoothstep(0.002,0.016,abs(abs(zeta)-0.296));
        color += vec3(0.271,0.287,0.321)*(cutEdge+pow(sat(dot(n,normalize(vec3(-0.811,0.58,0.0)))),21.0));
        if (surface==30) { color *= 0.17+0.52*treads; }
        if (bolt<0.041) { color *= 0.146; }
        if (bolt<0.022) { color = steel*(0.16+0.21*n.y); }
    }
    if (surface == 18) {
        color += vec3(0.631,0.564,0.389)*pow(sat(dot(n,normalize(vec3(0.69,0.721,0.0)))),27.0);
    }
    if (surface == 21) {
        float screw = length(vec2(p.y-0.791,stripe(z,1.41)));
        color = mix(steel*0.48,vec3(0.146,0.006,0.014),smoothstep(0.018,0.024,screw));
        if (screw<0.011) { color = vec3(0.023); }
    }
    if (surface == 16 || surface == 20) {
        vec3 bounce = reflect(rd,n);
        vec3 panel = mix(vec3(0.042,0.023,0.027),vec3(0.513,0.257,0.214),smoothstep(0.09,0.41,bounce.x));
        panel += vec3(0.46,0.513,0.719)*smoothstep(0.761,0.826,abs(bounce.z));
        color = panel+vec3(2.7,2.36,2.13)*exp(-46.0*abs(bounce.x+0.518));
        color *= 0.41+0.64*smoothstep(0.913,0.971,p.y);
    }
    if (surface == 18) {
        vec3 rr = reflect(rd,n);
        vec4 span = mirrored;
        float bright = 0.34+1.47*sat(dot(span.xyz,sunRay()));
        if (span.a < 111.0) { color = mix(color,vec3(1.0,0.93,0.85)*bright,0.761); }
        color *= 0.53+0.91*smoothstep(0.28,0.51,abs(rr.y));
        color += vec3(4.0,3.619,3.142)*pow(sat(dot(n,normalize(vec3(0.921,0.41,0.0)))),97.0);
    }
    color *= mix(vec3(0.154,0.191,0.289),vec3(1.0),max(solar,0.341*step(14.99,float(surface))*step(float(surface),20.01)));
    if (surface == 1 && p.x>1.19) {
        float joint = min(stripe(p.x+0.044,0.351),stripe(z,1.125));
        float rib = smoothstep(0.002,0.005,joint);
        color *= 0.46+0.79*mix(sand,brushed,0.36);
        color += vec3(0.066,0.053,0.045)*(1.0-rib);
    }
    color *= 1.0-0.69*pin;
    if (surface >= 4 && surface <= 14) { color *= 0.56+0.44*smoothstep(-0.79,0.32,p.y); }
    return vec4(color,hit.a);
}

// Superelliptic cross-sections. The lower chine arrives first, then the cab rises
// into a rounded roof. Matching caps let the last coach clear the same loading gauge.
float hull(vec3 q) {
    float s = min(q.z,112.0-q.z);
    float shoulder = smoothstep(-0.66,6.41,s);
    float radius = sqrt(max(0.00001,1.0-sq(1.0-sat(s*0.364))));
    float width = (1.151+0.334*shoulder)*radius;
    float height = (0.363+1.194*shoulder)*radius;
    float y = q.y-0.831-1.148*shoulder;
    float x = abs(q.x)/(width+0.004);
    float h = abs(y)/(height+0.004);
    // Ease the circular prow into the coach cross-section without a
    // change of tangent at the glazing or at the end of the taper.
    float roundGauge = sqrt(x*x+h*h);
    float sideGauge = sqrt(sqrt(pulse(x)+pulse(h)));
    float d = (mix(roundGauge,sideGauge,shoulder)-1.0)*min(width,height);
    return max(-s,d);
}
vec3 hullNormal(vec3 p) {
    vec2 k = vec2(0.0031,0.0);
    return normalize(vec3(hull(p+k.xyy)-hull(p-k.xyy),hull(p+k.yxy)-hull(p-k.yxy),hull(p+k.yyx)-hull(p-k.yyx)));
}

vec3 reflected(vec3 p, vec3 rd, vec3 n, vec4 vault) {
    vec3 r = reflect(rd, n);
    float hue = smoothstep(-0.03, 0.067, r.y);
    vec3 env = mix(mix(vec3(0.32, 0.34, 0.40), vec3(0.10, 0.58, 0.78), brine), air(r), hue);
    env += vec3(0.94, 0.86, 0.74) * smoothstep(0.02, 0.24, abs(r.y)) * step(0.0, -r.y);
    if (vault.a < 132.0) {
        // Crisp bright sunlit ivory-white concrete arch ribbons wrapping smoothly over the crimson nose.
        float archLit = 0.58 + 1.05 * sat(dot(vault.xyz, sunRay()));
        env = mix(vec3(1.52, 1.38, 1.22) * archLit, env, smoothstep(58.0, 132.0, vault.a));
    } else if (abs(r.y) < 0.145) {
        env = mix(env, mesas(r, 0.11), 0.90);
    }
    if (r.y < -0.031 && vault.a>=132.0) {
        vec3 road = p+r*(-p.y/r.y);
        float rib = stripe(road.z,2.25);
        float edge = 1.0-smoothstep(0.011,0.074,rib);
        vec3 sill = vec3(0.171,0.127,0.093)*(0.23+0.62*smoothstep(0.007,0.031,stripe(road.x,0.199)));
        float deck = 1.0-smoothstep(1.191,1.26,road.x);
        vec3 pigment = mix(sill,vec3(1.09,0.971,0.927),deck);
        pigment *= 1.0-0.72*edge;
        env = mix(env,pigment,smoothstep(0.031,0.146,-r.y)*smoothstep(-1.71,-1.22,road.x));
    }
    return env;
}

vec3 shadeExpressFinish(vec3 shell, vec3 p, vec3 q, vec3 rd, vec3 n, float z, float u, float high, float glass, float enamel, float mullion, float light, float coupling, vec4 vault) {
    vec3 sun = sunRay();
    float diffuse = sat(dot(sun, n));
    vec3 r = reflect(rd, n);
    float facing = sat(-dot(n, rd));
    // Stronger automotive clearcoat Fresnel & deep candy-carmine richness.
    float edge = 0.015 + 0.492 * pow(1.0 - facing, 3.8);
    float coat = 0.28 + 0.78 * polish;
    vec3 deepRed = mix(shell * vec3(0.62, 0.58, 0.76), shell * vec3(1.01, 0.80, 0.86), sat(0.22 + 0.78 * diffuse));
    vec3 bodyCol = mix(deepRed, shell, glass);
    vec3 env = reflected(p, rd, n, vault);
    float glint = sat(dot(sun, r));
    vec3 bounce = normalize(vec3(0.36, 0.78, 0.51));
    float catchlight = sat(dot(bounce, r));
    float spark = pow(glint, 640.0);
    // Soften harsh awning shadow clip on the nose while preserving crisp vault light rhythm.
    vec3 c = bodyCol * (0.107 + 0.07 * n.y + 0.817 * diffuse * (0.28 + 0.72 * light));
    c += env * (edge + 0.013 + glass * 0.068) * coat * (1.0 - 0.80 * mullion) * (0.50 + 0.50 * enamel);
    // Smoked panoramic windshield optical starburst flare.
    if (glass > 0.4 && z < 5.71) {
        vec2 glare = vec2(q.x+0.371,0.741*(z-3.35));
        float starAng = atan(glare.y,glare.x+0.00001);
        float spikes = pow(abs(cos(3.0 * starAng)), 16.0);
        float starCore = pow(catchlight,241.0)*0.17;
        float dist = dot(glare,glare);
        starCore += (30.0*exp(-719.0*dist)+exp(-27.0*dist)*(0.89+3.1*spikes))*pow(sat(rd.z),5.0);
        c += vec3(1.55, 1.62, 1.78) * starCore * glass;
    }
    float pinstripe = abs(high-0.864-0.023*cos(z*2.4));
    if (z > 3.0 && pinstripe < 0.023) { c += vec3(0.206,0.167,0.129)*light; }
    if (z < 5.7) {
        float joint = abs(z-0.869-0.171*high*high+0.226*u);
        c *= 1.0-0.74*(1.0-smoothstep(0.002,0.011,joint))*(1.0-smoothstep(1.47,1.61,high));
        float wipe = abs(z-2.66-0.07*u-0.19*sq(u));
        if (wipe < 0.021 && glass > 0.5) { c *= 0.14; }
        if (wipe < 0.029 && wipe > 0.021 && glass > 0.5) { c += vec3(0.081)*light; }
    }
    if (z<6.38) {
        float clear = 1.0-smoothstep(4.96,6.38,z);
        float bevel = sat((high-0.72)*0.791);
        float glaze = smoothstep(0.24,0.83,n.y);
        vec3 tint = vec3(0.96,0.094,0.073);
        float fire = exp(-26.0*abs(r.y+0.009+0.086*r.z));
        float peak = pow(sat(dot(r,normalize(vec3(-0.17,0.31,-0.937)))),93.0);
        float chrome = 0.11+0.92*smoothstep(0.39,1.31,env.x);
        c *= 1.0-clear*(1.0-glass)*(0.29+0.24*glaze-0.143*bevel);
        c += clear*(1.0-glass)*((0.037+0.184*glaze)*chrome*env*tint+vec3(0.091,0.027,0.011)*fire);
        c += clear*(vec3(0.73,0.238,0.137)*peak+vec3(0.51,0.025,0.022)*pow(sat(dot(r,normalize(vec3(-0.36,0.777,-0.51)))),51.0));
    }
    if (z<3.81) {
        float gleam = sq((high-1.031-0.176*z)*6.17)+sq((z-0.564)*2.49)+sq((q.x+0.199)*2.01);
        float flare = sq((high-1.181-0.182*z)*35.21)+sq((z-0.563)*20.13)+sq((q.x+0.213)*7.9);
        vec3 sparkRed = vec3(2.71,1.281,1.111)*exp(-flare);
        c += (sparkRed+vec3(0.961,0.072,0.045)*exp(-gleam))*(0.41+0.76*light);
    }
    float shoulder = sat(dot(normalize(vec3(-0.57, 0.28, -0.84)), r));
    c += vec3(1.82, 1.04, 0.72) * (3.9 * pow(shoulder, 520.0) + 0.20 * pow(shoulder, 48.0));
    c += vec3(1.15, 1.04, 0.88) * (0.35 + 0.65 * light) * (34.0 * spark + 0.48 * pow(glint, 42.0));
    c *= 0.10 + 0.90 * smoothstep(0.48, 1.28, high);
    if (coupling < 0.126 && z > 8.0) {
        c *= 0.031 + 0.21 * sq(sin(coupling * 169.0));
    }
    // Crisp glowing white micro-LED headlight dots along the lower nose bevel.
    if (z < 3.31) {
        float y = high - 0.616 - 0.277 * z;
        float strip = length(vec2(y, max(0.0, abs(z - 2.161) - 0.441)));
        if (strip < 0.074 && u > 0.709) {
            c *= 0.04;
            float dotDist = length(vec2(y, stripe(z - 0.017, 0.214)));
            c += vec3(5.2, 6.2, 7.4) * (1.0 - smoothstep(0.017, 0.040, dotDist));
        }
        c += vec3(0.10, 0.19, 0.29) * exp(-10.5 * strip) * step(0.81, u);
    }
    return c;
}

vec3 paint(vec3 p, vec3 q, vec3 rd) {
    vec3 n = hullNormal(q);
    float lobe = stripe(q.z-7.0,14.0);
    float panel = sin(3.14159265*q.z);
    float kink = exp(-223.0*sq(lobe-5.67))-exp(-174.0*sq(lobe-6.66));
    float trim = 0.11*exp(-sq((q.y-0.831)*21.71))-0.061*exp(-sq((q.y-0.974)*13.3));
    float bend = smoothstep(5.91,6.41,min(q.z,112.0-q.z));
    n = normalize(n+vec3(0.0,trim+0.0009*panel,0.0021*panel+0.029*kink)*bend);
    float z = min(q.z,112.0-q.z);
    float u = abs(q.x);
    float high = 0.418+(q.y-0.418)*1.09;
    float pitch = wrap(q.z-7.0,14.0);
    float coupling = 7.0-abs(pitch);
    float seam = stripe(pitch,2.0);
    float sill = 1.802+0.041*sin(0.317*pitch);
    float belt = min(high-sill,2.791-high);
    float lengthwise = min(z-6.42,coupling-0.91);
    float mask = min(belt,lengthwise)-0.061*exp(-7.0*min(abs(belt),abs(lengthwise)));
    float glass = smoothstep(-0.011,0.021,mask);
    float brow = z-2.131-0.791*sq(u);
    float pane = min(min(high-1.665-0.271*u,3.881-high),min(brow,5.97-z));
    glass = max(glass,smoothstep(-0.041,0.019,pane));
    // The vault towards the sun, then in the paint, by one call.
    float light = 0.0;
    vec4 vault = vec4(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        vec3 way = sunRay();
        if (i==1) { way = reflect(rd,n); }
        vault = arcade(p,way);
        if (i==0) { light = smoothstep(121.0,169.0,vault.a); }
    }
    float facing = sat(-dot(n,rd));
    // Integrate the clearcoat grain when its projected wavelength drops below one pixel.
    float footprint = length(p-carriageEye())*rigFov()/(max(0.13,facing)*resolution.y);
    float flake = noise2(vec2(z+q.y,q.y+u*0.43)*117.0);
    float fleck = 0.5+(flake-0.5)*(1.0-smoothstep(0.0021,0.014,footprint));
    vec3 ruby = vec3(0.661,0.0016,0.008)*(0.889+0.199*fleck);
    vec3 tinted = vec3(0.001,0.007,0.016);
    if (glass > 0.01) {
        float frame = min(abs(seam-0.95),min(abs(mask),abs(pane)));
        tinted += vec3(0.013,0.019,0.037)*smoothstep(0.0,0.411,high-1.71);
        if (z > 6.19) {
            tinted += vec3(0.063,0.061,0.051)*exp(-6.61*abs(high-2.133))*sq(sin(3.14159265*z));
            float cabin = z+0.31*rd.z/max(0.047,abs(rd.x));
            float headrest = length(vec2(stripe(cabin,1.0),max(0.0,high-2.073)));
            tinted += vec3(0.083,0.057,0.037)*(1.0-smoothstep(0.111,0.153,headrest));
            if (frame < 0.054) { tinted *= 0.093; }
        } else {
            if (u > 1.04 && z < 4.96 && abs(high-2.86) < 0.031) { tinted *= 0.13; }
        }
    }
    vec3 shell = mix(ruby,tinted,glass);
    float jamb = min(abs(seam-0.953),abs(lengthwise-0.124));
    float visor = smoothstep(0.061,0.144,mask);
    float mullion = (1.0-smoothstep(0.011,0.034,jamb))*visor;
    float enamel = smoothstep(0.009,0.024,min(abs(mask),abs(pane)));
    float studs = length(vec2(stripe(q.z,0.214),high-0.714));
    if (studs < 0.021) { shell *= 0.117; }
    shell *= (0.221+0.779*enamel)*(1.0-0.87*mullion);
    float bevel = min(abs(high-0.791-0.673*smoothstep(0.011,6.11,z)),abs(high-0.813));
    float access = min(abs(coupling-1.37),abs(coupling-0.29));
    float service = min(min(high-0.81,2.979-high),z-6.8);
    if (access < 0.021 && service > 0.0) { shell *= 0.17; }
    if (access < 0.041 && service > 0.0) { shell *= 1.27; }
    if (bevel < 0.019 || (abs(coupling-1.531) < 0.014 && z>6.8) || abs(pane) < 0.037 || abs(mask) < 0.047) { shell *= 0.21; }
    if (bevel < 0.043 && bevel > 0.019) { shell *= 1.31; }
    return shadeExpressFinish(shell,p,q,rd,n,z,u,high,glass,enamel,mullion,light,coupling,vault);
}

// The coach is a constant fourth-power cross-section. Its derivative along the
// ray has one root. Split there and bisect the decreasing half for the first hit.
float section(vec2 a) { return pulse(a.x)+pulse(a.y); }
float carriage(vec3 eye, vec3 rd, float first, float last) {
    vec2 p = (eye.xy-vec2(0.0,1.979))/vec2(1.489,1.561);
    vec2 v = rd.xy/vec2(1.489,1.561);
    vec2 weight = sign(v)*pow(abs(v),vec2(0.33333333333));
    float closest = -dot(weight,p)/max(0.00000001,dot(weight,v));
    float lo = first;
    float hi = clamp(closest,first,last);
    if (section(p+v*hi) > 1.0) { return 200.0; }
    for (int j = 0; j < 15; j++) {
        float mid = 0.5*(lo+hi);
        if (section(p+v*mid) > 1.0) { lo = mid; }
        else { hi = mid; }
    }
    return hi;
}
vec4 express(vec3 eye, vec3 rd, vec4 other) {
    float front = station();
    if (rigChanged()) {
        // Pick the same passing express on either side of the loop seam.
        front = front-(eye.z-mile());
        if (rd.z>=0.0) { front -= 346.0*floor((front+112.0)/346.0); }
        else { front -= 346.0*ceil(front/346.0); }
        if ((5.18-eye.x)*rd.x<=0.0 && abs(5.18-eye.x)>1.497) { return other; }
    } else if (rd.x <= 0.0 || front < -113.0) { return other; }
    if (front > 159.0) { return other; }
    vec3 origin = vec3(5.18,0.0,eye.z+front);
    vec3 q = eye-origin;
    vec4 bounds = box(q,rd,vec3(0.0,1.979,56.0),vec3(1.497,1.57,56.0));
    float d = bounds.a;
    if (abs(q.x)<1.497 && abs(q.y-1.979)<1.57 && abs(q.z-56.0)<56.0) {
        // The coach is hollow. Cull the outside skin from within it.
        if (hull(q)<0.0) { return other; }
        d = 0.0001;
    }
    float stop = min(other.a,160.0);
    vec4 car = box(q,rd,vec3(0.0,0.571,56.0),vec3(1.071,0.181,53.701));
    stop = min(stop,car.a);
    float along = rd.z;
    if (abs(along)<0.000001) { along = 0.000001; }
    float fore = (6.41-q.z)/along;
    float aft = (105.59-q.z)/along;
    float beginCabin = min(fore,aft);
    float endCabin = max(fore,aft);
    float found = -1.0;
    for (int i = 0; i < 200; i++) {
        if (d >= stop) { break; }
        if (d >= beginCabin && d < endCabin) {
            float nearHit = carriage(q,rd,d,min(endCabin,stop));
            if (nearHit < stop) {
                found = nearHit;
                break;
            }
            d = endCabin;
            if (d >= stop) { break; }
        }
        vec3 at = q+rd*d;
        if ((rd.z>0.0 && at.z>112.0) || (rd.z<0.0 && at.z<0.0)) { break; }
        float stepSize = hull(at);
        if (stepSize < 0.001+0.00014*d) {
            found = d;
            break;
        }
        float advance = max(0.00071,0.69*stepSize);
        if (d < beginCabin) { d = min(beginCabin,d+advance); }
        else { d += advance; }
    }
    if (found >= 0.0) { return vec4(paint(eye+rd*found,q+rd*found,rd),found); }
    if (car.a < other.a && car.a < 159.0) {
        vec3 place = q+car.a*rd;
        vec3 skirting = vec3(0.023,0.024,0.036)*(0.371+sq(sin(53.71*place.z)));
        if (stripe(place.z,14.0) < 0.341) { skirting *= 0.19; }
        return vec4(skirting,car.a);
    }
    return other;
}

vec4 trace(vec2 uv) {
    vec3 eye = carriageEye();
    vec3 rd = gaze(uv);
    if (eye.y< -3.68) { return vec4(0.021,0.053,0.059,0.0); }
    vec4 rib = arcade(eye,rd);
    if (rib.a<=0.0) { return vec4(0.017,0.013,0.019,0.0); }
    vec4 hit = railbed(eye,rd,vec4(0.0,0.0,0.0,rib.a));
    float fixedDepth = hit.a;
    hit = express(eye,rd,hit);
    bool low = eye.y+hit.a*rd.y< -3.32;
    bool fading = hit.a<fixedDepth && hit.a>150.0 && fixedDepth>=180.0;
    vec4 beyond = vec4(0.0);
    if (hit.a >= 180.0 || low || fading) { beyond = panorama(eye,rd); }
    if (hit.a >= 180.0 || (low && beyond.a<hit.a)) { return beyond; }
    if (hit.a == rib.a) { hit = vec4(concrete(eye+rd*rib.a,rib.xyz,rd),rib.a); }
    vec3 veil = vec3(0.683,0.777,1.097);
    float extinction = smoothstep(41.0,155.0,hit.a);
    vec3 col = mix(hit.rgb,veil,extinction);
    if (fading) { col = mix(col,beyond.rgb,smoothstep(150.0,159.0,hit.a)); }
    return vec4(col,hit.a);
}

vec4 draw(vec2 uv) {
    // Rotated pair of subpixel rays to integrate sleepers and the moving arch silhouettes.
    vec2 offset = vec2(0.264,-0.213)/resolution;
    // One copy of trace for both rays: the compiler inlines every call.
    vec4 first = vec4(0.0);
    for (int j = 0; j<2; j++) {
        vec4 a = trace(uv+offset*(1.0-2.0*float(j)));
        if (j==1) { return vec4(0.5*(first.rgb+a.rgb),min(first.a,a.a)); }
        if (a.a >= 181.0) { return a; }
        first = a;
    }
    return first;
}

void main() { fragColor = draw(v_texCoord); }
