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
uniform float spread;
uniform float wind;
uniform float veil;
uniform float resin;
uniform float sunset;
uniform float focus;
uniform float motes;
uniform sampler2D worldTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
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

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

vec3 groveSite(float tree) {
    if (tree==0.0) { return vec3(-2.86,7.53,1.0); }
    if (tree==1.0) { return vec3(2.76,15.51,0.77); }
    if (tree==2.0) { return vec3(-5.16,18.2,0.73); }
    if (tree<9.0) {
        float rnd = hashCell(ivec2(vec2(tree,55.0)));
        return vec3(-12.7+2.74*(tree-3.0)+0.53*rnd,12.61+1.91*(tree-3.0)+1.9*rnd,0.31+0.28*rnd);
    }
    if (tree==9.0) { return vec3(-9.71,0.93,0.86); }
    if (tree==10.0) { return vec3(-4.62,-7.81,0.80); }
    if (tree==11.0) { return vec3(1.03,-10.38,0.71); }
    if (tree==12.0) { return vec3(-13.92,7.09,0.47); }
    if (tree==13.0) { return vec3(-13.45,-4.85,0.55); }
    if (tree==14.0) { return vec3(-10.5,-11.82,0.42); }
    if (tree==15.0) { return vec3(-7.29,-12.28,0.42); }
    if (tree==16.0) { return vec3(-13.69,-0.71,0.37); }
    return vec3(1.6,-4.32,0.46);
}

vec3 authoredEye() {
    float t = 6.28318531*fract(time);
    return vec3(0.11+1.28*(travel-0.5),1.81+0.71*(altitude-0.5)+0.057*sin(3.0*t),-0.33+1.72*(approach-0.5)+0.27*sin(2.0*t));
}
vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 pos = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),7.0);
    // Keep a low travelling lens clear of the high bedding plane.
    float floorY = 1.13-0.057*pos.x;
    // Raise a crossing over the umbrella of branches. Read the same
    // sites used for the wood, including the smaller hillside trees.
    if (pos.x<8.0 && pos.x> -21.0 && pos.z<30.0 && pos.z> -19.0) {
        for (int i = 0; i<18; i++) {
            vec3 site = groveSite(float(i));
            float r = length(pos.xz-site.xy)/site.z;
            float crown = 1.0-smoothstep(4.66,6.37,r);
            float canopy = 0.47-0.057*site.x+site.z*4.99;
            floorY = max(floorY,mix(1.13-0.057*pos.x,canopy,crown));
        }
    }
    float above = pos.y-floorY;
    if (above<0.23) { pos.y = floorY+0.23*exp((above-0.23)/0.23); }
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.32);
    if (rigChanged()) { film *= rigFov(); }
    vec2 yz = turn(vec2(film.y,0.896),-0.047+0.03*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.117*(travel-0.5)+0.034);
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Follow individual grains through the sun shafts. Moving the lattice
// with the gust keeps the same grain in view through the whole loop.
vec3 pollen(vec3 eye, vec3 ray, float depth, float t) {
    vec3 flow = vec3(1.56*sin(2.0*t),0.81*cos(t),0.58*cos(t+0.41));
    vec3 pos = (eye-flow)/0.97;
    vec3 cell = floor(pos);
    vec3 axis = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 stride = vec3(0.97)/max(abs(ray),vec3(0.000001));
    vec3 nextT = (vec3(0.5)+axis*(vec3(0.5)-fract(pos)))*stride;
    float energy = 0.0;
    float span = min(16.0,depth);
    for (int j = 0; j<32; j++) {
        vec2 key = cell.xy+cell.z*vec2(113.0,223.0);
        float id = hashCell(ivec2(key));
        vec3 seed = vec3(id,hashCell(ivec2(key+vec2(3.0,27.0))),hashCell(ivec2(key+vec2(47.0,52.0))));
        vec3 center = cell+vec3(0.5)+0.53*(seed-vec3(0.5));
        center -= vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*31.0))*0.078;
        vec3 delta = center-pos;
        float along = dot(delta,ray);
        float dist = along*0.97;
        if (dist>0.25 && dist<span) {
            float r = length(delta-along*ray);
            if (r<0.148) {
                float blur = 0.0024*abs(dist-6.0*focus-1.2);
                float rad = (0.0019+0.0031*id+0.44*blur+dist*0.00074)/0.97;
                float a = sq(r/rad);
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,span-dist);
                energy += (exp(-a)+0.058*exp(-0.14*a))*(1.0-smoothstep(0.092,0.148,r))*fade*shine/(1.0+blur*82.0);
            }
        }
        float hop = min(nextT.x,min(nextT.y,nextT.z));
        if (hop>=span) { break; }
        vec3 advance = step(nextT,vec3(hop));
        cell += advance*axis;
        nextT += advance*stride;
    }
    return vec3(3.11,1.51,0.39)*energy;
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.56*sin(t*2.0+z),0.81*cos(t+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.53;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0019+0.0031*id+0.44*blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(3.11,1.51,0.39)*(exp(-r)+0.058*exp(-0.14*r))*(1.0-smoothstep(0.092,0.148,length(delta)))*fade*shine/(1.0+blur*82.0);
    }
    float amount = 0.0;
    if (rigChanged()) {
        float yaw = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        amount = smoothstep(0.0,0.48,max(yaw,length(eye-authoredEye())));
        light = mix(light,pollen(eye,ray,depth,t),amount);
    }
    light *= 0.19;
    // A backlit seed has fine vanes around a dark moving husk.
    for (int i = 0; i<12; i++) {
        if (i>=4 && amount<=0.0) { break; }
        float k = float(i);
        float z = 3.76+k*0.927+0.471*cos(t+k);
        float a = k*3.11;
        vec2 stem = vec2(2.41+0.55*k+1.64*sin(t+a),1.74+0.44*cos(t*2.0+a));
        if (i>=4) {
            vec2 offset = turn(vec2(stem.x-4.96,z-3.12),1.51+0.581*(k-4.0));
            stem.x = offset.x;
            z = offset.y;
        }
        float d = (z-eye.z)/rigDivide(ray.z);
        vec2 q = eye.xy+ray.xy*d-stem;
        if (amount>0.0) {
            vec3 diff = vec3(stem,z)-eye;
            float range = dot(diff,ray);
            vec3 residual = ray*range-diff;
            vec3 axis = vec3(0.0,1.0,0.0);
            if (abs(ray.y)>0.97) { axis = vec3(0.0,0.0,-1.0); }
            vec3 across = normalize(cross(axis,ray));
            vec2 seen = vec2(dot(residual,across),dot(residual,cross(ray,across)));
            q = mix(q,seen,amount);
            d = mix(d,range,amount);
        }
        if (d < 0.21 || d > depth) { continue; }
        if (length(q) > 0.18) { continue; }
        q = turn(q,0.44*sin(t*3.0+a)+0.19*k);
        float radius = length(q);
        float blur = 0.001*abs(d-4.7*focus-1.41);
        float width = 0.0011+0.00057*d+blur;
        vec2 radial = q/max(0.0001,radius);
        float feather = noise2(7.14*radial+vec2(k*11.0));
        float halo = exp(-403.0*sq(radius))*smoothstep(-0.021,0.061,q.y);
        float silk = halo*(0.051+0.76*smoothstep(0.48,0.88,feather));
        float glint = exp(-sq(radius/width));
        float fiber = exp(-sq((q.x-0.091*q.y)/width))*smoothstep(-0.12,-0.061,q.y)*smoothstep(0.0,0.021,-q.y);
        float presence = 1.0;
        if (i>=4) { presence = amount; }
        light += presence*vec3(4.31,2.04,0.83)*(silk+glint+0.16*fiber)*smoothstep(0.0,0.39,depth-d);
    }
    return light*motes;
}


