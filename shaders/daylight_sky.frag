// Daylight solar sky gradient for Mantle's `shader` node.
// Port of Pond Interface's wallpaper/daylight/sky.frag to Mantle's GLSL ES 3.00 contract.
//
// Each stop carries an Oklab color in .xyz and its normalized vertical position in .w.
// `settings` carries (brightness, saturation, warmth, 0.0).
uniform vec4 stop0;
uniform vec4 stop1;
uniform vec4 stop2;
uniform vec4 stop3;
uniform vec4 stop4;
uniform vec4 stop5;
uniform vec4 settings;

float slope(float d0, float d1, float h0, float h1) {
    if (d0 * d1 <= 0.0) {
        return 0.0;
    }
    float w1 = 2.0 * h1 + h0;
    float w2 = h1 + 2.0 * h0;
    return (w1 + w2) / (w1 / d0 + w2 / d1);
}

float cubic(float y0, float y1, float m0, float m1, float h, float u) {
    float u2 = u * u;
    float u3 = u2 * u;
    return (2.0 * u3 - 3.0 * u2 + 1.0) * y0
        + (u3 - 2.0 * u2 + u) * h * m0
        + (-2.0 * u3 + 3.0 * u2) * y1
        + (u3 - u2) * h * m1;
}

vec3 oklab_to_srgb(vec3 lab) {
    float L = lab.x;
    float a = lab.y;
    float b = lab.z;
    vec3 lms = vec3(
        L + 0.3963377774 * a + 0.2158037573 * b,
        L - 0.1055613458 * a - 0.0638541728 * b,
        L - 0.0894841775 * a - 1.2914855480 * b
    );
    lms = lms * lms * lms;
    vec3 v = vec3(
        dot(vec3(4.0767416621, -3.3077115913, 0.2309699292), lms),
        dot(vec3(-1.2684380046, 2.6097574011, -0.3413193965), lms),
        dot(vec3(-0.0041960863, -0.7034186147, 1.7076147010), lms)
    );
    return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), v));
}

void main() {
    vec4 stops[6];
    stops[0] = stop0;
    stops[1] = stop1;
    stops[2] = stop2;
    stops[3] = stop3;
    stops[4] = stop4;
    stops[5] = stop5;

    float y = clamp(v_uv.y, 0.0, 1.0);
    int i = 0;
    for (int j = 1; j < 5; j++) {
        if (y >= stops[j].w) {
            i = j;
        }
    }

    vec4 a = stops[i > 0 ? i - 1 : 0];
    vec4 b = stops[i];
    vec4 c = stops[i + 1];
    vec4 d = stops[i < 4 ? i + 2 : 5];

    float h = max(c.w - b.w, 1e-5);
    float h0 = b.w - a.w;
    float h2 = d.w - c.w;
    float u = clamp((y - b.w) / h, 0.0, 1.0);

    vec3 lab;
    for (int k = 0; k < 3; k++) {
        float d1 = (c[k] - b[k]) / h;
        float m0 = h0 > 1e-5 ? slope((b[k] - a[k]) / h0, d1, h0, h) : d1;
        float m1 = h2 > 1e-5 ? slope(d1, (d[k] - c[k]) / h2, h, h2) : d1;
        lab[k] = cubic(b[k], c[k], m0, m1, h, u);
    }

    lab.x = settings.x * tanh(lab.x / 0.75);
    lab.y *= settings.y;
    lab.z = lab.z * settings.y + settings.z * lab.x;
    float chroma = length(lab.yz);
    if (chroma > 0.085) {
        lab.yz *= 0.085 / chroma;
    }

    vec3 color = oklab_to_srgb(lab);
    for (int j = 0; j < 16; j++) {
        if (all(greaterThanEqual(color, vec3(0.0))) && all(lessThanEqual(color, vec3(1.0)))) {
            break;
        }
        lab.yz *= 0.85;
        color = oklab_to_srgb(lab);
    }

    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    fragColor = vec4(clamp(color + noise / 255.0, 0.0, 1.0), 1.0);
}
