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
uniform float sunrise;
uniform float eruption;
uniform float wind;
uniform float steam;
uniform float frost;
uniform float clarity;
uniform float ripples;
uniform float flurries;
uniform float focus;
out vec4 fragColor;

ivec2 cellIndex(vec2 p) {
    return ivec2(int(p.x),int(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2(0.0,1.0))),hashCell(cellIndex(i+vec2(1.0))),f.x),f.y);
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

float bell(float x) { return exp(-x*x); }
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

vec3 vistaShift() {
    return rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),9.0);
}

float vistaMotion() {
    if (!rigChanged()) { return 0.0; }
    float yaw = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.5*length(vistaShift())+1.93*max(yaw,roll)+abs(rigFov()-1.0));
}

// Sinter builds a rounded lip just upwind of the point of overflow.
vec4 shelf(vec4 prev, vec2 q, vec2 radius, float level, vec2 key, float rough) {
    float edge = (length(q/radius)-1.0)*radius.y;
    edge += rough*0.079+0.49*key.y+0.069*noise2(q*3.79)+0.362*sin(0.93*q.x+1.17*q.y)+0.157*cos(2.97*q.x-0.51*q.y);
    if (edge > 1.63) { return prev; }
    float brim = level+0.034*bell(edge*8.1)+0.029*rough+0.045*(noise2(q*vec2(6.8,0.47))-0.31);
    brim -= 0.237*smoothstep(0.04,0.331,edge)+0.63*smoothstep(0.47,1.63,edge);
    float depth = 0.151+0.299*smoothstep(0.0,0.611,-edge)+0.274*smoothstep(0.44,0.99,-edge);
    float h = brim-depth*smoothstep(0.0,0.161,-edge);
    float wt = -3.0;
    if (edge < 0.043) { wt = level; }
    if (rigChanged() && edge>0.043) {
        // At a shared shore the mineral bed starts rising under the
        // lower pool. Carry its water level up to the exposed stone.
        float amount = vistaMotion();
        float apron = smoothstep(0.23,0.62,edge)*(1.0-smoothstep(0.72,1.46,edge));
        h -= amount*0.082*apron;
        h -= amount*max(0.0,level-0.82)*smoothstep(0.66,1.63,edge);
        if (prev.y>prev.x) {
            if (h<=prev.x) { return prev; }
            if (h<prev.y) {
                return vec4(mix(prev.x,h,amount),prev.y,prev.z,prev.w);
            }
            wt = mix(wt,prev.y,amount);
        }
    }
    if (max(h,wt) < max(prev.x,prev.y)) { return prev; }
    return vec4(h,wt,edge,key.x);
}
vec4 basalt(vec2 p) {
    vec2 v = vec2(p.x,p.y*0.8660254);
    vec2 g = v/vec2(1.0,1.5);
    vec2 a = fract(g)-vec2(0.5);
    vec2 b = fract(g+vec2(0.5))-vec2(0.5);
    a.y *= 1.5;
    b.y *= 1.5;
    vec2 q = a;
    if (dot(b,b) < dot(a,a)) { q = b; }
    float k = hashCell(cellIndex(floor((v-q)*4.0+vec2(0.1))));
    vec2 u = abs(q);
    return vec4(k,max(u.x,dot(u,normalize(vec2(0.5,0.866)))),(v-q)/vec2(1.0,0.8660254));
}
// The returning arm of the spring climbs through low sinter shelves.
vec4 backwater(vec4 floorRock, vec2 p, vec2 q, float f, float g, float rough) {
    vec4 layer = floorRock;
    vec2 key = vec2(-1.0,f-0.411);
    if (p.y > -22.0) {
        vec2 bend = q+vec2(0.47*sin(0.51*p.y),0.31*sin(0.86*p.x));
        if (p.y > -16.3) {
            layer = shelf(layer,bend-vec2(0.73,-6.44),vec2(4.92,2.27),0.147,key,rough);
            layer = shelf(layer,turn(bend-vec2(-7.94,-6.83),-0.24),vec2(4.82,2.44),0.253,key,rough);
            layer = shelf(layer,bend-vec2(7.61,-6.31),vec2(3.94,2.14),0.322,key,rough);
            layer = shelf(layer,turn(bend-vec2(15.91,-8.26),0.24),vec2(5.87,2.51),0.543,key,rough);
        }
        layer = shelf(layer,bend-vec2(-2.71,-10.39),vec2(5.13,2.69),0.369,key,rough);
        layer = shelf(layer,bend-vec2(4.96,-11.21),vec2(5.03,3.29),0.516,key,rough);
        layer = shelf(layer,turn(bend-vec2(-10.19,-13.32),0.31),vec2(5.61,3.33),0.681,key,rough);
    }
    if (p.y < -5.1 && p.y > -35.0) {
        vec2 bend = q+vec2(0.87*sin(p.y*0.31),0.64*sin(0.63*p.x+0.14*p.y));
        layer = shelf(layer,turn(bend-vec2(13.14,-14.91),0.47),vec2(7.39,3.21),0.793,key,rough);
        layer = shelf(layer,bend-vec2(1.99,-17.24),vec2(6.87,4.48),0.821,key,rough);
        layer = shelf(layer,bend-vec2(-7.41,-19.54),vec2(5.31,3.34),1.071,key,rough);
        layer = shelf(layer,bend-vec2(4.64,-23.47),vec2(9.34,4.61),1.164,key,rough);
        layer = shelf(layer,bend-vec2(14.89,-24.35),vec2(5.19,4.41),1.474,key,rough);
    }
    // Break the ice into irregular plates. The crust is solid above
    // the liquid, leaving open channels between overlapping shelves.
    if (layer.y > -1.0) {
        float cold = 0.51*noise2(q*0.48)+0.29*f+0.17*g+0.19*bell(layer.z*1.53);
        float ice = smoothstep(0.51,0.67,cold*frost);
        if (ice > 0.0) {
            float crust = 0.019+0.069*ice+0.041*rough;
            layer.x = max(layer.x,layer.y+crust-0.22*(1.0-ice));
            if (layer.x > layer.y) {
                layer.z = max(layer.z,-0.28+0.19*ice);
                layer.w = 0.024;
            }
        }
    }
    return layer;
}

