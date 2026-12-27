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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float spines;
uniform float swell;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D crownTex;
uniform sampler2D peakTex;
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

float radioView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float phase = 6.28318530718*fract(time);
    return vec3(1.61*(travel-0.5),0.47+0.66*altitude+0.27*swell*sin(phase*2.0),2.19*(approach-0.5));
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.17);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.047*sin(phase+0.7));
    vec2 yz = turn(vec2(film.y,0.83),-(0.13+0.041*swell));
    float narrow = 1.0-smoothstep(0.69,1.37,resolution.x/resolution.y);
    vec2 xz = turn(vec2(film.x,yz.y),0.153*(travel-0.5)-0.279*narrow);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec4 skeleton(vec3 normal,float spin) {
    vec2 r = turn(normal.xz,spin);
    float a = 0.0;
    if (dot(r,r)>0.0000001) { a = atan(r.y,r.x); }
    vec2 grid = vec2(a,asin(clamp(normal.y,-1.0,1.0)))*122.2309963+vec2(383.5,191.5);
    grid.y = clamp(grid.y,0.0,382.999);
    vec2 f = fract(grid);
    int i = (int(floor(grid.x))+768)%768;
    int j = (i+1)%768;
    int k = int(grid.y);
    vec4 u = mix(texelFetch(crownTex,ivec2(i,k),0),texelFetch(crownTex,ivec2(j,k),0),f.x);
    vec4 v = mix(texelFetch(crownTex,ivec2(i,k+1),0),texelFetch(crownTex,ivec2(j,k+1),0),f.x);
    return mix(u,v,f.y);
}
float spinOf(float group,float layer) {
    float side = 2.0*step(0.25,fract(0.5*group))-1.0;
    float phase = 6.28318531*fract(time);
    float spin = side*phase;
    if (layer<0.8) { spin = -spin+1.97; }
    if (layer<0.5) { spin = 2.0*side*phase-1.27; }
    return spin+0.713*group;
}
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.0000001));
}
vec3 trace(vec3 eye, vec3 ray, float limit, float footprint) {
    vec3 best = vec3(limit,-1.0,0.0);
    vec3 inv = inverseRay(ray);
    bool offshore = texelFetch(poseTex,ivec2(1,384),0).w>0.0;
    for (int g = 0; g < 28; g++) {
        if (g==12 && !offshore) { break; }
        vec4 lo = texelFetch(boundsTex,ivec2(0,g),0);
        vec4 hi = texelFetch(boundsTex,ivec2(1,g),0);
        vec3 t0g = (lo.xyz-eye)*inv;
        vec3 t1g = (hi.xyz-eye)*inv;
        vec3 entry = min(t0g,t1g);
        vec3 exitT = max(t0g,t1g);
        float start = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (int i = int(lo.w); i < int(hi.w); i++) {
            vec3 rel = eye-texelFetch(poseTex,ivec2(0,i),0).xyz;
            vec4 u = texelFetch(poseTex,ivec2(1,i),0);
            vec4 v = texelFetch(poseTex,ivec2(2,i),0);
            vec4 w = texelFetch(poseTex,ivec2(3,i),0);
            vec3 o = vec3(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            vec3 d = vec3(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            vec3 extent = vec3(u.w,v.w,w.w);
            vec3 a = o/extent;
            vec3 b = d/extent;
            float scale = 1.0/dot(b,b);
            float mid = -dot(a,b)*scale;
            vec3 foot = a+b*mid;
            float r2 = 1.0-dot(foot,foot);
            if (r2 <= 0.0) { continue; }
            float halfT = sqrt(r2*scale);
            float nearT = mid-halfT;
            float farT = mid+halfT;
            if (nearT>=best.x || farT<=0.0) { continue; }
            if (i==int(lo.w)) {
                // Scan the near walls first, then the inside of the far
                // walls. Empty openings leave the ray in free space.
                for (int lane = 0;lane<6;lane++) {
                    float layer = 1.0;
                    if (lane==1 || lane==4) { layer = 0.687; }
                    if (lane==2 || lane==3) { layer = 0.396; }
                    float disc = layer*layer-dot(foot,foot);
                    if (disc<=0.0) { continue; }
                    float side = 2.0*step(2.5,float(lane))-1.0;
                    float z = mid+side*sqrt(disc*scale);
                    if (z<=0.0 || z>=best.x) { continue; }
                    vec3 point = normalize(rel+ray*z);
                    float spin = spinOf(float(g),layer);
                    vec4 lattice = skeleton(point,spin);
                    float edge = (layer-1.0)*0.0013;
                    edge += min(0.016,footprint*z/max(0.071,extent.x*layer));
                    if (lattice.x<edge) {
                        best = vec3(z,float(i),side*layer);
                        break;
                    }
                }
            } else if (nearT > 0.0 && nearT < min(farT,best.x)) {
                // Intersect the rounded base with a tapered cap. Work
                // around the chord midpoint to retain precision at range.
                vec3 edge = foot-b*halfT;
                float rim = 1.037-0.947*edge.y;
                float enter = nearT;
                if (dot(edge.xz,edge.xz)>rim*rim) {
                    vec3 stride = 2.0*halfT*b;
                    float tilt = 0.947*stride.y;
                    float qa = dot(stride.xz,stride.xz)-tilt*tilt;
                    float qb = dot(edge.xz,stride.xz)+rim*tilt;
                    float qc = dot(edge.xz,edge.xz)-rim*rim;
                    float root = qb*qb-qa*qc;
                    if (root<=0.0) { continue; }
                    float den = sqrt(root)-qb;
                    if (den<=qc) { continue; }
                    enter += 2.0*halfT*(qc/den);
                }
                if (enter<best.x) { best = vec3(enter,float(i),farT-enter); }
            } else if (offshore && nearT<=0.0 && farT>0.0) {
                // Starting inside a quill's rounded envelope, clip the remaining
                // chord to its tapered tip from whichever end is outside.
                vec3 stepRay = b*farT;
                vec3 endPoint = a+stepRay;
                bool inside = dot(a.xz,a.xz)<=(1.037-0.947*a.y)*(1.037-0.947*a.y);
                vec3 tipPoint = a;
                if (inside) {
                    tipPoint = endPoint;
                    stepRay = -stepRay;
                }
                float cap = 1.037-0.947*tipPoint.y;
                float c0 = dot(tipPoint.xz,tipPoint.xz)-cap*cap;
                float atT = farT;
                if (c0>0.0) {
                    float slope = 0.947*stepRay.y;
                    float c2 = dot(stepRay.xz,stepRay.xz)-slope*slope;
                    float c1 = dot(tipPoint.xz,stepRay.xz)+cap*slope;
                    float disc = c1*c1-c2*c0;
                    if (disc<=0.0) { continue; }
                    float den = sqrt(disc)-c1;
                    if (den<=c0) { continue; }
                    atT = farT*c0/den;
                    if (inside) { atT = farT-atT; }
                }
                if (atT>0.0 && atT<best.x) { best = vec3(atT,float(i),farT-atT); }
            }
        }
    }
    return best;
}

vec3 sun() { return normalize(vec3(0.23,0.24,1.0)); }

float transmission(vec3 p) {
    vec2 xy = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2(255.5,127.5);
    // Keep the original texel phase in the central atlas section.
    float reveal = radioView();
    vec2 expanded = xy+vec2(64.0,0.0);
    if (min(expanded.x,expanded.y)<0.0 || expanded.x>638.99 || expanded.y>382.99) { return 1.0; }
    if (reveal<=0.0 && (min(xy.x,xy.y)<0.0 || xy.x>510.99 || xy.y>254.99)) { return 1.0; }
    ivec2 base = ivec2(floor(xy))+ivec2(64,0);
    vec2 f = fract(xy);
    vec4 z = vec4(texelFetch(solarTex,base,0).x,texelFetch(solarTex,base+ivec2(1,0),0).x,
                  texelFetch(solarTex,base+ivec2(0,1),0).x,texelFetch(solarTex,base+ivec2(1,1),0).x);
    vec4 amount = smoothstep(vec4(-0.15),vec4(0.36),vec4(p.z)-z+vec4(0.29));
    float light = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    float border = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    float outerEdge = min(min(expanded.x,expanded.y),min(639.0-expanded.x,383.0-expanded.y));
    float cover = mix(smoothstep(0.0,19.0,border),smoothstep(0.0,19.0,outerEdge),reveal);
    return mix(1.0,light,cover);
}

// Maintain a common height field across the basalt and water. At the
// outer banks blend the overlapping strips at vertices, never in screen
// space. Both the crest walk and the reflected ray use these patches.
vec4 bankRow(int x, int z) {
    vec4 a = texelFetch(landTex,ivec2(x,z),0);
    if (x>576) {
        vec4 b = texelFetch(landTex,ivec2(x-576,z),0);
        a = mix(a,b,smoothstep(576.0,639.0,float(x)));
    }
    return a;
}

vec4 outerBank(ivec2 cell) {
    int x = cell.x;
    int z = cell.y;
    if (x>=64 && x<=576 && z>=64 && z<=448) {
        return texelFetch(landTex,cell,0);
    }
    x = 64+((x-64)%576+576)%576;
    if (z<64) {
        if (z>0) {
            return mix(bankRow(x,128-z),bankRow(x,z),smoothstep(0.0,64.0,float(z)));
        }
        z = 128-z;
    }
    if (z>511) { z = 192+(z-192)%320; }
    vec4 value = bankRow(x,z);
    if (z>448) {
        value = mix(value,bankRow(x,z-320),smoothstep(448.0,511.0,float(z)));
    }
    return value;
}

float bankTop(int x,int z,int layer) {
    float h = texelFetch(peakTex,ivec2(x,z),0)[layer];
    if (x>=72) {
        h = max(h,texelFetch(peakTex,ivec2(x-72,z),0)[layer]);
    }
    return h;
}

float outerPeak(ivec2 cell,int layer) {
    int x = cell.x;
    int z = cell.y;
    if (x>=8 && x<72 && z>=8 && z<56) {
        return texelFetch(peakTex,cell,0)[layer];
    }
    x = 8+((x-8)%72+72)%72;
    if (z<8) {
        if (z>=0) { return max(bankTop(x,z,layer),bankTop(x,15-z,layer)); }
        z = 15-z;
    }
    if (z>63) { z = 24+(z-24)%40; }
    float h = bankTop(x,z,layer);
    if (z>=56) { h = max(h,bankTop(x,z-40,layer)); }
    return h;
}

vec4 bankVertex(ivec2 cell) {
    vec4 val = outerBank(cell);
    float blend = radioView();
    if (blend<1.0 && cell.x>=0 && cell.x<640 && cell.y>=0 && cell.y<512) {
        return mix(texelFetch(landTex,cell,0),val,blend);
    }
    return val;
}

float bankPeak(ivec2 cell, int layer) {
    float height = outerPeak(cell,layer);
    if (radioView()<1.0 && cell.x>=0 && cell.x<80 && cell.y>=0 && cell.y<64) {
        height = max(texelFetch(peakTex,cell,0)[layer],height);
    }
    return height;
}

vec4 floorAt(vec2 p) {
    if (radioView()>0.0) {
        vec2 q = p/0.084+vec2(319.5,85.5);
        ivec2 cell = ivec2(floor(q));
        vec2 uv = fract(q);
        vec4 low = mix(bankVertex(cell),bankVertex(cell+ivec2(1,0)),uv.x);
        vec4 high = mix(bankVertex(cell+ivec2(0,1)),bankVertex(cell+ivec2(1)),uv.x);
        return mix(low,high,uv.y);
    }
    vec2 grid = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(grid);
    vec2 f = fract(grid);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1),0),f.x);
    return mix(a,b,f.y);
}
// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float terrain(vec3 eye, vec3 ray, float limit, int layer) {
    vec2 gridOrigin = eye.xz/0.084+vec2(319.5,85.5);
    vec2 velocity = ray.xz/0.084;
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    vec2 bounds = vec2(638.997,510.997);
    bool expanded = radioView()>0.0;
    if (!expanded && (min(gridOrigin.x,gridOrigin.y)<0.0 || gridOrigin.x>=bounds.x || gridOrigin.y>=bounds.y)) { return 180.0; }
    vec2 exitT = (mix(vec2(0.001),bounds,dir)-gridOrigin)*inv;
    float span = min(limit,min(exitT.x,exitT.y));
    float a = 0.0;
    // Above the largest swell, including ripple and breaker amplitudes.
    if (layer==1 && eye.y>0.457) {
        if (ray.y>=0.0) { return 180.0; }
        a = (0.457-eye.y)/ray.y;
    }
    if (expanded) {
        span = mix(span,min(limit,150.0),radioView());
        if (layer==0 && eye.y>3.95) {
            if (ray.y>=0.0) { return 180.0; }
            a = (3.95-eye.y)/ray.y;
        }
    }
    float checkTo = 0.0;
    for (int k = 0; k<2540; k++) {
        if (a>=span || (!expanded && k>=1197)) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>3.95) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (expanded) { g += sign(velocity)*0.000147; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            if (velocity.x==0.0) { boundary.x = span; }
            if (velocity.y==0.0) { boundary.y = span; }
            checkTo = min(span,min(boundary.x,boundary.y));
            float ceiling = 0.0;
            if (expanded) { ceiling = bankPeak(ivec2(tile),layer); }
            else { ceiling = texelFetch(peakTex,ivec2(tile),0)[layer]; }
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        if (velocity.x==0.0) { next.x = span; }
        if (velocity.y==0.0) { next.y = span; }
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(cell);
        ivec2 j = i+ivec2(1);
        vec4 heights = vec4(0.0);
        if (expanded) {
            heights = vec4(bankVertex(i)[layer],bankVertex(ivec2(j.x,i.y))[layer],
                           bankVertex(ivec2(i.x,j.y))[layer],bankVertex(j)[layer]);
        } else {
            heights = vec4(texelFetch(landTex,i,0)[layer],texelFetch(landTex,ivec2(j.x,i.y),0)[layer],
                           texelFetch(landTex,ivec2(i.x,j.y),0)[layer],texelFetch(landTex,j,0)[layer]);
        }
        float h00 = heights.x;
        float h10 = heights.y;
        float h01 = heights.z;
        float h11 = heights.w;
        if (min(h,eye.y+ray.y*b)<=max(max(h00,h10),max(h01,h11))) {
            vec2 uv = gridOrigin+velocity*a-cell;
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
    return 180.0;
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.8);
    float clearance = max(0.48,floorAt(eye.xz).x+0.27);
    eye.y = max(eye.y,mix(min(shotOrigin().y,clearance),clearance,radioView()));
    return eye;
}

