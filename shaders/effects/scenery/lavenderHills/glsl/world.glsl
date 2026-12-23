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
uniform float lavender;
uniform float sunlight;
uniform float breeze;
uniform float haze;
uniform float warmth;
uniform sampler2D bushesTex;
uniform sampler2D depthTex;
uniform sampler2D landTex;
uniform sampler2D airTex;
uniform sampler2D mistTex;
uniform sampler2D pastureTex;
uniform sampler2D coverTex;
in vec2 v_texCoord;
out vec4 fragColor;

// Direct3D writes out every loop whose length it can work out, with all that
// the loop calls. So the loops start at a zero that no compiler knows.
int loopStart() { return resolution.x<0.0 ? 1 : 0; }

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
    for (int i = loopStart(); i < 6; i++) {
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

float ribbon(float z) {
    float a = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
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

vec3 rail() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = ribbon(z)+0.473+2.791*(drift-0.5)+0.161*sin(2.0*t);
    float y = 1.577+0.976*(altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
vec3 shotAxis(vec3 a) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    return vec3(xz.x,a.y,xz.y);
}

vec3 camera() {
    vec3 eye = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)), 3.2);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.62,1.51,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.21*resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    vec2 yz = turn(vec2(p.y,1.046-0.179*tall),0.071+0.071*(altitude-0.48)+0.011*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(drift-0.5));
    vec3 ray = normalize(vec3(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3(1.0,0.0,0.0)), shotAxis(vec3(0.0,1.0,0.0)), shotAxis(vec3(0.0,0.0,1.0)));
}

