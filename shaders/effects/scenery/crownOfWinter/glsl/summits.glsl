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
uniform float curtain;
uniform float braid;
uniform float power;
uniform float beacon;
uniform float ripples;
uniform float wind;
uniform float snow;
uniform float focus;
uniform highp sampler2D weatherTex;
uniform highp sampler2D skyTex;
uniform highp sampler2D landTex;
uniform highp sampler2D spursTex;
out vec4 fragColor;

float phaseAngle() {
    return 6.28318530718*fract(time);
}

float zoom() {
    return mix(1.083,1.346,approach);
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

float rigMotion() {
    float shift = length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    float arc = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    arc = max(arc,length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0)));
    return smoothstep(0.0,0.76,max(shift,max(arc,abs(rigFov()-1.0))));
}

vec3 rigEye() {
    vec3 pos = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.8);
    // The authored horizon sits on the water. Leave the surface
    // gradually and retain a little clearance on low tracking moves.
    float under = min(0.0,pos.y);
    pos.y = max(0.0,pos.y)+rigMotion()*(0.31+0.43*exp(under*2.31));
    // Cross the snow banks above their trees. Follow the same
    // travel offset as the near shore and leave the channel clear.
    vec2 bank = pos.xz+vec2((travel-0.5)*1.16,0.0);
    float radius = length(bank);
    float coast = max(abs(bank.x)-1.36-0.204*abs(bank.y-0.84),-bank.y-4.29);
    float canopy = smoothstep(3.25,5.08,radius)*(1.0-smoothstep(11.45,13.5,radius));
    float ground = rigMotion()*(0.46+2.94*canopy)*smoothstep(-1.32,-0.24,coast);
    float lift = max(0.0,ground-pos.y);
    pos.y += lift*lift/(lift+0.032);
    // Rise over the roofs when crossing the island.
    float lateral = min(1.0,resolution.x/(1.14*resolution.y));
    vec2 q = (pos.xz-vec2(0.0,16.0))/(16.0*mix(1.083,1.346,approach));
    q.x += (-0.003+0.233*(travel-0.5))*lateral;
    float outerWall = 1.0-smoothstep(0.94,1.41,max(abs(q.x)/0.352,abs(q.y)/0.182));
    float keep = 1.0-smoothstep(0.0,1.0,length((q-vec2(0.037,0.062))/vec2(0.346,0.267)));
    float rise = max(0.0,outerWall*(0.217+0.337*keep)*16.0*mix(1.083,1.346,approach)-pos.y);
    pos.y += rise*rise/(rise+0.086);
    return pos;
}

