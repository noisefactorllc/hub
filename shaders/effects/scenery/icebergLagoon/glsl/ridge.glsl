#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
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


float swing() {
    if (!rigChanged()) { return 0.0; }
    // Resolve the quarter-turn through the dominant component. The
    // matrix can carry a signed zero exactly on the transverse axis.
    float x = -viewMatrix[0].z;
    float z = viewMatrix[2].z;
    if (abs(x)>abs(z)) { return sign(x)*(1.57079632679-atan(z/abs(x))); }
    if (abs(z)<0.000001) { return 0.0; }
    return atan(x,z);
}

float survey() {
    float pitch = abs(viewMatrix[1].z);
    // A frustum containing the pole needs all longitudes. Overscan
    // the wrap by a texel on either side for the filtered lookups.
    float lens = max(0.0,rigFov()-1.0);
    float pole = pitch+0.235*lens;
    return min(6.31,2.24+1.19*lens+4.07*smoothstep(0.31,0.84,pole));
}

float principal(float a) {
    return a-6.28318530718*floor(a/6.28318530718+0.5);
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

float bell(float x) { return exp(-x*x); }
float phase() { return 6.28318530718*fract(time); }

// Elevation is stored as projected slope along each bearing. Dark bands
// follow the displaced drainage coordinates, splitting around the peaks.
vec4 relief(float u, float v) {
    float az = u+0.011*sin(phase())/(0.51+v);
    vec2 q = vec2(az*(1.19+0.61*v)+0.33,v+0.127*az);
    float ridge = fbm(q*vec2(3.1,6.97));
    float cut = fbm(q*vec2(13.07,26.3));
    float moraine = fbm(q*vec2(73.61,46.71));
    float peak = 1.0-abs(2.0*ridge-1.0);
    float rib = 1.0-abs(2.0*cut-1.0);
    float height = 0.0001+0.045*v+0.019*(ridge-0.5)+0.007*(cut-0.5)+0.002*(moraine-0.5);
    float massif = 0.029*bell((az+0.631)*5.61)+0.009*bell((az-0.509)*5.89);
    float warp = (cut-0.51)*0.043+0.013*(moraine-0.5);
    float horn = sat(1.0-4.41*abs(az+0.524+warp)-2.12*abs(v-0.377));
    float saddle = sat(1.0-6.23*abs(az+0.419+warp)-3.361*abs(v-0.329));
    horn = max(horn,0.913*saddle);
    float shoreCut = fbm(vec2(az*19.7,v*9.1)+vec2(0.37,0.86));
    float crag = 0.48+0.44*shoreCut+0.35*rib;
    float cape = smoothstep(0.479,0.838,az+0.147*warp+0.032*cut)*bell(6.42*(v-0.231+0.042*ridge))*crag;
    float island = sat(1.0-8.713*abs(az+0.026+warp)-4.69*abs(v-0.781));
    float reef = sat(1.0-6.713*abs(az-0.36+warp)-3.77*abs(v-0.863));
    float notch = max(island,reef);
    float cuts = abs(2.0*fbm(q*vec2(42.3,12.1)+vec2(0.81*ridge))-1.0);
    float fins = fbm(q*vec2(101.0,39.1)+vec2(4.0*warp,0.0));
    float spine = smoothstep(0.31,0.83,peak)*smoothstep(0.21,0.78,cut);
    float black = 0.080*horn+0.05*cape+0.027*notch;
    height += 0.007*sin(13.41*az+v*5.371)*sin(4.37*v);
    height += smoothstep(0.71,0.947,v)*(0.004+0.013*ridge);
    float base = min(0.0,(v-0.046)*0.39);
    height += black*(0.34+0.311*ridge+0.19*rib+0.183*cut)+base;
    height += 0.008*bell((v-0.171)*11.0)*(1.0-0.57*cut-0.339*ridge);
    height += smoothstep(0.63,0.83,v)*(-0.0041+massif+0.006*(peak-0.761)+0.003*(moraine-0.59));
    float range = bell((v-0.82)*6.3);
    float rim = 0.032*bell((az+0.688+0.024*sin(22.0*az))*5.3);
    rim += 0.019*bell((az-0.44)*7.0)+0.014*bell((az-0.112)*17.0);
    float flank = smoothstep(0.052,0.142,v);
    float horns = sat(0.11+2.63*black+0.51*range+0.51*horn)*flank;
    float wear = 0.056*(spine-0.48)+0.029*(0.38-cuts)+0.012*(fins-0.53);
    height += horns*wear*0.094;
    height += range*(rim*(0.47+0.36*peak+0.29*cut)+0.0028*rib*rib);
    float lip = 0.0014*sin(az*213.0+v*41.0+5.0*moraine)+0.0022*(fins-0.49);
    height += lip*flank;
    float line = 14.9*v+16.1*az+2.81*sin(9.19*az+2.51*v)+2.31*ridge+0.71*cut;
    float striation = smoothstep(0.471,0.989,cos(line));
    float tongue = smoothstep(-0.53,-0.308,az)*(1.0-smoothstep(0.53,0.71,v));
    float smoothIce = 0.669-0.341*striation+0.213*(rib-0.47);
    float settle = smoothstep(0.051,0.079,height+0.026*(moraine-0.5))*smoothstep(0.489,0.771,v);
    float cover = 1.0-smoothstep(0.012,0.032,black+0.027*(ridge-0.53)+0.037*(cut-0.5));
    float snow = mix(0.083+0.719*settle,smoothIce,sat(0.93*tongue+0.27))*cover;
    snow = mix(snow,smoothIce,sat(0.759+0.16*cut-4.19*v)*(1.0-horn));
    snow += 0.083*ridge;
    float cap = smoothstep(0.066,0.097,height+0.046*(fins-0.52)+0.026*(rib-0.49));
    float icefall = smoothstep(0.25,0.89,spine+0.48*fins+0.16*(1.0-cuts));
    snow = mix(snow,mix(0.071,0.84,cap),smoothstep(0.012,0.054,black));
    snow = mix(snow,0.157+0.591*cap+0.084*icefall,range*0.87);
    snow += 0.17*(fins-0.5)-0.141*cuts;
    float mantle = smoothstep(0.36,0.59,v);
    snow += 0.081*mantle+0.091*tongue;
    height += 0.0047*tongue*(0.61-0.83*striation);
    // The buried ice stream splits round rock outcrops. Its sediment
    // ribbons are carried in the same coordinates as the ablated ice.
    float river = smoothstep(-0.531,-0.271,az+0.157*v-0.042*ridge)*(1.0-smoothstep(0.466,0.795,az+0.17*v));
    float flow = az+0.146*sin(3.8*v+0.531+az*3.4)+0.051*cut+0.017*moraine;
    float bow = flow+0.11*ridge*ridge;
    float medial = min(abs(bow+0.234),abs(bow-0.281+0.132*v));
    float seam = (0.33*bell(26.0*medial)+0.57*bell(103.0*medial))*smoothstep(0.07,0.23,v);
    float crest = bell((v-0.866)*13.0);
    float mesa = 0.016*sat(1.0-9.1*abs(az+0.139+1.13*warp))+0.013*sat(1.0-10.1*abs(az-0.351+1.54*warp));
    mesa += 0.008*bell((az-0.125+warp)*17.0);
    float knobs = mesa*crest*(0.541+0.341*peak+0.586*rib+0.36*(moraine-0.5));
    float serac = 0.081+0.092*cut+0.123*moraine;
    float iceFront = smoothstep(serac,serac+0.026,v);
    float surface = -0.003+0.041*v+(0.0069+0.0043*(fins-0.41))*iceFront+knobs+0.007*(ridge-0.5)+0.0032*(cut-0.5);
    surface += (0.002+0.007*(1.0-smoothstep(0.18,0.43,v)))*(moraine-0.482);
    surface += 0.0024*seam+0.0039*sin(az*12.0+4.0*v)+0.0022*(fins-0.5)*(0.28+crest);
    float white = 0.691-0.386*seam+0.369*(moraine-0.5)-0.655*smoothstep(0.0061,0.017,knobs+0.024*(fins-0.5)+0.021*(ridge-0.49));
    float shade = 0.131*peak+0.811*moraine+0.32*cut+0.47*(fins-0.28);
    shade = mix(shade,0.63+0.14*ridge+0.331*(moraine-0.5)-0.38*seam,river);
    height = mix(height,surface,river);
    snow = mix(snow,white,river);
    float band = 0.246*sin(16.9*az+6.31*v)+0.31*ridge;
    float stream = bell((v-0.37-0.16*band-0.15*az)*18.0);
    snow -= 0.149*stream*river;
    shade *= 1.0-0.199*stream*river;
    height += 0.0033*ridge*stream;
    float terminus = river*bell(9.7*(v-0.23));
    float cracks = noise2(vec2(az*164.0+0.61*ridge,18.0*v+0.64*cut));
    float breakUp = smoothstep(0.42,0.75,cracks+0.18*fins);
    snow += terminus*(0.332*breakUp-0.148);
    shade += terminus*(0.282*breakUp-0.133);
    height += terminus*(0.0054*breakUp-0.0028);
    return vec4(height,snow,shade,river*(1.0-smoothstep(0.47,0.76,v)));
}
vec4 draw(vec2 pixel) {
    float x = principal((pixel.x/1792.0-0.5)*survey()+swing());
    float y = pixel.y/161.0;
    if (abs(x)>2.65) {
        float opposite = x-6.28318530718*sign(x);
        return mix(relief(x,y),relief(opposite,y),smoothstep(2.65,3.63318530718,abs(x)));
    }
    return relief(x,y);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
