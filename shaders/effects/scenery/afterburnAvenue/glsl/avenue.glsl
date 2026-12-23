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
uniform float neon;
uniform float traffic;
uniform float rain;
uniform float focus;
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

// The stock shot uses the whole image for the road mirror. Fade to
// the extra sky and off-screen reflections as the view turns or widens.
// Half of (3 - trace) is 1 - cos of the rotation angle.
float rigCoverage() {
    float turnWeight = 0.5*(3.0-viewMatrix[0].x-viewMatrix[1].y-viewMatrix[2].z);
    float lensDelta = rigFov()-1.0;
    return smoothstep(0.0,0.035,turnWeight+lensDelta*lensDelta);
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 p) {
    vec2 q = p;
    float a = 0.52;
    float h = 0.0;
    for (int i = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2(3.75);
        a *= 0.5;
    }
    return h;
}

float sat(float a) {
    return clamp(a,0.0,1.0);
}

float sq(float x) {
    return x*x;
}

vec2 unit(float a) {
    return vec2(cos(a),sin(a));
}

vec2 spin(vec2 p, float a) {
    vec2 cs = unit(a);
    return vec2(dot(vec2(cs.x,-cs.y),p),dot(cs.yx,p));
}

float box(vec2 p, vec2 h) {
    vec2 q = abs(p)-h;
    return min(max(q.x,q.y),0.0)+length(max(q,vec2(0.0)));
}

float lineDist(vec2 p, vec2 a, vec2 b) {
    vec2 v = b-a;
    return length(p-a-v*sat(dot(p-a,v)/max(1e-9,dot(v,v))));
}

float ink(float d, float aa) {
    return 1.0-smoothstep(-aa,aa,d);
}

float glow(float r, float s) {
    return 1.0/(1.0+sq(r/s));
}

float scaleView() {
    return max(1.0/resolution.y,1.12/resolution.x);
}

vec2 view(vec2 pixel) {
    return (pixel-0.5*resolution)*scaleView();
}

float horizon() {
    return 0.066+0.083*(altitude-0.5);
}
float mile() {
    float t = 6.2831853*fract(time);
    // Surge out of the apex. The final mark lines up with the starting grid.
    return 90.0*fract(time)+1.13*(approach-0.5)+0.98*sin(4.0*t+0.72)+0.36*sin(7.0*t-1.31);
}
float bend(float t) {
    return 0.366*sin(2.0*t+0.36)+0.143*sin(3.0*t-1.12)+0.054*sin(5.0*t+1.76);
}
float leftRacer(float t) {
    return 2.57+2.11*sin(2.0*t+0.37)+0.164*sin(4.0*t);
}
float rightRacer(float t) {
    return 2.44+1.93*cos(3.0*t+1.19)+0.136*sin(5.0*t);
}
float racingLine(float t) {
    float line = 0.116*sin(2.0*t+1.12)+0.031*sin(5.0*t-0.78);
    float spaceL = smoothstep(2.57,4.42,leftRacer(t));
    float spaceR = smoothstep(2.57,4.21,rightRacer(t));
    return line+0.277*(spaceR-spaceL);
}
float avenue(float t) {
    // Ease out of the slipstream to see down the flank of the leader.
    float peek = (0.165*sin(t-0.31)+0.086*sin(2.0*t+0.61)+0.145*pow(max(0.0,sin(t-0.27)),4.0))*smoothstep(0.39,1.55,resolution.x/resolution.y);
    return 0.79*racingLine(t-0.087)+0.101*(travel-0.5)-peek;
}
float bank(float t) {
    return 0.163*bend(t-0.072)+0.014*sin(5.0*t);
}
float sight(float t) {
    return 0.349*bend(t+0.096);
}
// The projected centre converges to the next straight. Inverting it in
// reciprocal depth gives the first intersection with either track edge.
float centre(float z, float turn) {
    return turn*z/(3.2+z);
}
float intercept(float rayX, float offset, float turn) {
    float side = sign(offset);
    float d = abs(offset);
    float v = side*rayX-d/3.2;
    float disc = v*v+1.25*d*side*(rayX-turn);
    if (disc<0.0) { return 96.0; }
    return min(96.0,2.0*d/max(0.001,v+sqrt(disc)));
}
vec3 signHue(float h) {
    return mix(vec3(0.004,1.34,3.52),vec3(3.35,0.002,0.704),smoothstep(0.33,0.58,h));
}

