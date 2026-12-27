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
uniform float wind;
uniform float runnel;
uniform sampler2D worldTex;
uniform sampler2D solarTex;
uniform sampler2D frondsTex;
uniform sampler2D bowerTex;
uniform sampler2D visibilityTex;
uniform sampler2D creekTex;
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

float rainView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.791*(travel-0.5),0.839+0.37*(altitude-0.5),1.37*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    float bend = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    float z = clamp(eye.z,-2.1,11.6);
    float center = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    float rise = smoothstep(0.38,2.18,abs(eye.x-center));
    float outer = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    float floorY = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.89),-(0.099+0.033*(altitude-0.5)));
    vec2 xz = turn(vec2(film.x,yz.y),0.12*(travel-0.5)-0.036);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

vec3 sun() { return normalize(vec3(0.613,0.554,1.0)); }

float canopySample(vec3 p, bool expanded) {
    vec2 at = (p.xy-p.z*sun().xy/sun().z)/0.045333333+vec2(287.5,220.0);
    if (expanded) { at = (p.xy-p.z*sun().xy/sun().z)/0.094+vec2(191.5,115.5); }
    vec2 pos = clamp(at,vec2(0.0),vec2(382.999,286.999));
    ivec2 i = ivec2(floor(pos));
    vec2 f = fract(pos);
    vec4 cella = texelFetch(solarTex,i,0);
    vec2 a = cella.xy;
    if (expanded) { a = cella.zw; }
    vec4 cellb = texelFetch(solarTex,i+ivec2(1,0),0);
    vec2 b = cellb.xy;
    if (expanded) { b = cellb.zw; }
    vec4 cellc = texelFetch(solarTex,i+ivec2(0,1),0);
    vec2 c = cellc.xy;
    if (expanded) { c = cellc.zw; }
    vec4 celld = texelFetch(solarTex,i+ivec2(1,1),0);
    vec2 d = celld.xy;
    if (expanded) { d = celld.zw; }
    vec4 lit = vec4(a.y,b.y,c.y,d.y)*smoothstep(vec4(-0.04),vec4(0.11),vec4(p.z+0.083)-vec4(a.x,b.x,c.x,d.x));
    float sunlit = mix(mix(lit.x,lit.y,f.x),mix(lit.z,lit.w,f.x),f.y);
    return mix(sunlit,0.22,smoothstep(0.0,16.0,length(pos-at)));
}

float shaft(vec3 p) {
    float motion = rainView();
    if (motion<=0.0) { return canopySample(p,false); }
    if (motion>=1.0) { return canopySample(p,true); }
    return mix(canopySample(p,false),canopySample(p,true),motion);
}

// Solve the rib curvature in the local frond frame. Invert the oblique
// leaflet pitch so the mask and venation track the very same pinna.
vec4 pinnae(vec2 pos, float kind, float width, float t) {
    float s = pos.x;
    float id = fract(kind);
    float rise = (0.17+0.093*id)*sin(s*3.14159);
    if (kind > 1.0) { rise = 0.054*sin(4.71*s); }
    if (kind > 2.0) {
        rise = 0.017*sin(s*19.0+id*10.0+2.0*t);
        if (s<0.17) { rise *= mix(1.0,smoothstep(0.0,0.17,s),rainView()); }
    }
    float y = pos.y-rise;
    float side = 2.0*step(0.0,y)-1.0;
    float across = abs(y);
    float aa = clamp(width,0.00035,0.009);
    float midrib = 1.0-smoothstep(0.0011,0.0026+aa,across*(0.56+0.81*s));
    if (kind>3.0) {
        float petiole = 1.0-smoothstep(0.009,0.011+aa,abs(pos.y));
        float reach = sat((s-0.27)/0.73);
        float halfLeaf = 0.143*pow(max(0.0,sin(3.14159*reach)),0.67)*(1.37-0.74*reach);
        float warp = pos.y-0.037*sin(3.14159*reach);
        float edge = abs(warp)-halfLeaf;
        float lamina = (1.0-smoothstep(-aa,aa,edge))*smoothstep(0.0,0.07,reach);
        float rib = exp(-131.0*abs(warp))+0.29*pow(0.5+0.5*sin(59.0*(reach-abs(warp))),7.0);
        float stem = petiole*(1.0-smoothstep(0.27,0.43,s));
        return vec4(max(stem,lamina),warp*2.3,id,rib);
    }
    float count = 27.0+floor(id*23.0);
    float span = 0.113*pow(max(0.001,sin(3.14159*s)),0.57)*(1.09-0.56*s);
    float k = 0.48;
    if (kind > 1.0) { count = 11.0+floor(id*11.0); span *= 0.73; k = 0.71; }
    if (kind > 2.0) { count = 47.0; span = 0.079*(1.1-s); k = 1.04; }
    if (across > span*1.25+aa && midrib <= 0.0) { return vec4(0.0); }
    float u = (s-k*across-0.93*sq(across))*count+0.21*side+0.053*sin(s*94.0+id*47.0);
    float seed = hashCell(ivec2(vec2(floor(u),floor(kind*317.0)+side)));
    float reach = across/max(0.001,span*(0.68+0.41*seed));
    float rib = fract(u)-0.5;
    float halfWidth = (0.271+0.088*seed)*sqrt(sat(4.0*reach*(1.0-reach)));
    if (kind > 1.0 && kind < 2.0) { halfWidth *= 1.01; }
    float fall = 1.0-smoothstep(0.71,1.02,reach);
    float cut = max((abs(rib)-halfWidth)/count,(reach-1.0)*span);
    float blade = (1.0-smoothstep(-aa,aa,cut))*step(0.046,s)*fall;
    float vein = exp(-32.0*abs(rib))+0.44*sq(sin(46.0*reach+8.1*abs(rib)));
    float coverage = max(midrib,blade)*smoothstep(0.0,0.066,1.0-s);
    return vec4(coverage,rib*side,seed,vein+midrib);
}

