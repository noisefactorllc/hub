// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    spread: f32,
    twist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn nearFloor(p: vec2f) -> f32 {
    var pixel: vec2f = clamp(p/0.084+vec2f(319.5,85.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).r,textureLoad(landTex,i+vec2i(1,0),0).r,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).r,textureLoad(landTex,i+vec2i(1,1),0).r,f.x),f.y);
}

fn wideFloor(p: vec2f) -> f32 {
    var pixel: vec2f = clamp((p-vec2f(0.0,9.0))/0.34+vec2f(319.5,255.5),vec2f(0.0),vec2f(638.999,510.999));
    var i: vec2i = vec2i(floor(pixel));
    var f: vec2f = fract(pixel);
    return mix(mix(textureLoad(landTex,i,0).g,textureLoad(landTex,i+vec2i(1,0),0).g,f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0).g,textureLoad(landTex,i+vec2i(1,1),0).g,f.x),f.y);
}

fn floorAt(p: vec2f) -> f32 {
    var delta: vec2f = abs(p-vec2f(0.0,14.28));
    var edge: f32 = min(26.75-delta.x,21.39-delta.y);
    if (edge>=2.4) { return nearFloor(p); }
    var outerBank: f32 = wideFloor(p);
    if (edge<=0.0) { return outerBank; }
    return mix(outerBank,nearFloor(p),smoothstep(0.0,2.4,edge));
}


