import playground;
import rendering;

// Initialize a screen-sized output texture
[playground::BLACK_SCREEN(1.0, 1.0)]
RWTexture2D<float4> outputTexture;

// Uniforms automatically provided by Slang Playground
[playground::TIME]
uniform float time;

[playground::MOUSE_POSITION]
uniform float4 mouse;

struct HitInfo
{
    float dist;
    int materialID; // 1 = Board Squares, 2 = Outer Frame
};

// Standard 3D Rounded Box SDF
float sdRoundBox(float3 p, float3 b, float r)
{
    float3 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}

// Scene SDF combining the playing surface and a beveled border frame
HitInfo mapScene(float3 p)
{
    // 1. Inner 8x8 playing surface (radius 4.0 in X and Z -> 8x8 units)
    float dPlayArea = sdRoundBox(p - float3(0.0, -0.15, 0.0), float3(4.0, 0.15, 4.0), 0.02);

    // 2. Outer wooden frame slightly lower than the top of the squares
    float dFrame = sdRoundBox(p - float3(0.0, -0.18, 0.0), float3(4.45, 0.17, 4.45), 0.06);

    HitInfo res;
    if (dPlayArea < dFrame)
    {
        res.dist = dPlayArea;
        res.materialID = 1;
    }
    else
    {
        res.dist = dFrame;
        res.materialID = 2;
    }
    return res;
}

// Central-difference normal estimation
float3 calcNormal(float3 p)
{
    const float eps = 0.001;
    float2 e = float2(1.0, -1.0) * 0.5773 * eps;
    return normalize(
        e.xyy * mapScene(p + e.xyy).dist +
        e.yyx * mapScene(p + e.yyx).dist +
        e.yxy * mapScene(p + e.yxy).dist +
        e.xxx * mapScene(p + e.xxx).dist
    );
}

// Raymarching loop
HitInfo raymarch(float3 ro, float3 rd)
{
    float t = 0.0;
    int matID = 0;

    for (int i = 0; i < 128; i++)
    {
        float3 p = ro + rd * t;
        HitInfo h = mapScene(p);
        if (h.dist < 0.001)
        {
            matID = h.materialID;
            break;
        }
        t += h.dist;
        if (t > 40.0)
        {
            t = -1.0;
            break;
        }
    }

    HitInfo result;
    result.dist = t;
    result.materialID = matID;
    return result;
}

// Procedural coloring for the 8x8 grid and frame
float3 getMaterialColor(float3 p, float3 n, int matID)
{
    // Subtle procedural grain
    float grain = sin(p.x * 18.0 + sin(p.z * 6.0) * 2.0) * 0.03;

    if (matID == 1)
    {
        // Only apply checkerboard pattern on the top face (n.y > 0.5)
        if (n.y > 0.5)
        {
            // Shift [-4, 4] to [0, 8] so each square is 1x1 unit
            float2 grid = floor(p.xz + 4.0);
            // Clamp to avoid edge artifacts at exact boundary
            grid = clamp(grid, 0.0, 7.0);
            float checker = fmod(grid.x + grid.y, 2.0);

            float3 lightSquare = float3(0.88, 0.80, 0.66) + grain;
            float3 darkSquare  = float3(0.24, 0.15, 0.10) + grain;
            return lerp(darkSquare, lightSquare, checker);
        }
    }

    // Outer frame & bevel edge material (rich walnut wood)
    return float3(0.16, 0.09, 0.05) + grain * 0.7;
}

[shader("compute")]
[numthreads(16, 16, 1)]
void imageMain(uint3 dispatchThreadID : SV_DispatchThreadID)
{
    uint width, height;
    outputTexture.GetDimensions(width, height);
    if (dispatchThreadID.x >= width || dispatchThreadID.y >= height)
        return;

    // Normalized screen coordinates (Y flipped for standard 3D view)
    float2 uv = (float2(dispatchThreadID.xy) + 0.5) / float2(width, height);
    float2 ndc = uv * 2.0 - 1.0;
    ndc.y = -ndc.y;
    ndc.x *= float(width) / float(height);

    // Orbit camera controlled by time or mouse drag
    float angle = time * 0.35;
    float camHeight = 6.5;
    if (mouse.z > 0.0)
    {
        angle = (mouse.x / float(width)) * 6.28318;
        camHeight = lerp(2.5, 11.0, 1.0 - (mouse.y / float(height)));
    }

    float radius = 10.5;
    float3 ro = float3(sin(angle) * radius, camHeight, cos(angle) * radius);
    float3 target = float3(0.0, -0.1, 0.0);

    // Camera basis matrix
    float3 forward = normalize(target - ro);
    float3 right = normalize(cross(forward, float3(0.0, 1.0, 0.0)));
    float3 up = cross(right, forward);
    float3 rd = normalize(forward * 1.6 + right * ndc.x + up * ndc.y);

    // Background gradient
    float3 col = lerp(float3(0.08, 0.09, 0.12), float3(0.18, 0.21, 0.26), uv.y);

    HitInfo hit = raymarch(ro, rd);
    if (hit.dist > 0.0)
    {
        float3 p = ro + rd * hit.dist;
        float3 n = calcNormal(p);

        float3 albedo = getMaterialColor(p, n, hit.materialID);

        // Directional key light + ambient + specular highlight
        float3 lightDir = normalize(float3(0.6, 0.85, 0.45));
        float diff = max(dot(n, lightDir), 0.0);
        float3 halfVec = normalize(lightDir - rd);
        float spec = pow(max(dot(n, halfVec), 0.0), 48.0) * 0.25;

        float3 ambient = float3(0.25, 0.27, 0.32);
        col = albedo * (ambient + diff * 0.85) + spec;
    }

    // Gamma correction
    col = pow(max(col, 0.0), float3(1.0 / 2.2));
    drawPixel(dispatchThreadID.xy, float4(col, 1.0));
}
