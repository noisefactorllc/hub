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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float spread;
uniform float twist;
uniform highp sampler2D landTex;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float nearFloor(vec2 p) {
    vec2 pixel = clamp(p/0.084+vec2(319.5,85.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).r,texelFetch(landTex,i+ivec2(1,0),0).r,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).r,texelFetch(landTex,i+ivec2(1,1),0).r,f.x),f.y);
}

float wideFloor(vec2 p) {
    vec2 pixel = clamp((p-vec2(0.0,9.0))/0.34+vec2(319.5,255.5),vec2(0.0),vec2(638.999,510.999));
    ivec2 i = ivec2(floor(pixel));
    vec2 f = fract(pixel);
    return mix(mix(texelFetch(landTex,i,0).g,texelFetch(landTex,i+ivec2(1,0),0).g,f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0).g,texelFetch(landTex,i+ivec2(1,1),0).g,f.x),f.y);
}

float floorAt(vec2 p) {
    vec2 delta = abs(p-vec2(0.0,14.28));
    float edge = min(26.75-delta.x,21.39-delta.y);
    if (edge>=2.4) { return nearFloor(p); }
    float outerBank = wideFloor(p);
    if (edge<=0.0) { return outerBank; }
    return mix(outerBank,nearFloor(p),smoothstep(0.0,2.4,edge));
}