vec3 origHorizon(vec3 eye, vec3 ray, float t) {
    vec2 slope = ray.xy / max(0.15, ray.z);
    float h = max(0.0, ray.y);
    float radius = length(ray - sun());

    // Deep midnight indigo-slate space sky
    vec3 color = mix(vec3(0.008, 0.026, 0.056), vec3(0.002, 0.006, 0.018), smoothstep(0.0, 0.55, h));
    // Subtle diagonal Milky Way stardust veil
    float mw = exp(-sq((slope.x * 0.65 - slope.y * 0.75 + 0.18) * 3.8));
    float dust = fbm(slope * vec2(4.2, 5.8) + vec2(0.05 * cos(t), 0.04 * sin(t)));
    color += vec3(0.051, 0.13, 0.234) * mw * sq(dust);

    // Crisp pinpoint multi-scale starfield
    vec2 sA = slope * 177.0;
    vec2 iA = floor(sA);
    vec2 fA = fract(sA) - vec2(0.5);
    float hA = hashCell(ivec2(iA));
    vec2 jA = (vec2(hashCell(ivec2(iA + vec2(17.0, 5.0))), hashCell(ivec2(iA + vec2(9.0, 31.0)))) - vec2(0.5)) * 0.62;
    float starA = smoothstep(0.965, 0.999, hA) * exp(-28.1 * dot(fA - jA, fA - jA));
    vec2 sB = slope * 351.0 + vec2(37.0, 19.0);
    float hB = hashCell(ivec2(floor(sB)));
    vec2 fB = fract(sB) - vec2(0.5);
    float starB = smoothstep(0.984, 0.999, hB) * exp(-23.7 * dot(fB, fB));
    color += vec3(0.76, 0.92, 1.15) * (starA * 1.13 + starB * 0.57) * (0.76 + 0.24 * cos(t * 2.0 + hA * 63.0));

    float band = exp(-11.1*h);
    color += vec3(0.167,0.224,0.32)*band*(0.51+dust);
    color += vec3(0.173,0.217,0.312)*exp(-7.41*radius);
    vec2 coast = vec2(eye.x*0.0197+slope.x,1.2);
    float isle = 0.171*fbm(coast*6.11)+0.015*noise2(coast*93.0)-0.057;
    isle *= 1.0-0.51*smoothstep(0.0,0.81,coast.x);
    float dark = 1.0-smoothstep(isle-0.002,isle+0.002,slope.y);
    color = mix(color,vec3(0.026,0.038,0.057)*(0.41+dust),dark);
    return mix(vec3(0.078,0.097,0.154)*(0.27+dust),color,smoothstep(-0.027,-0.018,slope.y));
}

