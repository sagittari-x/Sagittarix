package com.sagittarix.core

import android.content.ContentProvider
import android.content.ContentValues
import android.content.pm.PackageManager
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import android.os.ParcelFileDescriptor
import android.os.Process
import java.io.FileNotFoundException

/**
 * Read-only access to this app's shared collections for other Sagittarix
 * apps. Only apps signed with the same key get an answer.
 *
 * `content://<app id>.sagittarix.shared/<kind>` lists the files of a kind
 * (`collections` or `documents`); opening `.../<kind>/<name>` streams one
 * (they can exceed the size a cursor row may have).
 */
class SharedCollectionsProvider : ContentProvider() {
    override fun onCreate(): Boolean = true

    private fun requireSameSigner() {
        val pm = context!!.packageManager
        val same = pm.checkSignatures(Binder.getCallingUid(), Process.myUid())
        if (same != PackageManager.SIGNATURE_MATCH) {
            throw SecurityException("Caller is not signed with the same key")
        }
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? {
        requireSameSigner()
        val kind = uri.pathSegments.singleOrNull() ?: return null
        if (!SharedSnapshots.isKind(kind)) return null
        val cursor = MatrixCursor(arrayOf(SharedSnapshots.COLUMN_NAME))
        SharedSnapshots.names(context!!, kind).forEach { cursor.addRow(arrayOf(it)) }
        return cursor
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        requireSameSigner()
        if (mode != "r") throw SecurityException("Shared collections are read-only")
        val segments = uri.pathSegments
        val file = segments
            .takeIf { it.size == 2 && SharedSnapshots.isKind(it[0]) }
            ?.let { SharedSnapshots.file(context!!, it[0], it[1]) }
            ?: throw FileNotFoundException(uri.toString())
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri): String = "application/json"

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0
}
