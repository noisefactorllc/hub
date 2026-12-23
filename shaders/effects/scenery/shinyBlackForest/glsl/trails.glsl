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
uniform float bloom;
uniform float fracture;
uniform float fissure;
uniform float power;
uniform float current;
uniform float spores;
uniform float focus;
uniform float hue;
uniform float gloss;
uniform float halo;
uniform float trailIntensity;
uniform sampler2D reefTex;
uniform sampler2D orbitTex;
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

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

vec3 spectrum(float t) {
    float a = 6.2831853*(t+hue-0.5);
    float blue = 0.5+0.5*cos(a);
    float rose = pow(max(0.0,sin(a)),5.0);
    return mix(vec3(0.32,0.018,1.0),vec3(0.005,0.83,1.0),blue*blue)+rose*vec3(0.93,0.008,0.07);
}

float rigBlend() {
    // Ease from the authored projection to the panoramic one as the
    // camera departs the rail. Keep the first touch continuous.
    float tilt = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float shift = 0.2*length(viewMatrix[3].xyz-vec3(0.0,0.0,-5.0));
    return smoothstep(0.0,0.12,max(max(tilt,roll),max(shift,abs(rigFov()-1.0))));
}

float sideWeight(vec3 ray) {
    float side = abs(ray.x)/max(0.0001,length(ray.xz));
    return rigBlend()*smoothstep(0.61,0.79,side);
}

vec3 meridian(vec3 v, vec2 axis) {
    return vec3(dot(v.xz,vec2(axis.y,-axis.x)),v.y,dot(v.xz,axis));
}

vec3 camera(float phase) {
    vec3 eye = vec3(44.0*(travel-0.5),2.1+4.8*altitude,8.0*(approach-0.5));
    if (rigChanged()) { eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0); }
    return eye;
}

