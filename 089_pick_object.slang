// A simple shader ported from https://www.shadertoy.com/view/XdlSDs.
// Author: dynamite
// License: CC BY-NC-SA 3.0 https://creativecommons.org/licenses/by-nc-sa/3.0/deed.en

import playground;
import rendering;

[playground::TIME]
uniform float time;

[playground::FRAME_ID]
uniform float frame;

typealias vec2 = float2;
typealias vec3 = float3;
typealias vec4 = float4;

[playground::MOUSE_POSITION]
uniform float4 mousePos;

struct HitResult {
    float dist;
    int objectId; // 0 = background, 1 = sphere, 2 = box
};

// Signed Distance Functions (SDFs)
float sdSphere(float3 p, float r) {
    return length(p) - r;
}

float sdBox(float3 p, float3 b) {
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Scene evaluation returning distance and object ID
HitResult mapScene(float3 p) {
    float dSphere = sdSphere(p - float3(-1.3, 0.0, 0.0), 0.9);
    float dBox    = sdBox(p - float3(1.3, 0.0, 0.0), float3(0.8));

    if (dSphere < dBox) {
        return { dSphere, 1 };
    }
    return { dBox, 2 };
}

// Raymarching helper
HitResult raymarch(float3 ro, float3 rd) {
    float t = 0.0;
    for (int i = 0; i < 64; i++) {
        HitResult hit = mapScene(ro + rd * t);
        if (hit.dist < 0.001) {
            return { t, hit.objectId };
        }
        t += hit.dist;
        if (t > 20.0) break;
    }
    return { -1.0, 0 };
}

// Convert pixel coordinates to a camera ray
float3 getCameraRay(float2 pixel, float2 screenSize) {
    float2 uv = (pixel / screenSize) * 2.0 - 1.0;
    uv.x *= screenSize.x / screenSize.y;
    // Flip Y if mouse coordinates are top-down while UV is bottom-up
    return normalize(float3(uv.x, -uv.y, 1.5));
}

// Estimate surface normal for basic lighting
float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).dist - mapScene(p - e.xyy).dist,
        mapScene(p + e.yxy).dist - mapScene(p - e.yxy).dist,
        mapScene(p + e.yyx).dist - mapScene(p - e.yyx).dist
    ));
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID: SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
		vec2 p = (dispatchThreadID.xy * 2.0f - screenSize.xy) / (float)screenSize.y;
		//float tau = float.getPi() * 2.0;
		//float a = atan2(p.x,p.y);
		//float r = length(p)*0.75;
		//vec2 uv = vec2(a / tau, r);
		//float t = frame / 60.f;
        vec2 uv = p;

        float3 ro = float3(0.0, 0.0, -4.5);
        float2 size = float2(screenSize);

        // 1. Determine which object is currently picked using the last click position
        int pickedId = 0;
        float2 clickPixel = abs(mousePos.zw);
        if (clickPixel.x > 0.0 || clickPixel.y > 0.0) {
            float3 pickRd = getCameraRay(clickPixel, size);
            pickedId = raymarch(ro, pickRd).objectId;
        }

        // 2. Render the current pixel
        float3 rd = getCameraRay(float2(dispatchThreadID), size);
        HitResult hit = raymarch(ro, rd);

        if (hit.objectId == 0) {
            return float4(0.12, 0.14, 0.18, 1.0); // Background
        }

        // Base object colors
        float3 baseColor = (hit.objectId == 1) ? float3(0.2, 0.6, 1.0) : float3(1.0, 0.35, 0.35);

        // Highlight in gold/yellow if this object's ID matches the picked ID
        if (hit.objectId == pickedId) {
            baseColor = float3(1.0, 0.85, 0.1);
        }

        // Simple diffuse lighting
        float3 pp = ro + rd * hit.dist;
        float3 n = calcNormal(pp);
        float3 lightDir = normalize(float3(0.6, 0.8, -0.7));
        float diff = max(dot(n, lightDir), 0.15);

        return float4(baseColor * diff, 1.0);
	});
}
