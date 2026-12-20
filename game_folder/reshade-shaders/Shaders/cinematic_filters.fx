// ============================================================================
// CINEMATIC FILTERS
// ============================================================================
// A collection of cinematic colour grades in a single shader. Pick a look from
// the "Effect" list and dial the overall "Strength" up or down.
//
// Instead of fixed "Vivid" looks, the global Light Intensity/Spread, Warm
// Boost, Cold Boost and Color Limit sliders tune brightness and colour on top
// of any grade.

#include "ReShade.fxh"

static const float3 LUMA_709 = float3(0.2126, 0.7152, 0.0722);

// ============================================================================
// PARAMETERS
// ============================================================================

uniform int Effect <
    ui_type = "combo";
    ui_items =
        "Neutral\0"
        "70s Amber\0"
        "70s Film\0"
        "70s Polaroid\0"
        "80s Neon\0"
        "Bleach Bypass\0"
        "Blockbuster\0"
        "Cold Blue\0"
        "Cross Process\0"
        "Cyberpunk\0"
        "Dreamy\0"
        "Filmcore\0"
        "Filmcore Cool\0"
        "Filmcore Pastel\0"
        "Filmcore Warm\0"
        "Fuji Cool\0"
        "Golden Hour\0"
        "Grayscale\0"
        "Horror\0"
        "Kodak Warm\0"
        "Lomo\0"
        "Matrix Green\0"
        "Muted\0"
        "Noir\0"
        "Pastel\0"
        "Polaroid\0"
        "Romance\0"
        "Romance Rose\0"
        "Romance Soft\0"
        "Sci-Fi\0"
        "Sepia\0"
        "Silver\0"
        "Teal & Orange\0"
        "Vaporwave\0"
        "Vintage\0"
        "Vintage Fade\0"
        "Vintage Faded Blue\0"
        "Vintage Green\0"
        "Warm Sunset\0"
        "Western\0";
    ui_label = "Effect";
    ui_tooltip = "Select a cinematic colour grade. Neutral leaves the image untouched so the sliders below do all the work.";
> = 0;

uniform float Strength <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.5;
    ui_step = 0.01;
    ui_label = "Strength";
    ui_tooltip = "Blend between the original image and the selected cinematic look. Values above 1.0 push the look further.";
> = 1.0;

uniform float ShadowProtection <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.5;
    ui_step = 0.01;
    ui_label = "Shadow Protection";
    ui_tooltip = "Reduces the effect on dark pixels. 0.0 = apply to everything, 1.0 = leave shadows untouched.";
> = 1.5;

uniform float LightIntensity <
    ui_type = "slider";
    ui_min = -1.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Light Intensity";
    ui_tooltip = "Brightens or darkens the affected light range. Positive values lift it, negative values pull it down.";
> = 0.0;

uniform float LightSpread <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Light Spread";
    ui_tooltip = "How far the light adjustment reaches. 0.0 = only the brightest highlights, 1.0 = extends down into the shadows.";
> = 0.5;

uniform float WarmBoost <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Warm Color Boost";
    ui_tooltip = "Boosts the intensity of warm colours (reds, oranges, yellows).";
> = 0.0;

uniform float ColdBoost <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Cold Color Boost";
    ui_tooltip = "Boosts the intensity of cold colours (blues, cyans).";
> = 0.0;

uniform float ColorLimit <
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Color Limit";
    ui_tooltip = "Softly caps oversaturated colours. 0.0 = off, 1.0 = strongest limit. Lower values keep more colour intensity.";
> = 0.5;

// ============================================================================
// HELPERS
// ============================================================================

float Luma709(float3 c)
{
    return dot(c, LUMA_709);
}

float3 ApplySaturation(float3 c, float amount)
{
    float l = Luma709(c);
    return l + (c - l) * amount;
}

float3 ApplyContrast(float3 c, float amount)
{
    return (c - 0.5) * amount + 0.5;
}

float3 ApplyWhiteBalance(float3 c, float3 balance)
{
    return c * balance;
}

// Tint shadows and highlights independently using small signed offsets.
float3 SplitTone(float3 c, float3 shadowOffset, float3 highlightOffset)
{
    float l = Luma709(c);
    return c + lerp(shadowOffset, highlightOffset, smoothstep(0.0, 1.0, l));
}

