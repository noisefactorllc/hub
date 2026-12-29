// Directional single scattering with a wide backscatter lobe. Successive
// scattering orders see a shorter optical path and a more isotropic sky.
fn cloudPhase(cosine : f32, g : f32) -> f32 {
    var d: f32 = 1.0 + g * g - 2.0 * g * cosine;
    return (1.0 - g * g) / (d * sqrt(d));
}

fn cloudSun(cosine : f32) -> f32 {
    var forward: f32 = cloudPhase(cosine, 0.72);
    var back: f32 = cloudPhase(cosine, -0.28);
    return mix(0.53, 0.18 * forward + 0.32 * back, 1.52 * uniforms.scattering / (1.0 + uniforms.scattering));
}

fn cloudBounce(tau : f32, density : f32) -> f32 {
    var diffusion: f32 = exp(-0.36 * tau) + 0.37 * exp(-0.12 * tau);
    return uniforms.scattering * diffusion * (0.65 + 0.35 * (1.0 - exp(-4.0 * density)));
}

// Project the emitter through the same lens, roll and program view as
// the volume. Only the camera rotation affects a source at infinity.
fn cloudProject(sun : vec3f, roll : f32, focal : f32, pitch : f32, skew : f32) -> vec3f {
    var right: vec3f = vec3f(cos(roll), sin(roll), 0.0);
    var up: vec3f = vec3f(-sin(roll), cos(roll), 0.0);
    var facing: vec3f = sun;
    if (rigChanged()) {
        var v: vec3f = dot(sun, right) * uniforms.viewMatrix[0].xyz + dot(sun, up) * uniforms.viewMatrix[1].xyz - sun.z * uniforms.viewMatrix[2].xyz;
        facing = right * v.x + up * v.y - vec3f(0.0, 0.0, v.z);
    }
    if (facing.z <= 0.001) { return vec3f(-8.0, -8.0, 0.0); }
    var film: vec2f = facing.xy * (focal / facing.z);
    film.y -= pitch + skew * film.x;
    var a: f32 = roll + uniforms.rotation * PI / 180.0;
    var rotated: vec2f = cos(a) * film + sin(a) * vec2f(film.y, -film.x);
    var scale: f32 = uniforms.zoom / rigFov();
    var sourceUV: vec2f = vec2f(0.5) + rotated * scale * vec2f(uniforms.fullResolution.y / uniforms.fullResolution.x, 1.0);
    return vec3f(sourceUV, scale * focal / facing.z);
}

// Airlight on the long sight lines. Short wavelengths scatter first.
fn cloudAir(light : vec3f, air : vec3f, distanceToEye : f32) -> vec3f {
    var transmission: vec3f = exp(-vec3f(0.75, 1.0, 1.52) * (uniforms.hazeAmount * distanceToEye));
    return light * transmission + air * (vec3f(1.0) - transmission);
}
