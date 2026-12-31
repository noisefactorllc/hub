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
    vec2 flow = vec2(0.35*sin(2.0*a+1.6*p.y),0.63*sin(a-1.1*p.x)+0.21*sin(2.0*a-1.4*p.x));
    float x = abCurrent(p+flow*0.54+vec2(11.4,3.7));
    float y = abCurrent(abRotate(p,1.81)-flow*0.46);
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
    vec3 A = vec3(0.01112,0.00703,0.02986);
    vec3 B = vec3(0.11177,0.06071,0.17695);
    vec3 C = vec3(0.47886,0.17045,0.26759);
    vec3 D = vec3(0.87207,0.46336,0.32152);
    vec3 E = vec3(1.00000,0.90679,0.65884);
    float t = cyclePhase - (2.34*p.x-0.43*cos(3.1*p.y))*0.615;
    vec2 l = vec2(0.35*sin(2.0*t+1.6*p.y),0.63*sin(t-1.1*p.x)+0.21*sin(2.0*t-1.4*p.x));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(-0.21000,-0.13000),-0.27000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        float field = .49+.46*cos(3.6*q.x+t);
        ink = abOver(ink,abShade(field,B,C,D),1.00000,0.70000);
    }
    {
        for(int j=0;j<4;j++){
            float k = float(j)/3.00000-0.5;
            float field = q.y-.51*k+.26*cos(q.x*2.74+t+k);
            float widthV = 0.19000*soft;
            float edge = abVelvet(field,widthV*0.21);
            float dense = abVelvet(field+0.54*widthV,widthV);
            vec3 dye = abShade(k+0.5,C,D,E);
            ink = abOver(ink,dye,dense*0.71000,0.45-0.41*k);
            ink = abGlow(ink,mix(E,dye,0.36),edge*0.28*detail,0.45-0.41*k);
        }
    }
    q = abRotate(p-vec2(0.31000,0.16000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q = abSwirl(q,t,-1.71000*gain);
    {
        vec2 s = q*2.81000;
        float cloud = abFog(s+gain*abCurl(s*0.66,t)*1.46,-t);
        vec3 vapor = abShade((cloud-0.48)*1.94+0.5,A,A,B);
        ink = abOver(ink,vapor,1.21000*(abPulse(q*1.77)),0.78-cloud*0.55);
    }
    q = abRotate(p-vec2(0.31000,0.16000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        vec2 u = q*1.81000;
        float fog = 0.0;
        vec2 drag = abCurl(u,t);
        for(int j=0;j<6;j++){
            float k = float(j);
            vec2 offsetV = gain*abRotate(drag,1.3+k*.21);
            u += 0.46000*offsetV;
            fog += 0.1667*abCloud(u+l*.23);
            drag = mix(drag,abCurl(u+vec2(.47),-t),.41);
        }
        vec3 spreadCol = abShade(.49+2.6*(fog-.47),B,A,C);
        ink = abOver(ink,spreadCol,0.71000*smoothstep(.71,.94,.87+drag.x),.47);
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
