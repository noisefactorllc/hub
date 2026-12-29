// Integrate extinction and in-scattered radiance front to back. The
// visible disc is a background source and never lights the air itself.
CloudFrame cloudVolume(vec2 p, vec3 eye, vec3 ray, vec3 sun, vec3 sky, vec3 sunColor, vec3 fillLight, float pulsePhase, float albedo, float extinction, vec3 source, float visibility, float angularRadius) {
    float trans = 1.0;
    float depth = 0.0;
    vec3 scatter = vec3(0.0);
    float stepLen = 4.64 / (32.0 + floor(28.0 * detail));
    float jitter = cloudRandom(uvec2(ivec2(floor(p * fullResolution.y))));
    float travel = 0.57 + stepLen * (0.40 + 0.20 * jitter);
    float lobe = cloudSun(dot(ray, sun));
    vec3 ambient = fillLight * skyTint * skyLight;
    float path = 0.0;
    float skyPath = 0.0;
    float shaftPhase = pow(max(0.0, dot(ray, sun)), 8.0);
    for (int j = 0; j < 60; j++) {
        if (travel >= 5.21 || trans < 0.007) { break; }
        vec3 q = eye + travel * ray;
        float rho = vapor(q, pulsePhase, false) * smoothstep(0.59, 1.16, travel) * (1.0 - smoothstep(4.62, 5.21, travel));
        // Integrate the smoother shadow field at a lower frequency than erosion.
        if (j % 2 == 0) {
            vec3 center = q + ray * (0.5 * stepLen);
            float nearD = vapor(center + sun * 0.135, pulsePhase, true);
            float farD = vapor(center + sun * 0.59, pulsePhase, true);
            path = 7.57 * (0.317 * nearD + 0.547 * farD);
            skyPath = vapor(center + vec3(0.0, 0.28, 0.0), pulsePhase, true);
        }
        if (rho > 0.002) {
            float tau = path + 0.49 * rho;
            float direct = exp(-tau);
            float bounce = cloudBounce(tau, rho);
            vec3 light = ambient * (0.44 + 0.84 * smoothstep(-0.64, 0.81, q.y));
            light *= 1.0 - 0.56 * smoothstep(0.13, 0.87, skyPath);
            light += sunColor * ((0.54 + 1.48 * lighting) * lobe * direct + albedo * bounce);
            float loss = 1.0 - exp(-extinction * rho * stepLen);
            vec3 blended = cloudAir(light, sky * 0.59, 0.73 * smoothstep(1.49, 4.8, travel));
            scatter += blended * (loss * trans);
            depth += loss * trans * (0.208 + 0.126 * travel);
            trans *= 1.0 - loss;
        }
        float beam = exp(-0.83 * path) * shaftPhase * (1.0 - rho);
        scatter += sunColor * (0.076 * hazeAmount * stepLen * beam * trans * lighting);
        travel += stepLen;
    }
    float transmission = trans * visibility;
    vec3 radiance = scatter + sky * trans;
    vec4 exposure = vec4(max(radiance * (1.06 + lighting * 0.51), vec3(0.0)), clamp(depth + trans * 0.942, 0.0, 1.0));
    return CloudFrame(exposure, vec4(source.xy, transmission, angularRadius * source.z));
}
