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
uniform float ascend;
uniform float bankAngle;
uniform sampler2D worldTex;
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



// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
float procession(float z, float t) {
    float a = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

float rigDivide(float d) {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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
    float t = 6.28318530718*fract(time);
    float z = 0.78*(approach-0.5);
    return vec3(0.53*procession(z,t)+0.197+0.82*(travel-0.5),0.961+0.539*altitude+0.023*sin(t*16.0),z);
}
vec3 camera() {
    vec3 origin = authoredEye();
    if (!rigChanged()) { return origin; }
    vec3 pos = rigOrigin(origin,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    // Follow the moving treads over the central valley. Outside the path
    // the track rises with the slip faces and clears the standing stones.
    float t = 6.28318530718*fract(time);
    float s = clamp(pos.z/0.81,-5.0,122.0);
    float riser = s*(0.171+0.031*ascend)+0.00311*sq(max(0.0,s-11.0));
    // Measure width across the path, including the bends where a tread
    // spans more of the x axis at a fixed depth.
    float slope = (procession(pos.z+0.405,t)-procession(pos.z-0.405,t))/0.81;
    float offset = abs(pos.x-procession(pos.z,t))/sqrt(1.0+slope*slope);
    float aisle = 1.0-smoothstep(1.9,3.71,offset);
    float flank = smoothstep(0.73,3.73,abs(pos.x-procession(pos.z,0.0)));
    float sand = -0.64+0.046*clamp(pos.z,-29.0,37.0);
    float swell = 3.61+1.69*smoothstep(5.11,12.0,pos.z)+0.39*smoothstep(3.0,5.0,pos.z);
    float crest = sand+flank*swell+0.461;
    // The banked outer edge and its finials rise above the tread center.
    float advance = clamp(pos.z,0.0,98.0);
    float guard = 0.871+0.005*advance+(0.20+0.0115*advance)*smoothstep(0.42,1.50,offset);
    float tread = mix(crest,max(crest,riser+guard),aisle);
    // The entrance spires in the pose pass stand proud of the dune envelope.
    vec2 gate = vec2(-5.019,5.727);
    if (pos.x>0.0) { gate = vec2(4.61,5.493); }
    float approachGate = 1.0-smoothstep(0.47,2.8,length(pos.xz-gate));
    tread = mix(tread,max(tread,6.58),approachGate);
    float change = length(pos-origin);
    float rise = max(0.0,tread-pos.y);
    float headroom = rise*rise/(0.241+rise);
    pos.y += headroom*smoothstep(0.0,1.37,change);
    return pos;
}
vec3 viewRay(vec2 uv, vec3 eye) {
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    float phase = 6.28318530718*fract(time);
    film = turn(film,0.064*bankAngle*sin(phase+0.37));
    vec2 yz = turn(vec2(film.y,0.947),-(0.214+0.033*sin(phase*2.0)));
    vec2 xz = turn(vec2(film.x,yz.y),0.021+0.019*cos(phase+0.71));
    if (!rigChanged()) { return normalize(vec3(xz.x,yz.x,xz.y)); }
    // Compensate for lifting the eye over obstructions when circling
    // the procession. Keep the hand-held pitch on top of that correction.
    vec3 startEye = authoredEye();
    vec3 requested = rigOrigin(startEye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    float lift = eye.y-requested.y;
    vec3 ahead = vec3(-viewMatrix[0].z,-viewMatrix[1].z,viewMatrix[2].z);
    vec2 toward = startEye.xz+vec2(0.0,6.0)-eye.xz;
    float lateral = smoothstep(0.25,2.7,length(requested.xz-startEye.xz));
    float aim = sat(dot(toward,ahead.xz)/max(0.41,length(toward)));
    float pitch = atan(lift/max(5.81,length(toward)))*aim*lateral;
    vec2 sweep = turn(vec2(yz.x,xz.y),pitch);
    return rigDirection(normalize(vec3(xz.x,sweep.x,sweep.y)),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
// World-aligned sheets, each with its own wind phase and focus distance.
vec3 scatter(vec3 eye, vec3 ray, float depth, float t) {
    vec3 light = vec3(0.0);
    for (int k = 0; k < 7; k++) {
        float z = float(k)*2.45+1.5;
        float dist = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        vec2 p = eye.xy+ray.xy*dist;
        float span = 0.56+0.04*z;
        vec2 flow = (p-(vec2(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2(z*17.0);
        vec2 cell = floor(flow);
        float id = hashCell(ivec2(cell));
        vec2 shift = vec2(id,hashCell(ivec2(cell+vec2(3.0,27.0))));
        vec2 delta = fract(flow)-vec2(0.5)-(shift-vec2(0.5))*0.51;
        delta += vec2(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        float blur = 0.0024*abs(dist-6.0*focus-1.2);
        float rad = (0.0027+0.004*id+blur+dist*0.00074)/span;
        float r = dot(delta,delta)/sq(rad);
        float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        float fade = (1.0-smoothstep(0.101,0.159,length(delta)))*smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3(0.347,0.491,1.931)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*motes*0.51;
}


// A sheaf of inclined dust sheets flows along the falling arc. The
// horizontal transport happens before the bend, never across the plume.
vec3 stardust(vec3 eye, vec3 ray, float depth, float t) {
    vec3 sum = vec3(0.0);
    for (int j = 0;j<7;j++) {
        float k = float(j)-3.0;
        float d = (7.51+k*0.331-eye.z-0.429*eye.x)/rigDivide(ray.z+0.429*ray.x);
        if (d<0.51 || d>depth+0.11) { continue; }
        vec3 p = eye+ray*d;
        float y = 1.811-0.541*p.x+0.043*k+0.271*sin(p.x*1.117+t+0.441*k);
        float gap = p.y-y;
        if (abs(gap)>1.27) { continue; }
        float u = p.x*1.31+k*13.13;
        float ribbon = exp(-sq(gap*4.71));
        float wind = 0.57+0.43*sin(2.0*u-3.0*t);
        float fog = ribbon*(0.113+wind)*0.056;
        float scale = 9.1+0.89*k;
        vec2 st = vec2(p.x*scale-t*6.366197724,gap*scale)+vec2(59.0*k);
        vec2 cell = floor(st);
        vec2 seed = vec2(cell.x-40.0*floor(cell.x/40.0),cell.y);
        float id = hashCell(ivec2(seed));
        vec2 local = fract(st)-vec2(0.5)-0.409*(vec2(id,hashCell(ivec2(seed+vec2(17.0,31.0))))-vec2(0.5));
        float blur = 0.008*abs(d-5.0-6.0*focus);
        float rad = min(0.103,0.051+0.043*id+blur);
        float radius = dot(local,local)/sq(rad);
        float glint = (exp(-radius)+0.073*exp(-0.1*radius))/(1.0+7.1*blur);
        float pulse = sq(sq(0.51+0.49*sin(t*4.0+id*63.117)))*smoothstep(0.47,0.91,id);
        float flow = (0.421+1.69*wind)*pulse*exp(-sq(gap*2.19));
        float nova = smoothstep(0.917,0.99,id);
        glint += nova*(3.611*exp(-0.551*radius)+0.37*exp(-0.209*radius));
        // Compact support keeps the whole halo inside its jittered cell.
        glint *= 1.0-smoothstep(0.171,0.287,length(local));
        float visible = smoothstep(-0.107,0.29,depth-d)*smoothstep(0.251,1.37,p.y+0.71);
        sum += visible*(vec3(0.007,0.137,0.911)*fog+vec3(0.491,1.47,5.331)*flow*glint);
    }
    return sum*motes;
}

// Walk the wind-displaced grid in world space. The support of each
// drifting mote fits entirely within its cell, including the soft halo.
vec3 airMotes(vec3 eye, vec3 ray, float depth, float t) {
    float span = 1.21;
    vec3 wind = vec3(0.91*sin(t),0.56*cos(t*2.0),0.39*sin(2.0*t+1.13));
    vec3 start = (eye-wind)/span;
    vec3 cell = floor(start);
    vec3 direction = 2.0*step(vec3(0.0),ray)-vec3(1.0);
    vec3 stride = vec3(span)/max(abs(ray),vec3(0.0000001));
    vec3 nextT = (vec3(0.5)+0.5*direction-fract(start))*direction*stride;
    float limit = min(depth,21.0);
    float light = 0.0;
    for (int j = 0; j<36; j++) {
        vec2 key = cell.xy+cell.z*vec2(71.0,127.0);
        float id = hashCell(ivec2(key));
        vec3 shift = vec3(id,hashCell(ivec2(key+vec2(3.0,27.0))),hashCell(ivec2(key+vec2(41.0,5.0))));
        vec3 drift = vec3(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*17.0));
        vec3 p = (cell-start+vec3(0.5)+(shift-vec3(0.5))*0.51-0.078*drift)*span;
        float dist = dot(p,ray);
        vec3 off = p-ray*dist;
        float separation = dot(off,off);
        if (dist>0.25 && dist<limit && separation<sq(0.159*span)) {
            float blur = 0.0024*abs(dist-6.0*focus-1.2);
            float rad = 0.0027+0.004*id+blur+dist*0.00074;
            float r = separation/sq(rad);
            float shine = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
            float fade = (1.0-smoothstep(0.101,0.159,sqrt(separation)/span))*smoothstep(0.25,1.35,dist);
            fade *= smoothstep(0.0,0.44,depth-dist)*(1.0-smoothstep(16.2,21.0,dist));
            light += (exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
        }
        float crossing = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing>=limit) { break; }
        vec3 hop = step(nextT,vec3(crossing));
        cell += hop*direction;
        nextT += hop*stride;
    }
    return vec3(0.347,0.491,1.931)*light*motes*0.51;
}

// Clip against a band in the local coordinates of the falling stream.
// A parallel ray inside the band sees the particles along its path.
vec2 arcInterval(vec2 segment, float offset, float slope, float width) {
    if (abs(slope)<0.0000001) {
        if (abs(offset)>width) { return vec2(1.0,0.0); }
        return segment;
    }
    float a = (-width-offset)/slope;
    float b = (width-offset)/slope;
    return vec2(max(segment.x,min(a,b)),min(segment.y,max(a,b)));
}

float arcCrest(float x, float k, float t) {
    return 1.811-0.541*x+0.043*k+0.271*sin(x*1.117+t+0.441*k);
}

// Reconstruct the moving particle centers from the original wrapped
// coordinates. Evaluate round glints perpendicular to the viewing ray.
vec3 arcDust(vec3 eye, vec3 ray, float depth, float t) {
    vec3 sum = vec3(0.0);
    float slope = ray.z+0.429*ray.x;
    float cellRate = max(abs(ray.x),abs(ray.y+0.541*ray.x)+0.303*abs(ray.x));
    for (int j = 0; j<7; j++) {
        float k = float(j)-3.0;
        float z = 7.51+k*0.331;
        float scale = 9.1+0.89*k;
        // Overlap neighboring wind bands so grazing rays see a volume.
        float width = 0.331+0.263/scale;
        vec2 segment = vec2(0.17,min(72.0,depth+0.11));
        segment = arcInterval(segment,eye.z+0.429*eye.x-z,slope,width);
        segment = arcInterval(segment,eye.y+0.541*eye.x-1.811-0.043*k,ray.y+0.541*ray.x,1.58);
        if (segment.y<=segment.x) { continue; }
        float span = segment.y-segment.x;
        float steps = clamp(ceil(span*scale*cellRate*3.71),5.0,144.0);
        vec2 previous = vec2(100000.0);
        float fog = 0.0;
        for (int i = 0; i<144; i++) {
            if (float(i)>=steps) { break; }
            float d = segment.x+span*(float(i)+0.5)/steps;
            vec3 p = eye+ray*d;
            float gap = p.y-arcCrest(p.x,k,t);
            float u = p.x*1.31+k*13.13;
            float wind = 0.57+0.43*sin(2.0*u-3.0*t);
            float veilT = smoothstep(0.17,0.67,d)*smoothstep(-0.107,0.29,depth-d);
            veilT *= smoothstep(0.251,1.37,p.y+0.71)*(1.0-smoothstep(46.0,72.0,d));
            float across = p.z+0.429*p.x-7.51;
            float weight = 1.0-smoothstep(0.0,0.331,abs(across-0.331*k));
            weight *= (1.0-smoothstep(0.53,1.31,abs(across)))*smoothstep(-24.0,-8.0,p.x);
            fog += exp(-sq(gap*4.71))*(0.113+wind)*0.056*veilT*weight;
            vec2 st = vec2(p.x*scale-t*6.366197724,gap*scale)+vec2(59.0*k);
            vec2 cell = floor(st);
            if (all(equal(cell,previous))) { continue; }
            previous = cell;
            vec2 seed = vec2(cell.x-40.0*floor(cell.x/40.0),cell.y);
            float id = hashCell(ivec2(seed));
            vec2 jitter = vec2(0.5)+0.409*(vec2(id,hashCell(ivec2(seed+vec2(17.0,31.0))))-vec2(0.5));
            vec2 origin = (cell+jitter-vec2(59.0*k)+vec2(t*6.366197724,0.0))/scale;
            float x = origin.x;
            float height = origin.y;
            // Carry the lateral offset with each particle through the phase wrap.
            float drift = 0.295*(hashCell(ivec2(seed+vec2(37.0,11.0)))+hashCell(ivec2(seed+vec2(23.0,53.0)))-1.0);
            drift += 0.035*sin(2.0*t+0.77*x+id*48.0);
            vec3 center = vec3(x,arcCrest(x,k,t)+height,z-0.429*x+drift);
            vec3 rel = center-eye;
            float dist = dot(rel,ray);
            if (dist<=0.17 || dist>=depth+0.11) { continue; }
            float separation = length(rel-ray*dist)*scale;
            if (separation>=0.231) { continue; }
            float blur = 0.008*abs(dist-5.0-6.0*focus);
            float rad = min(0.103,0.051+0.043*id+blur);
            float radius = sq(separation/rad);
            float glint = (exp(-radius)+0.073*exp(-0.1*radius))/(1.0+7.1*blur);
            float pulse = sq(sq(0.51+0.49*sin(t*4.0+id*63.117)))*smoothstep(0.47,0.91,id);
            float gust = 0.57+0.43*sin(2.0*(x*1.31+k*13.13)-3.0*t);
            float flow = (0.421+1.69*gust)*pulse*exp(-sq(height*2.19));
            float nova = smoothstep(0.917,0.99,id);
            glint += nova*(3.611*exp(-0.551*radius)+0.37*exp(-0.209*radius));
            glint *= 1.0-smoothstep(0.151,0.231,separation);
            float visible = smoothstep(-0.107,0.29,depth-dist)*smoothstep(0.251,1.37,center.y+0.71);
            visible *= smoothstep(0.17,0.67,dist)*(1.0-smoothstep(46.0,72.0,dist));
            visible *= (1.0-smoothstep(0.53,1.31,abs(0.331*k+drift)))*smoothstep(-24.0,-8.0,x);
            sum += visible*vec3(0.491,1.47,5.331)*flow*glint;
        }
        sum += vec3(0.007,0.137,0.911)*fog*min(2.1,span/0.331)/steps;
    }
    return sum*motes;
}

vec4 draw(vec2 uv) {
    ivec2 pixel = ivec2(uv*vec2(textureSize(worldTex,0)));
    vec4 sampleColor = texelFetch(worldTex,pixel,0);
    vec3 eye = camera();
    vec3 ray = viewRay(uv,eye);
    float t = 6.28318530718*fract(time);
    float moved = 0.0;
    if (rigChanged()) {
        float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
        tilt = max(tilt,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
        moved = smoothstep(0.0,0.31,max(max(tilt,0.47*length(eye-authoredEye())),abs(rigFov()-1.0)));
    }
    vec3 radiance = sampleColor.rgb;
    if (moved<1.0) {
        radiance += scatter(eye,ray,sampleColor.a,t);
        radiance += stardust(eye,ray,sampleColor.a,t);
    }
    if (moved>0.0) {
        vec3 air = airMotes(eye,ray,sampleColor.a,t)+arcDust(eye,ray,sampleColor.a,t);
        radiance = mix(radiance,sampleColor.rgb+air,moved);
    }
    vec3 halo = vec3(0.0);
    ivec2 hi = ivec2(textureSize(worldTex,0))-ivec2(1);
    for (int i = 0; i < 8; i++) {
        float a = float(i)*2.39996;
        vec2 delta = vec2(cos(a),sin(a))*(0.96+0.14*float(i*i))*resolution.y/720.0;
        vec3 spill = texelFetch(worldTex,clamp(pixel+ivec2(round(delta)),ivec2(0),hi),0).rgb;
        halo += max(spill-vec3(0.54),vec3(0.0));
    }
    radiance += halo*0.041;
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
