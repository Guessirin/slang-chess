// pawn.slang

struct Uniforms {
    float4x4 invViewProj; // Optional for camera control; unused in static setup below
    float3 cameraPos;
    float time;
};

// Explicit binding translates directly to @group(0) @binding(0) in WGSL
[[vk::binding(0, 0)]]
ConstantBuffer<Uniforms> u;

struct VertexOutput {
    float4 position : SV_Position;
    float2 uv       : TEXCOORD0;
};

// 1. Vertex Stage: Generates a full-screen triangle without vertex buffers
[shader("vertex")]
VertexOutput vertexMain(uint vertexID : SV_VertexID) {
    VertexOutput out;
    // Generates coordinates (-1,-1), (3,-1), (-1,3)
    float2 grid = float2((vertexID << 1) & 2, vertexID & 2);
    out.position = float4(grid * 2.0 - 1.0, 0.0, 1.0);
    out.uv = out.position.xy;
    return out;
}

// --- SDF Primitives & Helpers ---

float sdSphere(float3 p, float r) {
    return length(p) - r;
}

float sdCappedCylinder(float3 p, float h, float r) {
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdTorus(float3 p, float2 t) {
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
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

// --- Chess Pawn Geometry ---

float mapPawn(float3 p) {
    // 1. Base plinth
    float baseBottom = sdCappedCylinder(p - float3(0.0, -1.0, 0.0), 0.12, 0.65);
    float baseLip    = sdTorus(p - float3(0.0, -0.85, 0.0), float2(0.52, 0.10));
    float base       = opSmoothUnion(baseBottom, baseLip, 0.05);

    // 2. Tapered stem / body
    float body = sdRoundCone(p - float3(0.0, -0.80, 0.0), 0.45, 0.20, 1.15);

    // 3. Collar ring below head
    float collar = sdTorus(p - float3(0.0, 0.35, 0.0), float2(0.26, 0.06));

    // 4. Spherical head
    float head = sdSphere(p - float3(0.0, 0.68, 0.0), 0.32);

    // Combine parts smoothly
    float d = opSmoothUnion(base, body, 0.08);
    d = opSmoothUnion(d, collar, 0.04);
    d = opSmoothUnion(d, head, 0.04);
    return d;
}

float3 calcNormal(float3 p) {
    const float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapPawn(p + e.xyy) - mapPawn(p - e.xyy),
        mapPawn(p + e.yxy) - mapPawn(p - e.yxy),
        mapPawn(p + e.yyx) - mapPawn(p - e.yyx)
    ));
}

// 2. Fragment Stage: Raymarches and shades the pawn
[shader("fragment")]
float4 fragmentMain(VertexOutput in) : SV_Target {
    // Orbiting camera setup
    float angle = u.time * 0.8;
    float3 ro = float3(sin(angle) * 3.2, 0.6, cos(angle) * 3.2);
    float3 target = float3(0.0, -0.1, 0.0);

    float3 forward = normalize(target - ro);
    float3 right   = normalize(cross(float3(0.0, 1.0, 0.0), forward));
    float3 up      = cross(forward, right);

    // Flip Y if needed depending on your wgpu NDC orientation
    float3 rd = normalize(forward + in.uv.x * right - in.uv.y * up);

    // Raymarching loop
    float t = 0.0;
    bool hit = false;
    for (int i = 0; i < 80; i++) {
        float d = mapPawn(ro + rd * t);
        if (d < 0.001) {
            hit = true;
            break;
        }
        t += d;
        if (t > 10.0) break;
    }

    if (!hit) {
        return float4(0.08, 0.09, 0.12, 1.0); // Dark slate background
    }

    // Lighting (Ivory / Wood-style PBR-lite material)
    float3 p = ro + rd * t;
    float3 n = calcNormal(p);
    float3 lightDir = normalize(float3(1.5, 2.5, 2.0));
    float3 viewDir  = -rd;
    float3 halfDir  = normalize(lightDir + viewDir);

    float diff = max(dot(n, lightDir), 0.0);
    float spec = pow(max(dot(n, halfDir), 0.0), 32.0);
    float fresnel = pow(1.0 - max(dot(n, viewDir), 0.0), 3.0);

    float3 baseColor = float3(0.92, 0.88, 0.80); // Ivory pawn color
    float3 ambient   = float3(0.18, 0.20, 0.24);
    float3 color     = baseColor * (ambient + diff * 0.85) + spec * 0.4 + fresnel * 0.15;

    // Gamma correction
    color = pow(color, float3(1.0 / 2.2));
    return float4(color, 1.0);
}
