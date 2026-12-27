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

float bell(float x) { return exp(-x*x); }
float oval(vec2 p, vec2 c, vec2 r, float a) {
    return (length(turn(p-c,a)/r)-1.0)*min(r.x,r.y);
}
float stroke(vec2 p, vec2 a, vec2 b, float r, float s) {
    vec2 v = b-a;
    float u = sat(dot(p-a,v)/max(0.01,dot(v,v)));
    return length((p-a)-v*u)-mix(r,s,u);
}
float blend(float a, float b, float r) {
    return min(a,b)-0.25*r*sq(sat(1.0-abs(a-b)/r));
}
// A charcoal and iron oxide drawing in local wall coordinates.
// The pigment never moves within the calcite.
vec4 draw(vec2 pixel) {
    vec2 p = pixel*vec2(1100.0/896.0,540.0/448.0);
    float sponge = fbm(p*0.079);
    float scuff = noise2(0.67*p);
    float fleck = noise2(p*1.37);
    p += vec2(sponge-0.5,noise2(p*0.041)-0.5)*11.71+vec2(scuff-0.5,fleck-0.5)*3.1;
    float torso = oval(p,vec2(537.0,301.0),vec2(219.0,96.0),-0.071);
    float hip = oval(p,vec2(349.0,268.0),vec2(111.0,71.0),0.431);
    float rump = oval(p,vec2(298.0,311.0),vec2(83.0,73.0),0.793);
    float shoulder = oval(p,vec2(674.0,292.0),vec2(108.0,103.0),0.71);
    float d = blend(torso,hip,39.0);
    d = blend(d,rump,31.0);
    d = blend(d,shoulder,33.0);
    float poll = stroke(p,vec2(726.0,222.0),vec2(895.0,128.0),74.0,51.0);
    float throat = stroke(p,vec2(721.0,289.0),vec2(820.0,166.0),62.0,69.0);
    d = blend(d,min(throat,poll),63.0);
    float jaw = oval(p,vec2(902.0,142.0),vec2(71.0,53.0),-0.47);
    float nose = stroke(p,vec2(934.0,134.0),vec2(1031.0,206.0),42.0,28.0);
    float lip = stroke(p,vec2(977.0,194.0),vec2(1022.0,228.0),13.0,11.0);
    d = blend(d,blend(jaw,nose,13.0),19.0);
    d = min(d,lip);
    float ear = stroke(p,vec2(899.0,94.0),vec2(918.0,47.0),13.0,1.0);
    ear = min(ear,stroke(p,vec2(882.0,96.0),vec2(861.0,39.0),13.0,1.0));
    d = min(d,ear);
    float fore = stroke(p,vec2(706.0,356.0),vec2(838.0,389.0),36.0,14.0);
    fore = min(fore,stroke(p,vec2(839.0,389.0),vec2(953.0,505.0),13.0,4.0));
    fore = min(fore,stroke(p,vec2(933.0,481.0),vec2(964.0,512.0),9.0,3.0));
    float rear = stroke(p,vec2(311.0,321.0),vec2(241.0,386.0),53.0,21.0);
    rear = min(rear,stroke(p,vec2(241.0,387.0),vec2(169.0,414.0),19.0,11.0));
    rear = min(rear,stroke(p,vec2(171.0,413.0),vec2(97.0,514.0),11.0,3.0));
    d = blend(d,min(fore,rear),21.0);
    float farFore = stroke(p,vec2(719.0,364.0),vec2(851.0,349.0),21.0,11.0);
    farFore = min(farFore,stroke(p,vec2(851.0,349.0),vec2(977.0,469.0),12.0,3.0));
    float farRear = stroke(p,vec2(287.0,331.0),vec2(144.0,379.0),31.0,12.0);
    farRear = min(farRear,stroke(p,vec2(144.0,379.0),vec2(41.0,459.0),13.0,4.0));
    float distant = min(farFore,farRear);
    float maneX = sat((899.0-p.x)/441.0);
    float maneY = 90.0+159.0*sq(maneX)-18.0*sin(maneX*3.91);
    float wave = 9.0*sin(0.034*p.x+0.19*p.y)+3.71*sin(p.x*0.057);
    float mane = abs(p.y-maneY+wave)-59.0*pow(max(0.0,sin(maneX*3.14159)),0.61);
    float tailX = sat((263.0-p.x)/239.0);
    float tailY = 231.0+141.0*tailX-19.0*sin(tailX*3.91);
    float tail = abs(p.y-tailY+wave)-47.0*pow(max(0.0,sin(tailX*3.14159)),0.59);
    float flow = maneY;
    if (p.x<359.0) { flow = tailY; }
    float fibres = noise2(vec2(p.x*0.021,(p.y-flow+0.27*wave)*0.163));
    float brush = smoothstep(0.281,0.781,fibres+0.171*scuff);
    float hair = smoothstep(-2.0,9.0,-min(mane,tail))*brush;
    float ground = 1.0-smoothstep(-2.0,3.0,d);
    float h = 0.63+0.591*sponge+0.21*scuff;
    float red = smoothstep(0.031,0.511,(371.0-p.y)*0.0041+0.91*(sponge-0.461));
    red = max(red,0.471*bell((p.x-317.0)*0.011));
    float stain = ground*(0.079+red*0.87)*h;
    float drag = noise2(vec2(p.x*0.097,p.y*0.19));
    float edge = bell((d+3.1*drag)/(2.31+7.91*sponge));
    float dark = max(edge*sat(0.39+0.63*sponge),hair);
    dark = max(dark,(1.0-smoothstep(0.0,3.1,distant))*(1.0-ground)*0.791);
    dark = max(dark,ground*smoothstep(349.0,443.0,p.y));
    float temple = stroke(p,vec2(923.0,126.0),vec2(951.0,122.0),6.0,2.0);
    float eye = oval(p,vec2(937.0,127.0),vec2(11.0,7.0),0.19);
    float nostril = oval(p,vec2(1037.0,203.0),vec2(9.0,14.0),0.49);
    float mark = min(min(temple,eye),nostril);
    mark = min(mark,stroke(p,vec2(918.0,141.0),vec2(952.0,158.0),6.0,1.0));
    mark = min(mark,stroke(p,vec2(956.0,181.0),vec2(1029.0,224.0),1.0,5.0));
    mark = min(mark,stroke(p,vec2(857.0,133.0),vec2(817.0,174.0),6.0,2.0));
    mark = min(mark,stroke(p,vec2(343.0,349.0),vec2(403.0,288.0),6.0,1.0));
    float sweep = stroke(p,vec2(737.0,273.0),vec2(784.0,189.0),1.0,4.0);
    sweep = min(sweep,stroke(p,vec2(404.0,216.0),vec2(487.0,205.0),2.0,5.0));
    sweep = min(sweep,stroke(p,vec2(285.0,291.0),vec2(262.0,322.0),7.7,1.0));
    sweep = min(sweep,stroke(p,vec2(704.0,307.0),vec2(687.0,349.0),1.0,4.0));
    dark = max(dark,0.691*(1.0-smoothstep(-2.0,1.0,sweep)));
    float pigment = max(max(1.0-smoothstep(-3.0,2.0,mark),dark),1.0-smoothstep(-7.0,1.0,ear));
    float worn = smoothstep(0.171,0.531,0.43*fleck+0.511*scuff+0.271*sponge);
    return vec4(stain*worn,pigment*worn,ground*worn,1.0)*ochre;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