// Matte / faded-film curve: lifts blacks and lowers whites.
float3 Fade(float3 c, float amount)
{
    return c * (1.0 - amount) + amount * 0.5;
}

// Brighten/darken a luminance range. Spread widens how far down it reaches.
float3 ApplyLight(float3 c, float intensity, float spread)
{
    float l = Luma709(c);
    float start = lerp(0.9, 0.0, saturate(spread));
    float mask = smoothstep(start, 1.0, l);

    c *= 1.0 + intensity * 0.50 * mask;
    return c;
}

// Boost warm (reds/yellows) and cold (blues/cyans) colours independently.
float3 ApplyColorBoost(float3 c, float warmBoost, float coldBoost)
{
    float l = Luma709(c);
    float3 chroma = c - l;
    float warmth = chroma.r - chroma.b;
    float warmMask = saturate(warmth * 2.0);
    float coldMask = saturate(-warmth * 2.0);
    chroma *= 1.0 + warmBoost * warmMask + coldBoost * coldMask;
    return l + chroma;
}

// Softly compress chroma above a threshold so colours never blow out.
float3 ApplyColorLimit(float3 c, float amount)
{
    float strength = saturate(amount);
    if (strength <= 0.0)
        return c;

    float l = Luma709(c);
    float3 chroma = c - l;
    float len = length(chroma);
    float limit = lerp(0.85, 0.35, strength);

    if (len > limit)
    {
        float x = (len - limit) / max(1.0 - limit, 1e-4);
        float newLen = limit + (1.0 - limit) * (x / (1.0 + x));
        chroma *= newLen / max(len, 1e-4);
    }

    return l + chroma;
}

// Shared pipeline for the majority of the looks.
float3 FilmTone(float3 c,
                float saturation,
                float contrast,
                float3 whiteBalance,
                float3 shadowOffset,
                float3 highlightOffset,
                float fade)
{
    c = ApplySaturation(c, saturation);
    c = ApplyWhiteBalance(c, whiteBalance);
    c = SplitTone(c, shadowOffset, highlightOffset);
    c = ApplyContrast(c, contrast);
    c = Fade(c, fade);
    return c;
}

float3 Monochrome(float3 c, float contrast, float3 tint)
{
    float l = Luma709(c);
    return ApplyContrast(float3(l, l, l) * tint, contrast);
}

float3 SepiaLook(float3 c)
{
    float l = Luma709(c);
    float3 sep = float3(l * 1.07, l * 0.92, l * 0.68);
    return ApplyContrast(sep, 1.05);
}

// ============================================================================
// LOOKS
// ============================================================================

