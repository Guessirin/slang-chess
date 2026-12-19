import playground;
import rendering;

// Built-in playground uniform for animation
[playground::TIME]
uniform float time;

// --- SDF Primitives & Smooth Operations ---

float sdSphere(float3 p, float r) {
    return length(p) - r;
}

float sdCapsule(float3 p, float3 a, float3 b, float r) {
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

float sdRoundCone(float3 p, float r1, float r2, float h) {
    float2 q = float2(length(p.xz), p.y);
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float opSmoothUnion(float d1, float d2, float k) {
    float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
    return lerp(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
    float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
    return lerp(d2, -d1, h) + k * h * (1.0 - h);
}

// --- Chess Knight & Wave Mane SDF ---

// Returns float2(distance, materialID)
// materialID: 1.0 = Knight Body, 2.0 = Wave Mane
float2 mapKnight(float3 p) {
    // 1. Pedestal Base
    float dBase = sdRoundCone(p - float3(0.0, -1.2, 0.0), 0.72, 0.58, 0.25);
    float dCollar = sdRoundCone(p - float3(0.0, -0.95, 0.0), 0.60, 0.42, 0.18);
    dBase = opSmoothUnion(dBase, dCollar, 0.06);

    // 2. Arched Neck & Chest
    float dNeck = sdCapsule(p, float3(0.05, -0.85, 0.0), float3(0.22, 0.35, 0.0), 0.34);
    float dChest = sdSphere(p - float3(-0.18, -0.45, 0.0), 0.36);
    float dBody = opSmoothUnion(dBase, opSmoothUnion(dNeck, dChest, 0.18), 0.12);

    // 3. Head & Snout
    float dHead = sdCapsule(p, float3(0.18, 0.35, 0.0), float3(-0.48, 0.08, 0.0), 0.22);
    float dSnout = sdSphere(p - float3(-0.52, 0.04, 0.0), 0.15);
    dBody = opSmoothUnion(dBody, opSmoothUnion(dHead, dSnout, 0.12), 0.10);

    // 4. Ears
    float dEarL = sdCapsule(p, float3(0.15, 0.48, 0.11), float3(0.22, 0.75, 0.14), 0.045);
    float dEarR = sdCapsule(p, float3(0.15, 0.48, -0.11), float3(0.22, 0.75, -0.14), 0.045);
    dBody = opSmoothUnion(dBody, min(dEarL, dEarR), 0.04);

    // 5. Flowing Wave Mane (along the back ridge of the neck)
    float dMane = 1e5;
    const int numWaves = 7;
    for (int i = 0; i < numWaves; i++) {
        float t = float(i) / float(numWaves - 1);
        
        // Spine anchor curve from crown down to base of neck
        float3 anchor = float3(
            lerp(0.24, 0.32, t) + sin(t * 3.14159) * 0.08,
            lerp(0.45, -0.78, t),
            0.0
        );

        // Animated wave motion trailing backward (+X) and rippling laterally (Z)
        float wavePhase = time * 3.5 - t * 4.5;
        float swayZ = sin(wavePhase) * 0.08 * (1.0 - t * 0.4);
        float swell = cos(wavePhase) * 0.03;

        float3 waveTip = anchor + float3(0.32 + swell, -0.08, swayZ);
        float radius = lerp(0.11, 0.15, sin(t * 3.14159)) + swell * 0.5;

        // Tapered wave crest capsule
        float crest = sdCapsule(p, anchor, waveTip, radius);
        
        // Carve a sharp curl/wave lip into each crest
        float curlCut = sdSphere(p - (waveTip + float3(0.05, 0.14, swayZ * 1.2)), 0.11);
        crest = opSmoothSubtraction(curlCut, crest, 0.04);

        dMane = opSmoothUnion(dMane, crest, 0.08);
    }

    // Blend mane into the neck slightly, keeping material ID separate
    float totalDist = opSmoothUnion(dBody, dMane, 0.05);
    float matID = (dMane < dBody) ? 2.0 : 1.0;

    return float2(totalDist, matID);
}

// --- Raymarching & Shading ---

float3 calcNormal(float3 p) {
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapKnight(p + e.xyy).x - mapKnight(p - e.xyy).x,
        mapKnight(p + e.yxy).x - mapKnight(p - e.yxy).x,
        mapKnight(p + e.yyx).x - mapKnight(p - e.yyx).x
    ));
}

float4 renderPixel(int2 pixelCoord) {
    uint width, height;
    outputTexture.GetDimensions(width, height);
    float2 uv = (float2(pixelCoord) - 0.5 * float2(width, height)) / float(height);
    uv.y = -uv.y; // Flip Y for screen coordinates

    // Orbiting Camera
    float camAngle = time * 0.5 + 0.6;
    float3 ro = float3(sin(camAngle) * 2.8, 0.1, cos(camAngle) * 2.8);
    float3 ta = float3(0.0, -0.25, 0.0);

    float3 cw = normalize(ta - ro);
    float3 cu = normalize(cross(cw, float3(0.0, 1.0, 0.0)));
    float3 cv = cross(cu, cw);
    float3 rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

    // Raymarch loop
    float t = 0.0;
    float matID = 0.0;
    for (int i = 0; i < 96; i++) {
        float3 pos = ro + rd * t;
        float2 res = mapKnight(pos);
        if (res.x < 0.001) {
            matID = res.y;
            break;
        }
        t += res.x;
        if (t > 10.0) break;
    }

    // Background gradient
    float3 col = lerp(float3(0.08, 0.10, 0.14), float3(0.18, 0.22, 0.28), uv.y + 0.5);

    if (matID > 0.0) {
        float3 pos = ro + rd * t;
        float3 nor = calcNormal(pos);
        float3 lightDir = normalize(float3(-0.6, 0.8, 0.5));

        // Base colors: Ivory marble body vs. Ocean-teal wave mane
        float3 baseCol = (matID > 1.5)
            ? lerp(float3(0.10, 0.45, 0.65), float3(0.45, 0.85, 0.92), saturate(nor.y * 0.5 + 0.5))
            : float3(0.88, 0.85, 0.80);

        float diff = max(dot(nor, lightDir), 0.0);
        float amb = 0.25 + 0.15 * nor.y;
        float3 halfVec = normalize(lightDir - rd);
        float spec = pow(max(dot(nor, halfVec), 0.0), 32.0);

        // Rim light to accentuate the wave crests
        float rim = pow(1.0 - max(dot(nor, -rd), 0.0), 3.0);

        col = baseCol * (diff + amb) + float3(0.4) * spec + float3(0.2, 0.4, 0.5) * rim;
    }

    return float4(pow(saturate(col), 1.0 / 2.2), 1.0);
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID) {
    drawPixel(dispatchThreadID.xy, renderPixel);
}
