import playground;

float4 imageMain(uint2 dispatchThreadID, int2 screenSize)
{
    // Normalize pixel coordinates to [0, 1] and center the board
    float2 uv = float2(dispatchThreadID) / float2(screenSize);
    float aspect = float(screenSize.x) / float(screenSize.y);
    
    // Adjust X for aspect ratio and scale to an 8x8 grid with a margin
    float2 centered = (uv - 0.5) * float2(aspect, 1.0);
    float2 boardUV = (centered / 0.8 + 0.5) * 8.0;

    // Draw dark gray border outside the 8x8 board area
    if (boardUV.x < 0.0 || boardUV.x >= 8.0 || boardUV.y < 0.0 || boardUV.y >= 8.0)
    {
        return float4(0.15, 0.15, 0.18, 1.0);
    }

    // Determine square parity (even = light square, odd = dark square)
    int2 cell = int2(floor(boardUV));
    bool isLightSquare = ((cell.x + cell.y) % 2) == 0;

    // Classic cream and wood-green/brown square colors
    float3 lightColor = float3(0.93, 0.93, 0.82);
    float3 darkColor  = float3(0.46, 0.59, 0.34);

    float3 color = isLightSquare ? lightColor : darkColor;
    return float4(color, 1.0);
}
