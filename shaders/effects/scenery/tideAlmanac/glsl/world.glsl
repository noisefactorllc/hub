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
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
uniform sampler2D solarTex;
uniform sampler2D landTex;
uniform sampler2D roofTex;
uniform sampler2D ridgeTex;
uniform sampler2D vaporTex;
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

vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float phaseAngle() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float polar(float a) { return 2.0*step(0.0,a)-1.0; }
vec3 sun() { return normalize(vec3(0.739,0.367,1.0)); }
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
// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
vec2 siteAt(vec2 p) {
    float row = floor(p.y*1.15470054+0.5);
    float shift = fract(0.5*row);
    vec2 site = vec2(floor(p.x-shift+0.5)+shift,row);
    vec2 q = p-vec2(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
vec2 centre(vec2 site) { return vec2(site.x,site.y*0.8660254); }
vec4 basalt(vec2 site) {
    ivec2 key = ivec2(floor(site)+vec2(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4(-97.0); }
    return texelFetch(poseTex,key,0);
}
vec3 sides(vec2 p) {
    return vec3(p.x,0.5*p.x+0.8660254*p.y,-0.5*p.x+0.8660254*p.y);
}
float hexagon(vec2 q) { return max(abs(q.x),0.5*abs(q.x)+0.8660254*abs(q.y)); }
vec3 planeNormal(int i) {
    if (i==0) { return vec3(1.0,0.0,0.0); }
    if (i==1) { return vec3(0.5,0.0,0.8660254); }
    return vec3(-0.5,0.0,0.8660254);
}
vec4 columns(vec3 eye,vec3 ray,float start,float limit) {
    float extension = smoothstep(0.0,0.071,almanacView());
    bool extended = extension>0.0;
    vec2 site = siteAt(eye.xz+ray.xz*start);
    vec3 speed = sides(ray.xz);
    vec3 outward = 2.0*step(vec3(0.0),speed)-vec3(1.0);
    vec3 inverse = outward/max(vec3(0.0000001),abs(speed));
    float z = start;
    for (int i = 0; i<144; i++) {
        if (z>=limit) { break; }
        if (site.x< -36.0 || site.x>35.51 || site.y< -40.0 || site.y>39.0) { break; }
        if (!extended && (site.x< -28.0 || site.x>27.51 || site.y< -4.0 || site.y>31.0)) { break; }
        if ((extended || ray.z>0.0) && i%4==0) {
            vec4 reach = texelFetch(boundsTex,ivec2(0,int(site.y)+40),0);
            vec2 bounds = reach.xy;
            if (ray.z<0.0) { bounds = reach.zw; }
            if (ray.x>=0.0 && site.x>bounds.x+0.5) { break; }
            if (ray.y>=0.0 && eye.y+z*ray.y>bounds.y) { break; }
        }
        vec2 rel = eye.xz-centre(site);
        vec3 q = sides(rel);
        vec3 exitAt = (outward*0.5-q)*inverse;
        float end = min(exitAt.x,min(exitAt.y,exitAt.z));
        vec4 b = basalt(site);
        if (extension<1.0 && (site.x< -28.0 || site.y>31.0 || site.y< -4.0 || (site.x<=-3.0 && site.y<=0.0))) {
            b.x = mix(-2.71,b.x,extension);
        }
        if (b.x> -1.71 && eye.y+min(z*ray.y,end*ray.y)<b.x+0.071) {
            vec3 nearFace = (-outward*b.y-q)*inverse;
            float entry = max(nearFace.x,max(nearFace.y,nearFace.z));
            vec3 farFace = (outward*b.y-q)*inverse;
            float leave = min(limit,min(farFace.x,min(farFace.y,farFace.z)));
            float h = eye.y-b.x-dot(rel,b.zw);
            float v = ray.y-dot(ray.xz,b.zw);
            float top = -h*polar(v)/max(0.0000001,abs(v));
            if (v>0.0) { leave = min(leave,top); }
            if (extended && abs(v)<0.0000001 && h>0.0) { leave = entry; }
            vec3 n = vec3(0.0,1.0,0.0);
            if (v<0.0 && top>entry) {
                entry = top;
                n = vec3(-b.z,1.0,-b.w);
            } else {
                int face = 0;
                if (entry==nearFace.y) { face = 1; }
                if (entry==nearFace.z) { face = 2; }
                n = -outward[face]*planeNormal(face);
            }
            if (entry<leave && entry>start) {
                if (h+v*entry> -0.047) {
                    vec3 cap = vec3(-b.z,1.0,-b.w);
                    for (int j = 0; j<3; j++) {
                        for (int k = 0; k<2; k++) {
                            float s = 2.0*float(k)-1.0;
                            float bevel = 0.009+0.031*fract(37.31*b.y+141.37*b.z+0.713*float(j)+0.13*s);
                            float dv = v+s*speed[j];
                            float cut = (b.y-bevel-s*q[j]-h)*polar(dv)/max(0.0000001,abs(dv));
                            if (dv<0.0 && cut>entry) {
                                entry = cut;
                                n = cap+planeNormal(j)*s;
                            }
                            if (dv>=0.0) { leave = min(leave,cut); }
                        }
                    }
                }
                if (entry<leave) { return vec4(normalize(n),entry); }
            }
        }
        if (end==exitAt.x) { site.x += outward.x; }
        else if (end==exitAt.y) { site += outward.y*vec2(0.5,1.0); }
        else { site += outward.z*vec2(-0.5,1.0); }
        z = end;
    }
    return vec4(0.0,0.0,0.0,limit);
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
// A bank of low ocean cloud. Follow a ray through its depth and
// compare local extinction with a second sample toward the limb.
// Full-period volumetric ocean storm deck and isotropic 360-degree night sky.
vec3 almanacCloudsAuthored(vec3 sky, vec3 ray) {
    if (ray.y > 0.313 || ray.y < 0.0) { return sky; }
    float t = phaseAngle();
    vec3 drift = vec3(0.061 * sin(t), 0.013 * cos(2.0 * t), 0.037 * cos(t));
    vec3 glow = vec3(0.0);
    float through = 1.0;
    vec3 toward = normalize(vec3(0.49, 0.27, 1.0));
    float scatter = pow(sat(dot(ray, toward)), 17.0);
    for (int i = 0; i < 15; i++) {
        float d = 0.591 + float(i) * 0.071;
        vec3 p = ray * d;
        float h = (p.y - 0.093) * 12.91;
        if (h > 1.11) { break; }
        if (h < -1.0) { continue; }
        vec3 uv = p * vec3(2.73, 3.71, 0.791) + vec3(0.617, 0.713, 0.419) + drift;
        vec2 field = volumeAt(uv);
        float core = field.x - 0.437 - 0.47 * h * h;
        if (core < -0.161) { continue; }
        vec3 curl = uv * 3.71 + vec3(field.x * 0.217) + drift * 1.117;
        vec2 billow = volumeAt(curl);
        float grit = volumeAt(curl * 3.91 + vec3(billow.x * 0.317)).x;
        float body = core + 0.241 * (billow.x - 0.51) + 0.107 * (grit - 0.51);
        if (body <= 0.0) { continue; }
        float shadow = volumeAt(uv + vec3(0.051, 0.097, 0.039)).x;
        float direct = sat(0.37 + 2.31 * (field.x - shadow) + 0.63 * h - 0.049 * field.y + 0.373 * (billow.x - 0.511) + 0.219 * (grit - 0.5));
        float opacity = 1.0 - exp(-body * 5.91);
        vec3 light = vec3(0.017, 0.047, 0.089) + vec3(0.107, 0.173, 0.291) * direct;
        light += vec3(0.139, 0.117, 0.097) * scatter * direct * direct;
        glow += through * opacity * light;
        through *= 1.0 - opacity;
        if (through < 0.017) { break; }
    }
    return glow + sky * through;
}

vec3 almanacCloudsVista(vec3 sky, vec3 ray) {
    if (ray.y > 0.43 || ray.y < -0.025) { return sky; }
    float uTime = fract(time);
    float t = phaseAngle();
    vec3 eye = camera();
    vec3 glow = vec3(0.0);
    float through = 1.0;
    vec3 toward = normalize(vec3(0.49, 0.27, 1.0));
    float limbDot = sat(dot(ray, toward));
    float scatter = pow(limbDot, 15.0);
    float antiDark = sat(0.5 - 0.5 * dot(ray, toward));
    // Smooth vertical envelope so clouds settle naturally to the ocean horizon and thin out cleanly overhead
    float upperFade = 1.0 - smoothstep(0.24, 0.42, ray.y);
    float lowerFade = smoothstep(-0.022, 0.008, ray.y);
    float deckEnv = upperFade * lowerFade;
    vec3 windBase = vec3(1.0, 0.0, -1.0) * uTime + vec3(0.0, 0.012 * cos(2.0 * t), 0.0);
    vec3 windCurl = vec3(4.0, 0.0, -4.0) * uTime + vec3(0.0, 0.014 * cos(2.0 * t), 0.0);
    vec3 windGrit = vec3(15.0, 0.0, -15.0) * uTime;
    vec3 camShift = vec3(eye.x * 0.0035, 0.0, eye.z * 0.0035);
    float clampedY = max(0.0, ray.y);

    for (int i = 0; i < 16; i++) {
        float d = 0.56 + float(i) * 0.082;
        vec3 p = vec3(ray.x, clampedY, ray.z) * d + camShift;
        // Gentle Earth-curvature drop brings distant storm cloud bases cleanly down to the sea horizon
        float earthDrop = 0.026 * d * d;
        float h = (p.y + earthDrop - 0.098) * 11.4;
        if (h > 1.18) { break; }
        if (h < -1.12) { continue; }
        vec3 baseUV = p * vec3(1.86, 3.71, 1.86) + vec3(0.617, 0.713, 0.419);
        vec3 uv = baseUV + windBase;
        vec2 field = volumeAt(uv);
        float core = field.x - 0.428 - 0.44 * h * h;
        if (core < -0.165) { continue; }
        vec3 curlBase = baseUV * 3.71 + vec3(field.x * 0.217);
        vec2 billow = volumeAt(curlBase + windCurl);
        float grit = volumeAt(curlBase * 3.91 + vec3(billow.x * 0.317) + windGrit).x;
        float body = core + 0.241 * (billow.x - 0.51) + 0.107 * (grit - 0.51);
        if (body <= 0.0) { continue; }
        float shadow = volumeAt(uv + vec3(0.048, 0.097, 0.048)).x;
        float direct = sat(0.37 + 2.31 * (field.x - shadow) + 0.63 * h - 0.049 * field.y + 0.373 * (billow.x - 0.511) + 0.219 * (grit - 0.5));
        float distFade = 1.0 - 0.48 * smoothstep(1.15, 1.85, d);
        float opacity = (1.0 - exp(-body * 5.75)) * deckEnv * distFade;
        vec3 ambientCloud = mix(vec3(0.017, 0.047, 0.089), vec3(0.012, 0.036, 0.072), antiDark * 0.55);
        vec3 litCloud = mix(vec3(0.107, 0.173, 0.291), vec3(0.086, 0.145, 0.248), antiDark * 0.5);
        vec3 light = ambientCloud + litCloud * direct;
        light += vec3(0.155, 0.125, 0.098) * scatter * direct * direct;
        // Blend far storm bases gently into marine twilight mist right along the ocean horizon
        float rimMist = exp(-clampedY * 32.0) * smoothstep(0.95, 1.75, d);
        light = mix(light, vec3(0.114, 0.228, 0.398), rimMist * 0.65);
        glow += through * opacity * light;
        through *= 1.0 - opacity;
        if (through < 0.017) { break; }
    }
    return glow + sky * through;
}



// Seamless 3D unit-sphere starfield (2x2x2 integer lattice): completely isotropic
// with zero polar pinch and zero azimuth wrap seam.
vec3 almanacStarLayer(vec3 ray, float scale, float threshold, float t) {
    vec3 p = ray * scale;
    vec3 base = floor(p - vec3(0.5));
    vec3 acc = vec3(0.0);
    for (int ix = 0; ix < 2; ix++) {
        for (int iy = 0; iy < 2; iy++) {
            for (int iz = 0; iz < 2; iz++) {
                vec3 cell = base + vec3(float(ix), float(iy), float(iz));
                vec2 hA = vec2(cell.x + cell.z * 73.0, cell.y + cell.z * 191.0);
                float seed = hashCell(ivec2(hA));
                if (seed > threshold) {
                    float jx = hashCell(ivec2(hA + vec2(17.0, 41.0)));
                    float jy = hashCell(ivec2(hA + vec2(53.0, 97.0)));
                    float jz = hashCell(ivec2(hA + vec2(89.0, 131.0)));
                    vec3 starPos = cell + vec3(0.18) + 0.64 * vec3(jx, jy, jz);
                    vec3 starDir = normalize(starPos);
                    float dAng = length(ray - starDir) * scale;
                    float core = bell(dAng * 5.7);
                    float mag = smoothstep(threshold, 1.0, seed);
                    float twinkle = 0.89 + 0.11 * sin(2.0 * t + seed * 62.831853);
                    float temp = hashCell(ivec2(hA + vec2(149.0, 211.0)));
                    vec3 tint = mix(vec3(0.511, 0.711, 0.961), vec3(0.95, 0.84, 0.71), smoothstep(0.68, 0.98, temp));
                    acc += tint * core * mag * twinkle;
                }
            }
        }
    }
    return acc;
}

vec3 almanacPlanet(vec3 background, vec2 local, float r, float t) {
    vec3 sky = background;
    vec2 disk = turn(local, -0.079);
    float ring = length(vec2(disk.x, 3.891 * disk.y));
    if (ring > 1.09 && ring < 2.571 && local.x > 0.3) {
        float bend = 0.119 * noise2(vec2(ring * 11.79, 0.37));
        float bands = fbm(vec2(ring * 23.71, 0.71));
        float gaps = 0.691 + 0.309 * sin(ring * 91.1 + 4.71 * bands);
        float edges = smoothstep(1.09, 1.291, ring) * (1.0 - smoothstep(1.83, 2.57, ring));
        float glint = bell((ring - 1.647) * 41.9) + 0.711 * bell((ring - 1.571) * 123.0);
        sky += vec3(0.611, 0.391, 0.317) * (0.29 * bands + 0.39 * glint + bend + 0.311 * bell((ring - 1.871) * 79.0)) * edges * (0.27 + 0.73 * gaps) * sat(2.0 * local.x - 0.6);
    }
    if (r < 1.071) {
        float depth = sqrt(max(0.0, 1.0 - r * r));
        float lon = atan(local.x, max(depth, 0.003));
        vec2 gas = vec2(lon * 2.1 + 0.191 * sin(t), local.y * 23.9 + 0.531 * noise2(vec2(lon * 2.13, local.y * 21.3)));
        float belt = fbm(gas + vec2(0.43, 1.37) * fbm(gas * 0.491));
        float fine = noise2(gas * vec2(3.17, 2.49) + vec2(belt));
        float value = 0.21 + 0.73 * belt + 0.291 * fine;
        float sunrise = smoothstep(-0.071, 1.0, 0.931 * local.x + 0.169 * local.y - 0.269 * depth);
        float mask = 1.0 - smoothstep(0.993, 1.003, r);
        vec3 globe = vec3(0.061, 0.153, 0.267) * mix(0.879, value, 0.33 + 0.67 * sunrise) + vec3(0.537, 0.419, 0.419) * value * value * sunrise;
        sky = mix(sky, globe, mask * sat(0.59 + local.x));
        float arc = pow(sat(0.977 * local.x + 0.211 * local.y), 3.71);
        sky += vec3(1.391, 0.711, 0.391) * arc * (bell((r - 0.997) * 111.0) + 0.23 * bell((r - 1.0) * 23.71));
    }
    return sky;
}

vec3 almanacHeavensAuthored(vec3 ray) {
    float h = max(0.0, ray.y);
    float t = phaseAngle();
    vec2 direction = vec2(atan(ray.x, ray.z), asin(clamp(ray.y, -1.0, 1.0)));
    vec3 dusk = mix(vec3(0.241, 0.381, 0.531), vec3(0.067, 0.153, 0.269), smoothstep(0.0, 0.161, h));
    vec3 sky = mix(dusk, vec3(0.009, 0.037, 0.093), smoothstep(0.143, 0.481, h));
    vec2 coord = direction * 337.1;
    float star = hashCell(ivec2(floor(coord)));
    vec3 starlight = vec3(0.511, 0.711, 0.931) * bell(length(fract(coord) - vec2(0.5)) * 5.9) * smoothstep(0.989, 1.0, star);
    vec3 facing = normalize(vec3(0.169, 0.157, 1.0));
    vec3 across = normalize(cross(vec3(0.13, 1.0, 0.0), facing));
    vec3 up = cross(facing, across);
    vec2 local = vec2(dot(ray, across), dot(ray, up)) / 0.301;
    float r = length(local);
    sky += starlight * smoothstep(1.001, 1.017, r) * smoothstep(0.13, 0.191, h);
    sky = almanacPlanet(sky,local,r,t);

    sky = mix(sky, vec3(0.137, 0.279, 0.491), 1.0 - smoothstep(0.019, 0.107, h));
    return almanacCloudsAuthored(sky, ray);
}

vec3 almanacHeavensVista(vec3 ray) {
    float h = max(0.0, ray.y);
    float t = phaseAngle();
    vec3 facing = normalize(vec3(0.169, 0.157, 1.0));
    float frontFacing = dot(ray, facing);
    float limbSide = sat(0.5 + 0.5 * frontFacing);

    // 360-degree subarctic twilight sky: luminous dusk toward the planet, deeper midnight indigo opposite
    vec3 lowTint = mix(vec3(0.175, 0.295, 0.435), vec3(0.241, 0.381, 0.531), limbSide);
    vec3 midTint = mix(vec3(0.048, 0.118, 0.228), vec3(0.067, 0.153, 0.269), limbSide);
    vec3 dusk = mix(lowTint, midTint, smoothstep(0.0, 0.161, h));
    vec3 sky = mix(dusk, vec3(0.009, 0.037, 0.093), smoothstep(0.143, 0.52, h));

    // Faint 3D seamless galactic dust band arching across the high night sky
    vec3 galAxis = normalize(vec3(-0.61, 0.47, 0.64));
    float galBand = bell(dot(ray, galAxis) * 4.4);
    vec2 galTex = volumeAt(ray * 1.45 + vec3(0.27, 0.51, 0.19));
    float galDetail = smoothstep(0.28, 0.78, galTex.x * 0.72 + galTex.y * 0.36);
    sky += vec3(0.022, 0.036, 0.064) * galBand * galDetail * smoothstep(0.12, 0.42, h);

    // Seamless 3D isotropic stars (bright + faint field), occluded ONLY in front of the true planet
    vec3 across = normalize(cross(vec3(0.13, 1.0, 0.0), facing));
    vec3 up = cross(facing, across);
    vec2 local = vec2(dot(ray, across), dot(ray, up)) / 0.301;
    float r = length(local);
    float planetOcc = 1.0;
    if (frontFacing > 0.0) { planetOcc = smoothstep(1.001, 1.017, r); }

    float starVis = smoothstep(0.08, 0.21, h) * planetOcc;
    if (starVis > 0.001) {
        vec3 stars = almanacStarLayer(ray, 148.0, 0.968, t) * 1.05;
        stars += almanacStarLayer(ray, 236.0, 0.962, t) * 0.46;
        sky += stars * starVis;
    }

    // Ringed gas giant and illuminated planetary rings strictly in the forward hemisphere (frontFacing > 0)
    if (frontFacing > 0.0) {
        sky = almanacPlanet(sky,local,r,t);
    }

    // Horizon marine dusk haze blending smoothly to the distant stormy sea below ray.y = 0
    vec3 horizonFog = mix(vec3(0.104, 0.218, 0.388), vec3(0.137, 0.279, 0.491), limbSide);
    sky = mix(sky, horizonFog, 1.0 - smoothstep(0.019, 0.112, h));
    if (ray.y < 0.0) {
        sky = mix(sky, vec3(0.061, 0.123, 0.181), smoothstep(0.0, 0.018, -ray.y));
    }
    return almanacCloudsVista(sky, ray);
}

vec3 heavens(vec3 ray) {
    float motion = almanacView();
    if (motion <= 0.0) { return almanacHeavensAuthored(ray); }
    if (motion >= 1.0) { return almanacHeavensVista(ray); }
    return mix(almanacHeavensAuthored(ray), almanacHeavensVista(ray), motion);
}

vec4 brokenShelf(vec3 eye,vec3 ray,float limit,bool west) {
    vec4 best = vec4(0.0,0.0,0.0,limit);
    if (ray.z<=0.0 || eye.z+limit*ray.z<12.91) { return best; }
    for (int k = 0; k<3; k++) {
        float layer = float(k);
        float a = 0.619+0.049*layer;
        float x = eye.x-a*eye.z+20.71+2.61*layer;
        float v = a*ray.z-ray.x;
        if (v<0.111) { continue; }
        float begin = (x-2.83)/v;
        float end = min(best.w,(x+0.17)/v);
        if (end<=begin) { continue; }
        float index = max(28.0,floor((eye.z+ray.z*begin)/0.451)-1.0);
        for (int j = 0; j<39; j++) {
            float i = index+float(j);
            if (i>=256.0) { break; }
            float baseZ = 0.451*i+0.131*sin(2.391*i+1.711*layer);
            float endZ = 0.451*(i+1.0)+0.131*sin(2.391*(i+1.0)+1.711*layer);
            float face = (baseZ-eye.z)/ray.z;
            if (face>=end) { break; }
            vec4 cell = texelFetch(ridgeTex,ivec2(int(i),k),0);
            // A separate chain of storm-cut stacks beyond the western
            // reefs. Slice the far shelf into islands, with lower shelves
            // where the sea cuts through the layered basalt.
            if (west) {
                float run = baseZ-0.21*layer;
                float mass = 1.0-smoothstep(4.0,10.7,abs(run-25.0));
                mass += 1.0-smoothstep(0.7,3.1,abs(run-39.0));
                mass += 1.0-smoothstep(3.1,8.1,abs(run-51.0));
                mass += 1.0-smoothstep(3.9,17.0,abs(run-79.0));
                float col = 0.67+0.19*cos(0.77*run+0.43*layer)+0.14*cell.z;
                cell.y = cell.y*(0.21+0.47*mass)+8.9*mass*col-2.76;
                cell.x += 0.19*(cell.z-0.5);
                if (cell.y<=0.01) { continue; }
            }
            float side = (x-cell.x)/v;
            float hit = max(side,face);
            float stop = min(end,(endZ-eye.z)/ray.z);
            if (hit>=stop) { continue; }
            float slope = 0.113+0.913*(cell.z-0.5);
            float capY = cell.y+(baseZ-eye.z)*slope;
            float dh = ray.y+ray.z*slope;
            float roof = (capY-eye.y)*polar(dh)/max(0.000001,abs(dh));
            if (dh<0.0) { hit = max(hit,roof); }
            else { stop = min(stop,roof); }
            if (hit>=stop) { continue; }
            vec3 p = eye+ray*hit;
            float u = (p.z-baseZ)/(endZ-baseZ);
            float lip = min(cell.y-p.y,min(u,1.0-u));
            float key = 0.081+0.179*cell.z;
            if (side<face) { key *= 0.391; }
            vec2 uv = vec2(1.71*p.z,0.791*p.y);
            if (side<face) { uv.x = 1.71*p.x; }
            if (hit==roof) { uv = p.xz*1.31; key = 0.57; }
            float grain = fbm(uv+vec2(layer*13.0));
            float chips = fbm(uv*vec2(3.117,5.917)+vec2(grain));
            float wet = bell((p.y-0.57)*1.91);
            float moss = smoothstep(0.49,0.719,grain+0.271*(chips-0.51)+0.191*bell((p.y-cell.y)*0.791));
            float frost = bell((p.y-cell.y+0.83*(chips-0.57))*2.031)*smoothstep(4.7,8.3,p.y);
            float ice = smoothstep(0.41,0.617,chips+0.431*(grain-0.51))*frost;
            moss *= (1.0-ice)*smoothstep(0.319,0.661,0.731*grain+0.53*chips);
            vec3 c = vec3(0.091,0.121,0.149)*(0.43+chips)*key;
            c += vec3(0.157,0.137,0.037)*moss*(0.27+key)*(0.49+0.71*grain);
            c += vec3(0.271,0.419,0.59)*ice;
            c *= 0.63+0.37*smoothstep(0.0,0.179,lip);
            c += vec3(0.089,0.147,0.217)*wet;
            best = vec4(c,hit);
            break;
        }
    }
    return best;
}
vec4 coastline(vec3 eye,vec3 ray,float limit) {
    if (ray.z>=0.0) { return brokenShelf(eye,ray,limit,false); }
    // The western islands lie beyond the edge of the breaker field.
    // Keep the distance parameter in world units for depth comparison.
    vec3 origin = vec3(0.79*(eye.x-6.0),1.21*eye.y,-0.89*(eye.z+23.0));
    vec3 direction = vec3(0.79*ray.x,1.21*ray.y,-0.89*ray.z);
    return brokenShelf(origin,direction,limit,true);
}
float transmission(vec3 p) {
    vec3 axis = sun()/sun().z;
    vec2 q = (p.xy-axis.xy*(p.z-9.0)-vec2(-4.0,2.0))/0.061+vec2(256.0,128.0);
    float light = 1.0;
    if (q.x>=0.0 && q.x<512.0 && q.y>=0.0 && q.y<256.0) {
        float z = texelFetch(solarTex,ivec2(q),0).w;
        light = 1.0-smoothstep(0.041,0.237,z-p.z);
    }
    float motion = almanacView();
    if (motion<=0.0) { return light; }
    vec2 edge = min(q,vec2(512.0,256.0)-q);
    float overlap = smoothstep(0.0,17.0,min(edge.x,edge.y))*smoothstep(-3.17,-0.37,p.z);
    if (overlap>=1.0) { return light; }
    vec2 farUV = (p.xy-axis.xy*p.z+vec2(56.5,14.0))/vec2(0.13671875,0.15625);
    if (min(farUV.x,farUV.y)<0.0 || farUV.x>=768.0 || farUV.y>=256.0) { return light; }
    float occluder = texelFetch(solarTex,ivec2(farUV)+ivec2(0,256),0).w;
    float wide = 1.0-smoothstep(0.113,0.39,occluder-p.z);
    return mix(light,wide,motion*(1.0-overlap));
}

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
vec3 wetStone(vec3 p,vec3 n,vec3 ray,float z) {
    vec2 site = siteAt(p.xz);
    vec2 q = p.xz-centre(site);
    float seed = hashCell(ivec2(site*2.0));
    vec4 shape = basalt(site);
    float rim = shape.y-hexagon(q);
    float gap = shape.x+dot(q,shape.zw)-p.y;
    float crown = smoothstep(0.81,0.97,n.y);
    float edge = 1.0-smoothstep(0.0,0.13,max(rim,gap));
    float footprint = z/resolution.y;
    vec2 uv = vec2(p.x-0.731*p.z,p.y+0.617*p.z);
    if (n.y>0.87) { uv = p.xz; }
    uv += vec2(19.371*seed,3.17*seed);
    float mass = fbm(uv*3.71);
    float chips = fbm(uv*13.791+vec2(1.713*mass));
    float grit = mix(noise2(uv*89.19),0.5,smoothstep(0.007,0.027,footprint));
    float ribs = fbm(uv*vec2(17.71,2.37)+vec2(0.39*mass));
    float split = joint(uv*vec2(2.71,2.31)+vec2(0.117*chips+0.031*grit,0.13*mass));
    float scratch = 1.0-smoothstep(0.003,0.019+footprint,split);
    float chip = (0.5-chips)+0.311*(grit-0.5);
    float thin = bell((split-0.037)*41.0);
    float wet = smoothstep(0.421,0.457,mass+0.119*chips-0.291*edge);
    float exposed = transmission(p);
    vec3 bump = vec3(ribs-0.531,0.57*chip,mass-0.47+0.117*thin);
    vec3 face = normalize(n+bump*(0.191+0.341*edge+0.211*crown));
    float direct = sat(dot(face,sun()))*exposed;
    float crack = (1.0-0.857*scratch)*(0.311+0.689*smoothstep(0.0,0.039,max(rim,gap)));
    float grain = (0.611+0.39*chips+0.31*grit)*(0.41+0.711*mass);
    vec3 stone = vec3(0.017,0.029,0.047)*grain*(0.43+0.79*seed);
    float moss = smoothstep(0.781,0.937,mass+0.479*(ribs-0.39)+0.311*(grit-0.47));
    stone += vec3(0.113,0.089,0.013)*moss*(0.37+grit);
    float amber = direct*(0.037+0.493*edge+0.171*thin)*grain;
    stone += vec3(0.191,0.099,0.039)*amber;
    vec3 r = reflect(ray,face);
    float sky = smoothstep(-0.019,0.317,r.y);
    float fresnel = pow(1.0-sat(-dot(ray,face)),3.73);
    float rimSky = smoothstep(0.37,0.91,0.151+chips+rim*0.31)*sat(n.y*0.71+0.291);
    stone += vec3(0.027,0.069,0.131)*rimSky*(0.391+0.711*wet);
    float glaze = sky*(0.231+0.571*wet+0.29*edge)*fresnel;
    stone += vec3(0.131,0.247,0.459)*glaze;
    float spec = pow(sat(dot(r,sun())),51.31);
    stone += vec3(2.71,1.37,0.471)*spec*exposed*(0.011+0.071*wet+0.159*edge);
    float rough = smoothstep(0.23,0.731,0.591*grit+chip+0.117)*smoothstep(0.39,0.611,mass);
    float flash = bell((r.x+0.143-0.171*mass)*6.91)*sat(r.z);
    stone += vec3(0.761,0.391,0.137)*flash*crown*rough*exposed*wet;
    float pool = crown*smoothstep(0.067,0.129,rim)*smoothstep(0.471,0.493,0.471+chip*0.19+0.21*mass-0.269*length(q)+0.219*(seed-0.51));
    vec3 glimmer = vec3(0.061,0.119,0.211)*(0.37+0.131*grit+fresnel);
    glimmer += vec3(0.491,0.279,0.113)*flash*rough*exposed;
    float blue = bell((r.x+0.411)*5.371)*smoothstep(0.37,0.51,r.y)*sat(r.z);
    glimmer += vec3(0.131,0.283,0.479)*blue;
    stone = mix(stone*crack,glimmer,pool);
    float dark = smoothstep(-0.07,0.371,p.y-0.119*mass);
    return stone*(0.411+0.589*dark);
}
// A ray over a bilinear cell has a quadratic signed gap. Check the
// interior minimum too, so grazing rays see the front of a breaker.
// Keep the original floating-point coordinates through interpolation.
// Offset only the integer texel address into the wider wave field.
vec4 tideSample(ivec2 cell) {
    ivec2 shift = ivec2(320,512);
    ivec2 prior = clamp(cell,ivec2(0),ivec2(639,511));
    if (all(equal(prior,cell))) { return texelFetch(landTex,cell+shift,0); }
    float motion = almanacView();
    if (motion<=0.0) { return texelFetch(landTex,prior+shift,0); }
    ivec2 key = clamp(cell+shift,ivec2(0),ivec2(1023));
    vec4 wave = texelFetch(landTex,key,0);
    if (motion>=1.0) { return wave; }
    return mix(texelFetch(landTex,prior+shift,0),wave,motion);
}
float levelAt(vec2 cell) {
    return tideSample(ivec2(cell)).x;
}
float firstWater(vec3 eye,vec3 ray,vec2 origin,vec2 speed,vec2 inv,vec2 dir,float start,float limit) {
    float t = start;
    vec2 cell = floor(origin+speed*t);
    vec2 side = cell+dir;
    vec2 along = dir*2.0-vec2(1.0);
    for (int i = 0; i<19; i++) {
        vec2 exitAt = (side-origin)*inv;
        float end = min(limit,min(exitAt.x,exitAt.y));
        float a = levelAt(cell);
        float b = levelAt(cell+vec2(1.0,0.0));
        float c = levelAt(cell+vec2(0.0,1.0));
        float d = levelAt(cell+vec2(1.0));
        vec2 lo = clamp(origin+speed*t-cell,vec2(0.0),vec2(1.0));
        vec2 hi = clamp(origin+speed*end-cell,vec2(0.0),vec2(1.0));
        float g = eye.y+ray.y*t-mix(mix(a,b,lo.x),mix(c,d,lo.x),lo.y);
        float h = eye.y+ray.y*end-mix(mix(a,b,hi.x),mix(c,d,hi.x),hi.y);
        if (g<=0.0) { return t; }
        float curve = (b+c-a-d)*(hi.x-lo.x)*(hi.y-lo.y);
        float slope = h-g-curve;
        if (h<=0.0 || (curve>0.0 && slope<0.0 && slope> -2.0*curve)) {
            float disc = slope*slope-4.0*g*curve;
            if (disc>=0.0 || h<=0.0) {
                float fraction = 2.0*g/max(0.00000001,sqrt(max(0.0,disc))-slope);
                return mix(t,end,clamp(fraction,0.0,1.0));
            }
        }
        if (end>=limit) { break; }
        if (exitAt.x<=exitAt.y) { cell.x += along.x; side.x += along.x; }
        else { cell.y += along.y; side.y += along.y; }
        t = end;
    }
    return limit;
}
float waveDepth(vec3 eye,vec3 ray,float limit) {
    float motion = almanacView();
    if (motion<=0.0 && ray.y>= -0.0001) { return limit; }
    if (ray.y>=0.0 && eye.y>=2.071) { return limit; }
    vec2 origin = eye.xz*16.0+vec2(196.5,-0.5);
    vec2 speed = ray.xz*16.0;
    vec2 dir = step(vec2(0.0),speed);
    vec2 along = dir*2.0-vec2(1.0);
    vec2 inv = along/max(vec2(0.00000001),abs(speed));
    float start = 0.01;
    if (ray.y<0.0) { start = max(0.01,(2.071-eye.y)/ray.y); }
    float stop = min(limit,(511.0-origin.y)*inv.y);
    if (motion>0.0) {
        vec2 edge = mix(vec2(-320.0,-512.0),vec2(703.0,511.0),dir);
        vec2 leave = (edge-origin)*inv;
        stop = min(limit,min(leave.x,leave.y));
        if (ray.y>0.0) { stop = min(stop,(2.071-eye.y)/ray.y); }
    }
    vec2 tile = floor((origin+speed*start)/8.0);
    for (int i = 0; i<259; i++) {
        if (i==129 && motion<=0.0) { break; }
        if (start>=stop) { break; }
        vec2 exitAt = ((tile+dir)*8.0-origin)*inv;
        float end = min(stop,min(exitAt.x,exitAt.y));
        ivec2 key = ivec2(clamp(tile,vec2(0.0),vec2(79.0,63.0)));
        float peak = -7.0;
        if (motion<1.0) {
            peak = texelFetch(roofTex,key+ivec2(40,64),0).y;
        }
        if (motion>0.0) {
            ivec2 bank = clamp(ivec2(tile)+ivec2(40,64),ivec2(0),ivec2(127));
            peak = max(peak,texelFetch(roofTex,bank,0).x);
        }
        if (eye.y+ray.y*end<=peak+0.0001 || (ray.y>0.0 && eye.y+ray.y*start<=peak+0.0001)) {
            float hit = firstWater(eye,ray,origin,speed,inv,dir,start,end);
            if (hit<end) { return hit; }
        }
        if (exitAt.x<=exitAt.y) { tile.x += along.x; }
        else { tile.y += along.y; }
        start = end;
    }
    if (start>=limit || ray.y>=0.0) { return limit; }
    return min(limit,-eye.y/ray.y);
}
vec4 swellAt(vec2 p) {
    vec2 q = clamp(p*16.0+vec2(196.5,-0.5),vec2(0.0),vec2(638.99994,510.99997));
    if (almanacView()>0.0) {
        q = clamp(p*16.0+vec2(196.5,-0.5),vec2(-320.0,-512.0),vec2(702.99994,510.99997));
    }
    ivec2 cell = ivec2(floor(q));
    vec2 f = fract(q);
    vec4 a = mix(tideSample(cell),tideSample(cell+ivec2(1,0)),f.x);
    vec4 b = mix(tideSample(cell+ivec2(0,1)),tideSample(cell+ivec2(1)),f.x);
    return mix(a,b,f.y);
}
float tideHeight(vec2 p) {
    return swellAt(p).x;
}
vec3 ocean(vec3 p,vec3 ray,float d) {
    vec4 wave = swellAt(p.xz);
    float t = phaseAngle();
    vec2 e = vec2(0.041,0.0);
    float z = tideHeight(p.xz);
    vec3 n = normalize(vec3(z-tideHeight(p.xz+e),e.x,z-tideHeight(p.xz+e.yx)));
    float detail = 1.0-smoothstep(14.0,37.0,d);
    float motion = almanacView();
    float swell = 1.0-smoothstep(23.0,31.5,mix(p.z,abs(p.z),motion));
    float gust = fbm(p.xz*vec2(1.11,1.61)+vec2(0.79*sin(t),0.331*cos(t)));
    gust = mix(0.5,gust,1.0-smoothstep(21.0,51.0,d));
    vec2 flow = p.xz*vec2(2.91,5.39)+vec2(1.53*gust+0.31*sin(t),0.73*cos(3.0*t)+3.11*wave.z);
    float wind = mix(0.51,fbm(flow),1.0-smoothstep(13.0,39.0,d));
    float streak = mix(0.5,noise2(p.xz*vec2(11.79,24.31)+vec2(wind*2.71)),detail);
    vec3 normal = normalize(n+vec3(gust-0.49,0.0,wind+0.53*streak-0.751)*(0.617*detail+0.17));
    vec3 r = reflect(ray,normal);
    float fresnel = pow(1.0-sat(dot(-ray,normal)),3.71);
    float lather = wave.w;
    float crest = wave.y*swell;
    float web = abs(fbm(flow*1.17+vec2(0.73*wind))-0.497);
    float bubbles = 1.0-smoothstep(0.011,0.097,web);
    float band = crest+1.091*lather+0.297*bell((p.z-6.371)*0.73);
    float foam = smoothstep(0.791,1.331,0.719*wind+0.201*wave.z+0.519*band+0.19*(streak-0.5));
    foam *= 0.119+0.881*bubbles;
    foam += 0.677*smoothstep(0.741,1.21,wind+0.471*crest+0.631*lather+0.29*(gust-0.5));
    float breaker = smoothstep(0.79,1.21,crest+0.31*(wave.z-0.51)+0.61*(wind-0.53)+0.173*(streak-0.5));
    foam += breaker*(0.33+0.91*bubbles);
    foam += 0.57*smoothstep(0.371,0.913,lather+0.41*(wind-0.5))*(0.119+0.97*bubbles);
    float light = sat(0.537+0.419*dot(normal,sun())+0.211*gust);
    vec3 water = mix(vec3(0.001,0.013,0.031),vec3(0.003,0.093,0.13),light);
    water += vec3(0.009,0.411,0.391)*crest*(0.47+light)*smoothstep(0.31,0.791,wave.x);
    vec3 horizon = vec3(0.073,0.147,0.23)*(0.51+wind);
    vec3 c = mix(water,horizon,0.71*fresnel);
    float strip = 1.0-smoothstep(13.0,43.0,d);
    float flash = pow(sat(dot(sun(),r)),31.0+59.0*detail);
    c += vec3(0.341,0.491,0.651)*flash*(0.27+0.719*strip);
    float reach = 0.0;
    if (d<17.0 && abs(p.x)<5.71) { reach = 1.0; }
    if (motion>0.0) {
        float shore = (1.0-smoothstep(16.0,26.0,d))*smoothstep(-0.43,0.09,r.y);
        reach = mix(reach,shore,motion);
    }
    if (reach>0.0) {
        vec4 mirror = columns(p+0.019*n,r,0.031,6.31);
        if (mirror.w<6.31) {
            vec3 rock = vec3(0.029,0.041,0.061)*(0.391+0.61*sat(mirror.y));
            c = mix(c,rock,(0.517+0.449*fresnel)*(1.0-smoothstep(2.0,6.31,mirror.w))*reach);
        }
    }
    // The horizon takes over at subpixel wavelengths. Evaluate the
    // remaining roughness in angular space to avoid flicker in motion.
    float azimuth = 0.0;
    if (dot(ray.xz,ray.xz)>0.00000001) { azimuth = atan(ray.x,ray.z); }
    float fall = 0.741*ray.y;
    vec2 normalUV = vec2(azimuth*103.71,fall*711.3);
    float haze = noise2(normalUV*0.31+vec2(0.731*cos(t),0.271*sin(t)));
    float caps = noise2(normalUV+vec2(1.17*haze,0.931*sin(2.0*t)+1.31*haze));
    // Cross to a second azimuth chart before reaching the rear seam.
    // At the pole use the water contact itself instead of an undefined angle.
    if (ray.z<0.0) {
        float back = atan(-ray.x,-ray.z);
        vec2 rearUV = vec2(back*103.71,fall*711.3);
        float blur = noise2(rearUV*0.31+vec2(0.731*cos(t),0.271*sin(t)));
        float foamTip = noise2(rearUV+vec2(1.17*blur,0.931*sin(2.0*t)+1.31*blur));
        float amount = smoothstep(0.0,0.39,-ray.z);
        haze = mix(haze,blur,amount);
        caps = mix(caps,foamTip,amount);
    }
    if (abs(ray.y)>0.58) {
        vec2 seaUV = p.xz*vec2(5.71,10.39);
        float cloud = noise2(seaUV*0.31+vec2(0.731*cos(t),0.271*sin(t)));
        float speck = noise2(seaUV+vec2(1.17*cloud,0.931*sin(2.0*t)+1.31*cloud));
        float amount = smoothstep(0.58,0.89,abs(ray.y))*motion;
        haze = mix(haze,cloud,amount);
        caps = mix(caps,speck,amount);
    }
    float white = smoothstep(0.661,0.971,caps+0.39*(haze-0.5));
    float head = 0.33+0.531*haze+0.43*caps;
    vec3 openSea = vec3(0.039,0.093,0.151)*head;
    openSea += vec3(0.109,0.171,0.237)*white*(1.0-smoothstep(41.0,111.0,d));
    vec3 nearSea = mix(c,vec3(0.571,0.931,1.271)*(0.37+0.711*light),sat(foam)*strip);
    return mix(nearSea,openSea,smoothstep(16.11,35.17,d));
}
// Sample the long curtain of spray where the waves reach the
// receding stepped rock. Integrate in front of the closest surface.

vec3 seaAir(vec3 eye,vec3 ray,vec3 color,float depth) {
    float t = phaseAngle();
    if (depth<9.0 || ray.y>0.17) { return color; }
    float start = 9.0;
    float stepSize = (min(61.0,depth)-start)/9.0;
    float sum = 0.0;
    float glow = 0.0;
    for (int i = 0; i<9; i++) {
        float d = start+(float(i)+0.5)*stepSize;
        vec3 p = eye+ray*d;
        float foot = 0.591*p.z-17.731+1.3*sin(0.617*p.z);
        float sand = min(abs(p.x-foot)*0.21,abs(p.x+1.91+0.117*p.z)*0.347+0.11*max(0.0,p.z-17.0));
        if (p.z<0.0 && almanacView()>0.0) {
            float bay = abs(p.x+4.31+1.77*cos(p.z*0.351));
            float surf = 0.19*bay+0.17*max(0.0,-p.z-26.0);
            float cliff = abs(0.79*(p.x-6.0)+0.551*(p.z+23.0)+18.71);
            surf = min(surf,cliff*0.21+0.29*max(0.0,p.z+36.0));
            sand = mix(sand,surf,smoothstep(0.0,3.1,-p.z)*almanacView());
        }
        float contact = bell(sand);
        if (contact<0.015 || p.y>6.0) { continue; }
        vec2 channel = vec2(p.x-0.37*p.z,p.y+0.21*p.z);
        float f = noise2(channel*vec2(0.73,1.191)+vec2(0.33*cos(t),0.711*sin(t)));
        float fine = noise2(channel*vec2(4.19,3.711)+vec2(1.713*f+0.391*cos(3.0*t)));
        float high = bell((p.y-0.57)/(0.39+1.73*f));
        float v = high*contact*smoothstep(0.417,0.87,0.613*f+0.387*fine);
        v *= smoothstep(0.0,1.91,depth-d);
        sum += v*stepSize;
        glow += v*stepSize*(0.39+0.511*sat(p.y-0.73));
    }
    float scatter = 1.0-exp(-sum*(0.097+0.317*veil));
    vec3 mist = vec3(0.241,0.431,0.711)*(0.571+glow/max(0.001,sum));
    return mix(color,mist,scatter);
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    vec4 hit = columns(eye,ray,0.01,181.0);
    float z = waveDepth(eye,ray,hit.w);
    vec4 cliff = coastline(eye,ray,z);
    vec3 p = eye+ray*z;
    vec3 c = vec3(0.0);
    if (cliff.w<z) {
        float fog = 1.0-exp(-max(0.0,cliff.w-13.0)*(0.0047+0.011*veil));
        float fringe = fbm(vec2((eye.x+ray.x*cliff.w)*0.371+1.37,ray.y*39.71));
        float low = bell((eye.y+ray.y*cliff.w-0.197)*0.711)*(0.51+0.717*fringe);
        vec3 air = mix(vec3(0.107,0.231,0.371),vec3(0.211,0.357,0.517),low);
        return vec4(seaAir(eye,ray,mix(cliff.xyz,air,sat(fog+0.171*low)),cliff.w),cliff.w);
    }
    if (z<hit.w) { c = ocean(p,ray,z); }
    else if (z<181.0) { c = wetStone(p,hit.xyz,ray,z); }
    else { return vec4(heavens(ray),181.0); }
    float haze = 1.0-exp(-min(47.0,max(0.0,z-5.0))*(0.003+0.021*veil));
    c = mix(c,vec3(0.061,0.123,0.181),haze);
    vec3 distant = seaAir(eye,ray,c,z);
    if (z>75.0 && almanacView()>0.0) {
        float horizon = smoothstep(75.0,179.0,z)*almanacView();
        distant = mix(distant,heavens(ray),horizon);
    }
    return vec4(distant,z);
}

void main() { fragColor = draw(v_texCoord); }
