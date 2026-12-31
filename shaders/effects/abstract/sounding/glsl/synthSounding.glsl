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
    vec2 flow = vec2(0.44*cos(2.0*a+1.76*p.y),0.77*sin(a-1.12*p.x));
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
    vec3 A = vec3(0.00012,0.00440,0.01112);
    vec3 B = vec3(0.00120,0.13100,0.10397);
    vec3 C = vec3(0.00703,0.37073,0.24046);
    vec3 D = vec3(0.12536,0.76521,0.43805);
    vec3 E = vec3(0.95645,1.00000,0.58822);
    float t = cyclePhase - (2.26*p.x+1.32*sin(3.47*p.y+2.0*p.x))*0.670;
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.21000,0.09000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += abCurl(q*2.13000,t)*(0.26000*gain);
    {
        float signal = 0.0;
        vec2 directionV = vec2(0.85,0.52);
        for(int j=0;j<6;j++){
            float k = float(j);
            directionV = abRotate(directionV,1.78+0.19*sin(k+t));
            float x = dot(directionV,q);
            float y = dot(directionV.yx*vec2(1.0,-1.0),q);
            signal += sin(16.50000*(length(vec2(x-.39+.09*sin(t+k),y)))+k*1.69+sin(t+k)*1.61);
        }
        signal *= 0.40825;
        vec3 dye = abShade(0.46+0.39*signal,B,C,D);
        ink = abOver(ink,dye,abPulse(q*1.73),0.47+0.14*sin(signal));
    }
    {
        vec2 rel = abRotate(q-vec2(-0.32000,0.10000),0.00000)/(vec2(0.44000,0.74000)*soft);
        float energy = 0.41000*abPulse(rel);
        ink = abGlow(ink,B,energy,0.38000);
    }
    q = abRotate(p-vec2(-0.06000,0.11000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,-1.73000*gain);
    {
        vec2 u = abRotate(q,0.62000);
        vec3 beam = vec3(0.0);
        for(int j=0;j<9;j++){
            float k = float(j)/8.0-.5;
            float h = u.y+k*0.53000*(.78+u.x*.37)+.13*sin(u.x*5.21+t+k*3.0);
            float flash = abVelvet(h,.036*soft)*abVelvet(u.x+.27*cos(t+k),.74);
            beam += abShade(.5+k,B,E,D)*flash;
        }
        ink = abGlow(ink,beam,0.48000,.36);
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
