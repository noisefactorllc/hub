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
    float x = abCloud(p+flow*0.54+vec2(11.4,3.7));
    float y = abCloud(abRotate(p,1.81)-flow*0.46);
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
    vec3 A = vec3(0.87207,0.94928,0.79791);
    vec3 B = vec3(0.33022,0.80452,0.76521);
    vec3 C = vec3(0.07761,0.32586,0.55432);
    vec3 D = vec3(0.02310,0.08678,0.33904);
    vec3 E = vec3(1.00000,0.85835,0.33022);
    float t = cyclePhase - (1.36*p.x+0.56*sin(4.3*p.y))*0.560;
    vec2 l = vec2(0.52*sin(2.0*t+2.3*p.y)+0.28*cos(t-1.1*p.x),0.66*cos(t+1.2*p.x));
    float gain = 0.54+0.92*form;
    float soft = 0.58+0.84*spread;
    vec2 q = p*(0.82+0.36*form);
    vec4 ink = vec4(A,0.8);
    q = abRotate(p-vec2(0.14000,-0.24000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    q += gain*vec2(.12*sin(t+5.4*q.y),.047*sin(6.1*q.x-t));
    {
        float field = smoothstep(-.19,.76,q.y);
        ink = abOver(ink,abShade(field,D,C,B),1.00000,0.70000);
    }
    {
        vec2 u = q*6.40000;
        vec3 waves = vec3(0.0);
        float weight = 1.0;
        for(int j=0;j<4;j++){
            float k = float(j);
            u += (1.03000*gain)*vec2(cos(u.y+t+0.61*k),sin(u.x-2.0*t+1.4*k));
            float focusV = cos(u.x+0.8*cos(u.y+t))+cos(u.y-0.57*sin(u.x-t));
            float strand = abVelvet(focusV,0.17*soft);
            waves += weight*abShade(0.5+0.5*cos(k+u.y*0.34),B,C,E)*(0.35*exp(-abs(focusV))+strand*detail);
            u = abRotate(u,0.93)*1.33;
            weight *= 0.72;
        }
        ink = abGlow(ink,waves,(.61*smoothstep(-.4,.67,q.y)),0.41000);
    }
    q = abRotate(p-vec2(0.51000,0.14000),0.00000)*1.00000*((0.89+0.11*gain)/(0.77+0.23*soft));
    {
        vec2 u = abRotate(q,0.41000);
        vec2 wind = abCurl(u*2.42000+l*.23,t);
        float slope = u.y+.51*gain*wind.y+.13*sin(u.x*3.17-t);
        float edgeV = abVelvet(slope,.033*soft);
        float upper = 1.0-exp(-max(0.0,slope)*3.32);
        vec3 densityV = abShade(.47+wind.x+upper*.44,D,C,A);
        float curlV = abFog(3.21*u+wind*1.23,-t);
        ink = abOver(ink,densityV,0.71000*(upper+.42*curlV),.51);
        ink = abGlow(ink,E,.39*edgeV*curlV*detail,.31);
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
