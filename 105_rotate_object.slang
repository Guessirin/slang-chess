import playground;

[playground::TIME]
uniform float time;

// 2D rotation helper
float2x2 rot2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

// Signed Distance Function for a 3D box
float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Scene SDF with object rotation
float map(float3 p)
{
    float t = time * 0.001; // Convert milliseconds to seconds

    // Rotate object around Y axis, then X axis
    p.xz = mul(rot2D(t), p.xz);
    p.yz = mul(rot2D(t * 0.6), p.yz);

    // Rounded box
    return sdBox(p, float3(0.7, 0.7, 0.7)) - 0.08;
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

// Standard Slang Playground entrypoint
float4 imageMain(uint2 dispatchThreadID, int2 screenSize)
{
    // Normalized UVs (-1 to 1) with aspect ratio correction
    float2 uv = (float2(dispatchThreadID) * 2.0 - float2(screenSize)) / float(screenSize.y);
    uv.y = -uv.y; // Flip Y for standard 3D coordinates

    // Camera setup
    float3 ro = float3(0.0, 0.0, -3.0); // Ray origin
    float3 rd = normalize(float3(uv, 1.5)); // Ray direction

    // Raymarching loop
    float dTotal = 0.0;
    for (int i = 0; i < 80; i++)
    {
        float3 p = ro + rd * dTotal;
        float d = map(p);
        dTotal += d;
        if (d < 0.001 || dTotal > 20.0) break;
    }

    // Background color
    float3 col = float3(0.08, 0.09, 0.12);

    // Simple directional lighting if hit
    if (dTotal < 20.0)
    {
        float3 p = ro + rd * dTotal;
        float3 n = calcNormal(p);
        float3 lightDir = normalize(float3(1.0, 2.0, -2.0));
        float diff = max(dot(n, lightDir), 0.15);
        col = float3(0.2, 0.65, 0.95) * diff;
    }

    return float4(col, 1.0);
}
