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
    vec2 flow = vec2(0.64*sin(a-1.21*p.x+0.73*p.y),0.44*cos(2.0*a+1.6*p.y));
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
vec2 abSwirl(vec2 p,float a,float power){
    float m = dot(p,p);
    return abRotate(p,(power+0.34*sin(a-5.8*m+1.6*p.y))/(1.0+m*4.21));
}
vec4 scene(vec2 p,float cyclePhase){
    vec3 A = vec3(0.24807,0.42812,0.62307);
    vec3 B = vec3(0.00440,0.07320,0.22925);
    vec3 C = vec3(0.03279,0.30023,0.54876);
    vec3 D = vec3(0.92792,0.81116,0.62307);
    vec3 E = vec3(0.95645,0.97087,0.79132);
    float t = cyclePhase - (1.28*sin(2.5*p.y)+0.81*sin(2.91*p.x+1.7*p.y))*0.670;
    vec2 l = vec2(0.64*sin(t-1.21*p.x+0.73*p.y),0.44*cos(2.0*t+1.6*p.y));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.11000,0.09000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,0.71000*gain);
    {
        float mass = 0.0;
        vec2 pressure = vec2(0.0);
        for(int j=0;j<8;j++){
            float k = float(j);
            vec2 coreV = vec2(.43*cos(k*2.86)+.17*sin(t-1.27*k),.28*sin(k*1.62)+.11*sin(2.0*t+k));
            vec2 v = (q-coreV)/(0.27000*soft);
            float amp = abPulse(v);
            mass += amp;
            pressure += amp*v;
        }
        float surfaceV = smoothstep(.13,.84,mass);
        float highlight = abVelvet(dot(pressure,vec2(.66,.73))-.34,.14);
        vec3 dye = abShade(.25+.64*surfaceV+.1*pressure.y,B,C,D);
        ink = abOver(ink,dye,surfaceV,0.37000);
        ink = abGlow(ink,E,highlight*surfaceV*0.56000*detail,0.37000);
    }
    {
        float smoke = abFog(q*1.32000+vec2(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        float amountV = smoothstep(0.22,0.82,smoke)*0.61000*(1.0);
        ink = abOver(ink,A,amountV,0.55000);
    }
    {
        vec2 rel = abRotate(q-vec2(0.39000,0.01000),0.00000)/(vec2(0.67000,0.51000)*soft);
        float energy = 0.37000*abPulse(rel);
        ink = abGlow(ink,E,energy,0.38000);
    }
    q = abRotate(p-vec2(0.04000,-0.09000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,-2.56000*gain);
    {
        vec2 s = q*1.80000;
        float cloud = abFog(s+gain*abCurl(s*0.66,t)*1.46,-t);
        vec3 vapor = abShade((cloud-0.48)*1.94+0.5,B,C,A);
        ink = abOver(ink,vapor,0.91000*(smoothstep(-.86,.42,q.x)),0.78-cloud*0.55);
    }
    {
        vec2 u = q*1.21000+.22*l;
        float h = abCloud(u+gain*abCurl(u,t));
        float w = .83+.17*sin(11.2*q.x+4.7*q.y-t);
        float lineV = abVelvet(h-0.61000-.053*cos(t),0.03100*w*soft);
        ink = abOver(ink,D,lineV*0.71000*(1.0),.31);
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
