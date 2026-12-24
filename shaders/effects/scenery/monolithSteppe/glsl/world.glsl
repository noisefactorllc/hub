#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunlight;
uniform float clouds;
uniform float wind;
uniform float lichen;
uniform float haze;
uniform sampler2D stoneTex;
uniform sampler2D poseTex;
uniform sampler2D weatherTex;
uniform sampler2D landTex;
uniform sampler2D vaporTex;
in vec2 v_texCoord;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool moved;
float viewShift = 0.0;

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

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// The four corners of a cell at once. Direct3D copies this into every
// place that calls it.
vec4 hashCorners(ivec2 x, ivec2 y) {
    uvec4 h = (uvec4(x.xyxy)*1597334677u) ^ (uvec4(y.xxyy)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return vec4(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    vec4 v = hashCorners(ivec2(vec2(i.x,i.x+1.0)),ivec2(vec2(i.y,i.y+1.0)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}

float fbm4Clean(vec2 p) {
    float s = 0.0;
    float a = 0.50;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    vec4 v = hashCorners(ivec2(vec2(a.x,b.x)),ivec2(vec2(a.y,b.y)));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}

float hill(vec2 p) {
    float a = cp(p.y);
    float ridge = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    float swell = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

vec3 sun() { return normalize(vec3(-0.09,0.099,1.0)); }
vec3 camera() {
    float z = fract(travel)*24.0;
    float a = cp(z);
    float x = (drift-0.5)*0.441-0.091*sin(a)-0.411*(1.0-cos(a));
    return vec3(x,1.377+0.59*(altitude-0.5)+0.053*cos(2.0*wave())+hill(vec2(x,z)),z);
}
vec3 viewRay(vec2 uv) {
    float a = wave();
    float tall = 1.0-smoothstep(0.601,1.497,resolution.x/resolution.y);
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.17);
    film = turn(film,0.008*sin(2.0*a));
    float yaw = 0.261+0.191*tall+0.071*sin(a)+0.089*(drift-0.5);
    vec2 yz = turn(vec2(film.y,0.99-0.251*tall),0.007-0.009*cos(2.0*a)+0.033*tall);
    vec2 xz = turn(vec2(film.x,yz.y),-yaw);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (moved) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!moved) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The axes of the film: right, up and ahead.
mat3 lens() {
    return mat3(normalize(gaze(vec2(1.0,0.5))-gaze(vec2(0.0,0.5))),
        normalize(gaze(vec2(0.5,1.0))-gaze(vec2(0.5,0.0))),gaze(vec2(0.5)));
}
vec3 inLens(vec3 v) {
    mat3 axes = lens();
    return vec3(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}
// The clouds are drawn around the heading of the view, in columns that close
// after a full turn. x is one column, y the bearing in the middle.
vec2 compass() {
    if (!moved) { return vec2(6.28318530718/2061.0,0.281); }
    vec3 aim = gaze(vec2(0.5));
    float grain = 6.28318530718/2061.0;
    return vec2(grain,0.281+grain*floor((atan(aim.x,aim.z+0.00001)-0.281)/grain+0.5));
}
// Remote stones go down behind the ridge. A free eye counts from its own place.
float sunk(vec3 way) {
    float far = way.z;
    if (moved) { far = mix(way.z,length(way.xz),viewShift); }
    return 5.71*smoothstep(24.0,34.0,far);
}
// Past the map the open meadow goes on, mirrored, without stones or shadows.
// The shot itself only draws out the edge.
float foldX(float x) {
    if (!moved || abs(x)<16.0) { return x; }
    float m = 16.0-6.5+abs(x-16.0-13.0*floor((x-16.0)/13.0)-6.5);
    if (x<0.0) { m = -16.0+12.0-abs(-16.0-x-24.0*floor((-16.0-x)/24.0)-12.0); }
    return mix(16.0*(2.0*step(0.0,x)-1.0),m,viewShift);
}
// A high eye sees farther over the steppe.
float sight(float height) {
    if (!moved) { return 1.0; }
    return min(5.0,1.0+0.11*max(0.0,height-2.2));
}

vec4 soil(vec2 p) {
    vec2 q = vec2(clamp(foldX(p.x)*24.0+383.5,0.0,766.998),fract(p.y/24.0)*576.0-0.5);
    vec2 f = fract(q);
    ivec2 a = ivec2(floor(q));
    a.y = (a.y+576)%576;
    ivec2 b = ivec2(a.x+1,(a.y+1)%576);
    vec4 u = mix(texelFetch(landTex,a,0),texelFetch(landTex,ivec2(b.x,a.y),0),f.x);
    vec4 v = mix(texelFetch(landTex,ivec2(a.x,b.y),0),texelFetch(landTex,b,0),f.x);
    return mix(u,v,f.y);
}

float soilDepth(vec3 eye, vec3 ray, float farT) {
    float none = 180.0;
    float last = 48.0;
    if (moved) {
        none = 60000.0;
        last = 48.0*sight(eye.y);
    }
    if (ray.y>= -0.0171 && (!moved || eye.y>0.72)) { return none; }
    float a = (eye.y-0.683)/(-ray.y);
    if (moved) { a = max(0.05,(eye.y-0.683)/max(0.001,-ray.y)); }
    float previous = a;
    for (int i = 0; i<112; i++) {
        if (a>farT || a>last) { break; }
        vec3 p = eye+ray*a;
        float gap = p.y-soil(p.xz).x;
        if (gap<0.0027) {
            for (int j = 0; j<4; j++) {
                float m = 0.5*(a+previous);
                vec3 h = eye+ray*m;
                if (h.y-soil(h.xz).x>0.0027) { previous = m; }
                else { a = m; }
            }
            return a;
        }
        previous = a;
        a += max(0.011+0.0017*a,gap/max(0.1,0.361-ray.y));
    }
    return none;
}
vec4 storm(vec2 p) {
    vec2 grid = compass();
    float az = p.x-grid.y;
    az -= 6.28318530718*floor(az/6.28318530718+0.5);
    vec2 q = clamp(vec2(az/grid.x+448.0,(p.y+0.021)*(288.0/0.811))-vec2(0.5),vec2(0.0),vec2(894.997,286.997));
    ivec2 a = ivec2(q);
    vec2 f = fract(q);
    vec4 u = mix(texelFetch(weatherTex,a,0),texelFetch(weatherTex,a+ivec2(1,0),0),f.x);
    vec4 v = mix(texelFetch(weatherTex,a+ivec2(0,1),0),texelFetch(weatherTex,a+ivec2(1),0),f.x);
    return mix(u,v,f.y);
}
vec3 sky(vec3 ray, float x) {
    float sBoost = 0.60+0.58*sunlight;
    float up = sat(ray.y);
    float h = ray.y/max(0.31,length(ray.xz));
    vec3 sunDir = sun();
    float sunDot = sat(dot(ray,sunDir));
    vec2 delta = vec2(x+0.08976,h-0.09861);
    float dist = length(delta);
    vec3 zenCol = vec3(0.036,0.095,0.245);
    vec3 midCol = mix(vec3(0.14,0.22,0.36),vec3(0.361,0.301,0.271)*sBoost,pow(sunDot,7.8));
    vec3 horCol = mix(vec3(0.321,0.311,0.331),vec3(0.713,0.459,0.217)*sBoost,pow(sunDot,2.35));
    vec3 c = mix(horCol,midCol,smoothstep(0.008,0.231,up));
    c = mix(c,zenCol,smoothstep(0.161,0.491,up));
    float angular = atan(delta.y,delta.x+0.000001);
    float fan = 0.5+0.317*sin(13.0*angular+0.4)+0.317*cos(23.0*angular-0.9);
    float sunRays = pow(sat(fan),2.4)*exp(-6.71*dist);
    c += vec3(0.95,0.62,0.26)*sunRays*0.271*sBoost;
    c += vec3(0.31,0.18,0.06)*pow(sunDot,12.0)*0.28*sBoost;
    c += vec3(1.35,0.88,0.42)*pow(sunDot,95.0)*0.387*sBoost;
    if (h>0.011) {
        vec4 cloud = storm(vec2(x,h));
        vec2 flow = vec2(sin(wave())*0.071,cos(wave())*0.041);
        float feather = fbm4Clean(vec2(x,h)*vec2(97.1,207.3)+flow*31.3);
        vec3 back = cloud.rgb*(0.89+0.23*feather)+cloud.w*c;
        vec2 lane = vec2(x,h)*vec2(6.17,23.37)+flow;
        float web = fbm4Clean(lane);
        float n = fbm4Clean(lane*2.41+vec2(web,-web)*1.631);
        float deck = 0.131+0.097*cos(4.11*x-1.791)+0.041*n;
        float body = bell((h-deck)*16.31);
        float fringe = smoothstep(0.317,0.671,web+0.241*n+0.079*feather)*body;
        float halo = bell((web+0.171*n-0.449)*13.73);
        float fire = exp(-5.971*dist)*sunlight;
        vec3 cirrus = mix(vec3(0.041,0.069,0.117),vec3(0.411,0.459,0.477),n);
        cirrus += vec3(1.671,0.813,0.191)*fire*(0.297+halo);
        float weight = smoothstep(0.19,0.43,abs(x+0.031));
        back = mix(back,cirrus,fringe*(0.28+0.621*weight)*smoothstep(0.013,0.077,dist));
        back += vec3(1.37,0.813,0.471)*body*halo*fire*(0.311+feather);
        back += vec3(0.091,0.141,0.211)*web*cloud.w;
        float window = bell((x+0.427)*5.53)*bell((h-0.271+0.057*web)*8.317);
        back += vec3(1.217,0.893,0.563)*window*sq(0.331+web*0.391+n*0.519);
        vec3 zenith = mix(c*vec3(0.81,0.917,0.971),vec3(0.197,0.231,0.279),0.171+0.57*web);
        zenith *= 0.437+0.891*n+0.31*feather;
        if (moved && h>0.591) {
            // Overhead the clouds lie flat, the bearings would run together there.
            vec2 lying = ray.xz/max(0.25,ray.y)*7.1+flow;
            float cover = fbm4Clean(lying);
            float fleece = fbm4Clean(lying*2.41+vec2(cover,-cover)*1.631);
            vec3 dome = mix(c*vec3(0.81,0.917,0.971),vec3(0.197,0.231,0.279),0.171+0.57*cover)*(0.437+0.891*fleece+0.31*fbm4Clean(lying*9.3));
            zenith = mix(zenith,dome,viewShift);
        }
        c = mix(back,zenith,smoothstep(0.591,0.791,h));
    }
    float aperture = 0.223+0.217*noise2(vec2(17.13*cos(angular),17.13*sin(angular)))+0.071*cos(73.0*angular);
    c += vec3(0.311,0.161,0.059)*exp(-13.17*dist)*sBoost*aperture;
    c += vec3(4.713,2.119,0.817)*bell(dist*49.1)*sunlight;
    c += vec3(14.31,11.71,7.331)*(1.0-smoothstep(0.008,0.013,dist))*sunlight;
    return c;
}
vec3 horizon(vec3 ray, vec3 light, float az) {
    float h = ray.y;
    if (h>0.057) { return light; }
    vec3 col = light;
    float facing = pow(sat(dot(ray,sun())),5.11);
    for (int i = 0; i<6; i++) {
        float k = float(i);
        float x = az*(2.11+0.611*k)+k*5.71;
        float terrain = fbm4Clean(vec2(x,9.7+k));
        float ridge = 0.019-0.0131*k+0.051*(terrain-0.5)+0.009*sin(x*2.41)+0.0027*(noise2(vec2(x*41.0,k))-0.51);
        float lightGap = smoothstep(0.001,0.017,ridge-h);
        float key = sat(0.103+0.87*facing+0.071*sin(x*3.73));
        vec3 valley = mix(vec3(0.061,0.104,0.161),vec3(0.389,0.241,0.077),key);
        valley *= (0.531+0.43*terrain+0.33*lightGap);
        float glow = exp(-sq(0.133*k+0.29))*(0.133+0.547*haze);
        vec3 dust = mix(vec3(0.171,0.217,0.271),vec3(1.113,0.663,0.261),facing);
        float t = 1.0-smoothstep(ridge-0.0031,ridge+0.0013,h);
        col = mix(col,mix(valley,dust,glow),t);
    }
    float row = h+0.00171*cos(23.11*az+0.713*h);
    float field = 0.537+0.511*fbm4Clean(vec2(az*121.7,h*913.1))+0.473*fbm4Clean(vec2(az*9.71,row*571.31));
    return col*mix(1.0,field,1.0-smoothstep(-0.051,0.021,h));
}

vec3 localSpace(vec3 p, float yaw) {
    vec2 q = turn(p.xz,-yaw);
    return vec3(q.x,p.y,q.y);
}
// Plane intersections define torn shoulders, chamfered edges and
// flat facets. A second, finer displacement opens the frost joints.
float granite(vec3 p, vec4 size, int id) {
    float seed = size.w;
    vec3 q = p;
    float v = 0.5+0.5*p.y/size.y;
    float flare = 0.0;
    float tilt = 0.137*(seed-0.477);
    if (id>=3 && id<10) { tilt = 0.209*(seed-0.471)+0.039*sin(float(id)*3.97); }
    if (id==2) {
        tilt = 0.0;
        q.y -= 0.027*p.x-0.013*p.z+0.071*(1.0-sq(p.x/size.x))+0.041*sin(3.81*p.x+0.57)+0.013*sin(9.91*p.x+1.41*p.z);
        q.z += 0.029*p.x+0.041*cos(2.73*p.x);
        flare = 0.063*sin(2.373*p.x-0.871);
    } else {
        q.x -= p.y*tilt;
        q.z += 0.071*p.y*(seed-0.68);
        flare = 0.047-0.081*v*v+0.101*bell(v*5.11)+0.037*cos(p.y*4.13+seed*6.31);
    }
    float x = abs(q.x+0.039*q.z)-size.x-flare;
    float y = abs(q.y-p.x*tilt)-size.y;
    float z = abs(q.z+0.127*q.x)-size.z-0.73*flare;
    float h = max(max(x,y),z);
    if (id==2) {
        float shoulder = 0.251+0.043*cos(4.71*q.x);
        h = max(h,0.719*(z+y+shoulder));
        h = max(h,0.677*(x+z+0.271)+0.277*y);
    } else {
        h = max(h,0.667*(x+0.173)+0.531*(z+0.13)+0.377*(y+0.091));
    }
    h = max(h,0.711*(x+z+0.191+0.093*seed));
    h = max(h,0.817*y+0.579*(x+0.171));
    h = max(h,0.647*(y+z+0.141));
    float bank = 0.211+0.121*seed;
    h = max(h,0.737*x-0.653*q.z+0.293*y+0.61*bank-0.453*size.z);
    if (id!=2) {
        h = max(h,q.z*0.791+0.587*x+0.207*p.y-0.866*size.z-0.091);
        h = max(h,-0.311*q.x+0.711*z+0.673*y-0.059);
        h = max(h,0.581*q.x+0.17*q.y+0.81*q.z-0.891*size.x-0.181);
    }
    if (h>0.139) { return h-0.076; }
    vec2 uv = vec2(q.x+0.3*q.y,q.z+0.617*q.y)+vec2(27.311*seed);
    float flake = noise2(uv*2.117);
    float cleft = abs(noise2(q.zy*1.73+vec2(flake*0.411,seed+0.591*q.x))-0.51);
    float chip = noise2(vec2(q.x-0.711*q.z,q.y+0.511*q.z)*8.971);
    float lift = 0.103*abs(flake-0.491)+0.061*cleft+0.023*chip-0.047;
    if (id==2) { lift *= 0.911+0.271*p.y; }
    return h+lift;
}
vec3 facet(vec3 p, vec4 size, int id) {
    // The slope from the four corners of a tetrahedron, by one call. Direct3D would
    // write out a loop whose length it knows.
    vec3 g = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        vec3 k = vec3(0.004,-0.004,-0.004);
        if (i==1) { k = vec3(-0.004,-0.004,0.004); }
        if (i==2) { k = vec3(-0.004,0.004,-0.004); }
        if (i==3) { k = vec3(0.004); }
        g += k*granite(p+k,size,id);
    }
    return normalize(g+vec3(0.0000001));
}

vec2 volumeAt(vec3 p) {
    vec3 q = min(fract(p)*64.0,vec3(63.99991));
    float z = floor(q.z);
    vec2 tile = vec2(z-8.0*floor(z/8.0),floor(z/8.0));
    vec2 coord = q.xy+tile*65.0;
    ivec2 i = ivec2(coord);
    vec2 u = fract(coord);
    vec4 a = mix(texelFetch(vaporTex,i,0),texelFetch(vaporTex,i+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(vaporTex,i+ivec2(0,1),0),texelFetch(vaporTex,i+ivec2(1,1),0),u.x);
    vec4 f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
// Folded strata carry deep cleavage and denser pits at a finer scale.
vec4 crust(vec3 q, float seed) {
    vec3 r = q+vec3(seed*4.731);
    float base = volumeAt(r*0.417).x;
    // Sample a skewed, unbounded lattice for the fine relief. The
    // storm volume repeats too soon for the rock's short wavelengths.
    vec2 sheet = vec2(r.x+0.677*r.z,r.y-0.571*r.x+0.317*r.z);
    float grit = noise2(sheet*39.117+vec2(1.173*base));
    float grain = volumeAt(r*1.917+vec3(0.13*base)).x;
    float vein = volumeAt(q*vec3(0.591,0.157,0.479)+vec3(seed+base*0.091)).x;
    float chip = abs(vein+0.071*(grain-0.51)-0.531);
    float vCrack = bell(chip*61.1);
    float fissure = max(bell((grain-0.531)*19.31)*0.34,vCrack);
    float lift = 0.047*base+0.019*grain+0.011*grit-0.013*fissure;
    return vec4(lift,base,grain,fissure);
}
vec3 mineral(vec3 hp, vec3 ray, int index, float d) {
    vec4 item = texelFetch(poseTex,ivec2(index,0),0);
    vec4 size = texelFetch(poseTex,ivec2(index,1),0);
    int id = index%14;
    float drop = sunk(item.xyz-station());
    vec3 q = localSpace(hp-item.xyz+vec3(0.0,drop,0.0),item.w);
    vec3 normal = facet(q,size,id);
    float seed = size.w;
    float e = 0.0021+0.000397*d;
    // The crust at the place and one step along each axis, by one call.
    vec4 b = vec4(0.0);
    vec3 db = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<4; i++) {
        vec3 at = q;
        if (i==1) { at.x += e; }
        if (i==2) { at.y += e; }
        if (i==3) { at.z += e; }
        vec4 relief = crust(at,seed);
        if (i==0) { b = relief; }
        if (i==1) { db.x = relief.x; }
        if (i==2) { db.y = relief.x; }
        if (i==3) { db.z = relief.x; }
    }
    db -= vec3(b.x);
    vec3 g = db/e;
    float cone = d*rigFov()/min(resolution.y,resolution.x);
    float detail = 1.0-smoothstep(0.007,0.043,cone);
    vec3 n = normalize(localSpace(normal-(0.329+0.371*detail)*(g-normal*dot(normal,g)),-item.w));
    vec2 uvFront = q.xy;
    vec2 uvSide = q.zy;
    vec3 bw = pow(abs(normal),vec3(4.0));
    bw /= max(0.0001,bw.x+bw.y+bw.z);
    float baseGrain = b.y;
    float midGrain = b.z;
    float fissure = b.w;
    vec3 axis = q*74.71+vec3(0.913*baseGrain,1.571*midGrain,-0.71*baseGrain);
    float grit = bw.x*noise2(turn(axis.yz,0.871))+bw.y*noise2(turn(axis.xz,-0.371))+bw.z*noise2(turn(axis.xy,0.481));
    float microGrit = mix(0.5,grit,detail);
    float lAmt = lichen;
    vec3 graniteDark = vec3(0.137, 0.116, 0.097);
    vec3 graniteMid = vec3(0.347, 0.307, 0.251);
    vec3 granitePale = vec3(0.557, 0.49, 0.397);
    vec3 rockCol = mix(graniteDark, graniteMid, sat(baseGrain * 0.52 + midGrain * 0.48));
    rockCol = mix(rockCol, granitePale, smoothstep(0.52, 0.86, midGrain * 0.62 + microGrit * 0.38) * 0.62);
    rockCol *= (1.0 - fissure * 0.42) * (0.84 + 0.32 * microGrit);

    // Bold irregular crusty sage-olive & warm ochre-rust steppe lichen colonies
    float lichenField = fbm4Clean(uvFront * 2.6 + vec2(baseGrain * 1.9, midGrain)) * bw.z
                      + fbm4Clean(uvSide * 2.6 + vec2(midGrain, -baseGrain * 1.7)) * (1.0 - bw.z);
    float sageMask = smoothstep(0.47, 0.53, lichenField + (microGrit - 0.5) * 0.18) * sqrt(lAmt);
    float rustMask = smoothstep(0.514, 0.571, midGrain * 0.58 + lichenField * 0.42) * lAmt;
    rockCol = mix(rockCol, vec3(0.401, 0.419, 0.291), sageMask * 0.84);
    rockCol = mix(rockCol, vec3(0.599, 0.339, 0.129), rustMask * 0.72);

    float u = (hp.y-hill(hp.xz));
    float contact = 0.281+0.719*smoothstep(0.0,0.731,u);
    if (id<2) { contact *= 0.371+0.629*smoothstep(0.01,0.33,size.y-q.y); }
    if (id==2) { contact *= 0.31+0.69*smoothstep(-0.93,0.141,n.y); }
    vec3 speck = q*vec3(33.7,38.43,41.73)+vec3(grit+1.71*midGrain);
    float quartz = bw.x*noise2(turn(speck.yz,-0.37))+bw.y*noise2(turn(speck.xz,0.81))+bw.z*noise2(turn(speck.xy,-0.61));
    float sparkle = mix(0.5,quartz,detail);
    float direct = sat(dot(n,sun()));
    float edge = pow(1.0-sat(-dot(n,ray)),2.9)*smoothstep(-0.171,0.471,dot(n,sun()));
    vec3 skyAmb = mix(vec3(0.241,0.177,0.117),vec3(0.597,0.681,0.797),sat(0.611*n.y+0.43));
    vec3 sunLit = vec3(3.73,1.871,0.639)*pow(direct,0.81)*(0.39+0.87*sunlight);
    vec3 spec = vec3(0.813,0.517,0.339)*pow(sat(dot(n,normalize(sun()-ray+vec3(0.000011)))),9.0)*sparkle;
    float tuft = smoothstep(0.37,0.61,microGrit)*sageMask;
    rockCol += vec3(0.139,0.147,0.077)*tuft*sat(0.391+n.y);
    rockCol *= (0.497+1.177*sparkle)*(1.0-0.51*fissure);
    return (rockCol*(skyAmb+sunLit)+spec+edge*vec3(0.317,0.171,0.073))*contact;
}
vec3 dryEarth(vec3 p, vec3 ray, float d) {
    vec4 ground = soil(p.xz);
    vec2 e = vec2(0.031,0.0);
    vec3 normal = normalize(vec3(ground.x-soil(p.xz+e).x,e.x,ground.x-soil(p.xz+e.yx).x));
    float green = ground.y;
    float lit = ground.z;
    float tussock = ground.w;
    float grit = tile(p.xz*29.0,vec2(4096.0,696.0));
    float flake = tile(p.xz*81.0,vec2(4096.0,1944.0));
    float fur = tile(p.xz*vec2(73.0,15.0)+vec2(1.91*grit),vec2(4096.0,360.0));
    float key = sat(0.211+dot(normal,sun()))*lit;
    vec3 loam = mix(vec3(0.039,0.043,0.009),vec3(0.241,0.203,0.071),sat(0.091+0.397*grit+0.711*flake-0.161*fur));
    vec3 pebbles = mix(vec3(0.027,0.023,0.017),vec3(0.31,0.277,0.221),key);
    loam = mix(loam,pebbles,smoothstep(0.679,0.931,grit));
    float gust = sin(cp(p.z)*7.0+0.711*p.x+1.37*grit+2.0*wave());
    float glint = smoothstep(0.517,0.913,0.691*fur+0.511*tussock+0.11*wind*gust);
    vec3 shadow = vec3(0.033,0.067,0.019);
    vec3 stubble = mix(shadow,vec3(0.139,0.183,0.047),sat(ground.w*0.791+0.181*fur));
    vec3 plume = vec3(1.197,0.813,0.341)*glint*sq(tussock)*lit;
    stubble += plume*smoothstep(3.771,11.11,d)*(0.237+0.417*sunlight);
    vec3 c = mix(loam,stubble,green);
    c *= vec3(0.319,0.361,0.417)+vec3(2.493,1.413,0.731)*key*sunlight;
    c *= 0.37+0.71*lit;
    return c*(0.237+1.071*flake+0.43*grit+0.611*fur);
}
vec3 backdrop(vec3 rd) {
    float az = atan(rd.x,rd.z);
    float behind = abs(az)-2.9415927;
    vec3 far = vec3(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        if (i==1) {
            if (behind<=0.0 || !moved) { break; }
            // Behind the shot both ends of the panorama run into each other.
            az -= 6.28318530718*(2.0*step(0.0,az)-1.0);
        }
        // The furthest ridge covers the sky completely below this slope.
        vec3 air = vec3(0.0);
        if (rd.y> -0.0201) { air = sky(rd,az); }
        vec3 seen = horizon(rd,air,az);
        if (i==0) { far = seen; } else { far = mix(far,seen,0.5*smoothstep(0.0,0.2,behind)); }
    }
    return far;
}
vec4 draw(vec2 uv) {
    moved = rigChanged();
    if (moved) { viewShift = leaving(); }
    vec3 ro = station();
    vec3 rd = gaze(uv);
    vec2 hit = texelFetch(stoneTex,ivec2(uv*vec2(textureSize(stoneTex,0))),0).xy;
    float farT = 48.0;
    float reach = sight(ro.y);
    float none = 170.0;
    if (moved) {
        // One dark tone in the ground and in a stone.
        if (ro.y<soil(ro.xz).x || (hit.y>=0.0 && hit.x<0.043)) { return vec4(0.010,0.009,0.007,0.0); }
        farT = 48.0*reach;
        none = 59000.0;
    }
    if (hit.y>=0.0) { farT = hit.x+0.013; }
    float depth = soilDepth(ro,rd,farT);
    vec3 c = vec3(0.0);
    if (hit.y>=0.0 && hit.x<depth) {
        depth = hit.x;
        c = mineral(ro+depth*rd,rd,int(hit.y),depth);
    } else if (depth<none) {
        c = dryEarth(ro+depth*rd,rd,depth);
    }
    // The backdrop stands alone behind all, or fades in over the far steppe.
    float open = 1.0;
    if (depth<=min(none,160.0) || depth<none-10.0) {
        float glow = pow(sat(dot(rd,sun())),7.11);
        vec3 hazeCol = mix(vec3(0.211,0.251,0.331),vec3(0.971,0.531,0.171),glow);
        float fog = (0.0031+0.013*haze)*max(0.0,depth/reach-2.713);
        c = mix(c,hazeCol,1.0-exp(-fog*fog-0.317*fog));
        if (depth<=23.0*reach) { return vec4(c,depth); }
        open = smoothstep(23.1,35.31,depth/reach);
        if (hit.y>=0.0 && hit.x<=depth) {
            // Lower the remote alignment behind the ridge as the
            // intervening haze thickens, keeping the skyline opaque.
            return vec4(mix(c,hazeCol,0.519*open),depth);
        }
    }
    return vec4(mix(c,backdrop(rd),open),depth);
}

void main() { fragColor = draw(v_texCoord); }
