@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> aperture: f32;
@group(0) @binding(2) var<uniform> focus: f32;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var exposureTex: texture_2d<f32>;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

fn tap(coord: vec2f) -> vec4f {
    let dims = vec2f(textureDimensions(exposureTex,0));
    let p = clamp(coord-vec2f(0.5),vec2f(0.0),dims-vec2f(1.001));
    let lo = vec2i(p);
    let f = fract(p);
    let a = mix(textureLoad(exposureTex,lo,0),textureLoad(exposureTex,lo+vec2i(1,0),0),f.x);
    let b = mix(textureLoad(exposureTex,lo+vec2i(0,1),0),textureLoad(exposureTex,lo+vec2i(1),0),f.x);
    return mix(a,b,f.y);
}

fn renderAt(coord: vec2f) -> vec3f {
    var base: vec4f = tap(coord);
    var coc: f32 = smoothstep(0.089,0.68,abs(log(max(base.a,0.1)/focus)));
    var radius: f32 = aperture*fullResolution.y*0.0093*coc;
    if (radius<0.2) { return base.rgb+0.17*max(vec3f(0.0),base.rgb-vec3f(0.84)); }
    var sum: vec3f = base.rgb;
    var weight: f32 = 1.0;
    for (var i: i32 = 0; i<13; i += 1) {
        var j: f32 = f32(i)+0.5;
        var angle: f32 = 2.399963*j;
        var delta: vec2f = vec2f(cos(angle),sin(angle))*sqrt(j/13.0);
        var nearSample: vec4f = tap(coord+delta*radius);
        var hot: f32 = smoothstep(0.79,1.78,max(nearSample.r,max(nearSample.g,nearSample.b)));
        var w: f32 = (1.0+hot*0.52)*(1.0-0.89*smoothstep(0.0,0.77,abs(log(max(nearSample.a,0.1)/focus))-coc));
        sum += nearSample.rgb*w;
        weight += w;
    }
    var c: vec3f = sum/weight;
    var glow: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<6; i += 1) {
        var j: f32 = f32(i)+0.5;
        var offset: vec2f = vec2f(cos(2.4*j),sin(2.4*j))*sqrt(j)*0.0055*fullResolution.y;
        glow += max(vec3f(0.0),tap(coord+offset).rgb-vec3f(0.84));
    }
    return c + 0.034*glow;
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(vec4f(renderAt(pos.xy), 1.0), pos.xy);
}
