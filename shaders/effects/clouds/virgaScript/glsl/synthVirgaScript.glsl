#version 300 es
precision highp float;
precision highp int;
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
uniform float sunElevation;
uniform float sunPower;
uniform vec3 sunTint;
uniform float skyLight;
uniform vec3 skyTint;
uniform float scattering;
uniform float hazeAmount;
layout(location=0) out vec4 fragColor;
layout(location=1) out vec4 sunData;
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 rigDirection(vec3 ray, vec3 right, vec3 up, vec3 ahead) {
    vec3 localRay = vec3(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    vec3 worldRay = vec3(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}


const float PI = 3.14159265359;
const float TAU = 6.28318530718;

struct CloudFrame {
    vec4 fragColor;
    vec4 sunData;
};

#include "shared/cloudLight.glsl"

vec4 cloudHash(uvec4 key) {
    uvec4 x = (key ^ (key >> uvec4(16u))) * 2246822519u;
    x = (x ^ (x >> uvec4(13u))) * 3266489917u;
    return vec4((x ^ (x >> uvec4(16u))) & uvec4(65535u)) * (1.0 / 65535.0);
}

float cloudNoiseZ(vec3 q, uint maskZ) {
    uvec3 id = uvec3(ivec3(floor(q)));
    uint key = id.x * 1597334677u + id.y * 3812015801u;
    uvec4 plane = uvec4(key, key + 1597334677u, key + 3812015801u, key + 1114383182u);
    uint z0 = (id.z & maskZ) * 2798796415u;
    uint z1 = ((id.z + 1u) & maskZ) * 2798796415u;
    vec3 f = fract(q);
    vec3 w = f * f * (vec3(3.0) - 2.0 * f);
    vec4 a = mix(cloudHash(plane + uvec4(z0)), cloudHash(plane + uvec4(z1)), w.z);
    vec2 b = mix(a.xy, a.zw, w.y);
    return mix(b.x, b.y, w.x);
}

float cloudNoise(vec3 q) {
    return cloudNoiseZ(q, 0xffffffffu);
}

// Orthonormal rotation between octaves breaks up the lattice axes.
vec3 cloudTurn(vec3 q) {
    return vec3(0.8 * q.y + 0.6 * q.z,
            -0.8 * q.x + 0.36 * q.y - 0.48 * q.z,
            -0.6 * q.x - 0.48 * q.y + 0.64 * q.z);
}

float cloudRandom(uvec2 tile) {
    uint x = tile.x * 1597334677u + tile.y * 3812015801u;
    x = (x ^ (x >> 16u)) * 2246822519u;
    return float((x ^ (x >> 13u)) & 65535u) * (1.0 / 65535.0);
}


// The local coordinates below are in the same frame as the sun,
// wind, optical length, and both shadow rays and primary rays.
float bank(vec3 q,float h,float bend) {
    return h-q.y+bend*sin(1.6*q.x+1.38*q.z)+0.074*cos(q.z*2.8-0.7*q.x);
}
float plume(vec3 p,float x,float z,float level,float reach,float width,float shear) {
    float y=(p.y-level)/reach;
    vec2 axis=vec2(p.x-x-shear*y+0.09*sin(5.0*y),p.z-z);
    return min(min(reach*(1.0-y),y*reach),width*(0.68+0.44*y)-length(axis));
}
float lens(vec3 p,float x,float y,float z,float w,float h,float d) {
    vec3 a=(p-vec3(x,y,z))/vec3(w,h,d);
    return (1.0-length(a))*min(0.74,0.109+h);
}
float wall(vec3 p,float angle,float front,float h,float depth) {
    float incline=p.z-front-angle*p.x;
    return min(h-p.y,depth-abs(incline+0.28*sin(2.8*p.x+p.y)));
}
float vault(vec3 p,float w,float y,float z,float spreadY,float width) {
    float rad=length(vec2(p.x/w,(p.y-y)/spreadY));
    return min(width-abs(rad-1.0),0.93-abs(p.z-z));
}
float rolls(vec3 p,float gap,float y,float slope,float tiltX) {
    vec2 a=vec2((p.z+tiltX*p.x)/gap,p.y-y+slope*p.x);
    float r=(fract(a.x)-0.5)*gap;
    return gap*0.294-length(vec2(r,1.34*a.y));
}
float skirt(vec3 p,float y,float radius,float x,float z,float slope) {
    float r=length(vec2(p.x-x,(p.z-z)*1.17));
    return min(radius-r,0.126-abs(y-p.y-r*r*slope));
}
float funnel(vec3 p,float x,float z,float low,float slope) {
    float h=clamp(p.y-low,0.0,1.58);
    float r=length(vec2(p.x-x+0.163*sin(h*4.19),p.z-z));
    return min(0.093+h*h*slope-r,p.y-low);
}
float vents(vec3 p,float stepX,float stepZ,float base,float phaseX) {
    vec2 v=vec2(p.x/stepX,p.z/stepZ)+vec2(phaseX,0.7);
    vec2 id=floor(v);
    vec2 xy=fract(v)-vec2(0.5);
    float cap=base+0.304*cos(21.1*id.x+41.53*id.y);
    return 0.328-length(vec3(xy,(p.y-cap)*0.75));
}
float filament(vec3 p,float y,float slope,float period,float depth) {
    float a=p.y-y-slope*p.x;
    float curve=0.172*sin(p.z*period+p.x*1.37)+0.049*sin(5.0*p.x-3.11*p.z);
    return depth-abs(a-curve);
}
float torusCloud(vec3 p,float x,float z,float y,float d,float w) {
    float r=length(vec2(p.x-x,p.z-z));
    return w-length(vec2(r-d,(p.y-y)*0.85));
}
float tooth(vec3 q,float speed,float y) {
    float ridge=cos(2.3*q.x+q.z*1.42+speed)+0.48*sin(5.3*q.x-1.94*q.z);
    return min(y-q.y+0.352*ridge,q.y-y+0.484);
}
float spiralCloud(vec3 p,float x,float z,float base,float w,float spin) {
    vec2 v=vec2(p.x-x,p.z-z);
    float r=length(v);
    float turn=sin(atan(v.y,v.x+0.00001)*2.0+spin*r);
    return min(w+0.212*turn-abs(p.y-base),min(r-0.318,2.45-r));
}
float climate(vec3 p,vec3 wind) {
    float x=p.x;
    float y=p.y;
    float z=p.z;
    float a=wind.x;
    float b=wind.z;
    // Falling streaks shear and evaporate as they leave the cloud deck.
    float drop = clamp(0.73-y,0.0,2.27);
    float strand = sin(3.28*x+0.641*a+0.674*sin(1.47*y+2.45*x+0.77*b));
    float taper = 0.207-0.127*drop-abs(strand)*0.413;
    float deck = min(filament(p,0.81,-0.078,3.242,0.154),z-1.648);
    return max(deck,min(wall(p,0.177,2.726,0.781,0.241),taper));
}
float vapor(vec3 p,float pulsePhase,bool coarse) {
    float gust = sin(pulsePhase - 1.884 * p.x - 1.334 * p.z);
    float streak = sin(pulsePhase + 5.3 * p.y + 1.87 * p.x - 1.3 * p.z);
    float drift = 1.0 - smoothstep(-0.7, 0.86, p.y);
    vec3 wind = motion * vec3((0.22 + 0.17 * drift) * gust, 0.29 * streak, 0.19 * gust - 0.15 * streak);
    float shear = drift*(0.193+0.39*drift+0.62*wind.x)+0.083*sin(3.1*p.z+2.79*p.x+2.21*p.y);
    vec3 q = p + vec3(shear,0.15*wind.y,0.22*wind.z-0.13*shear);
    float d=climate(q,wind)+0.585*(form-0.5);
    if (d < -0.57) {return 0.0;}

    vec3 coarsePos=cloudTurn(q*mix(vec3(1.743,4.17,2.96),vec3(4.382,1.081,2.96),drift)+wind)+vec3(0.00000,6.00000,1.30000);
    vec3 mid=cloudTurn(coarsePos*2.23+wind*1.76);
    float b=d+0.66000*(0.764*cloudNoise(coarsePos)+0.372*cloudNoise(mid)-0.590);
    if (coarse) {return smoothstep(-0.15,0.36,b);}
    if (b<-0.21) {return 0.0;}
    vec3 small=cloudTurn(2.21*mid-wind*2.3);
    float travelPhase = 4.0 * (pulsePhase / TAU);
    vec3 current = vec3(16.3 * q.x - 2.35 * q.y + wind.z, 6.7 * q.z, 1.73 * q.y + travelPhase);
    float billow = mix(cloudNoise(small), cloudNoiseZ(current, 3u), motion);
    b+=0.66000*(0.21*(billow-0.46)+(0.04+detail*0.073)*(cloudNoise(2.13*cloudTurn(small)+wind*6.12)-0.53));
    if(detail>0.43){b+=0.058*(cloudNoise(4.37*small-wind*3.3)-0.5);}
    return smoothstep(-0.074,0.271,b);
}

#include "shared/cloudVolume.glsl"

CloudFrame scene(vec2 p,float t) {
    float pulsePhase = t + 5.41800;
    vec3 wind = motion * vec3(0.36 * sin(pulsePhase), 0.14 * sin(2.0 * pulsePhase - 0.72), 0.26 * sin(pulsePhase - 0.59 * cos(pulsePhase)));
    vec3 sun=normalize(vec3(-0.33000+0.936*(spread-0.5), 0.18616 + 0.68 * sunElevation, 1.0));
    vec3 eye=vec3(-0.34100,-0.22400,0.0);
    float rollAngle=0.06900;
    vec2 viewP=cos(rollAngle)*p+sin(rollAngle)*vec2(-p.y,p.x);
    if (rigChanged()) {
        viewP *= rigFov();
    }
    vec3 ray=normalize(vec3(viewP.x,viewP.y+0.09200,1.03700));
    if (rigChanged()) {
        vec3 rigRight = vec3(cos(rollAngle), sin(rollAngle), 0.0);
        vec3 rigUp = vec3(-sin(rollAngle), cos(rollAngle), 0.0);
        vec3 rigAhead = vec3(0.0, 0.0, 1.0);
        eye = rigOrigin(eye, rigRight, rigUp, rigAhead, 2.89);
        ray = rigDirection(ray, rigRight, rigUp, rigAhead);
    }
    vec3 sunColor = vec3(1.12000,0.83884,0.46486) * sunTint * sunPower;
    float mu=clamp(dot(ray,sun),0.0,1.0);
    vec3 sky=mix(vec3(0.25642,0.28508,0.32868),vec3(0.00144,0.01072,0.01608),smoothstep(-0.174,0.436,ray.y)) * skyTint;
    float halo=0.31*exp(12.0*(mu-1.0))+1.48*exp(113.0*(mu-1.0));
    sky+=sunColor*(0.50000*halo*(0.40 + 0.35 * scattering))*(0.28 + lighting);
    float highLayer=cloudNoise(vec3(ray.x*3.7+wind.x*0.23,ray.y*13.17+1.73*ray.x,2.03+wind.y));
    float highRipple=cloudNoise(vec3(ray.x*16.0,ray.y*49.11+4.62*ray.x,4.2+wind.y));
    float stream=smoothstep(0.51,0.921,0.76*highLayer+0.24*highRipple);
    sky=mix(sky,sunColor*0.62+0.61*sky,0.49*stream);

    // Trace the rain back to the upwind cloud. Let breaks stay clear.
    float ceiling = vapor(eye+3.17*ray+vec3(0.23*wind.x,0.69,0.0),pulsePhase,true);
    float leeX = ray.x+0.062*ray.y+0.016*highLayer+0.011*highRipple;
    float rain = cloudNoiseZ(vec3(leeX*137.0,2.57+wind.y+2.68*ray.y,ray.y*6.3+4.0*(pulsePhase/TAU)),3u);
    float shaft = cloudNoise(vec3(leeX*12.0,1.26*ray.y+wind.x,wind.z*0.52));
    float veil = (0.17+0.83*ceiling)*rain;
    sky *= 0.763+0.114*veil+0.218*shaft;
    sky += sunColor*(0.082*veil*shaft);
    float visibility = 1.0 - 0.1911 * stream;
    vec3 source = cloudProject(sun, rollAngle, 1.03700, 0.09200, 0.0);
    return cloudVolume(p, eye, ray, sun, sky, sunColor, vec3(0.01511,0.04347,0.09376), pulsePhase, 0.21700, 9.70000, source, visibility, 0.02408319);
}

CloudFrame renderAt(vec2 coord) {
    vec2 shape = max(floor(fullResolution * 0.5), vec2(1.0));
    vec2 uv = (coord / shape - vec2(0.5)) * fullResolution / (fullResolution.y * zoom);
    float theta = rotation * PI / 180.0;
    vec2 p = cos(theta) * uv + sin(theta) * vec2(-uv.y, uv.x);
    float t = TAU * fract(motion == 0.0 ? phase : time + phase);
    return scene(p, t);
}

void main() {
    CloudFrame result = renderAt(gl_FragCoord.xy);
    fragColor = result.fragColor;
    sunData = result.sunData;
}
