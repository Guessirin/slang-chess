import playground;
import rendering;

// Smooth minimum for organic blending of the knight and tentacles
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

// Capsule / tapered segment SDF
float sdTaperedCapsule(float3 p, float3 a, float3 b, float ra, float rb)
{
    float3 pa = p - a;
    float3 ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    float r = lerp(ra, rb, h);
    return length(pa - ba * h) - r;
}

// Rounded box SDF
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

// Single curling octopus tentacle with suction cups along the mane
float sdTentacle(float3 p, float3 root, float3 dir, float lengthScale, float curlPhase, float time)
{
    float d = 1e5;
    float3 pos = root;
    float3 tangent = normalize(dir);
    
    // Build tentacle out of 8 articulated segments
    const int STEPS = 8;
    float segLen = 0.14 * lengthScale;
    
    for (int i = 0; i < STEPS; i++)
    {
        float t = float(i) / float(STEPS);
        float tNext = float(i + 1) / float(STEPS);
        
        // Curl downward and outward, plus gentle underwater sway
        float wave = sin(time * 2.2 + curlPhase + t * 4.5) * 0.18 * t;
        tangent.y -= 0.22 + 0.15 * t;
        tangent.x += wave;
        tangent.z += cos(time * 1.7 + curlPhase + t * 3.0) * 0.15 * t;
        tangent = normalize(tangent);
        
        float3 nextPos = pos + tangent * segLen;
        float r0 = lerp(0.085, 0.015, t) * lengthScale;
        float r1 = lerp(0.085, 0.015, tNext) * lengthScale;
        
        float seg = sdTaperedCapsule(p, pos, nextPos, r0, r1);
        d = smin(d, seg, 0.02);
        
        // Add twin rows of suction cups on the underside of each segment
        if (i < STEPS - 1)
        {
            float3 mid = 0.5 * (pos + nextPos);
            float3 cupOffset = normalize(float3(tangent.x, -abs(tangent.y) - 0.5, tangent.z)) * (r0 * 0.85);
            float cupL = length(p - (mid + cupOffset + float3(0.0, 0.0, r0 * 0.35))) - (r0 * 0.28);
            float cupR = length(p - (mid + cupOffset - float3(0.0, 0.0, r0 * 0.35))) - (r0 * 0.28);
            d = min(d, min(cupL, cupR));
        }
        
        pos = nextPos;
    }
    return d;
}

// Chess Knight + Octopus Mane SDF
// Returns float2(distance, materialID) -> 1.0 = Knight marble, 2.0 = Octopus tentacle
float2 mapScene(float3 p, float time)
{
    // Rotate slowly for inspection
    float angle = time * 0.5;
    float ca = cos(angle);
    float sa = sin(angle);
    p.xz = mul(float2x2(ca, -sa, sa, ca), p.xz);

    // 1. Pedestal Base
    float dBase1 = length(float2(length(p.xz), max(abs(p.y + 1.05) - 0.08, 0.0))) - 0.62;
    float dBase2 = length(float2(length(p.xz), max(abs(p.y + 0.90) - 0.06, 0.0))) - 0.50;
    float dKnight = smin(dBase1, dBase2, 0.04);

    // 2. Sculpted Knight Torso / Chest
    float dChest = sdTaperedCapsule(p, float3(-0.05, -0.82, 0.0), float3(0.05, -0.10, 0.0), 0.38, 0.26);
    dKnight = smin(dKnight, dChest, 0.12);

    // 3. Arched Neck & Horse Head / Snout
    float dNeck = sdTaperedCapsule(p, float3(0.02, -0.15, 0.0), float3(-0.08, 0.48, 0.0), 0.27, 0.21);
    float dSnout = sdTaperedCapsule(p, float3(-0.05, 0.45, 0.0), float3(0.45, 0.22, 0.0), 0.20, 0.11);
    float dJaw = sdTaperedCapsule(p, float3(0.02, 0.28, 0.0), float3(0.38, 0.16, 0.0), 0.14, 0.08);
    float dHead = smin(dNeck, smin(dSnout, dJaw, 0.08), 0.10);
    dKnight = smin(dKnight, dHead, 0.08);

    // 4. Ears
    float dEarL = sdTaperedCapsule(p, float3(-0.12, 0.56,  0.10), float3(-0.18, 0.80,  0.13), 0.06, 0.015);
    float dEarR = sdTaperedCapsule(p, float3(-0.12, 0.56, -0.10), float3(-0.18, 0.80, -0.13), 0.06, 0.015);
    dKnight = smin(dKnight, min(dEarL, dEarR), 0.03);

    // 5. Eyes (carved subtle sockets)
    float dEyeL = length(p - float3(0.12, 0.44,  0.16)) - 0.045;
    float dEyeR = length(p - float3(0.12, 0.44, -0.16)) - 0.045;
    dKnight = max(dKnight, -min(dEyeL, dEyeR));

    // 6. Octopus Tentacle Mane cascading down the back of the neck
    float dMane = 1e5;
    // Crown tentacles
    dMane = min(dMane, sdTentacle(p, float3(-0.16, 0.62,  0.00), float3(-0.85,  0.35,  0.00), 1.15, 0.0, time));
    dMane = min(dMane, sdTentacle(p, float3(-0.18, 0.52,  0.11), float3(-0.80,  0.20,  0.45), 1.05, 1.2, time));
    dMane = min(dMane, sdTentacle(p, float3(-0.18, 0.52, -0.11), float3(-0.80,  0.20, -0.45), 1.05, 2.4, time));
    // Mid-neck tentacles
    dMane = min(dMane, sdTentacle(p, float3(-0.22, 0.30,  0.14), float3(-0.85, -0.05,  0.55), 1.00, 3.6, time));
    dMane = min(dMane, sdTentacle(p, float3(-0.22, 0.30, -0.14), float3(-0.85, -0.05, -0.55), 1.00, 4.8, time));
    // Lower-neck tentacles
    dMane = min(dMane, sdTentacle(p, float3(-0.24, 0.05,  0.12), float3(-0.80, -0.25,  0.40), 0.90, 5.5, time));
    dMane = min(dMane, sdTentacle(p, float3(-0.24, 0.05, -0.12), float3(-0.80, -0.25, -0.40), 0.90, 0.7, time));

    // Floor plane
    float dFloor = p.y + 1.13;

    // Combine materials
    float mat = 1.0;
    float dTotal = dKnight;

    if (dMane < dTotal)
    {
        dTotal = dMane;
        mat = 2.0; // Tentacle material
    }
    if (dFloor < dTotal)
    {
        dTotal = dFloor;
        mat = 3.0; // Chessboard floor
    }

    return float2(dTotal, mat);
}

