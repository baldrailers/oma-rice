#ifndef ALLOW_INCLUDES
#define ALLOW_INCLUDES
#extension GL_ARB_shading_language_include : enable
#endif
#include "cm_helpers.glsl"
#include "gradient.glsl"
#if USE_ROUNDING
#include "rounding.glsl"
#endif

// @JAF_SETTINGS@ -- bin/jaf-window-shape writes the settings here; these
// are the fallbacks (cut two corners, solid border, plain shadow).
#ifndef JAF_CUT_TWO
#define JAF_CUT_TWO 1
#endif
#ifndef JAF_BORDER
#define JAF_BORDER 0
#endif
#ifndef JAF_PITCH
#define JAF_PITCH 10.0
#endif
#ifndef JAF_BRACKET
#define JAF_BRACKET 40.0
#endif
#ifndef JAF_HALFTONE_ON
#define JAF_HALFTONE_ON 0
#endif
#ifndef JAF_HALFTONE
#define JAF_HALFTONE 6.0
#endif
#ifndef JAF_HT_GAIN
#define JAF_HT_GAIN 1.0
#endif

// jaf border styles (JAF_BORDER: 0 solid, 1 dots, 2 dashes, 3 corner brackets).
// The ring is measured along its centre line, one quarter at a time (the
// shape is mirror-symmetric): from the middle of the top edge, round the
// corner, to the middle of the side. Each quarter fits a whole number of
// dots or dashes, so one always sits in the middle of every edge and on
// every corner, and neighbouring quarters meet without a seam.
//   centred  pixel, relative to the middle of the border box
//   halfBox  half the border box (outer edge)
//   radius   the outer corner radius Hyprland passes; the centre line's
//            corner is radius - thick/2 (0 for a square corner)
float jafBorderMask(vec2 centred, vec2 halfBox, float thick, float radius, float roundingPower, bool square) {
    float h = thick * 0.5;
    vec2  p = abs(centred);
    float A = halfBox.x - h;
    float B = halfBox.y - h;
    float R = square ? 0.0 : clamp(radius - h, 0.0, min(A, B));
    bool  cut = roundingPower < 1.05;
    float cornerLen = R <= 0.0 ? 0.0 : (cut ? R * 1.41421356 : R * 1.57079633);
    float quarter = (A - R) + cornerLen + (B - R);

    float dx = p.x - (A - R);
    float dy = p.y - (B - R);
    float s;      // distance along the centre line from the top middle
    float across; // distance off the centre line
    if (dx > 0.0 && dy > 0.0 && R > 0.0) {
        if (cut) {
            float u = clamp((dx - (p.y - B)) * 0.70710678, 0.0, cornerLen);
            s = (A - R) + u;
            across = (p.x + p.y - (A + B - R)) * 0.70710678;
        } else {
            vec2 v = vec2(dx, dy);
            s = (A - R) + atan(v.x, v.y) * R;
            across = length(v) - R;
        }
    } else if (dx > 0.0 && dy > 0.0) {
        s = A;
        across = max(dx, dy);
    } else if (dy > dx) {
        s = p.x;
        across = p.y - B;
    } else {
        s = (A - R) + cornerLen + (B - R - p.y);
        across = p.x - A;
    }

#if JAF_BORDER == 3
    // Brackets: the ring only within JAF_BRACKET of the corner.
    float fromCorner = max((A - R) - s, s - ((A - R) + cornerLen));
    return 1.0 - smoothstep(JAF_BRACKET - 0.75, JAF_BRACKET + 0.75, fromCorner);
#else
    float n     = max(1.0, floor(quarter / JAF_PITCH + 0.5));
    float pitch = quarter / n;
    float ds    = s - pitch * floor(s / pitch + 0.5);
#if JAF_BORDER == 1
    // Dots as wide as the border.
    return 1.0 - smoothstep(h - 0.6, h + 0.6, length(vec2(ds, across)));
#else
    // Dashes, a little over half the pitch.
    float half_ = pitch * 0.28;
    return 1.0 - smoothstep(half_ - 0.6, half_ + 0.6, abs(ds));
#endif
#endif
}

