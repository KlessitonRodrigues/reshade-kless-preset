// ============================================================================
// RAYTRACED LIGHT
// ============================================================================
// Screen-space approximation of ray-traced lighting:
// - Reconstructs surface normals from the depth buffer and applies soft,
//   wrapped direct light.
// - Marches screen-space rays toward the light to gather bounced light from
//   bright surfaces (with depth occlusion).
// - Adds a smooth light gradient along depth silhouettes (edge glow).
//
// Needs the ReShade depth buffer enabled for surface normals and edge glow.
// The ray-traced bounce still works without depth.

#include "ReShade.fxh"

static const float3 LUMA_709 = float3(0.2126, 0.7152, 0.0722);
#define EDGE_DIRECTIONS 8
#define EDGE_SCAN_STEPS 4

// ============================================================================
// PARAMETERS
// ============================================================================

uniform float2 LightDirection <
    ui_category = "Light";
    ui_type = "drag";
    ui_min = -1.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Light Direction";
    ui_tooltip = "Screen-space direction the light comes from.\nX = right, Y = up. (-0.6, 0.8) = upper left.";
> = float2(-0.6, 0.8);

uniform float3 LightColor <
    ui_category = "Light";
    ui_type = "color";
    ui_label = "Light Color";
    ui_tooltip = "Color tint of the simulated light.";
> = float3(1.0, 0.95, 0.85);

uniform float LightIntensity <
    ui_category = "Light";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 2.0;
    ui_step = 0.01;
    ui_label = "Light Intensity";
    ui_tooltip = "Strength of the direct light on surfaces.";
> = 0.5;

uniform float LightWrap <
    ui_category = "Light";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Light Wrap";
    ui_tooltip = "Softens the terminator so light wraps smoothly around curved surfaces.";
> = 0.5;

uniform float SurfaceRelief <
    ui_category = "Surface";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 3.0;
    ui_step = 0.01;
    ui_label = "Surface Relief";
    ui_tooltip = "How strongly depth details shape the surface normal. 0 = flat surfaces.";
> = 1.0;

uniform float RayStrength <
    ui_category = "Ray Traced Light";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 2.0;
    ui_step = 0.01;
    ui_label = "Ray Strength";
    ui_tooltip = "Intensity of light gathered from bright areas by screen-space rays.";
> = 0.4;

uniform int RaySteps <
    ui_category = "Ray Traced Light";
    ui_type = "slider";
    ui_min = 0; ui_max = 24;
    ui_step = 1;
    ui_label = "Ray Steps";
    ui_tooltip = "Number of screen-space ray samples. 0 disables ray-traced bounce light.";
> = 10;

uniform float RayLength <
    ui_category = "Ray Traced Light";
    ui_type = "slider";
    ui_min = 0.01; ui_max = 0.5;
    ui_step = 0.005;
    ui_label = "Ray Length";
    ui_tooltip = "Maximum ray length as a fraction of screen height.";
> = 0.12;

uniform float RayThreshold <
    ui_category = "Ray Traced Light";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Light Threshold";
    ui_tooltip = "Only pixels brighter than this emit light along the rays.";
> = 0.55;

uniform float RayThickness <
    ui_category = "Ray Traced Light";
    ui_type = "slider";
    ui_min = 0.01; ui_max = 0.5;
    ui_step = 0.01;
    ui_label = "Occlusion Thickness";
    ui_tooltip = "Relative depth difference treated as an occluder. Higher values let rays pass over small depth changes.";
> = 0.08;

uniform float EdgeStrength <
    ui_category = "Edge Gradient";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 2.0;
    ui_step = 0.01;
    ui_label = "Edge Strength";
    ui_tooltip = "Strength of the smooth light gradient along object edges. 0 disables it.";
> = 0.7;

uniform float EdgeWidth <
    ui_category = "Edge Gradient";
    ui_type = "slider";
    ui_min = 1.0; ui_max = 32.0;
    ui_step = 1.0;
    ui_label = "Edge Width";
    ui_tooltip = "How far the edge light gradient reaches inward from the edge, in pixels.";
