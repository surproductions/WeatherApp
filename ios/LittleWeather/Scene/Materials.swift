import SceneKit

/// SceneKit shader modifiers for the toy look: sky light, settled snow, wet ground and night glow.
enum Materials {
    private static let sky = """
        float3 skyLight(float3 n, float3 sky, float3 ground) { return mix(ground, sky, n.y * .5 + .5); }
        float3 toneMap(float3 c) {
            float start = .76, x = min(c.r, min(c.g, c.b)), offset = x < .08 ? x - 6.25 * x * x : .04;
            c -= offset;
            float peak = max(c.r, max(c.g, c.b));
            if (peak < start) return c;
            float d = 1. - start, fresh = 1. - d * d / (peak + d - start);
            c *= fresh / peak;
            return mix(c, float3(fresh), 1. - 1. / (.15 * (peak - fresh) + 1.));
        }
        """

    static func toy() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor.white
        m.specular.contents = UIColor(white: 0.5, alpha: 1)
        m.shininess = 0.35
        m.shaderModifiers = [
            .geometry: """
                #pragma varyings
                float3 vCol;
                float3 vGlow;
                float vSnow;
                float3 vP;
                #pragma body
                out.vCol = float3(_geometry.texcoords[0], _geometry.texcoords[1].x);
                out.vSnow = _geometry.texcoords[1].y;
                out.vGlow = float3(_geometry.texcoords[2], _geometry.texcoords[3].x);
                out.vP = _geometry.position.xyz;
                """,
            .surface: """
                #pragma arguments
                float uSnow;
                float uWet;
                float3 uTint;
                #pragma body
                float3 up = (scn_frame.inverseViewTransform * float4(_surface.normal, 0.)).xyz;
                float patchy = .5 + .25 * sin(in.vP.x * 2.3 + in.vP.z * 1.1) + .25 * sin(in.vP.z * 3.1 - in.vP.x * 1.7);
                float lie = smoothstep(.25, .7, up.y) * in.vSnow * smoothstep(patchy * .6, patchy * .6 + .4, uSnow);
                float flatness = smoothstep(.6, .95, up.y);
                float3 c = in.vCol * uTint * (1. - .28 * uWet * flatness);
                _surface.diffuse = float4(mix(c, float3(.9, .94, 1.), lie), 1.);
                _surface.specular = float4(float3(.55 * uWet * flatness), 1.);
                """,
            .fragment: "\(sky)\n" + """
                #pragma arguments
                float uNight;
                float3 uSky;
                float3 uGround;
                float3 uFogColor;
                float3 uFog;
                #pragma body
                float3 n = normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.)).xyz);
                float3 lit = _output.color.rgb + _surface.diffuse.rgb * skyLight(n, uSky, uGround) + in.vGlow * uNight;
                float haze = uFog.x * clamp((-_surface.position.z - uFog.y) / 22., 0., 1.);
                _output.color = float4(mix(toneMap(lit), uFogColor, haze), 1.);
                """,
        ]
        set(m, "uTint", SIMD3(1, 1, 1))
        return m
    }

    static let wave = """
        float swell(float2 p, float t, float a) {
            return a * (sin(p.x * 1.1 + t * 1.5) * .5 + sin(p.y * 1.5 - t * 1.2 + p.x * .6) * .5 + sin((p.x + p.y) * 2.6 + t * 2.3) * .22);
        }
        """

    static func water() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor.white
        m.specular.contents = UIColor(white: 0.6, alpha: 1)
        m.shininess = 0.6
        m.transparency = 0.99
        m.isDoubleSided = true
        m.shaderModifiers = [
            .geometry: "\(wave)\n" + """
                #pragma arguments
                float uTime;
                float uSwell;
                #pragma varyings
                float vFoam;
                #pragma body
                float lift = swell(_geometry.position.xz, uTime, uSwell);
                _geometry.position.y += lift;
                out.vFoam = max(0., lift / uSwell - .75) * max(0., uSwell - .05) * 9.;
                """,
            .surface: """
                float3 flatN = normalize(cross(dfdx(_surface.position), dfdy(_surface.position)));
                _surface.normal = dot(flatN, _surface.view) < 0. ? -flatN : flatN;
                _surface.diffuse = float4(mix(float3(.028, .456, .552), float3(.75, .9, .95), clamp(in.vFoam, 0., .8)), 1.);
                """,
            .fragment: "\(sky)\n" + """
                #pragma arguments
                float uNight;
                float3 uSky;
                float3 uGround;
                float3 uFogColor;
                float3 uFog;
                #pragma body
                float3 n = normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.)).xyz);
                float3 lit = toneMap(_output.color.rgb + _surface.diffuse.rgb * skyLight(n, uSky, uGround));
                float haze = uFog.x * clamp((-_surface.position.z - uFog.y) / 22., 0., 1.);
                _output.color = float4(mix(lit, uFogColor, haze) * .88, .88);
                """,
        ]
        return m
    }

    /// Rain or snow: every drop carries four random numbers, and the shader moves it.
    static func falling(_ motion: String, height: Double, opacity: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor.white
        m.transparency = 0.99
        m.writesToDepthBuffer = false
        m.shaderModifiers = [
            .geometry: """
                #pragma arguments
                float uTime;
                float uWind;
                float uAmount;
                #pragma varyings
                float vFade;
                #pragma body
                float4 off = float4(_geometry.texcoords[0], _geometry.texcoords[1]);
                float3 p = _geometry.position.xyz;
                float H = \(height);
                float y = 0.;
                \(motion)
                out.vFade = smoothstep(0., .4, y) * (1. - smoothstep(H - 1.2, H, y));
                _geometry.position.xyz = fract(off.w * 7.31 + off.x * 3.7) < uAmount ? p : float3(0.);
                """,
            .fragment: """
                #pragma arguments
                float3 uColor;
                #pragma body
                float a = in.vFade * \(opacity);
                _output.color = float4(uColor * a, a);
                """,
        ]
        return m
    }

    static func set(_ m: SCNMaterial, _ key: String, _ v: Double) { m.setValue(NSNumber(value: Float(v)), forKey: key) }
    static func set(_ m: SCNMaterial, _ key: String, _ v: SIMD3<Double>) { m.setValue(NSValue(scnVector3: SCNVector3(v.x, v.y, v.z)), forKey: key) }
}
