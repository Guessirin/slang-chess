import playground;
import rendering;

// Bind the playground's automatic elapsed time uniform
[playground::TIME]
uniform float iTime;

// Helper: Smooth interpolation for piece movement
float easeInOutCubic(float t)
{
    return t < 0.5 ? 4.0 * t * t * t : 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0;
}

// Helper: Convert board grid coordinates (0..7) to centered UV square coordinates
float2 squareCenter(float2 gridPos)
{
    return (gridPos + 0.5) / 8.0;
}

[shader("compute")]
[numthreads(16, 16, 1)]
[playground::CALL::SIZE_OF("outputTexture")]
void imageMain(uint2 dispatchThreadID : SV_DispatchThreadID)
{
    drawPixel(dispatchThreadID, (int2 screenSize) => {
        // 1. Aspect-corrected UV coordinates centered on the board
        float2 uv = float2(dispatchThreadID) / float2(screenSize);
        float aspect = float(screenSize.x) / float(screenSize.y);
        uv.x = (uv.x - 0.5) * aspect + 0.5;

        // Check if pixel is outside the 8x8 board area
        if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0)
        {
            return float4(0.12, 0.12, 0.14, 1.0); // Dark background border
        }

        // 2. Draw the 8x8 Chessboard
        float2 boardCoord = uv * 8.0;
        int2 squareID = int2(floor(boardCoord));
        bool isLightSquare = ((squareID.x + squareID.y) % 2) == 0;

        float3 lightTile = float3(0.91, 0.85, 0.75);
        float3 darkTile  = float3(0.45, 0.32, 0.22);
        float3 color = isLightSquare ? lightTile : darkTile;

        // 3. Define a sequence of Knight moves (grid coordinates 0..7)
        static const float2 path[5] = {
            float2(1.0, 0.0), // b1
            float2(2.0, 2.0), // c3
            float2(4.0, 3.0), // e4
            float2(3.0, 5.0), // d6
            float2(1.0, 0.0)  // Return to b1
        };

        // Calculate current move segment and smooth progress
        float moveSpeed = 1.2;
        float totalProgress = iTime * moveSpeed;
        int stepIndex = int(floor(totalProgress)) % 4;
        float stepFrac = frac(totalProgress);

        // Pause briefly at each square before moving to the next
        float moveT = easeInOutCubic(smoothstep(0.15, 0.85, stepFrac));

        float2 startSquare = path[stepIndex];
        float2 endSquare   = path[stepIndex + 1];

        // Highlight destination square subtly
        if (squareID.x == int(endSquare.x) && squareID.y == int(endSquare.y))
        {
            color = lerp(color, float3(0.3, 0.75, 0.45), 0.35);
        }

        // 4. Interpolate piece position and render the piece
        float2 currentGridPos = lerp(startSquare, endSquare, moveT);
        float2 pieceUV = squareCenter(currentGridPos);

        // Slight lift effect (scale up) while the piece is mid-move
        float lift = sin(moveT * 3.14159265) * 0.012;
        float dist = length(uv - pieceUV);
        float radius = 0.042 + lift;

        // Soft drop shadow
        float shadowDist = length(uv - (pieceUV + float2(0.008, 0.012) * (1.0 + lift * 20.0)));
        float shadow = smoothstep(radius + 0.01, radius - 0.01, shadowDist);
        color = lerp(color, float3(0.05, 0.04, 0.03), shadow * 0.45);

        // Piece body & inner ring
        float pieceMask = smoothstep(radius, radius - 0.004, dist);
        float innerRing = smoothstep(radius * 0.72, radius * 0.68, dist);
        float3 pieceColor = lerp(float3(0.15, 0.16, 0.20), float3(0.28, 0.30, 0.36), innerRing);

        color = lerp(color, pieceColor, pieceMask);

        return float4(color, 1.0);
    });
}
