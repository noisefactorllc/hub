float abHash(ivec2 cell) {
    return nm_hash_to_unorm(nm_hash_u32(uint(cell.x) + uint(cell.y) * 0x9e3779b9u));
}

float abNoise(vec2 p) {
    ivec2 cell = ivec2(floor(p));
    vec2 f = fract(p);
    vec2 u = f*f*f*(f*(f*6.0-vec2(15.0))+vec2(10.0));
    float low = mix(abHash(cell), abHash(cell + ivec2(1, 0)), u.x);
    float high = mix(abHash(cell + ivec2(0, 1)), abHash(cell + ivec2(1, 1)), u.x);
    return mix(low, high, u.y);
}

float abClock(vec2 p) {
    // Periodic displacement around the selected still, with a local phase lag.
    float u = TAU * fract(time);
    float lag = 0.46 * sin(2.3*p.x - 1.9*p.y);
    float sweep = 2.65 * (sin(u + lag) - sin(lag)) + 0.47 * sin(2.0*u) + 0.65 * (1.0 - cos(u));
    return TAU * fract(phase) + motion * sweep;
}

// Advect with the large eddies. The density field retains the fine octaves.
float abCurrent(vec2 p) {
    vec2 u = abRotate(p*2.12, 0.72) + vec2(3.7, 8.1);
    return mix(abNoise(p), abNoise(u), 0.21 + 0.2 * detail);
}

float abCloud(vec2 p){
    vec2 u = abRotate(p*2.12,0.72)+vec2(3.7,8.1);
    vec2 v = abRotate(u*2.07,-0.43)+vec2(8.6,4.3);
    float fine = 1.0 + 1.5 * (detail - 0.6);
    float low = abNoise(p)*0.537 + abNoise(u)*0.267;
    float high = abNoise(v)*0.131 + abNoise(v*2.11)*0.065;
    return (low + high * fine) / (0.804 + 0.196 * fine);
}

float abFog(vec2 p,float a){
    vec2 f = p;
    float strength = 0.5;
    float total = 0.0;
    for(int j=0;j<5;j++){
        float k = float(j);
        f += 0.66*vec2(cos(f.y+a+k),sin(f.x-2.0*a+k+0.36*sin(a-k)));
        total += strength*abNoise(f+vec2(4.51,1.59));
        strength *= 0.51 + 0.3 * (detail - 0.6);
        f = abRotate(f*2.07,0.82);
    }
    return total * (1.0 - (detail - 0.6) * 0.44);
}

float abVolume(vec3 pos,float angleV){
    vec3 f = pos;
    float pattern = 0.0;
    float weight = 0.56;
    for(int i=0;i<4;i++){
        f += 0.74*cos(f.yzx+vec3(angleV,-angleV,angleV));
        float densityV = dot(sin(f),cos(f.zxy+vec3(0.62)))*0.48;
        pattern += weight*densityV;
        f = vec3(abRotate(f.yz,0.76),f.x)*1.87+vec3(1.67,3.93,0.67);
        weight *= 0.51 + 0.3 * (detail - 0.6);
    }
    return pattern;
}

float abDust(vec2 p,float a,float softness){
    vec2 cell = floor(p);
    vec2 u = fract(p)-vec2(0.5);
    float id = abHash(ivec2(cell));
    vec2 offset = vec2(0.063*sin(a+id*17.3),0.16*cos(a+0.38*cell.x+id));
    float sizeV = softness*(0.04+0.11*id)*(0.81+0.38*sin(2.0*a+0.42*cell.y+6.3*id));
    vec2 scatter = vec2(abHash(ivec2(cell) + ivec2(17, 3)), abHash(ivec2(cell) + ivec2(2, 43)));
    vec2 d = (u - 0.55*offset - 0.49*(scatter - vec2(0.5))) / sizeV;
    return exp(-dot(d,d)) * smoothstep(0.48,0.96,id) * (1.0 - smoothstep(0.41, 0.5, max(abs(u.x), abs(u.y))));
}

// Preserve dark ink separation before rolling the highlights into the lens.
vec4 abExpose(vec4 ink, float light, vec2 p) {
    vec3 color = max(ink.rgb * light, vec3(0.0));
    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
    vec3 exposure = color * (1.57 * mix(0.72, 1.0, smoothstep(0.0, 1.0, luma)));
    vec3 bounded = vec3(1.0) - exp(-exposure);
    vec3 tone = pow(bounded, vec3(0.53));
    float grain = (abHash(ivec2(floor(p * fullResolution.y))) - 0.5) * 0.006 * detail;
    float depth = clamp(ink.w, 0.06, 0.98);
    if (nmExtendedColor) { return vec4(max(vec3(0.0), tone + nmHighlight(exposure) + vec3(grain)), depth); }
    return vec4(clamp(tone + vec3(grain), vec3(0.0), vec3(1.0)), depth);
}
