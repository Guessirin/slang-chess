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

// 3D Hash & Value Noise for wood distortion and fine fiber grain
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0,0,0)), hash(i + float3(1,0,0)), f.x),
             lerp(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x),
             lerp(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y),
        f.z);
}

// 3D Procedural Wood Shader
float3 evalWoodColor(float3 p)
{
    // Stretch coordinates along the Y axis so grain runs vertically
    //float3 q = p * float3(3.5, 0.45, 3.5);
    
    // Warp space with low-frequency 3D noise for organic ring wobble
    //float warp = noise3D(q * 1.5) * 1.4 + noise3D(q * 3.5) * 0.4;
    
    // Radial distance from the log's central axis creates concentric growth rings
    //float radialDist = length(p.xz * float2(1.0, 1.15)) * 12.0 + warp * 4.5;
    
    // Sharpen the transition between earlywood (light) and latewood (dark)
    //float ringWave = sin(radialDist);
    //float ringMask = smoothstep(-0.3, 0.75, ringWave);
    
    // Add high-frequency stretched noise for fine wood fibers
    float fineGrain = noise3D(float3(p.x * 45.0, p.y * 4.0, p.z * 45.0));
    
    // Blend base oak/walnut tones
    //float3 lightWood = float3(0.76, 0.52, 0.28);
    //float3 darkWood  = float3(0.32, 0.16, 0.06);
    float3 col = float3(0.32, 0.76, 0.52);
    
    //float3 col = lerp(colorWood, colorWood, ringMask);
    col *= (0.88 + 0.24 * fineGrain);
    
    return col;
}

// Rotate point around X and Y axes
float3 rotateObj(float3 p, float t)
{
    float cy = cos(t * 0.7), sy = sin(t * 0.7);
    p.xz = float2(cy * p.x - sy * p.z, sy * p.x + cy * p.z);
    
    float cx = cos(0.45), sx = sin(0.45);
    p.yz = float2(cx * p.y - sx * p.z, sx * p.y + cx * p.z);
    return p;
}

// 3D Signed Distance Function: Rounded Cylinder
float sdRoundedCylinder(float3 p, float ra, float rb, float h)
{
    float2 d = float2(length(p.xz) - ra + rb, abs(p.y) - h + rb);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - rb;
}

float mapScene(float3 p)
{
    float3 q = rotateObj(p, time);
    return sdRoundedCylinder(q, 0.85, 0.08, 0.95);
}

// Tetrahedral SDF normal approximation
float3 calcNormal(float3 p)
{
    const float2 e = float2(1.0, -1.0) * 0.001;
    return normalize(
        e.xyy * mapScene(p + e.xyy) +
        e.yyx * mapScene(p + e.yyx) +
        e.yxy * mapScene(p + e.yxy) +
        e.xxx * mapScene(p + e.xxx)
    );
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

        // Camera setup
        float3 ro = float3(0.0, 0.0, 3.2);
        float3 rd = normalize(float3(uv.x, -uv.y, -1.5));
        
        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 96; i++)
        {
            float3 pos = ro + rd * t;
            float d = mapScene(pos);
            if (d < 0.001)
            {
                hit = true;
                break;
            }
            t += d;
            if (t > 10.0) break;
        }
        
        // Background gradient
        float3 color = lerp(float3(0.10, 0.11, 0.13), float3(0.18, 0.20, 0.24), 1.0 - uv.y);
        
        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 normal = calcNormal(pos);
            
            // Evaluate procedural wood in the object's local coordinate space
            float3 localPos = rotateObj(pos, time);
            float3 albedo = evalWoodColor(localPos);
            
            // Lighting (Key directional + soft fill + subtle specular sheen)
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
            float diff = max(dot(normal, lightDir), 0.0);
            float ambient = 0.22;
            
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(normal, halfVec), 0.0), 24.0) * 0.15;
            
            color = albedo * (diff + ambient) + float3(spec);
        }
        
        // Gamma correction
        color = pow(max(color, 0.0), float3(1.0 / 2.2));
        return float4(color, 1.0);
	});
}
