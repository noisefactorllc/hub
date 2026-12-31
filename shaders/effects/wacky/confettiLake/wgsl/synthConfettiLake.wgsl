@group(0) @binding(0) var<uniform> resolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> zoom: f32;
@group(0) @binding(3) var<uniform> rotation: f32;
@group(0) @binding(4) var<uniform> motion: f32;
@group(0) @binding(5) var<uniform> swirl: f32;
@group(0) @binding(6) var<uniform> gloss: f32;
@group(0) @binding(7) var<uniform> alpha: f32;
@group(0) @binding(8) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(9) var<uniform> viewTanHalfFov: f32;
@group(0) @binding(10) var inputTex: texture_2d<f32>;

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

const TINTS = array<vec3f, 17>(
    vec3f(0.015686, 0.819608, 0.92549),
    vec3f(1.0, 0.235294, 0.607843),
    vec3f(1.0, 0.729412, 0.031373),
    vec3f(0.984314, 0.345098, 0.098039),
    vec3f(1.0, 0.541176, 0.776471),
    vec3f(0.929412, 0.105882, 0.4),
    vec3f(0.839216, 0.172549, 0.741176),
    vec3f(0.12549, 0.160784, 0.682353),
    vec3f(0.576471, 0.145098, 0.745098),
    vec3f(1.0, 0.921569, 0.858824),
    vec3f(0.054902, 0.596078, 0.847059),
    vec3f(0.321569, 0.74902, 0.141176),
    vec3f(0.976471, 0.05098, 0.062745),
    vec3f(0.376471, 0.141176, 0.380392),
    vec3f(0.968627, 0.611765, 0.611765),
    vec3f(0.933333, 0.956863, 0.964706),
    vec3f(0.392157, 0.152941, 0.286275)
);

