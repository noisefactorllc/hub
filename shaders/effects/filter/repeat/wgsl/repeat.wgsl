// WGSL version – WebGPU
@group(0) @binding(0) var samp: sampler;
@group(0) @binding(1) var inputTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> resolution: vec2<f32>;
@group(0) @binding(3) var<uniform> aspect: f32;
@group(0) @binding(4) var<uniform> x: f32;
@group(0) @binding(5) var<uniform> y: f32;
@group(0) @binding(6) var<uniform> offsetX: f32;
@group(0) @binding(7) var<uniform> offsetY: f32;
@group(0) @binding(8) var<uniform> wrap: i32;
@group(0) @binding(9) var<uniform> tileOffset: vec2<f32>;
@group(0) @binding(10) var<uniform> fullResolution: vec2<f32>;

/* Tiles the input texture across the screen. */
@fragment
fn main(@builtin(position) position: vec4<f32>) -> @location(0) vec4<f32> {
  let fullRes = select(resolution, fullResolution, fullResolution.x > 0.0);
  let globalCoord = position.xy + tileOffset;
  let globalUV = globalCoord / fullRes;

  var st = globalUV - 0.5;
  st.x = st.x * aspect;
  st = st * vec2<f32>(x, y) + vec2<f32>(offsetX * aspect, offsetY);
  st.x = st.x / aspect;
  st = st + 0.5;
  
  // Apply wrap mode
  if (wrap == 0) {
      // mirror
      st = abs((st + 1.0) - 2.0 * floor((st + 1.0) / 2.0) - 1.0);
  } else if (wrap == 1) {
      // repeat
      st = fract(st);
  } else {
      // clamp
      st = clamp(st, vec2<f32>(0.0), vec2<f32>(1.0));
  }

  let texSize = vec2<f32>(textureDimensions(inputTex, 0));
  var localUV = (st * fullRes - tileOffset) / texSize;

  if (wrap == 0) {
      // mirror
      localUV = abs((localUV + 1.0) - 2.0 * floor((localUV + 1.0) / 2.0) - 1.0);
  } else if (wrap == 1) {
      // repeat
      localUV = fract(localUV);
  } else {
      // clamp
      localUV = clamp(localUV, vec2<f32>(0.0), vec2<f32>(1.0));
  }
  
  return vec4<f32>(textureSample(inputTex, samp, localUV).rgb, 1.0);
}
