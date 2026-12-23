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
uniform float milkyway;
uniform float stars;
uniform float airglow;
uniform float ripples;
uniform float moonlight;
uniform sampler2D landTex;
uniform sampler2D peakTex;
in vec2 v_texCoord;
out vec4 fragColor;

const float TAU = 6.28318530718;
float sat(float v) { return clamp(v,0.0,1.0); }
float sq(float v) { return v*v; }
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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

// The survey is 64 units wide. Past each edge the desert goes on as the
// mirror image of the survey, which meets it at the same height.
const float EDGE = 31.93;
float fold(float x) {
    float u = wrapMod(x+EDGE,4.0*EDGE);
    return min(u,4.0*EDGE-u)-EDGE;
}

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm4Clean(vec2 coord) {
    vec2 p = coord;
    float s = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2(p.x * 1.624 - p.y * 1.218, p.x * 1.218 + p.y * 1.624) + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float crest(float z) {
    float a = z*(TAU/32.0);
    return -1.743*sin(2.0*a+0.107)-0.471*cos(a-0.21)-0.39*sin(3.0*a+0.257);
}

// Inside a grid cell the ray cuts each bilinear patch in a quadratic.
// Use the nearer positive root, including a tangent within the interval.
float cutPatch(vec4 h, vec2 uv, vec2 vel, float height, float dy, float span) {
    if (height+min(dy,0.0)*span>max(max(h.x,h.y),max(h.z,h.w))) { return 100.0; }
    vec2 sl = h.yz-vec2(h.x);
    float twist = h.x-h.y-h.z+h.w;
    float c = height-h.x-dot(uv,sl)-twist*uv.x*uv.y;
    if (c<=0.0) { return 0.0; }
    float m = dy-dot(vel,sl)-twist*dot(uv,vel.yx);
    float q = -twist*vel.x*vel.y;
    float disc = m*m-4.0*q*c;
    if (disc>=0.0) {
        float denom = sqrt(disc)-m;
        if (denom>0.0000001) {
            float root = 2.0*c/denom;
            if (root<=span) { return root; }
        }
    }
    return 100.0;
}

vec4 channelAt(vec2 at) {
    vec2 p = at;
    if (abs(p.x)>EDGE && rigChanged()) { p.x = fold(p.x); }
    vec2 grid = vec2(clamp(p.x*8.0+255.5,0.001,510.999),wrapMod(p.y*12.0-0.5,384.0));
    ivec2 i = ivec2(int(grid.x),int(grid.y)%384);
    ivec2 j = ivec2(i.x,(i.y+1)%384);
    vec2 f = fract(grid);
    vec4 a = mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(landTex,j,0),texelFetch(landTex,j+ivec2(1,0),0),f.x);
    return mix(a,b,f.y);
}

