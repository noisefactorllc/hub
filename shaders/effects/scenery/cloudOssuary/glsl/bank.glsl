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
uniform float breath;
uniform float curl;
uniform highp sampler2D strataTex;
uniform highp sampler2D topsTex;
in vec2 v_texCoord;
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

float spine(float z) {
    return 0.213*z+0.197*sin(0.493*z)+0.276*smoothstep(4.0,8.0,z)+10.63*smoothstep(11.0,26.0,z);
}
float scaleAt(float z) {
    return 1.0-0.842*smoothstep(11.0,27.0,z);
}
float crest(float z) {
    return 0.251*sin(z*0.631)+0.049*z+1.137*smoothstep(16.0,22.0,z)-1.31*smoothstep(22.0,26.3,z);
}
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

vec3 authoredEye() {
    return vec3(spine(6.3*approach-0.27)+0.113+0.591*(travel-0.5),1.419+0.699*altitude+crest(6.3*approach-0.27),6.3*approach-0.27);
}

vec3 camera() {
    if (!rigChanged()) { return authoredEye(); }
    vec3 pos = rigOrigin(authoredEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Keep the eye clear of the raised joints when flying low along the
    // path. Outside the spine the camera can descend into the cloud deck.
    float s = scaleAt(pos.z);
    float height = crest(pos.z);
    float track = 1.0-smoothstep(1.61,2.76,abs(pos.x-spine(pos.z))/s);
    track *= smoothstep(-8.1,-6.7,pos.z)*(1.0-smoothstep(23.81,25.2,pos.z));
    float clearance = max(0.0,height+1.03*s-pos.y);
    pos.y += track*clearance*clearance/(0.36*s+clearance);
    return pos;
}

vec3 viewRay(vec2 uv) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.24);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.013*cos(phase));
    vec2 yz = turn(vec2(film.y,0.749),0.211+0.021*sin(phase));
    vec2 xz = turn(vec2(film.x,yz.y),-(0.029*cos(0.417*(6.3*approach+2.47))+0.417));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    return rigDirection(normalize(vec3(xz.x,yz.x,xz.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}


vec3 sun() { return normalize(vec3(1.213,0.396,1.0)); }

vec4 layer(vec2 uv) {
    return textureLod(strataTex,abs(fract(uv*0.5)*2.0-vec2(1.0)),0.0);
}

// Low cloud cells have broad convex tops. Shear the turbulent
// boundary with height and carry the wind around a closed orbit.

// A cubic B-spline keeps sunward gradients continuous across texels.
// Combine neighbouring weights into hardware-filtered pairs.
vec4 filteredPuff(vec2 p) {
    vec2 uv = abs(fract(p*0.5)*2.0-vec2(1.0));
    vec2 coord = uv*508.999+vec2(1.0);
    vec2 f = fract(coord);
    vec2 g = vec2(1.0)-f;
    vec2 w0 = g*g*g/6.0;
    vec2 w1 = (vec2(4.0)+f*f*(3.0*f-vec2(6.0)))/6.0;
    vec2 w3 = f*f*f/6.0;
    vec2 a = w0+w1;
    vec2 b = vec2(1.0)-a;
    vec2 lo = (floor(coord)-vec2(0.5)+w1/a)/512.0;
    vec2 hi = (floor(coord)+vec2(1.5)+w3/b)/512.0;
    vec4 top = mix(textureLod(topsTex,lo,0.0),textureLod(topsTex,vec2(hi.x,lo.y),0.0),b.x);
    vec4 low = mix(textureLod(topsTex,vec2(lo.x,hi.y),0.0),textureLod(topsTex,hi,0.0),b.x);
    return mix(top,low,b.y);
}
// Coarser optical-depth probes omit the finest erosion lobe.
float bulk(vec3 p) {
    vec2 q = turn(p.xz,0.367)*0.0239+vec2(0.23,0.811)+vec2(0.001,-0.001)*p.y;
    vec4 a = filteredPuff(q);
    return -4.489+4.131*(a.x-0.48)+0.986*(a.y-0.641)+0.408*(a.z-0.611)+0.253*(a.a-0.633)-p.y;
}
float liquid(vec3 p) {
    vec2 q = turn(p.xz,0.367)*0.0239+vec2(0.23,0.811)+vec2(0.001,-0.001)*p.y;
    vec4 a = filteredPuff(q);
    vec4 b = layer(3.81*q+vec2(-0.016*p.y,0.017*p.y));
    float grain = layer(turn(q,0.731)*7.13+vec2(0.037*p.y)).x;
    float h = -4.47+4.131*(a.x-0.48)+0.986*(a.y-0.641)+0.408*(a.z-0.611)+0.271*(b.x-0.5)-0.039*b.z+0.177*(grain-0.51)+0.253*(a.a-0.633);
    return h-p.y;
}
vec3 snowySpire(float fold, float strata, float peakDist, float phase, float airAmt) {
  vec3 slateRock = vec3(0.22, 0.26, 0.34) * (0.38 + 0.75 * fold * fold);
  float snowCouloir = smoothstep(0.46, 0.76, strata * 0.72 + fold * 0.38 - peakDist * 0.063);
  vec3 sunlitSnow = mix(vec3(0.691, 0.719, 0.741), vec3(1.16, 0.90, 0.66), 0.45 + 0.55 * phase);
  vec3 spireCol = mix(slateRock, sunlitSnow, snowCouloir * 0.82);
  vec3 horizonGlow = vec3(1.06, 0.72, 0.46);
  return mix(spireCol, horizonGlow, clamp(airAmt, 0.0, 0.85));
}

vec3 cloudLight(float vis, float powder, float forward, float rim, float y) {
    vec3 cool = vec3(0.159,0.153,0.211)*(0.47+0.67*sat(y*0.19+1.767));
    vec3 warm = vec3(1.531,0.691,0.267)*(0.61+0.47*rim);
    // Light that scatters around a neighbouring lobe warms the shadow tone.
    float edge = sqrt(vis);
    return cool+warm*(0.031+0.27*powder+vis*(1.419+forward)+0.079*edge);
}
// The two sky projections share a fixed direction in the world. The
// angular chart crosses the rear meridian, and the cap covers its pole.
float highVeil(vec2 dir, vec2 wind) {
    float high = layer(dir*vec2(0.519,2.731)+0.027*wind).x;
    return 0.83*high+0.29*layer(vec2(1.297,9.39)*dir+0.019*wind+vec2(0.043*high)).x;
}

float skyVeil(vec3 ray, vec2 dir, vec2 wind, float side, float opening) {
    float cap = opening*smoothstep(0.39,0.72,abs(ray.y));
    float high = 0.0;
    if (cap<1.0) {
        if (side<1.0) { high = highVeil(dir,wind); }
        if (side>0.0 && dot(ray.xz,ray.xz)>0.00000001) {
            float az = atan(ray.x,-ray.z);
            vec2 arc = vec2(az+2.63,ray.y/max(0.26,length(ray.xz)));
            high = mix(high,highVeil(arc,wind),side);
        }
    }
    if (cap>0.0) {
        vec2 uv = ray.xz*(2.0/(1.0+abs(ray.y)));
        vec2 q = turn(uv,0.417)+vec2(0.21,0.13);
        float wisp = layer(q*vec2(0.89,1.413)+0.027*wind).x;
        float plume = layer(q*vec2(2.71,4.73)+0.019*wind+vec2(0.043*wisp)).x;
        high = mix(high,0.83*wisp+0.29*plume,cap);
    }
    return high;
}

// Intersect the surrounding relief in world space. Each range has its
// own radius so that moving the eye separates the near needles from the
// peaks beyond them. Return horizontal position, height and ray distance.
vec3 rangeHit(vec3 eye, vec3 ray, float radius) {
    float a = dot(ray.xz,ray.xz);
    float b = dot(eye.xz,ray.xz);
    float c = dot(eye.xz,eye.xz)-radius*radius;
    float disc = b*b-a*c;
    if (a<0.000001 || disc<=0.0) { return vec3(0.0,0.0,-1.0); }
    float d = (sqrt(disc)-b)/a;
    vec3 p = eye+ray*d;
    return vec3(atan(p.x,-p.z)*radius,p.y,d);
}

vec2 rangeRock(vec2 q, float f, float lift) {
    float x = q.x*(3.87-f*0.331)+f*21.13;
    float peak = fbm(vec2(x,11.0*f));
    float ridge = (peak*peak*0.163-0.113)*(1.0-0.103*f)+lift;
    float y = ridge-q.y;
    float shade = 0.0;
    if (y> -0.091) {
        float spire = fbm(vec2(9.0*x+11.0*y,17.0*y+6.91*peak));
        shade = 0.31+1.81*spire*spire;
    }
    return vec2(y,shade);
}

float rockNeedle(float x, float dx, float k) {
    float tooth = 0.619+0.381*cos(dx*2.49+2.91*k);
    float flutes = 1.0-abs(2.0*fbm(vec2(x*0.81,k+7.0))-1.0);
    float peak = -8.79+(9.17+4.37*tooth+3.19*flutes)*exp(-abs(dx)*(0.101+0.029*k));
    peak += 2.911*fbm(vec2(0.61*x,2.73*k));
    peak -= 2.93*k;
    peak += fbm(vec2(2.319*x,0.717*k))*1.81-0.741;
    return peak;
}

vec3 needleStone(vec2 p, float k, float y, float phase) {
    float fold = fbm(vec2((p.x+0.56*p.y)*1.4,p.y*0.313));
    float strata = fbm(vec2(2.61*p.x-1.17*p.y,1.39*p.y));
    float air = 0.147+0.053*(2.0-k)+0.081*phase;
    return snowySpire(fold,strata,y,phase,air);
}

vec4 draw(vec2 uv) {
    float t = fract(time)*6.28318530718;
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec2 dir = ray.xy/max(0.093,ray.z);
    vec2 wind = vec2(cos(t),sin(t));
    float phase = sat(dot(ray,sun()));
    float forward = 0.031/pow(1.5929-1.54*phase,1.5);
    vec3 gold = vec3(1.107,0.579,0.267);
    float opening = 0.0;
    if (rigChanged()) {
        float bend = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        opening = smoothstep(0.0,0.23,max(bend,rigFov()-1.0));
    }
    float facing = ray.z/max(0.00001,length(ray.xz));
    float side = opening*(1.0-smoothstep(0.29,0.63,facing));
    float high = skyVeil(ray,dir,wind,side,opening);
    float veilLight = 0.627+0.791*high*high;
    vec3 sky = mix(vec3(0.263,0.337,0.471),vec3(1.29,0.693,0.397),exp(-5.11*max(0.0,ray.y)))*veilLight;
    sky += vec3(1.186,0.804,0.489)*(0.021+0.183*forward+0.174*pow(phase,9.0));
    float barrier = 165.0;
    // Join signed silhouette heights before testing visibility. At each
    // hit the cloud march stops at the corresponding surface distance.
    if (ray.y<0.061+0.31*side && ray.y> -0.263-0.19*side) {
        for (int k = 0; k<4; k++) {
            float f = float(k);
            float z = 124.0-21.0*f;
            float dist = (z-eye.z)/max(0.093,ray.z);
            vec2 rock = vec2(0.0);
            if (side<1.0 && ray.z>=0.093 && z>eye.z) {
                vec2 q = (eye.xy+dir*(z-eye.z))/z;
                rock = rangeRock(q,f,0.0);
            } else if (side<=0.0) { continue; }
            if (side>0.0) {
                vec3 arc = rangeHit(eye,ray,z);
                if (arc.z<=0.0) { continue; }
                vec2 q = vec2(arc.x/z+7.39,arc.y/z);
                vec2 back = rangeRock(q,f,0.046-0.006*f);
                rock = mix(rock,back,side);
                dist = mix(dist,arc.z,side);
            }
            if (rock.x>0.0) {
                vec3 outcrop = vec3(0.187,0.201,0.243)*rock.y;
                sky = mix(outcrop,gold,(0.313+0.109*(3.0-f))*(0.579+phase*0.391));
                barrier = dist;
            }
        }
    }
    vec3 light = vec3(0.0);
    float trans = 1.0;
    sky = mix(sky,vec3(0.631,0.347,0.211),1.0-smoothstep(-0.157,-0.049,ray.y));
    // Rock needles punch through the cloud deck. Use the same fluting,
    // snow and sun phase on the ranges that continue behind the eye.
    if (ray.y<0.143+0.27*side && ray.y> -0.37-0.19*side) {
        for (int i = 0; i<3; i++) {
            float k = float(i);
            float z = 64.0-18.3*k;
            vec2 p = eye.xy+dir*(z-eye.z);
            float dist = (z-eye.z)/max(0.097,ray.z);
            float y = 0.0;
            if (side<1.0 && ray.z>0.097 && z>eye.z) {
                float dx = p.x-(55.19-3.29*k);
                if (i==2) { dx -= 7.7; }
                y = rockNeedle(p.x,dx,k)-p.y;
            } else if (side<=0.0) { continue; }
            vec2 other = vec2(0.0);
            if (side>0.0) {
                float radius = 59.0-10.1*k;
                vec3 arc = rangeHit(eye,ray,radius);
                if (arc.z<=0.0) { continue; }
                float dx = arc.x+radius*(1.61-0.107*k);
                float center = arc.x+radius*(0.31+0.069*k);
                float east = arc.x-radius*(1.17+0.071*k);
                if (abs(center)<abs(dx)) { dx = center; }
                if (abs(east)<abs(dx)) { dx = east; }
                other = arc.xy;
                float rise = rockNeedle(other.x,dx,k)-other.y;
                y = mix(y,rise,side);
                dist = mix(dist,arc.z,side);
            }
            if (y>0.0) {
                vec3 stone = vec3(0.0);
                if (side<1.0) { stone = needleStone(p,k,y,phase); }
                if (side>0.0) { stone = mix(stone,needleStone(other,k,y,phase),side); }
                sky = mix(sky,stone,smoothstep(0.0,0.093,y));
                barrier = dist;
            }
        }
    }
    float layerDepth = 0.0;
    if (ray.y<0.053 || eye.y< -1.013) {
        float nearD = max(0.43,(eye.y+1.013)/max(0.001,-ray.y));
        float farD = min(barrier,(eye.y+10.11)/max(0.01,-ray.y));
        if (eye.y< -1.013) {
            nearD = 0.029;
            if (ray.y>=0.0) { farD = min(barrier,(-1.013-eye.y)/max(0.01,ray.y)); }
            if (eye.y< -10.11) { farD = 14.0; }
        }
        vec3 drift = vec3(wind.x*1.61,0.13*sin(2.0*t),wind.y*1.21);
        float d = nearD;
        float last = nearD;
        float prev = -0.09;
        for (int i = 0; i<42; i++) {
            if (d>farD || trans<0.023) { break; }
            vec3 p = eye+d*ray+drift;
            float height = liquid(p);
            if (height<0.0) {
                last = d;
                prev = height;
                d += max(0.051,0.0047*d-0.381*height);
                continue;
            }
            if (prev<0.0) {
                d = mix(last,d,-prev/(height-prev));
                p = eye+d*ray+drift;
                height = max(0.061,liquid(p));
            }
            prev = height;
            float rho = sat(2.73*height+0.053);
            float stepLength = 0.076+0.0017*d+0.153*rho;
            float face = liquid(p+sun()*0.139);
            float density = 3.81*sat(face)+2.67*sat(bulk(p+sun()*0.49))+1.913*sat(bulk(p+sun()*1.13))+1.113*sat(bulk(p+sun()*2.71));
            float vis = exp(-density*1.637);
            float gradient = sat(0.349+1.831*(height-face));
            float absorb = 1.0-exp(-rho*stepLength*(5.317+3.291*veil));
            float rim = 1.0-exp(-2.31*rho);
            float powder = 2.0*vis*(1.0-vis*vis);
            vec3 volume = mix(cloudLight(vis,powder,forward,rim,p.y),gold,1.0-exp(-0.0039*d));
            d += stepLength;
            volume *= 0.293+1.169*gradient;
            light += volume*(trans*absorb);
            layerDepth += d*trans*absorb;
            trans *= 1.0-absorb;
        }
    }
    float haze = 1.0-smoothstep(0.0,0.079,abs(ray.y+0.043));
    vec3 view = mix(light+trans*sky,gold*(0.61+0.139*phase),0.197*haze);
    return vec4(view,layerDepth+trans*barrier);
}

void main() { fragColor = draw(v_texCoord); }