uint candidates(vec3 ray) {
    if (ray.z <= 0.001) { return 4294967295u; }
    vec2 coord = (ray.xy/ray.z)/vec2(0.04,0.05)+vec2(64.0,32.0);
    if (coord.x < 0.0 || coord.y < 0.0 || coord.x >= 128.0 || coord.y >= 64.0) {
        return 4294967295u;
    }
    vec2 pair = texelFetch(visibilityTex,ivec2(coord),0).zw;
    return uint(pair.x) | (uint(pair.y) << 16u);
}
// Reject bank samples and avoid bleeding the far current over the near one.
vec3 receiver(vec2 uv, float depth) {
    ivec2 size = ivec2(textureSize(creekTex,0));
    vec2 center = uv*vec2(size)-vec2(0.5);
    vec2 f = fract(center);
    vec3 color = vec3(0.0);
    float total = 0.0;
    for (int i = 0; i<4; i++) {
        ivec2 cell = ivec2(i%2,i/2);
        ivec2 p = clamp(ivec2(floor(center))+cell,ivec2(0),size-ivec2(1));
        vec4 s = texelFetch(creekTex,p,0);
        if (s.w<=0.0) { continue; }
        vec2 d = abs(f-vec2(cell));
        float z = (s.w-depth)/(0.032+0.017*depth);
        float weight = (1.0-d.x)*(1.0-d.y)/(1.0+z*z);
        color += s.xyz*weight;
        total += weight;
    }
    return (color+vec3(0.048,0.072,0.049)*0.0007)/(total+0.0007);
}

