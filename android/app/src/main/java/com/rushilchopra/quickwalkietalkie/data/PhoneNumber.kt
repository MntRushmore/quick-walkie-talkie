package com.rushilchopra.quickwalkietalkie.data

object PhoneNumber {
    fun toE164(raw: String, defaultCountryCode: String = "1"): String? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return null
        val hasPlus = trimmed.startsWith("+")
        val digits = trimmed.filter { it.isDigit() }
        if (digits.isEmpty()) return null
        val e164 = when {
            hasPlus -> "+$digits"
            digits.length == 10 -> "+$defaultCountryCode$digits"
            digits.length == 11 && digits.startsWith(defaultCountryCode) -> "+$digits"
            digits.length in 8..15 -> "+$digits"
            else -> return null
        }
        val national = e164.drop(1)
        if (national.length !in 8..15 || national.first() == '0') return null
        return e164
    }

    fun pretty(raw: String): String {
        val digits = raw.filter { it.isDigit() }
        if (raw.startsWith("+1") && digits.length == 11) {
            return "+1 ${digits.substring(1, 4)} ${digits.substring(4, 7)} ${digits.substring(7)}"
        }
        return raw
    }
}
