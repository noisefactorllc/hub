#version 300 es
precision highp float;
precision highp int;
const bool nmExtendedColor = false;

// Extend the highlight shoulder smoothly above diffuse white.
vec3 nmHighlight(vec3 light) {
    vec3 excess = max(light - vec3(1.0), vec3(0.0));
    return sqrt(vec3(1.0) + excess * (excess / (vec3(1.0) + excess))) - vec3(1.0);
}


uniform vec2 fullResolution;
uniform float time;
uniform float zoom;
uniform float rotation;
uniform float phase;
uniform float motion;
uniform float form;
uniform float spread;
uniform float detail;
uniform float lighting;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

vec2 abRotate(vec2 u,float a){
    return cos(a)*u+sin(a)*vec2(-u.y,u.x);
}
#include "shared/hash.glsl"
#include "shared/abstractField.glsl"
float abVelvet(float h,float widthV){
    float v = h/max(0.00001,widthV);
    return exp(-v*v);
}
float abPulse(vec2 p){
    return exp(-dot(p,p));
}
vec3 abShade(float d,vec3 a,vec3 b,vec3 c){
    vec3 mid = mix(a,b,smoothstep(0.04,0.62,d));
    return mix(mid,c,smoothstep(0.58,1.0,d));
}
vec4 abOver(vec4 under,vec3 tint,float alpha,float z){
    float w = clamp(alpha,0.0,1.0);
    return mix(under,vec4(tint,z),w);
}
vec4 abGlow(vec4 under,vec3 tint,float amount,float z){
    float intensity = max(0.0,amount);
    return vec4(under.rgb+tint*intensity,mix(under.w,z,1.0-exp(-intensity)));
}
vec2 abSwirl(vec2 p,float a,float power){
    float m = dot(p,p);
    return abRotate(p,(power+0.34*sin(a-5.8*m+1.6*p.y))/(1.0+m*4.21));
}
vec4 scene(vec2 p,float cyclePhase){
    vec3 A = vec3(0.00383,0.00234,0.00564);
    vec3 B = vec3(0.07986,0.02185,0.06071);
    vec3 C = vec3(0.49989,0.09891,0.03741);
    vec3 D = vec3(0.87896,0.39418,0.10914);
    vec3 E = vec3(0.98538,0.82452,0.52135);
    float t = cyclePhase - (3.35*length(p)+0.53*sin(3.9*p.y-1.7*p.x))*0.560;
    vec2 l = vec2(0.88*sin(t-1.4*length(p)),0.52*sin(2.0*t+1.7*p.x));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.78000,0.37000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,0.81000*gain);
    {
        float delta = length(q)-.48-.1*cos(t+.71*q.x);
        float w = 0.34000*soft;
        float radiance = 0.81000*abVelvet(delta,w);

        ink = abGlow(ink,C,radiance,0.40000);
    }
    {
        vec2 rel = abRotate(q-vec2(-0.49000,0.12000),0.00000)/(vec2(0.23000,0.44000)*soft);
        float energy = 0.72000*abPulse(rel);
        ink = abGlow(ink,D,energy,0.38000);
    }
    {
        vec2 rel = abRotate(q-vec2(0.36000,-0.13000),0.27000)/(vec2(0.47000,0.66000)*soft);
        float energy = 0.98000*abPulse(rel);
        ink = abOver(ink,A,energy,0.52000);
    }
    q = abRotate(p-vec2(0.43000,-0.08000),-0.51000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,0.43000*gain);
    {
        float trans = 1.0;
        vec3 fogColor = vec3(0.0);
        float focusW = 0.0;
        for(int j=0;j<16;j++){
            float section = (float(j)+0.5)/16.0;
            vec3 pos = vec3(q*(0.88+0.27*section),section*1.74000-0.71);
            pos += vec3(0.11*l*(1.0-section),0.23*sin(t-3.18*section));
            float valueV = abVolume(pos*3.36000,t-2.6*section);
            float extinction = smoothstep(0.07000-0.11,0.07000+0.41*soft,valueV);
            float weightV = (1.0-exp(-extinction*0.44000))*trans;
            vec3 albedo = abShade(0.44+0.38*valueV+0.35*section,B,C,D);
            fogColor += albedo*weightV*(0.68+0.53*lighting);
            focusW += weightV*(0.2+0.61*section);
            trans *= 1.0-weightV/max(trans,0.00001);
        }
        float gate = abPulse(q*vec2(2.53,1.28));
        float cover = max(0.00001,1.0-trans);
        ink = abOver(ink,fogColor/cover,cover*gate,focusW/cover);
    }
    {
        float motes = abDust(q*21.00000,t,soft)*(abPulse(q*2.41));
        ink = abGlow(ink,E,motes*0.61000*detail,0.26000);
    }
    float luminanceV = 1.0605+0.77*(lighting-0.65);
    return abExpose(ink, luminanceV, p);
}

bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 projectPlane(vec2 plane) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 eye = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 localRay = vec3(2.0 * plane * viewTanHalfFov, -1.0);
    vec3 ray = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    float side = 2.0 * step(0.0, eye.z) - 1.0;
    float facing = -side * ray.z;
    float distanceToPlane = max(0.075, abs(eye.z)) / max(0.045, facing);
    vec2 hit = (eye.xy + ray.xy * distanceToPlane) * 0.173205080757;
    return vec3(hit, smoothstep(0.045, 0.18, facing));
}

vec4 renderAt(vec2 coord) {
    float theta = rotation * PI / 180.0;
    vec2 delta = coord - 0.5 * fullResolution;
    if (rigChanged()) {
        delta = projectPlane(delta / fullResolution.y).xy * fullResolution.y;
    }
    vec2 uv = delta / (fullResolution.y * zoom);
    vec2 p = cos(theta) * uv + sin(theta) * vec2(-uv.y, uv.x);
    float t = abClock(p);
    vec4 outColor = scene(p, t);
    if (rigChanged()) {
        outColor.rgb *= projectPlane((coord - 0.5 * fullResolution) / fullResolution.y).z;
    }
    return outColor;
}

void main() {
    fragColor = renderAt(gl_FragCoord.xy);
}
