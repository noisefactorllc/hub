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
    vec2 flow = vec2(0.85*sin(a+1.81*p.y),0.45*cos(2.0*a-2.4*p.x));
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
    vec3 A = vec3(0.77170,0.81783,0.65281);
    vec3 B = vec3(0.30023,0.57115,0.47886);
    vec3 C = vec3(0.04752,0.29606,0.24425);
    vec3 D = vec3(0.05113,0.16407,0.24807);
    vec3 E = vec3(1.00000,0.94928,0.77170);
    float t = cyclePhase - (-1.72*p.x+1.37*p.y+0.41*cos(5.2*p.y))*0.725;
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.39000,0.21000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.48000,t)*(0.60000*gain);
    {
        float smoke = abFog(q*1.75000+vec2(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        float amountV = smoothstep(0.22,0.82,smoke)*1.17000*(1.0);
        ink = abOver(ink,C,amountV,0.55000);
    }
    {
        vec3 trails = vec3(0.0);
        float accum = 0.0;
        for(int j=0;j<12;j++){
            float k = float(j);
            float a = k*2.39996;
            float radiusV = 0.49000*sqrt((k+0.3)/12.00000);
            vec2 offsetV = radiusV*vec2(cos(a),sin(a))*(1.0+0.24*sin(t-6.5*radiusV+1.2*sin(a)));
            vec2 rel = abRotate(q-offsetV,k+0.32*sin(k+t-4.0*radiusV))/(0.38000*soft*(0.87+0.28*cos(k*1.66)+0.17*cos(2.0*t-6.5*radiusV)));
            float amount = max(0.0,abPulse(rel*vec2(.93,.68))*.41);
            trails += abShade(0.5+0.5*sin(k+0.9*cos(t+k)),B,E,D)*amount;
            accum += amount;
        }
        ink = abOver(ink,trails/max(accum,0.001),1.0-exp(-accum),0.61-0.23*min(1.0,accum));
    }
    {
        vec2 rel = abRotate(q-vec2(0.10000,-0.21000),0.00000)/(vec2(0.97000,0.27000)*soft);
        float energy = 0.48000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
    }
    q = abRotate(p-vec2(-0.49000,-0.14000),0.29000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*1.08000,t)*(0.64000*gain);
    {
        vec2 u = q*1.43000;
        vec2 fieldV = abCurl(u,t);
        vec2 deltaV = abCurl(u+1.76000*gain*fieldV,-t+1.79);
        float border = length(deltaV+fieldV*0.42)-0.19;
        float fraction = smoothstep(-0.13*soft,0.14*soft,border);
        ink = abOver(ink,mix(C,E,fraction),0.86,0.7-0.34*fraction);
        ink = abGlow(ink,E,abVelvet(border,0.021*soft)*0.62000*detail,0.38000);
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
