#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunlight;
uniform float clouds;
uniform float wind;
uniform float lichen;
uniform float haze;
uniform sampler2D vaporTex;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;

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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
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

float fbm4Clean(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float hill(vec2 p) {
    float a = cp(p.y);
    float ridge = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    float swell = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

vec3 sun() { return normalize(vec3(-0.09,0.099,1.0)); }
vec3 camera() {
    float z = fract(travel)*24.0;
    float a = cp(z);
    float x = (drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3(x,1.377+0.59*(altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2(x,z)),z);
}
vec3 viewRay(vec2 uv) {
    float a = wave();
    float tall = 1.0-smoothstep(0.601,1.497,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    float yaw = 0.261+0.191*tall+0.071*sin(a)+0.089*(drift-0.5);
    vec2 yz = turn(vec2(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The axes of the film: right, up and ahead.
mat3 lens() {
    return mat3(normalize(gaze(vec2(1.0,0.5))-gaze(vec2(0.0,0.5))),
        normalize(gaze(vec2(0.5,1.0))-gaze(vec2(0.5,0.0))),gaze(vec2(0.5)));
}
vec3 inLens(vec3 v) {
    mat3 axes = lens();
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// The clouds are drawn around the heading of the view, in columns that close
// after a full turn. x is one column, y the bearing in the middle.
vec2 compass() {
    if (!moved) { return vec2(6.28318530718/2061.0,0.281); }
    vec3 aim = gaze(vec2(0.5));
    float grain = 6.28318530718/2061.0;
    return vec2(grain,0.281+grain*floor((atan(aim.x,aim.z+0.00001)-0.281)/grain+0.5));
}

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
float ceiling(vec3 p) {
    float dome = 0.313+0.087*sin(3.71*p.x+2.671*p.z)-0.043*cos(8.931*p.x+3.73*p.z);
    float opening = 0.289*bell((p.x-0.631-0.171*p.z)*6.131)+0.261*bell((p.x+0.423+0.117*p.z)*5.11);
    float flank = 0.071*bell((p.x+0.14-0.23*p.z)*3.19);
    return dome+opening+flank-0.107;
}
float density(vec3 p, vec3 flux) {
    float n = volumeAt(p*vec3(0.891,1.913,1.471)+flux).x;
    float puff = volumeAt(p*vec3(2.731,5.731,3.971)+flux*1.641).x;
    return p.y-ceiling(p)+0.47*(n-0.49)+0.211*(puff-0.511)+0.353*(clouds-0.731);
}
// Back-project the angular weather cell into the camera. Leave a
// border for filtered samples, including clamped panorama endpoints.
float visibleCloud(float az,float h) {
    if (moved) {
        if (h>0.781) { return 1.0; }
        float upright = 1.0-smoothstep(0.601,1.497,resolution.x/resolution.y);
        vec3 seen = inLens(normalize(vec3(sin(az),h,cos(az))));
        vec2 film = 0.5*resolution/min(resolution.y,resolution.x*1.17);
        vec2 past = abs(seen.xy)*(0.99-0.251*upright)/rigFov()-seen.z*film;
        if (seen.z<0.0 || max(past.x,past.y)>0.031*(1.0+max(film.x,film.y))) { return 0.0; }
        return 1.0;
    }
    if (az< -1.077 || az>1.639 || h>0.781) { return 1.0; }
    float a = wave();
    float tall = 1.0-smoothstep(0.601,1.497,resolution.x/resolution.y);
    float yaw = 0.261+0.191*tall+0.071*sin(a)+0.089*(drift-0.5);
    float pitch = 0.007-0.009*cos(2.0*a)+0.033*tall;
    vec2 yz = turn(vec2(h,cos(az-yaw)),-pitch);
    vec2 point = turn(vec2(sin(az-yaw),yz.x),-0.008*sin(2.0*a));
    vec2 halfFilm = 0.5*resolution/min(resolution.y,resolution.x*1.17);
    vec2 gap = abs(point)*(0.99-0.251*tall)-yz.y*halfFilm;
    if (max(gap.x,gap.y)>0.019*(1.0+max(halfFilm.x,halfFilm.y))) { return 0.0; }
    return 1.0;
}
// Integrate an anvil deck from below. Backlighting uses the distance
// the low sun crosses inside the bank, with a thin transmitted edge.
vec4 bank(float az, float h) {
    vec3 rd = normalize(vec3(sin(az),h,cos(az)));
    float dist = length(sun()-rd);
    float a = wave();
    vec3 flux = vec3(0.131*sin(a),0.059*cos(a),0.171*cos(a+0.71));
    float rayHeight = h+0.317;
    float z = 0.117;
    float trans = 1.0;
    vec3 sum = vec3(0.0);
    float back = exp(-3.71*dist);
    for (int i = 0; i<24; i++) {
        if (trans<0.009 || z>1.67 || h<0.011) { break; }
        vec3 p = vec3(az*(0.757+0.349*z),rayHeight*z-0.351,z);
        float thick = density(p,flux);
        if (thick< -0.107) { z += min(0.116,0.029-0.181*thick); continue; }
        vec2 fine = volumeAt(p*vec3(10.91,17.313,9.893)+flux*2.71);
        float fineD = thick+0.087*(fine.x-0.53);
        float core = smoothstep(-0.031,0.121,fineD);
        float opacity = core*(1.0-smoothstep(1.37,1.671,z))*smoothstep(0.011,0.097,h);
        opacity *= smoothstep(0.013,0.103,dist)*smoothstep(0.03,0.27,clouds);
        if (opacity>0.001) {
            vec3 light = normalize(vec3(-0.14-p.x,0.031,0.491));
            float sampleA = density(p+light*0.071,flux);
            float sampleB = density(p+light*0.213,flux);
            float through = exp(-max(0.0,0.053+sampleA)*11.31-max(0.0,sampleB)*6.37);
            float edge = bell((fineD-0.007)*17.31);
            float key = sat(0.393+2.319*(thick-sampleA)+0.038*fine.y);
            vec3 shade = mix(vec3(0.047,0.071,0.097),vec3(0.151,0.213,0.331),key);
            float chroma = smoothstep(0.091,0.473,h);
            vec3 lightCol = mix(vec3(0.973,0.77,0.57),vec3(0.461,0.541,0.731),chroma);
            vec3 beam = (0.179+0.417*key)*lightCol+vec3(1.137,0.863,0.479)*back;
            vec3 local = shade*(0.757+0.371*fine.x)+through*beam*(0.271+2.313*edge)*sunlight;
            sum += local*trans*opacity;
            trans *= 1.0-opacity;
        }
        z += 0.061;
    }
    return vec4(sum,trans);
}

vec4 draw(vec2 pixel) {
    moved = rigChanged();
    vec2 grid = compass();
    float h = pixel.y/288.0*0.811-0.021;
    float az = (pixel.x-448.0)*grid.x+grid.y;
    az -= 6.28318530718*floor(az/6.28318530718+0.5);
    if (visibleCloud(az,h)<0.5) { return vec4(0.0,0.0,0.0,1.0); }
    vec4 result = bank(az,h);
    float behind = abs(az)-2.9415927;
    if (behind>0.0 && moved) {
        // Behind the shot both ends of the deck run into each other.
        result = mix(result,bank(az-6.28318530718*(2.0*step(0.0,az)-1.0),h),0.5*smoothstep(0.0,0.2,behind));
    }
    return result;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
