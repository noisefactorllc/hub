#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D vaporTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float flash() {
    float t = tau();
    float a = pow(sat(0.5+0.5*cos(t)),41.0);
    float b = pow(sat(0.5+0.5*cos(t-2.74)),74.0);
    float c = pow(sat(0.5+0.5*cos(t-4.22)),35.0);
    return (a+0.83*b+0.51*c)*lightning;
}

vec3 viewRay(vec2 uv) {
    float t = tau();
    float up = 1.0-smoothstep(0.56,1.43,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    p = turn(p,0.019*sin(2.0*t)-0.016*sin(t));
    vec2 yz = turn(vec2(p.y,0.971-0.289*up),0.032+0.088*altitude-0.014*cos(3.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.19*(travel-0.5)-0.026*sin(t)-0.102*up);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 camera() {
    float t = tau();
    float x = 1.61*(travel-0.5)+0.067*sin(2.0*t);
    float z = 1.88*(approach-0.5)+0.118*cos(3.0*t);
    return vec3(x,0.653+1.52*altitude+0.027*sin(3.0*t),z);
}
// The camera can orbit a point in the valley. Keep the authored
// lens tilt and the roll of the rising shot in film space.
vec3 heading() {
    float angle = 0.19*(travel-0.5)-0.026*sin(tau());
    return vec3(-sin(angle),0.0,cos(angle));
}
vec3 steer(vec3 ray) {
    vec3 h = heading();
    return rigDirection(ray,vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h);
}
vec3 station() {
    vec3 h = heading();
    return rigOrigin(camera(),vec3(h.z,0.0,-h.x),vec3(0.0,1.0,0.0),h,5.0);
}
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    return steer(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)));
}