float hashSky3(ivec3 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u) ^ (uint(p.z) * 2798796415u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noiseSky3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (vec3(3.0) - 2.0 * f);
    ivec3 b = ivec3(i);
    float n000 = hashSky3(b);
    float n100 = hashSky3(b + ivec3(1, 0, 0));
    float n010 = hashSky3(b + ivec3(0, 1, 0));
    float n110 = hashSky3(b + ivec3(1, 1, 0));
    float n001 = hashSky3(b + ivec3(0, 0, 1));
    float n101 = hashSky3(b + ivec3(1, 0, 1));
    float n011 = hashSky3(b + ivec3(0, 1, 1));
    float n111 = hashSky3(b + ivec3(1, 1, 1));
    float nx00 = mix(n000, n100, f.x);
    float nx10 = mix(n010, n110, f.x);
    float nx01 = mix(n001, n101, f.x);
    float nx11 = mix(n011, n111, f.x);
    return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbmSky3(vec3 q) {
    vec3 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noiseSky3(p);
        p = vec3(1.63 * p.x - 1.25 * p.z, 1.25 * p.x + 1.63 * p.y, 1.63 * p.z - 1.25 * p.y) + vec3(7.13, 3.41, 5.29);
        a *= 0.5;
    }
    return v;
}

// Isotropic 3D spherical star shell with zero zenith streaks or cube seams.
vec2 starLayer3(vec3 dir, float scale, float lo, float sharp, ivec3 salt) {
    vec3 sp = dir * scale;
    ivec3 cell = ivec3(floor(sp));
    float h = hashSky3(cell + salt);
    float gate = smoothstep(0.0, 1.0, (h - lo) / (0.999 - lo));
    if (gate <= 0.0) { return vec2(0.0, h); }
    vec3 jitter = vec3(
        hashSky3(cell + salt + ivec3(17, 5, 11)),
        hashSky3(cell + salt + ivec3(9, 31, 7)),
        hashSky3(cell + salt + ivec3(23, 13, 29))
    );
    vec3 starPos = vec3(cell) + vec3(0.30) + 0.40 * jitter;
    vec3 starDir = normalize(starPos);
    float d = length(dir - starDir) * scale;
    return vec2(gate * exp(-sharp * d * d), h);
}

