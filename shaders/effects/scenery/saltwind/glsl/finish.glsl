#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunlight;
uniform float flowers;
uniform float wind;
uniform float clouds;
uniform float chop;
uniform sampler2D worldTex;
uniform sampler2D sprigsTex;
uniform sampler2D sprigBinsTex;
uniform sampler2D sectorsTex;
in vec2 v_texCoord;
uniform float alpha;
uniform sampler2D inputTex;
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

float wave() { return 6.28318530718*fract(time); }
float gauss(float x) { return exp(-x*x); }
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

float aegeanView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = wave();
    return vec3(0.791*(travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(altitude-0.5)-0.17*(approach-0.5),1.57*(approach-0.5)-0.621);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    float highView = smoothstep(9.41,13.37,eye.y);
    float run = max(0.0,abs(eye.z)-1.41);
    float lengthLimit = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    float sideRun = max(0.0,abs(eye.x)-0.52);
    float halfLane = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    float rise = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,1.31*resolution.x);
    if (rigChanged()) { film *= rigFov(); }
    float narrow = 1.0-smoothstep(0.7,1.47,resolution.x/resolution.y);
    float t = wave();
    vec2 p = turn(film,0.009*cos(2.0*t));
    vec2 yz = turn(vec2(p.y,0.913-0.071*narrow),0.052+0.033*sin(t-0.9)-0.063*narrow);
    vec2 xz = turn(vec2(p.x,yz.y),0.227+0.033*cos(t)+0.051*sin(2.0*t)-0.101*narrow);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 windmill(int k) {
    if (k==0) { return vec3(0.079,0.23,14.31); }
    if (k==1) { return vec3(-7.71,-0.51,26.71); }
    return vec3(-21.17,-1.17,41.17);
}
vec3 sunshine() { return normalize(vec3(-0.871,0.713,-0.239)); }

vec3 trunk(float id, float u) {
    float root = 3.531+4.111*id;
    float z = root+0.113*sin(17.0*u+id)+0.391*u*u;
    float x = 1.077-0.171*u-0.11*cos(11.47*u+id);
    return vec3(x,3.191*u-0.391-0.47*id,z);
}

vec3 branch(float layer, float u) {
    float t = wave();
    float id = max(0.0,floor(layer/8.0)-2.0);
    float az = layer*2.399+0.371*cos(t+layer*7.3);
    float h = 0.69+0.271*hashCell(ivec2(vec2(layer,73.0)));
    vec3 a = trunk(id,h);
    vec3 b = vec3(1.09+0.17*sin(az),2.831+0.43*sin(1.71*layer)-0.471*id,3.491+1.511*cos(az)+4.111*id);
    vec3 curve = vec3(0.071*sin(az*3.1+u*5.1),0.13*cos(az+u*2.1),0.061*sin(az));
    return mix(a,b,u)+u*(1.0-u)*3.71*curve;
}
// The climbing vines start just inside the terracotta pots on the stair.
vec3 stairStem(float id, float u) {
    float z = -2.93-4.11*id;
    float grade = 0.264-0.146*(z+2.38);
    float bend = 0.077*sin(id*4.71+10.3*u)+0.052*cos(id+3.71*u);
    return vec3(1.13+u*bend,grade+0.665+u*(1.91+0.16*cos(id*2.3)),
                z+u*(0.144*sin(u*8.0+id)+0.097*cos(wave()+id)));
}

vec3 stairBranch(float node, float u) {
    float id = floor(node*0.2);
    float j = node-id*5.0;
    float seed = hashCell(ivec2(vec2(node,21.0)));
    float az = node*2.399+0.15*sin(wave()+node);
    float sense = 2.0*step(0.5,fract(j*0.5))-1.0;
    vec3 stem = stairStem(id,0.27+0.138*j);
    float reach = (0.57+0.46*seed)*sense;
    vec3 offset = vec3(-0.071+0.123*sin(az),0.42+0.27*seed,reach);
    vec3 curl = vec3(0.113*cos(az+5.7*u),0.33+0.113*cos(az),0.107*sin(az));
    return stem+u*offset+u*(1.0-u)*3.47*curl;
}

