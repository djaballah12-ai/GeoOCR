package dz.tebessa.mapper

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import com.googlecode.tesseract.android.TessBaseAPI
import org.opencv.android.OpenCVLoader
import org.opencv.android.Utils
import org.opencv.core.Core
import org.opencv.core.Mat
import org.opencv.core.Point
import org.opencv.core.Size
import org.opencv.imgproc.Imgproc
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.abs

object ImageOcr {
    private val languages = listOf("ara", "fra", "eng")

    fun decodeAndCorrectOrientation(context: Context, uri: Uri): Bitmap {
        // Read bounds first and downsample large phone-camera images to avoid an OCR/OOM crash.
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri).use { stream ->
            requireNotNull(stream) { "تعذر فتح الصورة" }
            BitmapFactory.decodeStream(stream, null, bounds)
        }
        var sample = 1
        val largest = maxOf(bounds.outWidth, bounds.outHeight)
        while (largest / sample > 2600) sample *= 2
        val options = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val bitmap = context.contentResolver.openInputStream(uri).use { stream ->
            requireNotNull(stream) { "تعذر فتح الصورة" }
            BitmapFactory.decodeStream(stream, null, options)
        } ?: error("صيغة الصورة غير مدعومة")
        val orientation = runCatching {
            context.contentResolver.openInputStream(uri).use { stream ->
                if (stream == null) ExifInterface.ORIENTATION_NORMAL
                else ExifInterface(stream).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
            }
        }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
        val degrees = when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        if (degrees == 0f) return bitmap
        val matrix = Matrix().apply { postRotate(degrees) }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    }

    fun preprocess(input: Bitmap): Bitmap {
        if (!OpenCVLoader.initLocal()) return input
        val src = Mat(); val gray = Mat(); val contrast = Mat(); val blur = Mat()
        val edges = Mat(); val lines = Mat(); val deskewed = Mat(); val binary = Mat()
        try {
            Utils.bitmapToMat(input, src)
            Imgproc.cvtColor(src, gray, Imgproc.COLOR_RGBA2GRAY)
            val clahe = Imgproc.createCLAHE(2.2, Size(8.0, 8.0))
            clahe.apply(gray, contrast)
            Imgproc.GaussianBlur(contrast, blur, Size(3.0, 3.0), 0.0)

            // Estimate small skew angles from long near-horizontal image/table lines.
            Imgproc.Canny(blur, edges, 50.0, 150.0)
            Imgproc.HoughLinesP(edges, lines, 1.0, Math.PI / 180.0, 70, input.width * 0.25, 18.0)
            val angles = ArrayList<Double>()
            for (i in 0 until lines.rows()) {
                val row = lines.get(i, 0) ?: continue
                if (row.size >= 4) {
                    val angle = Math.toDegrees(kotlin.math.atan2(row[3] - row[1], row[2] - row[0]))
                    if (abs(angle) <= 15.0) angles.add(angle)
                }
            }
            val angle = if (angles.isNotEmpty()) angles.sorted()[angles.size / 2] else 0.0
            if (abs(angle) > 0.4) {
                val rotation = Imgproc.getRotationMatrix2D(Point(input.width / 2.0, input.height / 2.0), angle, 1.0)
                Imgproc.warpAffine(blur, deskewed, rotation, Size(input.width.toDouble(), input.height.toDouble()), Imgproc.INTER_CUBIC, Core.BORDER_REPLICATE)
                rotation.release()
            } else blur.copyTo(deskewed)
            Imgproc.adaptiveThreshold(deskewed, binary, 255.0, Imgproc.ADAPTIVE_THRESH_GAUSSIAN_C, Imgproc.THRESH_BINARY, 31, 11.0)
            return Bitmap.createBitmap(binary.cols(), binary.rows(), Bitmap.Config.ARGB_8888).also { Utils.matToBitmap(binary, it) }
        } finally {
            src.release(); gray.release(); contrast.release(); blur.release(); edges.release(); lines.release(); deskewed.release(); binary.release()
        }
    }

    fun recognize(context: Context, bitmap: Bitmap): String {
        val dataRoot = File(context.filesDir, "tesseract")
        val tessdata = File(dataRoot, "tessdata")
        if (!tessdata.exists()) tessdata.mkdirs()
        languages.forEach { lang ->
            val target = File(tessdata, "$lang.traineddata")
            if (!target.exists() || target.length() < 100_000) downloadLanguageFile(lang, target)
        }
        val api = TessBaseAPI()
        try {
            check(api.init(dataRoot.absolutePath, "ara+fra+eng")) { "تعذر تهيئة Tesseract؛ تحقق من تنزيل ملفات ara/fra/eng" }
            api.setImage(bitmap)
            return api.getUTF8Text() ?: ""
        } finally {
            api.recycle()
        }
    }

    private fun downloadLanguageFile(language: String, target: File) {
        val url = URL("https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/main/$language.traineddata")
        val connection = (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 25_000
            readTimeout = 60_000
            requestMethod = "GET"
        }
        try {
            check(connection.responseCode in 200..299) { "تعذر تنزيل ملف اللغة $language" }
            connection.inputStream.use { input -> target.outputStream().use { output -> input.copyTo(output) } }
        } finally {
            connection.disconnect()
        }
    }
}
