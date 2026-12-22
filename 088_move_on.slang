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

// --- SDF Primitives & Operations ---
float sdBox(float3 p, float3 b) {
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
}

float sdSphere(float3 p, float s) {
    return length(p) - s;
}

float sdCappedCone(float3 p, float h, float r1, float r2) {
    float2 q = float2(length(p.xz), p.y);
    float2 k1 = float2(r2, h);
    float2 k2 = float2(r2 - r1, 2.0 * h);
    float2 ca = float2(q.x - min(q.x, (q.y < 0.0) ? r1 : r2), abs(q.y) - h);
    float2 cb = q - k1 + k2 * clamp(dot(k1 - q, k2) / dot(k2, k2), 0.0, 1.0);
    float s = (cb.x < 0.0 && ca.y < 0.0) ? -1.0 : 1.0;
    return s * sqrt(min(dot(ca, ca), dot(cb, cb)));
}

float sdTorus(float3 p, float2 t) {
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// --- 3D Chess Pawn SDF ---
float sdPawn(float3 p) {
    // Base pedestal
    float base1 = sdCappedCone(p - float3(0.0, 0.06, 0.0), 0.06, 0.34, 0.30);
    float base2 = sdTorus(p - float3(0.0, 0.14, 0.0), float2(0.25, 0.05));
    
    // Tapered body
    float body = sdCappedCone(p - float3(0.0, 0.44, 0.0), 0.28, 0.23, 0.11);
    
    // Collar ring
    float collar = sdTorus(p - float3(0.0, 0.72, 0.0), float2(0.14, 0.035));
    
    // Spherical head
    float head = sdSphere(p - float3(0.0, 0.90, 0.0), 0.17);
    
    float d = smin(base1, base2, 0.02);
    d = smin(d, body, 0.03);
    d = smin(d, collar, 0.015);
    d = smin(d, head, 0.02);
    return d;
}

// --- Animated Pawn Position (e2 -> e4 -> e5 -> e6 cycle) ---
float3 getPawnPosition(float time) {
    // Define 4 sequential square coordinates on an 8x8 board (centered at 0,0)
    // Square size = 1.0, grid centers at -3.5, -2.5, -1.5, -0.5, 0.5, 1.5, 2.5, 3.5
    float2 waypoints[4] = {
        float2(0.5, -2.5), // e2 (initial two-square advance start)
        float2(0.5, -0.5), // e4
        float2(0.5,  0.5), // e5
        float2(0.5,  1.5)  // e6
    };

    float stepDuration = 1.4;
    float totalCycle = stepDuration * 4.0;
    float t = fmod(time, totalCycle);
    
    int idx = int(floor(t / stepDuration));
    float localT = frac(t / stepDuration);

    // Pause briefly on the square, then smoothly hop to the next square
    float movePhase = smoothstep(0.2, 0.85, localT);
    
    float2 startPos = waypoints[idx];
    float2 endPos = waypoints[(idx + 1) % 4];
    float2 xz = lerp(startPos, endPos, movePhase);

    // Parabolic hop arc during movement
    float hopHeight = sin(movePhase * 3.14159265) * 0.45;

    return float3(xz.x, hopHeight, xz.y);
}

// --- Scene Mapping (Returns float2(distance, materialID)) ---
// Material IDs: 1.0 = Board Tiles, 2.0 = Board Frame, 3.0 = Pawn
float2 mapScene(float3 p, float time) {
    // 8x8 Chessboard top surface at y = 0.0
    float board = sdBox(p - float3(0.0, -0.15, 0.0), float3(4.0, 0.15, 4.0));
    float frame = sdBox(p - float3(0.0, -0.18, 0.0), float3(4.35, 0.16, 4.35));
    
    float2 res = float2(board, 1.0);
    if (frame < res.x) {
        res = float2(frame, 2.0);
    }

    // Animated Pawn
    float3 pawnPos = getPawnPosition(time);
    float pawn = sdPawn(p - pawnPos);
    if (pawn < res.x) {
        res = float2(pawn, 3.0);
    }

    return res;
}

float3 calcNormal(float3 p, float time) {
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
    ));
}

float calcSoftShadow(float3 ro, float3 rd, float mint, float maxt, float k, float time) {
    float res = 1.0;
    float t = mint;
    for (int i = 0; i < 48; i++) {
        float h = mapScene(ro + rd * t, time).x;
        res = min(res, k * h / t);
        t += clamp(h, 0.02, 0.25);
        if (res < 0.005 || t > maxt) break;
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

        // Camera setup looking at the center of the board
        float3 ro = float3(4.8, 4.6, -5.8);
        float3 ta = float3(0.0, 0.2, -0.3);
        
        float3 cw = normalize(ta - ro);
        float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
        float3 cv = cross(cu, cw);
        float3 rd = normalize(uv.x * cu + uv.y * cv + 1.6 * cw);

        // Raymarching loop
        float t = 0.0;
        float matID = 0.0;
        for (int i = 0; i < 100; i++) {
            float2 hit = mapScene(ro + rd * t, time);
            if (hit.x < 0.001) {
                matID = hit.y;
                break;
            }
            t += hit.x;
            if (t > 25.0) break;
        }

        // Background sky gradient
        float3 col = lerp(float3(0.12, 0.14, 0.18), float3(0.05, 0.06, 0.09), clamp(uv.y + 0.5, 0.0, 1.0));

        if (matID > 0.0) {
            float3 p = ro + rd * t;
            float3 n = calcNormal(p, time);
            float3 lightDir = normalize(float3(3.5, 6.5, -2.5));

            // Base albedo per material
            float3 albedo = float3(0.5);
            if (matID == 1.0) {
                // 8x8 Checkerboard pattern
                float2 cell = floor(p.xz + 4.0);
                float checker = fmod(cell.x + cell.y, 2.0);
                albedo = (checker < 0.5) ? float3(0.15, 0.17, 0.20) : float3(0.88, 0.85, 0.78);
                
                // Highlight destination target square subtly
                float3 targetPos = getPawnPosition(time);
                float2 distToPawn = abs(p.xz - targetPos.xz);
                if (max(distToPawn.x, distToPawn.y) < 0.45 && targetPos.y > 0.05) {
                    albedo = lerp(albedo, float3(0.25, 0.75, 0.45), 0.35);
                }
            } else if (matID == 2.0) {
                // Dark walnut wooden border
                albedo = float3(0.24, 0.13, 0.07);
            } else if (matID == 3.0) {
                // Ivory white pawn
                albedo = float3(0.95, 0.92, 0.84);
            }

            // Lighting & Shadows
            float diff = max(dot(n, lightDir), 0.0);
            float shadow = calcSoftShadow(p + n * 0.005, lightDir, 0.02, 10.0, 16.0, time);
            float3 halfVec = normalize(lightDir - rd);
            float spec = pow(max(dot(n, halfVec), 0.0), 32.0) * (matID == 3.0 ? 0.5 : 0.15);
            float ambient = 0.22;

            col = albedo * (ambient + diff * shadow * 0.95) + float3(1.0, 0.96, 0.9) * spec * shadow;
        }

        // Gamma correction
        col = pow(clamp(col, 0.0, 1.0), 1.0 / 2.2);
        return float4(col, 1.0);
	});
}