vec3 horizon360(vec3 eye, vec3 ray, float t) {
    vec3 dir = normalize(ray);
    vec2 v = dir.xz;
    vec2 q = v / max(0.0001, length(v));
    float h = max(0.0, dir.y);
    vec3 sDir = sun();
    float radius = length(dir - sDir);

    // Deep midnight indigo-slate space vault
    vec3 color = mix(vec3(0.008, 0.026, 0.056), vec3(0.002, 0.006, 0.018), smoothstep(0.0, 0.55, h));

    // Great-circle Milky Way galactic band and isotropic 3D nebula dust
    vec3 mwNormal = normalize(vec3(0.65, -0.75, 0.18));
    float mw = exp(-sq(dot(dir, mwNormal) * 3.8));
    vec3 drift = vec3(0.06 * cos(t), 0.05 * sin(t), 0.04 * sin(t));
    float dust = fbmSky3(dir * 4.6 + drift);
    float rift = fbmSky3(dir * 9.8 + vec3(3.1, -2.4, 1.7) + vec3(0.04 * sin(t), 0.0, 0.04 * cos(t)));
    color += vec3(0.055, 0.145, 0.255) * mw * sq(dust) * (0.65 + 0.55 * rift);
    color += vec3(0.018, 0.052, 0.098) * smoothstep(0.32, 0.78, dust) * (0.45 + 0.55 * mw) * smoothstep(-0.05, 0.35, dir.y);

    // Pinpoint multi-scale 3D starfield above the waterline
    float skyMask = smoothstep(-0.02, 0.06, dir.y);
    if (skyMask > 0.0) {
        vec2 sA = starLayer3(dir, 145.0, 0.962, 46.0, ivec3(0, 0, 0));
        vec2 sB = starLayer3(dir, 285.0, 0.980, 42.0, ivec3(37, 19, 53));
        float twinkle = 0.76 + 0.24 * cos(t * 2.0 + sA.y * 63.0);
        vec3 starTint = mix(vec3(0.76, 0.92, 1.15), vec3(0.92, 0.96, 1.18), fract(sA.y * 19.7));
        color += starTint * (sA.x * 1.18 + sB.x * 0.60) * twinkle * skyMask;
    }

    // Nocturnal horizon mist glow and lunar sky halo
    float band = exp(-11.1 * h);
    color += vec3(0.167, 0.224, 0.32) * band * (0.51 + dust);
    color += vec3(0.173, 0.217, 0.312) * exp(-7.41 * radius);

    // 360-degree layered indigo island archipelago sampled on the unit circle
    if (dir.y < 0.22 && dir.y > -0.05) {
        float az = atan(q.y, q.x);
        float envFar = 0.76 + 0.26 * cos(az * 2.0 - 1.1) + 0.14 * sin(az * 3.0 + 0.5);
        float isleFar = (0.158 * fbm(q * 2.8 + vec2(-6.2, 5.1) + eye.xz * 0.004) + 0.018 * noise2(q * 48.0) - 0.064) * envFar;
        float farMask = 1.0 - smoothstep(0.0, 0.004, dir.y - isleFar);
        color = mix(color, vec3(0.046, 0.068, 0.108) * (0.45 + 0.65 * dust), farMask * 0.72);

        float envNear = 0.72 + 0.34 * sin(az * 2.0 + 0.9) + 0.22 * cos(az * 3.0 - 0.6);
        float ridgeBroad = fbm(q * 3.4 + vec2(1.7, -2.3) + eye.xz * 0.006);
        float ridgeMid = fbm(q * 9.5 + vec2(-4.1, 3.8) + eye.xz * 0.012);
        float ridgeFine = noise2(q * 64.0 + vec2(7.3, -5.9));
        float isle = (0.145 * ridgeBroad + 0.038 * ridgeMid + 0.010 * ridgeFine - 0.062) * envNear;
        float nearMask = 1.0 - smoothstep(0.0, 0.003, dir.y - isle);
        float crestRim = 1.0 - smoothstep(0.0, 0.014, max(0.0, isle - dir.y));
        vec3 isleCol = vec3(0.026, 0.038, 0.057) * (0.41 + dust) + vec3(0.030, 0.048, 0.078) * exp(-3.8 * radius) * crestRim;
        color = mix(color, isleCol, nearMask);
    }

    // Nocturnal ocean horizon falloff below the waterline
    if (dir.y < 0.01) {
        float down = max(0.0, -dir.y);
        vec2 seaUV = v / (0.16 + down);
        float seaWave = noise2(seaUV * 2.2 + vec2(0.15 * cos(t), 0.12 * sin(t)));
        float moonTrack = pow(max(0.0001, dot(q, normalize(sDir.xz))), 14.0) * (0.45 + 0.55 * seaWave) * exp(-10.0 * down);
        vec3 seaBase = mix(vec3(0.068, 0.088, 0.142) * (0.30 + 0.75 * dust), vec3(0.006, 0.020, 0.036) * (0.80 + 0.40 * seaWave), smoothstep(0.0, 0.22, down));
        seaBase += vec3(0.11, 0.16, 0.24) * moonTrack;
        color = mix(seaBase, color, smoothstep(-0.022, 0.004, dir.y));
    }
    return color;
}

vec3 horizon(vec3 eye, vec3 ray, float t) {
    float viewW = sat(radioView());
    if (viewW <= 0.0) { return origHorizon(eye, ray, t); }
    if (viewW >= 1.0) { return horizon360(eye, ray, t); }
    return mix(origHorizon(eye, ray, t), horizon360(eye, ray, t), viewW);
}

vec3 floorNormal(vec2 p, int layer) {
    vec2 d = vec2(0.039,0.0);
    return normalize(vec3(floorAt(p-d)[layer]-floorAt(p+d)[layer],0.078,
                          floorAt(p-d.yx)[layer]-floorAt(p+d.yx)[layer]));
}

