#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

// A sprig in local coordinates. Each whorl has its own orientation,
// keel, folded wings and raised standard, with tighter buds at the tip.
// Store premultiplied coverage so the finest edges can be filtered.
vec4 raceme(vec2 pos, float seed) {
    float u = pos.y;
    float axis = 0.013*sin((5.1+0.23*seed)*u+seed)+(0.007+0.019*fract(seed*0.41))*sin(4.1*u+seed*5.71);
    vec2 p = vec2(pos.x-axis*smoothstep(0.0,0.137,u),pos.y);
    float s = 1.0-smoothstep(0.0017,0.006,abs(p.x));
    vec4 best = vec4(vec3(0.046,0.029,0.011),1.0)*s*(1.0-smoothstep(0.89,0.95,u));
    float h = -1.4;
    float tier = floor((u-0.069)/0.01439+0.5);
    for (int j = -5; j < 6; j++) {
        float idx = tier+float(j);
        if (idx<1.0 || idx>61.0) { continue; }
        float a = hashCell(ivec2(vec2(idx,seed)));
        float b = hashCell(ivec2(vec2(idx+131.0,seed)));
        float ang = 2.4*idx+seed*1.7+0.41*b;
        float y = 0.069+idx*0.01439+0.014*(a-0.5);
        float mass = (1.0-0.97*pow(y,1.237+0.671*fract(0.317*seed)))*smoothstep(0.012,0.165,y);
        float x = (0.049+0.045*a)*mass*cos(ang);
        float r = (0.010+0.027*mass)*(0.87+0.39*b);
        vec2 stalk = vec2(x,0.029);
        vec2 foot = p-vec2(0.0,y-0.029);
        float nearStalk = length(foot-stalk*sat(dot(foot,stalk)/dot(stalk,stalk)));
        float branch = (1.0-smoothstep(0.0003,0.0027,nearStalk))*(1.0-best.w);
        best += vec4(0.051,0.043,0.012,1.0)*branch;
        vec2 q = (p-vec2(x,y))/r;
        q.x /= 0.49+0.58*abs(sin(ang));
        if (dot(q,q)>2.37) { continue; }
        vec2 v = turn(q,0.973*cos(ang)+1.19*(b-0.5));
        float cup = v.y+0.31-0.17*sq(v.x);
        cup -= 0.33*exp(-19.0*sq(v.x));
        float broad = length(vec2(v.x*(1.0+0.32*y),1.931*cup));
        float wing = length(vec2((abs(v.x)-0.317+0.217*v.y)*2.37,1.91*(v.y-0.19)));
        float keel = length(vec2(3.41*v.x,1.63*(v.y-0.47)));
        float shape = min(min(wing,keel),broad);
        if (shape>1.081) { continue; }
        float depth = 0.71*sin(ang)+0.47*(1.0-shape)+0.33*b-0.069*v.y;
        if (depth<=h) { continue; }
        float lip = smoothstep(0.77,1.0,shape);
        float crease = 0.19*exp(-9.1*abs(wing-1.0))+0.09*exp(-11.3*abs(keel-1.0));
        float light = max(0.11,0.71+0.31*v.x-0.31*v.y-crease+0.58*lip);
        float veins = 0.019*cos(31.0*v.x/(1.31+abs(v.y)));
        float throat = exp(-31.0*dot(v,v));
        light *= 0.83+0.34*smoothstep(-0.11,0.25,-v.y);
        light += 0.22*smoothstep(0.53,0.97,1.0-abs(wing-0.473))*step(wing,broad);
        vec3 petalsLit = mix(vec3(0.101,0.042,0.127),vec3(0.45,0.337,0.421),sat(0.19+0.57*a+0.23*cup));
        petalsLit *= (light+veins)*(0.697+0.41*b+0.38*depth);
        petalsLit += vec3(0.337,0.201,0.079)*throat*step(0.69,b);
        petalsLit += vec3(0.027,0.019,0.032)*sq(lip)*(0.23+0.77*b);
        float alpha = 1.0-smoothstep(0.907,1.079,shape);
        best = vec4(petalsLit,1.0)*alpha+best*(1.0-alpha);
        h = depth;
    }
    return best*(1.0-smoothstep(0.127,0.138,abs(pos.x)));
}

// Odd-pinnate leaf with a raised midrib and serrated leaflets.
// Assemble the fan from branches with different roll and foreshortening.
vec4 leaflet(vec2 p, float seed) {
    float x = p.x+0.041*sin(4.31*p.y+seed);
    float side = 2.0*step(0.0,x)-1.0;
    float rib = abs(x)*1.071;
    float stem = (1.0-smoothstep(0.002,0.007,rib))*(1.0-smoothstep(0.81,0.843,p.y));
    vec4 col = vec4(0.109,0.079,0.021,1.0)*stem;
    float coord = p.y-0.531*rib;
    float j = clamp(floor(7.1*coord),0.0,5.0);
    float a = hashCell(ivec2(vec2(j+side*7.0,seed)));
    float span = 0.27+0.063*a-0.029*j;
    float f = (rib-0.003)/span;
    float v = coord-(j+0.711)*0.14+0.027*sin(f*3.1+seed+j*0.53);
    if (p.y>0.771 && rib<0.063) { v=x; f=(p.y-0.747)*4.13; }
    float vein = abs(v);
    float d = vein-0.053*sqrt(sat(f*(1.0-f)*4.0))*(1.297-0.71*f+0.047*sin(f*71.0));
    d = max(d,max(-f,f-1.0)*0.17);
    float coverage = 1.0-smoothstep(-0.004,0.004,d);
    float gloss = sq(sat(0.53+0.44*sin(7.1*f+seed)+7.51*v));
    float ridges = 0.81+0.117*sin(47.0*f-vein*89.0)+0.51*exp(-511.0*vein);
    vec3 c = mix(vec3(0.017,0.027,0.007),vec3(0.139,0.171,0.026),a);
    c *= ridges*(0.57+0.71*f+0.97*gloss);
    c += vec3(0.271,0.263,0.057)*exp(-243.0*abs(d))*a;
    return mix(col,vec4(c,1.0),coverage);
}

