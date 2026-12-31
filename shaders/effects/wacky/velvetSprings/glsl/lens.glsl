#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 fullResolution;
uniform float aperture;
uniform float focus;
uniform float alpha;
uniform sampler2D exposureTex;
uniform sampler2D inputTex;
out vec4 fragColor;

vec4 tap(vec2 coord) {
    vec2 dims = vec2(textureSize(exposureTex,0));
    vec2 p = clamp(coord-vec2(0.5),vec2(0.0),dims-vec2(1.001));
    ivec2 lo = ivec2(p);
    vec2 f = fract(p);
    vec4 a = mix(texelFetch(exposureTex,lo,0),texelFetch(exposureTex,lo+ivec2(1,0),0),f.x);
    vec4 b = mix(texelFetch(exposureTex,lo+ivec2(0,1),0),texelFetch(exposureTex,lo+ivec2(1),0),f.x);
    return mix(a,b,f.y);
}

vec3 renderAt(vec2 coord) {
    vec4 base = tap(coord);
    float coc = smoothstep(0.089,0.68,abs(log(max(base.a,0.1)/focus)));
    float radius = aperture*fullResolution.y*0.0093*coc;
    if (radius<0.2) { return base.rgb+0.17*max(vec3(0.0),base.rgb-vec3(0.84)); }
    vec3 sum = base.rgb;
    float weight = 1.0;
    for (int i=0; i<13; i++) {
        float j = float(i)+0.5;
        float angle = 2.399963*j;
        vec2 delta = vec2(cos(angle),sin(angle))*sqrt(j/13.0);
        vec4 nearSample = tap(coord+delta*radius);
        float hot = smoothstep(0.79,1.78,max(nearSample.r,max(nearSample.g,nearSample.b)));
        float w = (1.0+hot*0.52)*(1.0-0.89*smoothstep(0.0,0.77,abs(log(max(nearSample.a,0.1)/focus))-coc));
        sum += nearSample.rgb*w;
        weight += w;
    }
    vec3 c = sum/weight;
    vec3 glow = vec3(0.0);
    for (int i=0; i<6; i++) {
        float j = float(i)+0.5;
        vec2 offset = vec2(cos(2.4*j),sin(2.4*j))*sqrt(j)*0.0055*fullResolution.y;
        glow += max(vec3(0.0),tap(coord+offset).rgb-vec3(0.84));
    }
    return c + 0.034*glow;
}

vec4 nmCompositeAlpha(vec4 layer) {
    float a = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    vec4 base = texelFetch(inputTex, clamp(ivec2(gl_FragCoord.xy), ivec2(0), textureSize(inputTex, 0) - ivec2(1)), 0);
    if (a <= 0.0) { return base; }
    vec4 src = a >= 1.0 ? layer : layer * a;
    return src + base * (1.0 - src.a);
}

void main() {
    fragColor = nmCompositeAlpha(vec4(renderAt(gl_FragCoord.xy),1.0));
}
