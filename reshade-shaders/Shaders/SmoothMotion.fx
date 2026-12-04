// ============================================================================
// SMOOTH MOTION SHADER (Kless, MIT License)
// ============================================================================
/**
 * SmoothMotion v1.0
 *
 * Improves perceived smoothness on 30 FPS games using two complementary
 * techniques:
 *
 *   1. Motion blur  - per-pixel motion is estimated by matching the current
 *                     frame against the previous frame (block matching). The
 *                     current frame is then smeared along the motion direction
 *                     to emulate a longer camera/object exposure, which hides
 *                     the low frame rate and reduces judder.
 *
 *   2. Frame merge  - a temporal blend of the previous frame into the current
 *                     one. This adds a persistence-of-vision effect and, in
 *                     static/low-motion areas, works like temporal accumulation
 *                     (TAA-like) to smooth out shimmering. The blend is made
 *                     motion-adaptive so moving objects do not produce heavy
 *                     ghosting.
 */

#include "ReShade.fxh"

/* ============================================================================
   UI Uniforms
============================================================================ */

uniform bool EnableMotionBlur <
	ui_label = "Enable Motion Blur";
	ui_tooltip = "Directional blur along per-pixel motion to hide low frame rate judder.";
> = true;

uniform float MotionBlurAmount <
	ui_type = "slider";
	ui_min = 0.0; ui_max = 2.0;
	ui_label = "Motion Blur Amount";
	ui_tooltip = "Strength of the motion blur. 0 = off, 1 = one frame worth of blur, 2 = two frames.";
> = 1.0;

uniform int MotionBlurSamples <
	ui_type = "slider";
	ui_min = 2; ui_max = 32;
	ui_label = "Motion Blur Samples";
	ui_tooltip = "Number of taps used to blur along the motion direction. Higher = smoother, more expensive.";
> = 16;

uniform int MotionSearchRadius <
	ui_type = "slider";
	ui_min = 4; ui_max = 64;
	ui_label = "Motion Search Radius";
	ui_tooltip = "Maximum motion (in pixels) that can be detected between two frames. Raise for fast camera pans.";
> = 16;

uniform bool EnableFrameMerge <
	ui_label = "Enable Frame Merge";
	ui_tooltip = "Blend the previous frame into the current frame to add persistence and reduce shimmer.";
> = true;

uniform float FrameMergeAmount <
	ui_type = "slider";
	ui_min = 0.0; ui_max = 1.0;
	ui_label = "Frame Merge Amount";
	ui_tooltip = "How much of the previous frame is blended in. Higher = smoother but more ghosting.";
> = 0.45;

uniform bool MotionAdaptiveMerge <
	ui_label = "Motion Adaptive Merge";
	ui_tooltip = "Reduce the frame merge in fast-moving areas to avoid ghosting/trails on moving objects.";
> = true;

uniform float MotionMergeThreshold <
	ui_type = "slider";
	ui_min = 0.5; ui_max = 32.0;
	ui_label = "Merge Motion Threshold";
	ui_tooltip = "Motion (in pixels) at which the frame merge is fully disabled. Lower = more aggressive ghost suppression.";
> = 6.0;

/* ============================================================================
   Persistent Textures & Samplers
============================================================================ */

// Original game frame, captured before any processing.
texture CurColorTex { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA8; };
sampler sCurColor { Texture = CurColorTex; };

// Previous frame's original game output.
texture PrevColorTex { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RGBA8; };
sampler sPrevColor { Texture = PrevColorTex; };

// Estimated per-pixel motion (in pixels) stored in a float texture.
texture MotionTex { Width = BUFFER_WIDTH; Height = BUFFER_HEIGHT; Format = RG16F; };
sampler sMotion { Texture = MotionTex; };

uniform float frameTime < source = "frametime"; >;
uniform int frameCount < source = "framecount"; >;

/* ============================================================================
   Helpers
============================================================================ */

float luma(float3 c)
{
	return dot(c, float3(0.299, 0.587, 0.114));
}

/* ============================================================================
   Pass 1 - Capture: store the untouched current frame
============================================================================ */

float4 PS_Capture(float4 vpos : SV_Position, float2 texcoord : TexCoord) : SV_Target
{
	return tex2D(ReShade::BackBuffer, texcoord);
}

/* ============================================================================
   Pass 2 - Motion Estimation: block match current vs previous frame
============================================================================ */

