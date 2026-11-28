package com.mythicalkingdom.mkbible

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalTextToolbar
import androidx.compose.ui.platform.TextToolbar
import androidx.compose.ui.platform.TextToolbarStatus
import androidx.compose.ui.text.AnnotatedString

private val noteMarks = Regex(" [†*] ")
private val verseNums = Regex("(\\d+) ")

/** Text as the reader draws it, to plain text for the clipboard: no note markers, verse numbers kept or dropped. */
fun cleanForCopy(s: String, withNumbers: Boolean): String =
    s.replace(noteMarks, "")
        .replace(verseNums, if (withNumbers) "$1 " else "")
        .replace(Regex("[  ]{2,}"), " ")
        .replace(Regex(" *\n *"), "\n")
        .trim()

/**
 * The system's text toolbar with its Copy changed: whatever the selection puts on the clipboard is cleaned first
 * (see [cleanForCopy]).  Wrap the selectable text in the toolbar this returns.
 */
@Composable
fun rememberCleaningToolbar(withNumbers: Boolean): TextToolbar {
    val orig = LocalTextToolbar.current
    val clip = LocalClipboardManager.current
    return remember(orig, clip, withNumbers) {
        object : TextToolbar {
            override val status: TextToolbarStatus get() = orig.status
            override fun hide() = orig.hide()
            override fun showMenu(
                rect: Rect,
                onCopyRequested: (() -> Unit)?,
                onPasteRequested: (() -> Unit)?,
                onCutRequested: (() -> Unit)?,
                onSelectAllRequested: (() -> Unit)?,
            ) {
                orig.showMenu(rect, onCopyRequested?.let { copy ->
                    {
                        copy()
                        clip.getText()?.let { clip.setText(AnnotatedString(cleanForCopy(it.text, withNumbers))) }
                    }
                }, onPasteRequested, onCutRequested, onSelectAllRequested)
            }
        }
    }
}
