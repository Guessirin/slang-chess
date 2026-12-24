struct VertexOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
};

[shader("vertex")]
VertexOutput vertexMain(uint vertexID : SV_VertexID) {
    VertexOutput output;
    // Generate a full-screen triangle
    float2 uv = float2((vertexID << 1) & 2, vertexID & 2);
    output.uv = uv * 2.0 - 1.0;
    output.position = float4(output.uv, 0.0, 1.0);
    return output;
}

float sdSphere(float3 p, float radius) {
    return length(p) - radius;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input) : SV_Target {
    float3 ro = float3(0.0, 0.0, -3.0); // Ray origin (camera)
    float3 rd = normalize(float3(input.uv, 1.5)); // Ray direction

    float t = 0.0;
    for (int i = 0; i < 64; i++) {
        float3 p = ro + rd * t;
        float d = sdSphere(p, 1.0);
        if (d < 0.001) {
            // Normal calculation & basic directional lighting
            float3 normal = normalize(p);
            float3 lightDir = normalize(float3(1.0, 1.0, -1.0));
            float diff = max(dot(normal, lightDir), 0.1);
            return float4(float3(0.2, 0.6, 1.0) * diff, 1.0);
        }
        t += d;
        if (t > 10.0) break;
    }

    // Background color
    return float4(0.05, 0.05, 0.08, 1.0);
}
