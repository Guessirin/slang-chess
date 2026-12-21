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

// Simple procedural hash and noise for wood grain
float hash(float2 p)
{
    return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453123);
}

float noise(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return lerp(
        lerp(hash(i + float2(0.0, 0.0)), hash(i + float2(1.0, 0.0)), u.x),
        lerp(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), u.x),
        u.y
    );
}

// Procedural wood texture
float3 sampleWood(float2 uv)
{
    float n = noise(uv * float2(3.0, 12.0)) * 2.0;
    float rings = frac((uv.y * 8.0 + n) * 2.5);
    float grain = smoothstep(0.0, 0.25, rings) * (1.0 - smoothstep(0.65, 1.0, rings));
    float fineFiber = noise(uv * float2(40.0, 180.0)) * 0.12;

    float3 lightWood = float3(0.76, 0.52, 0.30);
    float3 darkWood  = float3(0.36, 0.20, 0.09);
    return lerp(darkWood, lightWood, grain) - fineFiber;
}

// Ray-sphere intersection returning distance to entry (x) and exit (y)
float2 intersectSphere(float3 ro, float3 rd, float3 center, float radius)
{
    float3 oc = ro - center;
    float b = dot(oc, rd);
    float c = dot(oc, oc) - radius * radius;
    float h = b * b - c;
    if (h < 0.0) return float2(-1.0, -1.0);
    h = sqrt(h);
    return float2(-b - h, -b + h);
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

        // Camera setup looking at a wood plane at z = 0
        float3 ro = float3(0.0, 0.0, 2.2);
        float3 rd = normalize(float3(uv, -1.2));

        // Glass sphere sitting in front of the wood surface
        float3 sphereCenter = float3(0.0, 0.0, 0.85);
        float sphereRadius = 0.65;
        float2 hit = intersectSphere(ro, rd, sphereCenter, sphereRadius);

        float3 lightDir = normalize(float3(0.6, 0.8, 1.0));
        float3 finalColor = float3(0.0);

        if (hit.x > 0.0)
        {
            // Front surface hit & normal
            float3 posIn = ro + rd * hit.x;
            float3 normalIn = normalize(posIn - sphereCenter);

            // Refract into glass (IOR ~ 1.5 -> air-to-glass ratio = 1.0 / 1.5)
            float ior = 1.5;
            float3 rdInside = refract(rd, normalIn, 1.0 / ior);

            // Find exit point through the back of the sphere
            float2 hitBack = intersectSphere(posIn + rdInside * 0.001, rdInside, sphereCenter, sphereRadius);
            float3 posOut = posIn + rdInside * max(hitBack.y, 0.0);
            float3 normalOut = -normalize(posOut - sphereCenter);

            // Refract back out into air (glass-to-air ratio = 1.5)
            float3 rdOut = refract(rdInside, normalOut, ior);
            if (length(rdOut) < 0.001)
                rdOut = reflect(rdInside, normalOut); // Total internal reflection fallback

            // Intersect refracted ray with the wood background plane at z = 0
            float tWood = -posOut.z / rdOut.z;
            float2 woodUV = (posOut + rdOut * tWood).xy;
            float3 refractedWood = sampleWood(woodUV);

            // Glass tint, Fresnel reflection, and specular highlight
            float fresnel = pow(1.0 - max(dot(-rd, normalIn), 0.0), 4.0);
            float3 skyReflect = float3(0.85, 0.92, 1.0);
            float spec = pow(max(dot(reflect(-lightDir, normalIn), -rd), 0.0), 64.0);

            float3 glassTint = float3(0.92, 0.98, 0.96);
            finalColor = lerp(refractedWood * glassTint, skyReflect, fresnel * 0.65) + spec * 0.9;
        }
        else
        {
            // Direct hit on the wood plane at z = 0
            float tWood = -ro.z / rd.z;
            float2 woodUV = (ro + rd * tWood).xy;
            finalColor = sampleWood(woodUV);

            // Subtle soft drop shadow from the glass sphere onto the wood
            float distToCenter = length(woodUV - sphereCenter.xy);
            float shadow = smoothstep(0.35, 0.85, distToCenter);
            finalColor *= lerp(0.65, 1.0, shadow);
        }

        // Simple gamma correction
        finalColor = pow(saturate(finalColor), 1.0 / 2.2);
        return float4(finalColor, 1.0);
	});
}
