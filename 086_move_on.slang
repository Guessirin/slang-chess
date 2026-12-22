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

// Signed Distance Functions (SDF)
float sdBox(float3 p, float3 b) {
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdSphere(float3 p, float s) {
    return length(p) - s;
}

// Smooth minimum for blending piece parts
float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Simple Chess Pawn / Piece SDF
float sdChessPiece(float3 p) {
    float base = sdCylinder(p - float3(0.0, 0.08, 0.0), 0.08, 0.32);
    float collar = sdCylinder(p - float3(0.0, 0.22, 0.0), 0.04, 0.24);
    float body = sdCylinder(p - float3(0.0, 0.50, 0.0), 0.28, 0.14 - p.y * 0.12);
    float head = sdSphere(p - float3(0.0, 0.85, 0.0), 0.18);
    
    float d = smin(base, collar, 0.05);
    d = smin(d, body, 0.08);
    d = smin(d, head, 0.06);
    return d;
}

// Calculate animated position on an 8x8 grid (-3.5 to +3.5)
float3 getPiecePosition(float t) {
    // Define a 4-waypoint loop (e.g., Knight/Rook tour in board coordinates)
    const float2 waypoints[4] = {
        float2(-1.5, -2.5), // c2
        float2(-0.5, -0.5), // d4
        float2( 1.5,  0.5), // f5
        float2( 0.5,  2.5)  // e7
    };

    float speed = 1.2;
    float totalSteps = 4.0;
    float scaledTime = fmod(t * speed, totalSteps);
    
    int idx0 = int(floor(scaledTime));
    int idx1 = (idx0 + 1) % 4;
    float frac = frac(scaledTime);
    
    // Smoothstep for ease-in / ease-out horizontal slide
    float smoothT = smoothstep(0.0, 1.0, frac);
    float2 xz = lerp(waypoints[idx0], waypoints[idx1], smoothT);
    
    // Parabolic arc to lift the piece while moving
    float liftHeight = 0.8;
    float y = sin(frac * 3.14159265) * liftHeight;
    
    return float3(xz.x, y, xz.y);
}

// Scene Map: returns float2(distance, materialID)
// materialID: 1.0 = Board, 2.0 = Piece, 3.0 = Board Border
float2 map(float3 p) {
    // 8x8 Playable Board (8x8 units, centered at origin)
    float dBoard = sdBox(p - float3(0.0, -0.1, 0.0), float3(4.0, 0.1, 4.0));
    
    // Wooden Frame
    float dFrame = sdBox(p - float3(0.0, -0.12, 0.0), float3(4.4, 0.1, 4.4));
    
    // Moving Piece
    float3 piecePos = getPiecePosition(time);
    float dPiece = sdChessPiece(p - piecePos);
    
    float2 res = float2(dBoard, 1.0);
    if (dFrame < res.x && dBoard > 0.0) {
        res = float2(dFrame, 3.0);
    }
    if (dPiece < res.x) {
        res = float2(dPiece, 2.0);
    }
    return res;
}

float3 calcNormal(float3 p) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

// Soft shadows
float calcShadow(float3 ro, float3 rd) {
    float res = 1.0;
    float t = 0.02;
    for (int i = 0; i < 32; i++) {
        float h = map(ro + rd * t).x;
        res = min(res, 12.0 * h / t);
        t += clamp(h, 0.02, 0.2);
        if (h < 0.001 || t > 10.0) break;
    }
    return clamp(res, 0.0, 1.0);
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
        float3 ro = float3(0.0, 6.5, -7.5);
        float3 target = float3(0.0, 0.0, 0.0);
        float3 forward = normalize(target - ro);
        float3 right = normalize(cross(float3(0.0, 1.0, 0.0), forward));
        float3 up = cross(forward, right);
        float3 rd = normalize(forward + uv.x * right + uv.y * up);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 96; i++) {
            float3 p = ro + rd * t;
            float2 res = map(p);
            if (res.x < 0.001) {
                matID = res.y;
                break;
            }
            t += res.x;
            if (t > 25.0) break;
        }

        float3 col = float3(0.12, 0.14, 0.18); // Background

        if (matID > 0.0) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p);
            float3 lightDir = normalize(float3(4.0, 8.0, -5.0));
            
            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcShadow(p + n * 0.01, lightDir);
            
            float3 albedo = float3(1.0);
            if (matID == 1.0) {
                // Checkerboard pattern (1x1 unit squares)
                float2 grid = floor(p.xz);
                float checker = fmod(abs(grid.x + grid.y), 2.0);
                albedo = (checker < 0.5) ? float3(0.85, 0.82, 0.75) : float3(0.22, 0.28, 0.35);
                
                // Highlight destination square
                float3 activePos = getPiecePosition(time);
                float2 targetGrid = floor(activePos.xz);
                if (all(grid == targetGrid)) {
                    albedo = lerp(albedo, float3(0.3, 0.8, 0.4), 0.45);
                }
            } else if (matID == 2.0) {
                // Glossy ivory piece
                albedo = float3(0.95, 0.90, 0.80);
                float3 viewDir = -rd;
                float3 halfVec = normalize(lightDir + viewDir);
                float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
                col += spec * 0.4 * shadow;
            } else if (matID == 3.0) {
                // Dark wood border
                albedo = float3(0.30, 0.18, 0.10);
            }

            col = albedo * (0.25 + 0.75 * diff * shadow);
        }

        // Gamma correction
        return float4(pow(col, 1.0 / 2.2), 1.0);
	});
}
