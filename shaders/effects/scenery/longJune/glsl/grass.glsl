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
uniform sampler2D worldTex;
uniform sampler2D standTex;
uniform sampler2D windrowTex;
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
// Rows are addressed by their ground coordinate, independent of the
// direction in which a particular pixel sees the moving meadow.
vec4 meadowRow(float index, float first) {
    float row = index-60.0*floor(index/60.0);
    vec4 gust = vec4(0.0);
    float slot = (index-first)-60.0*floor((index-first)/60.0);
    if (slot<56.0) {
        gust = texelFetch(windrowTex,ivec2(int(slot),0),0);
    } else {
        gust = vec4(hashCell(ivec2(vec2(71.0,row))),hashCell(ivec2(vec2(17.0,row))),
                    0.319*sin(wave()*3.0+row*1.117),sin(row*5.31));
    }
    return vec4((index+0.37+0.251*gust.x)/6.0,gust.yzw);
}

vec4 draw(vec2 uv) {
    vec3 ray = viewRay(uv);
    vec3 eye = camera();
    vec4 back = texelFetch(worldTex,ivec2(uv*vec2(textureSize(worldTex,0))),0);
    float first = floor(eye.z*6.0);
    float t = wave();
    float extent = juneView();
    float solar = length(ray-sun());
    float glow = exp(-5.73*solar);
    float trans = 1.0;
    float depth = back.a;
    vec3 color = vec3(0.0);
    float unit = 0.717/min(resolution.y,resolution.x*1.23);
    unit *= rigFov();
    float horizontal = length(ray.xz);
    float ySlope = ray.y-soilAt(ray.x);
    float gap = eye.y-soilAt(eye.x)-0.91;
    float entry = 0.0;
    if (gap>0.0) { entry = gap/max(0.00001,-ySlope); }
    if (entry<back.a && (gap<=0.0 || ySlope<0.0)) {
        // The principal rows run across the track. The returning runs
        // alternate the lean of their stems relative to the hillside,
        // so a side or overhead ray sees real depth in the canopy.
        float tilt = 0.537;
        float lean = tilt*(eye.y-0.061*eye.x);
        float slope = tilt*(ray.y-0.061*ray.x);
        vec3 origin = vec3(eye.z,eye.x+lean,eye.x-lean);
        vec3 dir = vec3(ray.z,ray.x+slope,ray.x-slope);
        vec3 sense = vec3(flank(dir.x),flank(dir.y),flank(dir.z));
        vec3 inv = sense/max(abs(dir),vec3(0.00001));
        vec3 pitch = vec3(1.0,2.0,2.0);
        vec3 index = floor((origin+entry*dir)*6.0/pitch)*pitch+vec3(0.0,0.0,1.0);
        vec3 nextT = vec3(10000.0);
        vec4 rows[3];
        for (int k = 0; k<3; k++) {
            if (k>0 && extent<=0.0) { break; }
            if (abs(dir[k])<0.00001) { continue; }
            rows[k] = meadowRow(index[k],first);
            nextT[k] = (rows[k].x-origin[k])*inv[k];
        }
        for (int j = 0; j<96; j++) {
            int axis = 0;
            if (nextT.y<nextT.x) { axis = 1; }
            if (nextT.z<nextT[axis]) { axis = 2; }
            float d = nextT[axis];
            if (d>=back.a || trans<0.019) { break; }
            vec4 gusts = rows[axis];
            float key = index[axis];
            float row = key-60.0*floor(key/60.0);
            float span = d*horizontal;
            if (axis==0) { span = mix(abs(gusts.x-eye.z),span,extent); }
            if (span>=9.071) {
                nextT[axis] = 10000.0;
                continue;
            }
            index[axis] += pitch[axis]*sense[axis];
            rows[axis] = meadowRow(index[axis],first);
            nextT[axis] = (rows[axis].x-origin[axis])*inv[axis];
            if (d<0.109) { continue; }
            vec2 p = eye.xy+d*ray.xy;
            float y = p.y-soilAt(p.x);
            if (y>0.917 && ySlope>=0.0) { break; }
            if (y>0.917 || y< -0.039) { continue; }
            float phase = t*2.0+row*0.314159265+0.691*p.x;
            float crossX = 0.0;
            float crossZ = 0.0;
            float density = 1.0;
            if (axis!=0) {
                float signLean = (3.0-2.0*float(axis))*tilt;
                crossX = gusts.x/(1.0+0.041*signLean*flank(gusts.x));
                crossZ = 10.0*fract((eye.z+d*ray.z)*0.1);
                phase = t*2.0+row*0.314159265+0.628318531*crossZ;
                density = extent*smoothstep(0.0,0.47,abs(dir[axis]));
            }
            float gust = wind*sin(phase)+gusts.z;
            float lane = gusts.y;
            float x = p.x-sq(y)*(0.391*gust+0.771*(lane-0.41))-0.189*y*gusts.w;
            float ax = x*32.0+512.0;
            if (axis!=0) {
                float sway = sq(y)*(0.391*gust+0.771*(lane-0.41))+0.189*y*gusts.w;
                ax = (crossZ-0.61*sway)*32.0;
            }
            int i = int(floor(ax));
            float blur = min(0.009,d*unit);
            for (int k = -1; k<=1; k++) {
                int column = i+k;
                if (axis!=0) {
                    column = column-320*int(floor(float(column)/320.0))+704*(axis-1);
                } else if (column<0 || column>=1024) {
                    continue;
                }
                vec4 plant = texelFetch(standTex,ivec2(column,int(row)),0);
                if (axis!=0 && abs(crossX)<1.0) {
                    float rootZ = (float(i+k)+0.5)/32.0;
                    float margin = abs(crossX-pathX(rootZ))+0.083*(plant.w-0.5)+0.079*(lane-0.5);
                    plant.x *= smoothstep(0.071,0.527,margin);
                }
                if (plant.x<0.029 || y>plant.x+blur) { continue; }
                float a = plant.w;
                float fy = y/plant.x;
                float u = sat(fy);
                float offset = (ax-float(i+k)-0.5)/32.0+(a-0.5)*0.0121-y*plant.y*0.329;
                float w = 0.00047+(0.0017+0.0021*a)*(1.0-u);
                if (abs(offset)>0.032+blur) { continue; }
                float r = abs(offset)-w;
                float fan = abs(offset+(a-0.5)*0.0093*(1.0-u));
                float curl = (0.0211-0.01*u)*sin(fy*5.37+a*5.911);
                float leaf = abs(fan-abs(curl))-0.00497*(1.0-u);
                leaf = max(leaf,y-plant.x*(0.47+0.291*a));
                float ear = smoothstep(0.883,0.961,u)*step(0.867,a);
                float hull = fract(71.13*fy+71.13*offset+a*7.31);
                r -= ear*sqrt(sat(10.0*(1.0-u)))*(0.0017+0.0021*hull);
                r = min(r,leaf);
                if (r>blur) { continue; }
                float flame = sat((a-0.31)*1.61);
                float face = sat(0.53+0.41*gust+0.29*a-offset*53.1);
                vec3 green = mix(vec3(0.037,0.061,0.009),vec3(0.369,0.339,0.041),sq(face));
                vec3 straw = mix(vec3(0.293,0.107,0.009),vec3(1.491,0.683,0.141),face);
                vec3 blade = mix(green,straw,sq(flame)*smoothstep(0.357,0.821,u));
                blade *= (0.43+1.931*sq(u))*plant.z*(0.751+0.791*lane);
                blade += vec3(1.911,1.071,0.271)*(0.197+3.731*glow)*sq(ear*hull+0.271*face);
                float speckle = hashCell(ivec2(floor(vec2(y*371.0,ax*13.71+3.73*y))));
                float awn = sq(sq(sat(r*93.11+0.911)));
                blade *= 0.491+0.861*speckle;
                blade += vec3(2.871,1.173,0.193)*sq(plant.z)*awn*sq(u)*sq(speckle);
                float cover = (1.0-smoothstep(-blur,blur,r))*smoothstep(0.113,0.531,d);
                cover *= (1.0-smoothstep(7.13,9.071,span))*smoothstep(-0.033,0.019,y)*density;
                color += trans*cover*blade;
                trans *= 1.0-cover;
                if (trans<0.53) { depth = min(d,depth); }
            }
        }
    }
    color += trans*back.rgb;
    vec3 delta = ray-sun();
    float angle = atan(delta.y,delta.x+0.000001);
    float beams = pow(abs(cos(5.0*angle)),21.0)*exp(-12.0*solar);
    float light = 0.063+0.771*smoothstep(0.591,6.37,depth);
    vec3 air = vec3(2.89,1.13,0.141)*(0.111*glow*light+1.311*beams*light);
    air += vec3(4.11,1.717,0.491)*exp(-27.0*solar);
    return vec4(color+air,depth);
}

void main() { fragColor = draw(v_texCoord); }
