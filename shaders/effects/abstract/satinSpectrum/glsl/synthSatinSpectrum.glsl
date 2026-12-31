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
    vec2 flow = vec2(0.58*sin(a-0.93*p.y),0.61*cos(2.0*a+1.2*p.x-1.3*p.y));
    float x = abCurrent(p+flow*0.54+vec2(11.4,3.7));
    float y = abCurrent(abRotate(p,1.81)-flow*0.46);
    return vec2(y-0.5,0.5-x);
}
float abVelvet(float h,float widthV){
    float v = h/max(0.00001,widthV);
    return exp(-v*v);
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
    vec3 A = vec3(0.02986,0.02706,0.06682);
    vec3 B = vec3(0.07761,0.08915,0.25970);
    vec3 C = vec3(0.39418,0.53772,0.58251);
    vec3 D = vec3(0.89979,0.29191,0.18691);
    vec3 E = vec3(1.00000,0.79791,0.66489);
    float t = cyclePhase - (1.7*p.x-1.43*p.y+0.41*sin(4.6*p.x+2.4*p.y))*0.725 + 1.36*(abNoise(2.15*p+vec2(3.7,1.2))-0.5);
    vec2 l = vec2(0.58*sin(t-0.93*p.y),0.61*cos(2.0*t+1.2*p.x-1.3*p.y));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.19000,0.16000),-0.43000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += gain*vec2(.06*cos(q.y*7.1+t),.21*sin(q.x*2.6-t));
    {
        float delayV = 10.47*q.y+1.31*abFog(q*2.2,t);
        vec3 fringe = 0.5*vec3(1.0)+0.5*cos(vec3(1.12,1.61,2.13)*delayV+vec3(0.0,1.96,4.12));
        vec3 film = mix(B,C,fringe.x)*0.49+D*fringe.y*0.37+fringe*fringe*0.39;
        ink = abOver(ink,film*0.91000,0.64000,0.47);
    }
    {
        float delta = q.y+.27;
        float w = 0.23000*soft;
        float radiance = 0.42000*abVelvet(delta,w);

        ink = abGlow(ink,E,radiance,0.40000);
    }
    q = abRotate(p-vec2(-0.17000,0.03000),-0.67000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        vec2 u = q*1.61000;
        float fog = 0.0;
        vec2 drag = abCurl(u,t);
        for(int j=0;j<6;j++){
            float k = float(j);
            vec2 offsetV = gain*abRotate(drag,1.3+k*.21);
            u += 0.59000*offsetV;
            fog += 0.1667*abCloud(u+l*.23);
            drag = mix(drag,abCurl(u+vec2(.47),-t),.41);
        }
        vec3 spreadCol = abShade(.49+2.6*(fog-.47),A,B,C);
        ink = abOver(ink,spreadCol,0.68000*smoothstep(.71,.94,.87+drag.x),.47);
    }
    {
        float angleV = (q.y+.12*sin(4.8*q.x+t))*82.00000;
        float strand = 0.5+0.5*sin(angleV+0.61*cos(0.39*angleV+q.x*13.61));
        float hot = pow(strand,5.0+14.0*detail)*(smoothstep(-.18,.41,q.x));
        ink = abGlow(ink,E,hot*0.42000*detail,0.39000);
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
