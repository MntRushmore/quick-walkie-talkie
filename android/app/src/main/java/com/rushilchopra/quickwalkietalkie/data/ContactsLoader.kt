package com.rushilchopra.quickwalkietalkie.data

import android.content.Context
import android.provider.ContactsContract

object ContactsLoader {
    fun load(context: Context): List<PhoneContact> {
        val results = mutableListOf<PhoneContact>()
        val cursor = context.contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER,
            ),
            null,
            null,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC",
        ) ?: return emptyList()
        cursor.use {
            val idIdx = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
            val nameIdx = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val phoneIdx = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (it.moveToNext()) {
                val phone = PhoneNumber.toE164(it.getString(phoneIdx) ?: continue) ?: continue
                val name = it.getString(nameIdx).orEmpty().ifBlank { phone }
                val id = "${it.getString(idIdx)}-$phone"
                results += PhoneContact(id, name, phone)
            }
        }
        return results.distinctBy { it.phone }
    }
}
