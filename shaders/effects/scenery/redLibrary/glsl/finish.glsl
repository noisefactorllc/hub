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
uniform float orbit;
uniform float polish;
uniform float lamps;
uniform float veil;
uniform float motes;
uniform float focus;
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

vec3 camera() {
    return vec3(0.29+0.179*(travel-0.5),0.121+0.32*(altitude-0.5),-5.747+0.099*(approach-0.5));
}
vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.31);
    film = turn(film,0.041*(travel-0.5));
    vec2 yz = turn(vec2(film.y,0.811),0.527-0.046*(altitude-0.5));
    vec2 xz = turn(vec2(film.x,yz.y),0.139*(travel-0.5)+0.037);
    return normalize(vec3(xz.x,yz.x,xz.y));
}

mat3 bookView(vec2 uv) {
    vec3 eye = camera();
    vec3 rd = viewRay(uv);
    float entry = 0.0;
    if (rigChanged()) {
        // Pitch and roll belong to the film. Orbit and truck use a level frame.
        float yaw = 0.139*(travel-0.5)+0.037;
        vec3 r = vec3(cos(yaw),0.0,sin(yaw));
        vec3 up = vec3(0.0,1.0,0.0);
        vec3 f = cross(r,up);
        rd = rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),r,up,f);
        eye = rigOrigin(eye,r,up,f,3.24);
        // Cut away the near gallery for views from beyond the bookcases.
        float c = dot(eye.xz,eye.xz)-8.3*8.3;
        if (c>0.0) {
            float a = dot(rd.xz,rd.xz);
            float b = dot(rd.xz,eye.xz);
            float det = b*b-a*c;
            if (b>=0.0 || det<=0.0 || a<0.0000001) {
                entry = -1.0;
            } else {
                entry = c/(sqrt(det)-b);
                eye += entry*rd;
            }
        }
    }
    return mat3(eye,rd,vec3(entry,0.0,0.0));
}


// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float dz = max(0.05,ray.z);
    if (rigChanged()) {
        if (abs(ray.z)<0.00001) { return light; }
        dz = ray.z;
    }
    for (int k = 0; k < 7; k++) {
        float z = float(k)*1.85-4.72;
        float dist = (z-eye.z)/dz;
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        vec2 shaft = vec2(p.x+0.43*p.y+3.59,z+1.46+0.097*p.y);
        float ambient = 0.129+1.43*exp(-0.42*dot(shaft,shaft));
        float span = 0.39+0.011*z;
        vec2 flow = (p-(vec2(0.19*sin(2.0*t+z),0.127*cos(t+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.00147*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(3.1,1.45,0.41)*ambient*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    // Compress fireflies in the lens footprint before they reach the film curve.
    vec3 radiance = sampleColor.rgb;
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    vec3 sumLight = vec3(0.0);
    vec3 low = vec3(8.0);
    vec3 high = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        ivec2 delta = ivec2(1,0);
        if (i == 1) { delta = ivec2(0,1); }
        if (i == 2) { delta = ivec2(-1,0); }
        if (i == 3) { delta = ivec2(0,-1); }
        vec3 c = texelFetch(worldTex,clamp(pixel+delta,ivec2(0),hi),0).rgb;
        sumLight += c;
        low = min(low,c);
        high = max(high,c);
    }
    vec3 envelope = clamp(radiance,low,high);
    float fade = smoothstep(1.5,12.0,sampleColor.a);
    radiance = mix(radiance,envelope,0.21+0.29*fade);
    radiance = mix(radiance,0.25*sumLight,0.19+0.21*fade);
    mat3 shot = bookView(uv);
    radiance += scatter(shot[0],shot[1],sampleColor.a-abs(shot[2].x),6.28318530718*fract(time));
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