vec3 ground(vec3 p,vec3 ray,float t,float sunlit) {
    vec3 norm = floorNormal(p.xz,0);
    float motion = radioView();
    float rangeT = p.z;
    float filtered = 0.0;
    if (motion>0.0) {
        float depth = length(p-camera());
        rangeT = mix(rangeT,depth,motion);
        float footprint = rigFov()*depth/(min(resolution.x,resolution.y)*max(0.19,abs(dot(ray,norm))));
        filtered = motion*smoothstep(0.009,0.05,footprint);
    }
    vec2 q = p.xz+vec2(-0.581,-0.431)*p.y;
    float fine = 0.63*fbm(q*12.7)+0.37*noise2(p.yz*17.9);
    float cliff = noise2(p.yz*vec2(36.11,5.79)+vec2(4.9*fine));
    float micro = noise2(q*58.0);
    micro = mix(micro,0.5,filtered);
    cliff = mix(cliff,0.47+0.39*(fine-0.5),0.71*filtered);
    float gold = smoothstep(0.38,0.69,fine+0.31*(noise2(q*2.9)-0.5));
    vec3 n = normalize(norm+vec3((micro-0.5)*0.73,(cliff-0.5)*0.671,(fine-0.5)*0.83));
    float grain = noise2(p.yz*68.0+p.xz*37.0);
    grain = mix(grain,0.5,0.87*filtered);
    n = normalize(n+vec3(0.13,-0.38,0.37)*(grain-0.5));
    vec3 reflected = reflect(ray,n);
    float light = sat(dot(n,sun()))*sunlit;
    float wet = sat(dot(reflected,sun()));
    float gloss = (0.029+0.137*fine)*(pow(wet,18.0)+5.71*pow(wet,149.0));
    vec3 basalt = mix(vec3(0.004,0.009,0.017),vec3(0.027,0.041,0.054),gold);
    vec3 col = basalt*(0.11+0.61*light+0.57*cliff);
    col += vec3(0.147,0.107,0.036)*smoothstep(0.49,0.78,grain)*sq(gold)*cliff;
    float back = sat(dot(reflected,normalize(vec3(-0.69,0.781,0.37))));
    col += vec3(0.47,0.64,1.0)*(gloss*sunlit+pow(back,37.0)*0.26+1.37*pow(cliff,13.0));
    float bounce = exp(-max(0.0,p.y-0.065)*6.8);
    col += vec3(0.019,0.117,0.134)*bounce*(0.21+fine)*sq(noise2(q*3.0+vec2(sin(t))));
    // Rock pools collect green films and pearled air along the tide line.
    float tuft = smoothstep(0.37,0.67,0.54*gold+0.29*cliff+0.31*fine);
    float weeds = 0.39*tuft*exp(-3.163*abs(p.y-0.119))*smoothstep(-0.33,0.79,norm.y)*(0.37+0.89*grain);
    col += vec3(0.129,0.163,0.051)*weeds*(0.231+0.857*sunlit);
    vec2 pool = vec2(9.0*(p.x-p.y),8.31*p.z+4.71*p.y);
    vec2 cell = floor(pool);
    vec2 local = fract(pool)-vec2(0.5);
    float seed = hashCell(ivec2(cell));
    local += 0.317*(vec2(seed,hashCell(ivec2(cell+vec2(7.0))))-vec2(0.5));
    float diameter = 0.031+0.107*sq(seed);
    float lens = (length(local)-diameter)*61.0;
    vec2 cap = local/diameter;
    vec2 hot = cap-vec2(-0.36,0.47);
    float dome = 1.0-smoothstep(0.55,1.0,dot(cap,cap));
    float dew = smoothstep(0.33,0.83,norm.y)*(0.069*exp(-lens*lens)+dome*(0.073+1.27*exp(-17.0*dot(hot,hot))));
    col += vec3(0.671,0.851,0.947)*dew*smoothstep(0.71,0.943,seed)*(0.271+0.711*weeds)*(1.0-smoothstep(2.91,7.71,rangeT));
    if (motion>0.0) {
        float water = floorAt(p.xz).y;
        float wash = exp(-9.17*abs(p.y-water));
        float gleam = pow(1.0-sat(-dot(norm,ray)),3.0);
        col += motion*wash*(0.19+0.81*fine)*vec3(0.059,0.191,0.217)*(0.111+gleam+0.43*cliff);
    }
    return col;
}

vec3 objectLight(vec3 p,vec3 ray,vec3 hit,float t,float sunlit) {
    int i = int(hit.y);
    vec4 origin = texelFetch(poseTex,ivec2(0,i),0);
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 rel = p-origin.xyz;
    if (origin.w>1.5) {
        vec3 grad = vec3(dot(rel,u.xyz)/sq(u.w),dot(rel,v.xyz)/sq(v.w),dot(rel,w.xyz)/sq(w.w));
        float height = dot(rel,v.xyz)/v.w;
        float radius = 1.037-0.947*height;
        float cone = smoothstep(-0.019,0.017,1.0-height*height-radius*radius);
        grad.y = mix(grad.y,0.947*radius/v.w,cone);
        vec3 n = normalize(grad.x*u.xyz+grad.y*v.xyz+grad.z*w.xyz);
        if (radioView()>0.0 && dot(n,ray)>0.0) { n = -n; }
        float rim = pow(1.0-sat(-dot(n,ray)),2.3);
        float caustic = pow(sat(dot(reflect(ray,n),sun())),13.0);
        float wave = pow(0.5+0.5*sin(12.0*dot(rel,v.xyz)/v.w-3.0*t),6.0);
        float tip = smoothstep(0.039,0.971,height);
        float fiber = pow(sat(dot(n,normalize(vec3(-0.691,0.591,-0.71)))),11.0);
        vec3 glass = mix(vec3(0.027,0.167,0.199),vec3(0.197,0.493,0.571),tip);
        glass *= 0.157+0.917*rim+0.417*wave+0.271*sunlit;
        float soft = 1.0-0.641*smoothstep(7.1,31.7,mix(p.z,hit.x,radioView()));
        vec3 edgeLight = vec3(1.11,1.91,2.71)*caustic+vec3(0.81,1.073,1.37)*(fiber+0.227*sq(tip));
        return soft*(glass+edgeLight);
    }
    vec3 n = normalize(rel);
    float spin = spinOf(float(i/32),abs(hit.z));
    vec4 strut = skeleton(n,spin);
    vec3 east = normalize(vec3(-n.z,0.000001,n.x));
    vec3 north = cross(n,east);
    vec4 a = skeleton(normalize(n+0.008*east),spin);
    vec4 b = skeleton(normalize(n+0.008*north),spin);
    vec3 bent = normalize(n+63.0*((a.x-strut.x)*east+(b.x-strut.x)*north));
    float rim = pow(1.0-sat(abs(dot(ray,n))),2.7);
    float depth = 0.291+0.61*abs(hit.z);
    if (hit.z>0.0) { depth *= 0.472; }
    float light = sat(0.39+0.63*dot(bent,normalize(vec3(-0.27,0.67,-0.71))));
    float spec = pow(sat(dot(reflect(ray,bent),sun())),13.0);
    float line = sat(0.77+0.63*strut.z-0.37*strut.y);
    float underside = smoothstep(-0.13,0.87,-n.y);
    float glint = smoothstep(0.68,0.99,strut.z);
    vec3 milk = vec3(0.791,0.741,0.661)*(0.171+0.619*light)*line;
    milk += vec3(0.117,0.157,0.197)*glint*light;
    vec3 silica = mix(milk,vec3(0.049,0.87,1.09)*(0.379+0.87*light),underside);
    silica += vec3(0.113,0.39,0.571)*rim*(0.431+sunlit);
    silica += vec3(1.19,1.51,1.94)*spec;
    float filigree = 1.0-smoothstep(0.001,0.009,abs(strut.x+0.0061));
    silica *= 0.71+0.57*filigree;
    silica += vec3(0.431,0.791,0.871)*glint*(0.61+0.39*sunlit);
    return silica*depth;
}