// Skip empty tiles. Within a cell the height along the ray is quadratic
// because the same bilinear floor is used for contact and shading.
float terrain(vec3 eye, vec3 ray, float limit) {
    vec2 gridOrigin = eye.xz*vec2(8.0,12.0)+vec2(255.5,-0.5);
    vec2 velocity = ray.xz*vec2(8.0,12.0);
    vec2 dir = step(vec2(0.0),velocity);
    vec2 inv = (dir*2.0-vec2(1.0))/max(abs(velocity),vec2(0.0000001));
    if (gridOrigin.x<0.001 || gridOrigin.x>510.999) { return 180.0; }
    float span = min(limit,(mix(0.001,510.999,dir.x)-gridOrigin.x)*inv.x);
    float a = 0.0;
    float checkTo = 0.0;
    for (int k = 0; k<1650; k++) {
        if (a>=span) { break; }
        float h = eye.y+ray.y*a;
        if (ray.y>0.0 && h>4.51) { break; }
        vec2 g = gridOrigin+velocity*(a+0.000026);
        if (g.x<0.0 || g.x>=511.0) { break; }
        if (a>=checkTo-0.000001) {
            vec2 tile = floor(g*0.125);
            vec2 boundary = ((tile+dir)*8.0-gridOrigin)*inv;
            checkTo = min(span,min(boundary.x,boundary.y));
            vec2 roof = texelFetch(peakTex,ivec2(int(tile.x),(int(tile.y)+384)%48),0).xy;
            float ceiling = min(roof.x,roof.y);
            if (min(h,eye.y+ray.y*checkTo)>ceiling) {
                a = max(a+0.00001,checkTo);
                continue;
            }
        }
        vec2 cell = floor(g);
        vec2 next = (cell+dir-gridOrigin)*inv;
        float b = min(span,min(next.x,next.y));
        ivec2 i = ivec2(int(cell.x),(int(cell.y)+3072)%384);
        ivec2 j = ivec2(i.x+1,(i.y+1)%384);

        vec3 ll = texelFetch(landTex,i,0).xyz;
        vec3 lr = texelFetch(landTex,ivec2(j.x,i.y),0).xyz;
        vec3 ul = texelFetch(landTex,ivec2(i.x,j.y),0).xyz;
        vec3 ur = texelFetch(landTex,j,0).xyz;
        vec2 uv = gridOrigin+velocity*a-cell;
        vec4 stoss = vec4(ll.x,lr.x,ul.x,ur.x);
        vec4 slip = vec4(ll.y,lr.y,ul.y,ur.y);
        // The crest varies linearly in this row, so the two sides
        // divide the ray interval at a single, exact crossing.
        float edge = mix(ll.z,ul.z,uv.y)+uv.x*0.125;
        float slope = ray.x+(ul.z-ll.z)*velocity.y;
        float width = max(0.0,b-a);
        vec4 front = stoss;
        vec4 rear = slip;
        if (edge>0.0) { front = slip; rear = stoss; }
        if (edge==0.0 && slope>0.0) { front = slip; rear = stoss; }
        float split = width;
        if (edge*(edge+slope*width)<0.0) { split = -edge/slope; }
        float t0 = cutPatch(front,uv,velocity,h,ray.y,split);
        if (t0<99.0) { return a+t0; }
        if (split<width) {
            float t1 = cutPatch(rear,uv+velocity*split,velocity,h+ray.y*split,ray.y,width-split);
            if (t1<99.0) { return a+split+t1; }
        }
        a = max(a+0.00001,b);
    }
    return 180.0;
}

// March the survey and its mirror images one after another. Nothing in
// it stands higher than 4.51, so an eye above that starts there.
float desert(vec3 eye, vec3 ray, float limit) {
    float start = 0.0;
    if (eye.y>4.51) {
        if (ray.y>-0.0001) { return limit; }
        start = (4.51-eye.y)/ray.y;
        // Beyond 170 the air has taken all of it.
        if (start>170.0) { return limit; }
    }
    for (int k = 0; k<5; k++) {
        if (start>=limit) { break; }
        vec3 p = eye+ray*start;
        float u = wrapMod(p.x+EDGE,4.0*EDGE);
        float side = 1.0;
        if (u>2.0*EDGE) { side = -1.0; }
        vec3 way = vec3(side*ray.x,ray.yz);
        p = vec3(fold(p.x),p.y,wrapMod(p.z,32.0));
        float room = (EDGE-sign(way.x)*p.x)/max(0.0001,abs(way.x));
        float hit = terrain(p,way,min(limit-start,room));
        if (hit<179.0) { return start+hit; }
        start += room+0.0004;
    }
    return limit;
}

float heightAt(vec2 p) {
    vec2 h = channelAt(p).xy;
    return min(h.x,h.y);
}