vec3 sight(vec2 uv, float phase) {
    if (rigChanged()) {
        vec2 film = uv*rigFov();
        vec3 local = normalize(vec3(film.x+0.105*sin(phase),film.y+0.062-0.11*altitude,1.08));
        return rigDirection(local,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
    }
    return normalize(vec3(uv.x+0.105*sin(phase),uv.y+0.062-0.11*altitude,1.08));
}

float streamPeriod(float k) {
    return 64.0*(0.29+0.08*sin(k*4.7));
}

float advance(float phase) {
    return 176.0*fract(3.0*phase/6.28318530718);
}

// Undo the filament rotation. The radius times the angular derivative
// bounds the extra search width caused by shear around a tight bend.
vec3 bandSpace(vec2 p, float k, float period, float phase) {
    float offsetX = 9.3*k+2.0*sin(phase+1.8*k)+2.5*current;
    float offsetY = 4.2+1.9*sin(k*2.7+phase);
    vec2 eddy = vec2(period*(fract((p.x-offsetX)/period+0.5)-0.5),p.y-offsetY);
    float r = min(1.0,length(eddy)/(0.46*period));
    float twist = 1.0-smoothstep(0.0,1.0,r);
    float turn = (2.8+2.1*current+1.1*sin(phase+2.0*k))*cos(3.14*k);
    float shear = 12.0*r*r*(1.0-r)*twist;
    float stretch = 1.0+abs(turn)*(shear+0.05);
    return vec3(p+spin(eddy,turn*twist*twist)-eddy,stretch);
}

float bandHeight(float u, float k, float phase) {
    return 4.1+1.8*sin(u)+0.76*sin(2.0*u+0.9*k+phase)+1.35*cos(2.9*k);
}

// Follow the wake backwards along the same strand, then measure
// the closest segment in the world plane before depth compositing.
vec3 worldTrail(vec2 p, int i, float k, float pitch, float phase, float blur, float aa) {
    float period = streamPeriod(k);
    vec3 band = bandSpace(p,k,period,phase);
    vec2 q = band.xy;
    float u = 6.28318530718*(q.x-1.7*current)/period-phase+2.4*k;
    if (abs(q.y-bandHeight(u,k,phase)) > 1.38) { return vec3(0.0); }
    float strength = trailIntensity*0.01;
    vec3 light = vec3(0.0);
    float reach = 0.15+max(0.33,2.0*aa)*band.z;
    float grid = q.x/pitch-advance(phase);
    int first = int(floor(grid-reach));
    int last = int(floor(grid+reach+3.9*strength));
    for (int column = first; column <= last; column++) {
        int tile = int(floor(float(column)/176.0));
        int slot = column-176*tile;
        vec2 point = p-vec2(float(tile)*period,0.0);
        for (int lane = 0; lane < 8; lane++) {
            int strand = i*8+lane;
            ivec2 addr = ivec2(slot,strand*4);
            vec4 head = texelFetch(orbitTex,addr,0);
            float visibility = head.z;
            if (visibility < 0.001) { continue; }
            vec2 d0 = (head.xy-point)/pitch;
            float best = 0.018+4.0*aa*aa;
            float life = 1.0;
            for (int j = 0; j < 3; j++) {
                vec4 pair = texelFetch(orbitTex,addr+ivec2(0,j+1),0);
                for (int m = 0; m < 2; m++) {
                    vec2 d1 = (mix(pair.xy,pair.zw,float(m))-point)/pitch;
                    vec2 segment = d1-d0;
                    float f = clamp(-dot(d0,segment)/max(0.0000001,dot(segment,segment)),0.0,1.0);
                    vec2 delta = d0+f*segment;
                    float rr = dot(delta,delta);
                    if (rr < best) {
                        best = rr;
                        life = (float(2*j+m)+f)/6.0;
                    }
                    d0 = d1;
                }
            }
            if (life >= 1.0) { continue; }
            vec2 id = vec2(float(slot),float(strand));
            float b = hashCell(ivec2(id+vec2(61.0,11.0)));
            float fade = 1.0-life;
            float c = hashCell(ivec2(id+vec2(19.0,83.0)));
            float size = 0.023+0.028*c+0.050*pow(c,9.0);
            float width2 = (0.24*size*size+0.29*blur*blur)*(0.24+0.76*fade)+aa*aa;
            float line = exp(-1.4*best/width2);
            // A line spreads its light across one dimension as its footprint widens.
            float energy = sqrt(0.24*size*size*(0.24+0.76*fade)/width2);
            vec3 pigment = spectrum(head.w+0.18*(b-0.5));
            light = max(light,pigment*(3.36*strength*visibility*energy*line*fade*fade));
        }
    }
    return light;
}

vec3 streamLight(vec3 eye, vec3 ray, float dist, float phase, float px) {
    vec3 light = vec3(0.0);
    float focal = 0.72+23.0*focus*focus;
    if (ray.z <= 0.001) { return light; }
    if (trailIntensity <= 0.0 || spores <= 0.0) { return light; }
    // The pixel cone expands along the sheet as the view turns oblique.
    float footprint = mix(1.0,1.0/max(0.36,ray.z*ray.z),rigBlend());
    for (int i = 0; i < 5; i++) {
        float k = float(i);
        if (i > 0) { k = 2.0*k-1.0; }
        float z = 6.0-1.73*(k-3.0)+0.77*max(3.0-k,0.0)*max(3.0-k,0.0);
        float depth = z-eye.z;
        if (rigChanged()) {
            // Continue each stream in depth as the eye passes its plane.
            float next = depth-24.0*floor((depth-0.22)/24.0);
            if (depth < 0.22 || depth > 24.22) { depth = next; }
        }
        float t = depth/ray.z;
        if (depth < 0.22 || t >= dist) { continue; }
        vec2 p = eye.xy+t*ray.xy;
        float fade = smoothstep(0.22,0.95,depth)*smoothstep(0.0,0.44,dist-t);
        if (rigChanged()) {
            float visible = 1.0-smoothstep(19.8,24.22,depth);
            // Fade in wrapped sheets and ease the far falloff on the original sheet.
            if (z-eye.z < 0.22) { visible *= rigBlend(); }
            else { visible = mix(1.0,visible,rigBlend()); }
            fade *= visible;
        }
        fade *= smoothstep(0.0,0.68,p.y)*(1.0-smoothstep(10.0,17.0,p.y));
        if (fade < 0.001) { continue; }
        float pitch = streamPeriod(k)/176.0;
        float blur = min(0.084,0.063*abs(1.0-depth/focal));
        float aa = 0.84*px*depth/(1.08*pitch)*footprint;
        light += fade*worldTrail(p,i,k,pitch,phase,blur,aa);
    }
    return light;
}

// Trace the luminous paths separately. The reef depth clips each layer
// in the current view. Store that depth for edge-aware reconstruction.
vec4 draw(vec2 uv) {
    float phase = 6.28318530718*fract(time);
    float aspect = resolution.x/resolution.y;
    float framing = max(1.0,1.28/aspect);
    float px = framing*abs(dFdy(uv.y));
    vec3 eye = camera(phase);
    vec3 ray = sight((uv-0.5)*vec2(aspect,1.0)*framing,phase);
    // Use integer centers so UV rounding cannot switch the depth tap at a texel boundary.
    ivec2 full = textureSize(reefTex,0);
    ivec2 extent = max(ivec2(1),full/4);
    ivec2 center = 2*ivec2(gl_FragCoord.xy)+ivec2(1);
    float dist = texelFetch(reefTex,(center*full)/(2*extent),0).a;
    vec3 light = vec3(0.0);
    float sideMix = sideWeight(ray);
    for (int panel = 0; panel < 2; panel++) {
        vec2 axis = vec2(0.0,1.0);
        if (ray.z < 0.0) { axis.y = -1.0; }
        if (sideMix >= 1.0 || panel == 1) { axis = vec2(sign(ray.x),0.0); }
        vec3 localRay = meridian(ray,axis);
        vec3 localEye = meridian(eye,axis);
        vec3 band = streamLight(localEye,localRay,dist,phase,px*rigFov());
        if (panel == 0) { light = band; }
        else { light = mix(light,band,sideMix); }
        if (sideMix <= 0.0 || sideMix >= 1.0) { break; }
    }
    return vec4(light,dist);
}

void main() { fragColor = draw(v_texCoord); }