vec3 shoalMist(vec3 eye,vec3 ray,vec3 bg,float depth,float t) {
    float speed = -ray.x-0.053*ray.z;
    if (speed<0.081) { return bg; }
    vec3 color = bg;
    for (int i = 0; i<6; i++) {
        float k = float(i);
        float x = 7.73-0.527*k;
        float d = (x+eye.x+0.053*eye.z)/speed;
        if (d>=depth || d<0.37) { continue; }
        vec3 p = eye+d*ray;
        float phase = 3.0*t+0.63*p.z-0.41*k;
        float lobe = exp(-sq((p.z-6.13-0.53*sin(2.0*t))*0.51));
        lobe += 0.73*exp(-sq((p.z-11.87-0.67*cos(t))*0.61));
        lobe += 0.61*exp(-sq((p.z-19.27-0.81*sin(t))*0.47));
        float crest = 1.72+0.39*swell+0.39*sin(phase)+lobe*(2.61+0.57*cos(phase))-0.091*sq(k-2.17);
        float h = p.y-crest;
        if (h>2.57 || h< -4.17) { continue; }
        vec2 q = vec2(p.z+0.71*cos(t)+0.57*k,h+4.87*k);
        float foam = fbm(q*vec2(1.19,1.09)+vec2(0.217*sin(phase),0.47*cos(phase)));
        float edge = h+1.81-3.81*foam;
        float filaments = noise2(q*vec2(12.39,8.21)+vec2(6.31*foam));
        float groundFog = 1.0-smoothstep(-1.41,1.37,edge);
        float mass = 1.0-smoothstep(-0.42,0.17,edge+1.23*(filaments-0.51));
        vec2 cell = q*vec2(7.73,8.31)+vec2(filaments,foam);
        float bead = smoothstep(0.63,0.97,hashCell(ivec2(floor(cell))))*exp(-21.0*dot(fract(cell)-vec2(0.5),fract(cell)-vec2(0.5)));
        float spray = bead*sat(1.49-edge)*(1.0-mass);
        float opacity = sat((0.126*groundFog+0.36*mass)*smoothstep(-4.17,-1.87,h)+spray);
        float intensity = (0.38+0.79*foam)*sq(0.31+filaments)+0.21*groundFog+3.47*spray;
        vec3 surf = vec3(0.43,0.59,0.87)*intensity;
        float fade = 1.0-smoothstep(14.9,31.7,p.z);
        color = mix(color,surf,opacity*fade*sat(0.49+veil));
    }
    return color;
}
// Intersect the occupied strip before sampling. This also clips rays
// that enter the bank through a side, the crest, or the waterline.
vec2 surfRange(vec3 eye,vec3 ray,vec3 low,vec3 high,float limit) {
    vec3 inv = inverseRay(ray);
    vec3 a = (low-eye)*inv;
    vec3 b = (high-eye)*inv;
    vec3 nearSide = min(a,b);
    vec3 farSide = max(a,b);
    return vec2(max(0.0,max(nearSide.x,max(nearSide.y,nearSide.z))),
                min(limit,min(farSide.x,min(farSide.y,farSide.z))));
}