const FORMS = array<vec4f, 218>(
    vec4f(0.05875, 0.86, 0.2, 0.22),
    vec4f(-0.341614, 0.890028, 0.021053, 0.065443),
    vec4f(-0.267763, 0.686704, 0.105263, 0.092244),
    vec4f(0.227779, 0.631163, 0.131579, 0.09162),
    vec4f(0.292123, 0.584245, 0.221053, 0.03232),
    vec4f(-0.001273, 0.536998, 0.131579, 0.117071),
    vec4f(0.284348, 0.408033, 0.123684, 0.096908),
    vec4f(-0.346462, 0.508663, 0.055263, 0.057095),
    vec4f(-0.180607, 0.282909, 0.160526, 0.202078),
    vec4f(0.081913, 0.231437, 0.047368, 0.06241),
    vec4f(0.173425, 0.082216, 0.094737, 0.028262),
    vec4f(0.327924, 0.043383, 0.121053, 0.142909),
    vec4f(-0.364502, -0.035315, 0.165789, 0.128648),
    vec4f(-0.139836, -0.133421, 0.1, 0.084671),
    vec4f(-0.032419, -0.031122, 0.057895, 0.046683),
    vec4f(-0.276944, -0.275644, 0.047368, 0.070211),
    vec4f(0.011312, -0.412271, 0.178947, 0.173456),
    vec4f(-0.03905, -0.246136, 0.402632, 0.0426),
    vec4f(-0.366365, -0.442209, 0.092105, 0.128549),
    vec4f(0.308588, -0.238743, 0.139474, 0.129531),
    vec4f(0.326255, -0.634598, 0.110526, 0.199591),
    vec4f(-0.280076, -0.755319, 0.147368, 0.154612),
    vec4f(-0.021647, -0.899001, 0.128947, 0.165538),
    vec4f(-0.377058, -0.22281, 0.036334, 0.018994),
    vec4f(0.149446, 0.550475, 0.028172, 0.015604),
    vec4f(-0.294533, -0.564573, 0.017569, 0.025335),
    vec4f(0.01545, -0.675559, 0.025967, 0.015353),
    vec4f(-0.351041, -0.211553, 0.035196, 0.016814),
    vec4f(0.351196, -0.102245, 0.038714, 0.022352),
    vec4f(-0.364275, 0.316067, 0.025607, 0.00931),
    vec4f(-0.369215, 0.351576, 0.010774, 0.010908),
    vec4f(0.344722, 0.801844, 0.033092, 0.009994),
    vec4f(-0.010674, -0.712281, 0.027266, 0.035615),
    vec4f(0.216026, 0.230251, 0.043382, 0.031147),
    vec4f(0.011947, 0.040405, 0.02002, 0.029433),
    vec4f(-0.021495, 0.163891, 0.033071, 0.012977),
    vec4f(-0.259025, -0.395835, 0.021044, 0.011616),
    vec4f(0.321565, 0.700525, 0.015404, 0.01385),
    vec4f(0.291714, -0.098915, 0.027446, 0.017223),
    vec4f(0.12928, -0.75538, 0.031701, 0.035849),
    vec4f(-0.205582, -0.292085, 0.028484, 0.012665),
    vec4f(-0.416181, 0.09812, 0.02382, 0.016704),
    vec4f(0.271781, 0.916554, 0.021222, 0.011751),
    vec4f(0.374341, -0.369534, 0.034532, 0.027602),
    vec4f(-0.362645, -0.180727, 0.041638, 0.022969),
    vec4f(-0.092982, 0.636693, 0.015966, 0.013384),
    vec4f(0.037159, -0.08822, 0.017255, 0.030799),
    vec4f(0.102317, -0.72449, 0.037663, 0.019007),
    vec4f(0.047846, 0.00411, 0.032, 0.010396),
    vec4f(0.420204, 0.444038, 0.017059, 0.01347),
    vec4f(0.310721, 0.273622, 0.021053, 0.022359),
    vec4f(0.26146, -0.083129, 0.031703, 0.018772),
    vec4f(0.063811, -0.122422, 0.027669, 0.011685),
    vec4f(0.42095, 0.23893, 0.023262, 0.009142),
    vec4f(0.411864, -0.451601, 0.032912, 0.007952),
    vec4f(0.373171, -0.904363, 0.028237, 0.02499),
    vec4f(0.178918, 0.301916, 0.016529, 0.028513),
    vec4f(0.338863, 0.300403, 0.02556, 0.036455),
    vec4f(-0.24869, 0.566381, 0.016458, 0.013802),
    vec4f(0.197768, -0.515515, 0.010415, 0.018213),
    vec4f(0.176554, -0.310128, 0.015605, 0.020655),
    vec4f(0.043109, -0.640916, 0.035491, 0.035852),
    vec4f(0.172305, 0.410971, 0.024832, 0.01597),
    vec4f(-0.382414, -0.235589, 0.029708, 0.016192),
    vec4f(0.261974, -0.405298, 0.013724, 0.017497),
    vec4f(-0.451493, 0.450951, 0.006826, 0.009652),
    vec4f(-0.145796, 0.554171, 0.041638, 0.027805),
    vec4f(0.109754, -0.690273, 0.029171, 0.00963),
    vec4f(0.422439, -0.918235, 0.023352, 0.036396),
    vec4f(0.167827, 0.13465, 0.043167, 0.024409),
    vec4f(-0.415878, 0.406676, 0.042553, 0.024786),
    vec4f(-0.064578, -0.615928, 0.03635, 0.039024),
    vec4f(-0.15142, -0.589986, 0.02677, 0.026158),
    vec4f(-0.115068, -0.290291, 0.030765, 0.027624),
    vec4f(0.2811, 0.796287, 0.034293, 0.01438),
    vec4f(0.15185, -0.578315, 0.017284, 0.021991),
    vec4f(-0.127534, -0.645116, 0.031303, 0.013547),
    vec4f(-0.183184, 0.058453, 0.016181, 0.011364),
    vec4f(0.346899, 0.685576, 0.032663, 0.03001),
    vec4f(0.178903, -0.320117, 0.043229, 0.026691),
    vec4f(-0.281743, 0.070389, 0.018828, 0.010266),
    vec4f(-0.28963, -0.624338, 0.021373, 0.011267),
    vec4f(0.410736, 0.922734, 0.051543, 0.037596),
    vec4f(0.09585, -0.782856, 0.038409, 0.023113),
    vec4f(0.328023, 0.524548, 0.016199, 0.028307),
    vec4f(0.103321, -0.113002, 0.018755, 0.011075),
    vec4f(0.311576, -0.835818, 0.040955, 0.024858),
    vec4f(0.34374, 0.842478, 0.020906, 0.037054),
    vec4f(-0.410252, 0.797385, 0.032459, 0.025868),
    vec4f(0.139781, -0.217822, 0.029594, 0.029771),
    vec4f(-0.236099, 0.064129, 0.012412, 0.011741),
    vec4f(0.25608, -0.367495, 0.022971, 0.012471),
    vec4f(-0.424124, 0.683136, 0.022848, 0.008095),
    vec4f(0.076463, -0.117171, 0.036396, 0.026971),
    vec4f(0.24634, -0.05665, 0.003106, 0.009199),
    vec4f(0.030335, -0.053064, 0.013885, 0.024956),
    vec4f(0.30477, 0.885552, 0.035675, 0.03623),
    vec4f(-0.024408, 0.14197, 0.029011, 0.027446),
    vec4f(0.15807, 0.146872, 0.03637, 0.026451),
    vec4f(-0.009726, 0.029276, 0.014524, 0.009824),
    vec4f(-0.194581, 0.837568, 0.02167, 0.010694),
    vec4f(-0.383939, -0.288557, 0.037465, 0.021736),
    vec4f(-0.444415, -0.619577, 0.028576, 0.014538),
    vec4f(-0.13796, 0.98186, 0.013875, 0.017408),
    vec4f(-0.267386, 0.883622, 0.014349, 0.00878),
    vec4f(-0.449533, 0.6046, 0.00515, 0.011701),
    vec4f(0.430785, 0.587327, 0.031731, 0.026805),
    vec4f(-0.23317, 0.899803, 0.034571, 0.010532),
    vec4f(0.243047, 0.308786, 0.036627, 0.025648),
    vec4f(-0.38552, 0.701576, 0.04967, 0.037479),
    vec4f(0.42477, 0.593968, 0.037467, 0.018537),
    vec4f(0.341517, -0.887542, 0.032677, 0.036172),
    vec4f(0.177346, -0.273078, 0.030118, 0.009546),
    vec4f(-0.058596, -0.685728, 0.033984, 0.028468),
    vec4f(0.068808, 0.079314, 0.047148, 0.038363),
    vec4f(0.192722, 0.213467, 0.018545, 0.010113),
    vec4f(-0.132978, -0.713954, 0.037352, 0.03469),
    vec4f(-0.268813, 0.517647, 0.021764, 0.033694),
    vec4f(0.118612, -0.097618, 0.013201, 0.021006),
    vec4f(-0.247843, 0.07467, 0.013551, 0.014739),
    vec4f(-0.44376, -0.797092, 0.039146, 0.020761),
    vec4f(0.319755, -0.928716, 0.02904, 0.00822),
    vec4f(0.386663, -0.379496, 0.022521, 0.034632),
    vec4f(0.400995, 0.481181, 0.043859, 0.03447),
    vec4f(-0.429604, -0.944116, 0.035365, 0.026962),
    vec4f(-0.383176, -0.926351, 0.0322, 0.033275),
    vec4f(-0.17795, 0.925775, 0.010206, 0.018258),
    vec4f(-0.275499, -0.936014, 0.014557, 0.025094),
    vec4f(-0.326274, -0.619367, 0.036017, 0.019664),
    vec4f(-0.103406, 0.660526, 0.031555, 0.014005),
    vec4f(-0.405646, 0.348982, 0.020892, 0.013063),
    vec4f(0.201563, 0.133181, 0.041496, 0.031286),
    vec4f(0.067173, 0.681725, 0.035798, 0.016494),
    vec4f(-0.034473, -0.706355, 0.036428, 0.033503),
    vec4f(-0.21888, 0.525344, 0.013051, 0.017296),
    vec4f(0.369737, 0.670319, 0.027511, 0.022618),
    vec4f(-0.69694, -0.345516, 0.101404, 0.14307),
    vec4f(-1.642404, -0.3043, 0.045996, 0.098684),
    vec4f(-1.187322, 0.327248, 0.117761, 0.201655),
    vec4f(-1.498016, 0.501332, 0.032088, 0.065854),
    vec4f(-1.816166, -0.493759, 0.066568, 0.133191),
    vec4f(-1.402628, -0.505059, 0.11602, 0.209362),
    vec4f(-1.746435, 0.567769, 0.063086, 0.124997),
    vec4f(-1.464782, -0.062515, 0.053486, 0.113391),
    vec4f(-1.887211, 0.671789, 0.13581, 0.196403),
    vec4f(-0.855404, 0.286775, 0.070423, 0.110431),
    vec4f(-0.677842, 0.759798, 0.07611, 0.148762),
    vec4f(-0.899637, -0.412949, 0.11631, 0.185599),
    vec4f(-1.686125, 0.930486, 0.067577, 0.117616),
    vec4f(-0.780792, -0.739987, 0.118322, 0.187751),
    vec4f(-0.606703, 0.829403, 0.054408, 0.104198),
    vec4f(-1.209914, 0.158695, 0.088033, 0.142792),
    vec4f(-1.537649, 0.312193, 0.073012, 0.113488),
    vec4f(-0.760331, 0.208897, 0.026346, 0.05551),
    vec4f(-1.059553, -0.9433, 0.03032, 0.03939),
    vec4f(-0.859118, -0.272711, 0.068202, 0.099915),
    vec4f(-1.264116, -0.434026, 0.055449, 0.066733),
    vec4f(-0.712652, -0.723126, 0.045291, 0.060648),
    vec4f(-1.354383, -0.510303, 0.05243, 0.087578),
    vec4f(-0.859447, -0.068259, 0.047811, 0.086724),
    vec4f(-0.95043, 0.451335, 0.085159, 0.151892),
    vec4f(-1.763654, 0.023773, 0.044185, 0.096615),
    vec4f(-1.748043, -0.186548, 0.104301, 0.168613),
    vec4f(-1.168519, -0.703529, 0.07686, 0.126907),
    vec4f(-1.634596, -0.795815, 0.107742, 0.189204),
    vec4f(-0.959951, 0.509613, 0.044116, 0.053967),
    vec4f(-1.415294, 0.411568, 0.061241, 0.093408),
    vec4f(-1.116026, -0.536284, 0.047299, 0.070225),
    vec4f(-1.070468, -0.699542, 0.090477, 0.151544),
    vec4f(-0.798003, -0.906893, 0.07502, 0.124581),
    vec4f(-1.271004, 0.11554, 0.135046, 0.193081),
    vec4f(-0.923598, -0.241183, 0.090726, 0.131948),
    vec4f(-0.860145, 0.217275, 0.07193, 0.110141),
    vec4f(-1.310351, 0.694313, 0.021959, 0.059305),
    vec4f(-1.868479, -0.465314, 0.06683, 0.084552),
    vec4f(-1.027981, -0.296723, 0.044094, 0.07753),
    vec4f(-1.193503, -0.468106, 0.043156, 0.054268),
    vec4f(0.989102, 0.914027, 0.109296, 0.184731),
    vec4f(0.833802, 0.825428, 0.083648, 0.114235),
    vec4f(1.455891, -0.634634, 0.10654, 0.157008),
    vec4f(0.571485, -0.768038, 0.130651, 0.208073),
    vec4f(0.681654, 0.025148, 0.097564, 0.168499),
    vec4f(1.911424, 0.439777, 0.096928, 0.182532),
    vec4f(0.954646, -0.933267, 0.05229, 0.09975),
    vec4f(0.611193, 0.683718, 0.043328, 0.067152),
    vec4f(1.284506, -0.779986, 0.070103, 0.109235),
    vec4f(1.343683, 0.148623, 0.063764, 0.1021),
    vec4f(1.000017, 0.316051, 0.093968, 0.131792),
    vec4f(1.64661, 0.765306, 0.032174, 0.061871),
    vec4f(1.089666, -0.873918, 0.099238, 0.137258),
    vec4f(1.088043, 0.517465, 0.128105, 0.181693),
    vec4f(0.604779, 0.833702, 0.10381, 0.15868),
    vec4f(0.697997, 0.218889, 0.127198, 0.18596),
    vec4f(1.198937, -0.98897, 0.034698, 0.036866),
    vec4f(1.875691, -0.772896, 0.054691, 0.087861),
    vec4f(0.770995, 0.498849, 0.107618, 0.162732),
    vec4f(1.741427, 0.263113, 0.045738, 0.098975),
    vec4f(0.801512, -0.446369, 0.079893, 0.12753),
    vec4f(0.914889, -0.666617, 0.057602, 0.074911),
    vec4f(0.950272, -0.33627, 0.119317, 0.183702),
    vec4f(1.233028, 0.111769, 0.023935, 0.048176),
    vec4f(1.000911, 0.684524, 0.06098, 0.103647),
    vec4f(1.736187, -0.773482, 0.116026, 0.203325),
    vec4f(1.198599, 0.168305, 0.046709, 0.092804),
    vec4f(0.82005, -0.334754, 0.057142, 0.088966),
    vec4f(1.837076, 0.907311, 0.089676, 0.153522),
    vec4f(1.761903, 0.21322, 0.085999, 0.165145),
    vec4f(1.445713, -0.395897, 0.078592, 0.148369),
    vec4f(1.859849, -0.91858, 0.057976, 0.117593),
    vec4f(0.738112, 0.003109, 0.121651, 0.181907),
    vec4f(1.219063, 0.687755, 0.081343, 0.109173),
    vec4f(0.684205, -0.736805, 0.118918, 0.208177),
    vec4f(0.932796, -0.407062, 0.138218, 0.1985),
    vec4f(0.979777, -0.82882, 0.099516, 0.141592),
    vec4f(1.370272, -0.587245, 0.110744, 0.176102),
    vec4f(1.651582, 0.906331, 0.071502, 0.096885),
    vec4f(0.769456, -0.892558, 0.051911, 0.103686),
    vec4f(1.395057, -0.499577, 0.031341, 0.042907)
);

