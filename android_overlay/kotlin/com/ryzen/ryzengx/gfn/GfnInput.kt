package com.ryzen.ryzengx.gfn

/**
 * Pacotes de entrada do GeForce NOW (teclado, mouse, controle), no formato binário do OpenNOW.
 * Depois do aperto de mão do canal confiável, a versão decide se cada pacote vai embrulhado (v3+).
 */
class GfnInput {
    @Volatile private var version = 0
    @Volatile private var startNs = 0L

    val ready: Boolean get() = version != 0

    /** Primeira mensagem do servidor no canal confiável: [0x0e, v] (ou 0x020e + versão). Devolve a versão. */
    fun handshake(b: ByteArray): Int? {
        if (version != 0 || b.size < 2) return null
        val first = (b[0].toInt() and 0xff) or ((b[1].toInt() and 0xff) shl 8)
        val v = if (first == 526) {
            if (b.size >= 4) (b[2].toInt() and 0xff) or ((b[3].toInt() and 0xff) shl 8) else 2
        } else if ((b[0].toInt() and 0xff) == 0x0e) first else 0
        if (v == 0) return null
        startNs = System.nanoTime()
        version = v
        return v
    }

    fun reset() { version = 0 }

    private fun tsUs(): Long = (System.nanoTime() - startNs) / 1000

    private class W(n: Int) {
        val b = ByteArray(n); var p = 0
        fun le16(v: Int) { b[p++] = v.toByte(); b[p++] = (v shr 8).toByte() }
        fun le32(v: Int) { le16(v and 0xffff); le16((v shr 16) and 0xffff) }
        fun be16(v: Int) { b[p++] = (v shr 8).toByte(); b[p++] = v.toByte() }
        fun be64(v: Long) { for (i in 7 downTo 0) b[p++] = (v shr (i * 8)).toByte() }
        fun le64(v: Long) { for (i in 0..7) b[p++] = (v shr (i * 8)).toByte() }
        fun skip(n: Int) { p += n }
        fun u8(v: Int) { b[p++] = v.toByte() }
    }

    /** Embrulho v3+: 0x23, tempo (µs, 8 bytes), 0x21+tamanho (agrupável) ou 0x22, corpo. */
    private fun wrap(body: ByteArray, kind: Int): ByteArray {
        val v = version
        if (v <= 2 || kind == 2) return body
        val batched = kind == 5 || kind == 7 || kind == 12
        val out = W(body.size + (if (batched) 12 else 10))
        out.u8(0x23); out.be64(tsUs())
        if (batched) { out.u8(0x21); out.be16(body.size) } else out.u8(0x22)
        System.arraycopy(body, 0, out.b, out.p, body.size)
        return out.b
    }

    /** modificadores: 1 shift, 2 ctrl, 4 alt, 8 meta (sem contar a própria tecla). */
    fun key(vk: Int, modifiers: Int, down: Boolean): ByteArray {
        val w = W(18)
        w.le32(if (down) 3 else 4); w.be16(vk); w.be16(modifiers); w.be16(0); w.be64(tsUs())
        return wrap(w.b, if (down) 3 else 4)
    }

    fun mouseMove(dx: Int, dy: Int): ByteArray {
        val w = W(22)
        w.le32(7); w.be16(dx.coerceIn(-32768, 32767)); w.be16(dy.coerceIn(-32768, 32767)); w.skip(6); w.be64(tsUs())
        return wrap(w.b, 7)
    }

    /** botão: 1 esquerdo, 2 meio, 3 direito, 4 voltar, 5 avançar. */
    fun mouseButton(button: Int, down: Boolean): ByteArray {
        val w = W(18)
        w.le32(if (down) 8 else 9); w.u8(button); w.u8(0); w.skip(4); w.be64(tsUs())
        return wrap(w.b, if (down) 8 else 9)
    }

    fun mouseWheel(dx: Int, dy: Int): ByteArray {
        val w = W(22)
        w.le32(10); w.be16(dx.coerceIn(-32768, 32767)); w.be16(dy.coerceIn(-32768, 32767)); w.skip(6); w.be64(tsUs())
        return wrap(w.b, 10)
    }

    /** buttons no padrão XInput (A=0x1000 …); gatilhos 0..255; analógicos -32768..32767 (cima = positivo). */
    fun gamepad(slot: Int, buttons: Int, lt: Int, rt: Int, lx: Int, ly: Int, rx: Int, ry: Int): ByteArray {
        val id = slot and 3
        val bitmap = (1 shl id) or (1 shl (id + 8))
        val w = W(38)
        w.le32(12); w.le16(26); w.le16(id); w.le16(bitmap); w.le16(20); w.le16(buttons and 0xffff)
        w.le16((lt and 0xff) or ((rt and 0xff) shl 8))
        w.le16(lx); w.le16(ly); w.le16(rx); w.le16(ry)
        w.le16(0); w.le16(85); w.le16(0); w.le64(tsUs())
        return wrap(w.b, 12)
    }

    companion object {
        const val DPAD_UP = 0x0001; const val DPAD_DOWN = 0x0002; const val DPAD_LEFT = 0x0004; const val DPAD_RIGHT = 0x0008
        const val START = 0x0010; const val BACK = 0x0020; const val L3 = 0x0040; const val R3 = 0x0080
        const val LB = 0x0100; const val RB = 0x0200; const val GUIDE = 0x0400
        const val A = 0x1000; const val B = 0x2000; const val X = 0x4000; const val Y = 0x8000
    }
}
