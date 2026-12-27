// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    bloom: f32,
    sunset: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var standTex: texture_2d<f32>;
@group(0) @binding(3) var windrowTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn flank(v: f32) -> f32 { return step(0.0,v)*2.0-1.0; }
fn pathX(z: f32) -> f32 {
    var k: f32 = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
fn soilAt(x: f32) -> f32 { return 0.061*x+0.041*abs(x); }

@group(0) @binding(4) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(5) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn shotEye() -> vec3f {
    var t: f32 = wave();
    var z: f32 = 10.0*fract(uniforms.time)+0.327*(uniforms.approach-0.5);
    return vec3f(0.831*pathX(z)+0.203*(uniforms.travel-0.5)+0.051*sin(t*2.0),0.978+0.267*(uniforms.altitude-0.59)+0.037*sin(t*3.0),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    // Ease the moving eye into the outer beds and keep it above both slopes.
    var side: f32 = max(0.0,abs(eye.x)-3.5);
    eye.x = sign(eye.x)*(min(abs(eye.x),3.5)+1.7*side/(1.7+side));
    var forward: f32 = eye.z-shotEye().z;
    var reach: f32 = max(0.0,abs(forward)-4.0);
    eye.z = shotEye().z+sign(forward)*(min(abs(forward),4.0)+2.0*reach/(2.0+reach));
    var floorY: f32 = soilAt(eye.x)+0.23;
    if (eye.y<floorY+0.28) { eye.y = floorY+0.0784/(floorY+0.56-eye.y); }
    if (eye.y>3.0) { eye.y = 3.0+3.0*(eye.y-3.0)/eye.y; }
    return eye;
}
fn juneView() -> f32 {
    var shift: f32 = max(length(camera()-shotEye()),abs(viewTanHalfFov/0.5773502691896258-1.0));
    var angle: f32 = max(length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0)),length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0)));
    return smoothstep(0.0,0.50,max(shift,angle));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*cos(2.0*t+0.5));
    var yz: vec2f = turn(vec2f(film.y,0.954),0.081+0.019*sin(t+0.86));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.103*(uniforms.travel-0.5)-0.021*cos(t)+0.023*sin(2.0*t));
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn sun() -> vec3f { return normalize(vec3f(-0.497,0.119+0.061*uniforms.sunset,1.0)); }
// Rows are addressed by their ground coordinate, independent of the
// direction in which a particular pixel sees the moving meadow.
fn meadowRow(index: f32, first: f32) -> vec4f {
    var row: f32 = index-60.0*floor(index/60.0);
    var gust: vec4f = vec4f(0.0);
    var slot: f32 = (index-first)-60.0*floor((index-first)/60.0);
    if (slot<56.0) {
        gust = textureLoad(windrowTex,vec2i(i32(slot),0),0);
    } else {
        gust = vec4f(hashCell(vec2i(vec2f(71.0,row))),hashCell(vec2i(vec2f(17.0,row))),
                    0.319*sin(wave()*3.0+row*1.117),sin(row*5.31));
    }
    return vec4f((index+0.37+0.251*gust.x)/6.0,gust.yzw);
}

