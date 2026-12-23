#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float glide;
uniform float altitude;
uniform float sunrise;
uniform float mist;
uniform float ripples;
uniform float foliage;
uniform float clouds;
uniform float shimmer;
out vec4 fragColor;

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

float aperture;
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

float season() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = season();
    return vec3(3.71*(glide-0.5)+0.27*sin(t),7.231+1.97*(altitude-0.5)+0.107*cos(t),0.0);
}
vec3 station() {
    if (!rigChanged()) { return camera(); }
    return rigOrigin(camera(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),10.0);
}

float bell(float a) { return exp(-a*a); }
float hills(vec2 q) {
    float a = noise2(q);
    vec2 v = vec2(q.x*1.623+q.y*1.217,q.x*1.217-q.y*1.623);
    float b = noise2(v+vec2(7.1,11.9));
    float c = noise2(q*4.139+vec2(3.81,2.93));
    float d = noise2(v*4.133+vec2(17.73,3.71));
    return 0.521*a+0.271*b+0.139*c+0.069*d;
}

float terrace() { return 0.147; }
float fold(float z) {
    if (z>=2.4) { return z; }
    float back = abs(z);
    if (back<2.4) { back = 1.2+back*back/4.8; }
    return mix(z,back,aperture);
}
float orchard(vec2 p) {
    vec2 bank = vec2(p.x,fold(p.y));
    float shoulder = length((bank-vec2(-8.189,9.359))*vec2(0.269,0.371));
    float divide = length((bank-vec2(-4.511,15.931))*vec2(0.531,0.401));
    float ridge = length((bank-vec2(10.119,14.171))*vec2(0.351,0.459));
    float c = min(shoulder,min(divide,ridge));
    float forest = abs(bank.y-53.27-3.37*sin(0.371*p.x))*0.379;
    forest = min(forest,abs(bank.y-34.11-0.17*p.x)*0.419);
    float v = noise2(p*1.81)-0.5;
    return 1.0-smoothstep(0.911,1.037,min(c,forest)+0.219*v);
}

