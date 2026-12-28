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
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
uniform sampler2D worldTex;
uniform sampler2D rootTex;
uniform sampler2D binsTex;
uniform sampler2D seedTex;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float sweep() { return 6.28318530718*fract(time); }
float bell(float d) { return exp(-d*d); }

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

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

float podView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 viewRay(vec2 uv) {
    float t = sweep();
    float tall = 1.0-smoothstep(0.731,1.491,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.23*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.017*sin(t));
    vec2 yz = turn(vec2(p.y,1.03-0.291*tall),-0.011-0.057*sin(t*2.0)-0.109*tall);
    vec2 xz = turn(vec2(p.x,yz.y),0.071*cos(t+1.1)+0.041*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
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

// Distance to a tapered strand in the plane normal to the view ray.
// Soft coverage preserves narrow wires and the current moving along them.
vec3 arcLight(vec3 ray, vec4 scene) {
    float away = podView();
    vec2 q = ray.xy/(abs(ray.xy)+vec2(max(0.00001,abs(ray.z))));
    ivec2 tile = clamp(ivec2(floor((q+vec2(1.0))*vec2(28.0,23.0))),ivec2(0),ivec2(55,45));
    if (ray.z<0.0) { tile.y += 46; }
    float t = sweep();
    float px = 1.0/min(resolution.y,resolution.x);
    if (rigChanged()) { px *= rigFov(); }
    float depth = scene.a;
    vec3 c = scene.rgb;
    vec3 halo = vec3(0.0);
    for (int i = 0; i<32; i++) {
        if (away<=0.0 && i>=16) { break; }
        vec4 words = texelFetch(binsTex,tile+ivec2(56*i,0),0);
        if (dot(words,vec4(1.0))<0.5) { continue; }
        int seedId = i%8+80*(i/16);
        vec4 prop = texelFetch(seedTex,ivec2(seedId,1),0);
        if (prop.x<0.001) { continue; }
        for (int lane = 0; lane<4; lane++) {
            uint bits = uint(words[lane]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int k = lane*20+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 a = texelFetch(rootTex,ivec2(k,2*i),0);
                vec4 b = texelFetch(rootTex,ivec2(k,2*i+1),0);
                vec3 v = b.xyz-a.xyz;
                vec3 tangent = v-dot(v,ray)*ray;
                float raw = -dot(a.xyz,tangent)/max(0.0000001,dot(tangent,tangent));
                float h = sat(raw);
                // Clip the segment itself before computing its nearest
                // point. A segment can straddle the eye or a dune crest.
                float nearD = mix(0.05,0.001,away);
                if (away>0.0) {
                    float za = dot(ray,a.xyz);
                    float zb = dot(ray,b.xyz);
                    float farD = scene.a+max(a.w,b.w);
                    if (max(za,zb)<nearD || min(za,zb)>farD) { continue; }
                    if (abs(zb-za)>0.0000001) {
                        float lo = (nearD-za)/(zb-za);
                        float hi = (farD-za)/(zb-za);
                        h = clamp(h,sat(min(lo,hi)),sat(max(lo,hi)));
                    }
                }
                vec4 p = mix(a,b,h);
                float z = dot(ray,p.xyz);
                if (z<nearD || z>scene.a+p.w) { continue; }
                float delta = length(p.xyz-ray*z);
                float width = max(0.0001,px*z);
                float dist = max(0.0,delta-p.w);
                if (dist>0.019+0.009*z) { continue; }
                float cover = sat(0.5+(p.w-delta)/width)*sat(2.0*p.w/width);
                float u = (float(k%12)+h)/12.0;
                float fog = exp(-0.049*max(0.0,z-4.0));
                float id = float(k/12)*7.31+float(i%16)*3.79+prop.w;
                float pulse = fract(id+3.0*fract(time));
                float gate = smoothstep(0.0,0.061,pulse)*(1.0-smoothstep(0.937,1.0,pulse));
                float fire = 12.0*pulse-float(k%12);
                float spark = 0.0;
                if (fire>=0.0 && fire<1.0) {
                    vec3 pos = mix(a.xyz,b.xyz,fire);
                    float sep = length(pos-ray*dot(pos,ray));
                    float w = 0.0031+0.0013*z;
                    spark = gate*(bell(sep/w)+0.071*bell(sep/(2.917*w)));
                    if (away>0.0) {
                        float sparkT = dot(pos,ray);
                        float vis = smoothstep(0.0,0.061,sparkT)*smoothstep(-w,w,scene.a-sparkT);
                        spark *= mix(1.0,vis,away);
                    }
                }
                float hot = 0.61+0.39*cos(id+u*3.71-t*3.0);
                vec3 red = vec3(2.711,0.053,0.009)*fog*prop.x*charge;
                float heat = (0.007+0.073*sq(hot)+spark*5.37)*hot;
                vec3 wire = vec3(0.043,0.027,0.057)*fog+red*heat;
                if (k>=72) {
                    heat = 0.0;
                    spark = 0.0;
                    float crossProfile = dot(a.xyz-ray*dot(a.xyz,ray),cross(ray,v/max(0.00001,length(v))))/max(p.w,0.0001);
                    wire = vec3(0.067,0.051,0.097)+vec3(0.87,0.57,1.11)*bell((crossProfile-0.53)*4.31);
                    if (raw<0.0 && k>72) { cover *= 1.0-smoothstep(0.0,p.w,abs(raw)*length(tangent)); }
                    if (raw>1.0 && k<79) { cover *= 1.0-smoothstep(0.0,p.w,abs(raw-1.0)*length(tangent)); }
                }
                if (z<depth && cover>0.0) {
                    c = mix(c,wire,cover*prop.x);
                    if (cover>0.61) { depth=z; }
                }
                float radius = 0.0031+0.0013*z;
                halo += red*(heat*0.491*bell(dist/radius)+2.17*spark);
            }
        }
    }
    return c+halo;
}

vec4 draw(vec2 uv) {
    vec4 scene = texelFetch(worldTex,ivec2(uv*vec2(textureSize(worldTex,0))),0);
    float grit = hashCell(ivec2(floor(uv*resolution)))-0.5;
    return vec4(clamp(expose(arcLight(viewRay(uv),scene))+vec3(0.013*grit),vec3(0.0),vec3(1.0)),1.0);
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