vec3 mas() {
    float a = cp(rail().z);
    return vec3(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
float columnOffset() {
    if (!rigChanged()) { return 0.0; }
    float x = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
float anchor() {
    // The cache follows the view. Its origin moves by whole plant rows.
    float row = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    float z = viewRay(vec2(0.5)).z;
    float share = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
vec4 fieldAt(vec2 p) {
    vec2 q = clamp(vec2(p.x*32.0+575.5-columnOffset(),p.y*32.0-anchor()-0.5),vec2(0.0),vec2(1150.999,766.999));
    ivec2 a = ivec2(q);
    vec2 u = fract(q);
    vec4 c = mix(texelFetch(landTex,a,0),texelFetch(landTex,a+ivec2(1,0),0),u.x);
    vec4 b = mix(texelFetch(landTex,a+ivec2(0,1),0),texelFetch(landTex,a+ivec2(1),0),u.x);
    return mix(c,b,u.y);
}
vec4 clouds(vec2 p) {
    vec2 uv = fract(p)*512.0-vec2(0.5);
    ivec2 a = (ivec2(floor(uv))+ivec2(512))%ivec2(512);
    ivec2 b = (a+ivec2(1))%ivec2(512);
    vec4 x = texelFetch(mistTex,a,0);
    vec4 y = texelFetch(mistTex,ivec2(b.x,a.y),0);
    vec4 z = texelFetch(mistTex,ivec2(a.x,b.y),0);
    vec4 w = texelFetch(mistTex,b,0);
    vec2 f = fract(uv);
    return mix(mix(x,y,f.x),mix(z,w,f.x),f.y);
}

// Integrate the scattering and transmission separately. The fine
// cirrus, sun halo, ridges and tree line stay on the main ray grid.
vec4 scatterAt(vec2 uv) {
    ivec2 dim = ivec2(textureSize(airTex,0));
    vec2 st = max(uv*vec2(dim)-vec2(0.5),vec2(0.0));
    ivec2 i = ivec2(st);
    ivec2 j = min(i+ivec2(1),dim-ivec2(1));
    vec4 a = mix(texelFetch(airTex,i,0),texelFetch(airTex,ivec2(j.x,i.y),0),fract(st.x));
    vec4 b = mix(texelFetch(airTex,ivec2(i.x,j.y),0),texelFetch(airTex,j,0),fract(st.x));
    return mix(a,b,fract(st.y));
}

// Forward scattering around a sunset just beyond the edge of the frame.
vec3 skyLayer(vec3 rd, vec2 uv, float x) {
    float light = 0.58+0.65*sunlight;
    float t = wave();
    vec3 sun = normalize(vec3(-0.866,0.163,0.726));
    float cosine = sat(dot(rd,sun));
    float g = 0.68;
    float phase = (1.0-g*g)/(12.566*pow(max(0.0001,1.0+g*g-2.0*g*cosine),1.5));
    float h = rd.y/ max(0.35,length(rd.xz));
    vec3 low = mix(vec3(0.573,0.413,0.436),vec3(1.673,0.831,0.411)*light,sat(cosine*1.27));
    vec3 top = mix(vec3(0.126,0.209,0.371),vec3(0.471,0.392,0.461),cosine);
    vec3 sky = mix(low,top,smoothstep(0.057,0.417,h));
    sky += vec3(1.433,0.969,0.511)*phase*light;
    if (h>0.047) {
        vec2 wind = vec2(0.043*sin(t),0.021*cos(t))*breeze;
        vec2 coord = vec2(x,h)*vec2(0.697,1.471);
        vec4 cirrus = clouds(coord*0.813+wind);
        if (rd.y>0.761) {
            cirrus = mix(cirrus,clouds(rd.xz*0.83+wind),smoothstep(0.761,0.953,rd.y));
        }
        sky += vec3(0.211,0.173,0.171)*(cirrus.z-0.43+0.46*(cirrus.w-0.5));
        vec4 cloud = scatterAt(uv);
        sky = cloud.rgb+sky*cloud.a;
    }
    if (h<0.169) {
        vec2 p = vec2(x,h);
        for (int i = loopStart(); i<4; i++) {
            float k = float(i);
            vec4 ripple = clouds(vec2(0.176*x,0.329*k+0.318));
            float edge = 0.064-0.027*k+0.022*cos(x*4.677-2.961*k+2.67);
            edge += 0.053*(ripple.z-0.5)+0.029*(ripple.w-0.5);
            vec4 rock = clouds(p*vec2(2.157,3.11)+vec2(0.481*k,0.131));
            float valley = smoothstep(0.0,0.057,edge-h);
            edge += 0.006*(rock.w-0.5);
            float sunVal = sat(cosine*1.39);
            vec3 ridge = mix(vec3(0.181,0.201,0.301),vec3(0.59,0.361,0.271),sunVal);
            ridge *= 1.161-0.173*k+0.149*(rock.z-0.5)+0.379*(rock.w-0.5);
            ridge += vec3(0.577,0.413,0.337)*haze*(0.171+0.596*valley);
            if (i==3) {
                float trees = fbm(p*vec2(77.31,53.71));
                float height = max(0.0,camera().y-2.35);
                float lift = smoothstep(0.0,6.2,height);
                if (lift>0.0) {
                    float farH = height/(100.0+height*7.0);
                    edge -= 0.47*farH;
                    trees = mix(trees,0.38+0.22*trees+0.12*(rock.w-0.5),lift);
                }
                edge += 0.024*(fbm(vec2(77.31*x,3.911))-0.51);
                ridge = mix(vec3(0.043,0.047,0.045),vec3(0.231,0.197,0.064),smoothstep(0.411,0.849,trees+0.086*rock.w));
                ridge += vec3(0.139,0.099,0.081)*haze*(0.379+0.73*cosine);
                if (lift>0.0) { ridge = mix(ridge,vec3(0.294,0.219,0.247),0.39*lift); }
            }
            sky = mix(sky,ridge,1.0-smoothstep(edge-0.001,edge+0.001,h));
        }
    }
    return sky;
}
// Two overlapping longitudes keep the cloud and mountain profiles
// continuous around the back of the panorama.
vec3 skyColor(vec3 rd,vec2 uv) {
    float x = atan(rd.x,rd.z);
    vec3 color = vec3(0.0);
    for (int i = loopStart(); i<2; i++) {
        if (i==1 && abs(x)<=2.66) { break; }
        float bearing = x;
        if (i==1) { bearing = x-6.28318530718*sign(x); }
        vec3 layer = skyLayer(rd,uv,bearing);
        if (i==1) { layer = mix(color,layer,smoothstep(2.66,3.62318530718,abs(x))); }
        color = layer;
    }
    return color;
}
vec3 estate(vec3 p) {
    vec3 q = p-mas()-vec3(0.0,0.0,rail().z);
    vec2 r = turn(q.xz,-0.391);
    return vec3(r.x,q.y,r.y);
}

vec3 direction(vec3 rd) {
    vec2 r = turn(rd.xz,-0.391);
    return vec3(r.x,rd.y,r.y);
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
    float exposure = 0.157;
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
    vec3 sun = vec3(1.293,0.841,0.397)*(0.58+0.65*sunlight);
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

// The tile cap and the masonry underneath share pitch and ridge,
// but the cap projects beyond the walls and has its own underside.
vec4 lodge(vec3 origin, vec3 rd, vec4 hit, vec3 center, vec3 extent, float pitch, float wing) {
    vec3 ro = origin-center;
    vec2 w = attic(ro,rd,extent,pitch);
    vec4 best = hit;
    if (w.x<w.y && w.x<best.a) {
        best = vec4(stone(ro+rd*w.x,extent,pitch,wing),w.x);
    }
    vec3 e = extent+vec3(0.083,0.063,0.081);
    if (wing>3.5) { e = extent+vec3(0.019,0.033,0.019); }
    vec2 r = attic(ro,rd,e,pitch);
    if (r.x<r.y && r.x<best.a) {
        vec3 p = ro+rd*r.x;
        if (p.y>e.y-pitch*abs(p.z)-0.077) {
            best = vec4(roof(p,e,pitch),r.x);
        }
    }
    return best;
}

vec4 joinery(vec3 ro, vec3 rd, vec4 old, vec3 center, vec3 ext, vec3 color) {
    vec2 span = boxSpan(ro-center,rd,ext);
    if (span.x>span.y || span.x>old.a) { return old; }
    vec3 p = ro+span.x*rd-center;
    float side = smoothstep(ext.x-0.009,ext.x,abs(p.x));
    float dirt = noise2(p.xy*139.11+vec2(center.x));
    return vec4(color*(0.611+0.409*dirt+0.561*side+0.149*cos(p.y*193.31)),span.x);
}

// Front gallery. Intersect the wall, then cut round-headed openings
// all the way through it. A ray through an arch sees its stone return.
vec4 loggia(vec3 eye, vec3 rd, vec4 old) {
    vec3 ro = eye-vec3(-0.151,0.0,-1.471);
    vec4 hit = old;
    vec2 wall = boxSpan(ro-vec3(0.0,0.359,0.0),rd,vec3(0.961,0.533,0.104));
    if (wall.x<wall.y && wall.x<hit.a) {
        vec3 p = ro+rd*wall.x;
        float bx = clamp(floor(p.x/0.591+0.5),-1.0,1.0)*0.591;
        vec2 local = vec2(p.x-bx,max(p.y-0.343,0.0));
        float radius = 0.237;
        float arc = length(local);
        float course = noise2(p.xy*19.71);
        float voussoir = 0.981+0.211*abs(sin(atan(local.x,max(local.y,0.001))*13.0));
        if (arc>=radius) {
            float lintel = 1.0-smoothstep(0.283,0.309,arc);
            hit = vec4(vec3(0.271,0.201,0.139)*(0.37+0.71*course)*(1.0+0.63*lintel*voussoir),wall.x);
        } else {
            vec3 back = ro+rd*wall.y;
            if (length(vec2(back.x-bx,max(0.0,back.y-0.343)))>radius) {
                float a = wall.x;
                float b = wall.y;
                for (int i = loopStart(); i<5; i++) {
                    float u = 0.5*(a+b);
                    vec3 q = ro+u*rd;
                    if (length(vec2(q.x-bx,max(0.0,q.y-0.343)))>radius) { b = u; }
                    else { a = u; }
                }
                hit = vec4(vec3(0.091,0.067,0.049)*(0.41+course),b);
            }
        }
    }
    hit = joinery(ro,rd,hit,vec3(0.0,0.811,-0.217),vec3(1.041,0.041,0.061),vec3(0.061,0.039,0.029));
    hit = joinery(ro,rd,hit,vec3(0.0,0.019,-0.117),vec3(1.017,0.039,0.217),vec3(0.379,0.289,0.191));
    return hit;
}

vec4 village(vec3 origin, vec3 rd, vec4 hit) {
    vec4 result = lodge(origin,rd,hit,vec3(0.0,0.814,0.0),vec3(1.233,1.127,0.823),0.469,0.0);
    result = lodge(origin,rd,result,vec3(-1.417,0.294,-0.381),vec3(0.891,0.807,0.931),0.341,1.0);
    result = lodge(origin,rd,result,vec3(1.683,0.321,-0.071),vec3(0.617,0.947,0.719),0.427,2.0);
    result = lodge(origin,rd,result,vec3(0.829,1.864,-0.093),vec3(0.063,0.251,0.067),0.0,4.0);
    for (int j = loopStart()-1; j<=1; j++) {
        vec3 c = vec3(float(j)*0.677,1.268,-0.838);
        result = joinery(origin,rd,result,c-vec3(0.0,0.167,0.0),vec3(0.143,0.023,0.053),vec3(0.396,0.323,0.23));
        for (int i = loopStart()-1; i<=1; i+=2) {
            vec3 offset = vec3(0.123*float(i),0.0,-0.017);
            result = joinery(origin,rd,result,c+offset,vec3(0.034,0.149,0.026),vec3(0.067,0.087,0.074));
        }
    }
    return loggia(origin,rd,result);
}
float limb(vec3 p, vec3 ray, vec3 start, vec3 end, float width) {
    vec3 v = end-start;
    vec3 q = p-start;
    vec3 offset = q-ray*dot(q,ray);
    vec3 span = v-ray*dot(v,ray);
    float u = sat(dot(span,offset)/max(0.000001,dot(span,span)));
    vec3 point = v*u-q;
    float distance = dot(point,ray);
    if (length(ray*distance-point)>width*(1.0-0.61*u)) { return 209.0; }
    return distance;
}

vec4 crown(vec3 origin, vec3 ray, vec4 hit, vec3 center, vec3 size, float key, float silver) {
    vec3 ro = (origin-center)/size;
    vec3 dir = ray/size;
    float t = -dot(ro,dir)/dot(dir,dir);
    vec3 off = ro+dir*t;
    float d = dot(off,off);
    if (d>1.69 || t>hit.a+max(size.x,size.y)*1.3) { return hit; }
    vec3 point = origin+ray*t;
    vec2 plane = vec2(point.x-0.633*point.z,point.y)+vec2(key);
    float clusters = noise2(plane*11.33);
    float leaf = noise2(plane*73.91);
    float twigs = noise2(plane*163.63);
    float radius = 0.387+0.51*clusters+0.371*leaf+0.36*twigs;
    if (d>radius*radius) { return hit; }
    float nearT = t-sqrt(max(radius*radius-d,0.0)/dot(dir,dir));
    if (nearT<=0.0 || nearT>hit.a) { return hit; }
    vec3 n = normalize((ro+dir*nearT)/size);
    float facing = sat(dot(n,vec3(-0.919,0.371,0.099))*0.787+0.249);
    float golden = sat(0.91*leaf+0.56*twigs+0.381*clusters-0.443);
    float edge = smoothstep(0.457,1.05,d);
    float keyLight = (0.139+facing+0.33*edge)*golden*golden;
    float glint = sat(-off.x+off.y*0.293)*edge*(0.193+0.771*leaf);
    vec3 woody = vec3(0.016,0.027,0.01)+silver*vec3(0.041,0.041,0.037);
    vec3 brush = mix(vec3(0.279,0.291,0.043),vec3(0.331,0.313,0.217),silver);
    return vec4(woody+vec3(0.376,0.193,0.023)*glint+brush*keyLight*(0.61+0.66*sunlight),nearT);
}

vec4 tree(vec3 ro, vec3 ray, vec4 old, vec3 base, float h, float id, bool narrow) {
    float width = 1.036;
    if (narrow) { width = 0.196; }
    vec2 bound = boxSpan(ro-base-vec3(0.0,0.529*h,0.0),ray,h*vec3(width,0.773,width));
    if (bound.x>bound.y || bound.x>old.a) { return old; }
    vec4 hit = old;
    float trunk = limb(ro,ray,base-vec3(0.0,0.227,0.0),base+vec3(0.011,0.449,0.0)*h,0.029*h);
    if (trunk<hit.a && trunk<90.0) { hit = vec4(0.043,0.031,0.021,trunk); }
    float t = wave();
    float seed = hashCell(ivec2(vec2(id,31.0)));
    float silver = 0.17;
    if (id==4.0) { silver = 0.677; }
    for (int j = loopStart(); j<12; j++) {
        float i = float(j);
        float a = 2.399*i+seed*8.01;
        float s = hashCell(ivec2(vec2(i,id)));
        float radius = sqrt((i+0.5)/12.0);
        vec3 q = vec3(0.669*radius*cos(a),0.781-0.271*radius+0.317*s,0.43*radius*sin(a));
        vec3 b = vec3(0.239,0.207,0.241)*(0.699+0.587*s);
        if (id==5.0) {
            if (j==8 || j==11) { q = vec3(0.337+0.379*s,0.533+0.159*s,0.189); }
            if (j==7) { q = vec3(-0.617,0.517,0.177); }
            b *= 0.869+0.223*s;
        }
        if (narrow) {
            q = vec3(0.014*cos(a),0.18+0.0667*i,0.027*sin(a));
            b = vec3(0.061,0.144,0.062)*(0.963+0.417*s)*(1.0-0.691*pow(i/11.0,2.7));
        } else {
            float branch = limb(ro,ray,base+vec3(0.017,0.189+0.267*s,0.0)*h,base+q*h,h*(0.009+0.009*s));
            if (branch<hit.a && branch<90.0) { hit = vec4(0.044,0.031,0.017,branch); }
        }
        q.x += 0.017*breeze*sin(a+2.0*t)*q.y;
        hit = crown(ro,ray,hit,base+q*h,b*h,id*19.1+i,silver);
    }
    return hit;
}

vec4 orchard(vec3 ro, vec3 rd, vec4 scene) {
    vec4 v = village(ro,rd,scene);
    v = tree(ro,rd,v,vec3(-3.097,0.0,0.197),2.177,1.0,true);
    v = tree(ro,rd,v,vec3(-2.377,0.0,0.061),1.96,2.0,true);
    v = tree(ro,rd,v,vec3(2.589,0.0,0.241),2.747,3.0,true);
    v = tree(ro,rd,v,vec3(-0.061,-0.047,-1.971),1.161,4.0,false);
    v = tree(ro,rd,v,vec3(4.117,0.0,-0.691),2.141,5.0,false);
    v = tree(ro,rd,v,vec3(-3.431,0.0,-0.391),0.716,6.0,false);
    // At the hedge, bound horizontal travel over the whole crown
    // depth interval. Only test shrubs whose volume crosses that span.
    if (abs(rd.z)<0.0001) { return v; }
    float middle = ro.x+rd.x*(-1.917-ro.z)/rd.z;
    float pad = 0.607+0.689*abs(rd.x/rd.z);
    int first = max(-8,int(ceil((middle-pad)/0.547)));
    int last = min(8,int(floor((middle+pad)/0.547)));
    for (int i = first; i<=last; i++) {
        float x = float(i);
        float h = hashCell(ivec2(vec2(x,5.0)));
        if (x> -1.9 && x<1.1) { continue; }
        vec3 center = vec3(0.547*x,-0.079+0.106*h,-2.063+0.293*h);
        v = crown(ro,rd,v,center,vec3(0.463,0.177+0.207*h,0.413),x*17.01,0.151);
    }
    return v;
}

// Receding bands of umbrella pines. Their canopies occupy separate
// patches of the ridge rather than sharing a single silhouette.
vec4 groves(vec3 eye, vec3 ray, vec4 old) {
    // The orchards only grow on the two facing slopes. At grazing
    // bearings their planting planes run far beyond the surveyed land.
    // Let the distant wooded ridge take over before the soil ends.
    if (abs(ray.z)<0.1) { return old; }
    float sg = sign(ray.z);
    float rear = step(ray.z,0.0);
    vec3 bearing = vec3(ray.xy,abs(ray.z));
    // Even the earliest crown is behind the land on foreground rays.
    float shiftZ = sg*(rail().z-eye.z);
    float nearest = 16.84+shiftZ-2.7*rear;
    if (old.a*bearing.z<nearest) { return old; }
    // At the edge of a side view a ray can still see the orchard.
    // Use the same continuous footprint as the terrain cache, before
    // snapping it to whole rows, to keep the trees above planted soil.
    float axis = 1.0;
    if (rigChanged()) { axis = viewRay(vec2(0.5)).z/max(1.0,rigFov()); }
    float edge = smoothstep(0.555,0.677,abs(ray.z));
    float slopeCover = mix(edge,1.0,smoothstep(0.81,0.94,abs(axis)));
    float support = 23.7*sat(0.5+0.671*sg*axis)-shiftZ;
    slopeCover *= smoothstep(17.8-3.2*rear,20.9-3.2*rear,support);
    if (slopeCover<=0.0) { return old; }
    vec4 hit = old;
    for (int j = loopStart(); j<3; j++) {
        float g = float(j);
        float z = 19.147+g*6.917+shiftZ-2.7*rear;
        // Project the entire canopy slab before rejecting this row.
        // Its angular height depends on the eye, including on approach.
        float reach = 1.93*(1.19+0.31*g);
        float nearRow = max(0.0,(z-reach)/bearing.z);
        float farRow = min(hit.a,(z+0.791+reach)/bearing.z);
        if (nearRow>=farRow) { continue; }
        float y0 = eye.y+bearing.y*nearRow;
        float y1 = eye.y+bearing.y*farRow;
        if (min(y0,y1)>1.71+reach || max(y0,y1)< -0.1-reach) { continue; }
        float x0 = eye.x+z*bearing.x/bearing.z;
        float unit = 1.19+0.31*g;
        float cell = floor(x0/unit);
        for (int i = loopStart()-2; i<=2; i++) {
            float id = cell+float(i)+rear*97.0;
            float a = hashCell(ivec2(vec2(id,31.0+g)));
            float b = hashCell(ivec2(vec2(id,55.0+g)));
            float x = (cell+float(i)+0.361+0.417*b)*unit;
            if ((x>0.631 && x<11.3 && j==0 && rear<0.5) || (b<0.317 && j==1)) { continue; }
            float h = (0.429+0.683*a)*unit;
            float y = 0.38+0.159*g+0.419*sin(0.313*x+2.0*g)+0.161*b;
            if (j==0) { y = 0.52+0.277*sin(x*0.619)+0.143*b; }
            if (x>9.0) { y += 0.21+0.183*cos(x*0.711); }
            vec3 center = vec3(x,y+0.31*h,z+0.791*b);
            float width = h*(0.583+0.271*b);
            vec4 leaf = crown(vec3(eye.xy,0.0),bearing,hit,center,vec3(width,h*0.679,width),x+g,0.037);
            if (leaf.a<hit.a) {
                float air = 0.039+0.069*g+0.17*rear;
                hit = vec4(leaf.rgb*vec3(0.79,0.63,0.77)*(0.817+0.427*a)+vec3(0.916,0.733,0.649)*air*haze,leaf.a);
            }
        }
    }
    return vec4(mix(old.rgb,hit.rgb,slopeCover),hit.a);
}
// A broken limestone surface in the tractor tracks. Build each stone
// around its own centre, leaving a narrow contact shadow underneath.
vec3 grit(vec2 q, vec3 soil, float dist) {
    vec2 uv = q*vec2(17.43,17.0);
    vec2 cell = floor(uv);
    vec2 key = vec2(cell.x,cell.y-408.0*floor(cell.y/408.0));
    float seed = hashCell(ivec2(key));
    float gritY = hashCell(ivec2(key+vec2(13.0,87.0)));
    vec2 centre = vec2(0.5)+0.389*(vec2(seed,gritY)-vec2(0.5));
    vec2 p = turn(fract(uv)-centre,31.0*seed);
    float size = 0.083+0.211*fract(seed*117.17);
    vec2 a = p*vec2(1.0,1.04+0.79*gritY)/size;
    float r = max(length(a),0.87*abs(a.x)+0.561*abs(a.y));
    float aa = clamp(dist*0.0137/size,0.09,1.7);
    float light = sat(0.69-0.53*a.x+0.27*a.y);
    vec3 stone = mix(vec3(0.024,0.017,0.011),vec3(0.327,0.234,0.171),light*(0.31+0.69*gritY));
    float mask = (1.0-smoothstep(1.0-aa,1.0+aa,r))*smoothstep(0.29,0.59,seed);
    vec3 shadow = soil*(1.0-0.291*bell((r-0.87)*1.29)*smoothstep(0.29,0.59,seed));
    return mix(soil,mix(shadow,stone,mask),1.0-smoothstep(3.17,6.39,dist));
}

vec3 garden(vec3 p, vec3 ray, float dist) {
    vec2 q = p.xz;
    vec4 field = fieldAt(q);
    float e = 0.034;
    float dx = fieldAt(q-vec2(e,0.0)).x-fieldAt(q+vec2(e,0.0)).x;
    float dz = fieldAt(q-vec2(0.0,e)).x-fieldAt(q+vec2(0.0,e)).x;
    vec3 normal = normalize(vec3(dx,2.0*e,dz));
    float grain = tile(q*vec2(29.743,36.0),vec2(1296.0,864.0));
    float detail = tile(q*vec2(81.318,84.0),vec2(3456.0,2016.0));
    // Use height and distance along the row where flat projection
    // would paint a vertical stripe over the whole face of the bank.
    float steep = (1.0-smoothstep(0.29,0.917,normal.y))*(1.0-smoothstep(5.1,8.1,dist));
    if (steep>0.0) {
        vec2 side = vec2(p.y+0.211*p.x,p.z+0.37*p.x);
        grain = mix(grain,tile(side*vec2(27.13,41.0),vec2(1296.0,984.0)),steep);
        detail = mix(detail,tile(side*vec2(67.51,71.0),vec2(3456.0,1704.0)),steep);
    }
    float pebble = smoothstep(0.673,0.94,grain*0.71+detail*0.39);
    vec3 soil = mix(vec3(0.064,0.033,0.023),vec3(0.264,0.163,0.093),grain*0.73+detail*0.27);
    soil = mix(soil,vec3(0.324,0.243,0.196),0.571*pebble);
    soil *= (0.711+0.331*detail)*(0.707+0.414*grain);
    if (field.y<0.347 && dist<6.39) { soil = grit(q,soil,dist); }
    soil *= 1.0-0.63*steep;
    float alpha = smoothstep(0.021,0.271,field.y);
    float light = 0.58+0.65*sunlight;
    float direct = sat(dot(normal,normalize(vec3(-0.911,0.366,0.49)))*0.843+0.21);
    float sky = sat(field.y*0.919+0.095);
    float depth = sat(0.51+0.687*(grain-0.5)+0.891*(detail-0.5)+0.079*field.w);
    vec3 dark = mix(vec3(0.014,0.022,0.014),vec3(0.059,0.022,0.094),0.53*sky+0.31*lavender);
    vec3 violet = mix(vec3(0.091,0.056,0.091),vec3(0.287,0.153,0.329),0.19+0.79*lavender);
    vec3 shrub = mix(dark,violet,sky*depth);
    shrub *= vec3(0.369,0.419,0.519)+vec3(1.136,0.739,0.459)*direct*light;
    shrub += vec3(0.118,0.076,0.067)*sky*direct*light*depth;
    shrub *= 0.53+0.533*sky;
    vec3 leaves = mix(vec3(0.014,0.023,0.013),vec3(0.159,0.218,0.064),depth*depth);
    leaves *= 0.811+0.73*direct+0.41*sky;
    leaves *= 1.0-0.537*steep;
    // Brush the earth-facing edge with shorter leaf shadows. The
    // height and direction track the bank all the way to the path.
    if (steep>0.0 && field.y<0.687) {
        float stride = p.x-1.73*field.z*p.y;
        float fold = tile(vec2(183.0*stride+29.0*p.y,41.0*p.z),vec2(2048.0,984.0));
        leaves *= 1.0+steep*(fold-0.57)*1.07;
    }
    shrub = mix(leaves,shrub,smoothstep(1.83,9.31,dist)*0.811+0.061);
    float edge = sat(1.371*field.z+0.283);
    float reach = smoothstep(3.77,11.0,dist);
    shrub *= 1.0-0.819*edge*reach;
    shrub += vec3(0.139,0.082,0.079)*sat(-field.z*3.0)*sky*reach*light;
    vec3 albedo = mix(soil,shrub,alpha);
    albedo += vec3(0.073,0.041,0.017)*smoothstep(6.0,15.0,dist)*sat(0.37-ray.x)*sky;
    vec3 hill = mas();
    vec2 gap = (q-vec2(hill.x,hill.z+rail().z))*vec2(0.183,0.427);
    float meadow = 1.0-smoothstep(0.527,1.397,length(gap));
    vec3 grass = mix(vec3(0.047,0.073,0.027),vec3(0.361,0.273,0.083),depth*depth);
    albedo = mix(albedo,grass,meadow);
    float air = (1.0-exp(-0.000691*dist*dist))*haze;
    return mix(albedo,vec3(0.37,0.233,0.211),air);
}
// Reconstruct the checkerboard using opposite pairs. Weight each by
// local variation, preserving the edges of very thin diagonal shoots.
vec4 borders(vec2 uv) {
    vec2 size = vec2(textureSize(depthTex,0));
    ivec2 pixel = ivec2(uv*size);
    int hinge = int(floor(size.y*0.129));
    if (pixel.y<=hinge) { return texelFetch(bushesTex,pixel,0); }
    int last = int(textureSize(bushesTex,0).y)-1;
    int rel = pixel.y-hinge;
    int j = hinge+(rel+pixel.x%2)/2;
    ivec2 p = ivec2(pixel.x,min(last,j));
    vec4 a = texelFetch(bushesTex,p,0);
    if ((rel+pixel.x)%2==0) { return a; }
    vec4 b = texelFetch(bushesTex,ivec2(p.x,min(last,j+1)),0);
    int k = min(last,hinge+(rel+1)/2);
    vec4 c = texelFetch(bushesTex,ivec2(max(0,p.x-1),k),0);
    vec4 d = texelFetch(bushesTex,ivec2(min(int(size.x)-1,p.x+1),k),0);
    vec4 dv = abs(b-a);
    vec4 dh = abs(d-c);
    vec4 w = vec4(1.0,1.0,1.0,0.13);
    float vx = 0.057+dot(dv,w);
    float hx = 0.331+dot(dh,w);
    vec4 up = texelFetch(bushesTex,ivec2(p.x,min(last,j+2)),0);
    vec4 down = texelFetch(bushesTex,ivec2(p.x,max(0,j-1)),0);
    vec4 mid = clamp(0.577*(a+b)-0.077*(up+down),min(a,b),max(a,b));
    return mix(mid,0.5*(c+d),vx/(hx+vx));
}
vec4 draw(vec2 uv) {
    vec3 eye = camera();
    vec3 ray = viewRay(uv);
    float d = texelFetch(depthTex,ivec2(uv*vec2(textureSize(depthTex,0))),0).x;
    vec3 col = vec3(0.0);
    float attenuation = 0.0;
    float woodOpacity = 0.0;
    vec4 pasture = vec4(0.0);
    vec4 cover = vec4(0.0);
    if (rigChanged()) {
        attenuation = smoothstep(0.3,3.0,distance(eye,rail()));
        if (attenuation>0.0) {
            pasture = texelFetch(pastureTex,ivec2(uv*vec2(textureSize(pastureTex,0))),0);
            cover = texelFetch(coverTex,ivec2(uv*vec2(textureSize(coverTex,0))),0);
            woodOpacity = cover.z;
        }
    }
    if (woodOpacity>0.0) {
        col = pasture.rgb;
        d = cover.x;
    } else {
        // Beyond the land there is only sky.
        float fade = 1.0;
        if (d<91.0) {
            col = garden(eye+d*ray,ray,d);
            // Keep the planted bank all the way to the tree line. Beyond
            // the survey its far flank softens into a mottled violet field.
            vec2 hit = eye.xz+d*ray.xz;
            if (abs(hit.x-columnOffset()/32.0)>17.95 && abs(ray.z)<0.71) {
                float grain = tile(hit*vec2(13.3,14.0),vec2(512.0,336.0));
                float rows = sin(5.83*hit.x+1.1*sin(cp(hit.y))+2.0*grain);
                vec3 pasture = mix(vec3(0.057,0.042,0.041),vec3(0.211,0.135,0.202),0.53+0.24*rows+0.39*grain);
                float edge = smoothstep(17.95,20.4,abs(hit.x-columnOffset()/32.0))*(1.0-smoothstep(0.25,0.71,abs(ray.z)));
                col = mix(col,pasture*vec3(1.04,0.93,0.97)+vec3(0.04,0.026,0.031)*haze,edge);
            }
            float rowsBack = (floor(eye.z*32.0)-anchor())/32.0;
            float extent = mix(rowsBack,23.7-rowsBack,step(0.0,ray.z));
            fade = smoothstep(max(0.0,extent-4.0),max(0.01,extent),d*abs(ray.z))*smoothstep(0.0,5.4,d);
            // Once the field extends past the cache, the last real bank
            // is in front of the horizon, even where it rises above the eye.
            fade *= 1.0-attenuation;
        }
        if (fade>0.0) { col = mix(col,skyColor(ray,uv),fade); }
        if (attenuation>0.0) {
            col = mix(col*cover.y,pasture.rgb,pasture.a);
            d = cover.x;
        }
    }
    float soilDepth = d;
    vec3 ro = estate(eye);
    vec3 rd = direction(ray);
    vec2 range = boxSpan(ro-vec3(0.0,1.0,0.0),rd,vec3(6.671,1.973,2.814));
    if (range.y>0.0 && range.x<range.y && range.x<d) {
        vec4 hit = orchard(ro,rd,vec4(col,d));
        if (hit.a<d) { col = hit.rgb+vec3(0.023,0.017,0.027)*haze; d = hit.a; }
    }
    vec4 woods = groves(eye,ray,vec4(col,d));
    col = woods.rgb;
    d = woods.a;
    // Beyond the main integration range borders contains just the
    // near tips. They can cross even the silhouette of a solid.
    bool nearTips = eye.y<0.812 && soilDepth>=10.63 && d>=1.26;
    if ((d>=soilDepth || nearTips) && ((d<10.63 && (ray.y<0.031 || eye.y<1.28)) || eye.y<0.812)) {
        vec4 flowers = borders(uv)*max(1.0-smoothstep(4.37,10.63,d),1.0-smoothstep(0.361,0.812,eye.y));
        flowers *= 1.0-woodOpacity;
        col = flowers.rgb+(1.0-flowers.a)*col;
    }
    return vec4(col,d);
}

void main() { fragColor = draw(v_texCoord); }