const FINISH = array<vec4f, 218>(
    vec4f(0.59, 0.09, 1.0, 0.0),
    vec4f(1.0, 0.0, 0.0, 1.0),
    vec4f(1.13, 0.0, 6.0, 1.0),
    vec4f(1.35, -0.26, 3.0, 6.0),
    vec4f(0.62, -0.19, 0.0, 0.0),
    vec4f(1.0, 0.51, 4.0, 5.0),
    vec4f(0.91, 0.0, 3.0, 4.0),
    vec4f(0.69, 0.0, 10.0, 4.0),
    vec4f(0.94, -0.07, 2.0, 2.0),
    vec4f(1.0, 0.0, 2.0, 0.0),
    vec4f(2.9, -0.69, 10.0, 0.0),
    vec4f(1.26, -0.4, 12.0, 5.0),
    vec4f(1.21, 0.56, 10.0, 3.0),
    vec4f(1.07, 0.0, 0.0, 0.0),
    vec4f(1.28, 0.77, 3.0, 0.0),
    vec4f(1.0, 0.0, 3.0, 0.0),
    vec4f(0.92, 0.1, 1.0, 0.0),
    vec4f(1.42, 0.33, 3.0, 5.0),
    vec4f(1.1, 0.0, 0.0, 5.0),
    vec4f(0.73, 0.84, 0.0, 3.0),
    vec4f(1.14, 0.0, 1.0, 5.0),
    vec4f(0.91, 0.0, 1.0, 1.0),
    vec4f(1.0, 0.0, 2.0, 2.0),
    vec4f(1.241989, 2.992991, 10.0, 0.0),
    vec4f(1.168176, 2.113375, 4.0, 0.0),
    vec4f(0.938084, 2.530377, 1.0, 0.0),
    vec4f(1.136981, 1.574589, 6.0, 0.0),
    vec4f(0.925791, 0.448257, 0.0, 0.0),
    vec4f(1.159268, 1.726235, 12.0, 0.0),
    vec4f(0.8705, 2.095538, 3.0, 0.0),
    vec4f(0.879535, 2.624684, 6.0, 0.0),
    vec4f(0.922278, 1.505144, 3.0, 0.0),
    vec4f(1.136227, 2.590705, 4.0, 0.0),
    vec4f(1.229352, 0.77483, 0.0, 0.0),
    vec4f(0.918223, 1.605939, 10.0, 0.0),
    vec4f(0.890521, 0.066854, 7.0, 0.0),
    vec4f(0.933374, 1.132869, 10.0, 0.0),
    vec4f(1.014771, 1.936127, 4.0, 0.0),
    vec4f(1.171106, 2.412978, 4.0, 0.0),
    vec4f(1.030906, 2.237491, 6.0, 0.0),
    vec4f(1.21286, 2.584739, 7.0, 0.0),
    vec4f(1.046078, 1.598611, 3.0, 0.0),
    vec4f(1.157378, 1.817197, 10.0, 0.0),
    vec4f(0.918449, 2.799919, 4.0, 0.0),
    vec4f(0.906275, 2.828089, 4.0, 0.0),
    vec4f(1.157699, 1.508515, 12.0, 0.0),
    vec4f(1.246964, 1.695536, 0.0, 0.0),
    vec4f(0.988579, 2.596315, 0.0, 0.0),
    vec4f(0.970604, 2.526325, 4.0, 0.0),
    vec4f(0.856412, 2.057539, 11.0, 0.0),
    vec4f(0.931731, 0.793811, 5.0, 0.0),
    vec4f(1.000939, 0.101845, 11.0, 0.0),
    vec4f(1.11597, 2.208219, 7.0, 0.0),
    vec4f(1.019263, 0.815662, 11.0, 0.0),
    vec4f(1.008661, 0.079619, 10.0, 0.0),
    vec4f(0.867305, 2.162511, 0.0, 0.0),
    vec4f(0.885819, 2.879193, 1.0, 0.0),
    vec4f(0.893517, 2.583017, 10.0, 0.0),
    vec4f(1.035972, 0.411954, 11.0, 0.0),
    vec4f(1.166276, 2.753384, 1.0, 0.0),
    vec4f(0.885827, 1.839095, 6.0, 0.0),
    vec4f(1.124704, 0.266853, 10.0, 0.0),
    vec4f(1.135027, 1.401585, 11.0, 0.0),
    vec4f(1.165864, 2.064083, 6.0, 0.0),
    vec4f(1.00075, 1.928989, 12.0, 0.0),
    vec4f(1.209514, 0.863264, 2.0, 0.0),
    vec4f(1.206217, 2.700369, 7.0, 0.0),
    vec4f(1.225292, 2.219566, 12.0, 0.0),
    vec4f(1.043489, 1.470392, 11.0, 0.0),
    vec4f(0.929676, 0.469361, 5.0, 0.0),
    vec4f(1.241987, 0.037909, 10.0, 0.0),
    vec4f(0.985003, 2.241253, 2.0, 0.0),
    vec4f(1.169996, 1.829369, 11.0, 0.0),
    vec4f(1.016871, 1.970093, 1.0, 0.0),
    vec4f(1.086026, 1.715301, 1.0, 0.0),
    vec4f(0.866725, 1.963746, 0.0, 0.0),
    vec4f(0.892963, 1.432531, 7.0, 0.0),
    vec4f(0.919023, 0.152889, 10.0, 0.0),
    vec4f(1.133004, 0.358607, 10.0, 0.0),
    vec4f(1.043585, 2.521645, 1.0, 0.0),
    vec4f(1.118694, 1.547711, 7.0, 0.0),
    vec4f(0.971127, 1.055185, 0.0, 0.0),
    vec4f(0.968002, 2.543219, 5.0, 0.0),
    vec4f(1.249276, 2.935302, 5.0, 0.0),
    vec4f(1.126208, 1.014896, 0.0, 0.0),
    vec4f(0.92234, 0.280717, 3.0, 0.0),
    vec4f(0.941286, 0.657546, 7.0, 0.0),
    vec4f(0.869147, 2.30599, 1.0, 0.0),
    vec4f(1.060987, 2.033125, 12.0, 0.0),
    vec4f(1.229813, 2.456433, 10.0, 0.0),
    vec4f(0.979364, 0.487911, 3.0, 0.0),
    vec4f(1.24793, 0.366081, 1.0, 0.0),
    vec4f(0.926735, 0.455808, 1.0, 0.0),
    vec4f(1.105816, 2.378367, 3.0, 0.0),
    vec4f(1.165086, 1.861967, 0.0, 0.0),
    vec4f(1.186965, 2.28861, 1.0, 0.0),
    vec4f(1.244801, 1.51973, 3.0, 0.0),
    vec4f(0.85474, 1.069752, 12.0, 0.0),
    vec4f(0.996293, 1.233408, 10.0, 0.0),
    vec4f(1.03379, 2.938527, 6.0, 0.0),
    vec4f(1.020052, 0.182096, 2.0, 0.0),
    vec4f(1.151144, 2.782871, 0.0, 0.0),
    vec4f(1.07372, 1.053599, 11.0, 0.0),
    vec4f(1.108056, 1.65946, 0.0, 0.0),
    vec4f(1.040661, 2.984862, 2.0, 0.0),
    vec4f(1.088465, 0.811645, 3.0, 0.0),
    vec4f(0.87092, 1.729223, 2.0, 0.0),
    vec4f(1.139765, 2.879018, 7.0, 0.0),
    vec4f(0.973032, 2.02425, 3.0, 0.0),
    vec4f(0.993712, 2.117596, 4.0, 0.0),
    vec4f(1.062447, 1.222937, 11.0, 0.0),
    vec4f(0.906984, 0.040975, 1.0, 0.0),
    vec4f(0.981534, 1.693094, 6.0, 0.0),
    vec4f(1.185104, 1.315759, 12.0, 0.0),
    vec4f(1.226483, 2.297427, 10.0, 0.0),
    vec4f(1.236544, 1.609668, 5.0, 0.0),
    vec4f(0.996732, 1.983361, 10.0, 0.0),
    vec4f(1.241914, 2.182097, 6.0, 0.0),
    vec4f(1.248585, 2.321178, 12.0, 0.0),
    vec4f(0.930579, 2.014503, 7.0, 0.0),
    vec4f(1.167162, 2.256388, 12.0, 0.0),
    vec4f(1.051934, 2.841791, 10.0, 0.0),
    vec4f(0.871978, 2.640192, 6.0, 0.0),
    vec4f(1.218874, 1.894486, 12.0, 0.0),
    vec4f(1.233483, 1.355416, 2.0, 0.0),
    vec4f(1.190634, 1.613722, 12.0, 0.0),
    vec4f(0.947413, 2.567335, 11.0, 0.0),
    vec4f(1.132141, 1.383712, 1.0, 0.0),
    vec4f(1.026147, 0.232947, 12.0, 0.0),
    vec4f(0.886856, 2.923387, 10.0, 0.0),
    vec4f(1.21227, 0.286708, 12.0, 0.0),
    vec4f(1.096634, 2.219181, 7.0, 0.0),
    vec4f(1.179816, 1.778696, 3.0, 0.0),
    vec4f(1.090034, 2.97704, 7.0, 0.0),
    vec4f(1.134641, 2.187346, 12.0, 0.0),
    vec4f(1.032225, 1.01406, 12.0, 0.0),
    vec4f(0.980912, 0.870902, 12.0, 1.0),
    vec4f(1.033576, 1.053513, 6.0, 1.0),
    vec4f(0.91928, 0.040949, 11.0, 1.0),
    vec4f(1.245807, 1.072299, 7.0, 1.0),
    vec4f(1.096508, 1.24624, 6.0, 1.0),
    vec4f(1.004679, 2.032551, 11.0, 1.0),
    vec4f(1.117809, 0.895773, 0.0, 1.0),
    vec4f(0.882991, 0.77562, 5.0, 1.0),
    vec4f(1.093354, 0.883505, 11.0, 1.0),
    vec4f(1.110488, 1.35392, 6.0, 1.0),
    vec4f(1.238951, 1.792376, 3.0, 1.0),
    vec4f(0.85211, 0.246814, 10.0, 1.0),
    vec4f(1.098591, 1.775862, 10.0, 1.0),
    vec4f(0.854239, 1.645253, 2.0, 1.0),
    vec4f(1.158577, 1.532968, 11.0, 1.0),
    vec4f(0.951535, 0.828402, 4.0, 1.0),
    vec4f(0.938259, 1.589203, 0.0, 1.0),
    vec4f(0.971987, 0.042123, 1.0, 1.0),
    vec4f(1.133135, 0.376692, 12.0, 1.0),
    vec4f(0.94087, 2.199107, 10.0, 1.0),
    vec4f(1.039513, 0.149569, 11.0, 1.0),
    vec4f(1.122239, 2.261975, 2.0, 1.0),
    vec4f(1.131989, 2.20707, 11.0, 1.0),
    vec4f(1.21418, 1.454211, 1.0, 1.0),
    vec4f(1.084018, 1.154459, 7.0, 1.0),
    vec4f(1.184553, 1.879607, 7.0, 1.0),
    vec4f(1.102055, 1.865606, 0.0, 1.0),
    vec4f(1.239084, 0.738851, 3.0, 1.0),
    vec4f(1.145605, 0.492534, 0.0, 1.0),
    vec4f(0.976511, 2.335274, 10.0, 1.0),
    vec4f(0.962232, 0.191032, 11.0, 1.0),
    vec4f(1.03341, 0.616464, 12.0, 1.0),
    vec4f(0.892868, 2.180673, 2.0, 1.0),
    vec4f(1.033206, 0.306064, 11.0, 1.0),
    vec4f(0.866981, 1.64884, 4.0, 1.0),
    vec4f(1.147176, 1.314277, 6.0, 1.0),
    vec4f(0.897883, 1.439948, 10.0, 1.0),
    vec4f(1.012148, 1.012668, 0.0, 1.0),
    vec4f(1.154125, 1.944746, 0.0, 1.0),
    vec4f(1.081832, 0.668502, 0.0, 1.0),
    vec4f(0.872309, 1.563735, 12.0, 1.0),
    vec4f(0.882242, 1.22479, 1.0, 1.0),
    vec4f(0.919378, 2.915222, 6.0, 1.0),
    vec4f(1.118761, 1.877215, 3.0, 1.0),
    vec4f(1.031428, 1.918719, 11.0, 1.0),
    vec4f(1.116135, 0.436535, 1.0, 1.0),
    vec4f(0.985146, 1.277402, 1.0, 1.0),
    vec4f(1.035064, 0.198692, 11.0, 1.0),
    vec4f(1.119125, 2.831654, 1.0, 1.0),
    vec4f(1.00986, 2.556214, 5.0, 1.0),
    vec4f(0.914495, 2.280193, 1.0, 1.0),
    vec4f(0.934417, 2.005886, 10.0, 1.0),
    vec4f(1.12514, 0.653049, 10.0, 1.0),
    vec4f(1.128338, 0.022241, 11.0, 1.0),
    vec4f(0.86094, 0.70675, 3.0, 1.0),
    vec4f(1.038448, 0.580505, 10.0, 1.0),
    vec4f(0.873299, 2.043731, 5.0, 1.0),
    vec4f(1.093508, 1.760662, 11.0, 1.0),
    vec4f(1.232794, 2.168921, 0.0, 1.0),
    vec4f(1.074449, 1.455896, 6.0, 1.0),
    vec4f(1.000473, 1.894928, 7.0, 1.0),
    vec4f(1.081425, 1.04411, 4.0, 1.0),
    vec4f(1.13512, 2.891152, 12.0, 1.0),
    vec4f(0.904202, 1.713844, 10.0, 1.0),
    vec4f(1.085982, 0.716149, 6.0, 1.0),
    vec4f(1.121098, 2.467123, 3.0, 1.0),
    vec4f(1.184465, 0.718659, 4.0, 1.0),
    vec4f(0.920117, 2.002332, 6.0, 1.0),
    vec4f(1.06103, 1.477556, 4.0, 1.0),
    vec4f(1.212529, 1.303882, 10.0, 1.0),
    vec4f(0.88082, 2.476056, 6.0, 1.0),
    vec4f(0.937055, 2.054812, 7.0, 1.0),
    vec4f(0.986073, 0.308472, 0.0, 1.0),
    vec4f(1.092298, 2.858616, 4.0, 1.0),
    vec4f(0.990132, 0.370593, 4.0, 1.0),
    vec4f(0.983575, 1.84883, 3.0, 1.0),
    vec4f(0.878593, 2.022153, 12.0, 1.0),
    vec4f(0.937635, 2.97322, 11.0, 1.0),
    vec4f(0.913442, 1.820082, 4.0, 1.0),
    vec4f(0.949615, 2.940596, 6.0, 1.0),
    vec4f(1.077993, 1.632632, 5.0, 1.0),
    vec4f(0.880864, 2.685607, 2.0, 1.0)
);

