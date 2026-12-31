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
    vec3 A = vec3(0.00778,0.00280,0.02844);
    vec3 B = vec3(0.06475,0.02986,0.11984);
    vec3 C = vec3(0.33462,0.14561,0.50522);
    vec3 D = vec3(0.81116,0.47886,0.70174);
    vec3 E = vec3(0.97087,0.90679,0.65281);
    float t = cyclePhase - (-1.53*p.y+1.22*sin(2.0*p.x))*0.560;
    vec2 l = vec2(0.41*sin(2.0*t+1.36*p.y),0.52*sin(t+0.82*p.x+1.64*p.y));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.21000,0.09000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,-1.57000*gain);
    {
        vec3 trails = vec3(0.0);
        float accum = 0.0;
        for(int j=0;j<22;j++){
            float k = float(j);
            float a = k*2.39996;
            float radiusV = 0.73000*sqrt((k+0.3)/22.00000);
            vec2 offsetV = radiusV*vec2(cos(a),sin(a))*(1.0+0.24*sin(t-6.5*radiusV+1.2*sin(a)));
            vec2 rel = abRotate(q-offsetV,k+0.32*sin(k+t-4.0*radiusV))/(0.21000*soft*(0.87+0.28*cos(k*1.66)+0.17*cos(2.0*t-6.5*radiusV)));
            float amount = max(0.0,abPulse(rel*vec2(.41,1.71))*.62);
            trails += abShade(0.5+0.5*sin(k+0.9*cos(t+k)),B,C,D)*amount;
            accum += amount;
        }
        ink = abOver(ink,trails/max(accum,0.001),1.0-exp(-accum),0.61-0.23*min(1.0,accum));
    }
    {
        float smoke = abFog(q*2.74000+vec2(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        float amountV = smoothstep(0.22,0.82,smoke)*0.58000*(1.0);
        ink = abOver(ink,B,amountV,0.55000);
    }
    {
        float motes = abDust(q*33.00000,t,soft)*(1.0);
        ink = abGlow(ink,E,motes*1.21000*detail,0.26000);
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
