package com.ryzen.ryzengx.gfn

import android.opengl.GLES20
import org.webrtc.GlGenericDrawer
import org.webrtc.GlShader

/**
 * Nitidez adaptativa ao contraste (CAS, da família FidelityFX do FSR) aplicada ao quadro de vídeo.
 * Não é o FSR 1.0 completo (falta o passo de ampliação EASU): só o afiamento, que é o que faz diferença
 * quando a imagem do stream é ampliada para a tela. amount: 0 desligado … 1 máximo.
 */
class SharpenDrawer(@Volatile var amount: Float) : GlGenericDrawer(FRAGMENT, Callbacks()) {
    private class Callbacks : GlGenericDrawer.ShaderCallbacks {
        var texel = -1
        var amountLoc = -1
        override fun onNewShader(shader: GlShader) {
            texel = shader.getUniformLocation("texel")
            amountLoc = shader.getUniformLocation("amount")
        }
        override fun onPrepareShader(
            shader: GlShader, texMatrix: FloatArray, frameWidth: Int, frameHeight: Int,
            viewportWidth: Int, viewportHeight: Int,
        ) {
            GLES20.glUniform2f(texel, 1f / frameWidth.coerceAtLeast(1), 1f / frameHeight.coerceAtLeast(1))
            GLES20.glUniform1f(amountLoc, shared)
        }
    }

    init { shared = amount }

    fun set(v: Float) { amount = v; shared = v }

    companion object {
        @Volatile private var shared = 0f

        private const val FRAGMENT = """
uniform vec2 texel;
uniform float amount;
void main() {
  vec3 e = sample(tc).rgb;
  if (amount <= 0.001) { gl_FragColor = vec4(e, 1.0); return; }
  vec3 b = sample(tc + vec2(0.0, -texel.y)).rgb;
  vec3 d = sample(tc + vec2(-texel.x, 0.0)).rgb;
  vec3 f = sample(tc + vec2(texel.x, 0.0)).rgb;
  vec3 h = sample(tc + vec2(0.0, texel.y)).rgb;
  vec3 mn = min(min(min(b, d), min(f, h)), e);
  vec3 mx = max(max(max(b, d), max(f, h)), e);
  vec3 amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, vec3(0.0001)), 0.0, 1.0));
  float peak = -1.0 / mix(8.0, 5.0, clamp(amount, 0.0, 1.0));
  vec3 wgt = amp * peak;
  vec3 rcp = 1.0 / (1.0 + 4.0 * wgt);
  vec3 outc = clamp((wgt * (b + d + f + h) + e) * rcp, 0.0, 1.0);
  gl_FragColor = vec4(outc, 1.0);
}
"""
    }
}
