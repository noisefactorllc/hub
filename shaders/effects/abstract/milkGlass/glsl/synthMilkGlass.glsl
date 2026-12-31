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
    vec2 flow = vec2(0.52*sin(2.0*a+2.3*p.y)+0.28*cos(a-1.1*p.x),0.66*cos(a+1.2*p.x));
    float x = abCurrent(p+flow*0.54+vec2(11.4,3.7));
    float y = abCurrent(abRotate(p,1.81)-flow*0.46);
    return vec2(y-0.5,0.5-x);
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
vec4 scene(vec2 p,float cyclePhase){
    vec3 A = vec3(0.88588,0.81116,0.61135);
    vec3 B = vec3(0.05873,0.13100,0.29191);
    vec3 C = vec3(0.24425,0.40856,0.53772);
    vec3 D = vec3(0.04066,0.17369,0.32586);
    vec3 E = vec3(1.00000,1.00000,0.97811);
    float t = cyclePhase - (1.36*p.x+0.56*sin(4.3*p.y))*0.835;
    vec2 l = vec2(0.52*sin(2.0*t+2.3*p.y)+0.28*cos(t-1.1*p.x),0.66*cos(t+1.2*p.x));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.17000,0.06000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.14000,t)*(0.46000*gain);
    {
        float trans = 1.0;
        vec3 fogColor = vec3(0.0);
        float focusW = 0.0;
        for(int j=0;j<16;j++){
            float section = (float(j)+0.5)/16.0;
            vec3 pos = vec3(q*(0.88+0.27*section),section*1.70000-0.71);
            pos += vec3(0.11*l*(1.0-section),0.23*sin(t-5.33*section));
            float valueV = abVolume(pos*2.24000,t-2.6*section);
            float extinction = smoothstep(-0.01000-0.11,-0.01000+0.41*soft,valueV);
            float weightV = (1.0-exp(-extinction*0.61000))*trans;
            vec3 albedo = abShade(0.44+0.38*valueV+0.35*section,D,C,B);
            fogColor += albedo*weightV*(0.68+0.53*lighting);
            focusW += weightV*(0.2+0.61*section);
            trans -= weightV;
            if (trans < 0.00024) { break; }
        }
        float gate = 1.0;
        float cover = max(0.00001,1.0-trans);
        ink = abOver(ink,fogColor/cover,cover*gate,focusW/cover);
    }
    {
        vec2 rel = abRotate(q-vec2(0.53000,-0.21000),0.00000)/(vec2(0.66000,0.59000)*soft);
        float energy = 0.61000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
    }
    q = abRotate(p-vec2(0.24000,0.06000),0.42000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.63000,t)*(0.47000*gain);
    {
        vec2 u = abRotate(q,-0.34000)*1.32000;
        float delta = .046+.04*soft;
        vec2 shiftX = vec2(delta,0.0);
        vec2 shiftY = vec2(0.0,delta);
        float surfaceV = abFog(u,t);
        float dx = abFog(u+shiftX,t)-abFog(u-shiftX,t);
        float dy = abFog(u+shiftY,t)-abFog(u-shiftY,t);
        vec3 normalV = normalize(vec3(dx*gain,dy*gain,delta*1.21));
        float glint = pow(max(0.0,dot(normalV,normalize(vec3(.62,.74,.87)))),8.3);
        vec3 tintV = abShade(surfaceV+.38*normalV.y,B,C,A);
        ink = abOver(ink,tintV,.83,.74-.45*surfaceV);
        ink = abGlow(ink,E,glint*detail,.34);
    }
    {
        vec2 rel = abRotate(q-vec2(0.41000,0.09000),0.00000)/(vec2(0.37000,0.66000)*soft);
        float energy = 0.73000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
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
