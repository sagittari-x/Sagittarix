package com.sagittarix.core

import android.content.Context
import java.io.File

/**
 * JSON files this app offers to its sibling apps, served by the provider:
 * shared collections and the documents that travel with the sync.
 */
internal object SharedSnapshots {
    const val ACTION = "com.sagittarix.action.SHARED_COLLECTIONS"
    const val COLLECTIONS = "collections"
    const val DOCUMENTS = "documents"
    const val COLUMN_NAME = "name"

    private val validName = Regex("^[0-9a-f]+\\.json$")

    private fun folder(context: Context, kind: String) = File(
        context.filesDir,
        if (kind == DOCUMENTS) "sagittarix_sync" else "sagittarix_shared",
    )

    fun isKind(value: String) = value == COLLECTIONS || value == DOCUMENTS

    /** Hex of the ids, so no owner or id can form a path. */
    private fun fileName(owner: String, id: String): String =
        "$owner\u0000$id".toByteArray(Charsets.UTF_8).joinToString("") {
            ((it.toInt() and 0xff) + 0x100).toString(16).substring(1)
        } + ".json"

    fun write(context: Context, kind: String, owner: String, id: String, json: String) {
        val dir = folder(context, kind)
        dir.mkdirs()
        val name = fileName(owner, id)
        val part = File(dir, "$name.part")
        part.writeText(json, Charsets.UTF_8)
        // A reader sees the old snapshot or the new one, never half of one.
        check(part.renameTo(File(dir, name))) { "Could not save snapshot" }
    }

    fun delete(context: Context, kind: String, owner: String, id: String) {
        File(folder(context, kind), fileName(owner, id)).delete()
    }

    fun names(context: Context, kind: String): List<String> =
        folder(context, kind).list()?.filter(validName::matches) ?: emptyList()

    /** The snapshot called [name], or null for anything else. */
    fun file(context: Context, kind: String, name: String): File? {
        if (!validName.matches(name)) return null
        return File(folder(context, kind), name).takeIf { it.isFile }
    }
}
