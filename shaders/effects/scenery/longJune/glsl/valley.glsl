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
uniform float wind;
uniform float bloom;
uniform float sunset;
uniform float motes;
uniform float focus;
uniform sampler2D mistTex;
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
    vec2 a = l-count*floor(l/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float flank(float v) { return step(0.0,v)*2.0-1.0; }
float pathX(float z) {
    float k = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
float soilAt(float x) { return 0.061*x+0.041*abs(x); }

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

vec3 shotEye() {
    float t = wave();
    float z = 10.0*fract(time)+0.327*(approach-0.5);
    return vec3(0.831*pathX(z)+0.203*(travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(altitude-0.59)+0.037*sin(t*3.0),z);
}
vec3 camera() {
    if (!rigChanged()) { return shotEye(); }
    vec3 eye = rigOrigin(shotEye(),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    float side = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    float forward = eye.z-shotEye().z;
    float reach = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    float floorY = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
float juneView() {
    float shift = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    float angle = max(length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    vec2 film = (uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.23);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*cos(2.0*t+0.5));
    vec2 yz = turn(vec2(film.y,0.954),0.081+0.019*sin(t+0.86));
    vec2 xz = turn(vec2(film.x,yz.y),0.103*(travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    vec3 axis = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0));
}
vec3 sun() { return normalize(vec3(-0.497,0.119+0.061*sunset,1.0)); }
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
// A shallow bank of billowing cloud above the glowing air layer.
// Integrate the lit faces and cooler shadow separately from the solar disk.
// A shallow bank of billowing cloud above the glowing air layer.
// Integrate the lit faces and cooler shadow separately from the solar disk.
vec3 skyColorAuthored(vec3 rd) {
    vec3 light = sun();
    float solar = length(rd-light);
    float h = rd.y/max(length(rd.xz),0.31);
    float x = atan(rd.x,rd.z);
    float t = wave();
    float warmth = 0.69+0.63*sunset;
    float halo = 1.0/(1.0+38.0*solar*solar);
    vec3 gold = vec3(2.63,1.097,0.451)*warmth;
    vec3 sky = mix(vec3(1.411,0.583,0.277),vec3(0.071,0.187,0.393),smoothstep(0.129,0.343,h));
    sky += gold*(0.471*halo+0.089*exp(-2.3*solar));
    if (h>0.109) {
        vec2 flow = vec2(0.049*sin(t),0.022*cos(t))*wind;
        vec2 coord = vec2(x,h)*vec2(0.61,1.181)+flow;
        vec4 high = clouds(coord);
        float upper = high.z+0.37*high.w;
        sky += vec3(0.217,0.153,0.131)*smoothstep(0.689,0.921,upper);
        float streak = h-0.247-0.067*x+0.011*sin(x*8.1-0.131)+0.041*(high.w-0.5);
        float altitudeBias = 0.049*bell((x+0.213)*8.31)+0.039*bell((x+0.591)*13.31);
        altitudeBias += 0.043*bell((x+0.087)*33.31)+0.028*bell((x+0.261)*39.131);
        altitudeBias += 0.061*(high.w-0.5)+0.043*(high.z-0.5);
        float tail = max(0.011,0.051+altitudeBias+0.017*(high.z-0.51));
        float bank = bell((streak-0.211*altitudeBias)/tail)*smoothstep(0.263,0.637,high.x+0.337*high.z);
        bank *= 0.281+0.819*bell((x+0.171)*5.671)+0.993*bell((x+0.553)*10.711)+0.61*bell((x-0.107)*11.431);
        bank = max(bank,0.651*bell((streak+0.063)*51.0)*smoothstep(0.191,0.561,high.z));
        bank = max(bank,0.509*bell((h-0.367-0.079*x+0.037*high.w)*52.0)*bell((x-0.481)*6.137));
        bank = sat(bank*smoothstep(0.157,0.207,h));
        if (bank>0.034) {
            float trans = 1.0;
            vec3 color = vec3(0.0);
            for (int j = 0; j<13; j++) {
                float u = float(j)*0.083333;
                vec3 p = vec3(coord+vec2(0.029*high.w,0.041*high.z)+0.067*u*vec2(x,h),0.193*u+0.019*cos(t));
                vec2 n = volumeAt(p);
                vec2 fine = volumeAt(p*4.91+vec3(0.217*n.x,0.163*high.z,0.037*sin(t)));
                float dens = n.x+0.637*(fine.x-0.5)+0.233*(high.w-0.5);
                float tau = 0.659*sat(smoothstep(0.673,0.937,dens+0.491*bank)*bank);
                if (tau>0.001) {
                    float direct = sat(0.491-0.343*n.y-0.171*fine.y-2.89*(dens-0.52)+0.337*(1.0-bank));
                    vec3 shade = mix(vec3(0.189,0.129,0.229),vec3(0.673,0.191,0.083),sat(halo*1.77));
                    vec3 lit = mix(shade,gold*(0.381+0.619*halo),sq(direct));
                    lit += halo*gold*0.17;
                    color += lit*tau*trans;
                    trans *= 1.0-tau;
                }
                if (trans<0.011) { break; }
            }
            sky = color+trans*sky+gold*(0.333+1.037*halo)*4.11*trans*sq(1.0-trans);
        }
    }
    return sky+vec3(9.71,8.03,5.173)*(1.0-smoothstep(0.015,0.019,solar));
}

vec3 skyDome(vec3 rd) {
    vec3 light = sun();
    float solar = length(rd - light);
    float horiz = length(rd.xz);
    float h = rd.y / max(horiz, 0.31);
    float t = wave();
    float warmth = 0.69 + 0.63 * sunset;
    float halo = 1.0 / (1.0 + 38.0 * solar * solar);
    vec3 gold = vec3(2.63, 1.097, 0.451) * warmth;
    float anti = smoothstep(0.05, 0.92, -dot(rd, light));
    vec3 horizonBase = mix(vec3(1.411, 0.583, 0.277), vec3(0.92, 0.52, 0.48), 0.48 * anti);
    vec3 zenithBase = mix(vec3(0.071, 0.187, 0.393), vec3(0.058, 0.145, 0.340), 0.35 * anti);
    vec3 sky = mix(horizonBase, zenithBase, smoothstep(0.129, 0.343, h));
    sky += gold * (0.471 * halo + 0.089 * exp(-2.3 * solar));
    if (rd.y > 0.06) {
        float el = max(0.04, rd.y);
        float tCloud = sqrt(196.0 * el * el + 29.0) - 14.0 * el;
        vec2 flow = vec2(0.049 * sin(t), 0.022 * cos(t)) * wind;
        vec2 shellUV = rd.xz * (tCloud * 0.19) + flow;
        vec4 high = clouds(shellUV);
        float upper = high.z + 0.37 * high.w;
        float zenithThin = 1.0 - 0.34 * smoothstep(0.55, 0.96, rd.y);
        vec3 wispTint = mix(vec3(0.217, 0.153, 0.131), vec3(0.255, 0.148, 0.172), 0.45 * anti);
        sky += wispTint * smoothstep(0.66, 0.92, upper) * smoothstep(0.07, 0.20, rd.y);
        float waveAz = 0.036 * rd.x + 0.024 * (rd.x * rd.z) - 0.018 * (rd.z * rd.z - rd.x * rd.x);
        float streak = h - 0.262 - waveAz + 0.042 * (high.w - 0.5);
        float tail = max(0.034, 0.066 + 0.046 * (high.w - 0.5) + 0.028 * (high.z - 0.5));
        float bandLow = bell(streak / tail) * smoothstep(0.24, 0.64, high.x + 0.34 * high.z);
        bandLow = max(bandLow, 0.56 * bell((streak + 0.060) * 34.0) * smoothstep(0.20, 0.58, high.z));
        float wispsUp = 0.54 * smoothstep(0.47, 0.81, 0.62 * high.x + 0.38 * high.z) * smoothstep(0.23, 0.54, rd.y) * zenithThin;
        float bank = sat(max(bandLow * smoothstep(0.148, 0.215, h), wispsUp) * (1.0 - 0.38 * smoothstep(0.76, 0.99, rd.y)));
        if (bank > 0.034) {
            float trans = 1.0;
            vec3 color = vec3(0.0);
            vec3 roseBounce = vec3(0.95, 0.46, 0.32) * warmth * anti * 0.24;
            for (int j = 0; j < 13; j++) {
                float u = float(j) * 0.083333;
                vec3 p = vec3(shellUV + vec2(0.029 * high.w, 0.041 * high.z) + rd.xz * (0.040 * u * tCloud), 0.193 * u + 0.019 * cos(t));
                vec2 n = volumeAt(p);
                vec2 fine = volumeAt(p * 4.91 + vec3(0.217 * n.x, 0.163 * high.z, 0.037 * sin(t)));
                float dens = n.x + 0.637 * (fine.x - 0.5) + 0.233 * (high.w - 0.5);
                float tau = 0.659 * sat(smoothstep(0.673, 0.937, dens + 0.491 * bank) * bank);
                if (tau > 0.001) {
                    float direct = sat(0.491 - 0.343 * n.y - 0.171 * fine.y - 2.89 * (dens - 0.52) + 0.337 * (1.0 - bank));
                    vec3 shade = mix(vec3(0.189, 0.129, 0.229), vec3(0.673, 0.191, 0.083), sat(halo * 1.77));
                    vec3 lit = mix(shade, gold * (0.381 + 0.619 * halo) + roseBounce, sq(direct));
                    lit += halo * gold * 0.17;
                    color += lit * tau * trans;
                    trans *= 1.0 - tau;
                }
                if (trans < 0.011) { break; }
            }
            sky = color + trans * sky + (gold * (0.333 + 1.037 * halo) + roseBounce * 0.55) * 4.11 * trans * sq(1.0 - trans);
        }
    }
    return sky + vec3(9.71, 8.03, 5.173) * (1.0 - smoothstep(0.015, 0.019, solar));
}

vec3 skyColor(vec3 rd) {
    float w = 1.0;
    if (rigChanged()) {
        float absX = abs(rd.x) / max(0.001, rd.z);
        float coneW = smoothstep(0.35, 0.72, rd.z) * (1.0 - smoothstep(0.85, 1.32, absX)) * (1.0 - smoothstep(0.42, 0.72, rd.y));
        w = mix(1.0, coneW, juneView());
    }
    vec3 auth = vec3(0.0);
    if (w > 0.0001) { auth = skyColorAuthored(rd); }
    if (w >= 0.9999) { return auth; }
    vec3 dome = skyDome(rd);
    if (w <= 0.0001) { return dome; }
    return mix(dome, auth, w);
}

vec2 slab(vec2 span, float norm, float d) {
    if (abs(d)<0.000001) {
        if (norm<0.0) { return vec2(301.0,0.0); }
        return span;
    }
    if (d<0.0) { return vec2(max(span.x,norm/d),span.y); }
    return vec2(span.x,min(span.y,norm/d));
}

vec2 boxSpan(vec3 ro, vec3 rd, vec3 ext) {
    vec3 inv = vec3(1.0)/max(abs(rd),vec3(0.000001));
    vec3 center = -ro*mix(vec3(-1.0),vec3(1.0),step(vec3(0.0),rd))*inv;
    vec3 size = ext*inv;
    vec3 nearT = center-size;
    vec3 farT = center+size;
    return vec2(max(max(nearT.x,nearT.y),nearT.z),min(min(farT.x,farT.y),farT.z));
}

vec2 attic(vec3 ro, vec3 rd, vec3 ext, float k) {
    vec2 span = boxSpan(ro,rd,ext);
    span = slab(span,ext.y-ro.y-k*ro.z,rd.y+k*rd.z);
    return slab(span,ext.y-ro.y+k*ro.z,rd.y-k*rd.z);
}
vec3 stone(vec3 p, vec3 ext, float slope, float wing) {
    bool west = (abs(abs(p.x)-ext.x)<abs(abs(p.z)-ext.z));
    float u = p.x;
    float width = ext.x;
    float exposure = 0.079;
    float top = ext.y-slope*abs(p.z)-p.y;
    if (west) { u = p.z; width = ext.z; exposure = 0.966; }
    float h = p.y+ext.y;
    vec2 pt = vec2(u,h);
    float grit = noise2(pt*139.0+vec2(wing));
    float row = h*19.713+0.157*grit;
    float seed = hashCell(ivec2(vec2(floor(row),wing)));
    vec2 q = vec2(u*(7.091+5.71*seed)+0.177*grit+seed*4.83,row);
    vec2 joint = abs(fract(q)-vec2(0.5));
    float mortar = smoothstep(0.377,0.5,max(joint.x,joint.y));
    float masonry = 0.68+0.43*hashCell(ivec2(floor(q)))+0.33*grit-0.27*mortar;
    vec3 brick = vec3(0.646,0.477,0.321)*masonry;
    brick *= 0.59+0.59*noise2(pt*4.37);
    brick *= (1.0-0.379*bell((width-abs(u))*23.0))*(0.61+0.39*smoothstep(0.11,0.47,h));
    float bay = 0.677;
    if (wing>0.5) { bay = 0.821; }
    float paneX = (fract(u/bay+0.5)-0.5)*bay;
    float paneY = h-0.709;
    if (wing<0.5 && h>1.091) { paneY = h-1.581; }
    if (west && wing<0.5) { paneY = h-1.641; }
    if (wing<3.5 && abs(u)<width-0.193 && top>0.071) {
        if (abs(paneX)<0.173 && abs(paneY)<0.18) {
            brick *= 1.28;
            if (abs(paneX)<0.139 && abs(paneY)<0.147) {
                brick = vec3(0.123,0.136,0.123)*(0.793+0.227*cos(189.0*h));
                if (abs(paneX)<0.081) {
                    brick = vec3(0.427,0.319,0.213)*(0.147+0.437*smoothstep(0.021,0.069,paneX));
                    float returnX = paneX-0.021;
                    if (abs(returnX)<0.067 && abs(paneY)<0.133) {
                        brick = vec3(0.02,0.023,0.029);
                        if (abs(returnX)>0.009 && abs(paneY)>0.011) {
                            brick += vec3(0.179,0.163,0.171)*smoothstep(0.27,0.916,grit+0.7*paneY);
                        }
                    }
                }
            }
        }
    }
    if (wing>3.5) { return brick*vec3(0.86,0.719,0.651)*(exposure+0.37); }
    float shade = smoothstep(0.043,0.181+0.061*grit,top);
    vec3 sun = vec3(1.293,0.841,0.397)*(0.58+0.65*sunset);
    vec3 col = brick*(vec3(0.207,0.249,0.334)+sun*exposure*shade);
    return col*(0.63+0.37*shade);
}

vec3 roof(vec3 p, vec3 e, float k) {
    vec2 uv = vec2(p.x*26.191,abs(p.z)*11.317);
    vec2 grid = fract(uv);
    float grain = hashCell(ivec2(floor(uv)));
    float roundTile = pow(sat(1.0-abs(2.0*grid.x-1.0)),0.661);
    float seam = smoothstep(0.0,0.143,grid.y);
    float ridge = bell(p.z*21.0)+bell((abs(p.x)-e.x)*34.0);
    float tone = 0.207+0.493*roundTile+0.109*ridge+0.253*seam;
    if (p.y<e.y-k*abs(p.z)-0.003) { tone *= 0.291; }
    vec3 clay = mix(vec3(0.131,0.081,0.071),vec3(0.367,0.211,0.149),grain);
    return clay*tone*vec3(1.13,1.02,1.041)+vec3(0.077,0.066,0.067)*ridge;
}

// Clip away the hollow below the tiles. A ray approaching from
// beneath an overhang meets the far boundary of that hollow.
float soffit(vec3 ro, vec3 rd, vec3 e, float pitch, vec2 shell) {
    float h = e.y-0.077-ro.y;
    vec2 gap = slab(shell,h-pitch*ro.z,rd.y+pitch*rd.z);
    gap = slab(gap,h+pitch*ro.z,rd.y-pitch*rd.z);
    float startT = max(0.0,shell.x);
    if (gap.x<gap.y && gap.y>startT) {
        if (gap.x>startT) { return gap.x; }
        if (gap.y<shell.y) { return gap.y; }
        return -1.0;
    }
    return shell.y;
}

// The tile cap and the masonry underneath share pitch and ridge,
// but the cap projects beyond the walls and has its own underside.
vec4 lodge(vec3 origin, vec3 rd, vec4 hit, vec3 center, vec3 extent, float pitch, float wing) {
    vec3 ro = origin-center;
    vec2 w = attic(ro,rd,extent,pitch);
    vec4 best = hit;
    float wallT = w.x;
    if (wallT<=0.0) { wallT = w.y; }
    if (w.x<w.y && wallT>0.0 && wallT<best.a) {
        best = vec4(stone(ro+rd*wallT,extent,pitch,wing),wallT);
    }
    vec3 e = extent+vec3(0.083,0.063,0.081);
    if (wing>3.5) { e = extent+vec3(0.019,0.033,0.019); }
    vec2 r = attic(ro,rd,e,pitch);
    if (r.x<r.y && r.y>0.0 && r.x<best.a) {
        vec3 p = ro+rd*r.x;
        if (r.x>0.0 && p.y>e.y-pitch*abs(p.z)-0.077) {
            best = vec4(roof(p,e,pitch),r.x);
        } else if (juneView()>0.0) {
            float tileT = soffit(ro,rd,e,pitch,r);
            if (tileT>0.0 && tileT<best.a) {
                vec3 underside = ro+rd*tileT;
                // Keep the authored silhouette, extending under the eaves from the lip.
                vec2 inset = (e.xz-abs(underside.xz))/(e.xz-extent.xz);
                if (r.x<=0.0 || min(inset.x,inset.y)<juneView()) {
                    best = vec4(roof(underside,e,pitch),tileT);
                }
            }
        }
    }
    return best;
}

vec4 joinery(vec3 ro, vec3 rd, vec4 old, vec3 center, vec3 ext, vec3 color) {
    vec2 span = boxSpan(ro-center,rd,ext);
    float frameT = span.x;
    if (frameT<=0.0) { frameT = span.y; }
    if (span.x>span.y || frameT<=0.0 || frameT>old.a) { return old; }
    vec3 p = ro+frameT*rd-center;
    float side = smoothstep(ext.x-0.009,ext.x,abs(p.x));
    float dirt = noise2(p.xy*139.11+vec2(center.x));
    return vec4(color*(0.611+0.409*dirt+0.561*side+0.149*cos(p.y*193.31)),frameT);
}

vec4 villa(vec3 eye, vec3 ray, vec4 back) {
    vec3 p = eye-vec3(16.107,5.477,29.61);
    vec2 loc = turn(p.xz,-0.193);
    vec2 aim = turn(ray.xz,-0.193);
    vec3 origin = vec3(loc.x,p.y,loc.y);
    vec3 rd = vec3(aim.x,ray.y,aim.y);
    vec2 limits = boxSpan(origin-vec3(0.44,0.87,-0.41),rd,vec3(2.23,1.39,1.5));
    if (limits.x>limits.y || limits.y<=0.0 || limits.x>=back.a) { return back; }
    vec4 result = lodge(origin,rd,back,vec3(0.0,0.821,0.0),vec3(1.687,1.121,0.983),0.411,0.0);
    result = lodge(origin,rd,result,vec3(1.583,0.384,-0.831),vec3(0.983,0.821,0.971),0.337,1.0);
    result = lodge(origin,rd,result,vec3(-0.813,1.893,0.139),vec3(0.073,0.31,0.067),0.0,4.0);
    result = lodge(origin,rd,result,vec3(0.211,0.081,-1.261),vec3(1.033,0.479,0.173),0.319,4.0);
    for (int j = -2; j<=2; j++) {
        vec3 c = vec3(float(j)*0.433,0.211,-1.671);
        result = joinery(origin,rd,result,c,vec3(0.043,0.449,0.051),vec3(0.423,0.319,0.23));
    }
    result = joinery(origin,rd,result,vec3(0.0,0.711,-1.321),vec3(1.057,0.067,0.567),vec3(0.219,0.063,0.051));
    return result;
}

float groundLine(float x) {
    return 0.051+0.141*sin(2.31*x-0.17)+0.013*sin(5.1*x+0.3);
}

float groundLineDome(float az) {
    return 0.0764
        + 0.0264 * sin(az) - 0.0260 * cos(az)
        + 0.0606 * sin(2.0 * az) - 0.0145 * cos(2.0 * az)
        + 0.0190 * sin(3.0 * az) - 0.0126 * cos(3.0 * az)
        + 0.0538 * sin(4.0 * az) + 0.0004 * cos(4.0 * az);
}

vec3 valleyAuthored(vec3 eye, vec3 ray) {
    vec2 s = ray.xy/max(0.001,abs(ray.z));
    vec2 uv = s+eye.xy/29.61;
    float below = groundLine(uv.x)-uv.y;
    float solar = length(ray-sun());
    vec3 gold = vec3(2.83,1.211,0.31);
    vec3 sky = vec3(0.0);
    if (below<=0.0) {
        bool covered = false;
        if (s.y<0.177) {
            for (int j = 0; j<4; j++) {
                float k = 3.0-float(j);
                float x = 3.1*(s.x+eye.x/(337.0-68.0*k))+11.71*k;
                float top = 0.031+0.139*fbm(vec2(x,1.71))-0.043*k;
                float drop = top-s.y;
                if (drop>0.0) {
                    vec2 q = vec2(7.14*x,drop*89.0+3.2*x);
                    float crop = fbm(q+vec2(noise2(q*0.41)));
                    float lite = 0.227+0.77*crop;
                    float terraces = 0.53+0.39*sin(24.1*crop+q.x+1.73*drop);
                    vec3 ridge = mix(vec3(0.119,0.117,0.169),vec3(0.204,0.193,0.051)*lite,0.289*k);
                    ridge *= (0.83+0.337*lite)*(0.991-0.201*k*terraces);
                    sky = ridge+vec3(0.517,0.297,0.181)*(0.48+drop*4.73)*exp(-0.59*k);
                    sky += gold*exp(-5.83*solar)*0.237;
                    covered = true;
                    break;
                }
            }
        }
        if (!covered) { sky = skyColor(ray); }
    } else {
        vec2 q = vec2(uv.x*7.8,below*34.0);
        float furrow = fbm(q+vec2(0.45*sin(3.14*uv.x)));
        float swath = fbm(uv*vec2(11.0,36.0)+0.211*q);
        float fine = noise2(uv*vec2(431.0,537.0));
        float stems = noise2(uv*vec2(271.0,133.1));
        float red = smoothstep(0.491,0.779,swath+0.473*fine-0.137*furrow);
        float islands = noise2(vec2(4.73*q.x+1.69*furrow,1.17*q.y+0.871*swath));
        red *= smoothstep(0.019,0.091,below+0.053*(islands-0.51));
        red *= smoothstep(0.21,0.69,islands+0.33*fine);
        float lit = (0.037+1.33*sq(stems)+0.531*fine)*(0.511+0.733*swath);
        sky = mix(vec3(0.619,0.291,0.047),vec3(0.067,0.097,0.007),smoothstep(0.3,0.759,furrow));
        sky = mix(sky,vec3(1.97,0.021,0.003)*(0.163+1.176*stems),red);
        sky *= lit;
        sky += vec3(0.119,0.079,0.019)*sq(fine);
        sky *= 1.0-0.679*bell((uv.y-0.101-0.131*uv.x-0.016*furrow)*51.0);
        float white = smoothstep(0.84,0.931,fine)*smoothstep(0.49,0.717,furrow);
        sky += vec3(1.793,1.163,0.6)*white;
        float lane = below-0.047-0.008*sin(uv.x*7.1)+0.005*furrow;
        sky *= 1.0-0.779*bell(lane*81.0)-0.176*bell(below*43.0);
        sky += gold*exp(-6.61*solar)*0.17;
    }
    if (ray.z>0.0 && uv.x>0.377 && uv.x<0.727 && uv.y>0.091 && uv.y<0.34) {
        vec4 estate = villa(eye,ray,vec4(sky,150.0));
        if (estate.a<149.0 && below<0.011+0.021*noise2(uv*231.1)) {
            sky = estate.rgb*vec3(1.311,1.013,0.81)+vec3(0.011,0.009,0.007);
        }
    }
    for (int i = 0; i < 12; i++) {
        float k = float(i);
        float a = hashCell(ivec2(vec2(k, 61.0)));
        float x = 0.101 + 0.024 * k + 0.00191 * k * k + 0.021 * a;
        if (i > 8) { x += 0.203; }
        float h = 0.043 + 0.139 * x + 0.021 * a;
        vec2 tree = (uv - vec2(x, groundLine(x) - 0.007)) / h;
        if (abs(tree.x) > 0.17 || tree.y < -0.051 || tree.y > 1.16) { continue; }
        float leaf = fbm(tree * vec2(39.0, 31.0));
        float r = length(vec2(10.33 * tree.x + 0.18 * (tree.y - 0.61), 2.21 * (tree.y - 0.58)));
        if (abs(tree.x) < 0.017 && tree.y < 0.32) { sky = vec3(0.037, 0.019, 0.004); }
        if (r + 0.31 * tree.y < 0.91 + 0.61 * leaf) {
            sky = vec3(0.026, 0.036, 0.005) * (0.34 + leaf) + vec3(0.38, 0.24, 0.015) * sq(leaf) * sat(-9.0 * tree.x);
        }
    }
    if (below > -0.071 && below < 0.14) {
        float grove = uv.x * 13.71;
        float a = hashCell(ivec2(vec2(floor(grove), 6.1)));
        float b = hashCell(ivec2(vec2(floor(grove),71.1)));
        float h = 0.013 + 0.016 * b;
        float x = (floor(grove) + 0.5) / 13.71;
        vec2 q = vec2(uv.x - x, uv.y - groundLine(x) + 0.087 * (1.0 - a)) / h;
        float foliage = fbm(q * 7.1);
        float d = length(q * vec2(0.93, 1.26));
        if (a > 0.17 && abs(q.x) < 0.071 && q.y < -0.29 && q.y > -1.17) { sky *= 0.47; }
        if (d < 0.43 + 1.033 * foliage && a > 0.17) {
            sky = vec3(0.143, 0.177, 0.079) * (0.24 + foliage) * sat(0.46 + q.y - q.x);
            sky += vec3(0.639, 0.419, 0.179) * sq(foliage) * sat(-q.x + 0.63);
        }
    }
    return sky;
}

vec3 valleyDome(vec3 eye, vec3 ray) {
    float aCyl = dot(ray.xz, ray.xz);
    if (aCyl < 0.00001 && ray.y >= 0.0) {
        return skyColor(ray);
    }
    float horiz = sqrt(max(0.000001, aCyl));
    float rEye2 = dot(eye.xz, eye.xz);
    float bCyl = dot(eye.xz, ray.xz);
    float midRad = 54.0;
    vec2 uXZ = vec2(0.0, 1.0);
    if (aCyl > 0.00001) { uXZ = ray.xz / horiz; }
    float qy = ray.y / max(horiz, 0.22);
    float discMid = bCyl * bCyl - aCyl * (rEye2 - midRad * midRad);
    if (aCyl > 0.00001 && discMid > 0.0) {
        float dMid = (-bCyl + sqrt(discMid)) / aCyl;
        if (dMid > 1.0) {
            vec2 hitXZ = eye.xz + ray.xz * dMid;
            uXZ = hitXZ / sqrt(max(0.000001, dot(hitXZ, hitXZ)));
            qy = (eye.y + ray.y * dMid) / midRad;
        }
    }
    if (qy > 0.36 && ray.y > 0.28) {
        return skyColor(ray);
    }
    float az = atan(uXZ.x, uXZ.y);
    float turnU = az * 0.15915494309;
    float crestY = groundLineDome(az);
    float below = crestY - qy;
    float solar = length(ray - sun());
    vec3 gold = vec3(2.83, 1.211, 0.31);
    vec3 sky = vec3(0.0);

    if (below <= 0.0) {
        bool covered = false;
        if (aCyl > 0.00001 && ray.y < 0.24) {
            float invACyl = 1.0 / aCyl;
            for (int j = 0; j < 4; j++) {
                float k = 3.0 - float(j);
                float rad = 337.0 - 68.0 * k;
                float disc = bCyl * bCyl - aCyl * (rEye2 - rad * rad);
                if (disc <= 0.0) { continue; }
                float dHit = (-bCyl + sqrt(disc)) * invACyl;
                if (dHit <= 1.0) { continue; }
                vec2 hXZ = eye.xz + ray.xz * dHit;
                vec2 hU = hXZ / sqrt(max(0.000001, dot(hXZ, hXZ)));
                float hAz = atan(hU.x, hU.y);
                float hTurn = hAz * 0.15915494309;
                float hQy = (eye.y + ray.y * dHit) / rad;
                vec4 cRidge = clouds(vec2(3.0 * hTurn + 0.17 * k, 0.23 * k + 0.11));
                float top = 0.036 + 0.132 * (0.65 * cRidge.x + 0.35 * cRidge.y) + 0.014 * sin(2.0 * hAz + 1.3 * k) + 0.009 * cos(3.0 * hAz - 0.9 * k) - 0.043 * k;
                float drop = top - hQy;
                if (drop > 0.0) {
                    vec4 cCrop = clouds(vec2(14.0 * hTurn + 0.31 * k, drop * 9.5 + 0.27 * k));
                    vec4 cTex = clouds(vec2(28.0 * hTurn + 0.19 * k, drop * 18.0 + 0.41 * cCrop.x));
                    float crop = 0.62 * cCrop.x + 0.38 * cTex.z;
                    float lite = 0.227 + 0.77 * crop;
                    float terraces = 0.53 + 0.39 * sin(24.1 * crop + 18.0 * hAz + 1.73 * drop);
                    vec3 ridge = mix(vec3(0.119, 0.117, 0.169), vec3(0.204, 0.193, 0.051) * lite, 0.289 * k);
                    ridge *= (0.83 + 0.337 * lite) * (0.991 - 0.201 * k * terraces);
                    sky = ridge + vec3(0.517, 0.297, 0.181) * (0.48 + drop * 4.73) * exp(-0.59 * k);
                    sky += gold * exp(-5.83 * solar) * 0.237;
                    covered = true;
                    break;
                }
            }
        }
        if (!covered) { sky = skyColor(ray); }
    } else {
        float b = min(below, 0.75);
        vec4 cFurrow = clouds(vec2(6.0 * turnU + 0.03 * sin(2.0 * az), b * 4.2 + 0.13));
        vec4 cSwath = clouds(vec2(10.0 * turnU + 0.04 * cFurrow.x, b * 6.5 + 0.07 * cFurrow.y));
        vec4 cFine = clouds(vec2(48.0 * turnU, b * 28.0 + 0.31));
        vec4 cIsle = clouds(vec2(18.0 * turnU + 0.08 * cFurrow.x, b * 11.0 + 0.06 * cSwath.y));
        float furrow = 0.68 * cFurrow.x + 0.32 * cFurrow.z;
        float swath = 0.64 * cSwath.y + 0.36 * cSwath.z;
        float fine = cFine.w;
        float stems = cFine.z;
        float islands = 0.60 * cIsle.x + 0.40 * cIsle.w;
        float red = smoothstep(0.485, 0.775, swath + 0.465 * fine - 0.135 * furrow);
        red *= smoothstep(0.019, 0.091, b + 0.053 * (islands - 0.51));
        red *= smoothstep(0.21, 0.69, islands + 0.33 * fine);
        float lit = (0.037 + 1.33 * sq(stems) + 0.531 * fine) * (0.511 + 0.733 * swath);
        sky = mix(vec3(0.619, 0.291, 0.047), vec3(0.067, 0.097, 0.007), smoothstep(0.3, 0.759, furrow));
        sky = mix(sky, vec3(1.97, 0.021, 0.003) * (0.163 + 1.176 * stems), red);
        sky *= lit;
        sky += vec3(0.119, 0.079, 0.019) * sq(fine);
        float contour = b - 0.085 - 0.018 * sin(2.0 * az - 0.4) - 0.015 * furrow;
        sky *= 1.0 - 0.62 * bell(contour * 46.0);
        float white = smoothstep(0.84, 0.931, fine) * smoothstep(0.49, 0.717, furrow);
        sky += vec3(1.793, 1.163, 0.6) * white;
        float lane = b - 0.047 - 0.009 * sin(3.0 * az - 0.4) - 0.005 * cos(5.0 * az + 0.7) + 0.006 * furrow;
        sky *= 1.0 - 0.75 * bell(lane * 76.0) - 0.176 * bell(b * 43.0);
        sky += gold * exp(-6.61 * solar) * 0.17;
    }

    // Real 3D hilltop villa without projected ray.z/uv rectangle or groundLine clipping.
    // Footing rests at y = 5.04..5.24 around (16.107, 5.477, 29.61); terrain depth occlusion stays intact.
    vec3 toV = vec3(16.107, 6.3, 29.61) - eye;
    float tV = dot(toV, ray);
    if (tV > 0.5) {
        vec3 perpV = toV - ray * tV;
        if (dot(perpV, perpV) < 28.0) {
            vec4 estate = villa(eye, ray, vec4(sky, 150.0));
            if (estate.a < 149.0) {
                vec3 vHit = eye + ray * estate.a;
                float foot = smoothstep(5.02, 5.20, vHit.y);
                vec3 vCol = estate.rgb * vec3(1.311, 1.013, 0.81) + vec3(0.011, 0.009, 0.007);
                sky = mix(sky, vCol, foot);
            }
        }
    }

    // 360-degree Italian cypress clusters along the hilltop crests (circular angular distance -> 0 seam).
    for (int i = 0; i < 20; i++) {
        float k = float(i);
        vec4 cs = clouds(vec2((k + 0.5) * 0.05, 0.61));
        float a = cs.x;
        float cAz = 0.0;
        float h = 0.075 + 0.055 * a;
        if (i < 11) {
            cAz = 0.105 + 0.025 * k + 0.0018 * k * k + 0.018 * a;
            if (i > 8) { cAz += 0.155; }
            h = 0.046 + 0.128 * cAz + 0.020 * a;
        } else if (i < 14) {
            float m = float(i - 11);
            cAz = 1.24 + 0.135 * m + 0.03 * a;
            h = 0.068 + 0.036 * a;
        } else if (i < 17) {
            float m = float(i - 14);
            cAz = 2.16 + 0.125 * m + 0.025 * a;
            h = 0.074 + 0.034 * a;
        } else {
            float m = float(i - 17);
            cAz = -2.56 + 0.155 * m + 0.03 * a;
            h = 0.088 + 0.038 * a;
        }
        float dAz = atan(sin(az - cAz), cos(az - cAz));
        vec2 tree = vec2(dAz, qy - groundLineDome(cAz) + 0.007) / h;
        if (abs(tree.x) > 0.17 || tree.y < -0.051 || tree.y > 1.16) { continue; }
        float leaf = 0.62 * clouds(tree * vec2(0.85, 0.72) + vec2(0.13 * k, 0.0)).z + 0.38 * clouds(tree * vec2(2.1, 1.8)).w;
        float r = length(vec2(10.33 * tree.x + 0.18 * (tree.y - 0.61), 2.21 * (tree.y - 0.58)));
        if (abs(tree.x) < 0.017 && tree.y < 0.32) { sky = vec3(0.037, 0.019, 0.004); }
        if (r + 0.31 * tree.y < 0.91 + 0.61 * leaf) {
            sky = vec3(0.026, 0.036, 0.005) * (0.34 + leaf) + vec3(0.38, 0.24, 0.015) * sq(leaf) * sat(-9.0 * tree.x);
        }
    }

    // 360-degree olive/oak hillside grove with exact 84-slot wrap across 180 degrees.
    if (below > -0.071 && below < 0.14) {
        float gBase = floor((turnU + 0.5) * 84.0);
        for (int dg = -1; dg <= 1; dg++) {
            float gIdx = gBase + float(dg);
            float slot = gIdx - 84.0 * floor(gIdx / 84.0);
            vec4 gs = clouds(vec2((slot + 0.5) * 0.0119047619, 0.37));
            float a = gs.x;
            if (a <= 0.17) { continue; }
            float b = gs.y;
            float h = 0.013 + 0.016 * b;
            float slotAz = ((slot + 0.5) * 0.0119047619 - 0.5) * 6.28318530718;
            float dAz = atan(sin(az - slotAz), cos(az - slotAz));
            vec2 q = vec2(dAz, qy - groundLineDome(slotAz) + 0.087 * (1.0 - a)) / h;
            if (abs(q.x) > 1.75 || abs(q.y) > 1.55) { continue; }
            float foliage = 0.64 * clouds(q * 0.28 + vec2(slot * 0.037, 0.17)).z + 0.36 * clouds(q * 0.71).w;
            float d = length(q * vec2(0.93, 1.26));
            if (abs(q.x) < 0.071 && q.y < -0.29 && q.y > -1.17) { sky *= 0.47; }
            if (d < 0.43 + 1.033 * foliage) {
                sky = vec3(0.143, 0.177, 0.079) * (0.24 + foliage) * sat(0.46 + q.y - q.x);
                sky += vec3(0.639, 0.419, 0.179) * sq(foliage) * sat(-q.x + 0.63);
            }
        }
    }
    return sky;
}

vec3 valley(vec3 eye, vec3 ray) {
    float authoredW = 1.0;
    if (rigChanged()) {
        float absX = abs(ray.x) / max(0.001, ray.z);
        float xOk = smoothstep(0.35, 0.72, ray.z) * (1.0 - smoothstep(0.85, 1.32, absX));
        float yOk = 1.0 - smoothstep(0.42, 0.72, ray.y);
        float eyeOk = 1.0 - smoothstep(0.9, 3.2, length(eye - vec3(0.0, 1.0, 0.0)));
        authoredW = mix(1.0, xOk * yOk * eyeOk, juneView());
    }
    vec3 auth = vec3(0.0);
    if (authoredW > 0.0001) { auth = valleyAuthored(eye, ray); }
    if (authoredW >= 0.9999) { return auth; }
    vec3 dome = valleyDome(eye, ray);
    if (authoredW <= 0.0001) { return dome; }
    return mix(dome, auth, authoredW);
}

vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float offset = (eye.y-soilAt(eye.x))/max(0.001,0.061*ray.x-ray.y);
    float slope = 0.061+0.041*flank(eye.x+ray.x*offset);
    float d = min(91.0,(eye.y-slope*eye.x)/max(0.001,slope*ray.x-ray.y));
    // The meadow is the upper envelope of two planes. A low grazing
    // ray can cross the lane before meeting the opposite bank.
    if (rigChanged()) {
        float left = (eye.y-0.020*eye.x)/max(0.00001,0.020*ray.x-ray.y);
        float right = (eye.y-0.102*eye.x)/max(0.00001,0.102*ray.x-ray.y);
        d = mix(d,min(91.0,min(left,right)),juneView());
    }
    vec3 color = vec3(0.0);
    if (d>5.731) {
        vec3 local = vec3(eye.x,eye.y+0.03*cos(wave()),eye.z-shotEye().z);
        color = valley(local,ray);
    }
    if (d<13.37) {
        vec3 p = eye+ray*d;
        float cut = p.x-pathX(p.z);
        vec2 coord = vec2(p.x,p.z)*0.1;
        vec4 bed = clouds(2.0*coord);
        vec4 moss = clouds(5.0*coord);
        vec4 grit = clouds(17.0*coord);
        float width = abs(cut)+0.093*(bed.z-0.5)+0.123*(moss.x-0.5);
        float rut = smoothstep(0.09,0.253,width);
        float rub = sat(0.49+1.51*(grit.w-0.53)+1.13*(moss.w-0.51)+0.93*(bed.z-0.5));
        float swale = smoothstep(0.433,0.713,bed.y+0.391*(moss.z-0.33));
        vec3 earth = vec3(0.133,0.057,0.019)*(0.327+0.97*rub+0.991*sq(grit.x));
        earth += vec3(0.371,0.171,0.073)*bell((grit.z-0.73)*19.1);
        vec3 grass = mix(vec3(0.023,0.041,0.004),vec3(0.211,0.173,0.029),swale);
        grass *= (0.13+0.641*rub+0.831*sq(grit.w))*(0.431+0.813*bed.w);
        vec3 path = mix(earth,grass,sat(rut+0.253*rub));
        float dapple = smoothstep(0.367,0.647,bed.x+0.24*(moss.z-0.43));
        path *= 0.231+dapple*(0.34+1.341*rub);
        color = mix(path,color,smoothstep(5.731,13.37,d));
    }
    return vec4(color,d);
}

void main() { fragColor = draw(v_texCoord); }
