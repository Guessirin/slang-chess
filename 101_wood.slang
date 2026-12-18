import playground;
import rendering;

// 3D hash and value noise for procedural wood distortion
float hash(float3 p)
{
    p = fract(p * 0.3183099 + 0.1);
    p *= 17.0;
    return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = fract(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0, 0, 0)), hash(i + float3(1, 0, 0)), f.x),
             lerp(hash(i + float3(0, 1, 0)), hash(i + float3(1, 1, 0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0, 0, 1)), hash(i + float3(1, 0, 1)), f.x),
             lerp(hash(i + float3(0, 1, 1)), hash(i + float3(1, 1, 1)), f.x), f.y),
        f.z);
}

// 3D Procedural Wood Grain Material
float3 woodTexture(float3 p)
{
    // Warp coordinates slightly so rings look organic rather than geometric
    float n = noise3D(p * 2.5) * 0.4 + noise3D(p * 6.0) * 0.15;
    float3 warped = p + float3(n, n * 0.5, n);

    // Distance from the Y-axis creates concentric tree rings
    float radialDist = length(warped.xz) * 14.0;
    float rings = frac(radialDist + noise3D(p * 1.5) * 1.2);
    
    // Sharpen ring transition for latewood vs earlywood bands
    float grain = smoothstep(0.15, 0.55, rings) * (1.0 - smoothstep(0.75, 0.95, rings));

    // Fine fibrous streaks along the Y-axis
    float fibers = noise3D(float3(p.x * 25.0, p.y * 2.0, p.z * 25.0)) * 0.15;

    float3 lightWood = float3(0.76, 0.52, 0.28);
    float3 darkWood  = float3(0.36, 0.19, 0.08);

    return lerp(darkWood, lightWood, saturate(grain + fibers));
}

// 3D Signed Distance Function (Rounded Cylinder / Wood Log)
float sdRoundCylinder(float3 p, float ra, float rb, float h)
{
    float2 d = float2(length(p.xz) - ra + rb, abs(p.y) - h + rb);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - rb;
}

float map(float3 p)
{
    // Rotate slowly over time if playground::TIME is active, or keep static
    float angle = 0.4;
    float c = cos(angle);
    float s = sin(angle);
    p.yz = mul(float2x2(c, -s, s, c), p.yz);
    p.xy = mul(float2x2(c, -s, s, c), p.xy);

    return sdRoundCylinder(p, 0.85, 0.08, 0.9);
}

// Central differences for surface normal
float3 calcNormal(float3 p)
{
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

float4 render(int2 pixel)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    float2 uv = (float2(pixel) - 0.5 * float2(width, height)) / float2(height);
    uv.y = -uv.y; // Flip Y for standard screen coordinates

    // Camera setup
    float3 ro = float3(0.0, 0.0, 3.0);
    float3 rd = normalize(float3(uv, -1.5));

    // Raymarching loop
    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 96; i++)
    {
        float3 p = ro + rd * t;
        float d = map(p);
        if (d < 0.001)
        {
            hit = true;
            break;
        }
        t += d;
        if (t > 10.0) break;
    }

    float3 col = float3(0.12, 0.13, 0.15); // Background color

    if (hit)
    {
        float3 p = ro + rd * t;
        float3 n = calcNormal(p);
        float3 lightDir = normalize(float3(0.6, 0.8, 0.7));

        // Sample 3D wood grain using the 3D surface hit position
        float3 albedo = woodTexture(p);

        // Basic diffuse + ambient + soft specular lighting
        float diff = max(dot(n, lightDir), 0.0);
        float amb = 0.25;
        float3 halfVec = normalize(lightDir - rd);
        float spec = pow(max(dot(n, halfVec), 0.0), 24.0) * 0.15;

        col = albedo * (diff + amb) + float3(spec);
    }

    // Gamma correction
    col = pow(col, float3(1.0 / 2.2));
    return float4(col, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void computeMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, render);
}