vec3 sun() { return normalize(vec3(-0.263,0.052+0.061*sunset,1.0)); }
float forkX() { return 0.335+0.077*sin(tau())+0.116*(cos(tau())-1.0); }

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Integrate the underside of the anvil. Optical depth also masks
// branches on the far side of the bank in the full-size pass.
vec4 rainCloud(vec3 ray, vec2 p) {
    float t = tau();
    vec2 shift = vec2(cos(t),sin(t));
    vec2 sol = p-sun().xy/sun().z;
    float ember = bell(3.37*sol.x)*bell(17.9*sol.y);
    float glow = bell(5.61*sol.x)*bell(89.7*sol.y);
    float bolt = flash();
    vec2 strike = p-vec2(forkX(),0.351);
    float halo = bell(3.77*strike.x)*bell(4.47*strike.y);
    vec2 gust = vec2(0.153*shift.y,0.047*shift.x);
    float band = fbm(vec2(6.7*p.x,61.7*p.y)+gust);
    float fracture = fbm(vec2(17.1*p.x,191.3*p.y)+vec2(1.47*band)+0.61*gust);
    float slot = smoothstep(0.32,0.61,0.78*band+0.43*fracture);
    vec3 air = mix(vec3(0.71,0.104,0.051),vec3(0.073,0.028,0.111),smoothstep(0.051,0.219,p.y));
    air += vec3(1.719,0.263,0.027)*ember+vec3(5.87,1.94,0.031)*glow;
    air *= vec3(0.119,0.057,0.063)+vec3(0.91,0.81,0.96)*slot;
    air += vec3(5.91,4.39,1.49)*bell(103.0*length(sol));
    air += vec3(1.771,0.471,0.964)*bolt*halo;
    float slip = p.x-p.y*0.217+0.045*sin(0.94+3.17*p.x)+0.059*sin(t);
    float streak = fbm(vec2(46.1*slip+0.38*shift.x,3.41*p.y+0.27*shift.y));
    float veil = noise2(vec2(264.0*slip+0.94*shift.x,9.43*p.y+shift.y));
    float sheets = smoothstep(-0.031,0.23,p.x+0.139*streak)*(1.0-smoothstep(0.159,0.391,p.y+0.043*streak));
    float depth = rain*sheets*(0.21+1.21*sq(streak)+0.29*veil);
    vec3 spray = vec3(0.237,0.129,0.243)*(0.34+0.81*streak+0.13*veil);
    spray += vec3(0.882,0.31,0.591)*bolt*bell(4.91*strike.x)*(0.131+sq(streak));
    air = mix(air,spray,1.0-exp(-2.86*depth));
    float trans = 1.0;
    float clear = 1.0;
    vec3 integrated = vec3(0.0);
    float around = viewShift;
    float run = max(0.0001,length(ray.xz));
    float frontZ = mix(max(0.0001,ray.z),max(ray.z,0.75*run),around);
    float steep = smoothstep(0.55,1.2,ray.y/run);
    float dive = max(0.0001,mix(frontZ,1.0,steep*around));
    vec3 beam = ray/dive;
    if (!moved) { beam = vec3(p,1.0); }
    if (beam.y>0.069) {
        vec3 drift = vec3(0.26*sin(t),0.039*sin(t*2.0),0.21*cos(t));
        float low = max(0.61*(1.0-steep*around),0.22/max(0.07,beam.y));
        float high = max(low,min(3.61,1.27/max(0.07,beam.y)));
        float stepD = (high-low)/21.0;
        float sliceD = stepD/4.0;
        vec4 lastCloud = vec4(-1.0);
        vec3 lastLight = vec3(0.0);
        float red = bell(3.71*sol.x)*bell(11.71*(p.y-0.138));
        vec3 lamp = vec3(2.21*forkX(),0.83,2.21);
        for (int i = 0; i <= 21; i++) {
            float z = low+float(i)*stepD;
            vec3 pos = z*beam;
            vec3 q = (pos+drift)*vec3(0.411,0.79,0.484);
            q.y += 0.051*sin(q.x*6.17+q.z*4.81+0.391*sin(t));
            vec2 front = volumeAt(q);
            vec2 small = volumeAt(3.21*q+vec3(0.024*front.x,0.071,0.11));
            float billow = front.x+0.197*small.x;
            float base = 0.29+0.06*pos.x+0.051*pos.z+0.087*sin(3.7*q.x+5.3*q.z)-0.061*bell(2.11*strike.x);
            float height = pos.y-base+0.56*(billow-0.791);
            vec3 toBolt = lamp-pos;
            float r = max(0.01,length(toBolt));
            vec3 toLight = mix(vec3(-0.51,0.44,0.74),toBolt/r,bolt);
            float blocker = volumeAt(q+toLight*0.073).x;
            float direct = sat(0.26+1.71*(front.x-blocker)+0.053*front.y+0.037*small.y);
            vec4 cloud = vec4(height,billow,direct,small.x);
            vec3 light = vec3(exp(-2.4*r),exp(-1.67*blocker),pos.z);
            // Integrate extinction and the thin sunlit shell inside each
            // interval. Both endpoints contribute even at a crossing.
            if (i>0 && max(lastCloud.x,height)>-0.041 && max(lastCloud.y,billow)>0.424) {
                for (int j = 0; j < 4; j++) {
                    float f = (float(j)+0.5)/4.0;
                    vec4 opt = mix(lastCloud,cloud,f);
                    vec3 illum = mix(lastLight,light,f);
                    float rho = smoothstep(-0.041,0.073,opt.x)*smoothstep(0.424,0.71,opt.y);
                    float rim = sat(0.06+opt.z*(1.0-0.79*rho)+0.61*bell((opt.x-0.053)*11.91));
                    vec3 violet = mix(vec3(0.007,0.004,0.015),vec3(0.157,0.114,0.189),sq(rim)+0.17*opt.z);
                    violet += vec3(0.971,0.164,0.036)*red*(0.11+0.69*rim);
                    float bloom = (0.113*halo+2.193*illum.x)*(0.059+1.38*opt.z+sq(rim))*bolt;
                    vec3 color = violet+vec3(2.11,0.491,0.93)*bloom*(0.12+illum.y);
                    float a = 1.0-exp(-11.61*sliceD*rho);
                    integrated += trans*a*color*(0.53+0.86*opt.w);
                    trans *= 1.0-a;
                    clear *= 1.0-a*(1.0-smoothstep(1.61,2.21,illum.z));
                }
            }
            lastCloud = cloud;
            lastLight = light;
            if (trans<0.008) { break; }
        }
    }
    vec3 sky = integrated+trans*air;
    sky += vec3(0.71,0.217,0.53)*bolt*depth*bell(8.13*(strike.x-0.086*p.y));
    float zenith = around*smoothstep(0.86,1.0,ray.y);
    sky = mix(sky,integrated+trans*vec3(0.051,0.021,0.084),zenith);
    return vec4(sky,clear);
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    vec3 ray = gaze(uv);
    if (ray.y < -0.039 && !moved) { return vec4(0.0); }
    if (!moved) { return rainCloud(ray,ray.xy/ray.z); }
    float ring = max(0.00001,length(ray.xz));
    vec2 compass = ray.xz/ring;
    float angle = 0.0;
    if (ring>0.00001) { angle = atan(ray.x,ray.z); }
    float sweep = abs(angle);
    float extra = max(0.0,sweep-0.72273425);
    float weight = max(viewShift,1.0-smoothstep(0.08,0.31,compass.y));
    float inv = 1.0/max(0.08,compass.y);
    float x = compass.x*inv;
    if (extra>0.0) {
        x = mix(x,sign(angle)*(0.8819171+1.77777778*extra),weight);
        inv = mix(inv,1.33333333+0.294*(1.0-exp(-4.0*extra)),weight);
    }
    vec2 p = vec2(x,ray.y*inv/max(0.06,ring));
    vec4 sky = rainCloud(ray,p);
    if (sweep>2.94) {
        vec2 other = vec2(-sign(angle)*(0.8819171+1.77777778*(5.56045106-sweep)),p.y);
        sky = mix(sky,rainCloud(ray,other),0.5*smoothstep(2.94,3.14159265,sweep));
    }
    return sky;
}

void main() { fragColor = draw(v_texCoord); }