vec4 draw(vec2 uv) {
    ivec2 px = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 hit = texelFetch(worldTex,px,0);
    if (hit.w<0.0) { hit = vec4(hit.rgb+receiver(uv,-hit.w),-hit.w); }
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float t = 6.28318530718*fract(time);
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.0000001));
    float motion = rainView();
    uint mask = candidates(ray);
    uint groups = mask;
    uint extra = 0u;
    int groupOffset = 0;
    float clipNear = 0.16;
    float pixelWidth = 0.49;
    if (motion>0.0) {
        vec2 film = ray.xy/max(abs(ray.xy)+vec2(abs(ray.z)),vec2(0.0000001));
        ivec2 cell = clamp(ivec2(floor(vec2(32.0)+32.0*film)),ivec2(0),ivec2(63));
        if (ray.z<0.0) { cell.x += 64; }
        vec4 bits = texelFetch(visibilityTex,cell+ivec2(0,640),0);
        groups = uint(bits.x) | (uint(bits.y)<<16u);
        extra = uint(bits.z) | (uint(bits.w)<<16u);
        clipNear = mix(clipNear,0.005,motion);
        pixelWidth *= rigFov();
    }
    for (int stepId = 0; stepId<64; stepId++) {
        if (groups==0u) {
            if (extra==0u) { break; }
            groups = extra;
            extra = 0u;
            groupOffset = 32;
        }
        int g = groupOffset+int(floatBitsToUint(float(groups & (~groups+1u)))>>23u)-127;
        groups = groups & (groups-1u);
        vec4 lo = texelFetch(bowerTex,ivec2(0,g),0);
        vec4 hi = texelFetch(bowerTex,ivec2(1,g),0);
        vec3 a = (lo.xyz-eye)*inv;
        vec3 b = (hi.xyz-eye)*inv;
        vec3 nearD = min(a,b);
        vec3 farD = max(a,b);
        float start = max(0.0,max(nearD.x,max(nearD.y,nearD.z)));
        if (start >= hit.a || start > min(farD.x,min(farD.y,farD.z))) { continue; }
        uint activeSet = 511u;
        if (motion<=0.0 && mask!=4294967295u) {
            vec2 tile = (ray.xy/ray.z)/vec2(0.04,0.05)+vec2(64.0,32.0);
            int row = 64*(6+g/8);
            vec4 words = texelFetch(visibilityTex,ivec2(tile)+ivec2(0,row),0);
            activeSet = (uint(words[(g/2)%4]) >> uint(9*(g%2))) & 511u;
        }
        for (int bit = 0; bit<9; bit++) {
            if (activeSet==0u) { break; }
            int i = int(lo.w)+int(floatBitsToUint(float(activeSet & (~activeSet+1u)))>>23u)-127;
            activeSet = activeSet & (activeSet-1u);
            vec4 root = texelFetch(frondsTex,ivec2(0,i),0);
            vec3 normal = texelFetch(frondsTex,ivec2(3,i),0).xyz;
            vec4 spine = texelFetch(frondsTex,ivec2(1,i),0);
            vec4 across = texelFetch(frondsTex,ivec2(2,i),0);
            float scale = 2.0*spine.w;
            vec3 along = spine.xyz;
            // Exact intersection with a drooping parabolic ribbon.
            // Anchor both ends and tilt the normal with its tangent.
            vec3 offset = (eye-root.xyz)/scale;
            float arch = 0.119*sin(17.03*root.w+0.41*wind*sin(t*3.0+float(g)));
            float z = dot(ray,normal);
            float b0 = dot(ray,along);
            float x0 = dot(offset,along);
            float qa = 4.0*arch*b0*b0;
            float qb = z+8.0*arch*x0*b0;
            float qc = dot(offset,normal)-arch*(1.0-4.0*x0*x0);
            float disc = qb*qb-4.0*qa*qc;
            if (disc<0.0) { continue; }
            float rootQ = -0.5*(qb+(2.0*step(0.0,qb)-1.0)*sqrt(disc));
            for (int side = 0; side<2; side++) {
                float depth = 0.0;
                if (side==0) {
                    if (abs(rootQ)<0.0000001) { continue; }
                    depth = scale*qc/rootQ;
                } else {
                    if (abs(qa)<0.0000001) { continue; }
                    depth = scale*rootQ/qa;
                }
                if (depth<=clipNear || depth>=hit.a) { continue; }
                vec3 point = eye+ray*depth;
                vec3 rel = point-root.xyz;
                vec2 pos = vec2(dot(rel,spine.xyz),dot(rel,across.xyz))/scale+vec2(0.5,0.0);
                if (pos.x < 0.0 || pos.x > 1.0 || abs(pos.y) > 0.39) { continue; }
                vec4 leaf = pinnae(pos,root.w,pixelWidth*depth/(min(resolution.y,resolution.x*1.24)*scale),t);
                if (g>=32) { leaf.x *= motion; }
                if (leaf.x < 0.028) { continue; }
                vec3 n = normalize(normal+across.xyz*leaf.y*1.17+spine.xyz*(pos.x-0.5)*(8.0*arch));
                float lit = shaft(point);
                float glint = abs(dot(n,sun()));
                float spec = pow(max(0.0,dot(reflect(ray,n),sun())),28.0);
                float base = 0.15+0.61*leaf.z+0.18*leaf.w;
                vec3 blade = mix(vec3(0.014,0.042,0.006),vec3(0.121,0.314,0.036),sq(base));
                float opening = smoothstep(0.0,0.72,pos.x);
                float mottling = noise2(pos*vec2(187.0,91.0)+vec2(root.w*31.0));
                vec3 green = blade*(0.26+0.57*glint)*(0.43+0.57*opening);
                green += vec3(0.963,0.879,0.043)*lit*glint*base*opening;
                green += vec3(0.43,0.61,0.69)*spec*(0.36+1.12*lit);
                green *= 0.54+0.64*mottling+0.23*leaf.w;
                if (root.w>3.0) {
                    green *= vec3(0.49,0.83,1.14);
                    green += vec3(0.041,0.123,0.017)*(0.49+leaf.w+0.39*mottling);
                } else if (root.w>2.0) {
                    green *= vec3(0.63,0.59,0.19);
                }
                hit = vec4(mix(hit.rgb,green,leaf.x),mix(hit.a,depth,smoothstep(0.0,0.77,leaf.x)));
            }
        }
    }
    return hit;
}

void main() { fragColor = draw(v_texCoord); }