// Equal area chart centred on the forward axis. Convolve distant
// pinpoints with the pixel footprint, keeping the energy of each star.
vec3 starLayer(vec2 uv, float freq, float odds, float energy, float pixel, float t) {
    vec2 pos = uv*freq+vec2(3.71,-1.133)*freq;
    vec2 i = floor(pos);
    float seed = hash21(ivec2(i));
    if (seed>=odds) { return vec3(0.0); }
    float grade = hash21(ivec2(i+vec2(273.0,37.0)));
    float radius = 0.00029+(0.00043+0.00043*sq(sq(grade)))*sq(sq(grade));
    vec2 delta = vec2(hash21(ivec2(i+vec2(91.0))),hash21(ivec2(i+vec2(511.0,23.0))))-vec2(0.5);
    vec2 d = (fract(pos)-vec2(0.5)-0.673*delta)/freq;
    float area = sq(radius)+sq(pixel);
    float spot = dot(d,d)/area;
    float disc = exp(-spot);
    float halo = sq(grade)*0.041*exp(-0.095*spot);
    float heat = hash21(ivec2(i+vec2(437.0,-113.0)));
    vec3 tint = mix(vec3(0.57,0.739,1.291),vec3(1.43,0.831,0.49),sq(heat));
    float scintillation = 1.0+0.169*sin(3.0*t+91.37*seed);
    return tint*((disc+halo)*energy*scintillation*(0.33+0.69*grade)*sq(radius)/area);
}

vec3 air(vec3 ray) {
    float h = min(1.0,abs(ray.y));
    float yaw = smoothstep(-0.61,0.51,ray.x);
    vec3 dust = mix(vec3(0.059,0.081,0.047),vec3(0.103,0.067,0.027),yaw);
    vec3 glow = dust*exp(-h*13.4)*(0.21+0.74*airglow);
    return glow+mix(vec3(0.013,0.023,0.039),vec3(0.003,0.005,0.017),smoothstep(0.0,0.53,h));
}
vec3 sky(vec3 ray, float t, vec3 base) {
    float h = sat(ray.y);
    // The chart ahead ends at the great circle abeam. Its mirror image
    // continues it astern, so the band and the stars meet there.
    float front = ray.z;
    if (rigChanged()) { front = abs(front); }
    vec2 chart = ray.xy*sqrt(2.0/max(0.01,1.0+front));
    vec2 p = chart-vec2(0.397,0.18);
    vec2 g = vec2(0.879*p.x-0.477*p.y,0.477*p.x+0.879*p.y);
    float fade = smoothstep(0.0,0.081,h);
    float belt = exp(-sq(g.y*5.71))*milkyway;
    float dust = 0.0;
    vec3 col = base;
    if (abs(g.y)<0.67 && h>0.0) {
        float w = fbm4Clean(g*vec2(3.41,6.71)+vec2(1.4,-0.7));
        float a = fbm4Clean(g*vec2(11.37,18.97)+vec2(w,-0.831*w));
        float b = fbm4Clean(g*vec2(31.71,41.53)+vec2(0.671*a,0.27*w));
        float m = fbm4Clean(g*vec2(83.17,137.0)+vec2(-1.673*b,w));
        float cluster = max(0.0,0.317*a+0.391*b+0.221*m+0.071*w);
        float core = exp(-sq(g.y*11.97)-sq((g.x-0.091)*3.137));
        float bar = exp(-sq((g.y+0.041)*13.317));
        float stream = g.y-0.023+0.171*(w-0.46)+0.141*(a-0.47)+0.091*(b-0.47)+0.071*(m-0.51);
        float lane = exp(-sq(stream*27.1))+0.41*exp(-sq((stream-0.057+0.127*(b-0.51))*29.1));
        float veil = smoothstep(0.191,0.737,0.37*b+0.43*a+0.2*w);
        dust = 1.0-exp(-3.31*lane*(0.17+veil)*exp(-sq(g.y*7.31)));
        vec3 mist = vec3(0.031,0.051,0.097)*exp(-sq(g.y*4.039))*sq(0.43+w);
        vec3 coreLight = vec3(1.79,1.197,0.791)*core+vec3(0.227,0.195,0.333)*bar;
        float knots = sq(smoothstep(0.451,0.717,cluster));
        vec3 knotsCol = vec3(0.419,0.491,0.957)*knots*bar;
        vec3 light = (mist+coreLight*sq(cluster)*(0.231+1.57*cluster)+knotsCol)*(1.0-0.976*dust);
        light += vec3(0.257,0.107,0.073)*core*dust*sq(1.0-veil);
        col += light*milkyway*fade*(0.233+0.47*sq(noise2(chart*311.0)));
    }
    float px = 0.491*rigFov()/min(resolution.y,resolution.x*1.24);
    float swarm = belt*(1.0-0.941*dust);
    vec3 pin = starLayer(chart,219.0,0.103+0.5*swarm,0.93,px,t);
    pin += starLayer(chart,116.0,0.109+0.45*swarm,1.63,px,t);
    pin += starLayer(chart,51.0,0.117+0.19*swarm,4.93,px,t);
    pin += starLayer(chart,23.0,0.069+0.11*swarm,13.71,px,t);
    return col+pin*stars*smoothstep(0.0,0.083,h)*(0.367+swarm*0.53);
}