> = 12.0;

uniform float EdgeSoftness <
    ui_category = "Edge Gradient";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Edge Softness";
    ui_tooltip = "Softness of the gradient falloff. Higher values create a wider, smoother glow.";
> = 0.6;

uniform float EdgeDirectionality <
    ui_category = "Edge Gradient";
    ui_type = "slider";
    ui_min = 0.0; ui_max = 1.0;
    ui_step = 0.01;
    ui_label = "Edge Directionality";
    ui_tooltip = "How strongly edge light favors edges facing the light direction.";
> = 0.85;

uniform float EdgeThreshold <
    ui_category = "Edge Gradient";
    ui_type = "slider";
    ui_min = 0.01; ui_max = 0.5;
    ui_step = 0.01;
    ui_label = "Edge Threshold";
    ui_tooltip = "Relative depth jump needed to count as an object edge. Higher values ignore softer depth changes.";
> = 0.06;

// ============================================================================
// HELPERS
// ============================================================================

float DepthAt(float2 uv)
{
    return ReShade::GetLinearizedDepth(saturate(uv));
}

// Direction toward the light in uv space (X right, Y down).
float2 GetLightDirUV()
{
    float2 dir = float2(LightDirection.x, -LightDirection.y);
    float len = length(dir);
    if (len < 1e-4)
        return float2(-0.6, -0.8);
    return dir / len;
}

// Direction toward the light in surface-normal space (X right, Y up, Z toward camera).
float3 GetLightVector()
{
    float2 dir = float2(LightDirection.x, LightDirection.y);
    float len = length(dir);
    if (len < 1e-4)
        dir = float2(-0.6, 0.8);
    else
        dir /= len;
    return normalize(float3(dir, 0.65));
}

float WrappedDiffuse(float3 normal, float3 lightVec, float wrap)
{
    float ndl = dot(normal, lightVec);
    return saturate((ndl + wrap) / (1.0 + wrap));
}

// Direct lighting on a depth-reconstructed surface normal.
// Returns how much brighter/darker than a flat surface this pixel should be.
float ComputeSurfaceLight(float2 uv, float centerDepth)
{
    float2 px = ReShade::PixelSize * 2.0;

    float dL = DepthAt(uv - float2(px.x, 0.0));
    float dR = DepthAt(uv + float2(px.x, 0.0));
    float dU = DepthAt(uv - float2(0.0, px.y));
    float dD = DepthAt(uv + float2(0.0, px.y));

    float invDepth = 1.0 / max(centerDepth, 0.001);

    // Relative depth slope. Normal = (dD/dx, dD/dy, 1) with Y up.
    float2 slope = float2(dR - dL, -(dD - dU)) * invDepth;

    // Fade out normals across silhouettes to avoid edge artifacts.
    float jump = max(abs(dR - dL), abs(dD - dU)) * invDepth;
    float valid = 1.0 - smoothstep(0.15, 0.4, jump);

    float scale = SurfaceRelief * ReShade::ScreenSize.y * 0.1875;
    float2 grad = clamp(slope * scale, -4.0, 4.0);
    float3 normal = normalize(float3(grad, 1.0));

    float3 lightVec = GetLightVector();
    float lit = WrappedDiffuse(normal, lightVec, LightWrap);
    float flatLit = WrappedDiffuse(float3(0.0, 0.0, 1.0), lightVec, LightWrap);

    return (lit - flatLit) * valid;
}