float3 ApplyCinematicFilter(float3 c, int e)
{
    if (e == 0) // Neutral
        return c;

    if (e == 1) // 70s Amber
        return FilmTone(c, 0.88, 0.98, float3(1.14, 0.98, 0.78),
                        float3(0.030, 0.020, -0.010), float3(0.070, 0.040, -0.040), 0.080);

    if (e == 2) // 70s Film
        return FilmTone(c, 0.85, 0.95, float3(1.10, 1.00, 0.85),
                        float3(0.020, 0.020, -0.010), float3(0.050, 0.030, -0.030), 0.080);

    if (e == 3) // 70s Polaroid
        return FilmTone(c, 0.92, 0.90, float3(1.08, 1.01, 0.92),
                        float3(0.025, 0.020, 0.010), float3(0.050, 0.035, -0.010), 0.100);

    if (e == 4) // 80s Neon
        return FilmTone(c, 1.20, 1.05, float3(1.04, 0.96, 1.06),
                        float3(0.050, -0.040, 0.070), float3(-0.040, 0.040, 0.060), 0.040);

    if (e == 5) // Bleach Bypass
        return FilmTone(c, 0.35, 1.35, float3(0.98, 1.00, 1.03),
                        float3(-0.010, 0.000, 0.010), float3(0.020, 0.010, -0.010), 0.020);

    if (e == 6) // Blockbuster
        return FilmTone(c, 1.05, 1.15, float3(1.05, 1.00, 0.97),
                        float3(-0.050, -0.010, 0.060), float3(0.070, 0.020, -0.040), 0.040);

    if (e == 7) // Cold Blue
        return FilmTone(c, 0.85, 1.05, float3(0.90, 1.00, 1.12),
                        float3(-0.030, 0.000, 0.040), float3(-0.010, 0.010, 0.020), 0.030);

    if (e == 8) // Cross Process
        return FilmTone(c, 1.10, 1.15, float3(1.00, 1.00, 1.00),
                        float3(-0.030, 0.040, 0.000), float3(0.050, 0.040, -0.050), 0.020);

    if (e == 9) // Cyberpunk
        return FilmTone(c, 1.15, 1.10, float3(1.02, 0.98, 1.04),
                        float3(0.030, -0.030, 0.060), float3(-0.030, 0.030, 0.050), 0.030);

    if (e == 10) // Dreamy
        return FilmTone(c, 0.85, 0.82, float3(1.04, 1.00, 1.01),
                        float3(0.010, 0.010, 0.020), float3(0.030, 0.020, 0.010), 0.120);

    if (e == 11) // Filmcore
        return FilmTone(c, 0.85, 0.95, float3(1.04, 1.00, 0.93),
                        float3(-0.015, 0.020, 0.015), float3(0.050, 0.020, -0.030), 0.045);

    if (e == 12) // Filmcore Cool
        return FilmTone(c, 0.85, 0.97, float3(0.98, 1.00, 1.02),
                        float3(-0.020, 0.020, 0.030), float3(0.030, 0.020, -0.005), 0.050);

    if (e == 13) // Filmcore Pastel
        return FilmTone(c, 0.80, 0.88, float3(1.06, 1.00, 0.95),
                        float3(0.000, 0.020, 0.025), float3(0.045, 0.025, -0.015), 0.120);

    if (e == 14) // Filmcore Warm
        return FilmTone(c, 0.85, 0.95, float3(1.08, 1.00, 0.90),
                        float3(0.005, 0.020, 0.005), float3(0.060, 0.030, -0.025), 0.045);

    if (e == 15) // Fuji Cool
        return FilmTone(c, 1.00, 1.02, float3(0.96, 1.00, 1.06),
                        float3(-0.020, 0.010, 0.020), float3(-0.010, 0.020, 0.010), 0.030);

    if (e == 16) // Golden Hour
        return FilmTone(c, 1.10, 1.02, float3(1.12, 1.02, 0.85),
                        float3(0.010, 0.010, -0.010), float3(0.060, 0.030, -0.030), 0.020);

    if (e == 17) // Grayscale
        return Monochrome(c, 1.05, float3(1.0, 1.0, 1.0));

    if (e == 18) // Horror
        return FilmTone(c, 0.55, 1.15, float3(0.92, 1.05, 0.90),
                        float3(-0.020, 0.025, -0.010), float3(0.000, 0.030, -0.020), 0.040);

    if (e == 19) // Kodak Warm
        return FilmTone(c, 1.05, 1.05, float3(1.08, 1.00, 0.88),
                        float3(0.010, 0.010, -0.010), float3(0.040, 0.020, -0.020), 0.030);

    if (e == 20) // Lomo
        return FilmTone(c, 1.20, 1.20, float3(1.05, 1.00, 0.96),
                        float3(-0.030, 0.010, 0.040), float3(0.050, 0.030, -0.030), 0.060);

    if (e == 21) // Matrix Green
        return FilmTone(c, 0.50, 1.15, float3(0.88, 1.10, 0.88),
                        float3(-0.020, 0.030, -0.010), float3(0.010, 0.040, -0.010), 0.030);

    if (e == 22) // Muted
        return FilmTone(c, 0.65, 0.95, float3(1.00, 1.00, 1.00),
                        float3(0.000, 0.000, 0.000), float3(0.000, 0.000, 0.000), 0.040);

    if (e == 23) // Noir
        return Monochrome(c, 1.30, float3(1.0, 1.0, 1.0));

    if (e == 24) // Pastel
        return FilmTone(c, 0.90, 0.85, float3(1.03, 1.00, 1.02),
                        float3(0.010, 0.000, 0.020), float3(0.020, 0.010, 0.020), 0.100);

    if (e == 25) // Polaroid
        return FilmTone(c, 0.90, 0.88, float3(1.03, 1.02, 0.97),
                        float3(0.020, 0.020, 0.010), float3(0.040, 0.030, -0.010), 0.090);

    if (e == 26) // Romance
        return FilmTone(c, 0.95, 0.95, float3(1.06, 0.98, 1.02),
                        float3(0.020, 0.000, 0.020), float3(0.050, 0.010, 0.030), 0.060);

    if (e == 27) // Romance Rose
        return FilmTone(c, 0.95, 0.95, float3(1.08, 0.97, 1.03),
                        float3(0.025, 0.000, 0.020), float3(0.060, 0.010, 0.040), 0.060);

    if (e == 28) // Romance Soft
        return FilmTone(c, 0.88, 0.88, float3(1.05, 0.99, 1.02),
                        float3(0.015, 0.010, 0.025), float3(0.040, 0.020, 0.030), 0.110);

    if (e == 29) // Sci-Fi
        return FilmTone(c, 1.10, 1.10, float3(0.92, 1.00, 1.12),
                        float3(-0.040, 0.000, 0.060), float3(-0.020, 0.030, 0.010), 0.030);

    if (e == 30) // Sepia
        return SepiaLook(c);

    if (e == 31) // Silver
        return Monochrome(c, 1.15, float3(0.95, 1.00, 1.08));

    if (e == 32) // Teal & Orange
        return FilmTone(c, 0.95, 1.10, float3(1.06, 0.99, 0.95),
                        float3(-0.040, 0.000, 0.050), float3(0.060, 0.010, -0.050), 0.050);

    if (e == 33) // Vaporwave
        return FilmTone(c, 1.00, 0.95, float3(1.05, 0.95, 1.10),
                        float3(0.040, -0.030, 0.060), float3(-0.030, 0.020, 0.050), 0.100);

    if (e == 34) // Vintage
        return FilmTone(c, 0.75, 0.90, float3(1.06, 1.00, 0.90),
                        float3(0.020, 0.010, -0.010), float3(0.030, 0.010, -0.020), 0.080);

    if (e == 35) // Vintage Fade
        return FilmTone(c, 0.75, 0.85, float3(1.05, 1.00, 0.92),
                        float3(0.020, 0.010, 0.000), float3(0.030, 0.020, -0.015), 0.120);

    if (e == 36) // Vintage Faded Blue
        return FilmTone(c, 0.72, 0.90, float3(0.94, 1.00, 1.06),
                        float3(-0.015, 0.010, 0.035), float3(0.010, 0.020, 0.020), 0.110);

    if (e == 37) // Vintage Green
        return FilmTone(c, 0.70, 0.92, float3(0.96, 1.04, 0.90),
                        float3(-0.010, 0.025, 0.000), float3(0.020, 0.035, -0.015), 0.090);

    if (e == 38) // Warm Sunset
        return FilmTone(c, 1.08, 1.05, float3(1.14, 0.98, 0.86),
                        float3(0.010, 0.000, 0.010), float3(0.060, 0.010, -0.020), 0.040);

    if (e == 39) // Western
        return FilmTone(c, 0.55, 1.05, float3(1.08, 1.00, 0.85),
                        float3(0.020, 0.010, -0.010), float3(0.040, 0.020, -0.020), 0.050);

    return c;
}

// ============================================================================
// TECHNIQUE
// ============================================================================

float3 CinematicFiltersPass(float4 vpos : SV_Position, float2 texcoord : TEXCOORD) : SV_Target
{
    float3 original = tex2D(ReShade::BackBuffer, texcoord).rgb;
    float3 filtered = ApplyCinematicFilter(original, Effect);

    float dark = smoothstep(0.0, 0.30, Luma709(original));
    float protection = saturate(lerp(1.0 - ShadowProtection, 1.0, dark));

    float3 result = saturate(lerp(original, filtered, Strength * protection));
    result = ApplyLight(result, LightIntensity, LightSpread);
    result = ApplyColorBoost(result, WarmBoost, ColdBoost);
    result = ApplyColorLimit(result, ColorLimit);
    return saturate(result);
}

technique CinematicFilters <
    ui_label = "Cinematic Filters";
    ui_tooltip =
        "_____________ Cinematic Filters _____________\n"
        "\n"
        "        40 cinematic colour grades + sliders\n"
        "\n"
        "_____________________________________________";
>
{
    pass
    {
        VertexShader = PostProcessVS;
        PixelShader = CinematicFiltersPass;
    }
}
