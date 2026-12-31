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
    vec2 flow = vec2(0.4*cos(2.0*a-1.17*p.y),0.83*sin(a-1.9*p.y));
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
    vec3 A = vec3(0.05113,0.12817,0.31292);
    vec3 B = vec3(0.02063,0.05299,0.21829);
    vec3 C = vec3(0.63489,0.07761,0.05679);
    vec3 D = vec3(0.91381,0.29191,0.07105);
    vec3 E = vec3(1.00000,0.90679,0.65281);
    float t = cyclePhase - (2.77*p.y+0.47*sin(p.x*5.0))*0.670 + 1.36*(abNoise(2.15*p+vec2(3.7,1.2))-0.5);
    vec2 l = vec2(0.4*cos(2.0*t-1.17*p.y),0.83*sin(t-1.9*p.y));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.08000,0.07000),-0.09000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        float field = smoothstep(-.27,.36,q.y+.08*cos(t));
        ink = abOver(ink,abShade(field,D,B,A),1.00000,0.70000);
    }
    q += abCurl(q*3.20000,t)*(0.39000*gain);
    {
        float trans = 1.0;
        vec3 fogColor = vec3(0.0);
        float focusW = 0.0;
        for(int j=0;j<16;j++){
            float section = (float(j)+0.5)/16.0;
            vec3 pos = vec3(q*(0.88+0.27*section),section*1.32000-0.71);
            pos += vec3(0.11*l*(1.0-section),0.23*sin(t-4.04*section));
            float valueV = abVolume(pos*2.82000,t-2.6*section);
            float extinction = smoothstep(-0.02000-0.11,-0.02000+0.41*soft,valueV);
            float weightV = (1.0-exp(-extinction*0.56000))*trans;
            vec3 albedo = abShade(0.44+0.38*valueV+0.35*section,C,D,E);
            fogColor += albedo*weightV*(0.68+0.53*lighting);
            focusW += weightV*(0.2+0.61*section);
            trans *= 1.0-weightV/max(trans,0.00001);
        }
        float gate = abVelvet(q.y,.18);
        float cover = max(0.00001,1.0-trans);
        ink = abOver(ink,fogColor/cover,cover*gate,focusW/cover);
    }
    q = abRotate(p-vec2(-0.14000,0.04000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,0.72000*gain);
    {
        vec2 u = abRotate(q,-0.31000);
        vec2 wind = abCurl(u*1.66000+l*.23,t);
        float slope = u.y+.51*gain*wind.y+.13*sin(u.x*3.17-t);
        float edgeV = abVelvet(slope,.033*soft);
        float upper = 1.0-exp(-max(0.0,slope)*3.32);
        vec3 densityV = abShade(.47+wind.x+upper*.44,C,B,D);
        float curlV = abFog(3.21*u+wind*1.23,-t);
        ink = abOver(ink,densityV,0.97000*(upper+.42*curlV),.51);
        ink = abGlow(ink,E,.39*edgeV*curlV*detail,.31);
    }
    {
        float smoke = abFog(q*3.15000+vec2(0.36*sin(t+2.1*q.y),0.21*cos(2.0*t-1.3*q.x)),t);
        float amountV = smoothstep(0.22,0.82,smoke)*0.33000*(1.0);
        ink = abOver(ink,A,amountV,0.55000);
    }
    {
        vec2 rel = abRotate(q-vec2(0.30000,0.17000),-0.23000)/(vec2(0.43000,0.08000)*soft);
        float energy = 0.86000*abPulse(rel);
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