// Small leaf sprays on a rounded, lobed crown. Let the lip dissolve
// into separate leaves, with cooler light down in the interior.
vec4 shrub(vec2 p) {
    vec2 st = vec2(p.x,p.y-0.41);
    float d = dot(st,st);
    float crown = 0.43-0.83*d;
    float limit = 0.369+0.141*noise2(st*11.7)-length(st);
    float lobe = noise2(st*8.0)+0.73*noise2(st*14.3);
    float rim = smoothstep(-0.037,0.043,limit);
    float weight = sat(0.16+0.37*st.x+0.43*st.y+crown);
    vec3 base = vec3(0.009,0.014,0.004)*weight;
    vec4 color = vec4(base,1.0)*rim;
    for (int j = 0; j<3; j++) {
        float k = float(j);
        vec2 grid = turn(p,1.13*k+0.291)*vec2(37.0+3.11*k,31.0+0.97*k)+vec2(43.7*k,7.19*k);
        grid += vec2(2.37*lobe+0.93*sin(grid.y),1.67*lobe+0.81*cos(grid.x));
        vec2 cell = floor(grid);
        float a = hashCell(ivec2(cell));
        float b = hashCell(ivec2(cell+vec2(71.0,10.0)));
        vec2 q = turn(fract(grid)-vec2(0.5)-0.29*vec2(a-0.5,b-0.5),3.11*b+0.79*st.x+0.391*k);
        float form = abs(q.y+0.417*sq(q.x))-0.217*(1.0-4.0*sq(q.x));
        float blade = 1.0-smoothstep(-0.09,0.089,form);
        float facing = sat((0.39*st.x+st.y)*0.79+0.73*lobe-0.43*a);
        vec3 tint = mix(vec3(0.021,0.039,0.007),vec3(0.23,0.249,0.031),sq(b));
        tint *= (0.37+1.41*facing)*(0.41+0.83*step(0.0,q.y)+0.29*exp(-23.0*abs(q.y)));
        tint += vec3(0.271,0.209,0.053)*smoothstep(0.79,1.0,a)*facing;
        float alpha = blade*smoothstep(-0.027,0.061,limit+0.053*(b-0.5));
        color = mix(color,vec4(tint,1.0),alpha);
    }
    return color;
}
vec4 draw(vec2 pixel) {
    if (pixel.x<576.0) {
        float j = floor(pixel.x/96.0);
        return raceme(vec2((pixel.x-j*96.0-48.0)/320.0,pixel.y/320.0),j+17.0);
    }
    vec2 tile = floor((pixel-vec2(576.0,0.0))/vec2(224.0,160.0));
    vec2 q = (pixel-vec2(576.0,0.0)-tile*vec2(224.0,160.0))/vec2(224.0,160.0);
    vec2 p = vec2(q.x-0.5,1.0-q.y);
    float seed = 11.0+tile.x*7.0+tile.y*13.0;
    vec4 finalCol = vec4(0.0);
    if (tile.y>0.0 && tile.x>0.0) {
        for (int j = 0; j < 27; j++) {
            float a = hashCell(ivec2(vec2(float(j),11.0)));
            float b = hashCell(ivec2(vec2(float(j),37.0)));
            float u = p.y/(0.39+0.55*b);
            float tang = (a-0.5)*0.91;
            float x = p.x-0.14*(a-0.5)-tang*u*(1.01-0.33*u)-0.041*sin(4.19*u+b*19.0);
            float width = 0.011*(1.0-u);
            float fade = (1.0-smoothstep(width-0.003,width+0.003,abs(x)))*(1.0-smoothstep(0.89,1.0,u));
            vec3 c = mix(vec3(0.011,0.021,0.003),vec3(0.19,0.211,0.041),a);
            c *= (0.41+1.27*u+0.39*step(0.0,x))*b;
            finalCol = mix(finalCol,vec4(c,1.0),fade);
        }
    } else if (tile.y>0.0) {
        finalCol = shrub(p);
    } else {
        for (int j = 0; j < 5; j++) {
            float b = hashCell(ivec2(vec2(float(j),seed)));
            float turnBy = (float(j)-2.0)*0.337+0.27*(b-0.5);
            float size = (0.97-0.151*abs(float(j)-2.0))*(0.83+0.16*b);
            vec2 loc = turn(p,turnBy)/size;
            if (loc.y<0.0 || loc.y>1.0 || abs(loc.x)>0.37) { continue; }
            vec4 l = leaflet(loc,seed+float(j));
            l *= 1.0-smoothstep(0.439,0.499,abs(p.x));
            finalCol = vec4(l.rgb*(0.439+0.89*b),l.w)+finalCol*(1.0-l.w);
        }
    }
    return finalCol*smoothstep(0.0,0.034,min(q.y,1.0-q.y))*(1.0-smoothstep(0.459,0.481,abs(p.x)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