// Intersect the receding facades in street coordinates. Windows, roofs and
// sign housings share an address even when the camera passes the corner.
vec4 draw(vec2 pixel) {
    float t = 6.2831853*fract(time);
    float turn = bend(t);
    float camera = avenue(t);
    float look = sight(t);
    vec2 p = spin(view(pixel),bank(t))-vec2(0.0,horizon());
    float rayX = p.x+look;
    // Express a sightline in the banked road frame. The two axial
    // charts share the same facade addresses at the side windows.
    vec3 shift = vec3(0.0);
    vec3 streetRay = vec3(rayX,p.y,1.0);
    float heading = 1.0;
    float axial = 1.0;
    if (rigChanged()) {
        vec3 rightAxis = vec3(1.0,0.0,0.0);
        vec3 upAxis = vec3(0.0,1.0,0.0);
        vec3 aheadAxis = vec3(0.0,0.0,1.0);
        shift = rigOrigin(shift,rightAxis,upAxis,aheadAxis,0.36);
        camera += shift.x;
        vec2 filmUV = spin(view(pixel)*rigFov(),bank(t));
        streetRay = rigDirection(vec3(filmUV.x+look,filmUV.y-horizon(),1.0),rightAxis,upAxis,aheadAxis);
        if (streetRay.z<0.0) { heading = -1.0; }
        axial = max(0.0001,abs(streetRay.z));
        rayX = streetRay.x/axial;
        p = vec2(rayX-look,streetRay.y/axial);
    }
    vec3 c = vec3(0.002,0.005,0.014);
    float aa = scaleView();
    if (rigChanged()) { aa *= rigFov()/axial; }
    float coverage = max(rigCoverage(),smoothstep(0.0,0.037,length(shift)));
    float m = mile()+shift.z;
    vec2 roadP = p;
    float roadPixel = aa;
    // The skyline spans both carriageways. Stay finite at a side view.
    if (rigChanged()) {
        vec3 unitRay = normalize(streetRay);
        float wide = smoothstep(0.64,1.0,1.0-unitRay.z);
        p = mix(p,vec2(unitRay.x*(1.41-0.43*unitRay.z)-look,unitRay.y),wide);
        aa = mix(aa,scaleView()*rigFov(),wide);
    }
    if (!rigChanged() && p.y < -0.06) { return vec4(c,1.0); }
    if (rigChanged()) { p.y = max(-0.06,p.y); }
    float bearing = 0.137*cos(2.0*t+0.36)+0.028*cos(3.0*t-1.12)-0.42*look;
    // Backlit squall over the expressway. Keep it in the same HDR surface
    // as the architecture so the wet road and the cars see the same storm.
    vec2 stormUV = (p+vec2(look,0.0))*vec2(4.7,13.4)+0.31*unit(t);
    float sky = fbm(stormUV+vec2(0.73*noise2(stormUV*1.9)));
    float anvil = fbm(stormUV*2.8+unit(t+0.76)*0.28+vec2(0.84*sky));
    float shelf = smoothstep(0.34,0.79,0.61*sky+0.51*anvil)*smoothstep(0.036,0.29,p.y);
    vec3 fog = mix(vec3(0.067,0.005,0.196),vec3(0.487,0.012,0.168),0.44+0.38*sin(p.x*9.0+0.6*sin(t)));
    c += fog*(0.51+1.08*sky)*exp(-3.9*p.y);
    c = mix(c,vec3(0.012,0.007,0.068)+vec3(0.12,0.019,0.184)*anvil,shelf);
    c += vec3(0.396,0.007,0.083)*(4.0*shelf*(1.0-shelf))*anvil;
    // Above the skyline, project onto the cloud base. The forward
    // projection alone folds at the zenith and stretches the storm.
    if (rigChanged()) {
        vec3 skyDir = normalize(streetRay);
        float upward = rigCoverage()*smoothstep(0.31,0.62,skyDir.y);
        if (upward>0.0) {
            vec2 deck = skyDir.xz*(1.63/skyDir.y)+0.31*unit(t);
            float baseCloud = fbm(deck+0.73*vec2(noise2(deck*1.9),noise2(deck*1.9+vec2(17.0))));
            float wisps = fbm(deck*2.8+unit(t+0.76)*0.28+vec2(0.84*baseCloud));
            float density = 0.61*baseCloud+0.51*wisps;
            float cover = smoothstep(0.34,0.79,density);
            float againstSun = sat(dot(skyDir,normalize(vec3(0.79*bearing+look+0.052,0.157,1.0))));
            vec3 cloudLight = mix(vec3(0.02,0.009,0.104),vec3(0.49,0.026,0.145),sq(againstSun));
            vec3 vault = mix(vec3(0.018,0.009,0.074)+cloudLight*0.24,vec3(0.016,0.005,0.053)+cloudLight*(0.091+0.19*wisps),cover);
            vault += cloudLight*(0.45+0.62*baseCloud)*4.0*cover*(1.0-cover);
            c = mix(c,vault,upward);
        }
    }
    // The colour ramp follows the solar disc. The slots widen towards
    // the horizon and taper to a continuous crown above the skyline.
    vec2 solar = p-vec2(0.79*bearing+0.052,0.157+0.008*sin(t));
    solar.y += 2.0*smoothstep(0.12,0.57,-streetRay.z);
    float sunR = 0.124;
    float radial = length(solar);
    float disc = ink(radial-sunR,aa);
    float lat = 0.5+0.5*solar.y/sunR;
    float lineY = 12.0*lat;
    float gap = 0.336*(1.0-smoothstep(0.09,0.81,lat));
    float slice = mix(ink(gap-abs(fract(lineY)-0.5),aa*42.0),1.0,smoothstep(0.73,0.85,lat));
    vec3 sun = mix(vec3(1.74,0.004,0.32),vec3(2.31,0.225,0.009),smoothstep(0.21,0.59,lat));
    sun = mix(sun,vec3(2.55,0.58,0.067),smoothstep(0.56,0.98,lat));
    float halo = exp(-10.6*max(0.0,radial-sunR));
    c += vec3(0.29,0.004,0.082)*halo*(0.31+0.72*sky);
    c += vec3(0.36,0.053,0.009)*glow(radial-sunR,0.017)*sat(lat);
    // The low sun is brightest at its centre. A thin layer of moving
    // cirrus filters the disc more strongly near the horizon.
    float highCloud = fbm(p*vec2(5.8,56.0)+unit(t+0.97)*0.69+vec2(0.57*sky));
    float optical = smoothstep(0.34,0.86,highCloud)*(1.0-smoothstep(0.02,0.96,lat));
    float limb = sqrt(sat(1.0-sq(radial/sunR)));
    c += sun*disc*slice*(0.59+0.43*limb+0.41*sky)*exp(-1.61*optical);
    c += vec3(0.27,0.063,0.037)*optical*halo*(0.23+sky);
    // Distant stepped towers with revolving beacons.
    for (int j = 0; j<4; j++) {
        float l = float(j);
        float u = (p.x-0.79*bearing+0.032*l*travel)*(32.0-2.0*l)+4.1*l;
        float id = floor(u);
        float r = hashCell(ivec2(vec2(id,l)));
        float h = (0.027+(0.092+0.255*smoothstep(0.068,0.19,abs(id+0.5-4.1*l)/(32.0-2.0*l)))*r*r)*(1.0-0.226*l);
        vec2 q = vec2(fract(u)-0.5,p.y-h);
        float d = max(abs(q.x)-0.42,q.y);
        float cap = 0.021*r;
        float stack = max(abs(q.x+0.1)-0.16,q.y-cap);
        d = min(d,stack);
        d = min(d,max(abs(q.x)-0.23,q.y-0.011));
        d = min(d,max(abs(q.x)*0.13-0.001,q.y-0.023));
        vec2 win = vec2(u*8.0,p.y*(136.0-20.0*l));
        float light = hashCell(ivec2(floor(win)+vec2(l)));
        float stripe = ink(abs(fract(win.y)-0.5)-0.21,0.12);
        vec3 wall = vec3(0.005,0.006,0.024)+fog*(0.28-0.079*l);
        vec3 interiorLight = mix(signHue(r),vec3(1.08,0.64,0.38),0.83*step(0.71,hashCell(ivec2(vec2(id,floor(win.y*0.24))))));
        float paneWidth = min(0.48,aa*136.0);
        float mullion = ink(abs(fract(win.x)-0.5)-0.36,paneWidth);
        wall += stripe*mullion*(0.018+0.71*smoothstep(0.53,1.0,light))*interiorLight*step(q.y,0.0);
        wall += signHue(1.0-r)*0.13*ink(abs(abs(q.x)-0.37)-0.016,0.01);
        c = mix(c,wall,ink(d,aa));
        c += vec3(1.6,0.019,0.04)*glow(length(vec2(q.x*0.045,q.y-0.023)),0.00112)*sq(sin(t*5.0+50.0*r));
    }
    // Layers of exhaust haze separate the last towers from the road.
    float veil = glow(p.y-0.018,0.046)*glow(p.x,0.21);
    c += vec3(0.64,0.006,0.124)*veil*(0.13+0.41*sky)*exp(-17.0*max(0.0,p.y));
    if (rigChanged()) {
        // The distant skyline ends in a layer of neon-lit street haze.
        float streetFog = smoothstep(0.012,0.059,-roadP.y);
        vec3 mistColor = vec3(0.084,0.009,0.083)+0.66*fog;
        c = mix(c,mistColor,coverage*streetFog);
    }
    p = roadP;
    aa = roadPixel;
    for (int j = 0; j<3; j++) {
        float l = 2.0-float(j);
        float plane = 1.26+0.52*l;
        float left = intercept(rayX,-plane-camera,turn);
        float right = intercept(rayX,plane-camera,turn);
        float z = min(left,right);
        float side = 2.0*step(right,left)-1.0;
        if (z>29.0 || (rigChanged() && p.y*z+shift.y< -0.30)) { continue; }
        float u = (heading*z+m)*0.5+3.4*l;
        float id = floor(u);
        float r = hashCell(ivec2(vec2(floor(9.0*fract(id/9.0)+0.1),side*(l+1.0))));
        vec2 q = vec2(fract(u),p.y*z+shift.y);
        float a = aa*z;
        // Break the corridor into clusters with gaps to the rear skyline.
        float h = 0.66+3.65*r;
        h *= 0.34+0.66*smoothstep(0.09,0.54,r+0.12*l);
        h *= 1.0-0.89*smoothstep(2.46+1.4*l,8.1+1.6*l,z);
        float mask = ink(max(abs(q.x-0.5)-0.475,q.y-h),a)*(1.0-smoothstep(11.0,29.0,z));
        vec3 hue = signHue(r);
        vec3 front = vec3(0.004,0.0009,0.014)+vec3(0.024,0.003,0.061)*noise2(q*vec2(30.0,4.0));
        // Floor slabs, cladding and lit offices have separate frequencies.
        vec2 windows = q*vec2(17.0,10.0);
        float lit = hashCell(ivec2(floor(windows)+vec2(floor(r*98.0))));
        vec2 pane = abs(fract(windows)-vec2(0.5));
        float shine = ink(max(pane.x-0.39,pane.y-0.27),min(0.31,a*9.0));
        float tier = hashCell(ivec2(vec2(floor(windows.y),floor(93.0*r))));
        vec3 office = mix(vec3(1.26,0.027,0.32),vec3(0.24,0.287,1.46),step(0.47,tier));
        float tenancy = hashCell(ivec2(vec2(floor(windows.y*0.37),floor(33.0*r))));
        office = mix(office,vec3(1.49,0.82,0.36),0.94*step(0.68,tenancy));
        // Project beyond each pane into the nearest wall, ceiling or
        // back of the office. The visible wall changes around the bend.
        float roomLight = sq(sat((lit-0.41)*2.1))*tier;
        float parallax = 1.0-smoothstep(0.005,0.017,a);
        float interior = 0.54;
        if (shine>0.0 && parallax>0.0 && q.y>0.32 && roomLight>0.001) {
            vec2 room = fract(windows)-vec2(0.5);
            float tangent = turn*(1.0-sq(3.2/(3.2+z)));
            vec3 sightline = vec3(8.5,10.0*p.y,7.3*max(0.03,side*(rayX-tangent)));
            // A downward ray exits at the floor of the office instead of
            // travelling behind the window to an inverted ceiling.
            vec3 endWall = vec3(0.46-room.x,0.34-room.y,0.61+0.26*lit)/sightline;
            if (rigChanged()) {
                endWall.x = max(0.0,endWall.x);
                endWall.y = max(0.0,0.34-sign(sightline.y)*room.y)/max(0.00001,abs(sightline.y));
            }
            float stop = min(endWall.x,min(endWall.y,endWall.z));
            vec3 point = vec3(room,0.0)+sightline*stop;
            float cornice = glow(point.y-0.268,0.036+3.0*a);
            float ceiling = smoothstep(0.29,0.34,point.y);
            float strip = glow(point.z-0.17-0.43*tier,0.045+4.0*a);
            float shade = smoothstep(-0.29,0.11,point.y)*exp(-2.6*point.z);
            float falloff = 0.071+0.53*shade+cornice*0.94+ceiling*(0.22+strip*2.4);
            interior = mix(interior,falloff,parallax);
        }
        front += office*shine*(0.007+roomLight*interior*1.41)*step(0.32,q.y);
        // Grazing glass reflects the opposite bank of signs.
        float incident = sat(1.0-abs(rayX-centre(z,turn)));
        float echo = glow(q.y-0.19-0.14*r-0.073*sin(3.14*q.x),0.023);
        front += signHue(0.5-0.48*side)*sq(incident)*shine*(0.009+0.19*echo)*(0.18+rain);
        front *= 0.76+0.24*step(0.026,abs(fract(51.0*q.x)-0.5));
        float floorLamp = max(abs(q.y-0.233),0.017*abs(fract(q.x*6.0)-0.5));
        front += hue*(0.04+0.42*neon)*glow(floorLamp,0.006);
        front += hue*0.11*glow(abs(q.x-0.08),0.011);
        // Light pools under the awnings break up the long, low walls.
        float bay = abs(fract(q.x*8.0)-0.5);
        float slat = glow(q.y-0.173,0.005)*ink(bay-0.33,3.2*a);
        float wash = glow(q.y-0.143,0.056)*glow(bay,0.26);
        front += mix(hue,vec3(0.91,0.67,0.54),0.41)*(0.15+neon)*(0.31*slat+0.07*wash);
        front *= 1.0-0.67*glow(bay-0.45,0.049)*ink(q.y-0.278,a);
        float outline = min(abs(abs(q.x-0.5)-0.464),0.55*abs(q.y-h+0.021));
        front += hue*(0.087+neon*0.41)*glow(outline,0.004);
        float conduit = min(abs(q.y-0.288),abs(q.y-0.316));
        front += hue*(0.08+0.66*neon)*glow(conduit,0.0045);
        // Recessed luminous louvers and curved signal traces behind wet glass.
        vec2 v = q-vec2(0.21+0.51*r,0.394+0.71*r);
        vec2 size = vec2(0.04+0.122*(1.0-r),0.186+0.51*r);
        float d = box(v,size);
        if (d<0.095) {
            float power = (0.22+neon)*(0.93+0.07*sin(7.0*t+57.0*r));
            vec2 uv = v/size;
            front = mix(front,vec3(0.002,0.004,0.008),ink(d-0.011,a));
            float phase = length(vec2(uv.x-0.67,1.91*uv.y+0.18*sin(t*2.0+11.0*r)));
            float halo = abs(fract(phase*3.26)-0.5);
            float louver = abs(fract(8.0*uv.y+0.59*abs(uv.x))-0.5);
            float figure = mix(halo,louver,step(0.46,r));
            float shineLine = ink(figure-0.073,a*14.0)*ink(d+0.017,a);
            float metal = step(0.037,abs(fract(81.0*q.y)-0.5));
            hue = mix(hue,vec3(2.84,0.103,0.027),step(0.817,r));
            front += hue*power*(0.24*glow(d,0.005)+0.048*glow(d,0.04)+shineLine*metal);
            front += vec3(0.069,0.054,0.117)*shineLine;
        }
        float neonBar = max(abs(q.x-0.89),abs(q.y-0.86)-0.51);
        front += hue*neon*glow(neonBar,0.005)*step(0.37,r);
        float shaft = noise2(vec2((p.x+0.09*p.y)*57.0,p.y*2.1)+unit(t+side)*0.42);
        front += (fog+vec3(0.091,0.035,0.169)*shaft*rain)*(1.0-exp(-0.066*z))*0.52;
        c = mix(c,front,mask);
    }
    // An elevated guideway with a steel web, insulators and tension wires.
    if ((0.93-shift.y)*p.y>0.02232) {
        float atDeck = (0.93-shift.y)/p.y;
        float span = floor((heading*atDeck+m)/6.0+0.5);
        float depth = heading*(6.0*span-m);
        vec2 g = vec2((rayX-centre(depth,turn))*depth+camera,p.y*depth+shift.y-0.93);
        float aaDeck = aa*max(0.6,depth);
        float beam = min(abs(abs(g.y)-0.093)-0.016,abs(g.y+0.058)-0.007);
        float brace = max(abs(abs(fract(g.x*4.2)-0.5)-abs(g.y*4.8))-0.057,abs(g.y)-0.091);
        float girder = max(min(beam,brace),abs(g.x)-1.49);
        float fade = smoothstep(0.55,1.1,depth)*(1.0-smoothstep(8.0,21.0,depth));
        float rail = abs(abs(g.x)-0.81);
        girder = min(girder,max(rail-0.054,abs(g.y+0.061)-0.119));
        vec3 iron = vec3(0.003,0.006,0.012)+0.058*signHue(0.5+g.x)*glow(girder,0.006);
        c = mix(c,iron,ink(girder,aaDeck)*fade);
        float emitter = box(vec2(abs(g.x)-0.584,g.y+0.121),vec2(0.106,0.009));
        c += vec3(2.21,0.035,0.551)*fade*(glow(emitter,0.012)+0.16*glow(emitter,0.065));
        float shaft = max(0.0,-g.y-0.122);
        float beamFog = glow(abs(g.x)-0.584,0.079+0.31*shaft)*exp(-4.17*shaft);
        c += vec3(0.53,0.068,0.19)*rain*beamFog*smoothstep(0.0,0.063,shaft)*fade;
        // A chequered timing gantry once per lap. The other spans cue the bend.
        float finish = 1.0-step(0.5,abs(span-15.0*floor((span+7.0)/15.0)));
        float panel = box(g,vec2(0.738,0.088));
        vec2 squares = floor((g+vec2(0.735,0.088))*22.72727);
        float checker = step(0.5,fract(0.5*(squares.x+squares.y)));
        vec3 board = vec3(0.006,0.001,0.012)+vec3(1.58,1.32,1.24)*checker;
        vec2 lampUV = vec2(fract(g.x*4.0+0.5)-0.5,g.y*4.0);
        float cue = (2.0*step(0.0,turn)-1.0)*lampUV.x;
        float arrow = max(abs(cue+0.79*abs(lampUV.y)-0.11)-0.051,abs(lampUV.y)-0.237);
        float direction = ink(arrow,4.0*aaDeck)*smoothstep(0.06,0.22,abs(turn));
        vec3 signal = vec3(0.016,0.001,0.039)+vec3(2.76,0.19,0.012)*direction;
        float lampMask = ink(abs(g.x)-0.358,aaDeck)*smoothstep(0.05,0.25,abs(turn));
        float cover = mix(lampMask,1.0,finish)*ink(panel,aaDeck)*fade;
        c = mix(c,mix(signal,board,finish),cover);
        c += vec3(0.16,1.05,1.51)*glow(panel,0.008)*fade*finish;
        float cable = max(0.015,1.22-shift.y);
        float track = abs(abs(rayX-centre(cable/p.y,turn)+camera*p.y/cable)-p.y*0.517);
        float lines = abs(track-0.024*p.y)-0.001;
        c = mix(c,vec3(0.006,0.012,0.029),ink(lines,aa)*0.93*smoothstep(0.028,0.102,p.y));
    }
    // Suspended luminaires pass down both sides of the expressway.
    for (int i = 0; i<10; i++) {
        float z = 2.0*float(10-i)-2.0*fract(0.5*(heading*m));
        float across = (rayX-centre(z,turn))*z+camera;
        if (z<0.48 || abs(across)>1.61 || p.y*z+shift.y>1.68 || (rigChanged() && p.y*z+shift.y< -0.30)) { continue; }
        vec2 q = vec2(abs(across),p.y*z+shift.y);
        float a = aa*z;
        float pole = min(lineDist(q,vec2(0.94,-0.18),vec2(0.94,0.78)),lineDist(q,vec2(0.94,0.78),vec2(0.61,0.93)));
        c = mix(c,vec3(0.009,0.016,0.038),ink(pole-0.015,a));
        vec2 v = q-vec2(0.626,0.926);
        c += mix(vec3(0.012,0.38,0.98),vec3(0.89,0.018,0.72),smoothstep(-0.31,0.31,across))*smoothstep(0.48,0.88,z)*(1.0-smoothstep(18.0,20.0,z))*(glow(length(v),0.041)+6.8*glow(length(v*vec2(0.32,1.0)),0.009)+0.72*glow(length(v*vec2(0.029,1.0)),0.006)+0.12*glow(length(v),0.18));
    }
    if (roadP.y< -0.06) { c = mix(vec3(0.002,0.005,0.014),c,coverage); }
    return vec4(c,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