vec3 breaker(vec3 eye,vec3 ray,vec3 bg,float depth,float t) {
    float motion = radioView();
    vec3 base = bg;
    if (motion < 1.0) { base = shoalMist(eye,ray,bg,depth,t); }
    if (motion <= 0.0) { return base; }
    // Integrate spray through the curved shoal. Sampling optical depth
    // keeps a grazing ray continuous along the bank and through the fold.
    vec2 span = surfRange(eye,ray,vec3(-9.91,-0.29,-35.32),vec3(-4.47,8.31,31.71),depth);
    if (span.y<=span.x) { return mix(base,bg,motion); }
    float stride = (span.y-span.x)/18.0;
    vec3 color = bg;
    for (int i = 0; i<18; i++) {
        float d = span.y-(float(i)+0.5)*stride;
        vec3 p = eye+ray*d;
        float along = sqrt(sq(p.z+1.806)+0.091)-1.806;
        float k = (7.73+p.x+0.053*along)/0.527;
        if (k < -0.81 || k > 5.81) { continue; }
        float phase = 3.0*t+0.63*p.z-0.41*k;
        float lobe = exp(-sq((along-6.13-0.53*sin(2.0*t))*0.51));
        lobe += 0.73*exp(-sq((along-11.87-0.67*cos(t))*0.61));
        lobe += 0.61*exp(-sq((along-19.27-0.81*sin(t))*0.47));
        float crest = 1.72+0.39*swell+0.39*sin(phase)+lobe*(2.61+0.57*cos(phase))-0.091*sq(k-2.17);
        float h = p.y-crest;
        if (h>2.57 || h< -4.17) { continue; }
        vec2 q = vec2(p.z+0.71*cos(t)+0.57*k,h+0.81*k);
        float foam = fbm(q*vec2(1.19,1.09)+vec2(0.217*sin(phase),0.47*cos(phase)));
        float edge = h+1.81-3.81*foam;
        float filaments = noise2(q*vec2(12.39,8.21)+vec2(6.31*foam));
        float groundFog = 1.0-smoothstep(-1.41,1.37,edge);
        float mass = 1.0-smoothstep(-0.42,0.17,edge+1.23*(filaments-0.51));
        vec2 cell = q*vec2(7.73,8.31)+vec2(filaments,foam);
        float bead = smoothstep(0.63,0.97,hashCell(ivec2(floor(cell))))*exp(-21.0*dot(fract(cell)-vec2(0.5),fract(cell)-vec2(0.5)));
        float spray = bead*sat(1.49-edge)*(1.0-mass);
        float opacity = sat((0.126*groundFog+0.36*mass)*smoothstep(-4.17,-1.87,h)+spray);
        float intensity = (0.38+0.79*foam)*sq(0.31+filaments)+0.21*groundFog+3.47*spray;
        vec3 surf = vec3(0.43,0.59,0.87)*intensity;
        float taper = smoothstep(-0.81,0.83,k)*(1.0-smoothstep(4.27,5.81,k));
        taper *= smoothstep(-0.29,0.13,p.y)*(1.0-smoothstep(2.01,2.57,h));
        taper *= 1.0-smoothstep(14.9,31.7,along);
        float density = opacity*taper*sat(0.49+veil);
        color = mix(color,surf,1.0-exp(-2.24*density*stride));
    }
    return mix(base,color,motion);
}
// Use the same tile grid as the shore, with swept tentacles anchored
// at the interpolated rock surface. Arc tangents bend with the swell.
vec4 anemones(vec3 eye,vec3 ray,vec4 bg,float t) {
    float motion = radioView();
    bool roaming = motion > 0.0;
    if (!roaming && (ray.y>0.83 || ray.x>0.031 || ray.z<0.03)) { return bg; }
    vec2 span = vec2(0.0,13.0);
    if (roaming) {
        span = surfRange(eye,ray,vec3(-6.31,-0.01,-14.53),vec3(-0.49,1.92,10.87),bg.a);
        if (span.y<=span.x) { return bg; }
    }
    vec2 off = (eye.xz/0.084+vec2(319.5,85.5))*0.125;
    vec2 vel = ray.xz/0.672;
    vec2 dir = step(vec2(0.0),vel);
    vec2 inv = (2.0*dir-vec2(1.0))/max(abs(vel),vec2(0.0000001));
    float d = bg.a;
    vec3 c = bg.rgb;
    float a = span.x;
    for (int i = 0; i<54; i++) {
        if (a>min(d,span.y) || (!roaming && i>=31)) { break; }
        vec2 cell = floor(off+vel*(a+0.000026));
        vec2 edge = (cell+dir-off)*inv;
        float b = min(edge.x,edge.y);
        // Outside the baked bank, agree with the folded bed exactly at
        // the root. Keep local cells distinct on the two sides of the bay.
        vec4 bounds = vec4(0.0);
        if (roaming && cell.y < 10.0) {
            vec2 seed = vec2(hashCell(ivec2(cell)),hashCell(ivec2(cell+vec2(57.0))));
            vec2 bed = (cell*8.0+vec2(3.27)+1.46*seed-vec2(319.5,85.5))*0.084;
            if (bed.x< -0.83 && bed.x> -5.91 && bed.y< -4.59 && bed.y> -14.13) {
                float height = floorAt(bed).x;
                if (height>0.057 && height<1.47) {
                    bounds = vec4(0.0,0.0,height,0.15+0.259*seed.x);
                }
            }
        } else {
            bounds = texelFetch(peakTex,ivec2(cell),0);
        }
        float bottom = eye.y+min(a*ray.y,b*ray.y);
        float top = eye.y+max(a*ray.y,b*ray.y);
        a = max(a+0.00001,b);
        if (bounds.w==0.0 || bottom>bounds.z+bounds.w || top<bounds.z-0.04) { continue; }
        vec2 shift = vec2(hashCell(ivec2(cell)),hashCell(ivec2(cell+vec2(57.0))));
        vec2 root = (cell-off)*0.672+0.084*(vec2(3.27)+1.46*shift);
        vec3 center = vec3(root.x,bounds.z-eye.y-0.019,root.y);
        if (roaming) {
            vec3 mid = center+vec3(0.0,0.5*bounds.w,0.0);
            vec3 dist = mid-ray*clamp(dot(mid,ray),0.0,d);
            if (dot(dist,dist)>sq(0.28)+sq(0.5*bounds.w+0.022)) { continue; }
        }
        float tide = 0.041*sin(2.0*t+shift.y*6.28);
        vec3 base = mix(vec3(0.031,0.591,0.631),vec3(0.613,0.213,0.437),shift.y);
        for (int j = 0; j<27; j++) {
            float idx = float(j);
            float k = hashCell(ivec2(cell+vec2(idx,31.0)));
            float angle = 2.39996*idx+shift.x;
            vec2 axis = vec2(cos(angle),sin(angle));
            float bend = 0.071+0.113*k;
            float len = bounds.w*(1.0-0.47*k);
            vec3 start = center+vec3(axis.x,0.0,axis.y)*0.039;
            for (int l = 1; l<=4; l++) {
                float f = float(l)*0.25;
                vec2 arm = axis*(0.039+bend*f*f)+vec2(tide*f,0.017*sin(angle+t)*f);
                vec3 tip = center+vec3(arm.x,len*(1.0-sq(1.0-f))-0.031*sq(f*f)*k,arm.y);
                vec3 v = tip-start;
                vec3 lateral = v-ray*dot(v,ray);
                float u = sat(-dot(start,lateral)/max(0.0000001,dot(lateral,lateral)));
                vec3 pt = start+u*v;
                float depth = dot(ray,pt);
                float s = f+0.25*(u-1.0);
                float r = 0.0031+0.0183*sq(1.0-s)+0.0027*exp(-sq((s-0.94)*31.7));
                vec3 delta = ray*depth-pt;
                float disk = r*r-dot(delta,delta);
                start = tip;
                if (disk<0.0) { continue; }
                float cover = sqrt(disk);
                depth -= cover;
                if (depth<0.0 || depth>=d) { continue; }
                d = depth;
                vec3 n = (delta-cover*ray)/r;
                float rim = sq(1.0-cover/r);
                float glint = pow(sat(dot(reflect(ray,n),sun())),17.0);
                vec3 stem = mix(base,vec3(0.61,0.72,0.94),s*s);
                float occlusion = 0.19+0.81*smoothstep(0.0,0.43,s);
                float lit = sat(dot(n,normalize(vec3(-0.437,0.761,0.597))));
                float stripe = pow(0.5+0.5*cos(41.9*s+3.14*k-2.0*t),6.0);
                stem = mix(stem,vec3(0.79,0.371,0.691),0.21+0.53*k);
                stem *= (0.29+1.37*lit)*(0.69+0.57*stripe);
                stem += vec3(0.571,0.749,0.817)*sq(n.y)*rim;
                stem += vec3(1.731,0.769,1.393)*exp(-sq(27.0*(s-0.94)))*(0.31+0.69*k);
                c = occlusion*stem*(0.119+0.431*s+0.51*rim+0.193*k)+vec3(0.79,0.93,1.29)*glint*occlusion;
                c += vec3(0.011,0.193,0.191)*sq(1.0-s)*occlusion;
            }
        }
    }
    if (motion>0.0 && motion<1.0 && (ray.y>0.83 || ray.x>0.031 || ray.z<0.03 || d>13.0)) {
        c = mix(bg.rgb,c,motion);
    }
    return vec4(c,d);
}
vec3 tide(vec3 p, vec3 ray, float t, vec2 uv, float depth) {
    vec2 flow = vec2(sin(3.0*t),cos(3.0*t));
    float fine = noise2(p.xz*vec2(8.0,19.1)+flow);
    float motion = radioView();
    float ripple = 0.081;
    if (motion>0.0) { ripple = mix(ripple,0.043,motion); }
    vec3 n = normalize(floorNormal(p.xz,1)+vec3(0.028*(noise2(p.xz*4.13+flow)-0.5),0.0,(fine-0.5)*ripple));
    vec3 bounce = reflect(ray,n);
    bounce.y = max(0.002,bounce.y);
    bounce = normalize(bounce);
    ivec2 grid = ivec2(textureSize(mirrorTex,0));
    vec2 pixel = uv*vec2(grid)-vec2(0.5);
    ivec2 start = ivec2(floor(pixel+vec2(0.5)))-ivec2(1);
    vec4 sum = vec4(0.0);
    for (int j = 0; j<9; j++) {
        ivec2 sampleAt = clamp(start+ivec2(j%3,j/3),ivec2(0),grid-ivec2(1));
        vec4 reflected = texelFetch(mirrorTex,sampleAt,0);
        vec2 dist = pixel-vec2(sampleAt);
        float dz = (reflected.a-depth)/(0.061+0.107*depth);
        float weight = max(0.0,1.0-0.581*dot(dist,dist))/(1.0+dz*dz);
        sum += vec4(reflected.rgb,1.0)*weight*step(0.0001,reflected.a);
    }
    vec3 reflection = sum.rgb/max(0.0001,sum.a);
    if (sum.a<0.071) {
        vec3 fallback = vec3(0.093,0.141,0.209);
        if (motion>0.0) {
            vec3 sky = horizon(p,bounce,t);
            fallback = mix(fallback,sky/(vec3(1.0)+0.89*sky),motion);
        }
        reflection = mix(fallback,reflection,sum.a/0.071);
    }
    float mu = sat(-dot(n,ray));
    vec3 bend = 0.75*ray+n*(0.75*mu-sqrt(0.4375+0.5625*mu*mu));
    float deep = min(1.09,terrain(p,bend,1.09,0));
    vec3 shore = p+bend*deep;
    vec2 q = shore.xz;
    float light = transmission(p);
    float sand = fbm(q*7.9);
    float algae = smoothstep(0.43,0.681,fbm(q*1.83+vec2(0.31*sand)));
    float line = abs(noise2(q*4.3+flow*0.37)-0.5+0.19*(fine-0.5));
    float caustic = 0.18+0.37*sand+exp(-27.0*line);
    vec3 body = vec3(0.018,0.054,0.038)*caustic*light;
    body += vec3(0.0061,0.659,0.741)*sq(algae)*caustic*(0.247+1.49*fine);
    body += vec3(0.21,0.194,0.081)*sq(sand)*exp(-7.0*deep);
    float bloom = exp(-sq(length(p.xz-texelFetch(poseTex,ivec2(0,0),0).xz)*0.691));
    body += vec3(0.003,0.69,0.73)*bloom*sq(sand)*(1.0+caustic);
    float rim = exp(-62.0*abs(p.y-floorAt(p.xz).x));
    vec3 color = mix(body,reflection,0.25+0.591*pow(1.0-mu,3.0));
    color += vec3(0.68,0.84,1.17)*(0.23*rim*fine+exp(-length(bounce-sun())*29.0)*light);
    return color;
}

