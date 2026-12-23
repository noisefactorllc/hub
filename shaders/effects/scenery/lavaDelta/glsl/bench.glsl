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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }
float sat(float a) { return clamp(a,0.0,1.0); }

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cycle(float s) { return 24.0*fract(s/24.0+0.5)-12.0; }
float cp(float q) { return 6.28318530718*fract(q/24.0); }

float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}
float weather(vec2 p, float size) {
    vec2 k = vec2(size);
    vec2 u = p*(size/24.0);
    return tile(u,k)*0.549+tile(u*2.0,k*2.0)*0.271+tile(u*4.0,k*4.0)*0.131+tile(u*8.0,k*8.0)*0.049;
}
float coastline(float z) {
    float a = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(384.0,0.0))/40.0;
    float t = wave();
    float x = p.x;
    float z = p.y;
    float grit = weather(p,53.0);
    float buckle = weather(p,11.0);
    float rock = weather(p,27.0);
    float edge = coastline(z)-x+0.671*(buckle-0.511)+0.461*(rock-0.51);
    // The brittle shoreline sheds chunks on the ocean side. The
    // broken foot slopes into the surf below the steep upper scarp.
    float apron = (0.11+0.39*buckle)*smoothstep(0.217,0.611,grit);
    float cliff = edge+0.267*(grit-0.491)+0.127*(rock-0.53);
    float shore = 0.57*smoothstep(-0.541-apron,0.191,cliff)+0.43*smoothstep(-0.17,0.21,cliff);
    float drop = smoothstep(-0.73,0.09,edge+0.071*(grit-0.471));
    float tube = 0.0;
    float axis = 0.0;
    float inside = 100.0;
    for (int i = 0; i < 4; i++) {
        float side = float(i);
        float cluster = floor(side*0.5);
        float alt = fract(side*0.5)*2.0;
        float base = 4.211+cluster*12.0+alt*4.211;
        float offset = 0.591*sin(x*1.331+side*3.21)+0.137*sin(x*2.971+1.3)+0.63*(rock-0.5)+0.147*(grit-0.5);
        float dz = cycle(z-base+x*(0.773-alt*0.211)+offset);
        float width = 0.39+0.617*buckle+0.213*cos(x*2.171+3.19*side)+0.071*sin(t*2.0+side);
        float across = abs(dz)/max(0.13,width);
        if (across < inside) {
            inside = across;
            axis = dz;
            tube = x+0.373*side;
        }
    }
    float u = sat(inside);
    float river = 1.0-smoothstep(0.71,1.07,inside+1.211*(grit-0.5)+0.37*(rock-0.49));
    float path = tube+(1.0-drop)*1.77;
    float run = 2.0*fract(time);
    float shear = 0.237*sin(1.731*path+3.71*axis-t*3.0);
    vec2 advect = vec2(1.137*path-run+0.111*u+shear,axis*5.91+0.49*buckle+0.21*grit+0.473*sin(1.31*x+0.91*axis-2.0*t));
    float raft = tile(advect,vec2(2.0,31.0));
    float streak = tile(advect*vec2(3.0,3.7),vec2(6.0,127.0));
    float flame = tile(advect*vec2(7.0,11.7),vec2(14.0,371.0));
    float swirl = tile(p*0.625+vec2(0.731*buckle,0.131*rock),vec2(15.0));
    // Cold lobes twist round the slower heart of each flow.
    vec2 cell = vec2((p.x+0.73)/2.61,p.y/3.0+0.411);
    vec2 curl = fract(cell)-vec2(0.5);
    float pol = sin(floor(cell.x)*7.933+floor(cell.y)*3.14159265);
    float spin = (1.0-smoothstep(0.04,0.49,length(curl)))*(2.673+0.871*pol);
    float ca = cos(spin);
    float sa = sin(spin);
    vec2 v = (vec2(ca*curl.x-sa*curl.y,sa*curl.x+ca*curl.y)-curl)*vec2(2.61,3.0);
    vec2 bent = p+v;
    float rope = 4.73*bent.x+cp(bent.y)*51.0+6.33*swirl+1.79*buckle+0.871*rock;
    float phase = rope+0.393*sin(1.713*x+3.0*rock);
    float fold = sqrt(0.0001+abs(sin(phase)));
    float seam = bell(6.17*sin(phase))*smoothstep(0.42,0.677,buckle*0.581+grit*0.627);
    float fissure = sat(1.0-fold*1.711);
    float body = 1.571+0.071*max(0.0,-x)+0.79*(buckle-0.491)+0.37*(rock-0.439)+0.061*(grit-0.5);
    float y = body+(0.091+0.047*swirl)*(fold-0.51)+0.0067*sin(phase*6.0+rock*2.731);
    y += 0.057*(grit-0.517)+0.117*(rock-0.437);
    float flow = 1.567+0.083*max(-x,0.0)+0.141*(buckle-0.5)+0.071*(raft+streak-0.89);
    float bank = 1.0-smoothstep(0.93,1.731,inside);
    y = mix(y,flow+0.049*u*u,bank*(0.47+0.531*river));
    y = mix(-1.07,y,mix(shore,drop,river));
    float molten = smoothstep(0.211,0.69,0.39*raft+0.41*streak+0.29*flame+0.131*(1.0-u));
    float veins = fissure*(0.37+0.57*bank)*smoothstep(0.25,0.611,grit);
    float broken = smoothstep(0.331,0.591,raft*0.61+streak*0.39+0.089*(1.0-drop));
    float ribbon = bell((broken-0.63)*6.71);
    float heat = 0.061+(0.241+0.617*molten)*broken+0.317*ribbon+0.21*(1.0-shore);
    float crack = smoothstep(0.01,0.57,drop)*bell((inside-1.11+0.21*grit)*17.1)*0.461;
    float threads = (1.0-smoothstep(0.071,0.271,abs(streak-0.43)))*flame;
    float rafts = tile(vec2(1.5*advect.x+0.731*buckle+0.213*grit,advect.y*1.121+1.131*raft+0.491*shear+0.273*rock),vec2(3.0,43.0));
    float skin = smoothstep(0.491,0.813,0.571*rafts+0.353*raft+0.191*streak+0.173*grit);
    float shell = skin*smoothstep(0.291,0.973,drop)*river;
    float baked = 1.0-0.973*sq(shell);
    y += 0.031*shell;
    float warmth = max(max(veins,crack),river*(0.063+0.87*heat+0.367*threads)*baked);
    warmth += 0.099*seam*(1.0-river)*smoothstep(0.21,0.731,swirl);
    return vec4(y,warmth*max(smoothstep(-0.019,0.443,edge),river),edge,river);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