// A fractured western headland and the far rim leave a saddle between
// them. Evaluate the strata at column centres so each face stays steep.
vec4 backRim(vec4 terrace, vec2 p, float f, float g, float rough) {
    vec2 warp = vec2(0.39*sin(p.y*0.221),0.31*cos(p.x*0.317));
    vec4 pillar = basalt(p*0.542+warp+vec2(0.071*f,0.031*g));
    vec2 c = (pillar.zw-warp)/0.542;
    float fold = noise2(c*0.091);
    float bed = noise2(c*0.043+vec2(7.9,-1.7));
    float valley = bell(0.083*(c.x+4.7));
    float west = -c.x-23.4-0.255*c.y+6.31*fold+2.49*sin(c.y*0.37);
    float east = c.x-26.5-0.213*c.y+3.08*fold+1.96*sin(0.41*c.y);
    float south = -c.y-32.1+5.37*fold+4.14*sin(0.26*c.x)-9.1*valley;
    float ledge = max(south,max(west,east));
    float coast = smoothstep(2.4,9.6,-p.y+0.73*g);
    float joint = smoothstep(0.396,0.51,pillar.y);
    float cap = frost*(1.0-smoothstep(0.24,0.49,pillar.y));
    float slope = smoothstep(-6.2,0.4,ledge)*(0.44+1.31*f+0.37*g+0.71*bed);
    float distanceBack = smoothstep(13.0,29.0,ledge);
    float rise = 1.91+3.19*fold+1.65*bed+1.41*pillar.x-0.63*joint;
    float shoulder = 0.33+0.67*smoothstep(0.14,0.79,bed+0.54*fold-0.38*valley);
    float spire = rise*shoulder*smoothstep(-1.83,0.81,ledge);
    float ice = 0.29*cap+0.064*rough+0.16*f;
    float high = coast*(max(slope,spire)+ice*smoothstep(-4.1,0.41,ledge));
    float massif = distanceBack*(2.41+3.2*bed+2.24*fold+0.57*pillar.x);
    high = max(high,coast*massif);
    if (high > max(0.041,max(terrace.x,terrace.y))) { return vec4(high,-3.0,joint,2.0+pillar.x); }
    return terrace;
}