vec4 draw(vec2 uv) {
    float t = 6.28318530718*fract(time);
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec3 hit = trace(eye,ray,180.0,0.0);
    float landT = terrain(eye,ray,hit.x,0);
    float waterT = terrain(eye,ray,min(hit.x,landT),1);
    float depth = min(min(hit.x,landT),waterT);
    vec3 p = eye+ray*depth;
    vec3 color = vec3(0.0);
    if (waterT<min(hit.x,landT)) {
        color = tide(p,ray,t,uv,depth);
    } else if (landT<hit.x) {
        color = ground(p,ray,t,transmission(p));
    } else if (hit.y>=0.0) {
        color = objectLight(p,ray,hit,t,transmission(p));
    } else {
        color = horizon(eye,ray,t);
    }
    vec4 tuft = anemones(eye,ray,vec4(color,depth),t);
    depth = tuft.a;
    color = tuft.rgb;
    if (hit.y>=0.0 && depth==hit.x && hit.y>=64.0) {
        vec4 core = texelFetch(poseTex,ivec2(0,(int(hit.y)/32)*32),0);
        float falloff = exp(-sq(length((core.xyz-eye)-ray*dot(core.xyz-eye,ray))*1.47));
        color += vec3(0.081,0.321,0.471)*falloff;
    }
    float haze = veil*(1.0-exp(-0.015*min(41.0,depth)));
    color = mix(color,vec3(0.067,0.109,0.171)*exp(-4.1*max(0.0,ray.y)),haze);
    if (depth>66.0 && depth<180.0 && radioView()>0.0) {
        vec3 farSea = mix(horizon(eye,ray,t),vec3(0.067,0.109,0.171),haze);
        color = mix(color,farSea,radioView()*smoothstep(66.0,144.0,depth));
    }
    color = breaker(eye,ray,color,depth,t);
    return vec4(color,depth);
}

void main() { fragColor = draw(v_texCoord); }