float4 PS_Motion(float4 vpos : SV_Position, float2 texcoord : TexCoord) : SV_Target
{
	const float2 px = ReShade::PixelSize;

	// Current pixel luminance against which we search the previous frame.
	const float cur = luma(tex2D(sCurColor, texcoord).rgb);

	float2 best = 0.0;
	float  bestCost = 1e8;

	// Coarse search on a 3x3 grid at the full radius.
	[unroll]
	for (int y = -1; y <= 1; ++y)
	{
		[unroll]
		for (int x = -1; x <= 1; ++x)
		{
			float2 d = float2(x, y) * MotionSearchRadius * px;
			float  p = luma(tex2D(sPrevColor, texcoord + d).rgb);
			float  cost = abs(p - cur);

			if (cost < bestCost)
			{
				bestCost = cost;
				best = d;
			}
		}
	}

	// Refine with a half-radius search around the best coarse match.
	[unroll]
	for (int y = -1; y <= 1; ++y)
	{
		[unroll]
		for (int x = -1; x <= 1; ++x)
		{
			if (x == 0 && y == 0)
				continue;

			float2 d = best + float2(x, y) * MotionSearchRadius * 0.5 * px;
			float  p = luma(tex2D(sPrevColor, texcoord + d).rgb);
			float  cost = abs(p - cur);

			if (cost < bestCost)
			{
				bestCost = cost;
				best = d;
			}
		}
	}

	// Convert back to pixel units.
	float2 motion = best * float2(BUFFER_WIDTH, BUFFER_HEIGHT);

	return float4(motion, 0.0, 1.0);
}

/* ============================================================================
   Pass 3 - Composite: motion blur + frame merge
============================================================================ */

float4 PS_Composite(float4 vpos : SV_Position, float2 texcoord : TexCoord) : SV_Target
{
	const float2 px = ReShade::PixelSize;

	float3 color = tex2D(sCurColor, texcoord).rgb;

	// Per-pixel motion, in pixels.
	float2 motion = tex2D(sMotion, texcoord).rg;
	float  motionLength = length(motion);

	// ---- Motion blur ----------------------------------------------------
	if (EnableMotionBlur && MotionBlurAmount > 0.0)
	{
		const int samples = max(2, MotionBlurSamples);
		float3 acc = 0.0;
		float  wsum = 0.0;

		[loop]
		for (int k = 0; k < samples; ++k)
		{
			// t ranges from -0.5 to 0.5 -> symmetric smearing along the motion vector.
			float  t = (float)k / max(1, samples - 1) - 0.5;
			float2 off = motion * t * MotionBlurAmount * px;

			// Gaussian-ish weight, cheaper than pow().
			float w = exp(-2.0 * t * t);

			acc += tex2D(sCurColor, texcoord + off).rgb * w;
			wsum += w;
		}

		color = acc / wsum;
	}

	// ---- Frame merge ----------------------------------------------------
	if (EnableFrameMerge && FrameMergeAmount > 0.0)
	{
		float3 prev = tex2D(sPrevColor, texcoord).rgb;

		// Clamp the previous frame to the local min/max of the current frame
		// to suppress ghosting while still smoothing static areas.
		float3 mn = color;
		float3 mx = color;

		[unroll]
		for (int y = -1; y <= 1; ++y)
		{
			[unroll]
			for (int x = -1; x <= 1; ++x)
			{
				float3 n = tex2D(sCurColor, texcoord + float2(x, y) * px).rgb;
				mn = min(mn, n);
				mx = max(mx, n);
			}
		}

		prev = clamp(prev, mn, mx);

		float adapt = MotionAdaptiveMerge ? saturate(motionLength / MotionMergeThreshold) : 0.0;
		float blend = FrameMergeAmount * (1.0 - adapt);

		color = lerp(color, prev, blend);
	}

	return float4(color, 1.0);
}

/* ============================================================================
   Pass 4 - Store Prev: copy captured frame for use next frame
============================================================================ */

float4 PS_StorePrev(float4 vpos : SV_Position, float2 texcoord : TexCoord) : SV_Target
{
	return tex2D(sCurColor, texcoord);
}

/* ============================================================================
   Technique
============================================================================ */

technique SmoothMotion <
	ui_tooltip = "                     >> SmoothMotion <<\n\n"
	             "Improves perceived smoothness on 30 FPS games by combining\n"
	             "per-pixel motion blur with a motion-adaptive frame merge.\n"
	             "Position this technique at the very top of the preset so it\n"
	             "captures the unprocessed game frame."; >
{
	pass Capture
	{
		VertexShader = PostProcessVS;
		PixelShader  = PS_Capture;
		RenderTarget = CurColorTex;
	}

	pass Motion
	{
		VertexShader = PostProcessVS;
		PixelShader  = PS_Motion;
		RenderTarget = MotionTex;
	}

	pass Composite
	{
		VertexShader = PostProcessVS;
		PixelShader  = PS_Composite;
	}

	pass StorePrev
	{
		VertexShader = PostProcessVS;
		PixelShader  = PS_StorePrev;
		RenderTarget = PrevColorTex;
	}
}