vec4 terraces(vec3 ray, vec4 scene) {
    float motion = aegeanView();
    vec2 slope = ray.xy/(abs(ray.xy)+vec2(max(0.00001,abs(ray.z))));
    ivec2 tile = clamp(ivec2(floor((slope+vec2(1.0))*vec2(32.0,24.0))),ivec2(0),ivec2(63,47));
    float z = scene.a;
    int best = -1;
    vec3 n = vec3(0.0);
    vec3 hit = vec3(0.0);
    float tag = 0.0;
    float varA = 0.0;
    vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
    vec2 occupied = texelFetch(sectorsTex,tile,0).xy;
    uint lowMask = uint(occupied.x);
    uint highMask = uint(occupied.y);
    for (int groupIndex = 0; groupIndex<41; groupIndex++) {
        if ((lowMask|highMask)==0u) { break; }
        int g = 0;
        if (lowMask!=0u) {
            g = int(floatBitsToUint(float(lowMask & (~lowMask+1u)))>>23u)-127;
            lowMask &= lowMask-1u;
        } else {
            g = 17+int(floatBitsToUint(float(highMask & (~highMask+1u)))>>23u)-127;
            highMask &= highMask-1u;
        }
        vec4 words = texelFetch(sprigBinsTex,tile+ivec2(g*64,0),0);
        for (int i = 0; i<4; i++) {
            uint bits = uint(words[i]);
            for (int j = 0; j<20; j++) {
                if (bits==0u) { break; }
                int k = g*80+20*i+int(floatBitsToUint(float(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                vec4 o = texelFetch(sprigsTex,ivec2(k,0),0);
                vec4 e = texelFetch(sprigsTex,ivec2(k,1),0);
                if (abs(o.z)-e.z>z) { continue; }
                float dist = 0.0;
                vec3 normal = vec3(0.0);
                vec3 coord = vec3(0.0);
                if (g<7 || (g>=11 && g<33) || g>=35) {
                    vec3 pos = o.xyz;
                    float size = min(e.x,min(e.y,e.z));
                    float a = e.w*81.11+0.12*sin(wave()+float(k));
                    float lift = 1.47*fract(17.71*e.w)-0.41;
                    vec3 stalk = normalize(vec3(cos(a),lift,sin(a)));
                    vec3 right = vec3(-sin(a),0.0,cos(a));
                    vec3 up = cross(stalk,right);
                    bool bloom = o.w>0.47-0.21*(flowers-0.57);
                    float gap = dot(stalk,ray);
                    float first = 0.0;
                    float second = 0.0;
                    float bow = 0.21*motion;
                    if (bloom) { bow *= 1.39; }
                    if (bow<0.00001) {
                        if (abs(gap)<0.0001) { continue; }
                        first = dot(stalk,pos)/gap;
                    } else {
                        // Bow the petals inside their original bounding sphere.
                        float nearest = dot(pos,ray);
                        vec3 offset = (nearest*ray-pos)/size;
                        if (dot(offset,offset)>1.0001) { continue; }
                        float height = dot(offset,stalk);
                        float aa = bow*max(0.0,1.0-gap*gap);
                        float bb = gap-2.0*bow*height*gap;
                        float cc = height+bow*(dot(offset,offset)-height*height-1.0);
                        float disc = bb*bb-4.0*aa*cc;
                        if (disc<0.0) { continue; }
                        float root = -0.5*(bb+(2.0*step(0.0,bb)-1.0)*sqrt(disc));
                        if (abs(root)<0.0000001) { continue; }
                        first = nearest+size*(cc/root);
                        if (aa>0.000001) {
                            second = nearest+size*(root/aa);
                            if (second<first) {
                                float swapDepth = first;
                                first = second;
                                second = swapDepth;
                            }
                        }
                    }
                    for (int face = 0; face<2; face++) {
                        float probe = first;
                        if (face!=0) { probe = second; }
                        if (probe>=z || probe<0.011) { continue; }
                        vec3 rel = (probe*ray-pos)/size;
                        vec2 xy = vec2(dot(rel,right),dot(rel,up));
                        if (dot(xy,xy)>1.0) { continue; }
                        vec2 uv = xy;
                        float shape = abs(xy.y)*2.36+sq(xy.x);
                        if (bloom) {
                            float b = 0.0;
                            if (dot(xy,xy)>0.000001) { b = atan(xy.y,xy.x); }
                            float sector = floor(0.5+b*0.477464829);
                            uv = turn(xy,-sector*2.094395102);
                            shape = sq((uv.x-0.422)*1.8)+sq(uv.y*3.31);
                        }
                        if (shape>1.0) { continue; }
                        dist = probe;
                        coord = vec3(uv,shape);
                        vec3 faceN = stalk+2.0*bow*(right*xy.x+up*xy.y);
                        normal = normalize(faceN*(1.0-2.0*step(0.0,dot(faceN,ray)))+right*xy.x*0.41+up*(0.53*xy.y+0.32*sin(12.0*uv.y)));
                        break;
                    }
                } else if (g==7 || g>=9) {
                    vec3 a = vec3(0.0);
                    vec3 b = vec3(0.0);
                    float radius = 0.0;
                    if (g==7 || g==33) {
                        float id = floor(float(k-560)/20.0);
                        float u = float(k%20)*0.05;
                        radius = 0.061-0.031*u;
                        if (g==33) {
                            id = floor(float(k-2640)/20.0);
                            a = stairStem(id,u)-camera();
                            b = stairStem(id,u+0.05)-camera();
                            radius = 0.049-0.031*u;
                        } else {
                            a = trunk(id,u)-camera();
                            b = trunk(id,u+0.05)-camera();
                        }
                    } else {
                        float w = 0.25*float(k%4);
                        radius = 0.021-0.011*w;
                        if (g==34) {
                            float node = floor(float(k-2720)/4.0);
                            a = stairBranch(node,w)-camera();
                            b = stairBranch(node,w+0.25)-camera();
                        } else {
                            float layer = floor(float(k-720)/4.0);
                            a = branch(layer,w)-camera();
                            b = branch(layer,w+0.25)-camera();
                        }
                    }
                    vec3 dir = b-a;
                    vec3 axis = dir-ray*dot(dir,ray);
                    float along = sat(-dot(a,axis)/max(0.00001,dot(axis,axis)));
                    vec3 p = mix(a,b,along);
                    vec3 q = ray*dot(ray,p)-p;
                    float disc = radius*radius-dot(q,q);
                    if (disc<0.0) { continue; }
                    dist = dot(ray,p)-sqrt(disc);
                    normal = normalize(ray*dist-p);
                    coord = q;
                } else {
                    vec3 lo = (o.xyz-e.xyz)*inv;
                    vec3 hi = (o.xyz+e.xyz)*inv;
                    vec3 entry = min(lo,hi);
                    vec3 leave = max(lo,hi);
                    dist = max(entry.x,max(entry.y,entry.z));
                    if (dist>min(leave.x,min(leave.y,leave.z))) { continue; }
                    coord = ray*dist-o.xyz;
                    normal = normalize((2.0*step(vec3(0.0),coord)-vec3(1.0))*step(vec3(dist-0.00001),entry)+vec3(0.000001));
                }
                if (dist>=z || dist<=0.011) { continue; }
                best=k;
                hit=coord;
                n=normal;
                z=dist;
                tag=o.w;
                varA=e.w;
            }
        }
    }
    if (best<0) { return scene; }
    vec3 p = camera()+ray*z;
    float light = sat(dot(n,sunshine()));
    float bark = noise2(vec2(p.x+p.z,p.y)*vec2(97.31,21.17));
    vec3 c = vec3(0.171,0.077,0.031)*(0.371+0.811*bark);
    if (best<560 || (best>=880 && best<2640) || best>=2800) {
        float bloom = step(0.47-0.21*(flowers-0.57),tag);
        float vein = gauss(hit.y*47.0);
        float tip = sat(hit.z);
        float fibres = sq(cos((abs(hit.y)*4.0+hit.x)*18.1));
        vec3 leaf = mix(vec3(0.009,0.019,0.001),vec3(0.211,0.311,0.027),varA);
        leaf *= 0.67+0.23*fibres+0.69*vein;
        vec3 bract = mix(vec3(0.39,0.001,0.039),vec3(1.611,0.014,0.321),varA);
        bract *= 0.69+0.23*fibres+0.17*vein+0.74*tip;
        float pollen = gauss(dot(hit.xy,hit.xy)*67.0);
        c = mix(leaf,bract,bloom)*(0.63+0.711*bark);
        c += vec3(2.91,1.37,0.361)*pollen*bloom;
        light = 0.087+0.713*abs(dot(n,sunshine()));
    } else if (tag==2.0) {
        c=vec3(0.011,0.121,0.431)*(0.491+0.71*bark);
        if (best>=704) {
            float slat = fract(hit.y*15.59+0.5);
            float rail = max(abs(hit.z)-0.162,abs(hit.y)-0.564);
            float grain = noise2(vec2(11.31*p.z,131.71*p.y));
            c = vec3(0.008,0.129,0.483)*(0.4+0.83*grain);
            if (rail<0.0 && abs(n.x)>0.7) {
                c *= 0.117+0.81*smoothstep(0.07,0.77,slat);
                c += vec3(0.124,0.261,0.383)*smoothstep(0.79,0.991,slat);
                c *= 0.43+0.57*smoothstep(0.0,0.024,-rail);
            } else {
                c *= 1.611;
                if (abs(abs(hit.y)-0.493)<0.019 && abs(hit.z)>0.136) { c=vec3(0.051,0.035,0.022); }
            }
        }
    } else if (tag==3.0) {
        c=vec3(0.249,0.131,0.063)*(0.417+bark);
    } else if (tag==4.0) {
        c=vec3(0.91,0.81,0.61);
    }
    vec3 sun = vec3(2.491,1.79,1.19)*light*sunlight;
    if (best>=2640 && motion<1.0) {
        vec3 tinted = c*(sun+vec3(0.237,0.271,0.431));
        return vec4(mix(scene.rgb,tinted,motion),mix(scene.a,z,motion));
    }
    return vec4(c*(sun+vec3(0.237,0.271,0.431)),z);
}

vec3 expose(vec3 c) {
    vec3 light = max(c,vec3(0.0));
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,vec3(0.24,0.68,0.08));
    float hot = smoothstep(1.2,6.0,y);
    vec3 x = mix(light,vec3(y),0.26*hot);
    vec3 film = x*(x+vec3(0.046))/(x*(x+vec3(0.25))+vec3(0.32));
    vec3 colorGain = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}
vec4 sailFace(vec3 p, vec3 across, float z, float id, float t, float motion, vec4 scene) {
    float radius = 3.091;
    vec2 q = vec2(dot(p,across),p.y)/radius;
    float r = length(q);
    if (r>1.031) { return scene; }
    float angle = (1.0+step(0.5,id))*t+0.47*id+0.891*wind+0.113*sin(t*3.0+id);
    vec2 u = turn(q,-angle);
    float bearing = 0.0;
    if (r>0.0001) { bearing=atan(u.y,u.x); }
    float sector = floor(bearing/0.523598776);
    vec2 v = turn(u,-sector*0.523598776);
    float spar = min(v.y,0.5*v.x-0.8660254*v.y);
    float size = z/(radius*min(resolution.x,resolution.y));
    if (motion>0.0) { size *= mix(1.0,rigFov(),motion); }
    float rim = 0.949-v.x-0.26794919*v.y;
    float beam = 0.0031+0.0031*(1.0-r);
    float timber = 1.0-smoothstep(beam,beam+size,spar);
    float roping = 1.0-smoothstep(0.0017,0.0017+size,abs(rim));
    float rope = roping*(0.39+0.61*sat(0.0031/size));
    float fibre = noise2(v*vec2(21.71,117.0));
    float span = 0.339*(v.x-0.117);
    float sag = sin(3.14159265*sat((v.x-0.191)*1.31));
    float bow = sag*(0.041+0.011*sin(t*3.0+2.617993878*sector));
    float edge = min(v.y-0.011,span-v.y-bow);
    float hem = min(edge,rim-0.037-bow);
    float stay = min(abs(v.y-0.469*(v.x-0.051)),abs(v.y-0.073*(v.x-0.117)));
    rope = max(rope,(1.0-smoothstep(0.0011,0.0011+size,stay))*0.69);
    float cloth = smoothstep(-size,size,hem);
    float panel = sat(v.y/max(0.011,span));
    float crease = 0.161*sq(cos(13.71*panel+bow*13.0));
    vec3 sail = vec3(2.19,1.431,0.83)*(0.49+crease+fibre*0.391);
    sail *= 0.63+0.37*smoothstep(0.0,0.023,hem);
    vec3 wood = vec3(0.37,0.147,0.043)*(0.571+fibre);
    float stitch = abs(fract(v.x*4.71+0.041*sin(19.3*v.y))-0.5);
    sail *= 0.71+0.29*smoothstep(0.011,0.037+size,stitch);
    wood *= 0.57+0.63*noise2(v*vec2(27.1,7.1));
    float center = 1.0-smoothstep(0.057,0.067+size,r);
    if (r<0.073) { wood *= 0.331+0.57*step(0.23,fract(r*41.0)); }
    vec3 color = mix(scene.rgb,sail,cloth);
    color = mix(color,wood,max(max(rope,timber),center));
    return vec4(color,mix(scene.a,z,step(0.51,max(max(rope,timber),max(center,cloth)))));
}

// The spindle continues into the masonry. Intersect its circular end
// caps as well as its barrel for views along and across the axle.
vec4 spindle(vec3 o, vec3 d, vec4 scene, float motion) {
    float limit = scene.a;
    vec3 color = scene.rgb;
    for (int k = 0; k<2; k++) {
        float radius = 0.091*motion;
        vec2 reach = vec2(-2.41,0.093);
        if (k==1) {
            radius = 0.17*motion;
            reach = vec2(-0.23,0.134);
        }
        float aa = dot(d.xy,d.xy);
        float bb = dot(o.xy,d.xy);
        float cc = dot(o.xy,o.xy)-radius*radius;
        float disc = bb*bb-aa*cc;
        if (disc<0.0) { continue; }
        vec2 rangeZ = (reach-vec2(o.z))*((2.0*step(0.0,d.z)-1.0)/max(0.0000001,abs(d.z)));
        float lo = min(rangeZ.x,rangeZ.y);
        float hi = max(rangeZ.x,rangeZ.y);
        if (aa>0.00000001) {
            float halfChord = sqrt(disc);
            lo = max(lo,(-bb-halfChord)/aa);
            hi = min(hi,(-bb+halfChord)/aa);
        } else if (cc>0.0) { continue; }
        if (lo>hi || hi<0.001) { continue; }
        if (lo<=0.001) { lo = hi; }
        if (lo>=limit) { continue; }
        vec3 point = o+lo*d;
        float ring = abs(fract(11.0*point.z)-0.5);
        float fibre = noise2(vec2(point.z*17.1,point.y*77.0));
        float band = 0.34+0.66*smoothstep(0.01,0.16,ring);
        vec3 timber = vec3(0.31,0.123,0.043)*band*(0.58+fibre);
        if (k==1) {
            float rim = 1.0-smoothstep(0.003,0.017,abs(length(point.xy)-radius*0.71));
            timber += vec3(0.147,0.118,0.079)*rim;
        }
        color = timber;
        limit = lo;
    }
    return vec4(color,limit);
}
vec4 sails(vec3 ray, vec4 scene, int k) {
    float id = float(k);
    float t = wave();
    float yaw = 0.731+0.085*sin(id*3.71);
    vec3 axis = vec3(-sin(yaw),0.0,-cos(yaw));
    vec3 across = vec3(cos(yaw),0.0,-sin(yaw));
    vec3 hub = windmill(k)+vec3(0.0,3.691,0.0)+2.41*axis;
    float facing = dot(ray,axis);
    float motion = aegeanView();
    if (motion<=0.0) {
        if (facing>=-0.0031) { return scene; }
        float z = dot(hub-camera(),axis)/facing;
        if (z<0.0 || z>=scene.a) { return scene; }
        vec3 p = camera()+z*ray-hub;
        return sailFace(p,across,z,id,t,motion,scene);
    }
    vec3 offset = camera()-hub;
    float nearest = clamp(-dot(ray,offset),0.0,scene.a);
    vec3 close = offset+nearest*ray;
    if (dot(close,close)>10.39) { return scene; }
    vec3 o = vec3(dot(offset,across),offset.y,dot(offset,axis));
    vec3 d = vec3(dot(ray,across),ray.y,facing);
    vec4 result = spindle(o,d,scene,motion);
    // A shallow camber gives the turning rig a visible edge. Solve in
    // rotor space so either face is visible, even at grazing incidence.
    float bend = motion*(0.013+0.004*wind);
    float aa = bend*dot(d.xy,d.xy);
    float bb = 2.0*bend*dot(o.xy,d.xy)-d.z;
    float cc = bend*dot(o.xy,o.xy)-o.z;
    float disc = bb*bb-4.0*aa*cc;
    if (disc<0.0) { return result; }
    float root = -0.5*(bb+(2.0*step(0.0,bb)-1.0)*sqrt(disc));
    if (abs(root)<0.0000001) { return result; }
    float z1 = cc/root;
    float z2 = -1.0;
    if (aa>0.00000001) { z2 = root/aa; }
    for (int j = 0; j<2; j++) {
        float z = max(z1,z2);
        if (j!=0) { z = min(z1,z2); }
        if (z<0.001 || z>=result.a) { continue; }
        result = sailFace(camera()+z*ray-hub,across,z,id,t,motion,result);
    }
    return result;
}
vec4 draw(vec2 uv) {
    vec4 color = texelFetch(worldTex,ivec2(uv*vec2(textureSize(worldTex,0))),0);
    vec3 ray = viewRay(uv);
    color=terraces(ray,color);
    for (int k = 2; k>=0; k--) { color = sails(ray,color,k); }
    float grain = (hashCell(ivec2(floor(resolution*uv)))-0.5)*0.013;
    return vec4(clamp(expose(color.rgb)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(v_texCoord)); }
