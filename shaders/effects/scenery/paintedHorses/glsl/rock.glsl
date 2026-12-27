#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float ochre;
uniform float torch;
uniform float karst;
uniform float skylight;
uniform float embers;
uniform float pools;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float bell(float x) { return exp(-x*x); }
float cellAt(float x, float d) { return (fract(x/d+0.5)-0.5)*d; }
float tile(vec2 p, float size) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-floor(l/size)*size;
    vec2 b = a+vec2(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
float mineral(vec2 p, float size) {
    vec2 v = vec2(p*size/12.0);
    return 0.53*tile(v,size)+0.27*tile(v*2.0,size*2.0)+0.139*tile(v*4.0,size*4.0)+0.061*tile(v*8.0,size*8.0);
}

// The blue light and the ceiling share the same broken limestone opening.
vec2 rift(float z) {
    float t = z*0.5235987756;
    float fault = tile(vec2(1.0,z*2.0),24.0)-0.5;
    float lip = tile(vec2(13.0,z*7.0),84.0)-0.5;
    float mid = 0.497+0.137*sin(2.0*t+0.4)+0.11*cos(3.0*t)+0.127*fault;
    float span = 0.391+0.177*sin(t*4.0)+0.101*cos(t*7.0)+0.113*lip;
    return vec2(mid,max(0.063,span));
}
float fissure(vec2 p) {
    vec2 split = rift(p.y);
    return split.y-abs(p.x-split.x);
}
// The fracture planes vary by block, then smaller angular stones fill
// the gaps. Neighbouring blocks own a disjoint, inset footprint.
float blockHeight(vec2 st, float rate, float repeatZ) {
    vec2 uv = st*rate;
    vec2 i = floor(uv);
    i.y -= repeatZ*floor(i.y/repeatZ);
    float a = hashCell(ivec2(i));
    float b = hashCell(ivec2(i+vec2(117.0,31.0)));
    float c = hashCell(ivec2(i+vec2(83.0,97.0)));
    vec2 q = turn(fract(uv)-vec2(0.5)-0.129*(vec2(a,b)-vec2(0.5)),c*6.2831853);
    float edge = max(abs(q.x),abs(q.y)*1.239);
    edge = max(edge,abs(q.y-0.71*q.x)*0.913);
    edge = max(edge,abs(0.71*q.y+q.x)*0.833);
    float top = 0.583+q.y*(b-0.5)+q.x*(a-0.5);
    return max(0.0,min(top,1.93-4.919*edge))*(0.371+0.791*b);
}
// Periodic distances along the wall and roof axes. All four faces
// store an upper bound in their own inward normal coordinates.
vec4 draw(vec2 pixel) {
    float z = floor(pixel.y)/64.0;
    float y = floor(pixel.x)/64.0;
    float x = y-3.75;
    vec2 p = vec2(y,z);
    float ebb = mineral(p,3.0);
    float fold = mineral(p+vec2(0.0,ebb),11.0);
    vec2 q = p+vec2(0.237*fold,0.27*ebb);
    float fracture = abs(mineral(q,21.0)-0.471);
    float grit = mineral(q,91.0);
    float strength = 0.571+0.671*karst;
    float grain = 0.779*ebb+0.311*fold+0.283*fracture+0.077*grit;
    float t = z*0.5235987756;
    float lip = 0.467+0.113*sin(t*3.0)+0.147*ebb+0.101*fold+0.073*sin(t*7.0+2.39*ebb);
    float apron = 1.0-smoothstep(0.117,0.903,y);
    float face = smoothstep(2.897,4.417,y);
    float root = bell((y-lip)*6.11);
    float drip = pow(tile(vec2(0.61*y+0.19*fold,11.0*z+ebb),132.0),3.7);
    float flute = tile(vec2(y*1.97,24.0*z+0.431*fold),288.0);
    float sag = lip-y+0.041*drip;
    float beak = smoothstep(-0.13,0.019,sag)*(1.0-smoothstep(0.164,0.413,sag-0.289*drip));
    float slot = z*12.0+0.191*fold+0.367*sin(t*13.0+0.7*y)+0.57*sin(t*4.0+1.791*ebb);
    float dripId = hashCell(ivec2(vec2(floor(slot),37.0)));
    float lengthY = 0.063+0.359*dripId;
    float dent = abs(fract(slot)-0.5);
    float ribs = (0.107+0.081*drip+0.04*flute)*beak;
    float fangs = sat((lip-y)/lengthY);
    float rack = smoothstep(-0.169,0.041,lip-y)*(1.0-smoothstep(0.613,1.0,fangs));
    float width = (0.417+0.171*dripId)*(1.0-0.831*fangs);
    ribs += (0.043+0.207*fold)*smoothstep(0.237,0.639,dripId+0.31*drip)*rack*sqrt(max(0.0,1.0-sq(dent/width)));
    float ledge = (0.243*apron+0.169*root+0.093*bell((y-0.311)*14.71))*(0.173+1.47*fold+0.191*drip);
    float wall = 3.857-strength*(grain+ledge+ribs+face*(0.37+0.901*fold+0.291*drip));
    wall += 0.231*bell(cellAt(z-7.1,12.0)*0.73);
    wall = mix(wall,max(2.831,wall),smoothstep(2.371,2.931,y));
    float left = -3.37+strength*(grain+0.617*drip+0.517*face);
    vec2 st = vec2(x,z);
    float lumps = mineral(st,16.0);
    float slab = tile(st*2.25,27.0);
    float rocks = smoothstep(0.479,0.781,slab+0.211*lumps);
    float bank = 1.0-smoothstep(-0.391,0.971,x+0.181*cos(3.0*t));
    float rubble = 0.301*bank+0.437*rocks+0.169*grit+0.119*fracture;
    float bed = -0.467+0.247*lumps+strength*(0.533*rubble);
    float tower = tile(st*3.25,39.0);
    vec2 loose = st+vec2(0.071*fold,0.171*ebb);
    float slabCap = blockHeight(loose,1.25,15.0);
    float cobbles = blockHeight(loose+vec2(0.531,2.131),2.75,33.0);
    float strand = 1.0-smoothstep(0.231,1.291,x+0.231*sin(3.0*t));
    bed += bank*(0.081*ebb+0.117*pow(tower,8.0));
    bed += max(0.491*slabCap,0.219*cobbles)*(0.319+0.811*strand);
    bed += 0.311*cobbles*smoothstep(1.631,2.39,x);
    // Fractures follow the same bedding at either side of the skylight.
    float seamRock = tile(vec2(2.53*x+fold,z*2.25+0.73*slab),27.0);
    float rawLip = tile(vec2(4.71*x+fold,z*11.0+0.81*seamRock),132.0);
    float gap = fissure(st)+0.237*(seamRock-0.53)+0.151*(lumps-0.47)+0.087*(rawLip-0.51)+0.283;
    float roof = 4.791-strength*(1.213*ebb+0.431*fold+0.237*grit);
    roof += 1.861*smoothstep(-0.771,0.239,gap);
    float teeth = pow(tile(st*5.5,66.0),6.7);
    float curtain = tile(vec2(x*1.13+fold*0.311,13.0*z),156.0);
    float strip = bell((x-1.271-0.193*cos(t*5.0))*2.91);
    roof -= (0.331+1.131*karst)*teeth+strip*(0.617+1.237*pow(curtain,3.0));
    float bridge = smoothstep(0.83,1.601,x-0.151*ebb+0.439*(seamRock-0.57)+0.23*(fold-0.57));
    roof = mix(roof,min(roof,3.157+0.231*fold-0.191*curtain),bridge);
    float u = z*4.0;
    float salt = hashCell(ivec2(vec2(floor(u),19.0)));
    float reach = hashCell(ivec2(vec2(floor(u),71.0)));
    float seam = 1.37+0.231*cos(3.0*t)+0.239*salt;
    vec2 dist = vec2(x-seam,0.25*(fract(u)-0.5));
    float spike = sat(length(dist)/0.117);
    float base = 2.313+0.771*reach;
    float tip = base+(0.91+0.211*salt)*sqrt(spike)+0.271*spike+0.037*grit;
    roof = min(roof,mix(tip,roof,smoothstep(0.53,0.97,spike)));
    float notch = gap-0.053+0.081*(curtain-0.53);
    roof = mix(roof,6.7,smoothstep(-0.413+0.311*fold,0.211-0.113*grit,notch));
    roof += 0.391*(lumps-0.47)+0.271*(slab-0.47);
    float arch = bell((x-0.071-0.093*cos(t*5.0))*1.791);
    float curtainId = floor(x*8.0);
    float frost = hashCell(ivec2(vec2(curtainId,113.0)));
    float point = sq(1.0-abs(2.0*fract(x*8.0)-1.0));
    float archZ = bell(cellAt(z-10.791+0.213*x,12.0)*2.197);
    roof = min(roof,6.711-(3.441+1.09*point*frost)*arch*archZ);
    float lobe = bell((x-1.153-0.219*sin(3.0*t))*4.731);
    float fall = 0.61+0.337*cos(t*2.0+0.37);
    float fluteId = floor(z*6.0);
    float luck = hashCell(ivec2(vec2(fluteId,17.0)));
    float needle = sq(1.0-abs(2.0*fract(z*6.0)-1.0));
    roof -= (0.91+1.631*needle*luck)*lobe*fall*(1.0-smoothstep(-0.173,0.041,gap));
    // Along the lip, taper limestone pendants over uneven ledges.
    float row = 3.0*z+0.31*slab+0.27*fold;
    float rank = hashCell(ivec2(vec2(37.0,cellAt(floor(row),36.0))));
    float pendant = max(0.0,1.0-length(vec2(3.3*(gap+0.11),2.03*(fract(row)-0.5))));
    roof -= (1.63+1.473*rank)*pendant*pendant+0.247*seamRock*rawLip;
    // Drip curtains grow under cross joints on either side of the split.
    float blade = 6.0*x+0.319*fold+0.531*seamRock+0.43*slab;
    float rootId = hashCell(ivec2(vec2(floor(blade),71.0)));
    float wick = abs(fract(blade)*2.0-1.0);
    float tipDrop = 0.823*(1.0-sqrt(wick))*(0.19+0.939*rootId);
    float hold = 1.131*smoothstep(0.11,0.63,abs(x-0.247));
    float bridgeZ = cellAt(z+0.191*slab-0.317*x-0.167*x*x,6.0);
    float throat = bell(bridgeZ*(2.777+1.37*rootId));
    float apronZ = 1.0-smoothstep(0.1,0.931,abs(bridgeZ));
    float coping = 4.481-0.79*hold-0.191*grit-0.991*(fold-0.53)-1.117*tipDrop+0.119*sin(17.31*x);
    roof = min(roof,mix(7.109,coping,throat*(0.719+0.281*apronZ)));
    // Let the tip approach the lower clearance asymptotically. A hard
    // clamp cuts the whole curtain flat at the same elevation.
    float ridge = 8.0*x+0.71*fold+0.19*sin(4.31*x+3.0*t);
    float dripLine = 7.0*z+0.53*slab+0.281*ebb;
    float distanceTip = length(fract(vec2(ridge,dripLine))-vec2(0.5));
    float taper = 1.0-smoothstep(0.0,0.511,distanceTip);
    float rise = max(0.0,3.041-roof);
    float upperBed = smoothstep(0.0,0.631,rise);
    float baseDrop = 2.417+0.257*curtain+0.189*slab-0.231*taper;
    roof = mix(roof,baseDrop+(3.041-baseDrop)*exp(-1.319*rise),upperBed);
    float spikeId = floor(z*1.5);
    float k = hashCell(ivec2(vec2(73.0,spikeId)));
    float spire = length(vec2(x+1.167+0.083*sin(t*2.0),0.667*(fract(z*1.5)-0.5)));
    float knob = max(0.0,1.0-4.717*spire);
    bed += sq(knob)*k*0.217;
    bed += (0.033*(rawLip-0.5)+0.087*abs(lumps-0.47)+0.037*(grit-0.5))*strand;
    if (bed>0.541) { bed = 0.541+0.357*(1.0-exp(-2.79*(bed-0.541))); }
    bed += pow(knob,1.17)*(0.441+0.559*k)*(1.039+0.213*grit);
    return vec4(-clamp(wall,1.113,4.121),bed,-max(2.179,roof),clamp(left,-3.611,-1.117));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