// Keep the near pool on a fine grid. Coarser spacing starts on block boundaries.
vec4 draw(vec2 pixel) {
    float z = (pixel.y-576.5)*0.026;
    z += 4.6*max(z-13.312,0.0)+6.2*min(z+4.992,0.0);
    float x = (pixel.x-608.5)*0.026;
    x += 5.0*(max(x-10.816,0.0)+min(x+9.152,0.0));
    vec2 p = vec2(x,z);
    float f = fbm(p*0.813);
    float a = noise2(p*2.071);
    float g = noise2(p*9.16);
    float b = noise2(p*26.71);
    float k = noise2(p*73.71);
    vec2 shift = vec2(1.331*f+0.44*g-0.753,0.777*a+0.191*b-0.516);
    vec2 q = p+shift*vec2(0.533,0.371);
    float rough = 0.301*a+0.671*g+0.467*b+0.191*k-0.776;
    float scale = (length((q-vec2(2.17,5.966))/vec2(5.257,4.107))-1.0)*4.237+0.22*(f-0.5);
    float snow = smoothstep(0.143,0.701,f-0.087*rough);
    float h = 0.049+0.079*(f-0.5)+0.023*rough+0.009*b+0.026*snow;
    vec2 cell = p*0.92+vec2(0.17*f,0.131*a);
    vec2 id = floor(cell);
    float pick = hashCell(cellIndex(id));
    float seed = hashCell(cellIndex(id+vec2(11.0,61.0)));
    vec2 uv = turn(fract(cell)-vec2(0.5)+vec2(0.27*(seed-0.5),0.29*(pick-0.5)),pick*6.283);
    uv.y *= 1.24;
    vec2 pq = abs(uv);
    float l = max(dot(pq,vec2(0.51,0.87)),max(pq.x,pq.y));
    float lid = 0.281+0.111*pick;
    float rocks = smoothstep(0.017,0.168,min(lid-0.61*uv.x-0.047*g,(lid-l)*0.91+0.043*g));
    rocks *= smoothstep(0.17,0.39,seed)*smoothstep(0.113,0.471,scale);
    float split = 0.072*bell(13.0*(uv.x+0.47*uv.y-0.071+0.14*f));
    float capRock = 0.107+0.192*pick-0.244*uv.x+0.101*rough-split;
    h += capRock*rocks+0.037*smoothstep(0.711,0.96,g);
    h += (0.092+0.063*(g-0.5))*bell(8.39*scale)+0.062*(b-0.5)*bell(5.7*scale);
    h += 0.057*bell((scale-0.31-0.19*f)*7.3)*(0.29+g+b);
    h += 0.054*noise2(p*14.7)*bell((scale-0.61)*3.19);
    float wt = -3.0;
    if (scale < 0.061) {
        wt = 0.017;

        vec2 poolWarp = q + vec2(0.24*(f-0.5),0.13*(a-0.5));
        float trough = length((poolWarp - vec2(3.85,7.31))*vec2(0.309,0.291));
        float lip = 0.115 + 0.195 * f + 0.125 * a + 0.105 * rough;
        h -= smoothstep(-0.03, 0.36, -scale) * lip;

        h -= 0.15 * smoothstep(0.32, 0.58, -scale) + 0.18 * smoothstep(0.74, 1.12, -scale);
        h -= (0.055 * a + 0.038 * rough) * smoothstep(0.0, 0.42, -scale);
        h -= 0.86*(1.0-smoothstep(0.29,1.51,trough))*smoothstep(0.37,2.67,-scale);
        float shelfCut = -scale+0.09*rough;
        h += 0.11*(a-0.5)+0.096*(g-0.5)+0.116*bell(5.91*(shelfCut-1.614));
        h -= 0.113*smoothstep(1.66,1.91,shelfCut)+0.147*smoothstep(2.31,2.63,shelfCut);
    }
    vec4 layer = vec4(h, wt, scale, rocks);
    if (z > 6.11 && z < 31.0) {
        vec2 key = vec2(-1.0, f - 0.411);
        layer = shelf(layer, q - vec2(-2.29,12.11), vec2(3.711,2.86), 0.297, key, rough);
        layer = shelf(layer, q - vec2(1.783,11.437), vec2(2.814,2.71), 0.389, key, rough);
        layer = shelf(layer, q - vec2(10.89, 15.27), vec2(4.91,3.411), 0.496, key, rough);
        layer = shelf(layer, q - vec2(-2.897, 15.71), vec2(6.63, 3.721), 0.576, key, rough);
        layer = shelf(layer, q - vec2(3.167,15.41), vec2(3.61, 3.91), 0.764, key, rough);
        layer = shelf(layer, q - vec2(-4.811, 19.61), vec2(6.27, 3.641), 0.921, key, rough);
        layer = shelf(layer, q - vec2(-2.29, 22.76), vec2(6.211, 3.131), 1.241, key, rough);
        layer = shelf(layer, q - vec2(-6.31, 25.34), vec2(6.221, 3.671), 1.475, key, rough);
    }

    float wall = x + 0.356 * z - 26.31 + 0.085 * rough + 2.65 * noise2(p * 0.165);
    if (wall > -6.0) {
        vec4 block = basalt(p*0.437+vec2(0.021*f,0.019*g));
        vec2 center = block.zw/0.437;
        float plane = center.x+0.356*center.y-24.83+1.3*noise2(center*0.139);
        float colJoint = smoothstep(0.41, 0.50, block.y);
        float slope = 0.051 + 2.35 * smoothstep(-6.0, 0.55, wall) * (0.64 + 0.36 * a + 0.22 * g);

        float spire = (6.17+1.56*block.x+0.25*f-0.59*colJoint)*smoothstep(-2.21,0.41,plane);
        float pillow = 0.381*(1.0-smoothstep(0.28,0.53,block.y))*frost;
        float cliff = max(slope,spire+pillow+0.036*rough);
        if (cliff > max(layer.x, layer.y)) {

            layer = vec4(cliff, -3.0, colJoint, 2.0 + block.x);
        }
    }
    if (z < -1.664) {
        layer = backwater(layer,p,q,f,g,rough);
        layer = backRim(layer,p,f,g,rough);
    }
    if (layer.y > -1.0) {
        float phase = 6.28318530718*fract(time);
        float u = dot(p,vec2(5.614,15.611))-2.0*phase;
        float v = dot(p,vec2(-15.41,20.316))+3.0*phase;
        float w = dot(p,vec2(8.16,39.13))-5.0*phase;
        layer.y += ripples*(0.00183*sin(u)+0.00123*sin(v)+0.00077*sin(w));
    }
    return layer;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
