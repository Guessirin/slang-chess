import playground;
import rendering;

// Signed distance to an equilateral triangle
float sdEquilateralTriangle(float2 p, float r)
{
    const float k = sqrt(3.0);
    p.x = abs(p.x) - r;
    p.y = p.y + r / k;
    if (p.x + k * p.y > 0.0)
        p = float2(p.x - k * p.y, -k * p.x - p.y) / 2.0;
    p.x -= clamp(p.x, -2.0 * r, 0.0);
    return -length(p) * sign(p.y);
}

// Per-pixel rendering function called by drawPixel
float4 render(int2 dispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);

    // Normalized coordinates centered at (0, 0) with aspect ratio correction
    float2 uv = (float2(dispatchThreadID) + 0.5) / float2(width, height);
    float2 p = (uv * 2.0 - 1.0);
    p.x *= float(width) / float(height);

    // Flip Y so +Y points up
    p.y = -p.y;

    // Evaluate triangle distance
    float d = sdEquilateralTriangle(p, 0.55);

    // Anti-aliased edge mask
    float aa = 2.0 / float(height);
    float mask = 1.0 - smoothstep(-aa, aa, d);

    // RGB gradient across the triangle
    float3 triColor = float3(uv.x, 1.0 - uv.y, 1.0 - uv.x);
    float3 bgColor = float3(0.08, 0.09, 0.12);

    float3 finalColor = lerp(bgColor, triColor, mask);
    return float4(finalColor, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, render);
}
