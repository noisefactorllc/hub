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
vec2 abCurl(vec2 p,float a){
    vec2 flow = vec2(0.43*cos(2.0*a-1.8*p.y),0.62*sin(a+0.9*p.x));
    float x = abCloud(p+flow*0.54+vec2(11.4,3.7));
    float y = abCloud(abRotate(p,1.81)-flow*0.46);
    return vec2(y-0.5,0.5-x);
}
float abVelvet(float h,float widthV){
    float v = h/max(0.00001,widthV);
    return exp(-v*v);
}
float abPulse(vec2 p){
    return exp(-dot(p,p));
}
vec4 abOver(vec4 under,vec3 tint,float alpha,float z){
    float w = clamp(alpha,0.0,1.0);
    return mix(under,vec4(tint,z),w);
}
vec4 abGlow(vec4 under,vec3 tint,float amount,float z){
    float intensity = max(0.0,amount);
    return vec4(under.rgb+tint*intensity,mix(under.w,z,1.0-exp(-intensity)));
}
vec4 scene(vec2 p,float cyclePhase){
    vec3 A = vec3(0.09642,0.26759,0.41341);
    vec3 B = vec3(0.20057,0.53772,0.51595);
    vec3 C = vec3(0.27558,0.12817,0.37537);
    vec3 D = vec3(0.93501,0.26759,0.12817);
    vec3 E = vec3(1.00000,0.87896,0.62307);
    float t = cyclePhase - (2.1*length(p-vec2(0.17,-0.16))+0.61*sin(4.2*p.x))*0.780 + 1.36*(abNoise(2.15*p+vec2(3.7,1.2))-0.5);
    vec2 l = vec2(0.43*cos(2.0*t-1.8*p.y),0.62*sin(t+0.9*p.x));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.11000,0.22000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.20000,t)*(0.32000*gain);
    {
        float smoke = abFog(q*1.36000+vec2(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        float amountV = smoothstep(0.22,0.82,smoke)*0.59000*(1.0);
        ink = abOver(ink,C,amountV,0.55000);
    }
    {
        vec2 rel = abRotate(q-vec2((.33*l.x),(.08*l.y)),0.41000)/(vec2(0.57000,0.31000)*soft);
        float energy = 1.03000*abPulse(rel);
        ink = abOver(ink,D,energy,0.52000);
    }
    {
        vec2 rel = abRotate(q-vec2(-0.18000,0.09000),0.00000)/(vec2(0.62000,0.14000)*soft);
        float energy = 0.42000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
    }
    q = abRotate(p-vec2(-0.43000,0.14000),-0.36000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.51000,t)*(0.44000*gain);
    {
        vec2 u = q*1.04000;
        vec2 fieldV = abCurl(u,t);
        vec2 deltaV = abCurl(u+2.37000*gain*fieldV,-t+1.79);
        float border = length(deltaV+fieldV*0.42)-0.19;
        float fraction = smoothstep(-0.13*soft,0.14*soft,border);
        ink = abOver(ink,mix(A,C,fraction),0.86,0.7-0.34*fraction);
        ink = abGlow(ink,E,abVelvet(border,0.021*soft)*0.44000*detail,0.38000);
    }
    {
        vec2 rel = abRotate(q-vec2(0.17000,0.07000),0.00000)/(vec2(0.41000,0.34000)*soft);
        float energy = 1.13000*abPulse(rel);
        ink = abGlow(ink,D,energy,0.38000);
    }
    float luminanceV = (1.0605+0.77*(lighting-0.65)) * (1.0 + (lighting-0.65)*0.55*(0.5-ink.w));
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