vec3 heart(vec3 base, float height, float side, float seed, float y) {
    float rise = y*height;
    float wave = 0.061*height;
    float a = 0.37+seed*6.28;
    float bend = sin(3.17*y+a)-sin(a);
    float breeze = 0.117*y*y*sin(fract(time)*6.2831853+a);
    vec2 lean = vec2(-side*(0.131*rise+wave*bend)+breeze,0.51*wave*sin(4.91*y));
    return base+vec3(lean.x,rise,lean.y);
}
float girth(float y, float size) {
    return size*(0.31+0.55*(1.0-y)+0.571*exp(-7.31*y));
}
vec3 limb(vec3 root, vec3 aim, float reach, float bend, float u) {
    vec3 across = vec3(aim.z,0.0,-aim.x);
    return root+reach*(u*aim+vec3(0.0,1.217*u-0.839*u*u,0.0)+across*(bend*u*(1.0-u)));
}
vec4 draw(vec2 pixel) {
    float t = fract(time)*6.28318530718;
    int row = int(pixel.y);
    int groupId = row/10;
    int tree = groupId/5;
    if (groupId>=120) {
        tree = groupId-120;
        if (tree>=4) { tree += 8; }
        if (groupId==123) { tree = 14; }
    }
    int section = groupId%5;
    int part = row%10;
    float g = float(tree);
    float j = float(part);
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float side = 1.0-4.0*fract(g*0.5);
    float z = 5.717+floor(g*0.5)*4.171+seed*2.141;
    float x = side*(3.241+seed*2.91)+1.47*sin(z*0.331);
    float size = 0.47+seed*0.611;
    float height = 8.311+seed*4.471;
    if (tree==0) { x=7.93; z=11.4; size=1.811; height=15.9; }
    if (tree==1) { x=-2.77; z=3.711; size=1.245; height=9.71; }
    if (tree==2) { x=13.77; z=15.5; size=1.31; height=17.91; }
    if (tree==4) { x=12.73; z=21.9; size=1.41; height=20.131; }
    if (tree==3) { x=-6.89; z=11.3; size=1.31; }
    // Continue the path around the clearing and let the outer rows
    // shelter the opening without hiding the original line of sight.
    if (tree>=12) {
        float age = hashCell(ivec2(vec2(g,31.0)));
        size = 0.45+0.84*age;
        height = 7.53+8.61*age+2.35*seed;
        if (tree==12) { x=4.76; z=-7.23; size=1.06; }
        if (tree==13) { x=-3.55; z=-8.71; size=1.34; }
        if (tree==14) { x=2.71; z=-17.93; }
        if (tree==15) { x=-10.48; z=-13.31; }
        if (tree==16) { x=11.84; z=-12.95; }
        if (tree==17) { x=-11.17; z=-3.04; }
        if (tree==18) { x=13.13; z=-3.18; }
        if (tree==19) { x=-16.49; z=6.11; }
        if (tree==20) { x=19.75; z=5.63; }
        if (tree==21) { x=-19.43; z=-9.17; }
        if (tree==22) { x=29.38; z=9.57; }
        if (tree==23) { x=22.63; z=-8.41; }
    }
    vec3 base = vec3(x,floorAt(vec2(x,z))-0.389,z);
    float a = hashCell(ivec2(vec2(float(groupId),j+0.0)));
    float b = hashCell(ivec2(vec2(float(groupId),j+23.0)));
    float c = hashCell(ivec2(vec2(float(groupId),j+45.0)));
    float key = min(seed,0.99999);
    vec3 start = base;
    vec3 stop = base+vec3(0.0,1.0,0.0);
    float low = size;
    float high = size;
    vec3 refV = vec3(0.0,0.0,1.0);
    if (groupId>=120) {
        // Nest the pleated sheets in a spiral around the living tip.
        // Their sockets rotate with the last segment as it sways.
        vec3 endPos = heart(base,height,side,seed,1.0);
        vec3 up = normalize(endPos-heart(base,height,side,seed,0.8));
        vec3 rightward = normalize(cross(up,vec3(0.0,0.0,1.0)));
        float yaw = 2.39996*j+seed*6.28318+twist*0.67;
        vec3 across = cos(yaw)*rightward+sin(yaw)*cross(up,rightward);
        float openPetal = 0.5+0.5*sin(t+seed*6.28318-0.13*j);
        float tilt = (0.73+0.29*spread+0.37*openPetal)*(1.0-0.079*j);
        float scale = (0.72+0.26*b)*(0.67+0.28*size);
        // The central sapling in the rear opening carries a lower whorl.
        if (groupId==123) {
            endPos = heart(base,height,side,seed,0.8);
            tilt += 0.48;
            scale *= 1.13;
        }
        vec3 direction = up*cos(tilt)+across*sin(tilt);
        start = endPos+across*size*0.179-up*size*(0.29-0.043*j);
        stop = start+direction*2.0*scale;
        low = scale;
        high = scale;
        key = 1.0+a;
        refV = across;
    } else if (tree>=10 && tree<12) {
        // Grow wiry ferns on the flared root. Every leaflet starts on its stem.
        int id = groupId-50;
        float rootSeed = hashCell(ivec2(vec2(1.0,17.0)));
        vec2 trunk = vec2(-2.77,3.711);
        vec3 core = vec3(trunk.x,floorAt(trunk)-0.389,trunk.y);
        vec2 toe = vec2(1.631,3.77);
        float unit = hashCell(ivec2(vec2(5.0,28.0)));
        vec3 joint = heart(core,9.71,-1.0,rootSeed,0.095+0.077*unit);
        vec3 heel = vec3(toe.x,floorAt(toe)-0.107,toe.y);
        float rad = 1.245*(0.491+0.33*hashCell(ivec2(vec2(5.0,5.0))));
        float endRad = 0.139+0.171*1.245*unit;
        float pos = float(id);
        if (id<3) {
            float yaw = pos*1.19+0.3;
            float f = j*0.1;
            float f1 = f+0.1;
            vec3 delta = vec3(0.0,0.531*cos(yaw)-0.41,-0.61-0.37*sin(yaw));
            start=mix(joint,heel,f)+delta*mix(rad,endRad,f)+vec3(0.0,0.137*sin(8.91*f+yaw),-0.15*cos(9.41*f+yaw));
            stop=mix(joint,heel,f1)+delta*mix(rad,endRad,f1)+vec3(0.0,0.137*sin(8.91*f1+yaw),-0.15*cos(9.41*f1+yaw));
            low=0.331-0.236*f;
            high=0.331-0.236*f1;
        } else {
            float sprout = hashCell(ivec2(vec2(pos,46.0)));
            float f = 0.29+0.102*(pos-3.0)+0.049*(sprout-0.5);
            float span = mix(rad,endRad,f);
            vec3 sprig = mix(joint,heel,f)+span*vec3(0.0,0.81,-0.43*sprout);
            float lean = -1.07+2.18*sprout+0.17*sin(t+pos);
            vec3 shoot = vec3(1.21*lean,0.53,-0.49)*(0.274+0.34*sprout);
            vec3 bud = sprig+shoot;
            vec3 knee = sprig+0.49*shoot+vec3(0.0,0.109+0.063*sprout,0.0);
            start=sprig;
            stop=knee;
            low=0.012;
            high=0.009;
            key=-1.0;
            if (part==1) {
                start=knee;
                stop=bud;
                low=0.009;
                high=0.004;
            }
            if (part>1) {
                float flip = 1.0-4.0*fract(j*0.5);
                float s = 0.32+0.096*(j-2.0);
                start=mix(sprig,knee,min(1.0,2.0*s))+max(0.0,2.0*s-1.0)*(bud-knee);
                vec3 dir = normalize(vec3(0.59*flip+lean*0.71,-0.73*flip*lean+0.71*b-0.21,-0.76*a));
                low=(0.067+0.044*c)*(1.19-0.61*s);
                high=low;
                stop=start+dir*2.0*low;
                refV=vec3(0.29*flip,0.74,-1.0);
                key=2.0+a;
            }
        }
    } else if (section==0 && part<5) {
        float u = 0.20*j;
        start = heart(base,height,side,seed,u);
        stop = heart(base,height,side,seed,u+0.20);
        low = girth(u,size);
        high = girth(u+0.20,size);
    } else if (section==0) {
        float theta = (j-5.0)*1.256637+seed*6.28318+0.37*a;
        vec2 spoke = vec2(cos(theta),sin(theta));
        start = heart(base,height,side,seed,0.095+0.077*b);
        vec2 foot = base.xz+spoke*(1.53+1.57*c);
        if (tree==1 && part==5) { foot=vec2(1.631,3.77); }
        stop = vec3(foot.x,floorAt(foot)-0.107,foot.y);
        low = size*(0.491+0.33*a);
        high = 0.139+0.171*size*b;
        refV = vec3(spoke.y,0.0,-spoke.x);
    } else {
        float s = float(section-1);
        float family = float(groupId);
        float h = hashCell(ivec2(vec2(family,11.0)));
        float w = hashCell(ivec2(vec2(family,17.0)));
        float u = 0.319+0.203*s;
        float theta = 1.711*s+6.28*seed+1.47*twist;
        float reach = (2.181+1.49*h+0.921*spread);
        if (section==1) { theta=1.57+side*1.57+0.79*(h-0.5)+0.371*(twist-0.5); }
        if (tree==1 && section==1) { u=0.15; theta=0.17+0.26*(twist-0.49); reach=4.031+0.711*spread; }
        vec3 aim = vec3(cos(theta),0.117*(w-0.5),sin(theta));
        if (tree==1 && section==1) { aim.y=-0.141; }
        if (tree==1 && section==2) { u=0.164; aim=vec3(0.89,0.213,0.371); reach=4.311; }
        if (tree==1 && section==3) { u=0.12; aim=vec3(0.79,-0.121,0.73); reach=2.83; }
        if (tree==1 && section==4) { u=0.241; aim=vec3(0.87,0.191,0.253); reach=3.7; }
        if (tree==0 && section==2) { u=0.32; aim=vec3(0.83,0.21,-0.44); reach=4.811; }
        float y0 = floor(u*5.0)*0.2;
        vec3 root = mix(heart(base,height,side,seed,y0),heart(base,height,side,seed,y0+0.2),(u-y0)*5.0);
        float bend = 1.41*(w-0.5);
        int count = 4;
        if (tree==1) { count=7; }
        float stepU = 1.0/float(count);
        if (part<count) {
            float v = stepU*j;
            start = limb(root,aim,reach,bend,v);
            stop = limb(root,aim,reach,bend,v+stepU);
            low = (0.068-0.059*v)*(0.61+0.521*size);
            high = (0.068-0.059*(v+stepU))*(0.61+0.521*size);
            refV = vec3(aim.z,0.0,-aim.x);
        } else {
            float li = j-float(count);
            float v = 0.351+0.649*li/float(9-count);
            float u0 = min(1.0-stepU,stepU*floor(float(count)*v));
            start = mix(limb(root,aim,reach,bend,u0),limb(root,aim,reach,bend,u0+stepU),float(count)*(v-u0));
            float flip = 1.0-4.0*fract(li*0.5);
            float blade = theta+flip*(0.531+1.17*a)+0.091*sin(t+seed*6.28+li);
            float up = 0.071+1.231*b+0.19*cos(t*2.0+g*6.31+j);
            vec3 dir = normalize(vec3(cos(blade),up,sin(blade))+0.49*aim);
            float radius = (0.411+0.411*c)*(0.719+0.431*spread);
            if (tree==1 && part!=9) {
                radius*=0.338+0.319*a;
                dir=normalize(vec3(dir.x,dir.y*0.27,dir.z+0.219));
            }
            if (tree==1 && section==4) {
                dir=normalize(vec3(0.63,0.341+0.17*cos(t),-0.89));
                radius=0.57+0.17*a;
            }
            if (tree==1 && section==1 && part==9) {
                dir=normalize(vec3(1.0,-0.17+0.14*sin(t),-0.29));
                radius=0.871+0.13*spread;
            }
            stop = start+dir*2.0*radius;
            low = radius;
            high = radius;
            key = 1.0+a;
            refV = vec3(0.173*flip,0.271+0.461*a,-1.0);
            if (tree==1 && part==9) { refV=vec3(0.1,0.461,-1.0); }
        }
    }
    vec3 axis = normalize(stop-start);
    vec3 right = normalize(cross(axis,refV)+vec3(0.000001,0.0,0.0));
    vec3 front = cross(right,axis);
    if (pixel.x<1.0) { return vec4(0.5*(start+stop),key); }
    if (pixel.x<2.0) { return vec4(right,low); }
    if (pixel.x<3.0) { return vec4(axis,length(stop-start)*0.5); }
    return vec4(front,high);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
