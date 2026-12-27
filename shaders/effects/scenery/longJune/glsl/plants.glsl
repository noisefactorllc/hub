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
uniform float wind;
uniform float bloom;
uniform float sunset;
uniform float motes;
uniform float focus;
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

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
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
    film = turn(film,0.013*cos(2.0*t+0.5));
    vec2 yz = turn(vec2(film.y,0.954),0.081+0.019*sin(t+0.86));
    vec2 xz = turn(vec2(film.x,yz.y),0.103*(travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.497,0.119+0.061*sunset,1.0)); }
// Place a new bed behind the eye before the old one clears the valley.
// The texture keeps roots, flowering heads and joint positions coherent.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    float f = float(i);
    float a = hashCell(ivec2(vec2(f,13.0)));
    float b = hashCell(ivec2(vec2(f,37.0)));
    float c = hashCell(ivec2(vec2(f,79.0)));
    float side = 1.0-4.0*fract(f*0.5);
    float t = wave();
    float z = (f+0.739*b)/6.0;
    if (i>=60) { z = (f-60.0+0.811*c)*0.5; }
    if (i>=80) { z = (f-80.0+0.811*a)*0.125; }
    float r = 0.043+0.087*sq(c);
    float h = 0.401+0.541*b;
    float off = side*(0.459+1.571*sq(a));
    float bow = -0.091-0.543*a;
    if (i<60 && (i%10)==0) {
        off = 0.431+0.271*c;
        r = 0.193+0.095*a;
        h = 0.539+0.277*c;
    }
    if (i>=60) {
        off = side*(0.297+0.817*sq(a));
        h = 0.433+0.594*b;
        r = 0.023+0.017*c;
    }
    if (i>=80) {
        h += 0.216*a;
        r *= 0.457;
    }
    if (i==0) { off = 0.429; z = 1.067; h = 0.387; r = 0.467; bow = 0.079; }
    if (i==1) { off = -1.221; z = 1.017; h = 1.013; r = 0.203; bow = -0.484; }
    if (i==3) { off = -1.361; z = 1.317; h = 0.389; r = 0.151; }
    if (i==5) { off = -0.637; z = 1.827; h = 0.991; r = 0.094; }
    if (i==11) { off = -0.569; z = 2.631; h = 0.88; r = 0.093; }
    if (i==61) { off = -0.811; z = 1.101; h = 0.691; r = 0.033; }
    if (i==63) { off = -0.717; z = 1.167; h = 0.379; r = 0.023; }
    if (i==81) { off = -1.361; z = 1.361; h = 1.517; }
    if (i==83) { off = -1.141; z = 1.011; h = 1.137; }
    if (i==6 || i==8) { off += 0.531; }
    if (i==10) { off = 0.537; h = 0.911; r = 0.081; }
    if (i==12) { off += 0.423; h = 0.941; r = 0.069; }
    if (i==86) { off -= 0.231; h -= 0.331; }
    if (i==89 || i==95) { off -= 0.557; }
    if (i>=80 && abs(off)<0.31) { off = 0.33*flank(off); }
    if (i==66 || i==142 || i==144) { off += 0.731; }
    if (i==106 || i==108) { off += 0.617; }
    if (i==20) { off += 0.061; h = 0.469; r = 0.387; bow = -0.169; }
    if (i==50) { off += 0.263; h = 0.516; r = 0.317; bow = -0.211; }
    if (i==81) { h -= 0.051; }
    if (i==85) { z = 1.133; h = 1.317; off = -1.167; }
    if (i==76 || i==74 || i==78) { off += 1.157; }
    if (i==146 || i==140) { off += 0.519; }
    if (i==7) { off = -0.623; h = 0.399; r = 0.057; bow = -0.177; }
    if (i==5) { off -= 0.271; }
    if (i==11) { off -= 0.371; }
    if (i==9) { off -= 0.219; h -= 0.199; }
    if (i==81) { off += 0.239; }
    if (i==83) { off -= 0.053; h = 1.29; }
    if (i==82 || i==84) { off += 0.57; }
    if (i==91 || i==97) { h += 0.171; }
    if (i==88 || i==90) { off += 0.673; h += 0.201; }
    if (i==48) { off += 0.671; h -= 0.211; }
    if (i==145) { off = -0.811; h = 0.691; }
    float eyeZ = camera().z;
    // Each plant now supplies the two adjoining periods. Changing the
    // viewing direction must never transport a plant through the eye.
    if (rigChanged()) { z = eyeZ+10.0*fract((z-eyeZ)*0.1); }
    else { z = eyeZ-0.673+10.0*fract((z-eyeZ+0.673)*0.1); }
    float x = pathX(z)+off;
    float u = 3.0*t+1.31*x+7.913*a;
    float swing = wind*(0.117*sin(u)+0.073*cos(t*2.0+7.4*c));
    float lean = 0.163*(a-0.47)+swing;
    vec3 axis = normalize(vec3(-0.287*side+lean,0.718+0.407*b,bow));
    if (r>0.291) { axis = normalize(vec3(-0.581+0.11*lean,0.831,bow)); }
    float y = soilAt(x);
    vec3 root = vec3(x,y-0.089,z);
    vec3 joint = vec3(x+0.243*lean,y+0.453*h,z+0.041*cos(u));
    vec3 tip = vec3(x+lean,y+h+0.231*swing,z+0.063*sin(u));
    if (i>=60) {
        float span = 0.193+0.137*a;
        if (i>=80) { span = 0.263+0.377*c; }
        float k = 0.813+0.433*b;
        if (i>=80) { k = 0.353+0.591*b; }
        // Root the culm below the bend at rest. Keep the grain head
        // free to swing, even when a short plant bows close to the soil.
        float rootX = x+side*span;
        float rootZ = z-0.079*c;
        float drop = 0.223*k;
        if (i>=80) {
            rootX = x-span+0.167;
            rootZ = z-0.127*a;
            drop = 0.817*k;
        }
        // Keep rooted stalks in the planted verge. The overhanging
        // tassels can still sweep across the open track in a gust.
        float bank = flank(off);
        float lane = pathX(rootZ);
        float verge = 0.299+0.211*sq(c)+0.107*b;
        rootX = lane+bank*max(verge,bank*(rootX-lane));
        float ground = soilAt(rootX);
        root = vec3(rootX,ground-0.089,rootZ);
        float height = max(0.101,tip.y-ground);
        float rise = max(0.117,height-min(drop,0.641*height));
        joint = vec3(rootX+0.257*lean,ground+rise,rootZ+0.031*sin(u));
        axis = vec3(k,0.0,0.0);
    }
    if (pixel.x<1.0) { return vec4(tip,r); }
    if (pixel.x<2.0) { return vec4(axis,a); }
    if (pixel.x<3.0) { return vec4(joint,b); }
    return vec4(root,c);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