// The foreground spur separates two tributaries. Farther upstream a
// second ridge catches the light across a shadowed bend of the gorge.
float highland(vec2 p) {
    float x = p.x;
    float z = fold(p.y);
    vec2 st = p*vec2(0.199,0.177);
    float slow = noise2(st*0.671+vec2(-31.1,7.871))-0.5;
    float meander = noise2(st*1.3+vec2(9.191,0.631))-0.5;
    float ox = x+0.411*slow+0.231*meander+0.171*sin(z*0.891+0.411*x);
    float oz = z-0.517*meander-0.251*sin(x*1.27-z*0.361);
    float rise = smoothstep(3.7,15.1,z);
    float bend = (ox+5.81-0.061*oz-0.31*sin(z));
    float drawdown = 1.27*bell(bend/2.717)*rise;
    float contour = 5.13-0.163*oz+0.18*slow+0.081*meander+0.031*sin(oz*1.39+0.613*ox)+0.013*sin(2.61*ox-1.837*oz);
    float spur = 1.91*bell((ox-4.311-0.143*oz-0.47*sin(0.481*oz))/6.589)*bell((oz-15.31)/7.719);
    float west = 1.381*bell((ox+19.13-0.217*oz)/7.71)*bell((oz-17.27)/11.31);
    float field = contour+spur+west-drawdown-0.173;
    field -= 0.319*bell((ox+0.617*oz-7.11)/2.737)*bell((oz-11.17)/4.771);
    vec2 delta = vec2(ox-4.11-0.221*(oz-14.3)+0.571*sin(oz*0.7),oz-14.3);
    float flank = 4.431-0.217*length(delta*vec2(1.197,0.69))+0.161*delta.x;
    flank += 0.159*slow+0.087*meander+0.021*sin(oz*1.39+0.613*ox)+0.011*sin(2.61*ox-1.837*oz);
    flank -= 0.37*bell((ox-1.27+0.231*(oz-14.3))/2.619)*bell((oz-8.3)/3.43);
    field = mix(field,flank,smoothstep(-8.9,0.19,ox-0.317+0.127*oz)*(1.0-smoothstep(15.0,19.0,z)));
    float rest = 1.0-smoothstep(0.53,1.671,length((p-vec2(3.97,14.3))*vec2(0.931,1.11)));
    field = mix(min(field,4.329),4.351,rest);
    // Vary the cut spacing before quantisation. The derivative with
    // respect to elevation stays positive, preserving the uphill order.
    float stagger = 0.077*sin(field*7.793+0.311*ox-0.139*oz)+0.021*sin(field*11.33-0.391*ox);
    return field+0.173*orchard(p)+stagger*(1.0-rest)*smoothstep(0.0,0.173,4.351-field);
}
float spread(vec2 p) {
    if (!rigChanged()) { return p.y; }
    return mix(p.y,length(p),aperture);
}
float upland(vec2 p) {
    float z = spread(p);
    float x = p.x;
    float crest = 0.0;
    if (z>71.0) {
        float slope = abs(x/z+0.051);
        float peak = 0.027+0.139*smoothstep(0.11,1.09,slope);
        float fog = hills(p*0.013);
        crest = (peak+0.11*(fog-0.539)+0.031*(hills(p*0.047)-0.5))*z;
        if (z>=171.0) { return crest; }
    }
    float r = sin(z*0.069+1.911);
    float gorge = (x-0.227*z-5.117*r)/(12.11+z*0.271);
    float high = hills(p*vec2(0.021,0.033));
    float shelf = -2.371+0.039*z+0.097*abs(x)-4.91*bell(gorge*1.419);
    shelf += 4.79*(high-0.53)+0.671*(noise2(p*0.151)-0.5)+0.091*(noise2(p*0.379)-0.5);
    shelf += 1.91*sin(z*0.153+0.081*x+high);
    shelf -= 1.937*bell((z-38.0)*0.091);
    float inner = 0.517-0.169*(z-25.0)-0.14*x;
    inner += (high-0.5)*2.17+0.49*(noise2(p*0.131)-0.5)+0.17*(noise2(p*0.331)-0.5);
    float join = smoothstep(-25.0,5.0,x+0.197*z-0.45*(z-29.0));
    shelf = mix(inner,shelf,max(join,smoothstep(39.0,51.0,z)));
    return mix(shelf,crest,smoothstep(71.0,171.0,z));
}
float surface(vec2 p) {
    float rangeZ = spread(p);
    if (rangeZ<18.7) { return highland(p); }
    if (rangeZ>35.0) { return upland(p); }
    return mix(highland(p),upland(p),smoothstep(18.7,34.9,rangeZ));
}
// Root positions are world coordinates. Keep rice in narrow plantings
// on the flats and let the taller wild sedge overhang the paddy rim.
vec4 draw(vec2 pixel) {
    aperture = leaving();
    vec2 ind = floor(pixel);
    if (!rigChanged() && ind.y>=192.0) { return vec4(0.0); }
    if (rigChanged()) {
        ind += floor((station().xz-vec2(0.0,3.81))/vec2(0.061,0.063))-vec2(0.0,256.0);
    }
    float a = hashCell(ivec2(ind));
    float b = hashCell(ivec2(ind+vec2(33.0,127.0)));
    float x = (ind.x-255.5)*0.061+0.013*sin(ind.y*31.713);
    float z = 3.81+ind.y*0.063;
    if (aperture==1.0) {
        vec2 offset = vec2(x,z)-station().xz;
        if (dot(offset,offset)>15.31*15.31) { return vec4(0.0); }
    }
    vec2 p = vec2(x,z);
    float v = surface(p)/terrace();
    float wet = fract(v);
    float verge = orchard(p);
    float crown = (1.0-smoothstep(0.031,0.223,wet))*0.941;
    float wild = max(verge,crown);
    float h = (0.061+0.151*b*b)*(0.537+0.91*foliage);
    float vigor = smoothstep(0.153,0.781,noise2(p*1.53)+0.317*a);
    float height = 0.0001+h*wild*vigor;
    float level = floor(v);
    float line = x+0.631*z+0.211*sin(1.317*z)+hashCell(ivec2(vec2(level,71.1)))*3.81;
    float patchId = floor(line*0.219+0.5);
    float field = hashCell(ivec2(vec2(patchId,level)));
    float row = (z+(0.231+0.5*field)*x+0.119*sin(x*2.31))*5.31;
    if (field>0.617 && abs(fract(row)-0.5)<0.173 && a>0.21) {
        height += 0.049*(0.49+0.81*b)*smoothstep(0.13,0.79,vigor)*(1.0-smoothstep(6.3,10.71,z));
    }
    float lineZ = fold(z);
    float track = x+7.49-0.53*(lineZ-9.1)+0.351*sin(lineZ*1.97);
    if (abs(track)<0.11 && lineZ<11.81) { height *= 0.19; }
    float sway = 0.007*sin(season()*2.0+1.17*x+z)+0.013*(a-0.5);
    return vec4(floor(v)*terrace(),height,sway,a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
