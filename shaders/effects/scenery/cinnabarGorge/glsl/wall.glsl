#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float sway;
uniform float altitude;
uniform float sunbeam;
uniform float bounce;
uniform float strata;
uniform float dust;
uniform float shadows;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float bell(float x) { return exp(-x*x); }
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2Z(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(ivec2(vec2(i.x,y0))),hashCell(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hashCell(ivec2(vec2(i.x,y1))),hashCell(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float fbm3Z(vec2 p, float repY) {
    vec2 s = vec2(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
}
float slotCenterX(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 1.313*sin(a)+0.347*cos(2.0*a+0.65)-0.483*sin(3.0*a-0.41)+0.169*cos(5.0*a+0.441);
}

// Hydraulic gouges meet at narrow ribs of more resistant sandstone.
float flute(float phase, float radius) {
    float w = sin(phase);
    return 2.0*(sqrt(w*w+radius*radius)-radius)-1.0;
}
float bank(float side, float y, float z, float a, float shift) {
    float base = mix(1.947,1.269,smoothstep(1.041,5.771,y))+0.58*smoothstep(6.71,9.451,y);
    float h = y+0.13*sin(a*4.0+shift)+0.169*cos(3.0*a+0.371*y);
    float wave = 0.37*h+3.0*a*side+shift;
    float v = 0.731*sin(0.739*h-2.0*a+shift)+0.531*sin(7.0*a+0.361*h);
    float ridge = flute(wave+0.531*v,0.087);
    float ledge = flute(0.731*h+2.0*a+0.73*shift+0.389*cos(wave),0.173);
    float scour = flute(1.871*h+side*2.0*a+0.47*ridge,0.18);
    float groove = fbm3Z(vec2(0.449*h+2.79*shift,z*0.625+0.061*ledge),15.0);
    float beds = noise2Z(vec2(14.21*h+2.71*ledge+0.23*shift,z*2.0),48.0);
    float scallop = 0.763*ridge+0.419*ledge+0.163*scour+0.437*(groove-0.521);
    float width = base+scallop+0.191*sin(5.0*a+0.41*y+shift);
    float inner = mix(0.791,0.273,smoothstep(1.741,5.61,y));
    width = max(inner,width)+0.047*(beds-0.51)*(0.39+strata);
    return width;
}
// One column of the atlas describes both banks at a single elevation.
// A narrow notch in the upper gorge admits the midday shaft.
vec4 draw(vec2 pixel) {
    float y = (pixel.x-0.5)/32.0-0.75;
    float z = (pixel.y-1.0)/48.0;
    float a = z*(TAU/PERIOD_Z);
    float shift = 0.671*sin(0.481*y+a+0.45)+0.419*cos(0.861*y-a*2.0+0.9);
    float lean = smoothstep(0.1,3.819,y)*shift;
    float sx = slotCenterX(z)+lean;
    float lo = sx-bank(-1.0,y,z,a,0.341);
    float hi = sx+bank(1.0,y,z,a,1.967);
    float slit = 0.681+0.371*sin(a*3.0+0.751)+0.227*cos(5.0*a+0.49*y);
    float crown = smoothstep(4.53,7.39,y);
    lo += 0.24*crown;
    hi -= 0.19*crown;
    float cx = (lo+hi)*0.5;
    float span = max(0.231,0.5*(hi-lo)-crown*(0.51-0.31*slit));
    float opening = bell(4.31*sin(a-1.331))*smoothstep(1.13,4.671,y);
    float center = mix(cx,1.381*sin(a)+0.381*cos(2.0*a)+0.691-0.11*y,opening);
    float w = mix(span,max(0.491,span),opening);
    // The river cut a deeper winding channel beneath a more direct
    // fracture. Seen from the trail this leaves a wedge of open sky.
    float aisle = smoothstep(-0.341,0.891,sin(a+0.147));
    float high = smoothstep(2.01,5.93,y)*aisle;
    float spine = 1.307+0.137*cos(4.0*a+0.69*y)+0.113*sin(2.0*a+0.29*y);
    float crest = smoothstep(4.81,7.25,y);
    float flank = sin(2.0*a+1.03);
    float bend = 0.389*sin(7.31*y+4.0*a)+0.431*cos(11.0*a-0.89*y);
    center = mix(center,spine,high);
    w = max(0.279,w-0.817*crest*(1.0-opening));
    w = mix(w,0.547+0.19*bend+0.19*flank*flank,0.711*high*crest);
    float mask = 1.0-smoothstep(0.23,0.59,abs(sin(a-1.31)));
    float targetX = 1.901*sin(a)+0.393-0.131*y;
    center = mix(center,targetX,mask*crest*0.79);
    float split = smoothstep(4.31,7.17,y)*(1.0-mask);
    center += split*(1.0-high)*(0.89*cos(a*4.0+0.77*y)+0.31*flank);
    float knot = smoothstep(0.031,0.27,cos(a-0.31));
    float throat = knot*(1.0-smoothstep(0.241,0.871,abs(sin(a-0.291))));
    float lip = smoothstep(3.17,5.33,y)*(1.0-smoothstep(5.33,7.37,y));
    center -= 1.131*throat*lip;
    w = mix(w,0.437+0.137*bend,throat*lip);
    // A spur projects into the narrowing throat. Height and curvature
    // also govern the shadow on the floor under its lip.
    float spur = smoothstep(2.039,3.57,y)*(1.0-smoothstep(3.81,5.11,y));
    float reach = 1.0-smoothstep(0.361,0.637,abs(sin(a-0.211)));
    float ceiling = 0.79+0.093*cos(9.0*a)+0.079*bend;
    float hiEdge = mix(center+w,min(center+w,ceiling),spur*reach);
    float land = center-w;
    float incised = 0.083*flute(9.0*a+0.27*y+0.119*cos(y*3.731),0.17);
    hiEdge += incised+0.111*flute(4.0*a-0.51*y+0.619,0.071);
    land -= 0.087*flute(10.0*a+0.91*y,0.231);
    float keyhole = bell(6.1*sin(a-1.231));
    float shade = smoothstep(3.79,6.67,y)*(1.0-smoothstep(6.89,8.2,y));
    float spineX = 1.149+0.113*sin(3.0*a+0.77*y);
    float axis = smoothstep(3.1,6.91,y)*smoothstep(0.01,0.531,sin(a-0.11));
    float spanX = 0.571+0.117*sin(2.0*a+1.691*y);
    land = mix(land,min(land,spineX-spanX),axis);
    hiEdge = mix(hiEdge,max(hiEdge,spineX+spanX),axis);
    float brow = 0.79*shade*keyhole;
    hiEdge = mix(hiEdge,min(hiEdge,1.217+0.119*sin(2.67*y+a)),brow);
    // The flash flood left a lower ledge on the inner bank. Its
    // undercut truncates the patch of direct light on the wash.
    float shelf = smoothstep(1.397,3.049,y)*(1.0-smoothstep(3.431,5.93,y));
    float collar = smoothstep(0.85,1.0,cos(a-1.683));
    float brink = 1.829+0.211*cos(7.0*a-0.671*y)+0.171*incised;
    land = mix(land,max(land,brink),0.31*collar*shelf);
    hiEdge = max(hiEdge,land+0.79*shelf*collar);
    float crack = smoothstep(3.3,5.9,y)*smoothstep(-0.67,0.373,sin(a-0.491));
    float tip = 1.33+0.113*cos(a*6.0+0.67*y);
    hiEdge = mix(hiEdge,max(hiEdge,tip+0.591),crack);
    land = mix(land,min(land,tip-0.63),crack);
    float crestLine = smoothstep(2.131,3.19,y)*(1.0-smoothstep(3.27,4.54,y));
    float headland = smoothstep(0.851,0.987,cos(a-2.117))*crestLine;
    float threshold = 1.131+0.231*cos(a*9.0+0.17*y)+0.031*bend;
    hiEdge = mix(hiEdge,min(hiEdge,threshold),headland);
    // Cut back the inside of the first bend. Secondary flutes
    // pick up skylight between the two outcrops downstream.
    float foot = 1.0-smoothstep(2.71,4.81,y);
    float elbow = smoothstep(0.829,0.993,cos(a-0.511));
    float scour = smoothstep(0.871,1.0,cos(a-1.201));
    land -= (0.537*elbow+0.671*scour)*(0.53+0.47*foot);
    float arch = smoothstep(0.941,0.998,cos(a-2.141));
    hiEdge -= 0.67*arch*foot*flute(2.31*a+0.39*y,0.13);
    float notch = smoothstep(1.93,4.63,y)*smoothstep(0.11,0.89,cos(a-2.693));
    float ridgeX = 0.719+0.17*sin(a*3.0+y*0.69);
    hiEdge = mix(hiEdge,max(hiEdge,ridgeX+0.31),notch);
    land = mix(land,min(land,ridgeX-0.411),notch);
    float fin = smoothstep(0.77,0.939,cos(a-1.149))*smoothstep(4.31,6.41,y);
    land += 0.193*fin;
    // Wind-cut cornice over the sunlit bank. The narrow gap
    // behind it keeps the solar footprint off the near path.
    float shell = smoothstep(0.71,0.931,cos(a-1.151))*smoothstep(3.91,5.79,y)*(1.0-smoothstep(6.01,7.03,y));
    float gouge = 1.049+0.273*cos(a*7.0-3.341)+0.061*bend;
    hiEdge = mix(hiEdge,min(hiEdge,gouge),shell);
    float reserve = 0.517+0.511*(1.0-smoothstep(1.76,2.31,y));
    float leftEdge = min(land,hiEdge-reserve);
    return vec4(leftEdge,hiEdge,shift,slit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
