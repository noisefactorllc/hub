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
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D canopyTex;
uniform sampler2D stemsTex;
uniform sampler2D rangeTex;
uniform sampler2D snowTex;
uniform sampler2D depthTex;
uniform sampler2D landTex;
uniform sampler2D mistTex;
in vec2 v_texCoord;
out vec4 fragColor;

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
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float braid(float z) {
    float a = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

vec3 camera() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = 0.617*braid(z+1.33)+2.511*(drift-0.5)+0.147*sin(t);
    float h = 1.313+0.719*(altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3(x,h,z);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.67,1.537,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.211*resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    vec2 yz = turn(vec2(p.y,1.031-0.193*tall),0.073+0.097*(altitude-0.51)+0.014*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(drift-0.5));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float anchor() { return floor(camera().z*32.0); }
// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
mat3 level(vec3 ray) {
    vec3 right = normalize(vec3(ray.z,0.0,-ray.x));
    return mat3(right,vec3(0.0,1.0,0.0),vec3(-right.z,0.0,right.x));
}
vec3 station() {
    vec3 eye = camera();
    if (rigChanged()) {
        mat3 axes = level(viewRay(vec2(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}
vec3 gaze(vec2 uv) {
    if (!rigChanged()) { return viewRay(uv); }
    mat3 axes = level(viewRay(vec2(0.5)));
    return rigDirection(viewRay((uv-vec2(0.5))*rigFov()+vec2(0.5)),axes[0],axes[1],axes[2]);
}
// The ground repeats every 24 m along the stream. Beyond the map the dry
// tundra at its sides goes on, mirrored, without a second stream. The shot
// itself only draws out the edge of the map.
int fold(int i) {
    if (i<0) {
        int m = (-1-i)%576;
        return int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    if (i>1151) {
        int m = (i-1152)%576;
        return 1151-int(floor(float(min(m,575-m))*leaving()+0.5));
    }
    return i;
}
int around(int i) {
    int offset = i-768*(i/768);
    if (offset<0) { return offset+768; }
    return offset;
}
// The corner of the plot of plants around the eye, in whole cells.
ivec2 plot() { return ivec2(floor(station().xz*32.0))-ivec2(256); }
// The mountains stand around the valley. An eye that leaves the shot sees them
// shift, but it never reaches them.
vec2 astray(vec2 way) { return way*22.0/sqrt(484.0+dot(way,way)); }
// The map of the mountains follows the heading, in steps that close after a
// full turn. x is one step, y the step in the middle.
vec2 compass() {
    if (!rigChanged()) { return vec2(2.431/1536.0,0.0); }
    vec3 aim = gaze(vec2(0.5));
    float wide = atan(0.5*resolution.x*rigFov()/min(resolution.y,1.211*resolution.x),1.031)+0.12;
    float grain = mix(2.431/1536.0,6.28318530718/floor(3970.0/max(1.0,wide/1.2155)),leaving());
    return vec2(grain,floor(atan(aim.x,aim.z+0.00001)/grain+0.5));
}
// A high eye sees farther over the tundra.
float sight(float height) {
    if (!rigChanged()) { return 1.0; }
    return min(4.7,1.0+0.09*max(0.0,height-2.5));
}
vec4 fieldAt(vec2 p) {
    vec2 q = vec2(p.x*32.0+575.5,p.y*32.0-anchor()-0.5);
    if (!rigChanged()) { q = clamp(q,vec2(0.0),vec2(1150.999,766.999)); }
    ivec2 a = ivec2(floor(q));
    ivec2 e = a+ivec2(1);
    if (rigChanged()) {
        a = ivec2(fold(a.x),around(a.y));
        e = ivec2(fold(e.x),around(e.y));
    }
    vec2 u = fract(q);
    vec4 c = mix(texelFetch(landTex,a,0),texelFetch(landTex,ivec2(e.x,a.y),0),u.x);
    vec4 b = mix(texelFetch(landTex,ivec2(a.x,e.y),0),texelFetch(landTex,e,0),u.x);
    return mix(c,b,u.y);
}
vec4 clouds(vec2 p) {
    vec2 uv = fract(p)*640.0-vec2(0.5);
    ivec2 a = (ivec2(floor(uv))+ivec2(640))%ivec2(640);
    ivec2 b = (a+ivec2(1))%ivec2(640);
    vec4 x = texelFetch(mistTex,a,0);
    vec4 y = texelFetch(mistTex,ivec2(b.x,a.y),0);
    vec4 z = texelFetch(mistTex,ivec2(a.x,b.y),0);
    vec4 w = texelFetch(mistTex,b,0);
    vec2 f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

// Sum the slopes of dispersive capillaries. Opposite sweeps carry
// the small ripples through the wider standing wave at the fork.
vec3 waterNormal(vec2 p) {
    float t = wave();
    float a = cp(p.y);
    float u = cos(3.11*p.x+19.0*a-2.0*t+0.57*sin(3.0*a));
    float v = cos(-9.611*p.x+33.0*a+3.0*t+1.1*u);
    float w = cos(12.0*p.x+57.0*a-4.0*t+0.71*v);
    float grit = tile(p*vec2(13.17,29.0),vec2(1024.0,696.0))-0.5;
    float fine = tile(p*vec2(16.67,49.0)+vec2(0.39*v,0.39*u),vec2(1024.0,1176.0))-0.5;
    return normalize(vec3((u-1.41*v+0.71*w+1.57*fine)*0.0057*ripples,1.0,(2.37*u+1.03*v-0.56*w+1.937*grit+0.641*fine)*0.0073*ripples));
}
// Clouds in w, and the light of the curtain.
vec4 curtain(float az, float h, float t) {
    vec4 result = vec4(0.0,0.0,0.0,1.0);
    vec2 polar = vec2(az,asin(min(1.0,h)));
    vec4 cloud = clouds(polar*vec2(0.41,1.37)+vec2(0.027*cos(t),0.031*sin(t)));
    result.w = 0.931+0.141*cloud.z;
    if (aurora>0.0001 && (h<0.8 || !rigChanged())) {
        // Integrate fine rays on a pleated luminous curtain.
        vec3 light = vec3(0.0);
        for (int i = 0; i<17; i++) {
            float z = float(i)/16.0;
            float x = (az-0.243)*(0.811+0.267*z)-0.081*sin(t)+0.131*z;
            vec4 fiber = clouds(vec2(0.637*x,0.093*z)+vec2(0.013*cos(2.0*t),0.021*sin(t)));
            float path = x+0.133*(fiber.y-0.5)+0.041*sin(6.17*x+0.871*cos(t));
            float fold = path*11.19+1.091*sin(7.11*path-0.97*cos(t))+0.371*sin(t);
            float elevation = 0.203+0.041*cos(8.31*path+0.67*sin(t))+0.031*sin(17.917*path+0.67*cos(t));
            elevation += 0.067*(fiber.z-0.5)+0.063*(z-0.47);
            float ribbon = bell((z-0.47-0.213*sin(fold))*5.11);
            float y = h-elevation;
            float shaft = smoothstep(-0.021,0.011,y)*exp(-max(y,0.0)*13.73);
            float base = bell(y*35.0);
            float drape = 0.471+0.437*fiber.w+0.231*cos(fold+0.77*cos(t));
            float intensity = 0.39+0.977*bell((x-0.097)*4.711);
            light += (vec3(0.099,0.461,0.197)*base+vec3(0.053,0.341,0.241)*shaft)*drape*ribbon*intensity;
        }
        float ray = 0.439+1.071*noise2(vec2(az*63.771+h*7.171+0.871*cos(t),1.31+sin(t)));
        result = vec4(light*aurora*ray*0.077*smoothstep(0.081,0.181,h),result.w);
    }
    return result;
}
// One star in some of the cells.
float starAt(vec2 grid, float t) {
    vec2 cell = floor(grid);
    float seed = hashCell(ivec2(cell));
    if (seed<=0.879) { return 0.0; }
    vec2 pos = fract(grid)-vec2(0.5);
    vec2 delta = pos-0.61*(vec2(hashCell(ivec2(cell+vec2(3.0))),hashCell(ivec2(cell+vec2(7.0))))-vec2(0.5));
    return (0.61+0.36*sin(2.0*t+seed*133.0))*exp(-dot(delta,delta)*177.0);
}
vec3 polarSky(vec3 rd) {
    float t = wave();
    float az = atan(rd.x,max(0.001,rd.z));
    if (rigChanged()) { az = atan(rd.x,rd.z+0.000001); }
    float h = max(0.0,rd.y);
    float glow = bell((az+0.411)*1.673);
    float notch = bell((az+0.231)*4.717);
    if (rigChanged()) {
        // Overhead, no direction is warmer than another.
        float flank = 1.0-leaving()*smoothstep(0.45,0.95,h);
        glow *= flank;
        notch *= flank;
    }
    vec3 low = mix(vec3(0.259,0.231,0.31),vec3(1.493,0.811,0.511),sat(1.193*glow+0.137*notch));
    vec3 blue = mix(vec3(0.079,0.103,0.176),vec3(0.129,0.113,0.143),glow);
    vec3 sky = mix(low,blue,smoothstep(0.014,0.287,h));
    sky += vec3(1.091,0.597,0.131)*notch*exp(-h*11.0);
    sky += vec3(0.141,0.087,0.097)*glow*bell((h-0.182)*9.391);
    sky *= 1.0-0.567*smoothstep(0.191,0.873,h);
    if (h>0.049) {
        vec2 polar = vec2(az,asin(min(1.0,h)));
        vec2 grid = polar*83.0;
        float sparkle = 0.0;
        float over = 0.0;
        if (rigChanged()) {
            // The cells close after a full turn. Overhead they lie flat.
            float turned = leaving();
            grid.x = az*mix(83.0,83.0788803,turned);
            over = turned*smoothstep(0.62,0.82,polar.y);
        }
        if (over<1.0) { sparkle = starAt(grid,t); }
        if (over>0.0) { sparkle = mix(sparkle,starAt(rd.xz*166.0/(1.0+h)+vec2(500.0),t),over); }
        sky += vec3(0.73,0.79,1.0)*stars*sparkle*smoothstep(0.057,0.39,h);
        vec4 veil = curtain(az,h,t);
        float behind = abs(az)-2.9815927;
        if (behind>0.0 && rigChanged()) {
            // Behind the shot both ends of the sky run into each other.
            veil = mix(veil,curtain(az-6.28318530718*(2.0*step(0.0,az)-1.0),h,t),0.5*smoothstep(0.0,0.16,behind));
        }
        if (over>0.0) { veil.w = mix(veil.w,1.0,over); }
        sky *= veil.w;
        sky += veil.rgb;
    }
    return sky;
}
vec4 ridgeHeight(int column, int row, float f) {
    ivec2 lo = ivec2(column,clamp(row,0,191));
    return mix(texelFetch(rangeTex,lo,0),texelFetch(rangeTex,lo+ivec2(1,0),0),f);
}

// Where the shot sees a point of the mountains, as a share of the width of its
// map and as a height. z is 1 for what lies ahead of the shot, 0 behind it.
vec3 fromShot(vec3 rd, float r) {
    vec3 eye = station();
    vec3 shot = camera();
    vec2 way = astray(eye.xz-shot.xz)+rd.xz*(r/max(0.0001,length(rd.xz)));
    float az = atan(way.x,way.y+0.000001);
    float a = abs(az);
    float ahead = 1.0-smoothstep(1.2155,1.71,a);
    // Behind the shot the pattern runs back, so it closes.
    if (a>1.2155) { a = 0.6310944*(3.14159265-a); }
    float rise = (eye.y+rd.y*(r/max(0.0001,length(rd.xz)))-shot.y)/max(3.0,length(way));
    return vec3(0.5+(2.0*step(0.0,az)-1.0)*a/2.431,rise/sqrt(1.0+rise*rise),ahead);
}
vec3 ridgeLight(int ix, int iz, float u, vec4 field, vec3 rd, float r) {
    float across = ridgeHeight(ix+1,iz,u).y-ridgeHeight(ix-1,iz,u).y;
    float along = ridgeHeight(ix,iz+1,u).y-ridgeHeight(ix,iz-1,u).y;
    vec3 n = normalize(vec3(-across/(0.003166*r),1.0,-along/1.14));
    float x = (float(ix)+0.5+u)/1536.0;
    float rise = rd.y;
    float ahead = 1.0;
    float side = n.x;
    float dawn = 0.0;
    if (rigChanged()) {
        // The pattern stays on the rock when the eye moves.
        vec3 seen = fromShot(rd,r);
        x = seen.x;
        rise = seen.y;
        ahead = seen.z;
        side = n.x*(2.0*ahead-1.0);
        dawn = -0.476*n.z*(1.0-ahead);
    }
    float strata = 0.073*sin(21.1*x+1.7)+0.039*sin(47.19*x);
    vec2 face = vec2(x,rise)*vec2(31.7,21.0);
    vec4 fold = clouds(face*0.41);
    vec4 ice = clouds(vec2(face.x*0.937+face.y*0.27+0.086*fold.y,face.y*0.44));
    float fiss = (face.x+0.211*face.y+0.371*fold.z)*2.71;
    vec4 wind = clouds(vec2(fiss,rise+1.17*strata));
    float gully = 1.0-abs(wind.y*2.0-1.0);
    float high = smoothstep(0.019,0.119,field.x);
    float deposits = (0.19*n.y+0.091*n.x+0.14*field.w+0.217*fold.z+0.227*gully+0.171*ice.w+0.173*wind.w);
    float snow = smoothstep(0.639,0.853,deposits)*field.z*high*(0.271+0.837*smoothstep(0.371,0.693,fold.x+0.33*ice.z));
    float rib = 0.44*face.x+face.y+0.216*fold.z+0.211*wind.z;
    float snowbank = smoothstep(0.717,0.937,0.871*clouds(vec2(rib*0.493,0.09*face.x)).w+0.31*gully);
    snow = sat(snow+snowbank*field.z*high*smoothstep(0.337,0.651,x));
    float sun = sat(0.31+0.617*n.y-0.476*side+dawn);
    float fissure = sat(0.31*fold.y+0.33*ice.w+0.29*ice.z+0.19*gully);
    vec3 rock = mix(vec3(0.023,0.027,0.041),vec3(0.086,0.071,0.067),fissure);
    vec3 frost = vec3(0.369,0.393,0.464)*(0.37+0.613*ice.z);
    vec3 color = mix(rock,frost,snow)*(0.511+0.823*sun);
    color += vec3(0.097,0.053,0.037)*sun*high*pow(sat(side*-1.0),3.0);
    // Exposed schist, moraine and outwash fans at the foot of the pass.
    float glow = bell((x-0.361)*6.11)*ahead;
    float mistY = rd.y+0.017;
    vec2 atlas = vec2(x+0.000331*r,rise);
    vec4 fan = clouds(atlas*vec2(1.917,6.31)+0.017*fold.xy);
    vec4 heath = clouds(atlas*vec2(7.11,31.17)+0.073*fan.xy);
    float wash = sat(0.291*fan.z+0.393*heath.y+0.319*wind.w+0.327*ice.z);
    float edge = 0.013+0.171*abs(x-0.411)+0.071*(fan.z-0.5);
    float base = smoothstep(-0.011,0.036,edge-rise);
    float warm = smoothstep(0.317,0.673,fan.x+0.171*(heath.z-0.53));
    vec3 scree = mix(vec3(0.034,0.029,0.037),vec3(0.171,0.091,0.053),warm*wash);
    scree *= (0.517+0.721*heath.w)*(0.419+0.867*sun);
    color = mix(color+vec3(0.007,0.017,0.037)*high,scree,base*0.731);
    float valleyFloor = 0.006+0.043*(fan.z-0.51)+0.031*(heath.x-0.5);
    float plain = 1.0-smoothstep(valleyFloor-0.033,valleyFloor+0.007,rise);
    vec3 flats = mix(vec3(0.021,0.019,0.017),vec3(0.197,0.111,0.049),sq(wash));
    color = mix(color,flats*(0.37+0.817*heath.w),plain);
    float vapour = bell((mistY-0.023*fan.z-0.057*abs(x-0.419))*73.1);
    if (rigChanged()) { vapour *= 1.0-smoothstep(2.5,7.0,station().y); }
    float fog = sat((r-36.0)*0.00173)+vapour*(0.157+0.597*heath.y)*(0.29+0.619*glow);
    vec3 air = mix(vec3(0.197,0.163,0.237),vec3(0.27,0.237,0.251),glow);
    return mix(color,air,sat(fog));
}

// Color, and how far off the mountain stands. The sky counts as 60000.
vec4 valley(vec3 dir) {
    float h = dir.y/max(0.31,length(dir.xz));
    float az = atan(dir.x,max(0.0001,dir.z));
    float top = 0.369;
    if (rigChanged()) { top = 0.9; }
    float px = clamp((az/2.431+0.5)*1536.0-0.5,1.0,1533.99);
    if (rigChanged()) {
        vec2 grid = compass();
        az = atan(dir.x,dir.z+0.000001)-grid.y*grid.x;
        az -= 6.28318530718*floor(az/6.28318530718+0.5);
        px = clamp(az/grid.x+767.5,1.0,1533.99);
    }
    int ix = int(px);
    float f = fract(px);
    // Find the row first. Its light and the sky are then taken in one place.
    int row = -1;
    vec4 p = vec4(0.0);
    if (h<=top) {
        for (int j = resolution.x<0.0 ? 1 : 0; j<12 && row<0; j++) {
            vec4 high = max(texelFetch(snowTex,ivec2(ix,j),0),texelFetch(snowTex,ivec2(ix+1,j),0));
            if (h<=high.w) {
                for (int i = resolution.x<0.0 ? 1 : 0; i<16 && row<0; i++) {
                    if (h<=high[i/4]) {
                        p = ridgeHeight(ix,j*16+i,f);
                        if (h<=p.x) { row = j*16+i; }
                    }
                }
            }
        }
    }
    vec3 color = vec3(0.0);
    vec3 above = dir;
    float r = 60000.0;
    float lost = 1.0;
    if (row>=0) {
        r = 22.0+(float(row)+0.5)*0.57;
        lost = 0.0;
        if (rigChanged()) {
            // Between two rows the slope is even.
            if (row>0) {
                float before = ridgeHeight(ix,row-1,f).x;
                r -= 0.57*leaving()*(1.0-sat((h-before)/max(0.00001,p.x-before)));
            }
            // From above, the land beyond the mountains is lost in the haze.
            lost = smoothstep(4.0,15.0,station().y)*smoothstep(70.0,130.0,r);
            above = vec3(dir.x,min(0.0,dir.y),dir.z);
        }
        color = ridgeLight(ix,row,f,p,dir,r);
    }
    if (lost>0.0) { color = mix(color,polarSky(above),lost); }
    return vec4(color,r);
}
vec3 tundra(vec3 p, vec3 ray, float d) {
    vec2 q = p.xz;
    vec4 field = fieldAt(q);
    float dx = fieldAt(q-vec2(0.029,0.0)).x-fieldAt(q+vec2(0.029,0.0)).x;
    float dz = fieldAt(q-vec2(0.0,0.029)).x-fieldAt(q+vec2(0.0,0.029)).x;
    vec3 n = normalize(vec3(dx,0.058,dz));
    float fine = tile(q*vec2(39.711,39.0),vec2(4096.0,936.0));
    float grain = tile(q*vec2(89.173,87.0),vec2(4096.0,2088.0));
    float mat = tile(q*vec2(6.781,7.0),vec2(512.0,168.0));
    float dry = smoothstep(0.021,0.143,p.y);
    float lobe = smoothstep(0.216,0.813,0.479*fine+0.621*grain);
    float clump = sat(0.229+0.53*fine+0.471*mat);
    vec3 peat = mix(vec3(0.013,0.009,0.009),vec3(0.084,0.057,0.027),clump);
    vec3 heather = mix(vec3(0.113,0.071,0.026),vec3(0.381,0.123,0.025),lobe);
    vec3 leaf = mix(vec3(0.113,0.013,0.009),vec3(0.631,0.039,0.013),lobe);
    vec3 moss = mix(vec3(0.131,0.141,0.09),vec3(0.621,0.657,0.518),lobe);
    vec3 gravel = mix(vec3(0.019,0.019,0.027),vec3(0.199,0.201,0.217),lobe);
    vec3 color = mix(peat,heather,foliage*mat);
    color = mix(color,leaf,field.z*foliage*clump);
    color = mix(color,moss,sat(field.y*lichen*clump*1.297));
    float seed = tile(q*vec2(21.017,23.0),vec2(1024.0,552.0));
    float shale = 1.0-smoothstep(0.091,0.153,abs((fine-grain)*0.231+seed-0.517));
    gravel *= 0.57+0.553*shale;
    gravel += vec3(0.141,0.117,0.113)*pow(sat(fine*grain),3.0);
    color = mix(color,gravel,field.w);
    color = mix(peat*0.39+gravel*0.31,color,dry);
    float direct = sat(dot(n,normalize(vec3(-0.47,0.411,0.831))));
    float grazing = pow(1.0-sat(-dot(n,ray)),3.0);
    vec3 light = vec3(0.279,0.329,0.329)*(0.33+0.667*n.y)+vec3(0.633,0.417,0.219)*direct;
    color *= light*(0.673+0.791*grain+0.23*fine);
    color += vec3(0.117,0.079,0.049)*grazing*direct;
    color += vec3(0.083,0.053,0.017)*smoothstep(3.0,9.31,d)*field.z*direct*grain;
    float rocky = smoothstep(0.197,0.741,field.w);
    color += vec3(0.146,0.107,0.093)*rocky*grazing*grain;
    return color;
}
// Traverse the near canopy in world space. Each stand carries
// forked reindeer lichen, paired bearberry leaves or a bent sedge.
// The rows are crossed along the axis the ray follows most. Quarter counts
// the right angles between that axis and the shot.
vec2 toRows(vec2 v, int quarter) {
    if (quarter==1) { return vec2(-v.y,v.x); }
    if (quarter==2) { return vec2(-v.x,-v.y); }
    if (quarter==3) { return vec2(v.y,-v.x); }
    return v;
}
ivec2 standAt(int i, int row, int quarter) {
    if (quarter==1) { return ivec2(row,-1-i); }
    if (quarter==2) { return ivec2(-1-i,-1-row); }
    if (quarter==3) { return ivec2(-1-row,i); }
    return ivec2(i,row);
}
vec3 plantRows(vec3 origin, vec3 way, vec3 backdrop, float limit, bool fromSide) {
    if (limit>8.331) { return backdrop; }
    vec3 eye = origin;
    vec3 ray = way;
    int quarter = 0;
    ivec2 corner = ivec2(-256,0);
    float square = 1.0;
    float base = anchor();
    if (rigChanged()) {
        float turned = leaving();
        if (fromSide) {
            quarter = 1;
            if (way.x<0.0) { quarter = 3; }
        } else if (way.z<0.0) { quarter = 2; }
        vec2 stand = origin.xz;
        vec2 to = way.xz;
        float plan = length(to);
        float lean = turned*max(0.0,1.1-plan/max(0.0001,-way.y));
        if (way.y<0.0 && plan>0.0001) {
            // Seen from above, the plants lie down away from the eye.
            vec2 tilt = to*(-way.y*lean/plan);
            stand -= tilt*limit;
            to += tilt;
        }
        vec2 p = toRows(stand,quarter);
        vec2 q = toRows(to,quarter);
        eye = vec3(p.x,origin.y,p.y);
        ray = vec3(q.x,way.y,q.y);
        corner = plot();
        base = 0.0;
        // Every plant turns its face to the eye.
        square = mix(1.0,ray.z/max(0.0001,length(ray.xz)),turned);
    }
    if (ray.z<0.037) { return backdrop; }
    float inv = 1.0/ray.z;
    float start = max(0.173,limit*ray.z-0.853);
    float first = ceil((start+eye.z)*32.0-0.5)-base;
    vec3 color = vec3(0.0);
    float trans = 1.0;
    float size = 0.711*rigFov()/min(resolution.y,resolution.x*1.211);
    for (int j = 0; j<29; j++) {
        float z = first+float(j);
        float rz = (z+base+0.5)/32.0-eye.z;
        float t = rz*inv;
        if (trans<0.037 || t>limit+0.011) { break; }
        vec2 p = eye.xy+t*ray.xy;
        int center = int(floor(p.x*32.0))+256;
        float blur = max(0.0011,t*size);
        ivec2 cell = standAt(center-256,int(z),quarter)-corner;
        if (min(cell.y,511-cell.y)<0) { continue; }
        vec4 reaches = texelFetch(canopyTex,ivec2(clamp(cell.x,0,511),cell.y),0);
        vec2 coverY = reaches.xy;
        if (quarter==1 || quarter==3) { coverY = reaches.zw; }
        float pad = abs(ray.y*inv)*0.01451+0.00731+blur;
        if (p.y>coverY.y+pad || p.y<coverY.x-pad) { continue; }
        for (int k = -3; k<=3; k++) {
            int i = center+k;
            cell = standAt(i-256,int(z),quarter)-corner;
            if (min(min(cell.x,cell.y),511-max(cell.x,cell.y))<0) { continue; }
            vec4 plant = texelFetch(stemsTex,cell,0);
            float y = p.y-plant.x;
            if (y< -0.034 || y>0.157) { continue; }
            float seed = plant.z;
            float jitter = fract(seed*7.73)-0.5;
            vec2 nudge = toRows(vec2(-0.0253*jitter,(fract(seed*193.31)-0.5)*0.029),quarter);
            vec2 reach = ray.xy*(nudge.y*inv);
            float x = (p.x-(float(i)-255.5)/32.0-nudge.x+reach.x)*square;
            y += (fract(seed*33.93)-0.5)*0.0131+reach.y;
            float twist = fract(seed*41.71);
            float lean = 0.711*plant.y;
            float a = fract(seed*19.71);
            float h = 0.013+0.023*seed;
            if (plant.w>2.5) { h = 0.019+0.073*seed*seed; }
            float u = y/h;
            if (u>1.0+blur/h || u< -0.37) { continue; }
            float offset = x-y*lean+(twist-0.5)*0.197*y;
            float radiusX = 0.027+2.17*blur;
            if (plant.w<0.5 || plant.w>2.5) { radiusX = 0.004+1.07*blur+max(0.0,y)*0.527; }
            if (abs(offset)>radiusX) { continue; }
            float litSide = 0.49+0.51*fract(seed*47.1);
            float grain = 0.51+0.49*hashCell(ivec2(vec2(floor(x*337.0+seed*93.71),floor(y*313.0))));
            float mixLight = sat(0.11+0.71*grain+0.341*a+0.27*litSide);
            float gap = 1.0;
            float lit = 0.3;
            vec3 paint = vec3(0.0);
            if (plant.w<0.5 || plant.w>2.5) {
                float spread = (0.29+0.213*a)*y*(1.0-0.41*u);
                float across = abs(offset-0.313*y*u*(twist-0.51));
                float blade = min(across,abs(across-spread));
                float thin = 0.00231-0.00181*sat(u);
                gap = blade-thin;
                lit = 0.253+0.691*a+0.31*sat(u);
                paint = mix(vec3(0.027,0.027,0.011),vec3(0.341,0.173,0.041),seed);
                if (plant.w<0.5) { paint = vec3(0.077,0.093,0.041); }
                if (a>0.861 && u>0.79) {
                    gap = min(gap,across-0.0039);
                    paint += vec3(0.229,0.167,0.071);
                }
            } else if (plant.w<1.5) {
                float branch = abs(offset)-max(0.0,y-0.231*h)*(0.379+0.263*twist);
                float twine = abs(branch)-max(0.0,y-0.591*h)*0.511;
                gap = abs(twine)-0.0013;
                float relief = 0.0;
                for (int k2 = 0; k2<4; k2++) {
                    float l = float(k2);
                    float skew = fract(seed*931.157+l*0.619);
                    float tipX = (l-1.5)*(0.00339+0.00331*twist);
                    float tipY = h*(0.637+0.273*skew)-0.093*abs(tipX);
                    vec2 local = vec2(offset-tipX,y-tipY);
                    float radius = 0.00371+0.00273*fract(twist*3.71+l*0.381);
                    vec2 q = local/radius;
                    float cap = (length(q)-1.0)*radius;
                    if (cap<gap) {
                        gap = cap;
                        relief = sat(0.361+0.471*q.y-0.373*q.x+0.381*skew);
                        relief *= 0.49+0.701*grain;
                    }
                }
                lit = (0.26+0.67*sat(u)+0.391*relief)*(0.619+0.433*a);
                paint = mix(vec3(0.077,0.071,0.049),vec3(0.389,0.449,0.357),sat(0.713*relief+0.529*a));
            } else {
                float phase = step(0.0,offset);
                float tier = u*(1.73+0.57*a)+0.711*a+0.493*phase;
                float side = abs(offset);
                float q = fract(tier)-0.5;
                float width = 0.0051+0.00313*seed;
                vec2 local = vec2(side-0.00671,q*h*0.427);
                local = turn(local,-0.073-0.493*twist-0.281*phase);
                vec2 point = local/vec2(width,0.0033+0.00137*twist);
                float leaf = length(point);
                gap = min(side-0.00107,(leaf-1.0)*0.0051);
                lit = sat(0.63+0.437*u+0.237*point.y-0.379*leaf);
                paint = mix(vec3(0.083,0.008,0.013),vec3(0.491,0.022,0.024),seed);
                paint += vec3(0.117,0.059,0.046)*bell(point.y*5.37)*a;
                paint += vec3(0.349,0.183,0.123)*bell((point.y+0.39)*5.33)*bell((point.x+0.31)*2.67);
            }
            gap = max(gap,max(-y,y-h));
            if (gap>=blur) { continue; }
            float cover = (1.0-smoothstep(-blur,blur,gap))*smoothstep(0.0,0.159,rz-start);
            float rim = sat(-lean+0.33)*pow(sat(u),4.0);
            paint *= (0.31+0.641*lit)*(0.261+0.83*sat(u));
            paint += vec3(0.127,0.093,0.081)*rim;
            paint *= 0.193+0.671*twist+0.291*a;
            color += trans*cover*paint*mixLight;
            trans *= 1.0-cover;
        }
    }
    return mix(color+trans*backdrop,backdrop,smoothstep(3.671,8.291,limit));
}
// At diagonal bearings a single row direction would switch the
// plane of every blade at once. Integrate both orientations there.
vec3 tundraPlants(vec3 origin, vec3 way, vec3 backdrop, float limit) {
    if (limit>8.331) { return backdrop; }
    float across = 0.0;
    if (rigChanged()) {
        float turnWeight = leaving();
        float x = abs(way.x);
        float z = abs(way.z)*mix(3.0,1.0,turnWeight);
        across = smoothstep(-0.12,0.12,(x-z)/max(0.0001,x+z))*turnWeight;
    }
    vec3 color = backdrop;
    for (int axis = 0; axis<2; axis++) {
        if ((axis==0 && across>=1.0) || (axis==1 && across<=0.0)) { continue; }
        vec3 sampleColor = plantRows(origin,way,backdrop,limit,axis==1);
        if (axis==0) { color = sampleColor; }
        else { color = mix(color,sampleColor,across); }
    }
    return color;
}

vec3 stream(vec3 point, vec3 ray, float d, float bank, vec3 n, vec3 bounce, float fade, vec3 echo) {
    vec3 color = echo;
    if (bank<99.0) {
        color = tundra(point+bank*bounce,bounce,d+bank);
        if (d+bank<8.331) {
            vec3 mirror = point-d*bounce;
            color = tundraPlants(mirror,bounce,color,d+bank);
        }
        color *= vec3(0.691,0.763,0.864);
        color = mix(color,echo,fade);
    }
    float depth = max(0.0,-fieldAt(point.xz).x);
    float wavelet = tile(point.xz*vec2(41.17,45.0),vec2(2048.0,1080.0));
    float fresnel = 0.187+0.799*pow(1.0-sat(-dot(n,ray)),3.831);
    vec3 silt = mix(vec3(0.083,0.063,0.059)*(0.41+wavelet),vec3(0.011,0.021,0.027),smoothstep(0.0,0.153,depth));
    return mix(silt,color,sat(fresnel*1.131+0.109));
}
vec4 draw(vec2 uv) {
    vec3 eye = station();
    vec3 ray = gaze(uv);
    vec4 hit = texelFetch(depthTex,ivec2(uv*vec2(textureSize(depthTex,0))),0);
    float d = hit.x;
    vec3 col = vec3(0.0);
    float reach = 1.0;
    float last = 95.0;
    float run = d*ray.z;
    if (rigChanged()) {
        // One dark tone in the ground and under the water.
        if (eye.y<max(0.0,fieldAt(eye.xz).x)) { return vec4(0.006,0.007,0.01,0.0); }
        reach = sight(eye.y);
        last = 59000.0;
        run = d*mix(ray.z,length(ray.xz),leaving())/reach;
        if (d>last) { run = d; }
    }
    float plan = d*length(ray.xz);
    bool open = run>13.71 || (rigChanged() && eye.y>2.5 && plan>22.0);
    // The mirror image in the stream and the view itself look into the valley
    // by the same call. Direct3D would write out a loop whose length it knows.
    vec3 n = vec3(0.0,1.0,0.0);
    vec3 bounce = ray;
    float fade = 0.0;
    if (d<last && hit.z>0.5) {
        vec3 point = eye+ray*d;
        n = waterNormal(point.xz);
        bounce = reflect(ray,n);
        fade = 1.0;
        if (hit.y<99.0) {
            float bend = min(14.0,(23.749-point.z+camera().z)/max(0.017,bounce.z));
            if (rigChanged()) { bend = mix(bend,14.0,leaving()); }
            fade = smoothstep(0.71,1.0,hit.y/max(0.001,bend));
        }
    }
    vec3 echo = vec3(0.0);
    vec4 far = vec4(0.0);
    for (int i = resolution.x<0.0 ? 1 : 0; i<2; i++) {
        bool mirror = i==0;
        if ((mirror && fade>0.0) || (!mirror && open)) {
            vec3 along = ray;
            if (mirror) { along = bounce; }
            vec4 seen = valley(along);
            if (mirror) { echo = seen.rgb; } else { far = seen; }
        }
    }
    if (d<last) {
        vec3 p = eye+ray*d;
        if (hit.z>0.5) { col = stream(p,ray,d,hit.y,n,bounce,fade,echo); }
        else { col = tundra(p,ray,d); }
        float mist = sat((d/reach-6.0)*0.0071);
        col = mix(col,vec3(0.211,0.149,0.141),mist);
    }
    if (open) {
        float share = smoothstep(13.71,23.27,run);
        if (rigChanged() && far.a<plan) {
            // From above, the slopes rise out of the tundra.
            float height = eye.y+ray.y*(far.a/max(0.0001,length(ray.xz)));
            vec2 foot = eye.xz+ray.xz*d;
            height += 1.9*(0.6*noise2(foot*0.17)+0.4*noise2(foot*0.53)-0.5);
            share = max(share,smoothstep(2.5,8.0,eye.y)*smoothstep(0.7,2.3,height));
        }
        if (rigChanged()) { share = max(share,smoothstep(95.0,125.0,plan)); }
        col = mix(col,far.rgb,share);
    }
    col = tundraPlants(eye,ray,col,d);
    return vec4(col,d);
}

void main() { fragColor = draw(v_texCoord); }
