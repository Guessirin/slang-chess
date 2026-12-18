import playground;
import rendering;

// Exact 3D Hexagonal Prism SDF (adapted from Inigo Quilez)
// h.x = hexagon radius, h.y = half-height (depth)
float sdHexPrism(float3 p, float2 h)
{
    const float3 k = float3(-0.8660254, 0.5, 0.57735);
    p = abs(p);
    p.xy -= 2.0 * min(dot(k.xy, p.xy), 0.0) * k.xy;
    float2 d = float2(
        length(p.xy - float2(clamp(p.x, -k.z * h.x, k.z * h.x), h.x)) * sign(p.y - h.x),
        p.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

// Rotate point around X and Y axes
float3 rotate3D(float3 p, float time)
{
    float cx = cos(time * 0.7), sx = sin(time * 0.7);
    float cy = cos(time * 1.1), sy = sin(time * 1.1);
    
    // Rotate Y
    float3 py = float3(cy * p.x + sy * p.z, p.y, -sy * p.x + cy * p.z);
    // Rotate X
    return float3(py.x, cx * py.y - sx * py.z, sx * py.y + cx * py.z);
}

// Scene distance evaluation
float mapScene(float3 p)
{
    float3 q = rotate3D(p, playground.getTime());
    // Radius = 0.75, Half-height = 0.35
    return sdHexPrism(q, float2(0.75, 0.35));
}

// Surface normal via central differences
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    return normalize(float3(
        mapScene(p + float3(eps, 0.0, 0.0)) - mapScene(p - float3(eps, 0.0, 0.0)),
        mapScene(p + float3(0.0, eps, 0.0)) - mapScene(p - float3(0.0, eps, 0.0)),
        mapScene(p + float3(0.0, 0.0, eps)) - mapScene(p - float3(0.0, 0.0, eps))
    ));
}

// Pixel rendering callback
float4 renderPixel(int2 pixelCoord)
{
    uint2 screenSize;
    outputTexture.GetDimensions(screenSize.x, screenSize.y);

    // Normalized coordinates (-1 to 1, aspect-ratio corrected)
    float2 uv = (float2(pixelCoord) - 0.5 * float2(screenSize)) / float(screenSize.y);
    uv.y = -uv.y; // Flip Y so +Y points up

    // Camera setup
    float3 ro = float3(0.0, 0.0, 2.5);
    float3 rd = normalize(float3(uv, -1.5));

    // Raymarching loop
    float t = 0.0;
    for (int i = 0; i < 64; i++)
    {
        float d = mapScene(ro + rd * t);
        if (d < 0.001 || t > 10.0) break;
        t += d;
    }

    // Background color
    float3 col = float3(0.1, 0.12, 0.16);

    // Shading if hit
    if (t < 10.0)
    {
        float3 pos = ro + rd * t;
        float3 normal = calcNormal(pos);
        float3 lightDir = normalize(float3(0.6, 0.8, 0.7));

        float diff = max(dot(normal, lightDir), 0.0);
        float3 baseColor = float3(0.2, 0.75, 0.85);
        col = baseColor * (diff + 0.2);
    }

    return float4(col, 1.0);
}

// Compute shader entry point required by Slang Playground
[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, renderPixel);
}
