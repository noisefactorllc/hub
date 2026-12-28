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
    ascend: f32,
    bankAngle: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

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

fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}



// The procession ascends on a rising curve. Keep the distant bends
// in the same frame as the nearest steps and the wind-carved valley.
fn procession(z: f32, t: f32) -> f32 {
    var a: f32 = 0.197*z+0.471*sin(t)+0.131*cos(2.0*t);
    return 0.061*z-(2.17+0.041*z)*sin(a)+0.37*sin(t*2.0+0.051*z);
}

@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

fn rigDivide(d: f32) -> f32 {
    if (abs(d) > 0.00001) { return d; }
    if (d < 0.0) { return -0.00001; }
    return 0.00001;
}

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

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var z: f32 = 0.78*(uniforms.approach-0.5);
    return vec3f(0.53*procession(z,t)+0.197+0.82*(uniforms.travel-0.5),0.961+0.539*uniforms.altitude+0.023*sin(t*16.0),z);
}
fn camera() -> vec3f {
    var origin: vec3f = authoredEye();
    if (!rigChanged()) { return origin; }
    var pos: vec3f = rigOrigin(origin,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Follow the moving treads over the central valley. Outside the path
    // the track rises with the slip faces and clears the standing stones.
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var s: f32 = clamp(pos.z/0.81,-5.0,122.0);
    var riser: f32 = s*(0.171+0.031*uniforms.ascend)+0.00311*sq(max(0.0,s-11.0));
    // Measure width across the path, including the bends where a tread
    // spans more of the x axis at a fixed depth.
    var slope: f32 = (procession(pos.z+0.405,t)-procession(pos.z-0.405,t))/0.81;
    var offset: f32 = abs(pos.x-procession(pos.z,t))/sqrt(1.0+slope*slope);
    var aisle: f32 = 1.0-smoothstep(1.9,3.71,offset);
    var flank: f32 = smoothstep(0.73,3.73,abs(pos.x-procession(pos.z,0.0)));
    var sand: f32 = -0.64+0.046*clamp(pos.z,-29.0,37.0);
    var swell: f32 = 3.61+1.69*smoothstep(5.11,12.0,pos.z)+0.39*smoothstep(3.0,5.0,pos.z);
    var crest: f32 = sand+flank*swell+0.461;
    // The banked outer edge and its finials rise above the tread center.
    var advance: f32 = clamp(pos.z,0.0,98.0);
    var guard: f32 = 0.871+0.005*advance+(0.20+0.0115*advance)*smoothstep(0.42,1.50,offset);
    var tread: f32 = mix(crest,max(crest,riser+guard),aisle);
    // The entrance spires in the pose pass stand proud of the dune envelope.
    var gate: vec2f = vec2f(-5.019,5.727);
    if (pos.x>0.0) { gate = vec2f(4.61,5.493); }
    var approachGate: f32 = 1.0-smoothstep(0.47,2.8,length(pos.xz-gate));
    tread = mix(tread,max(tread,6.58),approachGate);
    var change: f32 = length(pos-origin);
    var rise: f32 = max(0.0,tread-pos.y);
    var headroom: f32 = rise*rise/(0.241+rise);
    pos.y += headroom*smoothstep(0.0,1.37,change);
    return pos;
}
fn viewRay(uv: vec2f, eye: vec3f) -> vec3f {
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.29);
    if (rigChanged()) { film *= rigFov(); }
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    film = turn(film,0.064*uniforms.bankAngle*sin(phase+0.37));
    var yz: vec2f = turn(vec2f(film.y,0.947),-(0.214+0.033*sin(phase*2.0)));
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.021+0.019*cos(phase+0.71));
    if (!rigChanged()) { return normalize(vec3f(xz.x,yz.x,xz.y)); }
    // Compensate for lifting the eye over obstructions when circling
    // the procession. Keep the hand-held pitch on top of that correction.
    var startEye: vec3f = authoredEye();
    var requested: vec3f = rigOrigin(startEye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    var lift: f32 = eye.y-requested.y;
    var ahead: vec3f = vec3f(-viewMatrix[0].z,-viewMatrix[1].z,viewMatrix[2].z);
    var toward: vec2f = startEye.xz+vec2f(0.0,6.0)-eye.xz;
    var lateral: f32 = smoothstep(0.25,2.7,length(requested.xz-startEye.xz));
    var aim: f32 = sat(dot(toward,ahead.xz)/max(0.41,length(toward)));
    var pitch: f32 = atan(lift/max(5.81,length(toward)))*aim*lateral;
    var sweep: vec2f = turn(vec2f(yz.x,xz.y),pitch);
    return rigDirection(normalize(vec3f(xz.x,sweep.x,sweep.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
// World-aligned sheets, each with its own wind phase and focus distance.
fn scatter(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = 0; k < 7; k++) {
        var z: f32 = f32(k)*2.45+1.5;
        var dist: f32 = (z-eye.z)/rigDivide(ray.z);
        if (dist <= 0.25 || dist >= depth) { continue; }
        var p: vec2f = eye.xy+ray.xy*dist;
        var span: f32 = 0.56+0.04*z;
        var flow: vec2f = (p-(vec2f(1.3*sin(t+z),0.56*cos(t*2.0+z))))/span+vec2f(z*17.0);
        var cell: vec2f = floor(flow);
        var id: f32 = hashCell(vec2i(cell));
        var shift: vec2f = vec2f(id,hashCell(vec2i(cell+vec2f(3.0,27.0))));
        var delta: vec2f = fract(flow)-vec2f(0.5)-(shift-vec2f(0.5))*0.51;
        delta += vec2f(sin(t*2.0+id*42.0),cos(t+id*75.0))*0.078;
        var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
        var rad: f32 = (0.0027+0.004*id+blur+dist*0.00074)/span;
        var r: f32 = dot(delta,delta)/sq(rad);
        var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
        var fade: f32 = (1.0-smoothstep(0.101,0.159,length(delta)))*smoothstep(0.25,1.35,dist)*smoothstep(0.0,0.44,depth-dist);
        light += vec3f(0.347,0.491,1.931)*(exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
    }
    return light*uniforms.motes*0.51;
}


// A sheaf of inclined dust sheets flows along the falling arc. The
// horizontal transport happens before the bend, never across the plume.
fn stardust(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var sum: vec3f = vec3f(0.0);
    for (var j: i32 = 0;j<7;j++) {
        var k: f32 = f32(j)-3.0;
        var d: f32 = (7.51+k*0.331-eye.z-0.429*eye.x)/rigDivide(ray.z+0.429*ray.x);
        if (d<0.51 || d>depth+0.11) { continue; }
        var p: vec3f = eye+ray*d;
        var y: f32 = 1.811-0.541*p.x+0.043*k+0.271*sin(p.x*1.117+t+0.441*k);
        var gap: f32 = p.y-y;
        if (abs(gap)>1.27) { continue; }
        var u: f32 = p.x*1.31+k*13.13;
        var ribbon: f32 = exp(-sq(gap*4.71));
        var wind: f32 = 0.57+0.43*sin(2.0*u-3.0*t);
        var fog: f32 = ribbon*(0.113+wind)*0.056;
        var scale: f32 = 9.1+0.89*k;
        var st: vec2f = vec2f(p.x*scale-t*6.366197724,gap*scale)+vec2f(59.0*k);
        var cell: vec2f = floor(st);
        var seed: vec2f = vec2f(cell.x-40.0*floor(cell.x/40.0),cell.y);
        var id: f32 = hashCell(vec2i(seed));
        var local: vec2f = fract(st)-vec2f(0.5)-0.409*(vec2f(id,hashCell(vec2i(seed+vec2f(17.0,31.0))))-vec2f(0.5));
        var blur: f32 = 0.008*abs(d-5.0-6.0*uniforms.focus);
        var rad: f32 = min(0.103,0.051+0.043*id+blur);
        var radius: f32 = dot(local,local)/sq(rad);
        var glint: f32 = (exp(-radius)+0.073*exp(-0.1*radius))/(1.0+7.1*blur);
        var pulse: f32 = sq(sq(0.51+0.49*sin(t*4.0+id*63.117)))*smoothstep(0.47,0.91,id);
        var flow: f32 = (0.421+1.69*wind)*pulse*exp(-sq(gap*2.19));
        var nova: f32 = smoothstep(0.917,0.99,id);
        glint += nova*(3.611*exp(-0.551*radius)+0.37*exp(-0.209*radius));
        // Compact support keeps the whole halo inside its jittered cell.
        glint *= 1.0-smoothstep(0.171,0.287,length(local));
        var visible: f32 = smoothstep(-0.107,0.29,depth-d)*smoothstep(0.251,1.37,p.y+0.71);
        sum += visible*(vec3f(0.007,0.137,0.911)*fog+vec3f(0.491,1.47,5.331)*flow*glint);
    }
    return sum*uniforms.motes;
}

// Walk the wind-displaced grid in world space. The support of each
// drifting mote fits entirely within its cell, including the soft halo.
fn airMotes(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var span: f32 = 1.21;
    var wind: vec3f = vec3f(0.91*sin(t),0.56*cos(t*2.0),0.39*sin(2.0*t+1.13));
    var start: vec3f = (eye-wind)/span;
    var cell: vec3f = floor(start);
    var direction: vec3f = 2.0*step(vec3f(0.0),ray)-vec3f(1.0);
    var stride: vec3f = vec3f(span)/max(abs(ray),vec3f(0.0000001));
    var nextT: vec3f = (vec3f(0.5)+0.5*direction-fract(start))*direction*stride;
    var limit: f32 = min(depth,21.0);
    var light: f32 = 0.0;
    for (var j: i32 = 0; j<36; j++) {
        var key: vec2f = cell.xy+cell.z*vec2f(71.0,127.0);
        var id: f32 = hashCell(vec2i(key));
        var shift: vec3f = vec3f(id,hashCell(vec2i(key+vec2f(3.0,27.0))),hashCell(vec2i(key+vec2f(41.0,5.0))));
        var drift: vec3f = vec3f(sin(t*2.0+id*42.0),cos(t+id*75.0),sin(t+id*17.0));
        var p: vec3f = (cell-start+vec3f(0.5)+(shift-vec3f(0.5))*0.51-0.078*drift)*span;
        var dist: f32 = dot(p,ray);
        var off: vec3f = p-ray*dist;
        var separation: f32 = dot(off,off);
        if (dist>0.25 && dist<limit && separation<sq(0.159*span)) {
            var blur: f32 = 0.0024*abs(dist-6.0*uniforms.focus-1.2);
            var rad: f32 = 0.0027+0.004*id+blur+dist*0.00074;
            var r: f32 = separation/sq(rad);
            var shine: f32 = sq(sq(0.5+0.5*sin(3.0*t+id*73.0)));
            var fade: f32 = (1.0-smoothstep(0.101,0.159,sqrt(separation)/span))*smoothstep(0.25,1.35,dist);
            fade *= smoothstep(0.0,0.44,depth-dist)*(1.0-smoothstep(16.2,21.0,dist));
            light += (exp(-r)+0.058*exp(-0.14*r))*fade*shine/(1.0+blur*82.0);
        }
        var crossing: f32 = min(nextT.x,min(nextT.y,nextT.z));
        if (crossing>=limit) { break; }
        var hop: vec3f = step(nextT,vec3f(crossing));
        cell += hop*direction;
        nextT += hop*stride;
    }
    return vec3f(0.347,0.491,1.931)*light*uniforms.motes*0.51;
}

// Clip against a band in the local coordinates of the falling stream.
// A parallel ray inside the band sees the particles along its path.
fn arcInterval(segment: vec2f, offset: f32, slope: f32, width: f32) -> vec2f {
    if (abs(slope)<0.0000001) {
        if (abs(offset)>width) { return vec2f(1.0,0.0); }
        return segment;
    }
    var a: f32 = (-width-offset)/slope;
    var b: f32 = (width-offset)/slope;
    return vec2f(max(segment.x,min(a,b)),min(segment.y,max(a,b)));
}

fn arcCrest(x: f32, k: f32, t: f32) -> f32 {
    return 1.811-0.541*x+0.043*k+0.271*sin(x*1.117+t+0.441*k);
}

// Reconstruct the moving particle centers from the original wrapped
// coordinates. Evaluate round glints perpendicular to the viewing ray.
fn arcDust(eye: vec3f, ray: vec3f, depth: f32, t: f32) -> vec3f {
    var sum: vec3f = vec3f(0.0);
    var slope: f32 = ray.z+0.429*ray.x;
    var cellRate: f32 = max(abs(ray.x),abs(ray.y+0.541*ray.x)+0.303*abs(ray.x));
    for (var j: i32 = 0; j<7; j++) {
        var k: f32 = f32(j)-3.0;
        var z: f32 = 7.51+k*0.331;
        var scale: f32 = 9.1+0.89*k;
        // Overlap neighboring wind bands so grazing rays see a volume.
        var width: f32 = 0.331+0.263/scale;
        var segment: vec2f = vec2f(0.17,min(72.0,depth+0.11));
        segment = arcInterval(segment,eye.z+0.429*eye.x-z,slope,width);
        segment = arcInterval(segment,eye.y+0.541*eye.x-1.811-0.043*k,ray.y+0.541*ray.x,1.58);
        if (segment.y<=segment.x) { continue; }
        var span: f32 = segment.y-segment.x;
        var steps: f32 = clamp(ceil(span*scale*cellRate*3.71),5.0,144.0);
        var previous: vec2f = vec2f(100000.0);
        var fog: f32 = 0.0;
        for (var i: i32 = 0; i<144; i++) {
            if (f32(i)>=steps) { break; }
            var d: f32 = segment.x+span*(f32(i)+0.5)/steps;
            var p: vec3f = eye+ray*d;
            var gap: f32 = p.y-arcCrest(p.x,k,t);
            var u: f32 = p.x*1.31+k*13.13;
            var wind: f32 = 0.57+0.43*sin(2.0*u-3.0*t);
            var veilT: f32 = smoothstep(0.17,0.67,d)*smoothstep(-0.107,0.29,depth-d);
            veilT *= smoothstep(0.251,1.37,p.y+0.71)*(1.0-smoothstep(46.0,72.0,d));
            var across: f32 = p.z+0.429*p.x-7.51;
            var weight: f32 = 1.0-smoothstep(0.0,0.331,abs(across-0.331*k));
            weight *= (1.0-smoothstep(0.53,1.31,abs(across)))*smoothstep(-24.0,-8.0,p.x);
            fog += exp(-sq(gap*4.71))*(0.113+wind)*0.056*veilT*weight;
            var st: vec2f = vec2f(p.x*scale-t*6.366197724,gap*scale)+vec2f(59.0*k);
            var cell: vec2f = floor(st);
            if (all(cell==previous)) { continue; }
            previous = cell;
            var seed: vec2f = vec2f(cell.x-40.0*floor(cell.x/40.0),cell.y);
            var id: f32 = hashCell(vec2i(seed));
            var jitter: vec2f = vec2f(0.5)+0.409*(vec2f(id,hashCell(vec2i(seed+vec2f(17.0,31.0))))-vec2f(0.5));
            var origin: vec2f = (cell+jitter-vec2f(59.0*k)+vec2f(t*6.366197724,0.0))/scale;
            var x: f32 = origin.x;
            var height: f32 = origin.y;
            // Carry the lateral offset with each particle through the phase wrap.
            var drift: f32 = 0.295*(hashCell(vec2i(seed+vec2f(37.0,11.0)))+hashCell(vec2i(seed+vec2f(23.0,53.0)))-1.0);
            drift += 0.035*sin(2.0*t+0.77*x+id*48.0);
            var center: vec3f = vec3f(x,arcCrest(x,k,t)+height,z-0.429*x+drift);
            var rel: vec3f = center-eye;
            var dist: f32 = dot(rel,ray);
            if (dist<=0.17 || dist>=depth+0.11) { continue; }
            var separation: f32 = length(rel-ray*dist)*scale;
            if (separation>=0.231) { continue; }
            var blur: f32 = 0.008*abs(dist-5.0-6.0*uniforms.focus);
            var rad: f32 = min(0.103,0.051+0.043*id+blur);
            var radius: f32 = sq(separation/rad);
            var glint: f32 = (exp(-radius)+0.073*exp(-0.1*radius))/(1.0+7.1*blur);
            var pulse: f32 = sq(sq(0.51+0.49*sin(t*4.0+id*63.117)))*smoothstep(0.47,0.91,id);
            var gust: f32 = 0.57+0.43*sin(2.0*(x*1.31+k*13.13)-3.0*t);
            var flow: f32 = (0.421+1.69*gust)*pulse*exp(-sq(height*2.19));
            var nova: f32 = smoothstep(0.917,0.99,id);
            glint += nova*(3.611*exp(-0.551*radius)+0.37*exp(-0.209*radius));
            glint *= 1.0-smoothstep(0.151,0.231,separation);
            var visible: f32 = smoothstep(-0.107,0.29,depth-dist)*smoothstep(0.251,1.37,center.y+0.71);
            visible *= smoothstep(0.17,0.67,dist)*(1.0-smoothstep(46.0,72.0,dist));
            visible *= (1.0-smoothstep(0.53,1.31,abs(0.331*k+drift)))*smoothstep(-24.0,-8.0,x);
            sum += visible*vec3f(0.491,1.47,5.331)*flow*glint;
        }
        sum += vec3f(0.007,0.137,0.911)*fog*min(2.1,span/0.331)/steps;
    }
    return sum*uniforms.motes;
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var sampleColor: vec4f = textureLoad(worldTex,pixel,0);
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv,eye);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var moved: f32 = 0.0;
    if (rigChanged()) {
        var tilt: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
        tilt = max(tilt,length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0)));
        moved = smoothstep(0.0,0.31,max(max(tilt,0.47*length(eye-authoredEye())),abs(rigFov()-1.0)));
    }
    var radiance: vec3f = sampleColor.rgb;
    if (moved<1.0) {
        radiance += scatter(eye,ray,sampleColor.a,t);
        radiance += stardust(eye,ray,sampleColor.a,t);
    }
    if (moved>0.0) {
        var air: vec3f = airMotes(eye,ray,sampleColor.a,t)+arcDust(eye,ray,sampleColor.a,t);
        radiance = mix(radiance,sampleColor.rgb+air,moved);
    }
    var halo: vec3f = vec3f(0.0);
    var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    for (var i: i32 = 0; i < 8; i++) {
        var a: f32 = f32(i)*2.39996;
        var delta: vec2f = vec2f(cos(a),sin(a))*(0.96+0.14*f32(i*i))*uniforms.resolution.y/720.0;
        var spill: vec3f = textureLoad(worldTex,clamp(pixel+vec2i(round(delta)),vec2i(0),hi),0).rgb;
        halo += max(spill-vec3f(0.54),vec3f(0.0));
    }
    radiance += halo*0.041;
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.007;
    return vec4f(clamp(expose(radiance)+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
