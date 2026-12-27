// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    weathering: f32,
    rain: f32,
    focus: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn cycle() -> f32 { return fract(uniforms.time)*6.28318530718; }
// The inboard ends of the shores and the shell use this same quadratic section.
fn spacing(i: f32) -> f32 { return 7.117+4.611*i; }
fn lamp(i: f32) -> vec3f { return vec3f(-3.611,4.731,spacing(i*2.0)+0.411); }

// Build the wirework once for both the direct and mirrored camera.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var k: f32 = f32(i);
    var groupId: i32 = i32(pixel.y)/2;
    var g: f32 = f32(groupId);
    var v: f32 = floor(pixel.y)-2.0*g;
    var t: f32 = cycle();
    var p: vec3f = vec3f(0.0);
    var r: f32 = 0.0;
    // The last half of the ladder atlas wraps around the nearest
    // ladder, with the upright rails meeting the hoops at their joints.
    if (groupId==3 && i>=40) {
        var h: f32 = k-40.0;
        var row: f32 = floor(h/7.0);
        var arc: f32 = h-7.0*row+v;
        r = 0.019;
        if (h>=35.0) {
            arc = h-34.0;
            row = 4.0*v;
            r = 0.013;
        }
        var az: f32 = 3.14159265*arc/7.0;
        p = vec3f(-3.891+0.493*sin(az),1.351+1.107*row,lamp(0.0).z+1.0065-0.2455*cos(az));
    } else if (groupId<4) {
        var bay: f32 = 2.0*g+floor(k/40.0);
        var z: f32 = lamp(bay).z;
        var j: f32 = k-40.0*floor(k/40.0);
        if (j<22.0) {
            p = vec3f(-3.891,0.251+0.279*j,z+0.761+0.491*v);
            r = 0.021;
        } else if (j<29.0) {
            p = vec3f(-5.491,6.141+1.171*v,z+1.317*(j-25.0));
            r = 0.044;
        } else if (j<31.0) {
            p = vec3f(-3.891-1.871*v,5.971,z+0.761+0.491*(j-29.0));
            r = 0.051;
        } else if (j<36.0) {
            var u: f32 = (j-31.0+v)/5.0;
            p = vec3f(-5.511,7.831-0.571*sin(u*3.14159265),z-4.611+9.222*u);
            r = 0.019;
        } else {
            p = vec3f(-5.511,6.031+1.81*v,z-4.611);
            r = 0.039;
        }
    } else if (groupId<10) {
        var id: f32 = floor((g-4.0)*0.5);
        var z: f32 = 18.311+17.719*id;
        var root: vec3f = vec3f(-6.39,6.13,z);
        var bearing: vec3f = vec3f(-6.39,9.731+1.317*id,z);
        var sway: f32 = 0.071*sin(t+id*2.11);
        var tip: vec3f = bearing+vec3f(5.21+1.171*id,2.171+0.511*cos(2.0*t+id),-0.71+0.611*sin(t+id));
        if (groupId%2==0) {
            var tier: f32 = floor(k/16.0);
            var limb: f32 = floor(k/4.0)-4.0*tier;
            var az: f32 = f32(i%4)*1.57079632679;
            var angle: f32 = az;
            var u: f32 = (tier+v)/5.0;
            if (limb==1.0) { angle += v*1.57079632679; }
            if (limb==2.0) { angle -= v*1.57079632679; }
            if (limb==3.0) { angle += v*1.57079632679; u = (tier+1.0)/5.0; }
            p = mix(root,bearing,u)+vec3f(cos(angle),0.0,sin(angle))*(1.011-0.411*u);
            r = 0.047;
            if (limb==0.0) { r = 0.111; }
        } else if (i<72) {
            var u: f32 = (floor(k/6.0)+v)/12.0;
            var off: f32 = f32(i%6);
            var az: f32 = 2.09439510239*off;
            if (off>2.5) { az += v*2.09439510239; }
            var w: f32 = 0.511-0.357*u;
            p = mix(bearing,tip,u)+vec3f(-0.31*sin(az),sin(az),cos(az))*w;
            r = 0.031;
            if (off<2.5) { r = 0.051; }
        } else {
            var hook: vec3f = tip+vec3f(sway,-1.737-0.431*sin(t+id),0.0);
            if (i<74) {
                p = mix(tip,hook,v)+vec3f(0.041*(k-72.5)*(1.0-v),0.0,0.0);
                r = 0.011;
            } else if (i<76) {
                var mast: vec3f = bearing+vec3f(-0.41,2.871,0.0);
                p = mix(bearing,mast,v);
                if (i==75) { p = mix(mast,tip,v); }
                r = 0.031;
            } else {
                var angle: f32 = (k-76.0+v)*1.517;
                p = hook+vec3f(-0.091*sin(angle),0.091*(cos(angle)-1.0),0.0);
                r = 0.049;
            }
        }
    } else {
        // Lay each link along the previous link's tangent. The chain
        // wraps around the bitt before turning toward the camera.
        var link: f32 = (g-10.0)*5.0+floor(k/16.0);
        var phi: f32 = f32(i%16)*0.392699081699+v*0.392699081699;
        var xy: vec2f = vec2f(-1.911,3.811)+vec2f(0.641,0.359);
        var az: f32 = 0.493;
        for (var j: i32 = 0; j<29; j++) {
            if (f32(j)>=link) { break; }
            var h: f32 = f32(j);
            az = 0.493+0.229*min(h,20.0)-1.87*smoothstep(20.0,27.0,h)+0.093*sin(1.127*h);
            xy += 0.166*vec2f(-sin(az),cos(az));
        }
        az += 0.117-0.313*smoothstep(20.0,24.0,link);
        var across: vec3f = vec3f(cos(az),0.0,sin(az));
        var along: vec3f = vec3f(-across.z,0.0,across.x);
        var twist: f32 = 0.479+0.189*sin(link*0.731)+1.57*f32(i32(link)%2);
        var crossway: vec3f = cos(twist)*across+vec3f(0.0,sin(twist),0.0);
        var origin: vec3f = vec3f(xy.x,0.024+0.067*abs(sin(twist)),xy.y);
        p = origin+0.121*along*cos(phi)+0.067*crossway*sin(phi);
        r = 0.024;
    }
    return vec4f(p,r);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