#if USE_MIRROR
vec4[2]
#else
vec4
#endif
    getBorder(vec2 v_texcoord, float alpha, vec2 fullSizeUntransformed, float radiusOuter, float thick, float radius, float roundingPower, vec2 topLeft, vec2 fullSize,
              int gradientLength, vec4 gradient[10], float angle, int gradient2Length, vec4 gradient2[10], float angle2, float gradientLerp
#if USE_CM
              ,
              int sourceTF, int targetTF, mat3 convertMatrix, vec2 srcTFRange, vec2 dstTFRange
#if USE_ICC
              ,
              highp sampler3D iccLut3D, float iccLutSize
#else
#if USE_TONEMAP || USE_SDR_MOD
              ,
              mat3 targetPrimariesXYZ
#endif
#if USE_TONEMAP
              ,
              float maxLuminance, float dstMaxLuminance, float dstRefLuminance, float srcRefLuminance, int tonemapMode
#endif
#if USE_SDR_MOD
              ,
              float sdrSaturation, float sdrBrightnessMultiplier
#endif
#endif
#endif
    ) {
    vec2 pixCoord         = vec2(gl_FragCoord);
    vec2 pixCoordOuter    = pixCoord;
    vec2 originalPixCoord = v_texcoord;
    originalPixCoord *= fullSizeUntransformed;
    float additionalAlpha = 1.0;

    vec4  pixColor = vec4(1.0, 1.0, 1.0, 1.0);

    bool  done = false;

    pixCoord -= topLeft + fullSize * 0.5;
    vec2 jafCentred = pixCoord;
#if USE_ROUNDING
    bool jafSquare = jafSquareCorner(pixCoord, roundingPower);
#else
    bool jafSquare = true;
#endif
    pixCoord *= vec2(lessThan(pixCoord, vec2(0.0))) * -2.0 + 1.0;
    pixCoordOuter = pixCoord;
    pixCoord -= fullSize * 0.5 - radius;
    pixCoordOuter -= fullSize * 0.5 - radiusOuter;

    // center the pixels don't make it top-left
    pixCoord += vec2(1.0, 1.0) / fullSize;
    pixCoordOuter += vec2(1.0, 1.0) / fullSize;

#if USE_ROUNDING
    if (min(pixCoord.x, pixCoord.y) > 0.0 && radius > 0.0 && !jafSquare) {
        float dist      = pow(pow(pixCoord.x, roundingPower) + pow(pixCoord.y, roundingPower), 1.0 / roundingPower);
        float distOuter = pow(pow(pixCoordOuter.x, roundingPower) + pow(pixCoordOuter.y, roundingPower), 1.0 / roundingPower);
        float h         = (thick / 2.0);

        if (dist < radius - h) {
            // lower
            float normalized = smoothstep(0.0, 1.0, (dist - radius + thick + SMOOTHING_CONSTANT) / (SMOOTHING_CONSTANT * 2.0));
            additionalAlpha *= normalized;
            done = true;
        } else if (min(pixCoordOuter.x, pixCoordOuter.y) > 0.0) {
            // higher
            float normalized = 1.0 - smoothstep(0.0, 1.0, (distOuter - radiusOuter + SMOOTHING_CONSTANT) / (SMOOTHING_CONSTANT * 2.0));
            additionalAlpha *= normalized;
            done = true;
        } else if (distOuter < radiusOuter - h) {
            additionalAlpha = 1.0;
            done            = true;
        }
    }
#endif

    // now check for other shit
    if (!done) {
        // distance to all straight bb borders
        float distanceT = originalPixCoord[1];
        float distanceB = fullSizeUntransformed[1] - originalPixCoord[1];
        float distanceL = originalPixCoord[0];
        float distanceR = fullSizeUntransformed[0] - originalPixCoord[0];

        // get the smallest
        float smallest = min(min(distanceT, distanceB), min(distanceL, distanceR));

        if (smallest > thick)
            discard;
    }

#if JAF_BORDER > 0
    additionalAlpha *= jafBorderMask(jafCentred, fullSize * 0.5, thick, radius, roundingPower, jafSquare);
#endif

    if (additionalAlpha == 0.0)
        discard;

    pixColor = getColorForCoord(v_texcoord, gradientLength, gradient, angle, gradient2Length, gradient2, angle2, gradientLerp);
    pixColor.rgb *= pixColor[3];

#if USE_CM
    return doColorManagement(pixColor, alpha * additionalAlpha, sourceTF, targetTF, convertMatrix, srcTFRange, dstTFRange, 0.0
#if USE_ICC
                             ,
                             iccLut3D, iccLutSize
#else
#if USE_TONEMAP || USE_SDR_MOD
                             ,
                             targetPrimariesXYZ
#endif
#if USE_TONEMAP
                             ,
                             maxLuminance, dstMaxLuminance, dstRefLuminance, srcRefLuminance, tonemapMode
#endif
#if USE_SDR_MOD
                             ,
                             sdrSaturation, sdrBrightnessMultiplier
#endif
#endif
    );
#endif

#if USE_MIRROR
    vec4[2] pixColors;
    pixColors[0] = pixColor * alpha * additionalAlpha;
    pixColors[1] = pixColors[0];
    return pixColors;
#else
    pixColor *= alpha * additionalAlpha;
    return pixColor;
#endif
}
