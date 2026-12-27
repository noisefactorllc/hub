// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn aegeanView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = wave();
    return vec3f(0.791*(uniforms.travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(uniforms.altitude-0.5)-0.17*(uniforms.approach-0.5),1.57*(uniforms.approach-0.5)-0.621);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    var highView: f32 = smoothstep(9.41,13.37,eye.y);
    var run: f32 = max(0.0,abs(eye.z)-1.41);
    var lengthLimit: f32 = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    var sideRun: f32 = max(0.0,abs(eye.x)-0.52);
    var halfLane: f32 = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    var rise: f32 = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}
fn windmill(k: i32) -> vec3f {
    if (k==0) { return vec3f(0.079,0.23,14.31); }
    if (k==1) { return vec3f(-7.71,-0.51,26.71); }
    return vec3f(-21.17,-1.17,41.17);
}
fn side(z: f32) -> f32 { return -2.91-0.591*z+0.971*sin(0.391*z); }

// Offset landings and stepped foundations follow the falling headland.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var n: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(n,11.0)));
    var b: f32 = hashCell(vec2i(vec2f(n,21.0)));
    var c: f32 = hashCell(vec2i(vec2f(n,37.0)));
    var p: vec3f = vec3f(0.0);
    var e: vec3f = vec3f(1.0);
    var kind: f32 = 0.0;
    if (i<20) {
        p = vec3f(0.21,-1.317-0.089*n,-2.1+0.551*n);
        e = vec3f(1.71,1.581,0.281);
    } else if (i<30) {
        var k: f32 = n-20.0;
        p = vec3f(-1.117+0.071*cos(k),-0.131-0.177*k,-1.81+1.102*k);
        e = vec3f(0.201+0.024*c,1.061+0.041*a,0.559);
        kind = 1.0;
    } else if (i<35) {
        var k: f32 = n-30.0;
        p = vec3f(3.751+0.37*b,-1.49-0.611*k,2.751+k*4.111);
        e = vec3f(2.371+0.39*b,4.531+0.79*a,2.091);
        if (i==30) { e.z = 3.61; }
        kind = 2.0;
    } else if (i<41) {
        var j: i32 = (i-35)/2;
        p = windmill(j);
        if (i%2==1) {
            p.y += 1.811;
            e = vec3f(2.051,2.891,2.051);
            kind = 3.0;
        } else {
            p.y += 5.431;
            e = vec3f(2.183,0.75,2.183);
            kind = 4.0;
        }
    } else if (i<44) {
        p = windmill(i-41)+vec3f(0.0,-4.0,2.41);
        e = vec3f(3.117,4.0,5.171);
        kind = 5.0;
    } else if (i<80) {
        var k: f32 = f32((i-44)/3);
        var row: f32 = f32((i-44)%3);
        var z: f32 = 6.91+3.47*k+1.617*row+0.91*b;
        var x: f32 = side(z)+2.337+2.651*row+0.39*a;
        var roof: f32 = -3.11+row*1.171+1.419*b-0.037*z;
        if (i==44) { x = -3.811; roof = -2.29; }
        if (i==45) { x = -2.791; roof = -1.89; }
        if (i==46) { x = 0.441; z = 10.41; roof = -1.38; }
        p = vec3f(x,roof-3.71,z);
        e = vec3f(1.319+0.71*c,3.71,1.51+0.79*a);
        kind = 2.0;
        if (i==46) { kind=0.0; }
    } else if (i<96) {
        var k: f32 = n-80.0;
        var z: f32 = 1.841+3.13*k;
        var x: f32 = side(z)+1.481;
        var y: f32 = -2.211+0.931*a-0.031*z;
        p = vec3f(x,y-4.31,z);
        e = vec3f(3.211+0.79*b,4.391,2.677+0.31*c);
        kind = 6.0;
    } else if (i<100) {
        var k: f32 = n-96.0;
        p = vec3f(1.117,-0.271-0.391*k,3.441+2.731*k);
        e = vec3f(0.41,0.51,0.419);
        kind = 1.0;
    } else if (i<104) {
        var k: f32 = n-100.0;
        p = vec3f(1.079,0.613-0.391*k,3.441+2.731*k);
        e = vec3f(0.279,0.379,0.279);
        kind = 7.0;
    } else if (i<110) {
        var k: f32 = n-104.0;
        p = vec3f(-1.71+k*0.589,0.319,10.011);
        e = vec3f(0.071,0.077,1.611);
        kind = 8.0;
    } else if (i<114) {
        p = vec3f(-2.231+4.011*f32(i%2),-0.571,8.511+2.971*f32((i-110)/2));
        e = vec3f(0.063,0.87,0.061);
        kind = 8.0;
    } else if (i<116) {
        p = vec3f(-0.211,0.191,8.511+2.971*f32(i%2));
        e = vec3f(2.241,0.071,0.081);
        kind = 8.0;
    } else if (i<136) {
        var k: f32 = f32((i-116)/5);
        var f: f32 = f32((i-116)%5);
        var z: f32 = 4.171+4.311*k;
        p = vec3f(1.079+0.23*(b-0.5)+0.119*sin(wave()+n),2.531+0.19*f-0.417*k,z-2.271+0.711*f);
        e = vec3f(0.144+0.071*a,0.149+0.073*b,0.171+0.079*c);
        kind = 9.0;
    } else {
        var j: i32 = (i-136)%24+44;
        var k: f32 = f32((j-44)/3);
        var row: f32 = f32((j-44)%3);
        var z: f32 = 7.13+3.47*k+1.617*row;
        p = vec3f(side(z)+0.141+2.771*row,-3.391+row*1.071+1.419*hashCell(vec2i(vec2f(f32(j),21.0)))-0.051*z,z);
        if (j<47) { p = vec3f(-2.671+0.117*n-16.117,-1.37,8.71+0.131*n-17.79); }
        e = vec3f(0.491+0.317*a,0.37+0.171*b,0.53+0.371*c);
        kind = 9.0;
    }
    if (i>=160 && i<240) {
        var id: f32 = floor((n-160.0)*0.25);
        var j: f32 = f32(i%4);
        var z: f32 = 1.59+2.31*id+2.4*(c-0.5);
        var x: f32 = side(z)-0.47-1.097*j+1.21*b;
        var y: f32 = -2.97-0.74*j-0.029*z+0.81*(a-0.5);
        var h: f32 = max(1.81+1.43*c,(7.83+y)/1.31);
        p = vec3f(x,y-h,z);
        e = vec3f(0.93+0.73*b,h,0.817+1.23*a);
        kind = 6.0;
    }
    if (i>=240 && i<304) {
        var id: i32 = (i-240)/4;
        var k: f32 = f32(id);
        var seed: f32 = 44.0+f32(id);
        var row: f32 = f32(id%3);
        var level: f32 = f32(id/3);
        var ca: f32 = hashCell(vec2i(vec2f(seed,11.0)));
        var cb: f32 = hashCell(vec2i(vec2f(seed,21.0)));
        var cc: f32 = hashCell(vec2i(vec2f(seed,37.0)));
        var z: f32 = 6.91+3.47*level+1.617*row+0.91*cb;
        var x: f32 = side(z)+2.337+2.651*row+0.39*ca;
        var roof: f32 = -3.11+row*1.171+1.419*cb-0.037*z;
        if (id==0) { x = -3.811; roof = -2.29; }
        if (id==1) { x = -2.791; roof = -1.89; }
        if (id==2) { x = 0.441; z = 10.41; roof = -1.38; }
        var dx: f32 = 1.319+0.71*cc;
        var dz: f32 = 1.51+0.79*ca;
        var detail: i32 = i%4;
        kind = 1.0;
        if (detail==0) {
            p = vec3f(x-0.41,roof+0.31,z+0.53);
            e = vec3f(0.14,0.39+0.14*cb,0.17);
        } else if (detail==1) {
            p = vec3f(x-dx+0.071,roof+0.11,z);
            e = vec3f(0.12,0.17,dz+0.04);
        } else if (detail==2) {
            p = vec3f(x,roof+0.11,z-dz+0.06);
            e = vec3f(dx+0.05,0.179,0.11);
        } else {
            p = vec3f(x+0.24,roof+0.035,z+0.41);
            e = vec3f(0.93,0.61+0.23*cb,0.87);
            kind = 10.0;
            if (i%3==0) { p.y -= 0.51; }
        }
        if (id==2) {
            p = vec3f(-4.571+0.43*f32(detail),-1.914,7.571);
            e = vec3f(0.279,0.379,0.279);
            kind = 7.0;
        }
    }
    if (i>=304) {
        var j: f32 = n-304.0;
        p = vec3f(0.119-0.79*a,0.37+b*0.31,12.117+0.17*j);
        e = vec3f(0.49+0.21*b,0.51+0.27*c,0.391+0.12*a);
        kind = 9.0;
    }
    if (i>=104 && i<116) { p.x -= 0.731; }
    if (i>=160 && i<240) {
        p.x -= 1.071;
        e.x *= 0.71;
    }
    if (i>=304) {
        var k: f32 = n-304.0;
        var pot: f32 = floor(k*0.25);
        p = vec3f(1.071+0.11*sin(3.1*k),1.041-0.391*pot+0.093*c,3.441+2.731*pot+0.137*cos(k));
        e = vec3f(0.137+0.057*a,0.151+0.147*c,0.163+0.093*b);
    }
    // Continue the staircase uphill to the chapel landing. The
    // masonry extends below the tide, even below the outermost step.
    if (i>=320 && i<344) {
        var stepId: f32 = n-320.0;
        var roof: f32 = 0.264+0.080446*(stepId+1.0);
        p = vec3f(0.21,0.5*roof-4.0,-2.651-0.551*stepId);
        e = vec3f(1.71,0.5*roof+4.0,0.281);
        kind = 0.0;
    }
    if (i>=344 && i<356) {
        var stepId: f32 = n-344.0;
        var z: f32 = -2.923-1.102*stepId;
        p = vec3f(-1.12+0.039*cos(stepId),-0.043-0.146*(z+2.38),z);
        e = vec3f(0.201+0.021*c,1.061+0.023*a,0.561);
        kind = 1.0;
    }
    // Arched doorways follow the grade. Pots sit on the tread
    // directly beneath their centre rather than a smoothed slope.
    if (i>=356 && i<380) {
        var room: i32 = (i-356)%4;
        var k: f32 = f32(room);
        var z: f32 = -2.93-4.11*k;
        var floorY: f32 = 0.264-0.146*(z+2.38);
        var roof: f32 = floorY+3.17+0.41*hashCell(vec2i(vec2f(356.0+k,11.0)));
        p = vec3f(3.87,0.5*roof-4.0,z);
        e = vec3f(2.48,0.5*roof+4.0,2.079);
        kind = 2.0;
        if (i>=360 && i<364) {
            var top: f32 = 0.264+0.080446*(1.0+floor((-z-2.375)/0.551));
            p = vec3f(1.13,top+0.373,z);
            e = vec3f(0.279,0.379,0.279);
            kind = 7.0;
        } else if (i>=364 && i<368) {
            p = vec3f(1.453,roof+0.107,z);
            e = vec3f(0.127,0.172,2.083);
            kind = 1.0;
        } else if (i>=368 && i<372) {
            p = vec3f(2.417,roof+0.416,z-1.09);
            e = vec3f(0.159,0.481,0.173);
            kind = 1.0;
        } else if (i>=372 && i<376) {
            p = vec3f(1.233,floorY+2.311,z-0.11);
            e = vec3f(0.191,0.079,1.071);
            kind = 8.0;
        } else if (i>=376) {
            p = vec3f(3.691,roof-0.03,z+0.19);
            e = vec3f(1.79,0.711+0.277*c,1.231);
            kind = 10.0;
        }
    }
    // Low walls and an adjoining quay support the original causeway.
    if (i>=380 && i<392) {
        var k: f32 = n-380.0;
        var z: f32 = -1.36+1.731*k;
        var roof: f32 = min(-0.77,-0.428-0.194*z);
        p = vec3f(0.37,0.5*roof-4.0,z);
        e = vec3f(1.821,4.0+0.5*roof,0.889);
        kind = 1.0;
    }
    if (i>=392 && i<400) {
        var k: f32 = n-392.0;
        var z: f32 = 0.47+2.551*k;
        var roof: f32 = -0.67-0.171*z+0.517*a;
        p = vec3f(4.937,0.5*roof-4.0,z);
        e = vec3f(3.491,4.0+0.5*roof,1.319);
        kind = 1.0;
    }
    // Each roof has returns, a chimney and a barrel vault. The
    // upper village follows the bend of the rocky shore.
    if (i>=400 && i<496) {
        var house: i32 = (i-400)/4;
        var detail: i32 = (i-400)%4;
        var row: i32 = house%3;
        var k: f32 = f32(house/3);
        var a0: f32 = hashCell(vec2i(vec2f(f32(house),73.0)));
        var a1: f32 = hashCell(vec2i(vec2f(f32(house),103.0)));
        var a2: f32 = hashCell(vec2i(vec2f(f32(house),47.0)));
        var z: f32 = -4.94-3.97*k-1.13*a1;
        var x: f32 = -3.879-0.053*k-0.381*a0;
        var roof: f32 = -1.21+0.831*a0+0.347*k;
        if (row==1) {
            x = -7.171-0.389*k+0.49*a1;
            roof -= 1.167+0.39*a1;
            z -= 1.291;
        }
        if (row==2) {
            x = 7.737+0.717*sin(k*1.27)+0.37*a0;
            roof = 2.37+0.219*k+1.31*a1;
            z += 0.71;
        }
        var dx: f32 = 1.543+0.311*a1;
        var dz: f32 = 1.771+0.421*a2;
        kind = 2.0;
        p = vec3f(x,0.5*roof-4.0,z);
        e = vec3f(dx,0.5*roof+4.0,dz);
        if (detail==1) {
            p = vec3f(x-dx+0.061,roof+0.037,z);
            e = vec3f(0.119,0.159,dz+0.019);
            kind = 1.0;
        } else if (detail==2) {
            p = vec3f(x-0.313,roof+0.311,z-1.171);
            e = vec3f(0.137,0.383+0.257*a,0.151);
            kind = 1.0;
        } else if (detail==3) {
            p = vec3f(x+0.119,roof-0.071,z+0.19);
            e = vec3f(1.031+0.193*c,0.51+0.43*b,0.837+0.19*c);
            kind = 10.0;
        }
    }
    // Staggered limestone spurs stop short of the white terraces.
    if (i>=496 && i<544) {
        var k: f32 = f32((i-496)/4);
        var band: f32 = f32(i%4);
        var z: f32 = -4.31-k*2.771-0.39*band-0.471*a;
        var rim: f32 = -8.2-0.238*min(-z,31.0)+1.13*sin(0.413*z);
        var x: f32 = rim+3.041-1.14*band+0.937*b;
        var crown: f32 = -1.81-0.981*band+1.31*a+0.131*k;
        var sizeY: f32 = 0.61*(8.47+crown);
        p = vec3f(x,crown-sizeY,z);
        e = vec3f(1.291+1.14*c,sizeY,1.77+0.841*b);
        kind = 6.0;
    }
    if (i>=544 && i<592) {
        var k: f32 = f32((i-544)/4);
        var z: f32 = -3.91-2.823*k;
        var tier: i32 = i%4;
        var x: f32 = -5.92-0.113*k;
        var roof: f32 = -3.81+0.189*k;
        var dx: f32 = 2.891+0.211*b;
        if (tier==1) {
            x = -2.41;
            roof = -2.41+0.217*k;
            dx = 1.741;
        } else if (tier==2) {
            x = 0.371;
            roof = min(2.17,0.011+0.419*k);
            dx = 1.861;
        } else if (tier==3) {
            x = 4.971;
            roof = -0.741+0.219*k;
            dx = 3.61;
        }
        if (k>=5.0 && tier==2) { roof = 2.171+0.017*a; }
        p = vec3f(x,0.5*roof-4.0,z);
        e = vec3f(dx,4.0+0.5*roof,1.441);
        kind = 1.0;
    }
    if (i>=592 && i<624) {
        var k: f32 = f32((i-592)/2);
        var band: f32 = f32(i%2);
        var z: f32 = -34.47+3.317*k+0.61*band;
        var x: f32 = 8.27+1.1*sin(0.33*z)+1.91*band-0.081*max(0.0,z);
        var crown: f32 = 0.93+1.71*a-1.77*band-0.16*max(0.0,z);
        var sizeY: f32 = 0.61*(8.61+crown);
        p = vec3f(x,crown-sizeY,z);
        e = vec3f(2.771+0.431*b,sizeY,2.471+0.51*c);
        kind = 6.0;
    }
    // White chapel and a pierced bell gable above the final landing.
    if (i>=624) {
        var k: f32 = n-624.0;
        kind = 1.0;
        if (i==624) {
            p = vec3f(0.51,-1.211,-24.147);
            e = vec3f(2.751,6.811,3.871);
            kind = 2.0;
        } else if (i==625) {
            p = vec3f(0.51,5.43,-24.147);
            e = vec3f(2.817,1.39,3.791);
            kind = 10.0;
        } else if (i<629) {
            p = vec3f(0.511+0.791*(k-3.0),6.373,-20.711);
            e = vec3f(0.127,0.871,0.169);
        } else if (i<631) {
            p = vec3f(0.117+0.791*(k-5.0),7.233,-20.711);
            e = vec3f(0.497,0.33,0.219);
            kind = 10.0;
        } else if (i<633) {
            p = vec3f(0.117+0.791*(k-7.0),6.61,-20.711);
            e = vec3f(0.171,0.271,0.137);
            kind = 8.0;
        } else if (i==633) {
            p = vec3f(0.51,7.721,-20.711);
            e = vec3f(0.057,0.337,0.057);
            kind = 8.0;
        } else if (i==634) {
            p = vec3f(0.51,7.86,-20.711);
            e = vec3f(0.213,0.047,0.057);
            kind = 8.0;
        } else if (i<639) {
            p = vec3f(-1.511,2.57,-16.31-(k-11.0)*1.121);
            e = vec3f(0.149,0.433,0.59);
        } else {
            p = vec3f(0.51,1.131,-18.171);
            e = vec3f(2.571,1.063,2.61);
            kind = 0.0;
        }
    }
    if (pixel.y<1.0) { return vec4f(p-camera(),kind); }
    return vec4f(e,a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