float shadow(vec3 p, vec3 sun) {
    float sh = 1.0;
    float d = 0.19;
    for (int i = 0; i<9; i++) {
        vec3 q = p+sun*d;
        float h = q.y-heightAt(q.xz);
        sh = min(sh,smoothstep(-0.041-0.029*d,0.019+0.069*d,h));
        d = d*1.571+0.077;
    }
    return sh;
}

vec3 sand(vec3 p, vec3 ray, float dist) {
    vec4 c = channelAt(p.xz);
    float e = clamp(0.083+0.000349*dist*dist,0.083,0.274);
    vec2 a = channelAt(p.xz+vec2(e,0.0)).xy-channelAt(p.xz-vec2(e,0.0)).xy;
    vec2 b = channelAt(p.xz+vec2(0.0,e)).xy-channelAt(p.xz-vec2(0.0,e)).xy;
    float w = max(0.00047,dist*0.49*rigFov()/min(resolution.y,resolution.x*1.24));
    vec2 slope = mix(vec2(a.x,b.x),vec2(a.y,b.y),smoothstep(-w,w,c.z))/(2.0*e);
    vec3 face = normalize(vec3(-slope.x,1.0,-slope.y));
    vec3 moon = normalize(vec3(-0.873,0.297,0.389));
    float pixel = 2.0*w/max(0.031,-dot(ray,face));
    float windward = smoothstep(-0.047,0.239,-face.x);
    float slipFace = smoothstep(0.071,0.419,face.x);
    float sh = shadow(p,moon);
    // Project the phase gradient onto the tangent plane along the ray.
    // Oblique sand waves survive when their spacing still spans pixels.
    vec3 wave = vec3(39.1,0.0,-148.0*TAU/32.0);
    float spread = 2.0*w*length(wave+face*(dot(ray,wave)/max(0.031,-dot(ray,face))));
    float fine = 1.0-smoothstep(0.059,0.171,pixel);
    float ripple = ripples*exp(-0.139*sq(spread))*windward*(1.0-smoothstep(13.0,23.0,dist));
    float warp = noise2Z(p.xz*vec2(1.31,1.125),36.0);
    float ripWarp = 6.73*warp+1.371*noise2Z(p.xz*vec2(4.1,3.0),96.0)+0.593*noise2Z(p.xz*vec2(11.37,13.0),416.0);
    ripWarp += 0.23*noise2Z(p.xz*vec2(23.1,37.5),1200.0);
    float fork = noise2Z(p.xz*vec2(1.97,2.25),72.0);
    float branch = smoothstep(0.37,0.77,fork);
    float phase = dot(p,wave)+ripWarp+3.83*sin(p.x*1.4+p.z*TAU/4.0);
    phase += branch*3.31*sin(phase*0.25+0.691*p.x+0.673*warp);
    float waves = sin(phase)+0.32*sin(2.0*phase+0.48)*fine;
    float furrow = cos(phase)+0.63*cos(2.0*phase+0.48)*fine;
    float avalanche = noise2Z(p.xz*vec2(3.47,21.0),672.0);
    float grain = noise2Z(p.xz*vec2(57.0,67.0),2144.0)-0.5;
    float lit = ripple*furrow*(0.083+0.097*c.w);
    vec3 n = normalize(face+vec3(lit+0.211*grain*fine,0.0,-0.63*lit+0.053*slipFace*(avalanche-0.5)));
    float ndl = sat(dot(n,moon));
    float bounce = (0.027+0.071*face.y)*(0.81+0.39*warp+0.39*grain*fine);
    float fall = exp(-max(0.0,c.z)*0.79)*slipFace;
    float traces = sq(1.0-avalanche)*fall*0.253*(1.0-smoothstep(0.061,0.179,pixel));
    // The sand is cool on the left of the ridge and warm on the right. Keep
    // that over the mirror images, or they would lie in stripes.
    float tone = c.z;
    if (abs(p.x)>EDGE) { tone = 20.0*sign(p.x); }
    vec3 base = mix(vec3(0.211,0.22,0.261),vec3(0.249,0.193,0.163),smoothstep(-3.71,8.13,tone));
    float ao = 1.0+0.209*waves*ripple+0.31*grain*fine;
    vec3 shade = vec3(0.389,0.417,0.691)*bounce*(1.0-0.49*slipFace);
    shade += vec3(0.187,0.169,0.153)*traces;
    float spill = exp(-0.479*abs(c.z))*(0.87+0.23*warp+0.13*grain*fine);
    shade += vec3(0.071,0.051,0.043)*spill*slipFace*(0.51+0.49*face.z);
    float seeds = noise2Z(p.xz*vec2(129.0,117.0),3744.0);
    float glint = smoothstep(0.94,0.999,seeds)*fine;
    float leeGrain = (seeds-0.5)*(0.11+0.28*slipFace);
    float ridge = exp(-sq((c.z+0.021*grain*fine)*14.0));
    float sheen = pow(sat(dot(n,normalize(moon-ray))),17.0);
    vec3 light = vec3(1.0,0.931,0.991)*(ndl+0.341*sheen+0.37*ridge+0.39*glint);
    return base*ao*(1.0+leeGrain*fine)*(shade+light*sh*(0.29+0.719*moonlight));
}