float3 calcNormal(float3 p, float time)
{
    float2 e = float2(0.0015, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy, time).x - mapScene(p - e.xyy, time).x,
        mapScene(p + e.yxy, time).x - mapScene(p - e.yxy, time).x,
        mapScene(p + e.yyx, time).x - mapScene(p - e.yyx, time).x
    ));
}

[playground::TIME]
uniform float time;

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    if (dispatchThreadID.x >= width || dispatchThreadID.y >= height)
        return;

    float2 uv = (float2(dispatchThreadID.xy) - 0.5 * float2(width, height)) / float(height);
    uv.y = -uv.y; // Flip Y for screen coordinates

    // Camera setup
    float3 ro = float3(0.0, 0.15, 2.65);
    float3 ta = float3(0.0, -0.12, 0.0);
    float3 ww = normalize(ta - ro);
    float3 uu = normalize(cross(ww, float3(0.0, 1.0, 0.0)));
    float3 vv = cross(uu, ww);
    float3 rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // Raymarching loop
    float t = 0.0;
    float mat = 0.0;
    for (int i = 0; i < 110; i++)
    {
        float3 p = ro + rd * t;
        float2 res = mapScene(p, time);
        if (res.x < 0.001)
        {
            mat = res.y;
            break;
        }
        t += res.x;
        if (t > 12.0)
            break;
    }

    // Deep-sea gradient background
    float3 col = lerp(float3(0.04, 0.09, 0.14), float3(0.12, 0.24, 0.32), uv.y + 0.5);

    if (mat > 0.5)
    {
        float3 p = ro + rd * t;
        float3 n = calcNormal(p, time);
        float3 lightDir = normalize(float3(0.6, 0.85, 0.7));
        float3 viewDir = -rd;
        float3 halfVec = normalize(lightDir + viewDir);

        float diff = max(dot(n, lightDir), 0.0);
        float spec = pow(max(dot(n, halfVec), 0.0), 32.0);
        float rim = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

        float3 baseColor = float3(0.8, 0.8, 0.8);
        if (mat < 1.5)
        {
            // Knight: Polished ivory / marble
            baseColor = float3(0.88, 0.85, 0.78);
        }
        else if (mat < 2.5)
        {
            // Octopus Mane: Coral-violet bioluminescent skin
            float grad = clamp((p.y + 0.5) * 0.8, 0.0, 1.0);
            baseColor = lerp(float3(0.55, 0.14, 0.36), float3(0.92, 0.36, 0.42), grad);
            spec *= 1.4; // Wet sheen
        }
        else
        {
            // Checkered board floor
            float2 grid = floor(p.xz * 1.4);
            float checker = fmod(abs(grid.x + grid.y), 2.0);
            baseColor = lerp(float3(0.12, 0.15, 0.18), float3(0.45, 0.50, 0.54), checker);
            spec *= 0.3;
        }

        float3 ambient = float3(0.14, 0.18, 0.24);
        col = baseColor * (ambient + diff * 0.85) + float3(0.9, 0.95, 1.0) * spec * 0.45 + float3(0.2, 0.5, 0.6) * rim * 0.35;

        // Distance fog
        col = lerp(col, float3(0.04, 0.09, 0.14), smoothstep(4.0, 11.0, t));
    }

    drawPixel(dispatchThreadID.xy, float4(pow(max(col, 0.0), 1.0 / 2.2), 1.0));
}
