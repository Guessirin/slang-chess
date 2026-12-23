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

// Smooth minimum and maximum for organic sculpting and carving
float smin(float a, float b, float k)
{
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return lerp(b, a, h) - k * h * (1.0 - h);
}

float smax(float a, float b, float k)
{
    return -smin(-a, -b, k);
}

float2x2 rot2D(float a)
{
    float s = sin(a);
    float c = cos(a);
    return float2x2(c, -s, s, c);
}

float3 rotateObj(float3 p, float t)
{
    float cy = cos(t * 0.7), sy = sin(t * 0.7);
    p.xz = float2(cy * p.x - sy * p.z, sy * p.x + cy * p.z);
    
    float cx = cos(0.45), sx = sin(0.45);
    p.yz = float2(cx * p.y - sx * p.z, sx * p.y + cx * p.z);
    return p;
}

// Capsule / tapered segment SDF
float sdCapsule(float3 p, float3 a, float3 b, float r1, float r2)
{
    float3 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
    return length(pa - ba * h) - lerp(r1, r2, h);
}

// Ellipsoid SDF
float sdEllipsoid(float3 p, float3 r)
{
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / k1;
}

float sdRoundCone(float3 p, float r1, float r2, float h)
{
    float b = (r1 - r2) / h;
    float a = sqrt(1.0 - b * b);
    float2 q = float2(length(p.xz), p.y);
    float k = dot(q, float2(-b, a));
    if (k < 0.0) return length(q) - r1;
    if (k > a * h) return length(q - float2(0.0, h)) - r2;
    return dot(q, float2(a, b)) - r1;
}

