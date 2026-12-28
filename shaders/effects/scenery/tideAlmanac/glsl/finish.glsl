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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D worldTex;
uniform sampler2D maskTex;
uniform sampler2D arcTex;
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

float phaseAngle() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }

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

float almanacView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = phaseAngle();
    return vec3(1.61*(travel-0.05)+0.107*sin(t),2.271+0.681*(altitude-0.37)+0.051*sin(3.0*t),2.371*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Limit the dolly to the mapped inlet, easing out toward its margins.
    float xRun = max(0.0,abs(eye.x)-1.71);
    float zRun = max(0.0,abs(eye.z)-1.37);
    float xLimit = mix(9.29,10.29,step(0.0,eye.x));
    float zLimit = mix(14.63,11.63,step(0.0,eye.z));
    eye.x = sign(eye.x)*(min(1.71,abs(eye.x))+xRun/(1.0+xRun/xLimit));
    eye.z = sign(eye.z)*(min(1.37,abs(eye.z))+zRun/(1.0+zRun/zLimit));
    float lift = max(0.0,eye.y-4.1);
    float tide = 1.61+0.85*smoothstep(2.0,4.0,abs(eye.z));
    float inland = max(0.0,-eye.x-0.36);
    float shelf = 1.71+0.61*inland+2.43*smoothstep(0.21,3.31,inland)+min(2.93,0.59*max(0.0,inland-1.4));
    float reef = 4.7*smoothstep(3.71,6.13,eye.x)*smoothstep(5.3,8.7,-eye.z);
    float ridge = max(shelf,reef);
    ridge = max(ridge,14.0*smoothstep(7.31,9.0,-eye.x)*smoothstep(9.31,11.5,eye.z));
    eye.y = max(max(tide,ridge),min(eye.y,4.1)+lift/(1.0+lift/27.9));
    return eye;
}
vec3 viewRay(vec2 uv) {
    float t = phaseAngle();
    float portrait = 1.0-smoothstep(0.619,1.481,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.19);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.0091*sin(2.0*t));
    vec2 yz = turn(vec2(film.y,0.951-0.211*portrait),0.0491-0.031*(altitude-0.371)+0.011*sin(t));
    vec2 xz = turn(vec2(film.x,yz.y),0.143*(travel-0.05)+0.037*sin(t)-0.043*portrait);
    vec3 localRay = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return localRay; }
    return rigDirection(localRay,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// Integrate spherical, backlit droplets only up to the visible
// surface. The screen footprint is circular even in portrait.
vec3 spindrift(vec3 eye,vec3 ray,float depth) {
    vec3 axis = abs(ray);
    vec3 p = ray;
    int column = 0;
    if (axis.x>axis.z && axis.x>=axis.y) { p=ray.yzx; column=1; }
    if (axis.y>axis.z && axis.y>axis.x) { p=ray.zxy; column=2; }
    int row = 0;
    if (p.z<0.0) { row=1; }
    vec2 at = (p.xy/abs(p.z)+vec2(1.0))*vec2(32.0,36.0);
    ivec2 cell = clamp(ivec2(at),ivec2(0),ivec2(63,71))+ivec2(64*column,72*row);
    vec4 words = texelFetch(maskTex,cell,0);
    float lit = 0.0;
    float warm = 0.0;
    float fog = 0.0;
    float pixel = 0.691/min(resolution.y,resolution.x*1.19);
    for (int i = 0; i<4; i++) {
        uint word = uint(words[i]);
        for (int j = 0; j<20; j++) {
            if (word==0u) { break; }
            uint bit = word & (~word+1u);
            word = word & (word-1u);
            int strand = 20*i+int(floatBitsToUint(float(bit))>>23u)-127;
            for (int k = 0; k<32; k++) {
                vec4 drop = texelFetch(arcTex,ivec2(k,strand),0);
                if (drop.w<=0.00001) { continue; }
                vec3 delta = drop.xyz-eye;
                float d = dot(ray,delta);
                vec3 diff = delta-d*ray;
                float radius = drop.w;
                if (d<=0.0 || d>depth+radius) { continue; }
                float r2 = dot(diff,diff);
                float blur = 0.0021*abs(d-7.0*focus-1.811);
                float spread = pixel*d+blur;
                float width = radius+spread;
                if (r2>sq(width)) { continue; }
                float r = sqrt(r2);
                float cover = (1.0-smoothstep(radius-spread,width,r))*sat(1.37*radius/max(spread,0.0001));
                cover *= smoothstep(-radius,radius,depth-d);
                if (d<0.119) { cover*=smoothstep(0.0,0.119,d); }
                float light = sat(0.219+0.217*drop.x+0.191*drop.y);
                lit += cover*(0.461+light+0.611*bell((r/width-0.53)*5.91));
                fog += cover*0.81;
                warm += cover*0.81*light;
            }
        }
    }
    return vec3(lit,fog,warm);
}
// Thin films collect along shared boundaries as perforations spread.
float joint(vec2 p) {
    vec2 key = floor(p);
    float a = 7.0;
    float b = 7.0;
    for (int i = 0; i<9; i++) {
        vec2 id = key+vec2(float(i%3)-1.0,float(i/3)-1.0);
        vec2 q = p-id-vec2(0.13)-0.74*vec2(hashCell(ivec2(id)),hashCell(ivec2(id+vec2(11.0,21.0))));
        float d = dot(q,q);
        b = min(b,max(a,d));
        a = min(a,d);
    }
    return sqrt(b)-sqrt(a);
}
// Invert the flight on inclined fans of ejecta. Adjacent launch
// velocities share a membrane until gravity stretches it apart.
vec3 lace(vec3 eye,vec3 ray,float depth) {
    vec3 result = vec3(0.0);
    for (int i = 0; i<3; i++) {
        float layer = float(i);
        float eventTime = 3.0*fract(time)+0.211-0.023*layer;
        float age = fract(eventTime)*2.091;
        float key = floor(eventTime)-3.0*floor(eventTime/3.0);
        float open = smoothstep(0.029,0.157,age)*(1.0-smoothstep(0.61,0.919,age));
        if (open<0.001) { continue; }
        vec3 axis = vec3(0.117*(1.0-layer),0.173*(layer-1.31),1.0);
        vec3 root = vec3(0.139+0.061*layer,0.471,5.21+0.37*layer);
        float rate = dot(ray,axis);
        float motion = almanacView();
        if (abs(rate)<0.00001 || (motion<=0.0 && rate<=0.071)) { continue; }
        float d = (dot(root-eye,axis)-0.379*age)/rate;
        if (d>depth || d<=0.0) { continue; }
        vec3 p = eye+d*ray;
        vec2 lift = vec2(0.37*age,9.41*age*age);
        vec2 v = (p.xy-root.xy+lift)/max(0.011,age);
        float outline = length(v*vec2(0.277,0.129));
        if (p.y<0.0 || outline>=1.79 || v.y<0.071) { continue; }
        float u = v.x-0.117*v.y*sin(2.371*key+3.11*layer);
        float fingers = bell((u+0.711)*6.31)+0.729*bell((u-1.331)*7.1);
        outline -= 0.201*fingers*smoothstep(3.91,7.19,v.y);
        vec2 uv = v*vec2(3.311,2.91)+vec2(17.13*layer+13.0*key);
        float f = fbm(uv*0.619);
        float jitter = noise2(uv*3.31+vec2(f));
        float body = 1.0-smoothstep(0.419,1.073,outline+0.737*(f-0.539));
        float lip = smoothstep(0.0,0.391,p.y)*smoothstep(0.0,0.071,depth-d);
        vec2 bent = uv+vec2(1.71*f+0.327*jitter,0.891*noise2(uv+vec2(f))+0.137*jitter);
        bent += vec2(noise2(bent*3.731),noise2(bent*4.17+vec2(11.37)))*0.231;
        float web = joint(bent);
        float thickness = 0.039+0.093*body*body+0.141*sq(jitter);
        float aa = min(0.21,2.211*d/(resolution.y*age));
        if (motion>0.0) {
            float footprint = min(resolution.y,resolution.x*1.19);
            float spatialAA = min(0.21,2.211*d*rigFov()/(footprint*age*max(0.171,abs(rate))));
            aa=mix(aa,max(0.00001,spatialAA),motion);
        }
        float thread = 1.0-smoothstep(thickness-aa,thickness+aa,web);
        float torn = smoothstep(0.119,0.471,0.71*f+0.619*jitter-age*0.573);
        torn *= smoothstep(0.197,0.611,jitter+0.371*body);
        float finger = smoothstep(5.0,7.1,v.y);
        torn = mix(torn,0.811+0.189*jitter,finger*0.671);
        thread = mix(thread,1.0,smoothstep(0.31,0.91,body)*(1.0-smoothstep(0.21,1.13,p.y)));
        float layerAlpha = open*pow(body,0.731)*lip*torn*thread*1.391;
        if (motion>0.0) {
            float signedCover = smoothstep(0.0001,0.039,abs(rate))*smoothstep(0.0,0.091,d);
            layerAlpha*=mix(step(0.071,rate),signedCover,motion);
        }
        float backlight = sat(0.291+0.51*jitter+0.37*p.x);
        result += vec3(layerAlpha*(0.79+1.19*backlight),layerAlpha,layerAlpha*backlight*(0.671+0.329*finger));
    }
    return result;
}
// Drift of atomised seawater around the breaking crest.
vec3 sprayCloud(vec3 eye,vec3 ray,float depth,bool spatial) {
    float t = phaseAngle();
    float cycle = fract(3.0*fract(time)+0.197);
    float burst = smoothstep(0.0,0.159,cycle)*(1.0-smoothstep(0.271,0.739,cycle));
    if (burst<0.0001) { return vec3(0.0); }
    float high = 0.37+1.03*smoothstep(0.011,0.263,cycle);
    float stepSize = 0.217/max(0.19,ray.z);
    vec3 p = eye+ray*((3.99-eye.z)/max(0.19,ray.z));
    if (spatial) {
        vec3 center = vec3(0.331,1.811,5.91-1.17*cycle);
        vec3 extent = vec3(3.119,1.811,1.871);
        vec3 inv = (2.0*step(vec3(0.0),ray)-vec3(1.0))/max(abs(ray),vec3(0.000001));
        vec3 a = (center-extent-eye)*inv;
        vec3 b = (center+extent-eye)*inv;
        vec3 lo = min(a,b);
        vec3 hi = max(a,b);
        float start = max(0.0,max(lo.x,max(lo.y,lo.z)));
        float stop = min(hi.x,min(hi.y,hi.z));
        if (stop<=start || start>=depth+0.117) { return vec3(0.0); }
        stepSize=(stop-start)/17.0;
        p=eye+ray*(start+0.5*stepSize);
    } else if (abs(p.x)>4.91 || p.y>4.19 || p.y< -0.91) { return vec3(0.0); }
    float sum = 0.0;
    float direct = 0.0;
    for (int i = 0; i<17; i++) {
        vec3 q = p+ray*(float(i)*stepSize);
        float d = dot(q-eye,ray);
        if (d>depth+0.117) { break; }
        if (d<=0.0) { continue; }
        float h = max(-0.471,q.y-0.37-0.57*cycle);
        float x = q.x-0.331+0.19*h;
        float z = q.z-5.91+1.17*cycle;
        float lobe = sq(x/(0.571+0.211*h))+sq(z/(0.63+0.191*h))+sq(h/high);
        float base = sq(0.63*x)+sq(0.99*z)+sq(h*1.731);
        float reach = min(lobe,base);
        float body = bell(0.887*reach)*smoothstep(0.117,0.571,q.y)*(1.0-smoothstep(1.31,2.53,h));
        if (body<0.011) { continue; }
        vec2 uv = vec2(2.41*x+1.19*z,1.93*h-1.61*z)+vec2(0.71*cycle+0.49*cos(t),-3.73*cycle+0.49*sin(t));
        float w = noise2(uv);
        float grit = noise2(uv*5.19+vec2(2.91*w));
        float flecks = noise2(uv*vec2(19.17,12.31)+vec2(grit));
        float density = smoothstep(0.37,0.73,w*0.469+grit*0.301+flecks*0.23)*body;
        float m = density*smoothstep(-0.117,0.117,depth-d)*stepSize;
        sum += m;
        direct += m*(0.53+0.731*grit+0.091*x);
    }
    float a = 1.0-exp(-sum*(3.719*burst)*(0.53+veil));
    return vec3(a,direct/max(0.001,sum),burst);
}

vec3 saltFog(vec3 eye, vec3 ray, float depth) {
    float m = almanacView();
    if (m<=0.0) { return sprayCloud(eye,ray,depth,false); }
    vec3 cloud = sprayCloud(eye,ray,depth,true);
    if (m>=1.0) { return cloud; }
    return mix(sprayCloud(eye,ray,depth,false),cloud,m);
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

// World-aligned sheets, each with its own wind phase and focus distance.
vec3 shotScatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/max(0.05,ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.65;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.88024,1.74,1.74)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*0.13;
}


// Follow the ray through drifting cells. Each small defocused disc
// stays within its home cell, so the path needs no neighbour search.
vec3 seaAir(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    float stop = min(16.2,depth);
    if (stop<=0.25 || motes<=0.0) { return light; }
    float pitch = 1.249;
    vec3 flow = vec3(1.3*sin(t),0.56*cos(2.0*t),0.71*sin(t+1.31));
    vec3 origin = (eye-flow)/pitch;
    vec3 cell = floor(origin);
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 hop = vec3(pitch)/max(abs(ray),vec3(0.000001));
    vec3 boundary = (cell+max(direction,vec3(0.0))-origin)*direction*hop;
    for (int k = 0; k<26; k++) {
        vec2 key = cell.xy+cell.z*vec2(137.0,31.0);
        float id = hashCell(ivec2(key));
        vec3 shift = vec3(id,hashCell(ivec2(key+vec2(3.0,27.0))),hashCell(ivec2(key+vec2(19.0,71.0))));
        vec3 drift = vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(3.0*t+id*13.0));
        vec3 delta = (cell-origin+vec3(0.5)+(shift-vec3(0.5))*0.531-drift*0.063)*pitch;
        float dist = dot(delta,ray);
        if (dist>0.25 && dist<stop) {
            vec3 off = delta-dist*ray;
            float r2 = dot(off,off);
            if (r2<0.0361) {
                float blur = 0.0024*abs(dist-6.0*focus-1.2);
                float rad = 0.0027+0.004*id+blur+dist*0.00074;
                float r = r2/sq(rad);
                float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
                float fade = smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
                fade *= (1.0-smoothstep(12.1,16.2,dist))*(1.0-smoothstep(0.017,0.0361,r2));
                light += vec3(0.88024,1.74,1.74)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
            }
        }
        if (min(boundary.x,min(boundary.y,boundary.z))>=stop) { break; }
        if (boundary.x<=boundary.y && boundary.x<=boundary.z) {
            cell.x+=direction.x;
            boundary.x+=hop.x;
        } else if (boundary.y<=boundary.z) {
            cell.y+=direction.y;
            boundary.y+=hop.y;
        } else {
            cell.z+=direction.z;
            boundary.z+=hop.z;
        }
    }
    return light*motes*0.13;
}

vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    float m = almanacView();
    if (m<=0.0) { return shotScatter(eye,ray,depth,t); }
    vec3 light = seaAir(eye,ray,depth,t);
    if (m>=1.0) { return light; }
    return mix(shotScatter(eye,ray,depth,t),light,m);
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 radiance = sampleColor.rgb+scatter(camera(),viewRay(uv),sampleColor.a,6.28318530718*fract(time));
    vec3 ray = viewRay(uv);
    vec3 mist = saltFog(camera(),ray,sampleColor.a);
    vec3 spray = spindrift(camera(),ray,sampleColor.a)+lace(camera(),ray,sampleColor.a);
    radiance = mix(radiance,vec3(0.761,1.037,1.43)*mist.y,mist.x);
    float cover = 1.0-exp(-spray.y*(0.39+0.711*motes));
    vec3 sunlit = mix(vec3(0.719,1.053,1.551),vec3(1.451,1.281,1.171),smoothstep(0.417,1.0,spray.z/max(0.001,spray.y)));
    radiance = mix(radiance,sunlit*(0.211+0.517*spray.x/max(spray.y,0.001)),cover*(1.0-0.197*mist.x));
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.033;
    float grain = (hashCell(ivec2(vec2(pixel)))-0.5)*0.007;
    return vec4(clamp(expose(radiance)+vec3(grain),vec3(0.0),vec3(1.0)),1.0);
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
