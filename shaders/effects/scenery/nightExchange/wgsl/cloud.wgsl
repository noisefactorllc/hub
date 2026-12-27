// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    energy: f32,
    transit: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var vaporTex: texture_2d<f32>;
@group(0) @binding(3) var solarTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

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

fn nightView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    return vec3f(-0.437+0.73*(uniforms.travel-0.5),1.219+0.581*(uniforms.altitude-0.5),-1.39+2.31*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0);
    // Approach the wet surface tangentially without crossing the rails.
    if (eye.y<0.51) { eye.y = 0.32+0.0361/(0.7-eye.y); }
    // Carry the raised rig over the moving car roofs and the overhead lines.
    var along: f32 = dot(eye.xz-vec2f(0.0,15.1),vec2f(0.6645,0.7473));
    var across: f32 = dot(eye.xz-vec2f(0.0,15.1),vec2f(-0.7473,0.6645));
    var trestle: f32 = smoothstep(-35.0,-28.0,along)*(1.0-smoothstep(67.0,74.0,along));
    trestle *= 1.0-smoothstep(2.31,5.19,abs(across));
    if (eye.y<12.47) {
        var clearY: f32 = 11.83+0.4096/(13.11-eye.y);
        eye.y = mix(eye.y,clearY,trestle*smoothstep(3.71,5.93,eye.y));
    }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var tall: f32 = 1.0-smoothstep(0.641,1.47,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.327);
    if (rigChanged()) { film *= rigFov(); }
    film = turn(film,0.013*sin(t));
    var yz: vec2f = turn(vec2f(film.y,0.973-0.127*tall),-0.149+0.061*(uniforms.altitude-0.5)+0.013*sin(t));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.079*(uniforms.travel-0.5)-0.071+0.27*tall);
    let axis = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return axis; }
    return rigDirection(axis,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn volumeAt(p: vec3f) -> vec2f {
    var q: vec3f = min(fract(p)*64.0,vec3f(63.99991));
    var z: f32 = floor(q.z);
    var tile: vec2f = vec2f(z-8.0*floor(z/8.0),floor(z/8.0));
    var coord: vec2f = q.xy+tile*65.0;
    let i = vec2i(coord);
    let u = fract(coord);
    let a = mix(textureLoad(vaporTex,i,0),textureLoad(vaporTex,i+vec2i(1,0),0),u.x);
    let b = mix(textureLoad(vaporTex,i+vec2i(0,1),0),textureLoad(vaporTex,i+vec2i(1,1),0),u.x);
    let f = mix(a,b,u.y);
    return mix(f.xz,f.yw,fract(q.z));
}
fn sun() -> vec3f { return normalize(vec3f(-0.42,0.28,1.0)); }
fn transmission(p: vec3f) -> f32 {
    var xy: vec2f = (p.xy-p.z*sun().xy/sun().z)/0.077+vec2f(255.5,127.5);
    if (min(xy.x,xy.y) < 0.0 || xy.x > 510.99 || xy.y > 254.99) { return 1.0; }
    var base: vec2i = vec2i(floor(xy));
    var f: vec2f = fract(xy);
    var z: vec4f = vec4f(textureLoad(solarTex,base,0).x,textureLoad(solarTex,base+vec2i(1,0),0).x,
                  textureLoad(solarTex,base+vec2i(0,1),0).x,textureLoad(solarTex,base+vec2i(1,1),0).x);
    var amount: vec4f = smoothstep(vec4f(-0.15),vec4f(0.36),vec4f(p.z)-z+vec4f(0.29));
    var light: f32 = mix(mix(amount.x,amount.y,f.x),mix(amount.z,amount.w,f.x),f.y);
    var border: f32 = min(min(xy.x,xy.y),min(511.0-xy.x,255.0-xy.y));
    return mix(1.0,light,smoothstep(0.0,19.0,border));
}
// Integrate steam between the railings, the bridge and the skyline.
// Each channel terminates at a different world-space distance.
fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var u: f32 = fract(uniforms.time);
    var away: f32 = nightView();
    var bins: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<3;k++) {
        var width: f32 = exp2(f32(k));
        for (var j: i32 = 0; j<5;j++) {
            var dist: f32 = 2.0+7.0*(width-1.0)+(f32(j)+0.5)*1.4*width;
            var p: vec3f = eye+ray*dist;
            var q: vec3f = p*vec3f(0.041,0.071,0.04);
            var field: vec2f = volumeAt(q-vec3f(u,u,0.0));
            var drag: f32 = 0.139*field.x+0.0058*field.y;
            var plume: vec2f = volumeAt(q*3.61+vec3f(drag)-vec3f(u,3.0*u,0.0));
            var rho: f32 = smoothstep(0.349,0.689,0.59*field.x+0.41*plume.x+0.0083*plume.y);
            var y: f32 = p.y;
            var low: f32 = exp(-0.61*abs(y-1.031+1.91*(field.x-0.5)));
            var burst: f32 = exp(-0.237*dot(p.xz-vec2f(-1.83,10.3),p.xz-vec2f(-1.83,10.3)));
            var hot: f32 = burst*exp(-0.41*abs(y-1.73));
            if (away>0.0) {
                var rear: vec2f = p.xz-vec2f(-2.41,-9.67);
                hot += 0.47*away*exp(-0.151*dot(rear,rear)-0.56*abs(y-1.37));
                rho *= mix(1.0,smoothstep(-0.073,0.21,y),away);
            }
            var shade: f32 = 0.391+0.739*transmission(p);
            var high: f32 = exp(-0.051*abs(y-4.17));
            bins[k] += rho*shade*(0.241*high+0.761*low+5.91*hot)*0.20;
        }
    }
    // Hot trackside vent with a cooler entrained outer rim.
    var mid: f32 = (11.71-eye.z)/max(0.01,ray.z);
    // Center the sampling interval on the ray's closest approach to
    // the steam column, independent of the sign of its z component.
    var vent: f32 = dot(vec3f(-1.541,1.971,11.71)-eye,ray);
    if (away>0.0) { mid = mix(mid,vent,away); }
    var anchor: vec3f = eye+mid*ray;
    var amount: f32 = 0.0;
    if (mid> -2.4 && abs(anchor.x+1.241)<4.7 && anchor.y<6.39 && anchor.y> -3.0) {
        for (var j: i32 = 0; j<13; j++) {
            var sampleT: f32 = mid+(f32(j)-6.0)*(0.31+0.061*away);
            if (sampleT<=0.0) { continue; }
            var p: vec3f = eye+sampleT*ray;
            var q: vec3f = p*vec3f(0.184,0.176,0.173);
            var curl: vec2f = volumeAt(q-vec3f(0.0,u,0.0));
            var y: f32 = p.y;
            var drag: f32 = 0.143*curl.x+0.0043*curl.y;
            var noise: vec2f = volumeAt(q*3.14+vec3f(drag)-vec3f(u,3.0*u,0.0));
            var v: f32 = 0.63*curl.x+0.37*noise.x+0.0071*noise.y;
            var bend: vec2f = vec2f(0.143*y+1.63*(curl.x-0.5),2.11*(noise.x-0.5));
            var d: f32 = length(p.xz-vec2f(-1.241,11.71)+bend);
            var radius: f32 = max(0.21,0.381+0.227*y);
            var core: f32 = exp(-sq(d/radius))*smoothstep(0.04,1.26,y)*(1.0-smoothstep(2.31,4.26,y));
            amount += core*smoothstep(0.367,0.663,v)*0.56;
        }
    }
    // Steam from the distant pressure stacks curls above the trestle.
    var facing: bool = ray.x>0.101 && ray.y>0.106;
    if (facing || away>0.0) {
        var dist: f32 = 86.0/max(ray.z,0.01);
        var enabled: f32 = 0.0;
        if (facing) { enabled = 1.0; }
        if (away>0.0) {
            // Walk to the axis of a leaning steam stack in world space.
            enabled = mix(enabled,1.0,away);
        }
        var pt: vec3f = eye+ray*dist;
        for (var j: i32 = 0; j<3; j++) {
            var f: f32 = f32(j);
            var floorY: f32 = 22.1+10.9*fract(0.781*f);
            var falloff: f32 = 1.0;
            if (away>0.0) {
                var root: vec3f = vec3f(31.1+16.01*f,floorY,86.0);
                var axis: vec3f = normalize(vec3f(0.269,1.0,0.0));
                var transverse: vec3f = ray-axis*dot(ray,axis);
                var at: f32 = dot(root-eye,transverse)/max(0.00001,dot(transverse,transverse));
                var probe: vec3f = eye+ray*max(0.0,at);
                var spread: f32 = 0.91+0.219*clamp(probe.y-floorY,0.0,31.0);
                falloff = mix(1.0,smoothstep(0.0,0.79,at)*exp(-sq((probe.z-86.0)/spread)),away);
                pt = mix(eye+ray*dist,probe,away);
            }
            var h: f32 = pt.y-22.1-10.9*fract(0.781*f);
            var x: f32 = pt.x-31.1-16.01*f-0.269*h;
            if (h<0.0 || h>31.0 || abs(x)>17.0) { continue; }
            var wind: vec3f = pt*0.017-vec3f(u,u,0.0);
            var field: vec2f = volumeAt(wind);
            var drag: f32 = 0.181*field.x+0.0061*field.y;
            var fine: vec2f = volumeAt(pt*0.05423+vec3f(drag)+vec3f(-3.0*u,-3.0*u,u));
            var radius: f32 = 0.91+0.219*h;
            var chord: f32 = (x+13.31*(field.x-0.49))/radius;
            var fade: f32 = smoothstep(0.0,4.71,h)*(1.0-smoothstep(12.91,31.0,h));
            amount += enabled*falloff*exp(-sq(chord))*fade*smoothstep(0.317,0.71,0.69*field.x+0.31*fine.x);
        }
    }
    bins.w = amount;
    return bins;
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