fn turn(p: vec2f, a: f32) -> vec2f {
    return cos(a) * p + sin(a) * vec2f(-p.y, p.x);
}

fn rig(v: vec3f) -> vec3f {
    return vec3f(dot(viewMatrix[0].xyz, v), dot(viewMatrix[1].xyz, v), dot(viewMatrix[2].xyz, v));
}

// Fold successive bands of syrup back into the previous pour.
fn pour(p: vec2f, wave: f32) -> vec2f {
    var q: vec2f = p;
    for (var j: i32 = 0; j < 4; j++) {
        var k: f32 = f32(j) * 1.51;
        var d: vec2f = sin(q.yx * 2.37 + vec2f(k, -k) + 1.12 * sin(q * 1.4 + vec2f(wave)));
        q = turn(q + d * (0.32 + 0.16 * swirl), 0.83);
    }
    return q;
}

fn oval(p: vec2f, c: vec2f, r: vec2f) -> f32 {
    var d: f32 = length((p-c)/r);
    return 1.0-smoothstep(0.94,1.04,d);
}


// Trap flecks and bubbles between the colored core and a clear outer shell.
fn sugarGlass(body: vec3f, direction: vec3f, n: vec3f, surfacePoint: vec3f, motif: vec3f, wave: f32, spin: f32, glaze: f32) -> vec3f {
    var bounce: vec3f = reflect(direction,n);
    var facing: f32 = clamp(-dot(n,direction),0.0,1.0);
    var frost: f32 = (1.0-facing)*(1.0-facing);
    var bent: vec3f = refract(direction,n,0.72);
    var backing: vec3f = surfacePoint+bent*(0.59+0.81*facing);
    var glazeUV: vec2f = turn(backing.xy+vec2f(0.29,-0.51)*backing.z,spin*0.52);
    var fold: vec2f = pour(glazeUV*2.72, wave);
    var lip: f32 = sin(4.3*fold.x-2.8*fold.y+sin(5.0*fold.y));
    var fine: f32 = cos(15.2*fold.x+3.1*fold.y+lip*3.3);
    var syrup: vec3f = mix(vec3f(0.02,0.32,0.72),vec3f(0.86,0.06,0.28),smoothstep(-0.8,0.56,lip));
    syrup = mix(syrup,motif,0.58+0.07*fine);
    var backlight: f32 = smoothstep(0.05,0.98,-n.y+0.20*sin(fold.x));
    var tint: vec3f = mix(body,body*vec3f(0.80,0.66,0.78)+syrup*0.46,0.66*backlight);
    tint += body*vec3f(0.30,0.22,0.24)*backlight*smoothstep(-0.2,0.9,lip);
    var uv: vec2f = (surfacePoint.xy+surfacePoint.z*vec2f(0.16,0.18)+bent.xy*0.16)*12.1+vec2f(spin);
    var cell: vec2f = floor(uv);
    var salt: vec2f = fract(cell*vec2f(0.303,0.639)+cell.yx*vec2f(0.825,0.172));
    var seed: f32 = fract(dot(salt,salt.yx+vec2f(3.76,7.01)));
    var v: vec2f = fract(uv)-vec2f(0.25)-salt*0.50;
    var size: f32 = 0.11+0.157*seed;
    var r: f32 = length(v)/size;
    var sparkle: f32 = (1.0-smoothstep(0.09,0.62,length(v/size+vec2f(0.28,-0.42))));
    var bubble: f32 = smoothstep(0.51,0.83,r)*(1.0-smoothstep(0.82,1.13,r));
    var fleck: f32 = smoothstep(0.81,0.96,seed)*smoothstep(0.19,0.58,facing);
    tint += vec3f(1.0,0.76,0.66)*fleck*(0.43*sparkle+0.19*bubble);
    tint *= 1.0-0.34*fleck*(1.0-smoothstep(0.36,0.89,r));
    var pane: vec2f = turn(bounce.xy-vec2f(-0.39,0.67),0.35);
    var light: f32 = (1.0-smoothstep(0.80,1.16,length(pane*vec2f(1.7,3.9))))*smoothstep(0.1,0.53,bounce.z);
    var ribbon: f32 = 1.0-smoothstep(0.0,0.42,abs(bounce.y+0.28+0.16*bounce.x));
    tint += glaze*(vec3f(0.95,0.94,0.98)*light*0.86+vec3f(0.97,0.47,0.61)*ribbon*0.09+frost*0.21);
    return tint;
}



