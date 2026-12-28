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
uniform float arc;
uniform float drift;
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

float snowView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float phase = 6.28318530718*fract(time);
    return vec3(1.91*(travel-0.5),1.41+0.46*altitude-0.33*approach,4.2*(approach-0.5));

}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.1);
    eye = clamp(eye,vec3(-11.0,0.7,-17.0),vec3(11.0,26.0,26.0));
    // Follow the inside curve to the open edge, then clear the roof.
    float height = 3.73+0.991*arc;
    float ascent = smoothstep(height-1.49,height-0.27,eye.y);
    float sideRoom = sqrt(max(0.0,(height-0.711)*(height-0.711)-(eye.y-0.531)*(eye.y-0.531)));
    float leftWall = 4.61-0.049*eye.z-8.23*sideRoom/height;
    float apron = smoothstep(-16.91,-14.13,eye.z)*(1.0-smoothstep(13.51,20.97,eye.z));
    float roof = 1.0-smoothstep(9.77,15.91,eye.y);
    float edge = mix(leftWall,10.13,ascent);
    eye.x = mix(eye.x,max(eye.x,edge),apron*roof);
    eye.y = max(eye.y,0.53+0.281*smoothstep(1.4,6.0,abs(eye.x)));
    return eye;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.032*cos(2.0*phase));
    vec2 yz = turn(vec2(film.y,0.83),-(0.19-0.15*approach));
    vec2 xz = turn(vec2(film.x,yz.y),-(0.14*(0.5-travel)));
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 9; k++) {
        float layer = float(k);
        float z = 1.491+2.637*layer;
        float d = (z-eye.z)/max(0.051,ray.z);
        if (d <= 0.19 || d>=depth) { continue; }
        vec2 p = eye.xy+d*ray.xy;
        float span = 0.397+0.011*z;
        float angle = 0.423+0.113*sin(1.37*z+2.0*t);
        vec2 pos = turn(p,-0.423)/span;
        float period = 9.0+floor(3.411*fract(layer*0.641));
        vec2 flow = pos+vec2(-period*fract(time),37.17*layer-0.437*drift*cos(t+z));
        vec2 cell = floor(flow);
        cell.x -= period*floor(cell.x/period);
        float id = hashCell(ivec2(cell));
        vec2 delta = fract(flow)-vec2(0.5)-(vec2(id,hashCell(ivec2(cell+vec2(7.0,31.0))))-vec2(0.5))*0.479;
        delta.y += 0.091*sin(t*3.0+id*21.7);
        delta = turn(delta,0.423-angle);
        float blur = min(0.027,0.00073*abs(d-6.0*focus-1.2)/span);
        float width = blur+(0.00181+0.00231*id+0.000281*d)/span;
        float tail = (0.083+0.147*drift)*(0.37+0.63*id);
        float r = sq(delta.x/(tail+blur))+sq(delta.y/width);
        float spot = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.193,1.371,d)*smoothstep(0.0,0.431,depth-d);
        float lightCone = exp(-4.911*length(ray-normalize(vec3(0.771,0.281,1.0))));
        vec3 tint = vec3(1.311,1.671,1.911)+vec3(2.731,1.37,0.47)*lightCone;
        float falloff = (1.0-smoothstep(0.159,0.237,abs(delta.x)))*(1.0-smoothstep(0.109,0.137,abs(delta.y)));
        light += tint*exp(-r)*fade*falloff*(0.21+0.791*smoothstep(4.91,13.17,depth))*(0.051+0.631*spot)/(1.0+blur*41.0);
    }
    return light*motes;
}

// Trace wind-aligned cells in world space so a streak seen from its
// end becomes a point, including when looking straight into the gust.
vec3 spindrift(vec3 eye, vec3 ray, float depth, float t) {
    float movement = snowView();
    if (movement<=0.0) { return scatter(eye,ray,depth,t); }
    vec3 light = vec3(0.0);
    vec3 air = vec3(0.21*cos(t),0.19*sin(2.0*t),0.27*cos(t+0.3))*drift;
    vec3 start = (eye-air)/0.837-vec3(7.0,0.0,3.0)*fract(time);
    vec3 axis = normalize(vec3(0.91,0.141*sin(2.0*t),0.393));
    vec3 along = axis-dot(axis,ray)*ray;
    float span = length(along);
    along /= max(0.00001,span);
    vec3 cell = floor(start);
    vec3 positive = step(vec3(0.0),ray);
    vec3 direction = 2.0*positive-vec3(1.0);
    vec3 period = vec3(0.837)/max(abs(ray),vec3(0.000001));
    vec3 edge = (cell+positive-start)*direction*period;
    float bound = min(depth,20.0);
    float lightCone = exp(-4.911*length(ray-normalize(vec3(0.771,0.281,1.0))));
    vec3 tint = vec3(1.311,1.671,1.911)+vec3(2.731,1.37,0.47)*lightCone;
    for (int k = 0; k < 46; k++) {
        vec2 key = vec2(cell.x*3.0-7.0*cell.z,cell.y);
        float id = hashCell(ivec2(key));
        vec3 seed = vec3(id,hashCell(ivec2(key+vec2(13.0,41.0))),hashCell(ivec2(key+vec2(71.0,19.0))));
        vec3 rel = (cell+vec3(0.22)+0.56*seed-start)*0.837;
        rel.y += 0.051*sin(3.0*t+id*21.7);
        float d = dot(rel,ray);
        if (d>0.19 && d<bound) {
            vec3 delta = rel-ray*d;
            float x = dot(delta,along);
            vec3 side = delta-along*x;
            float blur = 0.00073*abs(d-6.0*focus-1.2);
            float width = blur+0.00181+0.00231*id+0.000281*d;
            float tail = (0.041+0.074*drift)*(0.37+0.63*id);
            float r = sq(x/(span*tail+width))+dot(side,side)/sq(width);
            if (r<12.0) {
                float spot = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.193,1.371,d)*smoothstep(0.0,0.431,depth-d);
                fade *= (1.0-smoothstep(16.0,20.0,d))*(1.0-smoothstep(0.087,0.123,length(delta)));
                light += tint*exp(-r)*fade*(0.21+0.791*smoothstep(4.91,13.17,depth))*(0.051+0.631*spot)/(1.0+blur*81.0);
            }
        }
        if (min(edge.x,min(edge.y,edge.z))>=bound) { break; }
        if (edge.x<=min(edge.y,edge.z)) {
            cell.x += direction.x;
            edge.x += period.x;
        } else if (edge.y<=edge.z) {
            cell.y += direction.y;
            edge.y += period.y;
        } else {
            cell.z += direction.z;
            edge.z += period.z;
        }
    }
    light *= motes;
    if (movement>=1.0) { return light; }
    return mix(scatter(eye,ray,depth,t),light,movement);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+spindrift(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.026;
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
