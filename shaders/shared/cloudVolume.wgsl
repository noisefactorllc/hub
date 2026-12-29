// Integrate extinction and in-scattered radiance front to back. The
// visible disc is a background source and never lights the air itself.
fn cloudVolume(p : vec2f, eye : vec3f, ray : vec3f, sun : vec3f, sky : vec3f, sunColor : vec3f, fillLight : vec3f, pulsePhase : f32, albedo : f32, extinction : f32, source : vec3f, visibility : f32, angularRadius : f32) -> CloudFrame {
    var trans: f32 = 1.0;
    var depth: f32 = 0.0;
    var scatter: vec3f = vec3f(0.0);
    var stepLen: f32 = 4.64 / (32.0 + floor(28.0 * uniforms.detail));
    var jitter: f32 = cloudRandom(vec2u(vec2i(floor(p * uniforms.fullResolution.y))));
    var travel: f32 = 0.57 + stepLen * (0.40 + 0.20 * jitter);
    var lobe: f32 = cloudSun(dot(ray, sun));
    var ambient: vec3f = fillLight * uniforms.skyTint * uniforms.skyLight;
    var path: f32 = 0.0;
    var skyPath: f32 = 0.0;
    var shaftPhase: f32 = pow(max(0.0, dot(ray, sun)), 8.0);
    for (var j: i32 = 0; j < 60; j++) {
        if (travel >= 5.21 || trans < 0.007) { break; }
        var q: vec3f = eye + travel * ray;
        var rho: f32 = vapor(q, pulsePhase, false) * smoothstep(0.59, 1.16, travel) * (1.0 - smoothstep(4.62, 5.21, travel));
        // Integrate the smoother shadow field at a lower frequency than erosion.
        if (j % 2 == 0) {
            var center: vec3f = q + ray * (0.5 * stepLen);
            var nearD: f32 = vapor(center + sun * 0.135, pulsePhase, true);
            var farD: f32 = vapor(center + sun * 0.59, pulsePhase, true);
            path = 7.57 * (0.317 * nearD + 0.547 * farD);
            skyPath = vapor(center + vec3f(0.0, 0.28, 0.0), pulsePhase, true);
        }
        if (rho > 0.002) {
            var tau: f32 = path + 0.49 * rho;
            var direct: f32 = exp(-tau);
            var bounce: f32 = cloudBounce(tau, rho);
            var light: vec3f = ambient * (0.44 + 0.84 * smoothstep(-0.64, 0.81, q.y));
            light *= 1.0 - 0.56 * smoothstep(0.13, 0.87, skyPath);
            light += sunColor * ((0.54 + 1.48 * uniforms.lighting) * lobe * direct + albedo * bounce);
            var loss: f32 = 1.0 - exp(-extinction * rho * stepLen);
            var blended: vec3f = cloudAir(light, sky * 0.59, 0.73 * smoothstep(1.49, 4.8, travel));
            scatter += blended * (loss * trans);
            depth += loss * trans * (0.208 + 0.126 * travel);
            trans *= 1.0 - loss;
        }
        var beam: f32 = exp(-0.83 * path) * shaftPhase * (1.0 - rho);
        scatter += sunColor * (0.076 * uniforms.hazeAmount * stepLen * beam * trans * uniforms.lighting);
        travel += stepLen;
    }
    var transmission: f32 = trans * visibility;
    var radiance: vec3f = scatter + sky * trans;
    var exposure: vec4f = vec4f(max(radiance * (1.06 + uniforms.lighting * 0.51), vec3f(0.0)), clamp(depth + trans * 0.942, 0.0, 1.0));
    return CloudFrame(exposure, vec4f(source.xy, transmission, angularRadius * source.z));
}
