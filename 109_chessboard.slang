import playground;
import rendering;

float4 renderChessboard(int2 pixelCoord)
{
    uint2 texSize;
    outputTexture.GetDimensions(texSize.x, texSize.y);

    // Normalize coordinates to [0, 1] and fix aspect ratio
    float2 uv = float2(pixelCoord) / float2(texSize);
    float aspect = float(texSize.x) / float(texSize.y);
    uv.x = (uv.x - 0.5) * aspect + 0.5;

    // Define board bounds (centered 8x8 grid)
    if (uv.x < 0.1 || uv.x > 0.9 || uv.y < 0.1 || uv.y > 0.9)
    {
        return float4(0.12, 0.12, 0.14, 1.0); // Outer background
    }

    // Map board area [0.1, 0.9] to [0.0, 8.0]
    float2 boardUV = (uv - 0.1) / 0.8 * 8.0;
    int2 cell = int2(floor(boardUV));

    // Alternate light and dark squares
    bool isLight = ((cell.x + cell.y) % 2) == 0;

    float3 lightSquare = float3(0.92, 0.88, 0.80);
    float3 darkSquare  = float3(0.32, 0.45, 0.34);

    return float4(isLight ? lightSquare : darkSquare, 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
[playground::CALL::ONCE]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID.xy, renderChessboard);
}
