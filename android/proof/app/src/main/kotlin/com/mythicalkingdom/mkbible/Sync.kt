package com.mythicalkingdom.mkbible

import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.provider.DocumentsContract

/**
 * Sync between devices without a server or an account: the reading aids and the reading plan are kept in one text file,
 * mkbible-sync.txt, in a folder the reader chooses.  A tool of the reader's own (Syncthing, Nextcloud, Dropbox, ...) carries the
 * folder between the devices; this only merges the file with what is on this device and writes it back.  The file is the one the
 * desktop programs write (see mkbibsync.pas): the aids export followed by a P line for the plan.  Copies made by the sync tool when
 * two devices wrote at once are merged too.
 */
class SyncStore(private val context: Context, private val prefs: SharedPreferences) {
    val folder: String get() = prefs.getString("syncFolder", "") ?: ""
    val on: Boolean get() = folder.isNotEmpty()
    var last: String
        get() = prefs.getString("syncLast", "") ?: ""
        set(v) { prefs.edit().putString("syncLast", v).apply() }

    fun choose(tree: Uri) {
        try { context.contentResolver.takePersistableUriPermission(tree, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION or android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION) } catch (e: Exception) { }
        prefs.edit().putString("syncFolder", tree.toString()).putString("syncLast", "").apply()
    }

    fun off() { prefs.edit().remove("syncFolder").putString("syncLast", "").apply() }

    /** The name of the chosen folder, for showing. */
    fun folderName(): String = try { Uri.parse(folder).lastPathSegment?.substringAfterLast(':')?.ifEmpty { null } ?: folder } catch (e: Exception) { folder }

    /** Merges the file(s) in the folder with [aids] and [plan] and writes the result back.  Call it from the main thread: the files are read
     *  and written on a background one, the merge happens here (the aids are shown on screen). */
    suspend fun syncNow(aids: AidsStore, plan: PlanState): String {
        if (!on) return "Syncing is off."
        val tree = Uri.parse(folder)
        val res = context.contentResolver
        return try {
            val parent = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            val found = ArrayList<Pair<String, String>>()           // document id, name
            val texts = ArrayList<String>()
            var current: String? = null
            kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                res.query(children, arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE), null, null, null)?.use { c ->
                    while (c.moveToNext()) {
                        val name = c.getString(1) ?: continue
                        if (name.startsWith("mkbible-sync") && !name.endsWith(".tmp") && c.getString(2) != DocumentsContract.Document.MIME_TYPE_DIR) found.add(c.getString(0) to name)
                    }
                }
                for ((id, name) in found) {
                    val text = res.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, id))?.use { String(it.readBytes(), Charsets.UTF_8) } ?: continue
                    texts.add(text)
                    if (name == "mkbible-sync.txt") current = text
                }
            }
            var changed = 0
            var planChanged = false
            for (text in texts) {
                changed += aids.mergeSync(text)
                if (plan.mergeSync(text)) planChanged = true
            }
            val mine = aids.exportText() + plan.syncLine() + "\n"
            if (current != mine) {
                kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                    val main = found.firstOrNull { it.second == "mkbible-sync.txt" }
                    val uri = if (main != null) DocumentsContract.buildDocumentUriUsingTree(tree, main.first)
                    else DocumentsContract.createDocument(res, parent, "application/octet-stream", "mkbible-sync.txt") ?: throw java.io.IOException("cannot create the file")
                    res.openOutputStream(uri, "wt")?.use { it.write(mine.toByteArray(Charsets.UTF_8)) } ?: throw java.io.IOException("cannot write the file")
                }
            }
            val now = java.text.SimpleDateFormat("HH:mm", java.util.Locale.getDefault()).format(java.util.Date())
            ("Synced at $now" + if (changed > 0 || planChanged) ": $changed verse(s) changed here" + (if (planChanged) ", reading plan updated" else "") else "").also { last = it }
        } catch (e: Exception) {
            ("Sync failed: " + (e.message ?: e.javaClass.simpleName)).also { last = it }
        }
    }
}