// Sample the distant ridge lines on world-space rows. Interpolate a
// sloping face between successive profiles instead of hanging vertical
// silhouettes from the horizon.
float horizonWeight() {
    vec3 pose = viewMatrix[3].xyz+vec3(0.0,0.0,5.0);
    float lens = rigFov()-1.0;
    return smoothstep(0.0,0.005,dot(pose,pose)+lens*lens+
        max(0.0,3.0-viewMatrix[0].x-viewMatrix[1].y-viewMatrix[2].z));
}

vec3 erg(vec3 eye, vec3 ray, vec3 bg) {
    float top = 0.073;
    float ahead = 1.0;
    if (rigChanged()) {
        // A low eye sees the crests higher. Rows astern run the other way.
        top = max(top,(3.6-eye.y)/27.0);
        if (ray.z<0.0) { ahead = -1.0; }
    }
    if (ray.y>top) { return bg; }
    float inv = 1.0/max(0.1,ahead*ray.z);
    float slope = ray.y*inv;
    float px = 0.81*rigFov()/min(resolution.y,resolution.x*1.24);
    float yaw = ray.x*inv;
    float base = floor(ahead*eye.z*0.25)+7.0;
    vec3 tint = mix(vec3(0.057,0.081,0.137),vec3(0.091,0.061,0.039),smoothstep(-0.51,0.571,ray.x));
    vec3 color = bg;
    float ridge = -0.006+0.009*(fbm4Clean(vec2(17.89*yaw,0.79))-0.3);
    float streak = noise2(vec2(77.13*yaw,0.39));
    // Only a high eye looks far below the last ridge, into plain mist.
    float lift = 1.0-smoothstep(1.0,6.0,eye.y-4.5);
    float change = horizonWeight();
    if (rigChanged()) { streak = mix(0.5,streak,mix(1.0,lift*(1.0-smoothstep(0.02,0.09,ridge-slope)),change)); }
    if (rigChanged()) { streak = mix(0.46,streak,1.0-change*smoothstep(0.0,0.018,ridge-slope)); }
    color = mix(color,mix(tint*(0.319+streak*0.319),bg,0.7-0.7*lift),smoothstep(-px,px,ridge-slope));
    float prev = -0.031;
    float prior = 0.0;
    for (int j = 23; j>=0; j--) {
        float row = base+float(j);
        float k = wrapMod(ahead*row,8.0);
        float z = row*4.0-ahead*eye.z;
        float x = eye.x+yaw*z;
        float shift = noise2(vec2(0.121*x,3.41*k));
        float angle = 0.321*x+7.19*k+0.78*sin(0.23*x+4.711*k)+1.571*shift;
        float s = 0.51+0.49*cos(angle);
        float chatter = noise2(vec2(x*0.93,1.31*k))-0.5;
        float h = 1.19+1.37*s+0.461*sin(0.171*x+1.49*k)+0.43*chatter;
        float height = (h-eye.y)/z;
        float w = lift*smoothstep(-px,px,height-slope)*smoothstep(28.0,39.0,z);
        float u = sat((height-slope)/max(0.009,height-prev));
        float rake = exp(-max(0.0,(height-slope)*z)*1.37);
        float tilt = -sin(angle)*(0.51+0.291*cos(0.23*x+4.711*k));
        float sun = sat(0.331+0.813*tilt-0.063*(prior-h));
        float shade = (0.13+sun*(0.79+0.937*moonlight))*(0.359+0.397*u+0.37*chatter+0.479*rake);
        float haze = smoothstep(31.0,110.0,z);
        if (rigChanged()) {
            // A crest casts a curved shadow down its lee slope. As the
            // surface turns away the next dune shows through the haze.
            float drop = max(0.0,(height-slope)*z);
            float face = exp(-drop*(1.39-0.54*tilt));
            shade = mix(0.22+0.09*sun,shade,mix(1.0,face,change));
            w *= 1.0-change*smoothstep(0.44,2.73,drop);
        }
        color = mix(color,mix(tint*shade,bg,0.171+0.829*haze),w);
        prev = height;
        prior = h;
    }
    return color;
}