vec3 rigRay(vec2 screenPos) {
    return rigDirection(vec3(screenPos * rigFov() + vec2(0.0,0.0),1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}

// Intersect the program ray with each authored layer in its own depth plane.
vec2 rigAtDepth(vec2 screenPos, float distanceZ) {
    if (!rigChanged()) { return screenPos; }
    vec3 eyePos = rigEye();
    vec3 dir = rigRay(screenPos);
    float travelZ = (distanceZ*1.0-eyePos.z)/rigDivide(dir.z);
    if (travelZ<=0.0) { return vec2(8.0); }
    return (eyePos.xy+travelZ*dir.xy)/distanceZ-vec2(0.0,0.0);
}

vec2 rigDistant(vec2 screenPos) {
    if (!rigChanged()) { return screenPos; }
    vec3 dir = normalize(rigRay(screenPos));
    float horizontal = length(dir.xz);
    float azimuth = 0.0;
    if (horizontal>0.00001) { azimuth = atan(dir.x,dir.z); }
    vec2 dome = vec2(azimuth,dir.y/max(0.17,horizontal));
    float facing = dir.z/max(0.00001,horizontal);
    return mix(dome,dir.xy/max(0.081,dir.z),smoothstep(0.19,0.52,facing)*smoothstep(0.13,0.35,horizontal));
}

vec2 projectView(vec2 pixel) {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    return (pixel-vec2(0.5,0.211+0.052*altitude)*resolution)*span/resolution.y;
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}


vec4 field(vec2 p) {
    vec2 g = fract(p)*512.0;
    ivec2 i = ivec2(floor(g));
    ivec2 j = (i+ivec2(1)) & ivec2(511);
    vec2 f = fract(g);
    return mix(mix(texelFetch(weatherTex,i,0),texelFetch(weatherTex,ivec2(j.x,i.y),0),f.x),
               mix(texelFetch(weatherTex,ivec2(i.x,j.y),0),texelFetch(weatherTex,j,0),f.x),f.y);
}

vec4 atmosphere(vec2 uv) {
    ivec2 dims = ivec2(textureSize(skyTex,0));
    vec2 q = uv*vec2(dims)-vec2(0.5);
    ivec2 base = ivec2(floor(q));
    vec2 t = fract(q);
    ivec2 hi = dims-ivec2(1);
    ivec2 i = clamp(base,ivec2(0),hi);
    ivec2 j = clamp(base+ivec2(1),ivec2(0),hi);
    return mix(mix(texelFetch(skyTex,i,0),texelFetch(skyTex,ivec2(j.x,i.y),0),t.x),
               mix(texelFetch(skyTex,ivec2(i.x,j.y),0),texelFetch(skyTex,j,0),t.x),t.y);
}

// A stereographic chart keeps stars round through the zenith and across
// the rear meridian. Accumulate neighboring cells to preserve their halos.
vec3 polarStars(vec3 beam, float starlight) {
    float scale = 1.42/(1.0+max(0.0,beam.y));
    vec2 starPos = (vec2(beam.x,-beam.z)*scale+vec2(0.08*(travel-0.5),0.0))*126.0;
    vec2 grid = floor(starPos);
    float pixel = 126.0*scale*rigFov()/min(resolution.y,resolution.x/1.03);
    float variance = min(1.0,pixel*pixel);
    float width = 1.0+12.0*variance;
    float haloWidth = 1.0+3.0*variance;
    vec3 stars = vec3(0.0);
    for (int y = -1; y<=1; y++) {
        for (int x = -1; x<=1; x++) {
            vec2 cell = grid+vec2(float(x),float(y));
            float h = hashCell(ivec2(cell));
            if (h<=0.85) { continue; }
            vec2 delta = starPos-cell-vec2(0.105)-0.79*vec2(hashCell(ivec2(cell+vec2(1.0))),hashCell(ivec2(cell+vec2(4.0))));
            float b = 0.75+0.25*sin(h*412.0+phaseAngle()*3.0);
            float bright = smoothstep(0.85,1.0,h);
            float d2 = dot(delta,delta);
            float disc = (1.37+0.91*h)*exp(-72.0*d2/width)/width;
            vec3 spectral = mix(vec3(0.52,0.80,1.0),vec3(1.0,0.73,0.44),hashCell(ivec2(cell+vec2(7.0,14.0))));
            float glint = bright*bright*disc;
            if (h>0.998) { glint += 0.27*exp(-18.0*d2/haloWidth)/haloWidth; }
            stars += spectral*b*glint*starlight*(1.0-smoothstep(0.81,1.21,d2));
        }
    }
    return stars;
}

vec3 night(vec2 sensor, vec2 uv) {
    vec2 p = sensor;
    vec3 beam = vec3(0.0,0.0,1.0);
    float dome = 0.0;
    float height = p.y;
    if (rigChanged()) {
        beam = normalize(rigRay(projectView(uv*resolution)));
        vec2 windowSize = vec2(0.5*max(1.03,resolution.x/resolution.y),0.789*max(1.0,1.03*resolution.y/resolution.x));
        vec2 edge = abs(beam.xy)-beam.z*windowSize;
        dome = smoothstep(0.0,0.23,max(edge.x,edge.y));
        p = beam.xy/max(beam.z,0.00001);
        height = beam.y/max(0.00001,length(beam.xz));
        if (dome<1.0) { height = mix(p.y,height,dome); }
    }
    vec3 sky = mix(vec3(0.042,0.098,0.195),vec3(0.012,0.023,0.051),smoothstep(0.0,0.68,height));
    vec3 air = atmosphere(uv).rgb;
    vec3 gradient = sky;
    float starlight = 1.0/(1.0+0.92*(sky.g+air.g));
    if (dome<1.0) {
        vec2 starPos = (p+vec2(0.08*(travel-0.5),0.0))*126.0;
        vec2 cell = floor(starPos);
        float h = hashCell(ivec2(cell));
        vec2 delta = (fract(starPos)-vec2(0.105)-0.79*vec2(hashCell(ivec2(cell+vec2(1.0))),hashCell(ivec2(cell+vec2(4.0)))));
        float b = 0.75+0.25*sin(h*412.0+phaseAngle()*3.0);
        float bright = smoothstep(0.85,1.0,h);
        float d2 = dot(delta,delta);
        float disc = (1.37+0.91*h)*exp(-72.0*d2);
        vec3 spectral = mix(vec3(0.52,0.80,1.0),vec3(1.0,0.73,0.44),hashCell(ivec2(cell+vec2(7.0,14.0))));
        sky += spectral*b*bright*bright*starlight*disc;
        if (h>0.998) {
            sky += spectral*b*0.27*starlight*exp(-18.0*d2);
        }
    }
    if (dome>0.0) { sky = mix(sky,gradient+polarStars(beam,starlight),dome); }
    if (beam.z>0.00001) {
        vec2 moon = p-vec2(min(0.544,0.366+0.215*max(0.0,resolution.x/resolution.y-0.72))-0.06*travel,0.53+0.021*altitude);
        float r = length(moon);
        sky += vec3(0.16,0.36,0.50)*exp(-10.0*r)+vec3(0.81,0.88,0.76)*exp(-32.0*r);
        // Moon dogs appear where the slanting ice crystals refract the crescent.
        vec2 halo = moon*vec2(1.0,1.03);
        float frost = 0.48+field(vec2(halo.x*3.4,halo.y)).r;
        float arc = length(halo);
        float dog = exp(-134.0*abs(halo.y));
        sky += (0.036+0.18*dog)*frost*vec3(exp(-143.0*abs(arc-0.144)),exp(-128.0*abs(arc-0.15)),exp(-121.0*abs(arc-0.156)));
        if (r<0.046) {
            vec2 m = moon/0.044;
            vec3 normal = vec3(m,sqrt(max(0.0,1.0-dot(m,m))));
            vec2 atlas = m/(0.66+normal.z);
            vec3 crater = field(atlas*0.29+vec2(0.34,0.55)).rgb;
            float relief = field(atlas*0.083+vec2(0.4,0.6)).r;
            float light = dot(normal,normalize(vec3(0.84,-0.18,0.07)));
            float shelf = smoothstep(0.375,0.52,0.52*relief+0.48*crater.r);
            // Project crater bowls onto the sphere, so rims narrow towards
            // the limb. The sunward lip and the far interior catch opposite light.
            float rimLight = 0.0;
            for (int j = 0; j<2; j++) {
                float k = float(j);
                vec2 grid = atlas*(3.69+6.5*k)+vec2(7.83,18.15);
                vec2 tile = floor(grid);
                float rock = hashCell(ivec2(tile));
                vec2 center = vec2(hashCell(ivec2(tile+vec2(58.0))),hashCell(ivec2(tile+vec2(124.0))));
                vec2 rel = fract(grid)-vec2(0.5)-0.26*(center-vec2(0.5));
                float size = 0.071+0.212*rock;
                float range = length(rel);
                float d = (range-size)/size;
                float facing = dot(rel,vec2(0.965,0.263))/max(0.001,range);
                float ridge = exp(-23.0*d*d)-0.79*exp(-14.0*(d+0.44)*(d+0.44));
                rimLight += ridge*facing*(0.22-0.092*k)*smoothstep(0.03,0.21,rock);
            }
            float maria = smoothstep(0.27,0.71,0.36*crater.r+0.64*relief);
            float day = max(0.0,light+smoothstep(-0.14,0.09,light)*(rimLight+0.27*(crater.r-0.48)));
            float mineral = 0.095+0.36*maria+0.14*shelf+0.31*crater.r+0.08*crater.b;
            vec3 earthshine = vec3(0.032, 0.088, 0.165) * max(0.05, mineral + 0.42 * rimLight);
            vec3 lunar = earthshine + vec3(2.85, 3.06, 3.38) * sqrt(day) * mineral;
            lunar += vec3(0.46, 0.66, 0.86) * exp(-7.5 * normal.z);
            float moonEdge = 1.0 - smoothstep(0.042, 0.045, r);
            sky = mix(sky, lunar, moonEdge);
        }
    }
    // Aurora and ice crystals scatter light in front of the lunar disc.
    sky += air;
    // A brief meteor shower. The luminous head travels down the same
    // path as its fading wake. Each event dies before its phase wraps.
    if (beam.z>0.00001 && p.y>0.25) {
        for (int j = 0; j<4; j++) {
            float k = float(j);
            float id = hashCell(ivec2(vec2(k,86.0)));
            float age = fract(fract(time)+0.286*k+0.09*id);
            if (age>=0.086) { continue; }
            float t = age/0.086;
            float flash = smoothstep(0.0,0.17,t)*(1.0-smoothstep(0.43,1.0,t));
            vec2 start = vec2(0.67-0.337*k+0.05*(0.5-travel),0.692-0.058*id);
            vec2 path = vec2(-0.34-0.17*id,-0.218-0.10*id);
            vec2 relative = p-start-path*t;
            vec2 forward = normalize(path);
            float tail = -dot(relative,forward);
            float off = abs(dot(relative,vec2(-forward.y,forward.x)));
            float burn = exp(-460000.0*dot(relative,relative));
            float streak = exp(-950.0*off-24.0*abs(tail))*smoothstep(-0.001,0.003,tail);
            sky += vec3(0.57,1.16,1.66)*(burn*4.0+streak*1.8)*flash;
        }
    }
    return sky;
}

// The height atlas spans the horizontal support of the entire frustum.
// A tilted lens can look over a pole, requiring a full circle of columns.
vec4 rangeFrame() {
    float span = max(1.0,1.03*resolution.y/resolution.x);
    float low = 0.211+0.052*altitude;
    vec2 f = rigRay(vec2(0.0)).xz;
    vec2 r = rigRay(vec2(0.5*span*resolution.x/resolution.y,0.0)).xz-f;
    vec2 u = rigRay(vec2(0.0,span)).xz-f;
    vec2 front = vec2(0.0,1.0);
    if (length(f)>0.00001) { front = normalize(f); }
    vec2 side = vec2(front.y,-front.x);
    float along = length(f)-abs(dot(r,front))+min(-low*dot(u,front),(1.0-low)*dot(u,front));
    float across = abs(dot(r,side))+(1.0-low)*abs(dot(u,side));
    float slope = max(0.0001,across/max(0.08,along));
    float circle = 1.0-smoothstep(0.08,0.65,along);
    float curve = mix(slope,0.12,circle);
    float sweep = mix(atan(slope),3.14159265359,circle);
    if (length(f)<0.08) { front = vec2(0.0,1.0); }
    return vec4(front,curve,sweep/atan(curve));
}

// Near the authored valley preserve its rectilinear scale exactly.
float rangeScale(vec2 bearing) {
    return mix(0.79,bearing.y,smoothstep(0.12,0.65,bearing.y));
}

// Intersect the concentric relief samples in front-to-back order.
// Outside the basin, trace both sides of the mountains along the chord.
vec2 rangeSlice(vec2 origin, vec2 dir, float slice) {
    float along = dot(origin,dir);
    float lateral = origin.x*dir.y-origin.y*dir.x;
    float farR = 160.0;
    float radius = 28.0+132.0*slice;
    float extent = length(origin);
    float walk = sqrt(max(0.0,radius*radius-lateral*lateral))-along;
    if (extent>25.5) {
        float chord = sqrt(max(0.0,farR*farR-lateral*lateral));
        float start = max(0.025,-along-chord);
        float stop = max(start,-along+chord);
        walk = mix(walk,mix(start,stop,slice),smoothstep(25.5,28.0,extent));
        radius = length(origin+dir*walk);
    }
    return vec2(max(0.025,walk),radius);
}

// Return the first crossing of the linearly interpolated profile.
// Mixing column bounds is conservative. Verify individual candidates
// since the two columns can peak at different depths within a block.
vec4 ridgePoint(ivec2 columns, float blend, int row) {
    vec4 a = texelFetch(landTex,ivec2(columns.x,row),0);
    if (blend==0.0) { return a; }
    return mix(a,texelFetch(landTex,ivec2(columns.y,row),0),blend);
}

int ridgeHit(ivec2 columns, float blend, float elevation) {
    for (int band = 0; band<12; band++) {
        vec4 peaks = texelFetch(spursTex,ivec2(columns.x,band),0);
        if (blend>0.0) { peaks = mix(peaks,texelFetch(spursTex,ivec2(columns.y,band),0),blend); }
        if (max(max(peaks.x,peaks.y),max(peaks.z,peaks.w))<elevation) { continue; }
        for (int block = 0; block<4; block++) {
            if (peaks[block]<elevation) { continue; }
            int row = 16*band+4*block;
            for (int i = 0; i<4; i++) {
                if (ridgePoint(columns,blend,row+i).x>=elevation) { return row+i; }
            }
        }
    }
    return -1;
}

ivec2 ridgeColumns(ivec2 cols, int atlasWidth, bool wrap) {
    if (wrap) { return (cols+ivec2(atlasWidth))%ivec2(atlasWidth); }
    return clamp(cols,ivec2(0),ivec2(atlasWidth-1));
}

// Locate shoreline features in the same world as the high ridges.
vec2 shoreView(vec3 eye, vec2 dir, float grade, float radius) {
    float lateral = eye.x*dir.y-eye.z*dir.x;
    float range2 = radius*radius-lateral*lateral;
    float along = sqrt(max(0.0,range2))-dot(eye.xz,dir);
    if (range2<=0.0 || along<=0.0) { return vec2(0.0,1.0); }
    vec2 bearing = (eye.xz+dir*along)/radius;
    float scale = rangeScale(bearing);
    return vec2(bearing.x/scale+0.53*max(0.0,0.65-bearing.y),(eye.y+along*grade)/(radius*scale));
}

vec4 draw(vec2 pixel) {
    vec2 p = rigDistant(projectView(pixel));
    if (!rigChanged() && p.y < -0.005) { return vec4(0.0,0.0,0.0,36.0); }
    vec3 col = night(p,pixel/resolution);
    float dist = 450.0;
    float ph = phaseAngle();
    vec3 skyFog = vec3(0.231,0.316,0.436);
    vec3 eye = vec3(0.0);
    vec2 dir = vec2(0.0,1.0);
    float grade = p.y;
    float horizontal = 1.0;
    int atlasWidth = int(resolution.x);
    ivec2 columns = ivec2(int(pixel.x));
    float blend = 0.0;
    bool wrap = false;
    float spacing = 1.0;
    if (rigChanged()) {
        eye = rigEye();
        vec3 ray = normalize(rigRay(projectView(pixel)));
        horizontal = length(ray.xz);
        if (horizontal<0.00001) { return vec4(col,dist); }
        dir = ray.xz/horizontal;
        grade = ray.y/horizontal;
        if (eye.y<=0.0 && grade<0.0) { return vec4(col,dist); }
        vec4 frame = rangeFrame();
        float across = dot(dir,vec2(frame.y,-frame.x));
        float along = dot(dir,frame.xy);
        float tangent = across/max(0.00001,along);
        if (frame.w>1.000001) {
            tangent = tan(atan(across,along)/frame.w);
            wrap = frame.w*atan(frame.z)>3.14158;
        }
        float column = (0.5+0.5*tangent/frame.z)*resolution.x-0.5;
        columns = ridgeColumns(ivec2(int(floor(column)))+ivec2(0,1),atlasWidth,wrap);
        blend = fract(column);
        spacing = frame.w*2.0*frame.z/((1.0+tangent*tangent)*resolution.x);
        p.y = grade/rangeScale(dir);
    }
    int hit = ridgeHit(columns,blend,p.y);
    if (hit>=0) {
        int low = max(0,hit-1);
        vec4 lo = ridgePoint(columns,blend,low);
        vec4 hi = ridgePoint(columns,blend,hit);
        float t = clamp((p.y-lo.x)/max(0.000001,hi.x-lo.x),0.0,1.0);
        vec4 contact = mix(lo,hi,t);
        float z = (float(low)+t)/191.0;
        float x = contact.y;
        ivec2 left = ridgeColumns(columns-ivec2(1),atlasWidth,wrap);
        ivec2 right = ridgeColumns(columns+ivec2(1),atlasWidth,wrap);
        vec2 a = mix(ridgePoint(left,blend,low).xy,ridgePoint(left,blend,hit).xy,t);
        vec2 b = mix(ridgePoint(right,blend,low).xy,ridgePoint(right,blend,hit).xy,t);
        float flank = 0.0;
        float surfaceSlope = 0.0;
        float radialSlope = 0.0;
        if (rigChanged()) {
            vec2 path = rangeSlice(eye.xz,dir,z);
            float height = eye.y+grade*path.x;
            if (height<0.0 || path.y<27.99 || path.y>160.01) { return vec4(col,dist); }
            vec2 bearing = (eye.xz+dir*path.x)/path.y;
            float scale = rangeScale(bearing);
            p = vec2(bearing.x/scale,height/(path.y*scale));
            z = clamp((path.y-28.0)/132.0,0.0,1.0);
            dist = path.x/horizontal;
            flank = 1.0-smoothstep(0.34,0.65,bearing.y);
            surfaceSlope = rangeScale(dir)*(b.x-a.x)/max(0.00001,2.0*spacing);
            radialSlope = 191.0*rangeScale(dir)*(hi.x-lo.x);
            x += 0.53*max(0.0,0.65-bearing.y);
        }
        float depth = 0.97+0.68*z-0.065*approach;
        float dx = depth*(b.x-a.x)/max(0.0001,b.y-a.y);
        float dz = 191.0*depth*(hi.x-lo.x)+0.68*p.y-0.68*p.x*dx;
        vec3 faceN = normalize(vec3(-dx,1.0,-dz));
        if (flank>0.0) {
            vec2 gradient = surfaceSlope*vec2(dir.y,-dir.x)+depth*radialSlope*dir;
            vec3 outside = normalize(vec3(-gradient.x,1.0,-gradient.y));
            faceN = normalize(mix(faceN,outside,flank));
        }
        float mist = field(p*vec2(0.6,3.0)+vec2(0.05*cos(ph),0.06*sin(ph))).r;
        float aspect = dot(faceN,vec3(0.77,0.61,-0.18));
        float moonFace = smoothstep(-0.32,0.91,aspect);
        vec2 q = vec2(x-0.28*z,p.y*depth+0.57*z);
        float flutes = field(q*vec2(2.35,0.85)+vec2(0.42,0.19)).r;
        vec3 flakes = field(q*vec2(7.4,2.8)+vec2(0.41,0.63)).rgb;
        float couloir = 1.0-abs(2.0*field(q*vec2(4.2,2.21)+vec2(0.13,0.77)).r-1.0);
        float crag = field(q*vec2(16.0,8.2)+vec2(0.29,0.11)).r;
        float snowBias = faceN.y+0.39*couloir+0.24*flutes+0.29*flakes.r+0.18*contact.z+0.17*crag;
        float mantle = smoothstep(1.20,1.42,snowBias);
        vec3 rock = mix(vec3(0.006,0.015,0.036),vec3(0.091,0.129,0.18),moonFace)*(0.55+0.89*crag);
        vec3 powder = mix(vec3(0.081,0.133,0.219),vec3(0.62,0.78,0.92),moonFace);
        vec3 face = mix(rock,powder,mantle*(0.64+0.33*flakes.r));
        float timber = (1.0-smoothstep(0.06,0.16,p.y))*smoothstep(0.24,0.61,contact.z+0.43*contact.w);
        face = mix(face,vec3(0.009,0.024,0.042),timber*0.81);
        float vapor = exp(-p.y*15.0)*(0.21+0.92*mist);
        float stratiform = field(vec2(0.69*x,6.36*p.y)+vec2(0.032*cos(ph),0.031*sin(ph))).r;
        float haze = 0.37*z*z+0.32*vapor+0.83*exp(-34.0*abs(p.y-0.113+0.15*(mist-0.5)))*smoothstep(0.13,0.47,z);
        face = mix(face,skyFog,min(0.88,haze*(0.66+0.71*stratiform)));
        if (!rigChanged()) { dist = 28.0+132.0*z; }
        col = face;
    }

    // As the valley floor emerges from mist the treeline breaks into
    // distinct overlapping spruce crowns held in the same world coordinates.
    if (rigChanged()) { p = shoreView(eye,dir,grade,40.0); }
    if (p.y<0.21 && (!rigChanged() || p.y>=0.0)) {
        for (int grove = 0; grove<4; grove++) {
            float k = float(grove);
            float pitch = 0.0062+0.0029*k;
            vec2 shorePos = p;
            if (rigChanged()) {
                shorePos = shoreView(eye,dir,grade,40.0-2.0*k);
                if (shorePos.y<0.0) { continue; }
            }
            float x = shorePos.x+(0.222+0.029*k)*(travel-0.5);
            float u = x/pitch+19.77*k;
            float salt = hashCell(ivec2(vec2(317.0+floor(u),223.0+k)));
            float section = (floor(u)+0.5-19.77*k)*pitch;
            float rise = smoothstep(0.205,0.767,abs(section));
            float thicket = field(vec2(0.44*section+0.31*k,0.24+0.23*k)).r;
            float y = 0.004+(0.091-0.029*k)*rise+0.063*(thicket-0.47);
            float height = (0.014+0.035*salt)*(0.09+0.91*rise);
            float t = (shorePos.y-y)/height;
            if (t>=1.0 || t< -1.8) { continue; }
            float bough = fract(t*6.0+abs(fract(u)-0.5)*1.4+salt);
            float width = (0.37+0.31*bough)*clamp(1.0-t,0.0,1.0);
            float pine = smoothstep(-0.1,0.11,width-abs(fract(u)-0.5));
            vec3 needle = vec3(0.011,0.024,0.043)*(0.5+salt)+vec3(0.067,0.085,0.119)*bough*max(0.0,t);
            float cover = pine*rise*smoothstep(-1.8,-0.36,t)*smoothstep(0.0,0.084,shorePos.y+0.042);
            col = mix(col,needle,cover*(0.52+0.13*k));
        }
    }
    // Amber beacons mark another settlement against the far waterline.
    if (rigChanged()) { p = shoreView(eye,dir,grade,38.0); }
    if (p.y < 0.044 && (!rigChanged() || p.y>=0.0)) {
        float x = p.x+0.26*(travel-0.5);
        vec2 cell = vec2(floor(x*213.0),17.0);
        float randomLight = hashCell(ivec2(cell));
        float shore = field(vec2(x*0.50,0.61)).r;
        float level = 0.004+0.016*shore*shore+0.006*randomLight;
        float lights = smoothstep(0.31,0.58,shore)*smoothstep(0.42,0.91,randomLight);
        float radius = length(vec2((fract(x*213.0)-0.5)/213.0,p.y-level));
        col += vec3(2.1,0.67,0.15)*lights*exp(-870.0*radius);
    }
    return vec4(col,dist);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
