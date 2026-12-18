import playground;
import rendering;

// Exact 3D Hexagonal Prism SDF (ported from Inigo Quilez)
// h.x = radius (apothem), h.y = half-height (extrusion depth along Z)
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

// Rotate around X and Y axes to show the 3D faces
float3 rotatePoint(float3 p, float angleX, float angleY)
{
    float cx = cos(angleX), sx = sin(angleX);
    float cy = cos(angleY), sy = sin(angleY);
    
    // Rotate X
    p.yz = float2(cx * p.y - sx * p.z, sx * p.y + cx * p.z);
    // Rotate Y
    p.xz = float2(cy * p.x + sy * p.z, -sy * p.x + cy * p.z);
    return p;
}

float mapScene(float3 p)
{
    // Tilt the prism so both the hexagonal cap and extruded sides are visible
    float3 q = rotatePoint(p, 0.55, 0.45);
    // Radius = 0.7, Half-depth = 0.35
    return sdHexPrism(q, float2(0.7, 0.35));
}

// Compute surface normal via central differences
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    return normalize(float3(
        mapScene(p + float3(eps, 0.0, 0.0)) - mapScene(p - float3(eps, 0.0, 0.0)),
        mapScene(p + float3(0.0, eps, 0.0)) - mapScene(p - float3(0.0, eps, 0.0)),
        mapScene(p + float3(0.0, 0.0, eps)) - mapScene(p - float3(0.0, 0.0, eps))
    ));
}

float4 render(int2 pixelCoord)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    
    // Normalized UV coordinates centered at (0, 0), corrected for aspect ratio
    float2 uv = (float2(pixelCoord) - 0.5 * float2(width, height)) / float(height);
    // Flip Y so +Y points up
    uv.y = -uv.y;

    // Camera setup
    float3 ro = float3(0.0, 0.0, 2.5);
    float3 rd = normalize(float3(uv, -1.5));

    // Raymarching loop
    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 64; i++)
    {
        float3 p = ro + rd * t;
        float d = mapScene(p);
        if (d < 0.001)
        {
            hit = true;
            break;
        }
        t += d;
        if (t > 10.0) break;
    }

    // Background color
    float3 col = float3(0.12, 0.14, 0.18);

    if (hit)
    {
        float3 p = ro + rd * t;
        float3 n = calcNormal(p);
        float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
        
        // Simple diffuse + ambient lighting
        float diff = max(dot(n, lightDir), 0.0);
        float3 baseColor = float3(0.2, 0.75, 0.65);
        col = baseColor * (0.2 + 0.8 * diff);
    }

    return float4(col, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, render);
}
