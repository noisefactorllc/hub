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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
uniform sampler2D sceneTex;
uniform sampler2D veilTex;
uniform sampler2D sunTex;
uniform float alpha;
uniform sampler2D inputTex;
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

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. A first touch must not change the sky.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

const bool nmExtendedColor = false;

// Linear Display P3 to linear sRGB (D65).
vec3 nmP3Linear(vec3 c) {
    return vec3(dot(c.rg, vec2(1.22493995, -0.224940095)),
                dot(c.rg, vec2(-0.042056822, 1.04205693)),
                dot(c, vec3(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
vec3 nmP3ToWorking(vec3 c) {
    vec3 m = abs(c);
    vec3 decoded = sign(c) * mix(pow((m + vec3(0.055)) / 1.055, vec3(2.4)), m / 12.92, lessThanEqual(m, vec3(0.04045)));
    vec3 rgb = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * mix(1.055 * pow(m, vec3(1.0 / 2.4)) - vec3(0.055), m * 12.92, lessThanEqual(m, vec3(0.0031308)));
}

// Project world positions onto the sun's orthographic depth grid. Compare
// depth before filtering so light leaks do not follow hard silhouettes.
float visibility(vec3 p, vec2 solar, float originX) {
    vec2 plane = p.xy-p.z*solar-vec2(originX,0.0);
    vec2 pos = plane*8.0+vec2(255.5,127.5);
    ivec2 i = clamp(ivec2(floor(pos)),ivec2(0),ivec2(510,254));
    vec2 f = fract(pos);
    vec4 z = vec4(texelFetch(sunTex,i,0).x,texelFetch(sunTex,i+ivec2(1,0),0).x,
                  texelFetch(sunTex,i+ivec2(0,1),0).x,texelFetch(sunTex,i+ivec2(1,1),0).x);
    vec4 occluded = smoothstep(vec4(0.13),vec4(0.54),z-vec4(p.z));
    float shade = mix(mix(occluded.x,occluded.y,f.x),mix(occluded.z,occluded.w,f.x),f.y);
    return 1.0-shade*(1.0-smoothstep(14.0,15.8,max(abs(plane.x)*0.5,abs(plane.y))));
}

// Follow the silhouette along its tangent. Work in compressed luminance so
// even a narrow sliver of sun cannot wash out the dark side of a stone edge.
vec4 sampleScene(ivec2 p, ivec2 hi) {
    return texelFetch(sceneTex,clamp(p,ivec2(0),hi),0);
}

float luminance(vec4 c) {
    float l = dot(c.rgb,vec3(0.27,0.62,0.11));
    return l/(0.25+l);
}

vec4 reconstruct(vec2 uv) {
    ivec2 dims = ivec2(textureSize(sceneTex,0));
    ivec2 hi = dims-ivec2(1);
    vec2 pos = uv*vec2(dims);
    ivec2 p = ivec2(floor(pos));
    vec4 c = sampleScene(p,hi);
    vec4 l = sampleScene(p-ivec2(1,0),hi);
    vec4 r = sampleScene(p+ivec2(1,0),hi);
    vec4 t = sampleScene(p+ivec2(0,1),hi);
    vec4 b = sampleScene(p-ivec2(0,1),hi);
    vec2 grad = vec2(luminance(r)-luminance(l),luminance(t)-luminance(b));
    float g2 = dot(grad,grad);
    vec2 normal = grad*(1.0/sqrt(0.00001+g2));
    float depth = max(abs(r.a-l.a),abs(t.a-b.a))/max(0.01,c.a);
    float edge = max(smoothstep(0.014,0.22,g2),smoothstep(0.03,0.23,depth));
    // A compact elliptical footprint covers diagonal steps without softening
    // the grain of the salt. Keep depth discrete for particle occlusion.
    vec2 center = fract(pos)-vec2(0.5);
    vec3 color = vec3(0.0);
    float total = 0.0;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 offset = vec2(float(i),float(j))-center;
            float across = dot(offset,normal);
            float d2 = dot(offset,offset);
            float falloff = mix(5.8*d2,1.26*d2+1.67*across*across,edge);
            vec4 tap = sampleScene(p+ivec2(i,j),hi);
            float w = exp(-falloff)*(1.0-smoothstep(1.1,2.25,d2));
            w /= 1.0+0.22*max(tap.g,tap.r);
            color += w*tap.rgb;
            total += w;
        }
    }
    return vec4(color/total,c.a);
}

vec3 lensLight(vec2 uv) {
    ivec2 dims = ivec2(textureSize(veilTex,0));
    vec2 pos = uv*vec2(dims)-vec2(0.5);
    ivec2 base = ivec2(floor(pos));
    vec2 f = fract(pos);
    vec3 light = vec3(0.0);
    for (int j = 0; j <= 1; j++) {
        for (int i = 0; i <= 1; i++) {
            vec2 weights = vec2(1.0)-abs(f-vec2(float(i),float(j)));
            ivec2 tap = clamp(base+ivec2(i,j),ivec2(0),dims-ivec2(1));
            light += weights.x*weights.y*texelFetch(veilTex,tap,0).rgb;
        }
    }
    return light;
}

// Integer avalanche keeps the same masonry and rock field on both backends.
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Back-to-front ash billboards on fixed world planes. Advect by a whole
// hash period each cycle so the wind can blow continuously across the seam.
vec3 motes(vec3 color, vec3 worldEye, vec3 worldRay, vec2 axis, float dist, float phase, float pixelSize, bool moved, float turn, vec3 normal) {
    vec3 result = color;
    vec2 right = vec2(axis.y,-axis.x);
    vec3 ray = vec3(dot(worldRay.xz,right),worldRay.y,dot(worldRay.xz,axis));
    vec3 eye = vec3(dot(worldEye.xz,right),worldEye.y,dot(worldEye.xz,axis));
    if (particles <= 0.0 || ray.z < 0.001 || (turn >= 1.0 && ray.z < 0.055)) { return result; }
    vec2 solar = vec2(0.201,0.113+0.30*sunHeight);
    float originX = floor(worldEye.x*8.0)*0.125;
    float focalDepth = 0.85+27.0*focus*focus;
    float cycle = phase*0.15915494309;
    for (int i = 0; i < 24; i++) {
        float k = float(i);
        float z = 25.0-1.9*min(k,9.0)-0.89*max(k-9.0,0.0)+0.21*sin(k*7.37);
        float depth = z-eye.z;
        float originalDepth = depth;
        if (moved) {
            // Continue the same planes on either side of the original basin.
            depth -= 30.0*floor((depth-0.23)/30.0);
            z = eye.z+depth;
        }
        float t = depth/ray.z;
        if (depth < 0.23) { break; }
        if (t >= dist) { continue; }
        vec2 p = eye.xy+t*ray.xy;
        if (p.y < 0.0) { continue; }
        if (turn >= 1.0 && p.y > 15.0) { continue; }
        float pitch = 0.39+0.095*cos(3.71*k);
        float wave = 0.41*p.x+0.26*z-phase;
        float curl = sin(wave)+0.33*sin(2.1*p.y+1.7*wave+1.7*phase);
        float stream = p.y-2.5-1.25*sin(wave)-0.52*sin(0.72*p.x+phase+0.3*z);
        // Bound the density across the disc before testing its centre.
        float nearStream = max(0.0,abs(stream)-0.16);
        float swarm = exp(-nearStream*nearStream*0.85);
        float drift = 32.0*cycle+2.8*wind+0.56*sin(phase+k);
        vec2 flow = vec2(0.52,1.1);
        vec2 offset = vec2(drift,0.34*sin(phase*2.0+k));
        vec2 grid = p/pitch-offset-flow*curl;
        vec2 cell = floor(grid);
        vec2 id = vec2(cell.x-32.0*floor(cell.x/32.0),cell.y+137.0*k);
        float seed = hashCell(ivec2(id));
        float coverage = particles*(0.064+0.88*swarm);
        if (seed > coverage+0.02) { continue; }
        float a = hashCell(ivec2(id+vec2(31.0,17.0)));
        float b = hashCell(ivec2(id+vec2(72.0,91.0)));
        float c = hashCell(ivec2(id+vec2(53.0,45.0)));
        float flutter = phase*3.0+6.2831853*a+k;
        vec2 center = vec2(0.5)+0.39*(vec2(a,b)-vec2(0.5))+0.041*vec2(sin(flutter),cos(flutter));
        // Apply the curl to the centre only. Invert the displacement along
        // its fixed direction, then measure distance on the billboard plane.
        vec2 local = fract(grid)-center;
        if (dot(local,local) > 0.15) { continue; }
        vec2 anchor = (cell+center+offset)*pitch;
        vec2 shift = pitch*flow;
        float rate = 0.41*shift.x;
        vec2 slopes = vec2(rate,2.1*shift.y+1.7*rate);
        float bend = curl;
        for (int j = 0; j < 2; j++) {
            vec2 at = anchor+shift*bend;
            float u = 0.41*at.x+0.26*z-phase;
            float v = 2.1*at.y+1.7*u+1.7*phase;
            float slope = slopes.x*cos(u)+0.33*slopes.y*cos(v);
            bend += (sin(u)+0.33*sin(v)-bend)/(1.0-slope);
        }
        vec2 mote = anchor+shift*bend;
        vec2 delta = p-mote;
        // Conserve light through defocus. Keep the whole soft rim inside
        // the cell even where the wind compresses neighbouring centres.
        float size = 0.95*pitch*(0.013+0.020*c+0.044*pow(c,12.0));
        float blur = min(0.17*pitch,0.083*aperture*abs(1.0-depth/focalDepth));
        float aa = max(0.0001,pixelSize*depth*0.71);
        vec2 clearance = (vec2(0.5)-abs(center-vec2(0.5)))/(vec2(1.0)+0.95*shift);
        float limit = min(0.195,0.8*min(clearance.x,clearance.y))*pitch;
        float radius = min(limit,sqrt(size*size+blur*blur+aa*aa));
        float r = length(delta)/radius;
        if (moved) {
            // Project onto the film plane at the depth of the mote. The
            // optical axis stays fixed across an oblique wide-angle shot.
            vec3 offset3 = vec3(right.x*delta.x,delta.y,right.y*delta.x);
            vec3 filmOffset = offset3-worldRay*(dot(offset3,normal)/max(0.0001,dot(worldRay,normal)));
            r = mix(r,length(filmOffset)/radius,turn);
        }
        if (r >= 1.25) { continue; }
        float heading = 0.41*mote.x+0.26*z-phase;
        float band = mote.y-2.5-1.25*sin(heading)-0.52*sin(0.72*mote.x+phase+0.3*z);
        coverage = particles*(0.064+0.88*exp(-band*band*0.85));
        // Out-of-focus embers develop the bright rim of an aperture disc.
        float defocus = smoothstep(0.4,2.7,blur/max(0.0001,size+aa));
        float rim = exp(-46.0*(r-0.80)*(r-0.80));
        float profile = mix(1.0-smoothstep(0.52,1.24,r),(0.72+0.38*rim)*(1.0-smoothstep(0.84,1.02,r)),defocus);
        float layerAlpha = profile*size*size/(radius*radius);
        if (moved) {
            float farFade = 1.0-smoothstep(23.0,30.0,depth);
            float air = (1.0-smoothstep(7.0,14.0,mote.y))*smoothstep(0.055,0.34,ray.z);
            layerAlpha *= mix(step(0.23,originalDepth),farFade*air,turn);
        }
        layerAlpha *= smoothstep(0.23,0.95,depth)*smoothstep(0.0,0.35,dist-t);
        layerAlpha *= smoothstep(-0.02,0.02,coverage-seed)*smoothstep(0.12,0.7,mote.y);
        float ember = smoothstep(0.53,0.71,hashCell(ivec2(id+vec2(11.0,61.0))));
        float flash = 0.27+pow(abs(sin(flutter+heading)),8.0);
        // Backlit flakes brighten as they leave the shadow of a monument.
        vec2 centerXZ = right*mote.x+axis*z;
        float sun = visibility(vec3(centerXZ.x,mote.y,centerXZ.y),solar,originX);
        vec2 toSun = (mote-eye.xy)/depth-solar;
        float scatter = 1.0/(1.0+8.0*dot(toSun,toSun));
        if (moved) {
            vec3 direction = normalize(vec3(centerXZ.x,mote.y,centerXZ.y)-worldEye);
            scatter = mix(scatter,1.0/(1.0+16.0*max(0.0,1.0-dot(direction,normalize(vec3(solar,1.0))))),turn);
        }
        vec3 light = vec3(0.008,0.004,0.006)+ember*flash*vec3(16.0,3.2,0.34)*(0.19+sun*(0.81+1.1*scatter));
        result = mix(result,light,min(0.94,layerAlpha));
    }
    return result;
}

vec4 draw(vec2 pixel) {
    float phase = 6.28318530718*fract(time);
    float aspect = resolution.x/resolution.y;
    float scale = max(1.0,1.37/aspect);
    vec2 uv = (pixel-0.5*resolution)*scale/resolution.y;
    vec3 eye = vec3((travel-0.5)*72.0,1.9+3.9*altitude,(approach-0.5)*10.0);
    vec3 ray = normalize(vec3(uv.x-0.002*eye.x+0.09*sin(phase),uv.y+0.144,1.13));
    bool moved = rigChanged();
    float turn = rigBlend();
    vec3 normal = rigDirection(vec3(0.0,0.0,1.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    if (moved) {
        vec2 film = uv*rigFov();
        ray = normalize(vec3(film.x-0.002*eye.x+0.09*sin(phase),film.y+0.144,1.13));
        ray = rigDirection(ray,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
        eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),6.0);
    }

    // Refract the distant image through thin layers of hot air near the ground.
    // Use a closed orbit for advection so the distortion loops with the camera.
    vec2 screen = pixel/resolution;
    float band = ray.y+0.055;
    vec2 air = vec2(uv.x+0.023*eye.x,band)+vec2(0.06*sin(phase),0.012*cos(phase));
    float heat = (0.00038+0.0014*upheaval)*exp(-70.0*band*band)/scale;
    float ripple = sin(61.0*air.x+273.0*air.y+3.0*phase+2.1*sin(39.0*air.x-4.0*phase));
    vec2 bend = vec2(0.31*cos(51.0*air.x+166.0*air.y-phase),ripple+0.47*sin(113.0*air.x-427.0*air.y-5.0*phase));
    vec4 surface = reconstruct(screen+heat*bend/vec2(aspect,1.0));
    // Blend the two world-aligned sets only at a grazing angle. This
    // keeps the ash stationary in the world as the camera turns.
    vec3 direct = surface.rgb;
    float side = 0.0;
    float px = scale/resolution.y;
    if (moved) {
        side = turn*smoothstep(0.59,0.81,abs(ray.x)/max(length(ray.xz),0.0001));
        px *= rigFov();
    }
    for (int plane = 0; plane < 2; plane++) {
        vec2 axis = vec2(0.0,sign(ray.z));
        if (side >= 1.0 || plane == 1) { axis = vec2(sign(ray.x),0.0); }
        vec3 layer = motes(surface.rgb,eye,ray,axis,surface.a,phase,px,moved,turn,normal);
        if (plane == 0) { direct = layer; }
        else { direct = mix(direct,layer,side); }
        if (side <= 0.0 || side >= 1.0) { break; }
    }
    vec3 spill = lensLight(screen);
    // The lens veil estimates the brightness around each flake or glint.
    // Give isolated lights more exposure than a wide patch of sunlit dust.
    vec3 weights = vec3(0.27,0.62,0.11);
    float source = dot(direct,weights);
    float surround = dot(spill,weights);
    float isolation = source/(source+0.18+7.0*surround);
    float glint = isolation*smoothstep(0.26,1.55,source);
    float veil = 0.22+0.92*smoothstep(0.0,0.62,source);
    vec3 col = direct*(0.84+1.15*glint)+spill*veil;
    float lum = dot(col,weights);
    col = mix(col,lum*vec3(0.74,0.91,1.0),ash);
    col = max(vec3(0.0),col-vec3(0.017,0.005,0.0025));
    // Compress the solar disc as a whole to keep the cloud bands visible.
    vec3 light = col*vec3(1.02,0.842,0.57)/(1.0+0.058*lum);

    // Retain amber in the dust and ease the hottest light toward ivory.
    float peak = max(light.r,max(light.g,light.b));
    float y = dot(light,weights);
    float highlight = smoothstep(1.7,8.0,y);
    vec3 x = mix(light,vec3(y),0.071*highlight);
    vec3 film = x*(x+vec3(0.092))/(x*(x+vec3(0.52))+vec3(0.38));
    vec3 chroma = light*((peak+0.092)/(peak*(peak+0.52)+0.38));
    vec3 black = vec3(0.009,0.013,0.026);
    vec3 display = mix(black,vec3(1.0),sqrt(mix(film,chroma,0.085*(1.0-highlight))));
    float seed = hashCell(ivec2(floor(pixel)));
    float grain = 0.5*sin(6.28318530718*seed+phase*23.0);
    if (nmExtendedColor) { return vec4(nmP3ToWorking(display+vec3(grain*0.013)),1.0); }
    return vec4(clamp(display+vec3(grain*0.013),vec3(0.0),vec3(1.0)),1.0);
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() { fragColor = nmCompositeAlpha(draw(gl_FragCoord.xy)); }
