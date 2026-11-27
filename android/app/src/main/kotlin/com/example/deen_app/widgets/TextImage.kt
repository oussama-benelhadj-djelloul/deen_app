package com.example.deen_app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Typeface
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.res.ResourcesCompat
import com.example.deen_app.R
import kotlin.math.ceil
import kotlin.math.min

// Home screen widgets can't use the app's own font, so text is drawn into
// images with IBM Plex Sans Arabic, at the same sizes and weights as the app.
object TextImage {
    enum class Weight(val font: Int) {
        Regular(R.font.ibm_plex_arabic_regular),
        Medium(R.font.ibm_plex_arabic_medium),
        SemiBold(R.font.ibm_plex_arabic_semibold),
        Bold(R.font.ibm_plex_arabic_bold),
    }

    private val fonts = mutableMapOf<Weight, Typeface>()

    private fun typeface(context: Context, weight: Weight): Typeface =
        fonts.getOrPut(weight) {
            ResourcesCompat.getFont(context, weight.font) ?: Typeface.DEFAULT
        }

    /**
     * Draws [text] right-to-left, at most [maxWidthDp] wide and [maxLines]
     * lines (ellipsized), and returns an image just big enough for it.
     * [lineHeight] is a multiple of the font size, as in the app's styles.
     */
    fun draw(
        context: Context,
        text: String,
        sizeSp: Float,
        weight: Weight,
        color: Int,
        maxWidthDp: Float,
        maxLines: Int = 1,
        lineHeight: Float = 1.5f,
        align: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL,
    ): Bitmap {
        val metrics = context.resources.displayMetrics
        val paint = TextPaint(TextPaint.ANTI_ALIAS_FLAG).apply {
            typeface = typeface(context, weight)
            textSize = sizeSp * metrics.scaledDensity
            this.color = color
        }
        val maxWidth = (maxWidthDp * metrics.density).toInt().coerceAtLeast(1)
        // Natural width for a single line, capped to the space available
        val natural = ceil(paint.measureText(text)).toInt()
        val width = if (maxLines == 1) min(natural, maxWidth).coerceAtLeast(1) else maxWidth

        val fontHeight = paint.fontMetrics.let { it.descent - it.ascent }
        val extra = (sizeSp * metrics.scaledDensity * lineHeight - fontHeight).coerceAtLeast(0f)

        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
            .setAlignment(align)
            .setTextDirection(TextDirectionHeuristics.RTL)
            .setLineSpacing(extra, 1f)
            .setIncludePad(false)
            .setMaxLines(maxLines)
            .setEllipsize(TextUtils.TruncateAt.END)
            .build()

        // Multi-line text keeps the full width so lines align on the right;
        // the widest line decides the width otherwise.
        val drawnWidth = if (maxLines == 1) width else {
            var w = 0f
            for (i in 0 until layout.lineCount) w = maxOf(w, layout.getLineWidth(i))
            ceil(w).toInt().coerceIn(1, width)
        }
        val height = (layout.height + extra / 2).toInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(drawnWidth, height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        // Right-align: shift so the right edges match when trimmed
        canvas.translate((drawnWidth - width).toFloat(), extra / 4)
        layout.draw(canvas)
        return bitmap
    }
}