// Opposing depth slopes cancel on a flat slope and accumulate in
// fissures, at fork joints and beneath overhanging roots.
float obscurance(vec2 uv, float depth) {
    if (depth > 36.0) { return 1.0; }
    float sum = 0.0;
    ivec2 size = ivec2(textureSize(worldTex,0));
    ivec2 center = ivec2(uv*vec2(size));
    float r = clamp(0.118*min(resolution.x*1.32,resolution.y)/max(0.21,depth),2.0,22.0);
    vec2 spoke = vec2(0.942,0.335);
    for (int j = 0; j<8; j++) {
        float pixels = 1.0+r*(0.089+0.11*float(j));
        vec2 span = floor(spoke*pixels+vec2(0.5));
        ivec2 shift = ivec2(span);
        float a = texelFetch(worldTex,clamp(center-shift,ivec2(0),size-ivec2(1)),0).a;
        float b = texelFetch(worldTex,clamp(center+shift,ivec2(0),size-ivec2(1)),0).a;
        vec2 delta = vec2(depth)-vec2(a,b);
        float len = depth*length(span)/min(resolution.x*1.32,resolution.y);
        vec2 slope = delta*inversesqrt(delta*delta+vec2(1.31*len*len+0.000003));
        vec2 weight = vec2(1.0)-smoothstep(vec2(0.097),vec2(0.49),abs(delta));
        float factor = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.12);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb*obscurance(uv,sampleColor.a)+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
