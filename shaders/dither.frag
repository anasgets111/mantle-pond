// Interleaved gradient noise dither for `effect.shader` (input = "content").
// Port of Pond Interface's dither.frag to Mantle's GLSL ES 3.00 contract.

void main() {
    vec4 color = mantle_input(v_uv);
    float noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
    // Keep dithered RGB within the premultiplied-alpha range.
    fragColor = vec4(clamp(color.rgb + noise / 255.0, vec3(0.0), vec3(color.a)), color.a);
}