float sdCappedCylinder(float3 p, float h, float r)
{
    float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

float sdTorus(float3 p, float2 t)
{
    float2 q = float2(length(p.xz) - t.x, p.y);
    return length(q) - t.y;
}

// Returns float2(distance, materialID)
// materialID: 1.0 = Carved Knight Body, 2.0 = Inner Eyeball
float2 mapScene(float3 p)
{
    // Rotate slowly around Y axis
    float angle = time * 0.8;
    float s = sin(angle), c = cos(angle);
    p.xz = float2(c * p.x - s * p.z, s * p.x + c * p.z);

    // Mirror across X for symmetric sculpting & eye carving
    float3 q = float3(abs(p.x), p.y, p.z);

    float dBase = sdCappedCylinder(p - float3(0.0, -1.25, 0.0), 0.12, 0.72);
    dBase = smin(dBase, sdTorus(p - float3(0.0, -1.10, 0.0), float2(0.62, 0.09)), 0.04);
    dBase = smin(dBase, sdRoundCone(p - float3(0.0, -1.02, 0.0), 0.56, 0.36, 0.35), 0.06);

    // 1. Base & Neck
    //float dBase = sdCapsule(p, float3(0.0, -1.1, 0.0), float3(0.0, -0.85, 0.0), 0.65, 0.55);
    float dNeck = sdCapsule(p, float3(0.0, -0.85, -0.05), float3(0.0, 0.25, -0.15), 0.48, 0.34);
    float knight = smin(dBase, dNeck, 0.15);

    // 2. Cranium & Snout
    float dHead = sdEllipsoid(p - float3(0.0, 0.35, 0.02), float3(0.30, 0.32, 0.38));
    float dSnout = sdCapsule(p, float3(0.0, 0.30, 0.15), float3(0.0, 0.08, 0.58), 0.24, 0.15);
    knight = smin(knight, dHead, 0.14);
    knight = smin(knight, dSnout, 0.12);

    // 3. Ears & Mane Ridge
    float dEar = sdCapsule(q, float3(0.14, 0.58, -0.05), float3(0.18, 0.88, -0.12), 0.09, 0.02);


    //float dMane = sdCapsule(p, float3(0.0, 0.55, -0.25), float3(0.0, -0.65, -0.42), 0.12, 0.16);
    knight = smin(knight, dEar, 0.06);
    //knight = smin(knight, dMane, 0.08);

        // 3. Sculpted Thorn / Layered Mane along the back crest
    float mane = 1e5;
    for (int i = 0; i < 7; i++)
    {
        float t = float(i) / 5.0;
        // Arc along the back of the neck up to the crown
        float yPos = lerp(-0.55, 0.32, t);
        float zPos = -0.60 + sin(t * 3.14159) * -0.08 + t * 0.14;
        float size = lerp(0.14, 0.19, sin(t * 2.5 + 0.4));

        float3 qTuft = p - float3(0.0, yPos, zPos);
        qTuft.yz = mul(rot2D(-0.65 - t * 0.45), qTuft.yz);
        // Tapered fin/thorn tuft
        //float tuft = sdRoundCone(qTuft, size * 0.85, 0.015, size * 2.1);
        float tuft = sdRoundCone(qTuft, size * 0.015, size * 1.85, size * 2.1);
        tuft = max(tuft, abs(qTuft.x) - 0.055); // Flatten into a sharp mane ridge
        mane = smin(mane, tuft, 0.035);
    }
    knight = smin(knight, mane, 0.0045);



    // 4. CARVE EYE SOCKETS (CSG Smooth Subtraction)
    // Positioned symmetrically using `q` (abs(p.x))
    float3 eyePos = float3(0.23, 0.36, 0.23);
    float dSocket = sdEllipsoid(q - eyePos, float3(0.01, 0.085, 0.03));
    
    // Brow ridge indentation for deeper carved look
    float dBrowCut = sdCapsule(q, float3(0.18, 0.43, 0.14), float3(0.22, 0.38, 0.32), 0.045, 0.035);
    dSocket = smin(dSocket, dBrowCut, 0.03);

    // Smoothly carve the socket out of the knight's head
    knight = smax(knight, -dSocket, 0.035);

    // 5. Inner Eyeball seated inside the carved socket
    float dEyeball = length(q - (eyePos - float3(0.035, 0.005, 0.01))) - 0.075;

    if (dEyeball < knight)
        return float2(dEyeball, 2.0);

    return float2(knight, 1.0);
}

float3 calcNormal(float3 p)
{
    float2 e = float2(0.001, 0.0);
    return normalize(float3(
        mapScene(p + e.xyy).x - mapScene(p - e.xyy).x,
        mapScene(p + e.yxy).x - mapScene(p - e.yxy).x,
        mapScene(p + e.yyx).x - mapScene(p - e.yyx).x
    ));
}

// 3D Hash & Value Noise for wood distortion and fine fiber grain
float hash(float3 p)
{
    p = frac(p * 0.3183099 + 0.1);
    p *= 17.0;
    return frac(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3D(float3 x)
{
    float3 i = floor(x);
    float3 f = frac(x);
    f = f * f * (3.0 - 2.0 * f);

    return lerp(
        lerp(lerp(hash(i + float3(0,0,0)), hash(i + float3(1,0,0)), f.x),
             lerp(hash(i + float3(0,1,0)), hash(i + float3(1,1,0)), f.x), f.y),
        lerp(lerp(hash(i + float3(0,0,1)), hash(i + float3(1,0,1)), f.x),
             lerp(hash(i + float3(0,1,1)), hash(i + float3(1,1,1)), f.x), f.y),
        f.z);
}

// 3D Procedural Wood Shader
float3 evalWoodColor(float3 p)
{
    //float fineGrain = noise3D(float3(p.x * 45.0, p.y * 4.0, p.z * 45.0));
    
    //float3 col = float3(0.18, 0.03, 0.03);
    
    //col *= (0.88 + 0.24 * fineGrain);
    
    //return col;
        // Warp coordinates slightly so rings look organic rather than geometric
    float n = noise3D(p * 2.5) * 0.4 + noise3D(p * 6.0) * 0.15;
    float3 warped = p + float3(n, n * 0.5, n);

    // Distance from the Y-axis creates concentric tree rings
    float radialDist = length(warped.xz) * 14.0;
    float rings = frac(radialDist + noise3D(p * 1.5) * 1.2);
    
    // Sharpen ring transition for latewood vs earlywood bands
    float grain = smoothstep(0.15, 0.55, rings) * (1.0 - smoothstep(0.75, 0.95, rings));

    // Fine fibrous streaks along the Y-axis
    float fibers = noise3D(float3(p.x * 25.0, p.y * 2.0, p.z * 25.0)) * 0.15;

    float3 lightWood = float3(0.18, 0.03, 0.03);
    float3 darkWood  = float3(0.65, 0.05, 0.05);

    return lerp(darkWood, lightWood, saturate(grain + fibers));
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
        //float3 ro = float3(0.0, 0.0, 3.2);
        //float3 rd = normalize(float3(uv.x, -uv.y, -1.5));
        float3 ro = float3(0.0, 0.15, 3.3);
        float3 rd = normalize(float3(uv, -1.4));

        
        // Raymarching loop
        float t = 0.0;
        bool hit = false;
        float matID = 0.0;
        for (int i = 0; i < 96; i++)
        {
            float3 pos = ro + rd * t;
            float2 d = mapScene(pos);
            if (d.x < 0.001)
            {
                matID = d.y;
                hit = true;
                break;
            }
            t += d.x;
            if (t > 10.0) break;
        }
        
        // Background gradient
        //float3 color = lerp(float3(0.10, 0.11, 0.13), float3(0.18, 0.20, 0.24), 1.0 - uv.y);
		float3 color = lerp(float3(0.10, 0.12, 0.16), float3(0.04, 0.05, 0.07), length(uv));
        
        if (hit)
        {
            float3 pos = ro + rd * t;
            float3 normal = calcNormal(pos);
            
            // Evaluate procedural wood in the object's local coordinate space
            float3 localPos = rotateObj(normal, time);
            float3 albedo = evalWoodColor(localPos);
            
            // Lighting (Key directional + soft fill + subtle specular sheen)
            float3 lightDir = normalize(float3(0.6, 0.8, 0.7));
            //float diff = max(dot(normal, lightDir), 0.0);
            float3 viewDir = -rd;
            float diff = max(dot(normal, lightDir), 0.0);
            float ambient = 0.22;
            
            float3 halfVec = normalize(lightDir - rd);
            //float spec = pow(max(dot(normal, halfVec), 0.0), 24.0) * 0.15;
            float spec = pow(max(dot(normal, halfVec), 0.0), 32.0);
            float fresnel = pow(1.0 - max(dot(normal, viewDir), 0.0), 3.0);
            
            //color = albedo * (diff + ambient) + float3(spec);
            if (matID < 1.5)
            {
                color = albedo * (0.18 + 0.82 * diff) + spec * 0.25 + fresnel * 0.15;
            }
            else
            {
                float3 eyeColor = float3(0.65, 0.05, 0.05);
                color = eyeColor * (0.2 + 0.8 * diff) + spec * 0.95;
            }
        }


        //if (matID < 1.5)
        //{
            // Carved stone / ivory knight material
            //float3 baseColor = float3(0.84, 0.79, 0.70);
            //col = baseColor * (0.18 + 0.82 * diff) + spec * 0.25 + fresnel * 0.15;
            ////color = color;
        //}
        //else
        //{
            // Glossy dark obsidian eye inside the carved socket
            ////float3 eyeColor = float3(0.08, 0.18, 0.28);
            //color = eyeColor * (0.2 + 0.8 * diff) + spec * 0.95;
            ////color = eyeColor;
        //}
       

        // Gamma correction
        color = pow(max(color, 0.0), float3(1.0 / 2.2));
        return float4(color, 1.0);


	});
}