fn lacquer(n0: vec3f, rd: vec3f, subject: vec3f, kind: f32, wave: f32, phase: f32, skin: f32) -> vec3f {
    var n: vec3f = n0;
    var q: vec3f = vec3f(turn(n.xy, phase), n.z);
    var f: vec2f = pour(q.xy * 2.8 + q.z * vec2f(0.21, 0.38) + vec2f(phase * 0.27,0.0), wave);
    var roll: vec2f = vec2f(sin(f.x * 2.15 + 1.15 * cos(f.y * 3.2) + wave), cos(f.y * 2.43 + 0.75 * f.x));
    var vein: f32 = 0.51 * roll.x + 0.45 * roll.y + 0.09 * sin(6.0 * f.x - f.y);
    var slope: f32 = 1.0 - smoothstep(0.01, 0.21, abs(vein - 0.185));
    var lip: f32 = 1.0 - smoothstep(0.01, 0.13, abs(vein - 0.24));
    var pigment: vec3f = TINTS[i32(kind)];
    var v: f32 = 0.5+0.5*vein;
    var l: f32 = 0.5+0.5*roll.y;
    var candy: vec3f = mix(TINTS[0],TINTS[4],smoothstep(0.22,0.48,v));
    candy = mix(candy,TINTS[3],smoothstep(0.57,0.92,l));
    candy = mix(candy,TINTS[7],smoothstep(0.70,0.93,v));
    var pourAmount: f32 = 0.0;
    if (skin==1.0) { pourAmount = 0.24+0.55*smoothstep(-0.1,0.68,subject.x-subject.y+0.4*l); }
    if (skin==2.0) { pourAmount = 0.85*smoothstep(-0.10,0.0,-subject.y+0.46*v-0.29); }
    if (skin==3.0) { pourAmount = 0.95*smoothstep(0.42,0.62,0.5+0.5*sin(10.0*subject.y+subject.x+1.5*subject.z)); }
    if (skin==4.0) {
        var ring: f32 = length(subject.xy+vec2f(0.21,-0.32));
        pourAmount = 0.89*smoothstep(0.31,0.35,ring)*(1.0-smoothstep(0.63,0.67,ring));
        pigment = mix(pigment,TINTS[4],1.0-smoothstep(0.12,0.18,ring));
    }
    if (skin==5.0) { pourAmount = 0.64+0.32*v; }
    if (skin==6.0) { pourAmount = smoothstep(0.53,0.57,subject.y+0.16*cos(9.0*subject.x)); }
    pigment = mix(pigment,candy,0.42*pourAmount);
    pigment += vec3f(0.41,0.21,0.20)*smoothstep(0.81,0.93,v)*smoothstep(0.8,0.91,l)*pourAmount;
    n = normalize(n+swirl*vec3f(v-0.5,l-0.5,lip-0.3)*(0.023+pourAmount*0.35));
    if (skin < 7.0) {
        var seam: f32 = smoothstep(0.33,0.36,subject.y)*(1.0-smoothstep(0.37,0.44,subject.y));
        pigment += seam*0.22*step(0.05,pourAmount)*vec3f(0.85,0.41,0.52);
        pigment = mix(pigment,vec3f(0.98,0.23,0.32)+0.19*candy,pourAmount*0.34);
        pigment += vec3f(0.29,0.17,0.22)*pow(0.5+0.5*sin(7.83*f.x+2.93*f.y),12.0)*smoothstep(0.25,0.95,l)*0.48;
    }
    if (skin==6.0) {
        var labelUV: vec2f = abs(subject.xy-vec2f(-0.20,0.04))-vec2f(0.29,0.17);
        var stamp: f32 = length(max(vec2f(0.0),labelUV))+min(0.0,max(labelUV.x,labelUV.y));
        pigment = mix(vec3f(0.96,0.26,0.04),vec3f(0.99,0.77,0.18),1.0-smoothstep(0.61,0.69,subject.y+1.24));
        pigment = mix(pigment,vec3f(0.76,0.14,0.13),1.0-smoothstep(0.09,0.14,stamp));
        pigment = mix(pigment,vec3f(0.04,0.71,0.78),1.0-smoothstep(0.04,0.08,stamp));
    }
    if (skin==4.0) {
        var curl: vec2f = subject.xy-vec2f(0.03,0.12);
        var coil: f32 = sin(length(curl)*21.5-atan2(curl.y,curl.x));
        pigment = mix(pigment,vec3f(0.01,0.78,0.87),smoothstep(-0.23,0.43,coil));
        n = normalize(n+0.12*coil*vec3f(curl,0.0));
    }
    var light: vec3f = normalize(vec3f(-0.71, 0.74, 0.28));
    var key: f32 = dot(n, light);
    var rim: f32 = pow(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 2.2);
    var bounce: vec3f = vec3f(0.51, 0.02, 0.39);
    if (kind == 2.0) { bounce = vec3f(0.98, 0.23, 0.13); }
    var col: vec3f = mix(pigment * vec3f(0.44, 0.34, 0.58) + vec3f(0.1, 0.02, 0.10), pigment, smoothstep(-0.72, 0.50, key));
    col += vec3f(0.325, 0.225, 0.136) * smoothstep(0.0, 1.0, key);
    col = mix(col, bounce, 0.76 * smoothstep(0.55, 1.0, -n.y));
    var r: vec3f = reflect(rd, n);
    var pane: vec2f = turn(vec2f(dot(r, vec3f(0.71, 0.71, 0.0)), r.z - 0.37), 0.16);
    var box: f32 = length(max(abs(pane * vec2f(0.55, 1.0)) - vec2f(0.086, 0.078), vec2f(0.0)));
    var sheen: f32 = 1.0 - smoothstep(0.07, 0.21, box);
    sheen *= smoothstep(0.2, 0.65, dot(r, light));
    var line: f32 = 1.0 - smoothstep(0.0, 0.30, abs(r.z + 0.56 + 0.05 * vein));
    col += gloss * (sheen * vec3f(0.39, 0.48, 0.61) + vec3f(0.17, 0.13, 0.15) * line * max(key, 0.0));
    col += gloss * (0.18 * rim + smoothstep(0.35, 1.0, -r.y) * (0.105 + 0.05 * vein)) * vec3f(1.0, 0.39, 0.73);
    var under: f32 = smoothstep(0.45, 1.0, -n.y + 0.15 * vein);
    var edge: vec3f = mix(vec3f(0.18, 0.50, 0.95), vec3f(0.99, 0.28, 0.31), smoothstep(-0.6, 0.15, sin(phase + r.x * 3.0 + vein)));
    col = mix(col, edge, gloss * (0.47 * under + 0.43 * rim));
    col += gloss * 0.24 * smoothstep(0.6, 1.0, key) * vec3f(0.47,0.62,0.95);
    if (kind == 2.0) {
        col = mix(col, vec3f(1.0, 0.61, 0.62), 0.61 * smoothstep(0.34, 1.02, -n.y + n.x * 0.34));
    }
    if (skin > 0.5 && skin < 7.0) {
        var edgeLight: f32 = smoothstep(0.32, 0.9, dot(n, light));
        col = col * 0.92 + vec3f(0.74, 0.68, 0.93) * gloss * edgeLight * lip * 0.62;
    }
    var shell: f32 = 0.52;
    if (skin>=7.0) { shell = 0.88*smoothstep(0.47,0.87,length(subject.xy)); }
    col = mix(col,sugarGlass(col,rd,n,subject,candy,wave,phase,gloss),shell);
    col += gloss*vec3f(0.52,0.38,0.43)*pow(max(0.0,dot(light,r)),9.0);
    return col;
}