// The same ridges abeam. Their rows run along the travel, so every wave in
// them closes on the period of the survey.
vec3 ergAbeam(vec3 eye, vec3 ray, vec3 bg) {
    if (ray.y>max(0.073,(3.6-eye.y)/27.0)) { return bg; }
    float ahead = 2.0*step(0.0,ray.x)-1.0;
    float inv = 1.0/max(0.1,ahead*ray.x);
    float slope = ray.y*inv;
    float px = 0.81*rigFov()/min(resolution.y,resolution.x*1.24);
    float yaw = ray.z*inv;
    float base = floor(ahead*eye.x*0.25)+7.0;
    vec3 tint = mix(vec3(0.057,0.081,0.137),vec3(0.091,0.061,0.039),smoothstep(-0.51,0.571,ray.x));
    vec3 color = bg;
    float ridge = -0.006+0.009*(fbm4Clean(vec2(17.89*yaw,4.79+ahead))-0.3);
    float lift = 1.0-smoothstep(1.0,6.0,eye.y-4.5);
    float streak = mix(0.5,noise2(vec2(77.13*yaw,2.39+ahead)),lift*(1.0-smoothstep(0.02,0.09,ridge-slope)));
    if (rigChanged()) { streak = mix(0.46,streak,1.0-smoothstep(0.0,0.018,ridge-slope)); }
    color = mix(color,mix(tint*(0.319+streak*0.319),bg,0.7-0.7*lift),smoothstep(-px,px,ridge-slope));
    float prev = -0.031;
    float prior = 0.0;
    for (int j = 23; j>=0; j--) {
        float row = base+float(j);
        float k = ahead*row;
        float z = row*4.0-ahead*eye.x;
        float a = (eye.z+yaw*z)*(TAU/32.0);
        float shift = noise2Z(vec2(3.41*k,a*(4.0/TAU)),4.0);
        float angle = 2.0*a+7.19*k+0.78*sin(a+4.711*k)+1.571*shift;
        float s = 0.51+0.49*cos(angle);
        float chatter = noise2Z(vec2(1.31*k,a*(30.0/TAU)),30.0)-0.5;
        float h = 1.19+1.37*s+0.461*sin(a+1.49*k)+0.43*chatter;
        float height = (h-eye.y)/z;
        float w = lift*smoothstep(-px,px,height-slope)*smoothstep(28.0,39.0,z);
        float u = sat((height-slope)/max(0.009,height-prev));
        float rake = exp(-max(0.0,(height-slope)*z)*1.37);
        float tilt = -sin(angle)*(0.51+0.291*cos(a+4.711*k));
        float sun = sat(0.331+0.813*tilt-0.063*(prior-h));
        float shade = (0.13+sun*(0.79+0.937*moonlight))*(0.359+0.397*u+0.37*chatter+0.479*rake);
        float haze = smoothstep(31.0,110.0,z);
        if (rigChanged()) {
            // A crest casts a curved shadow down its lee slope. As the
            // surface turns away the next dune shows through the haze.
            float drop = max(0.0,(height-slope)*z);
            float face = exp(-drop*(1.39-0.54*tilt));
            shade = mix(0.22+0.09*sun,shade,face);
            w *= 1.0-smoothstep(0.44,2.73,drop);
        }
        color = mix(color,mix(tint*shade,bg,0.171+0.829*haze),w);
        prev = height;
        prior = h;
    }
    return color;
}
vec3 camera(float z, float t) {
    float spine = crest(z+2.5);
    float x = spine-1.017+(drift-0.5)*1.79+0.157*sin(t);
    float y = heightAt(vec2(crest(z),z))+1.173+0.931*(altitude-0.5)+0.041*cos(t*2.0);
    return vec3(x,y,z);
}
mat3 frame(vec3 eye) {
    vec3 aim = vec3(crest(eye.z+10.1),eye.y-0.619,eye.z+13.31);
    vec3 fwd = normalize(aim-eye);
    vec3 right = normalize(cross(vec3(0.0,1.0,0.0),fwd));
    vec3 up = cross(fwd,right);
    return mat3(right,up,fwd);
}
vec3 sight(vec2 uv, vec3 eye) {
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    mat3 axes = frame(eye);
    return normalize(0.963*axes[2]+axes[0]*p.x+axes[1]*p.y);
}
vec4 draw(vec2 uv) {
    float t = fract(time)*TAU;
    vec3 eye = camera(fract(travel)*32.0,t);
    vec3 ray = sight(uv,eye);
    float limit = 51.0;
    float extra = 0.0;
    float dist = 0.0;
    if (rigChanged()) {
        float railY = eye.y;
        mat3 axes = frame(eye);
        vec2 p = rigFov()*(uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],2.5);
        ray = rigDirection(normalize(0.963*axes[2]+axes[0]*p.x+axes[1]*p.y),axes[0],axes[1],axes[2]);
        if (eye.y<heightAt(eye.xz)) { return vec4(0.003,0.004,0.007,1.0); }
        // Haze counts from the height of the original eye.
        if (ray.y<0.0) { extra = max(0.0,eye.y-railY)/max(0.02,-ray.y); }
        limit += extra;
        dist = desert(eye,ray,limit);
    } else {
        dist = terrain(eye,ray,51.0);
    }
    float reach = dist-extra;
    vec3 fog = air(ray);
    float veil = smoothstep(21.0,29.0,reach);
    if (extra>0.0) { veil = max(veil,smoothstep(30.0,90.0,dist)); }
    if (veil>0.0) {
        vec3 far = vec3(0.0);
        float abeam = 0.0;
        if (rigChanged()) { abeam = horizonWeight()*(1.0-smoothstep(0.57,0.81,abs(ray.z)/max(0.0001,length(ray.xz)))); }
        if (abeam<1.0) { far = erg(eye,ray,fog); }
        if (abeam>0.0) { far = mix(far,ergAbeam(eye,ray,fog),abeam); }
        fog = mix(fog,far,veil);
    }
    if (dist>=limit) {
        return vec4(sky(ray,t,fog),1.0);
    }
    vec3 p = eye+dist*ray;
    vec3 color = sand(p,ray,dist);
    float haze = max(0.417*(1.0-exp(-0.033*reach)),smoothstep(27.0,43.0,reach));
    // From high up the far desert still melts into the air by distance.
    if (extra>0.0) { haze = max(haze,smoothstep(60.0,170.0,dist)); }
    return vec4(mix(color,fog,haze),1.0);
}

void main() { fragColor = draw(v_texCoord); }
