#version 300 es
// CRT screen shader for the Phosphor theme (decoration:screen_shader).
//
// Scanlines, a little phosphor bloom around bright pixels, a vignette and
// darkened rounded corners like the edge of a tube. Static on purpose -- no
// time-based flicker -- so it only costs GPU while the screen is redrawing.
// Toggled with SUPER + ALT + C (bin/jaf-crt-toggle).
//
// Deliberately no barrel curvature or RGB misconvergence: curvature moves what
// is drawn away from where the pointer actually clicks (60 px out at the
// corners), and colour fringes have no place on a one-colour phosphor.
precision highp float;

in vec2 v_texcoord;
uniform sampler2D tex;
out vec4 fragColor;

const float SCAN_DEPTH = 0.20;   // how dark the gaps between scanlines get
const float SCAN_PERIOD = 3.0;   // physical pixels per scanline
const float BLOOM = 0.30;        // phosphor bleed around bright pixels
const float VIGNETTE = 0.28;     // edge darkening toward the corners
const float CORNER = 0.035;      // tube corner radius, as a share of height

void main() {
  vec2 uv = v_texcoord;
  vec2 size = vec2(textureSize(tex, 0));
  vec2 px = 1.0 / size;

  vec3 col = texture(tex, uv).rgb;

  // Bloom: a small cross of samples, keeping only what is already bright.
  vec3 glow = vec3(0.0);
  glow += texture(tex, uv + vec2(px.x * 2.0, 0.0)).rgb;
  glow += texture(tex, uv - vec2(px.x * 2.0, 0.0)).rgb;
  glow += texture(tex, uv + vec2(0.0, px.y * 2.0)).rgb;
  glow += texture(tex, uv - vec2(0.0, px.y * 2.0)).rgb;
  glow += texture(tex, uv + px * 3.0).rgb;
  glow += texture(tex, uv - px * 3.0).rgb;
  glow /= 6.0;
  col += max(glow - 0.35, 0.0) * BLOOM;

  // Scanlines, one per SCAN_PERIOD physical pixels.
  float line = 0.5 + 0.5 * cos(uv.y * size.y * 6.28318 / SCAN_PERIOD);
  col *= 1.0 - SCAN_DEPTH * line;

  // Vignette.
  vec2 v = uv - 0.5;
  col *= 1.0 - VIGNETTE * dot(v, v) * 2.2;

  // Rounded tube corners: fade to black inside a corner radius, in pixels so
  // the corners stay round on any aspect ratio. Only the very corners darken;
  // nothing moves.
  vec2 p = uv * size;
  float r = CORNER * size.y;
  vec2 q = max(abs(p - size * 0.5) - (size * 0.5 - r), 0.0);
  float corner = 1.0 - smoothstep(r - 2.0, r, length(q));

  fragColor = vec4(col * corner, 1.0);
}