fn draw(uv: vec2f) -> vec4f {
    var ray: vec3f = viewRay(uv);
    var eye: vec3f = camera();
    var back: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var first: f32 = floor(eye.z*6.0);
    var t: f32 = wave();
    var extent: f32 = juneView();
    var solar: f32 = length(ray-sun());
    var glow: f32 = exp(-5.73*solar);
    var trans: f32 = 1.0;
    var depth: f32 = back.a;
    var color: vec3f = vec3f(0.0);
    var unit: f32 = 0.717/min(uniforms.resolution.y,uniforms.resolution.x*1.23);
    unit *= rigFov();
    var horizontal: f32 = length(ray.xz);
    var ySlope: f32 = ray.y-soilAt(ray.x);
    var gap: f32 = eye.y-soilAt(eye.x)-0.91;
    var entry: f32 = 0.0;
    if (gap>0.0) { entry = gap/max(0.00001,-ySlope); }
    if (entry<back.a && (gap<=0.0 || ySlope<0.0)) {
        // The principal rows run across the track. The returning runs
        // alternate the lean of their stems relative to the hillside,
        // so a side or overhead ray sees real depth in the canopy.
        var tilt: f32 = 0.537;
        var lean: f32 = tilt*(eye.y-0.061*eye.x);
        var slope: f32 = tilt*(ray.y-0.061*ray.x);
        var origin: vec3f = vec3f(eye.z,eye.x+lean,eye.x-lean);
        var dir: vec3f = vec3f(ray.z,ray.x+slope,ray.x-slope);
        var sense: vec3f = vec3f(flank(dir.x),flank(dir.y),flank(dir.z));
        var inv: vec3f = sense/max(abs(dir),vec3f(0.00001));
        var pitch: vec3f = vec3f(1.0,2.0,2.0);
        var index: vec3f = floor((origin+entry*dir)*6.0/pitch)*pitch+vec3f(0.0,0.0,1.0);
        var nextT: vec3f = vec3f(10000.0);
        var rows: array<vec4f,3>;
        for (var k: i32 = 0; k<3; k++) {
            if (k>0 && extent<=0.0) { break; }
            if (abs(dir[k])<0.00001) { continue; }
            rows[k] = meadowRow(index[k],first);
            nextT[k] = (rows[k].x-origin[k])*inv[k];
        }
        for (var j: i32 = 0; j<96; j++) {
            var axis: i32 = 0;
            if (nextT.y<nextT.x) { axis = 1; }
            if (nextT.z<nextT[axis]) { axis = 2; }
            var d: f32 = nextT[axis];
            if (d>=back.a || trans<0.019) { break; }
            var gusts: vec4f = rows[axis];
            var key: f32 = index[axis];
            var row: f32 = key-60.0*floor(key/60.0);
            var span: f32 = d*horizontal;
            if (axis==0) { span = mix(abs(gusts.x-eye.z),span,extent); }
            if (span>=9.071) {
                nextT[axis] = 10000.0;
                continue;
            }
            index[axis] += pitch[axis]*sense[axis];
            rows[axis] = meadowRow(index[axis],first);
            nextT[axis] = (rows[axis].x-origin[axis])*inv[axis];
            if (d<0.109) { continue; }
            var p: vec2f = eye.xy+d*ray.xy;
            var y: f32 = p.y-soilAt(p.x);
            if (y>0.917 && ySlope>=0.0) { break; }
            if (y>0.917 || y< -0.039) { continue; }
            var phase: f32 = t*2.0+row*0.314159265+0.691*p.x;
            var crossX: f32 = 0.0;
            var crossZ: f32 = 0.0;
            var density: f32 = 1.0;
            if (axis!=0) {
                var signLean: f32 = (3.0-2.0*f32(axis))*tilt;
                crossX = gusts.x/(1.0+0.041*signLean*flank(gusts.x));
                crossZ = 10.0*fract((eye.z+d*ray.z)*0.1);
                phase = t*2.0+row*0.314159265+0.628318531*crossZ;
                density = extent*smoothstep(0.0,0.47,abs(dir[axis]));
            }
            var gust: f32 = uniforms.wind*sin(phase)+gusts.z;
            var lane: f32 = gusts.y;
            var x: f32 = p.x-sq(y)*(0.391*gust+0.771*(lane-0.41))-0.189*y*gusts.w;
            var ax: f32 = x*32.0+512.0;
            if (axis!=0) {
                var sway: f32 = sq(y)*(0.391*gust+0.771*(lane-0.41))+0.189*y*gusts.w;
                ax = (crossZ-0.61*sway)*32.0;
            }
            var i: i32 = i32(floor(ax));
            var blur: f32 = min(0.009,d*unit);
            for (var k: i32 = -1; k<=1; k++) {
                var column: i32 = i+k;
                if (axis!=0) {
                    column = column-320*i32(floor(f32(column)/320.0))+704*(axis-1);
                } else if (column<0 || column>=1024) {
                    continue;
                }
                var plant: vec4f = textureLoad(standTex,vec2i(column,i32(row)),0);
                if (axis!=0 && abs(crossX)<1.0) {
                    var rootZ: f32 = (f32(i+k)+0.5)/32.0;
                    var margin: f32 = abs(crossX-pathX(rootZ))+0.083*(plant.w-0.5)+0.079*(lane-0.5);
                    plant.x *= smoothstep(0.071,0.527,margin);
                }
                if (plant.x<0.029 || y>plant.x+blur) { continue; }
                var a: f32 = plant.w;
                var fy: f32 = y/plant.x;
                var u: f32 = sat(fy);
                var offset: f32 = (ax-f32(i+k)-0.5)/32.0+(a-0.5)*0.0121-y*plant.y*0.329;
                var w: f32 = 0.00047+(0.0017+0.0021*a)*(1.0-u);
                if (abs(offset)>0.032+blur) { continue; }
                var r: f32 = abs(offset)-w;
                var fan: f32 = abs(offset+(a-0.5)*0.0093*(1.0-u));
                var curl: f32 = (0.0211-0.01*u)*sin(fy*5.37+a*5.911);
                var leaf: f32 = abs(fan-abs(curl))-0.00497*(1.0-u);
                leaf = max(leaf,y-plant.x*(0.47+0.291*a));
                var ear: f32 = smoothstep(0.883,0.961,u)*step(0.867,a);
                var hull: f32 = fract(71.13*fy+71.13*offset+a*7.31);
                r -= ear*sqrt(sat(10.0*(1.0-u)))*(0.0017+0.0021*hull);
                r = min(r,leaf);
                if (r>blur) { continue; }
                var flame: f32 = sat((a-0.31)*1.61);
                var face: f32 = sat(0.53+0.41*gust+0.29*a-offset*53.1);
                var green: vec3f = mix(vec3f(0.037,0.061,0.009),vec3f(0.369,0.339,0.041),sq(face));
                var straw: vec3f = mix(vec3f(0.293,0.107,0.009),vec3f(1.491,0.683,0.141),face);
                var blade: vec3f = mix(green,straw,sq(flame)*smoothstep(0.357,0.821,u));
                blade *= (0.43+1.931*sq(u))*plant.z*(0.751+0.791*lane);
                blade += vec3f(1.911,1.071,0.271)*(0.197+3.731*glow)*sq(ear*hull+0.271*face);
                var speckle: f32 = hashCell(vec2i(floor(vec2f(y*371.0,ax*13.71+3.73*y))));
                var awn: f32 = sq(sq(sat(r*93.11+0.911)));
                blade *= 0.491+0.861*speckle;
                blade += vec3f(2.871,1.173,0.193)*sq(plant.z)*awn*sq(u)*sq(speckle);
                var cover: f32 = (1.0-smoothstep(-blur,blur,r))*smoothstep(0.113,0.531,d);
                cover *= (1.0-smoothstep(7.13,9.071,span))*smoothstep(-0.033,0.019,y)*density;
                color += trans*cover*blade;
                trans *= 1.0-cover;
                if (trans<0.53) { depth = min(d,depth); }
            }
        }
    }
    color += trans*back.rgb;
    var delta: vec3f = ray-sun();
    var angle: f32 = atan2(delta.y,delta.x+0.000001);
    var beams: f32 = pow(abs(cos(5.0*angle)),21.0)*exp(-12.0*solar);
    var light: f32 = 0.063+0.771*smoothstep(0.591,6.37,depth);
    var air: vec3f = vec3f(2.89,1.13,0.141)*(0.111*glow*light+1.311*beams*light);
    air += vec3f(4.11,1.717,0.491)*exp(-27.0*solar);
    return vec4f(color+air,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
