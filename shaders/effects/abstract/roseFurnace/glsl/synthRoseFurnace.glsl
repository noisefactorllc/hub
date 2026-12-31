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
    vec2 flow = vec2(0.61*sin(a+0.94*p.y),0.46*sin(2.0*a+1.48*p.x));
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
    vec3 A = vec3(0.01024,0.00012,0.00500);
    vec3 B = vec3(0.16725,0.00154,0.02571);
    vec3 C = vec3(0.62307,0.02310,0.03902);
    vec3 D = vec3(0.94928,0.24807,0.07761);
    vec3 E = vec3(1.00000,0.89282,0.58251);
    float t = cyclePhase - (1.47*length(p)+1.13*p.x)*0.835;
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.24000,-0.47000),-1.46000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        vec2 u = abRotate(q,-1.00000);
        float amountV = 0.08000*gain;
        for(int k=0;k<2;k++){
            float stepV = float(k);
            u += amountV*vec2(sin(3.1*u.y+t+stepV),0.63*cos(2.6*u.x-2.0*t+0.7*stepV));
            u = abRotate(u,0.53);
            amountV *= 0.71;
        }
        q = u;
    }
    {
        vec3 sumLight = vec3(0.0);
        for(int j=0;j<18;j++){
            float k = float(j)/17.00000-0.5;
            vec2 axisV = abRotate(q,k*1.01000+0.13*sin(4.92*k+t-3.1*length(q)));
            float h = axisV.y+0.074*gain*sin(5.3*axisV.x-3.91*k-t)*(0.63+0.42*sin(t+4.11*k));
            float strength = abVelvet(h,0.05300*soft*(0.47+0.73*abs(axisV.x)+0.19*cos(2.0*t-6.1*axisV.x+2.18*k)));
            sumLight += abShade(0.5+k,B,D,C)*strength*smoothstep(-0.31,0.53,axisV.x);
        }
        ink = abGlow(ink,sumLight,0.31000,0.40000);
    }
    q = abRotate(p-vec2(-0.27000,-0.28000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        vec2 rel = abRotate(q-vec2(0.00000,0.00000),0.00000)/(vec2(0.39000,0.35000)*soft);
        float energy = 0.69000*abPulse(rel);
        ink = abGlow(ink,C,energy,0.38000);
    }
    q += abCurl(q*2.20000,t)*(0.78000*gain);
    {
        vec2 s = q*2.70000;
        float cloud = abFog(s+gain*abCurl(s*0.66,t)*1.46,-t);
        vec3 vapor = abShade((cloud-0.48)*1.94+0.5,A,B,D);
        ink = abOver(ink,vapor,0.67000*(smoothstep(-.15,.51,q.y)),0.78-cloud*0.55);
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
