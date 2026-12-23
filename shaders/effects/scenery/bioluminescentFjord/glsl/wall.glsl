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
uniform float aurora;
uniform float biolum;
uniform float snow;
uniform float ripples;
uniform float stars;
out vec4 fragColor;

const float TAU = 6.28318530718;

float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

ivec2 cell(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float axisX(float z) {
    float a = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(cell(vec2(i.x,y0))),hash21(cell(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(cell(vec2(i.x,y1))),hash21(cell(vec2(i.x+1.0,y1))),u.x),u.y);
}

// Elevation and distance along the fjord index the walls directly.
// Slabs overhang their talus. Subtract the hanging valleys before
// adding broken granite ribs and their smaller dislocated shelves.
float chine(vec2 q, float n) {
    float h = abs(2.0*mappedNoise(q*vec2(0.249,1.0)*n/24.0,n)-1.0);
    return sq(1.0-h);
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,0.0))*vec2(0.0625,0.025);
    float side = sign(p.x);
    float y = abs(p.x);
    float a = p.y*TAU/24.0;
    vec2 q = vec2(p.x+0.31*sin(2.0*a+0.4*p.x),p.y+0.164*p.x);
    float shoulder = mappedNoise(q*vec2(0.16,0.125),3.0);
    float buttress = chine(q,6.0);
    float ridge = chine(q+vec2(1.3*buttress,0.0),15.0);
    float horn = chine(q*vec2(1.24,1.0),33.0);
    float scree = mappedNoise(vec2(p.x*3.19+horn,p.y*3.0),72.0);
    float grain = mappedNoise(vec2(p.x*9.27,p.y*8.0),192.0);
    float seam = abs(2.0*mappedNoise(vec2(p.x*2.13+0.83*sin(a*4.0)+0.12*grain,p.y*0.5),12.0)-1.0);
    float split = (1.0-smoothstep(0.01,0.14,seam))*0.068;
    float incision = abs(sin(a+2.16*side));
    float trench = exp(-sq(incision*5.7));
    float toe = 5.75+0.84*sin(a+side)+0.47*cos(2.0*a+side);
    float bay = smoothstep(0.18,2.23,y);
    float shoulderX = smoothstep(5.27,13.81,y);
    float fjord = toe+bay*0.98+y*0.265+shoulderX*(0.61+1.41*shoulder);
    float joint = 0.32*smoothstep(0.07,0.29,abs(sin(1.72*p.x+0.41*sin(3.0*a)+scree*0.21)));
    float face = 3.09*shoulder-1.39-1.079*buttress-0.347*ridge-0.241*horn;
    float foot = smoothstep(0.0,1.54,y);
    float width = fjord+mix(0.43,1.0,foot)*face+0.316*trench+split;
    width += (scree-0.5)*0.139+(grain-0.5)*0.061+(joint-0.31)*0.23;
    float notch = 6.56+0.336*y+0.12*sin(0.86*y);
    float basin = smoothstep(0.09,1.24,y)*(1.0-smoothstep(1.72,3.14,y));
    float debris = sq(1.0-abs(2.0*mappedNoise(vec2(p.x*0.697,p.y*1.25),30.0)-1.0));
    width -= (0.19+basin*0.39+0.67*debris)*(1.0-smoothstep(1.6,3.0,y));
    width = mix(width,notch+0.19*(scree-0.5)+0.21*horn,(1.0-smoothstep(0.092,0.37,incision))*0.82*(1.0-smoothstep(4.28,9.91,y)));
    float butt = abs(2.0*mappedNoise(vec2(0.107*p.x+0.047*sin(a*4.0),1.25*p.y+0.21*p.x),30.0)-1.0);
    float ridgeX = 0.42*smoothstep(0.25,0.93,butt)+0.67*(1.0-smoothstep(0.095,0.37,butt));
    width += (ridgeX-0.36)*smoothstep(0.46,5.0,y);
    float lip = 1.0-smoothstep(0.054,0.27,incision);
    width += smoothstep(7.39,13.69,y)*(2.31+1.67*shoulder)+0.655*smoothstep(1.8,4.7,y);
    width = mix(width,7.69-side*axisX(p.y)+0.183*horn+0.256*scree+0.54*smoothstep(5.35,8.2,y),lip*smoothstep(3.01,4.83,y)*(1.0-smoothstep(6.2,8.03,y)));
    // Intersect foliation planes and throw alternating ledges forward.
    float plane = 3.0*a+0.233*p.x+0.14*sin(2.0*a+0.47*p.x);
    float slip = abs(fract((plane*3.0+1.16*side)/TAU+0.04*horn)-0.5);
    float slab = min(0.51,abs(fract(plane/TAU+0.047*ridge)-0.5)*1.22);
    float rail = y+0.42*cos(3.0*a)-0.19*sin(7.0*a-0.43*p.x);
    float shelf = fract(rail*0.69+0.05*grain);
    float seamY = smoothstep(0.46,0.64,shelf)-shelf;
    float schist = 1.38*slab+0.69*slip+0.371*seamY-0.632;
    width += schist*(0.37+0.82*smoothstep(0.0,2.4,y));
    width -= 0.39*smoothstep(2.81,5.1,y)+0.437*smoothstep(1.87,7.5,y);
    width += 0.92*smoothstep(3.54,7.1,y)*smoothstep(0.14,0.66,-side);
    float ribbon = 4.82+0.061*y+0.033*y*y;
    float eroded = ribbon+0.43+0.28*ridge-0.21*slip-0.97*smoothstep(5.83,7.18,y);
    float ravine = 1.0-smoothstep(0.111,0.363,incision);
    float gully = mix(width,eroded-side*axisX(p.y),ravine*(1.0-smoothstep(7.23,9.23,y)));
    width = max(gully,2.71-side*axisX(p.y));
    width += 14.0*smoothstep(13.61,20.0,y);
    return vec4(axisX(p.y)+width*side,shoulder,incision,ridge);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
