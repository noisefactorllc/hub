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
uniform float rain;
uniform float lanterns;
uniform float humidity;
uniform float motes;
uniform float focus;
out vec4 fragColor;

const float BAY_Z = 3.2;
const float PERIOD_Z = 9.6;

float hashCell(ivec2 p) {
    uint h = (uint(p.x) * 1597334677u) ^ (uint(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hashCell(ivec2(i)), hashCell(ivec2(i + vec2(1.0, 0.0))), f.x),
               mix(hashCell(ivec2(i + vec2(0.0, 1.0))), hashCell(ivec2(i + vec2(1.0))), f.x), f.y);
}

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.5;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
vec2 turn(vec2 p, float a) { return p * cos(a) + vec2(-p.y, p.x) * sin(a); }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), f.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), f.x),
        f.y
    );
}

float fbm4Z(vec2 q, float repY) {
    float v = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const float TAU = 6.28318530718;
const float END_Z = 28.73;
float bell(float x) { return exp(-x*x); }

vec3 apseCrown(float side) {
    return vec3(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(time)-1.61+0.28*side);
}

vec3 palmCrown(float side, float b) {
    float grove = hashCell(ivec2(vec2(311.0,b+19.0*side)));
    float high = sin(2.094395*b+1.32*side);
    return vec3(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
}



vec3 authoredEye(float t) {
    float stepBob = 0.028 * sin(4.0 * t);
    return vec3(0.48 * (travel - 0.5), 1.56 + 0.38 * (altitude - 0.5) + stepBob, 1.6 * (approach - 0.5) - 0.231 + 9.6 * fract(time));
}


vec4 draw(vec2 px) {
    float t = TAU*fract(time);
    vec3 eye = authoredEye(t);
    float row = floor(px.y);
    float groupId = floor(row*0.25);
    float record = row-4.0*groupId;
    // Anchor the beds to the looping walk, independent of the viewing direction.
    float bay = floor(eye.z/BAY_Z)-11.0+floor(groupId*0.5);
    float side = 2.0*wrapMod(groupId,2.0)-1.0;
    float b = wrapMod(bay,3.0);
    if (groupId >= 46.0) { b = 1.0; }
    float j = floor(px.x);
    float family = 0.0;
    float index = j;
    if (j >= 9.0) { family = 1.0; index = j-9.0; }
    if (j >= 23.0) { family = 2.0; index = j-23.0; }
    if (j >= 46.0) { family = 3.0; index = j-46.0; }
    if (j >= 58.0) { family = 4.0; index = j-58.0; }
    if (j >= 68.0) { family = 5.0; index = j-68.0; }
    float seed = hashCell(ivec2(vec2(j+186.0,b+11.0*side)));
    float rank = hashCell(ivec2(vec2(j+371.0,b+21.0*side)));
    float roll = hashCell(ivec2(vec2(j+161.0,b+43.0*side)));
    float grove = hashCell(ivec2(vec2(family+311.0,b+side*19.0)));
    float az = 2.399963*index+6.28*grove+0.51*rank;
    float lift = 0.5+rank;
    float span = 0.7;
    float width = 0.134;
    float bend = 0.1;
    float bank = 0.9*(roll-0.5);
    vec3 root = vec3(2.23,0.615,0.43);
    if (family < 0.5) {
        // Fan palm. Stiff elongated petioles carry pleated crowns.
        root = palmCrown(side,b);
        span = (0.75+0.238*root.y)*(0.89+0.526*seed);
        lift = 0.23+1.13*rank;
        width = span*(0.27+0.148*roll);
        bend = 0.063+0.066*rank;
        bank += 0.41*sin(az);
    } else if (family < 1.5) {
        // Split-leaf climbers rise on either side of the walkway.
        root = vec3(2.26,0.592,2.24+0.48*grove);
        span = 0.823+0.523*seed;
        lift = 0.19+1.18*rank;
        width = (0.251+0.137*roll)*span;
        bend = 0.16+0.126*roll;
        bank += 0.46*sin(az);
        // Pair each drooping blade with a rooted petiole.
        float dominant = 0.5+0.5*sin(2.094395*b+1.32*side);
        if (index < 8.0) {
            float k = floor(index*0.5);
            float phi = 1.98*k+8.7*grove+0.34*b;
            float crown = 0.84+0.574*sin(1.86*k+grove*7.1);
            vec3 node = vec3(2.11+0.32*sin(phi),1.06+0.58*crown,2.43+0.49*cos(phi));
            if (k < 0.5) { node = vec3(1.89+0.13*sin(phi),1.98+0.21*cos(phi),2.87); }
            if (k > 0.5 && k < 1.5) { node = vec3(1.72+0.18*sin(phi),1.471+0.11*cos(phi),2.47); }
            node = vec3(node.x+0.21*(1.0-dominant),mix(0.84,node.y,dominant),node.z+0.27*sin(phi+side+1.6*b));
            if (index < 1.0+2.0*k) {
                root = node;
                az = -1.571-side*(0.54+0.62*cos(phi));
                lift = -0.331-0.56*rank;
                span = 0.76+0.295*seed;
                width = 0.47+0.119*roll;
                bend = 0.092+0.044*rank;
                bank = -0.49+0.93*seed;
                if (k < 1.5) {
                    lift = -1.215+0.39*k;
                    az = -1.571-side*(0.53+0.38*k);
                    bend = 0.114;
                    width = 0.401+0.097*roll;
                    bank = 0.53*side*cos(phi);
                }
                span *= 0.67+0.37*dominant;
                width *= 0.64+0.33*dominant;
                if (dominant < 0.31) {
                    family = 3.0;
                    bend += 0.116;
                    lift += 0.81;
                    width *= 0.62;
                }
            } else {
                vec3 stem = node-root;
                stem = vec3(stem.x*side,stem.y,stem.z);
                span = length(stem)+0.018;
                az = atan(stem.z,stem.x+0.00001);
                lift = atan(stem.y,length(stem.xz));
                bank = 0.0;
                width = 0.013;
                bend = 0.051;
                family = 6.0;
            }
        }
    } else if (family < 2.5) {
        // Boston ferns spill out and down from the hanging baskets.
        root = vec3(3.12,2.929,3.04);
        span = 0.479+0.362*seed;
        lift = -1.421+rank*1.64;
        width = 0.159+0.12*roll;
        bend = 0.227+0.069*rank;
        if (rank > 0.66) {
            lift = -0.121+2.01*(rank-0.66);
            span *= 1.096;
            bend = 0.19+0.031*seed;
        }
    } else if (family < 3.5) {
        root = vec3(2.12,0.607,0.91+0.296*grove);
        span = 0.71+0.46*seed;
        lift = -0.22+1.16*rank;
        width = 0.092+0.116*roll;
        bend = 0.154+0.132*seed;
    } else if (family < 4.5) {
        // Back row of waxy paddle leaves.
        root = vec3(3.63,0.57,2.06+0.43*grove);
        span = 1.04+0.86*seed;
        lift = 0.44+0.94*rank;
        width = (0.087+0.069*roll)*span;
        bend = 0.088+0.236*seed;
    } else {
        float pad = hashCell(ivec2(vec2(75.0+floor(index*0.2),b+37.0*side)));
        root = vec3(1.732+0.216*pad,0.591,(floor(index*0.2)+0.16+0.68*pad)*0.53333);
        span = 0.304+0.293*seed;
        lift = -0.17+1.24*rank;
        width = (0.19+0.125*roll)*span;
        bend = 0.105+0.111*seed;
        if (index < 18.0) {
            family = 2.0;
            az = 1.57+side*1.57+2.81*(roll-0.5);
            lift = -0.21+1.14*rank;
        }
    }
    root = vec3(side*root.x,root.y,root.z+bay*BAY_Z);
    // The winter garden at the apse stays with the French doors.
    if (groupId >= 46.0) {
        root = apseCrown(side);
        az = 2.399963*j+6.28*seed;
        bank = (roll-0.5)*1.316;
        family = 0.0;
        span = 0.836+0.73*rank;
        width = 0.304+0.258*seed;
        bend = 0.101+0.113*rank;
        lift = -0.788+2.11*seed;
        if (j >= 19.0) {
            root = root+vec3((0.12-rank*0.23)*side,0.605-root.y,0.59*sin(j));
            span = 0.66+0.79*seed;
            width = 0.093+0.137*rank;
            lift = 0.094+1.33*roll;
            family = 4.0;
            if (j >= 49.0) {
                family = 3.0;
                span *= 0.71;
                lift -= 0.41;
            }
        }
    }
    if (record < 0.5) { return vec4(root,span); }
    float wind = 0.012*sin(3.0*t+6.28*seed)+0.024*cos(t+0.73*root.x+2.0943951*b);
    if (family < 6.0) {
        lift += wind*(0.42+rain);
        az += 0.083*(roll-0.5)+0.6*wind;
    }
    vec3 axis = vec3(cos(az)*cos(lift),sin(lift),sin(az)*cos(lift));
    if (record < 1.5) { return vec4(axis,bend); }
    vec3 across = vec3(sin(az),0.0,-cos(az));
    vec3 tangent = across*cos(bank)+cross(axis,across)*sin(bank);
    if (record < 2.5) { return vec4(tangent,width); }
    return vec4(cross(axis,tangent),family+0.93*seed);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
