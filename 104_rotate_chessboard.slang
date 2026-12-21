import playground;
import rendering;

[playground::TIME]
uniform float time;

// 2D rotation helper
float2x2 rot2D(float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2x2(c, -s, s, c);
}

// Signed Distance Function for a rounded/beveled box (the chessboard slab)
float sdBox(float3 p, float3 b)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

// Scene SDF: A rotating 8x8 chessboard slab with a wooden border
float map(float3 p)
{
    // Rotate around Y axis over time (time is in milliseconds)
    float angle = time * 0.001;
    p.xz = mul(rot2D(angle), p.xz);

    // Board dimensions: 4.5 x 0.2 x 4.5 half-extents (8x8 inner grid + 0.5 border)
    return sdBox(p, float3(4.5, 0.2, 4.5)) - 0.03;
}

// Estimate surface normal via finite differences
float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    ));
}

// Procedural chessboard material
float3 getBoardColor(float3 p, float3 n)
{
    // Transform hit point into the board's local rotating space
    float angle = time * 0.001;
    float3 localP = p;
    localP.xz = mul(rot2D(angle), localP.xz);

    // Check if we are on the top face and inside the 8x8 playing area (-4.0 to +4.0)
    bool isTop = n.y > 0.5;
    bool inGrid = abs(localP.x) < 4.0 && abs(localP.z) < 4.0;

    if (isTop && inGrid)
    {
        // Map [-4, 4] to [0, 8] square indices
        float2 cell = floor(localP.xz + 4.0);
        float checker = fmod(cell.x + cell.y, 2.0);

        float3 lightSquare = float3(0.92, 0.87, 0.78); // Ivory
        float3 darkSquare  = float3(0.18, 0.22, 0.28); // Slate
        return lerp(darkSquare, lightSquare, checker);
    }

    // Outer wooden border and underside
    return float3(0.36, 0.20, 0.10);
}

float4 render(int2 pixelCoord)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);

    // Normalized screen coordinates (-1 to 1, aspect-corrected)
    float2 uv = (float2(pixelCoord) - 0.5 * float2(width, height)) / float(height);
    uv.y = -uv.y; // Flip Y so +Y is up

    // Camera setup looking down at the chessboard
    float3 ro = float3(0.0, 6.5, -9.5);
    float3 target = float3(0.0, 0.0, 0.0);
    float3 forward = normalize(target - ro);
    float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
    float3 up = cross(forward, right);
    float3 rd = normalize(forward * 1.4 + uv.x * right + uv.y * up);

    // Raymarching loop
    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 80; i++)
    {
        float3 p = ro + rd * t;
        float d = map(p);
        if (d < 0.001)
        {
            hit = true;
            break;
        }
        t += d;
        if (t > 30.0) break;
    }

    // Background gradient
    float3 col = lerp(float3(0.10, 0.12, 0.16), float3(0.04, 0.05, 0.07), uv.y + 0.5);

    if (hit)
    {
        float3 p = ro + rd * t;
        float3 n = calcNormal(p);
        float3 albedo = getBoardColor(p, n);

        // Simple directional lighting + specular highlight
        float3 lightDir = normalize(float3(0.6, 1.0, -0.5));
        float diff = max(dot(n, lightDir), 0.0);
        float3 halfVec = normalize(lightDir - rd);
        float spec = pow(max(dot(n, halfVec), 0.0), 32.0);

        col = albedo * (0.25 + 0.75 * diff) + float3(0.25) * spec;
    }

    return float4(col, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, render);
}