fn paint(coord: vec2f) -> vec3f {
    var uv: vec2f = turn((2.0*coord-resolution)/(resolution.y*zoom),rotation*0.01745329252);
    var eye: vec3f = rig(-viewMatrix[3].xyz)*0.8;
    var ray: vec3f = rig(normalize(vec3f(uv*(viewTanHalfFov/0.57735026919),-4.0)));
    var cycle: f32 = fract(time);
    if (motion <= 0.0) { cycle = 0.0; }
    var wave: f32 = 6.28318530718*cycle;
    var nearest: f32 = 40.0;
    var behind: f32 = 41.0;
    var normal: vec3f = vec3f(0.0);
    var subject: vec3f = vec3f(0.0);
    var tone: f32 = -1.0;
    var skinId: f32 = 0.0;
    var seed: f32 = 0.0;
    var shadow: f32 = 1.0;
    var rings: f32 = 0.0;
    var depth: f32 = 0.0;
    var pull: vec2f = vec2f(0.0);
    var dist: f32 = 8.0;
    if (ray.z < -0.001 && eye.z > -0.14) {
        dist = (-0.14-eye.z)/ray.z;
        nearest = dist;
    }
    var floorPos: vec2f = (eye+min(7.0,dist)*ray).xy;
    var pitch: f32 = 1.67+0.76*motion;
    var across: f32 = max(1.0e-10,dot(ray.xz,ray.xz));
    var width: f32 = sqrt(across);
    for (var i: i32 = 0; i < 218; i++) {
        var bead: vec4f = FORMS[i];
        var info: vec4f = FINISH[i];
        var center: vec3f = bead.xyz;
        var radius: f32 = bead.w;
        var copies: f32 = 1.0;
        var stride: f32 = 0.0;
        var shift: f32 = center.y+pitch*cycle;
        var dx: f32 = floorPos.x-center.x;
        var miss: f32 = abs((center.x-eye.x)*ray.z-(center.z-eye.z)*ray.x);
        var bound: f32 = radius*max(1.0,info.x);
        if (miss > width*bound && abs(dx)>3.24*(radius+0.009)) { continue; }
        var foot: vec2f = vec2f(dx,floorPos.y-shift);
        foot.y -= pitch*floor(foot.y/pitch+0.5);
        var spot: vec2f = foot/(radius+0.009)-vec2f(0.35,-0.47);
        shadow *= 0.27+0.73*smoothstep(0.12,5.34,dot(spot,spot));
        pull += foot*(1.0-smoothstep(0.0,8.32,dot(spot,spot)))*1.35;
        var rr: f32 = dot(foot,foot)/(radius*radius);
        rings += 1.0-smoothstep(0.0,0.21,abs(rr-1.28));
        if (miss > width*bound) { continue; }
        center.y = shift;
        var cap: f32 = max(1.0,info.x)*radius;
        var axis: f32 = dot(center.xz-eye.xz,ray.xz)/across;
        var height: f32 = eye.y+axis*ray.y-center.y;
        if (pitch*pitch*across>4.0*cap*cap) {
            center.y += pitch*floor(height/pitch+0.5);
        } else {
            // At a grazing angle the ray may pass through several cells.
            // Visit only the cells between cylinder entry and the last visible hit.
            var closest: vec2f = center.xz-eye.xz-ray.xz*axis;
            var discY: f32 = cap*cap-dot(closest,closest);
            if (discY<=0.0) { continue; }
            var sizeY: f32 = sqrt(discY/across);
            var startY: f32 = max(0.0,axis-sizeY);
            var stopY: f32 = min(nearest,axis+sizeY);
            if (startY>stopY) { continue; }
            var y0: f32 = eye.y+ray.y*startY-center.y;
            var y1: f32 = eye.y+ray.y*stopY-center.y;
            var low: f32 = ceil((min(y0,y1)-cap)/pitch);
            var high: f32 = floor((max(y0,y1)+cap)/pitch);
            if (ray.y<0.0) { center.y += high*pitch; }
            else { center.y += low*pitch; }
            copies = high-low+1.0;
            stride = sign(ray.y)*pitch;
        }
        for (var lane: i32 = 0; lane < 26; lane++) {
            if (f32(lane)>=copies) { break; }
            var v: vec3f = eye-center;
            v.y -= stride*f32(lane);
            var along: f32 = -dot(ray,v);
            var side: vec3f = v+ray*along;
            var limit: f32 = max(info.x,1.0)*radius;
            if (dot(side,side)>limit*limit || along-limit>nearest || along+limit<0.0) { continue; }
            var axes: vec3f = vec3f(1.0,info.x,0.97)*radius;
            var o: vec3f = vec3f(turn(v.xy,-info.y),v.z)/axes;
            var d: vec3f = vec3f(turn(ray.xy,-info.y),ray.z)/axes;
            var a: f32 = dot(d,d);
            var mid: f32 = -dot(o,d)/a;
            var delta: vec3f = o+d*mid;
            var span: f32 = 1.0-dot(delta,delta);
            if (span <= 0.0) { continue; }
            var halfChord: f32 = sqrt(span/a);
            if (mid-halfChord<=0.001) { halfChord = -halfChord; }
            var hit: f32 = mid-halfChord;
            if (hit <= 0.001) { continue; }
            behind = min(behind,max(hit,nearest));
            if (hit >= nearest) { continue; }
            nearest = hit;
            subject = delta-d*halfChord;
            var grad: vec3f = subject/axes;
            normal = sign(halfChord)*normalize(vec3f(turn(grad.xy,info.y),grad.z));
            tone = info.z;
            skinId = info.w;
            seed = f32(i)*2.81;
            depth = center.z;
            break;
        }
    }
    if (tone>=0.0) {
        var coat: vec3f = lacquer(normal,ray,subject,tone,wave,seed,skinId)*(0.75+0.25*smoothstep(0.0,0.145,behind-nearest));
        return coat*(0.81+0.19*shadow)+0.074*smoothstep(0.0,0.75,subject.y)*vec3f(1.0,0.43,0.52);
    }
    var travel: f32 = floorPos.y*(6.28318530718/pitch)-wave;
    var q: vec2f = pour(vec2f(floorPos.x*6.52,3.51*sin(travel)+0.54*cos(travel*2.0+floorPos.x))+pull*6.0,travel);
    q = q*0.83+0.35*pour(q*0.56+floorPos.x*vec2f(1.0,0.1),travel);
    var ribbon: f32 = sin(3.92*q.x+1.29*sin(q.y*2.66)+travel);
    var pool: vec3f = mix(vec3f(0.56,0.19,0.44),vec3f(0.68,0.21,0.33),0.5+0.5*ribbon);
    pool = mix(pool,vec3f(0.07,0.17,0.52),0.21*smoothstep(0.6,1.0,cos(2.34*q.y)));
    pool += vec3f(0.18,0.09,0.17)*(smoothstep(0.86,1.0,ribbon)+0.5*min(1.0,rings))*gloss;
    pool += vec3f(0.17,0.09,0.14)*smoothstep(0.71,1.0,sin(q.y*7.1+q.x*4.1))*smoothstep(0.32,0.91,ribbon);
    var lace: f32 = sin(q.x*11.4+1.4*cos(q.y*6.1)+1.9*ribbon);
    var patina: vec2f = floorPos*vec2f(36.0,80.0/pitch)-vec2f(0.0,cycle*80.0);
    var key: vec2f = floor(patina);
    key.y -= 80.0*floor(key.y/80.0);
    var bits: vec2f = fract(key*vec2f(0.73,0.22)+key.yx*vec2f(0.55,0.39));
    var bead: vec2f = fract(patina)-0.24-0.53*bits;
    var seedDetail: f32 = fract(dot(bits,bits.yx+vec2f(7.12,9.6)));
    var button: f32 = 1.0-smoothstep(0.20,0.29+0.08*seedDetail,length(bead));
    button *= smoothstep(0.45,0.86,seedDetail);
    pool *= 1.0-0.12*smoothstep(0.65,0.95,lace)*smoothstep(0.1,0.9,ribbon);
    pool += vec3f(0.071,0.04,0.09)*gloss*(smoothstep(0.84,1.0,lace)*smoothstep(0.6,0.9,sin(3.4*q.y+travel))+0.44*smoothstep(0.73,0.89,rings));
    var chips: vec3f = mix(vec3f(0.03,0.66,0.78),vec3f(0.99,0.73,0.23),bits.x);
    pool = mix(pool,chips+0.62*(1.0-smoothstep(0.04,0.17,length(bead+vec2f(0.07,-0.085)))),button*0.94);
    return pool*(0.28+0.69*shadow)+vec3f(0.19,0.108,0.16)*smoothstep(-0.99,0.8,floorPos.y+floorPos.x)+vec3f(0.044,0.017,0.059);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(vec4f(paint(pos.xy), 1.0), pos.xy);
}