// Screen-space ray march toward the light, gathering light from bright pixels.
float3 GatherRayLight(float2 uv, float centerDepth)
{
    float2 rayDir = GetLightDirUV();

    // Convert screen-height based length into uv space.
    float2 rayStep = rayDir * float2(ReShade::AspectRatio, 1.0) * (RayLength / float(RaySteps));
    float2 sampleUV = uv;
    float3 sum = 0.0;

    for (int i = 1; i <= RaySteps; i++)
    {
        sampleUV += rayStep;
        if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0)
            break;

        float t = (float(i) - 0.5) / float(RaySteps);
        float weight = (1.0 - t);
        weight *= weight;

        float sampleDepth = DepthAt(sampleUV);
        float relativeCloser = (centerDepth - sampleDepth) / max(centerDepth, 0.001);
        if (relativeCloser > RayThickness)
            break;

        float3 sampleColor = tex2Dlod(ReShade::BackBuffer, float4(sampleUV, 0.0, 0.0)).rgb;
        float luma = dot(sampleColor, LUMA_709);
        float emit = smoothstep(RayThreshold, RayThreshold + 0.25, luma);

        sum += sampleColor * emit * weight;
    }

    // Normalize by the total weight of all steps so occluded rays stay dark.
    float n = float(RaySteps);
    float norm = max((4.0 * n * n - 1.0) / (12.0 * n), 1e-4);
    return sum / norm;
}

// Smooth light gradient falling inward from depth silhouettes.
float ComputeEdgeGradient(float2 uv, float centerDepth)
{
    if (centerDepth > 0.999)
        return 0.0;

    float2 px = ReShade::PixelSize;
    float2 lightDir = GetLightDirUV();
    float falloffExp = lerp(2.5, 0.5, saturate(EdgeSoftness));
    float threshold = EdgeThreshold;
    float accumulated = 0.0;

    for (int a = 0; a < EDGE_DIRECTIONS; a++)
    {
        float angle = float(a) * (6.28318530718 / float(EDGE_DIRECTIONS));
        float2 dir = float2(cos(angle), sin(angle));

        float prevDelta = 0.0;
        for (int s = 1; s <= EDGE_SCAN_STEPS; s++)
        {
            float t = float(s) / float(EDGE_SCAN_STEPS);
            float2 sampleUV = uv + dir * px * (EdgeWidth * t);
            float sampleDepth = DepthAt(sampleUV);
            float delta = (sampleDepth - centerDepth) / max(centerDepth, 0.001);

            if (delta > threshold)
            {
                // Interpolate where the edge falls between the previous and current sample.
                float frac = saturate((threshold - prevDelta) / max(delta - prevDelta, 1e-5));
                float edgeT = (float(s - 1) + frac) / float(EDGE_SCAN_STEPS);
                float falloff = pow(saturate(1.0 - edgeT), falloffExp);

                float facing = saturate(dot(dir, lightDir));
                float directionWeight = lerp(1.0, 0.15 + 0.85 * facing, saturate(EdgeDirectionality));

                accumulated += falloff * directionWeight;
                break;
            }

            prevDelta = delta;
        }
    }

    return accumulated / float(EDGE_DIRECTIONS);
}

// ============================================================================
// PASS
// ============================================================================

float3 RaytracedLightPass(float4 vpos : SV_Position, float2 texcoord : TexCoord) : SV_Target
{
    float3 color = tex2D(ReShade::BackBuffer, texcoord).rgb;
    float depth = DepthAt(texcoord);

    if (LightIntensity > 0.0 && SurfaceRelief > 0.0)
    {
        float surfaceLight = ComputeSurfaceLight(texcoord, depth);
        float3 surfaceFactor = 1.0 + LightColor * LightIntensity * surfaceLight;
        color *= max(surfaceFactor, 0.0);
    }

    if (RayStrength > 0.0 && RaySteps > 0)
    {
        float3 rayLight = GatherRayLight(texcoord, depth);
        color += rayLight * LightColor * RayStrength;
    }

    if (EdgeStrength > 0.0)
    {
        float edge = ComputeEdgeGradient(texcoord, depth);
        color += LightColor * edge * EdgeStrength * (0.25 + color);
    }

    return color;
}

technique RaytracedLight
{
    pass
    {
        VertexShader = PostProcessVS;
        PixelShader = RaytracedLightPass;
    }
}