fn heart(base: vec3f, height: f32, side: f32, seed: f32, y: f32) -> vec3f {
    var rise: f32 = y*height;
    var wave: f32 = 0.061*height;
    var a: f32 = 0.37+seed*6.28;
    var bend: f32 = sin(3.17*y+a)-sin(a);
    var breeze: f32 = 0.117*y*y*sin(fract(uniforms.time)*6.2831853+a);
    var lean: vec2f = vec2f(-side*(0.131*rise+wave*bend)+breeze,0.51*wave*sin(4.91*y));
    return base+vec3f(lean.x,rise,lean.y);
}
fn girth(y: f32, size: f32) -> f32 {
    return size*(0.31+0.55*(1.0-y)+0.571*exp(-7.31*y));
}
fn limb(root: vec3f, aim: vec3f, reach: f32, bend: f32, u: f32) -> vec3f {
    var across: vec3f = vec3f(aim.z,0.0,-aim.x);
    return root+reach*(u*aim+vec3f(0.0,1.217*u-0.839*u*u,0.0)+across*(bend*u*(1.0-u)));
}
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var row: i32 = i32(pixel.y);
    var groupId: i32 = row/10;
    var tree: i32 = groupId/5;
    if (groupId>=120) {
        tree = groupId-120;
        if (tree>=4) { tree += 8; }
        if (groupId==123) { tree = 14; }
    }
    var section: i32 = groupId%5;
    var part: i32 = row%10;
    var g: f32 = f32(tree);
    var j: f32 = f32(part);
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var side: f32 = 1.0-4.0*fract(g*0.5);
    var z: f32 = 5.717+floor(g*0.5)*4.171+seed*2.141;
    var x: f32 = side*(3.241+seed*2.91)+1.47*sin(z*0.331);
    var size: f32 = 0.47+seed*0.611;
    var height: f32 = 8.311+seed*4.471;
    if (tree==0) { x=7.93; z=11.4; size=1.811; height=15.9; }
    if (tree==1) { x=-2.77; z=3.711; size=1.245; height=9.71; }
    if (tree==2) { x=13.77; z=15.5; size=1.31; height=17.91; }
    if (tree==4) { x=12.73; z=21.9; size=1.41; height=20.131; }
    if (tree==3) { x=-6.89; z=11.3; size=1.31; }
    // Continue the path around the clearing and let the outer rows
    // shelter the opening without hiding the original line of sight.
    if (tree>=12) {
        var age: f32 = hashCell(vec2i(vec2f(g,31.0)));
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
    var base: vec3f = vec3f(x,floorAt(vec2f(x,z))-0.389,z);
    var a: f32 = hashCell(vec2i(vec2f(f32(groupId),j+0.0)));
    var b: f32 = hashCell(vec2i(vec2f(f32(groupId),j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(f32(groupId),j+45.0)));
    var key: f32 = min(seed,0.99999);
    var start: vec3f = base;
    var stop: vec3f = base+vec3f(0.0,1.0,0.0);
    var low: f32 = size;
    var high: f32 = size;
    var refV: vec3f = vec3f(0.0,0.0,1.0);
    if (groupId>=120) {
        // Nest the pleated sheets in a spiral around the living tip.
        // Their sockets rotate with the last segment as it sways.
        var endPos: vec3f = heart(base,height,side,seed,1.0);
        var up: vec3f = normalize(endPos-heart(base,height,side,seed,0.8));
        var rightward: vec3f = normalize(cross(up,vec3f(0.0,0.0,1.0)));
        var yaw: f32 = 2.39996*j+seed*6.28318+uniforms.twist*0.67;
        var across: vec3f = cos(yaw)*rightward+sin(yaw)*cross(up,rightward);
        var openPetal: f32 = 0.5+0.5*sin(t+seed*6.28318-0.13*j);
        var tilt: f32 = (0.73+0.29*uniforms.spread+0.37*openPetal)*(1.0-0.079*j);
        var scale: f32 = (0.72+0.26*b)*(0.67+0.28*size);
        // The central sapling in the rear opening carries a lower whorl.
        if (groupId==123) {
            endPos = heart(base,height,side,seed,0.8);
            tilt += 0.48;
            scale *= 1.13;
        }
        var direction: vec3f = up*cos(tilt)+across*sin(tilt);
        start = endPos+across*size*0.179-up*size*(0.29-0.043*j);
        stop = start+direction*2.0*scale;
        low = scale;
        high = scale;
        key = 1.0+a;
        refV = across;
    } else if (tree>=10 && tree<12) {
        // Grow wiry ferns on the flared root. Every leaflet starts on its stem.
        var id: i32 = groupId-50;
        var rootSeed: f32 = hashCell(vec2i(vec2f(1.0,17.0)));
        var trunk: vec2f = vec2f(-2.77,3.711);
        var core: vec3f = vec3f(trunk.x,floorAt(trunk)-0.389,trunk.y);
        var toe: vec2f = vec2f(1.631,3.77);
        var unit: f32 = hashCell(vec2i(vec2f(5.0,28.0)));
        var joint: vec3f = heart(core,9.71,-1.0,rootSeed,0.095+0.077*unit);
        var heel: vec3f = vec3f(toe.x,floorAt(toe)-0.107,toe.y);
        var rad: f32 = 1.245*(0.491+0.33*hashCell(vec2i(vec2f(5.0,5.0))));
        var endRad: f32 = 0.139+0.171*1.245*unit;
        var pos: f32 = f32(id);
        if (id<3) {
            var yaw: f32 = pos*1.19+0.3;
            var f: f32 = j*0.1;
            var f1: f32 = f+0.1;
            var delta: vec3f = vec3f(0.0,0.531*cos(yaw)-0.41,-0.61-0.37*sin(yaw));
            start=mix(joint,heel,f)+delta*mix(rad,endRad,f)+vec3f(0.0,0.137*sin(8.91*f+yaw),-0.15*cos(9.41*f+yaw));
            stop=mix(joint,heel,f1)+delta*mix(rad,endRad,f1)+vec3f(0.0,0.137*sin(8.91*f1+yaw),-0.15*cos(9.41*f1+yaw));
            low=0.331-0.236*f;
            high=0.331-0.236*f1;
        } else {
            var sprout: f32 = hashCell(vec2i(vec2f(pos,46.0)));
            var f: f32 = 0.29+0.102*(pos-3.0)+0.049*(sprout-0.5);
            var span: f32 = mix(rad,endRad,f);
            var sprig: vec3f = mix(joint,heel,f)+span*vec3f(0.0,0.81,-0.43*sprout);
            var lean: f32 = -1.07+2.18*sprout+0.17*sin(t+pos);
            var shoot: vec3f = vec3f(1.21*lean,0.53,-0.49)*(0.274+0.34*sprout);
            var bud: vec3f = sprig+shoot;
            var knee: vec3f = sprig+0.49*shoot+vec3f(0.0,0.109+0.063*sprout,0.0);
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
                var flip: f32 = 1.0-4.0*fract(j*0.5);
                var s: f32 = 0.32+0.096*(j-2.0);
                start=mix(sprig,knee,min(1.0,2.0*s))+max(0.0,2.0*s-1.0)*(bud-knee);
                var dir: vec3f = normalize(vec3f(0.59*flip+lean*0.71,-0.73*flip*lean+0.71*b-0.21,-0.76*a));
                low=(0.067+0.044*c)*(1.19-0.61*s);
                high=low;
                stop=start+dir*2.0*low;
                refV=vec3f(0.29*flip,0.74,-1.0);
                key=2.0+a;
            }
        }
    } else if (section==0 && part<5) {
        var u: f32 = 0.20*j;
        start = heart(base,height,side,seed,u);
        stop = heart(base,height,side,seed,u+0.20);
        low = girth(u,size);
        high = girth(u+0.20,size);
    } else if (section==0) {
        var theta: f32 = (j-5.0)*1.256637+seed*6.28318+0.37*a;
        var spoke: vec2f = vec2f(cos(theta),sin(theta));
        start = heart(base,height,side,seed,0.095+0.077*b);
        var foot: vec2f = base.xz+spoke*(1.53+1.57*c);
        if (tree==1 && part==5) { foot=vec2f(1.631,3.77); }
        stop = vec3f(foot.x,floorAt(foot)-0.107,foot.y);
        low = size*(0.491+0.33*a);
        high = 0.139+0.171*size*b;
        refV = vec3f(spoke.y,0.0,-spoke.x);
    } else {
        var s: f32 = f32(section-1);
        var family: f32 = f32(groupId);
        var h: f32 = hashCell(vec2i(vec2f(family,11.0)));
        var w: f32 = hashCell(vec2i(vec2f(family,17.0)));
        var u: f32 = 0.319+0.203*s;
        var theta: f32 = 1.711*s+6.28*seed+1.47*uniforms.twist;
        var reach: f32 = (2.181+1.49*h+0.921*uniforms.spread);
        if (section==1) { theta=1.57+side*1.57+0.79*(h-0.5)+0.371*(uniforms.twist-0.5); }
        if (tree==1 && section==1) { u=0.15; theta=0.17+0.26*(uniforms.twist-0.49); reach=4.031+0.711*uniforms.spread; }
        var aim: vec3f = vec3f(cos(theta),0.117*(w-0.5),sin(theta));
        if (tree==1 && section==1) { aim.y=-0.141; }
        if (tree==1 && section==2) { u=0.164; aim=vec3f(0.89,0.213,0.371); reach=4.311; }
        if (tree==1 && section==3) { u=0.12; aim=vec3f(0.79,-0.121,0.73); reach=2.83; }
        if (tree==1 && section==4) { u=0.241; aim=vec3f(0.87,0.191,0.253); reach=3.7; }
        if (tree==0 && section==2) { u=0.32; aim=vec3f(0.83,0.21,-0.44); reach=4.811; }
        var y0: f32 = floor(u*5.0)*0.2;
        var root: vec3f = mix(heart(base,height,side,seed,y0),heart(base,height,side,seed,y0+0.2),(u-y0)*5.0);
        var bend: f32 = 1.41*(w-0.5);
        var count: i32 = 4;
        if (tree==1) { count=7; }
        var stepU: f32 = 1.0/f32(count);
        if (part<count) {
            var v: f32 = stepU*j;
            start = limb(root,aim,reach,bend,v);
            stop = limb(root,aim,reach,bend,v+stepU);
            low = (0.068-0.059*v)*(0.61+0.521*size);
            high = (0.068-0.059*(v+stepU))*(0.61+0.521*size);
            refV = vec3f(aim.z,0.0,-aim.x);
        } else {
            var li: f32 = j-f32(count);
            var v: f32 = 0.351+0.649*li/f32(9-count);
            var u0: f32 = min(1.0-stepU,stepU*floor(f32(count)*v));
            start = mix(limb(root,aim,reach,bend,u0),limb(root,aim,reach,bend,u0+stepU),f32(count)*(v-u0));
            var flip: f32 = 1.0-4.0*fract(li*0.5);
            var blade: f32 = theta+flip*(0.531+1.17*a)+0.091*sin(t+seed*6.28+li);
            var up: f32 = 0.071+1.231*b+0.19*cos(t*2.0+g*6.31+j);
            var dir: vec3f = normalize(vec3f(cos(blade),up,sin(blade))+0.49*aim);
            var radius: f32 = (0.411+0.411*c)*(0.719+0.431*uniforms.spread);
            if (tree==1 && part!=9) {
                radius*=0.338+0.319*a;
                dir=normalize(vec3f(dir.x,dir.y*0.27,dir.z+0.219));
            }
            if (tree==1 && section==4) {
                dir=normalize(vec3f(0.63,0.341+0.17*cos(t),-0.89));
                radius=0.57+0.17*a;
            }
            if (tree==1 && section==1 && part==9) {
                dir=normalize(vec3f(1.0,-0.17+0.14*sin(t),-0.29));
                radius=0.871+0.13*uniforms.spread;
            }
            stop = start+dir*2.0*radius;
            low = radius;
            high = radius;
            key = 1.0+a;
            refV = vec3f(0.173*flip,0.271+0.461*a,-1.0);
            if (tree==1 && part==9) { refV=vec3f(0.1,0.461,-1.0); }
        }
    }
    var axis: vec3f = normalize(stop-start);
    var right: vec3f = normalize(cross(axis,refV)+vec3f(0.000001,0.0,0.0));
    var front: vec3f = cross(right,axis);
    if (pixel.x<1.0) { return vec4f(0.5*(start+stop),key); }
    if (pixel.x<2.0) { return vec4f(right,low); }
    if (pixel.x<3.0) { return vec4f(axis,length(stop-start)*0.5); }
    return vec4f(front,high);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
