#!/usr/bin/env bash
set -Eeuo pipefail

# Tébessa Coordinate Mapper - Android project generator
# Run from the directory where you want the project folder to be created.

APP_DIR="${1:-TebessaMapper}"
PACKAGE="dz.tebessa.mapper"
APP_NAME="Tebessa Mapper"
IN_PLACE=0

# Use --here (or .) when running inside the target GitHub repository's Codespace.
# Existing Android project files are never overwritten in this mode.
if [[ "$APP_DIR" == "--here" || "$APP_DIR" == "." ]]; then
  APP_DIR="."
  IN_PLACE=1
  conflicts=()
  for path in settings.gradle build.gradle gradle.properties app gradle gradlew \
              .github/workflows/android.yml README_AR.md; do
    [[ -e "$path" ]] && conflicts+=("$path")
  done
  if (( ${#conflicts[@]} > 0 )); then
    printf 'ERROR: Refusing to overwrite existing project files:\n' >&2
    printf '  - %s\n' "${conflicts[@]}" >&2
    echo 'Use a clean repository, or back up/remove conflicting files first.' >&2
    exit 1
  fi
else
  if [[ -e "$APP_DIR" ]]; then
    echo "ERROR: '$APP_DIR' already exists. Choose another folder or remove it first." >&2
    exit 1
  fi
fi

mkdir -p "$APP_DIR/app/src/main/java/dz/tebessa/mapper" \
         "$APP_DIR/app/src/main/res/xml" \
         "$APP_DIR/app/src/main/assets" \
         "$APP_DIR/.github/workflows"

cat > "$APP_DIR/settings.gradle" <<'EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
    }
}
rootProject.name = "TebessaMapper"
include ':app'
EOF

cat > "$APP_DIR/build.gradle" <<'EOF'
plugins {
    id 'com.android.application' version '8.10.1' apply false
    id 'org.jetbrains.kotlin.android' version '2.1.21' apply false
}
EOF

cat > "$APP_DIR/gradle.properties" <<'EOF'
org.gradle.jvmargs=-Xmx3g -Dfile.encoding=UTF-8 -XX:+UseParallelGC
org.gradle.parallel=true
org.gradle.caching=true
android.useAndroidX=true
kotlin.code.style=official
android.nonTransitiveRClass=true
EOF

cat > "$APP_DIR/app/build.gradle" <<'EOF'
plugins {
    id 'com.android.application'
    id 'org.jetbrains.kotlin.android'
}

android {
    namespace 'dz.tebessa.mapper'
    compileSdk 36

    defaultConfig {
        applicationId 'dz.tebessa.mapper'
        minSdk 26
        targetSdk 35
        versionCode 1
        versionName '0.1.0'

        // Reduces native library size. Most modern Android phones are arm64.
        ndk { abiFilters 'arm64-v8a', 'armeabi-v7a' }
    }

    buildTypes {
        debug { minifyEnabled false }
        release {
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile(' proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }

    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = '17' }
    packaging {
        resources {
            excludes += ['/META-INF/{AL2.0,LGPL2.1}', '/META-INF/DEPENDENCIES']
        }
    }
}

dependencies {
    implementation 'androidx.core:core-ktx:1.16.0'
    implementation 'androidx.appcompat:appcompat:1.7.1'
    implementation 'androidx.activity:activity-ktx:1.10.1'
    implementation 'androidx.exifinterface:exifinterface:1.4.1'

    // MapLibre Native Android
    implementation 'org.maplibre.gl:android-sdk:11.11.0'

    // OpenCV Android AAR from Maven Central
    implementation 'org.opencv:opencv:4.13.0'

    // Tesseract 5.x Android wrapper. Language data is downloaded on first OCR use.
    implementation 'cz.adaptech.tesseract4android:tesseract4android:4.9.0'
}
EOF

# Fix the default proguard file path to Android's actual filename.
sed -i "s/getDefaultProguardFile(' proguard-android-optimize.txt')/getDefaultProguardFile('proguard-android-optimize.txt')/" "$APP_DIR/app/build.gradle"

cat > "$APP_DIR/app/proguard-rules.pro" <<'EOF'
-keep class cz.adaptech.tesseract4android.** { *; }
-keep class org.opencv.** { *; }
-keepclasseswithmembernames class * { native <methods>; }
EOF

cat > "$APP_DIR/app/src/main/AndroidManifest.xml" <<'EOF'
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
    <uses-feature android:name="android.hardware.location.gps" android:required="false" />
    <uses-feature android:name="android.hardware.camera" android:required="false" />

    <application
        android:allowBackup="true"
        android:label="Tebessa Mapper"
        android:supportsRtl="true"
        android:theme="@style/AppTheme"
        android:usesCleartextTraffic="false">
        <activity
            android:name=".MainActivity"
            android:configChanges="keyboard|keyboardHidden|orientation|screenSize"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
        <provider
            android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.fileprovider"
            android:exported="false"
            android:grantUriPermissions="true">
            <meta-data
                android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/file_paths" />
        </provider>
    </application>
</manifest>
EOF

mkdir -p "$APP_DIR/app/src/main/res/values"
cat > "$APP_DIR/app/src/main/res/values/styles.xml" <<'EOF'
<resources>
    <style name="AppTheme" parent="Theme.AppCompat.Light.NoActionBar">
        <item name="android:fontFamily">sans</item>
        <item name="android:windowLightStatusBar">true</item>
        <item name="android:statusBarColor">#FFFFFF</item>
        <item name="android:navigationBarColor">#FFFFFF</item>
        <item name="android:colorAccent">#176B55</item>
    </style>
</resources>
EOF

cat > "$APP_DIR/app/src/main/res/xml/file_paths.xml" <<'EOF'
<paths xmlns:android="http://schemas.android.com/apk/res/android">
    <cache-path name="camera_images" path="." />
</paths>
EOF

cat > "$APP_DIR/app/src/main/assets/README_TEBESSA_BOUNDARY.txt" <<'EOF'
ضع ملف حدود ولاية تبسة الرسمي بصيغة KML هنا لاحقاً، وسمّه:
tebessa_boundary.kml
المسار: app/src/main/assets/tebessa_boundary.kml
سيحاول التطبيق قراءته عند التشغيل وضبط إطار الخريطة عليه. بدون هذا الملف يعرض مركز مدينة تبسة بتقريب إقليمي تقريبي.
EOF

cat > "$APP_DIR/app/src/main/java/dz/tebessa/mapper/GeoModels.kt" <<'EOF'
package dz.tebessa.mapper

data class GeoPoint(val lat: Double, val lon: Double) {
    fun isValid(): Boolean = lat.isFinite() && lon.isFinite() && lat in -90.0..90.0 && lon in -180.0..180.0
}
EOF

cat > "$APP_DIR/app/src/main/java/dz/tebessa/mapper/CoordinateParser.kt" <<'EOF'
package dz.tebessa.mapper

import kotlin.math.*

/** Extracts decimal degrees, DMS, and UTM coordinates from OCR text. */
object CoordinateParser {
    private val dmsPair = Regex(
        """(?i)(\d{1,2})\s*[°º]\s*(\d{1,2})\s*['′’]?\s*(\d+(?:[.,]\d+)?)?\s*["″]?\s*([NS])\s*[,; ]+\s*(\d{1,3})\s*[°º]\s*(\d{1,2})\s*['′’]?\s*(\d+(?:[.,]\d+)?)?\s*["″]?\s*([EW])"""
    )
    private val utmPair = Regex(
        """(?i)\b(?:UTM\s*)?(\d{1,2})\s*([C-HJ-NP-X])\s*[,; ]+\s*(\d{5,7}(?:[.,]\d+)?)\s*[,; ]+\s*(\d{6,8}(?:[.,]\d+)?)\b"""
    )
    private val utmHemisphere = Regex(
        """(?i)\b(?:UTM\s*)?(\d{1,2})\s*([NS])\s+([0-9]{5,7}(?:[.,]\d+)?)\s+([0-9]{6,8}(?:[.,]\d+)?)\b"""
    )
    private val decimalPair = Regex(
        """(?i)(?<![\d])([+-]?\d{1,2}(?:[.,]\d+)?)\s*([NS])?\s*(?:[,;]|\s+)\s*([+-]?\d{1,3}(?:[.,]\d+)?)\s*([EW])?(?![\d])"""
    )
    private val xyPair = Regex(
        """(?i)\bX\s*[:=]?\s*([+-]?\d{1,3}(?:[.,]\d+)?)\s*[,;\s]+\s*Y\s*[:=]?\s*([+-]?\d{1,2}(?:[.,]\d+)?)\b"""
    )

    fun parse(rawText: String): List<GeoPoint> {
        val text = rawText
            .replace('٫', '.')
            .replace('،', ',')
            .replace('−', '-')
            .replace('\u00A0', ' ')
        val found = mutableListOf<GeoPoint>()
        val hasXYColumnHeader = text.lines().any { header ->
            Regex("(?i)\\bX\\b.*\\bY\\b").containsMatchIn(header) && !header.contains('=')
        }

        for (rawLine in text.lines()) {
            val line = rawLine.trim()
            if (line.isEmpty()) continue
            var consumed = false

            // Explicit GIS columns convention: X = easting/longitude, Y = northing/latitude.
            xyPair.findAll(line).forEach { m ->
                val x = number(m.groupValues[1])
                val y = number(m.groupValues[2])
                if (abs(x) <= 180.0 && abs(y) <= 90.0) found.add(GeoPoint(y, x))
                consumed = true
            }
            if (consumed) continue

            utmPair.findAll(line).forEach { m ->
                val zone = m.groupValues[1].toIntOrNull() ?: return@forEach
                val band = m.groupValues[2].uppercase().firstOrNull() ?: return@forEach
                val easting = number(m.groupValues[3])
                val northing = number(m.groupValues[4])
                // UTM latitude-band letters C..M are south of the equator; N..X are north.
                utmToWgs84(zone, band >= 'N', easting, northing)?.let(found::add)
                consumed = true
            }
            if (consumed) continue

            utmHemisphere.findAll(line).forEach { m ->
                val zone = m.groupValues[1].toIntOrNull() ?: return@forEach
                val hemiOrBand = m.groupValues[2].uppercase().firstOrNull() ?: return@forEach
                val easting = number(m.groupValues[3])
                val northing = number(m.groupValues[4])
                // For Algeria, a single letter after a zone is interpreted as a UTM latitude band.
                // Thus 31S means zone 31 / band S (northern hemisphere), not the South Pole.
                val north = hemiOrBand >= 'N'
                utmToWgs84(zone, north, easting, northing)?.let(found::add)
                consumed = true
            }
            if (consumed) continue

            dmsPair.findAll(line).forEach { m ->
                val lat = dms(m.groupValues[1], m.groupValues[2], m.groupValues[3], m.groupValues[4])
                val lon = dms(m.groupValues[5], m.groupValues[6], m.groupValues[7], m.groupValues[8])
                if (lat != null && lon != null) found.add(GeoPoint(lat, lon))
                consumed = true
            }
            if (consumed) continue

            decimalPair.findAll(line).forEach { m ->
                var first = number(m.groupValues[1])
                var second = number(m.groupValues[3])
                val firstDir = m.groupValues[2].uppercase()
                val secondDir = m.groupValues[4].uppercase()
                if (firstDir == "S") first = -abs(first)
                if (firstDir == "N") first = abs(first)
                if (secondDir == "W") second = -abs(second)
                if (secondDir == "E") second = abs(second)
                // Default is the stated latitude, longitude order. If the OCR clearly saw
                // an X/Y table header, use the GIS convention X=longitude, Y=latitude.
                val p = if (firstDir.isBlank() && secondDir.isBlank() && hasXYColumnHeader)
                    GeoPoint(second, first) else GeoPoint(first, second)
                if (p.isValid()) found.add(p)
            }
        }

        // Some OCR engines merge all coordinate text into one line: retry on the full text.
        if (found.isEmpty()) {
            dmsPair.findAll(text).forEach { m ->
                val lat = dms(m.groupValues[1], m.groupValues[2], m.groupValues[3], m.groupValues[4])
                val lon = dms(m.groupValues[5], m.groupValues[6], m.groupValues[7], m.groupValues[8])
                if (lat != null && lon != null) found.add(GeoPoint(lat, lon))
            }
            if (found.isEmpty()) {
                decimalPair.findAll(text).forEach { m ->
                    val lat = number(m.groupValues[1]); val lon = number(m.groupValues[3])
                    val p = GeoPoint(lat, lon)
                    if (p.isValid()) found.add(p)
                }
            }
        }

        return found.filter { it.isValid() }
            .distinctBy { "${"%.6f".format(java.util.Locale.US, it.lat)},${"%.6f".format(java.util.Locale.US, it.lon)}" }
    }

    private fun number(s: String): Double = s.replace(',', '.').toDoubleOrNull() ?: Double.NaN

    private fun dms(degText: String, minText: String, secText: String, direction: String): Double? {
        val deg = number(degText); val min = number(minText)
        val sec = if (secText.isBlank()) 0.0 else number(secText)
        if (!deg.isFinite() || !min.isFinite() || !sec.isFinite() || min !in 0.0..<60.0 || sec !in 0.0..<60.0) return null
        var value = abs(deg) + min / 60.0 + sec / 3600.0
        if (direction.equals("S", true) || direction.equals("W", true)) value = -value
        return value
    }

    /** WGS84 inverse UTM conversion. */
    private fun utmToWgs84(zone: Int, northernHemisphere: Boolean, easting: Double, northing: Double): GeoPoint? {
        if (zone !in 1..60 || easting !in 100_000.0..900_000.0 || northing !in 0.0..10_000_000.0) return null
        val a = 6378137.0
        val eccSquared = 0.00669438
        val eccPrimeSquared = eccSquared / (1.0 - eccSquared)
        val k0 = 0.9996
        val x = easting - 500000.0
        var y = northing
        if (!northernHemisphere) y -= 10000000.0
        val longOrigin = (zone - 1) * 6 - 180 + 3
        val m = y / k0
        val mu = m / (a * (1 - eccSquared / 4 - 3 * eccSquared.pow(2) / 64 - 5 * eccSquared.pow(3) / 256))
        val e1 = (1 - sqrt(1 - eccSquared)) / (1 + sqrt(1 - eccSquared))
        val j1 = 3 * e1 / 2 - 27 * e1.pow(3) / 32
        val j2 = 21 * e1.pow(2) / 16 - 55 * e1.pow(4) / 32
        val j3 = 151 * e1.pow(3) / 96
        val j4 = 1097 * e1.pow(4) / 512
        val fp = mu + j1 * sin(2 * mu) + j2 * sin(4 * mu) + j3 * sin(6 * mu) + j4 * sin(8 * mu)
        val sinFp = sin(fp); val cosFp = cos(fp); val tanFp = tan(fp)
        val c1 = eccPrimeSquared * cosFp.pow(2)
        val t1 = tanFp.pow(2)
        val n1 = a / sqrt(1 - eccSquared * sinFp.pow(2))
        val r1 = a * (1 - eccSquared) / (1 - eccSquared * sinFp.pow(2)).pow(1.5)
        val d = x / (n1 * k0)
        val lat = fp - (n1 * tanFp / r1) * (d.pow(2) / 2 - (5 + 3 * t1 + 10 * c1 - 4 * c1.pow(2) - 9 * eccPrimeSquared) * d.pow(4) / 24 + (61 + 90 * t1 + 298 * c1 + 45 * t1.pow(2) - 252 * eccPrimeSquared - 3 * c1.pow(2)) * d.pow(6) / 720)
        val lon = Math.toRadians(longOrigin.toDouble()) + (d - (1 + 2 * t1 + c1) * d.pow(3) / 6 + (5 - 2 * c1 + 28 * t1 - 3 * c1.pow(2) + 8 * eccPrimeSquared + 24 * t1.pow(2)) * d.pow(5) / 120) / cosFp
        return GeoPoint(Math.toDegrees(lat), Math.toDegrees(lon)).takeIf { it.isValid() }
    }
}
EOF

cat > "$APP_DIR/app/src/main/java/dz/tebessa/mapper/ImageOcr.kt" <<'EOF'
package dz.tebessa.mapper

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import cz.adaptech.tesseract4android.TessBaseAPI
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
EOF

cat > "$APP_DIR/app/src/main/java/dz/tebessa/mapper/KmlRepository.kt" <<'EOF'
package dz.tebessa.mapper

import org.json.JSONArray
import org.json.JSONObject
import org.w3c.dom.Document
import org.w3c.dom.Element
import org.w3c.dom.Node
import kotlin.math.abs
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.Locale
import javax.xml.parsers.DocumentBuilderFactory
import javax.xml.transform.OutputKeys
import javax.xml.transform.TransformerFactory
import javax.xml.transform.dom.DOMSource
import javax.xml.transform.stream.StreamResult

/** KML XML DOM reader/writer. Existing Placemark nodes are retained. */
object KmlRepository {
    private const val KML_NS = "http://www.opengis.net/kml/2.2"

    fun toGeoJson(bytes: ByteArray): String {
        val doc = parse(bytes)
        val features = JSONArray()
        val placemarks = doc.getElementsByTagNameNS("*", "Placemark")
        for (i in 0 until placemarks.length) {
            val pm = placemarks.item(i) as? Element ?: continue
            val name = firstText(pm, "name") ?: "KML"
            val polygon = descendants(pm, "Polygon").item(0) as? Element
            val line = descendants(pm, "LineString").item(0) as? Element
            val point = descendants(pm, "Point").item(0) as? Element
            val geometry: JSONObject? = when {
                polygon != null -> {
                    val rings = JSONArray()
                    val outer = descendants(polygon, "outerBoundaryIs").item(0) as? Element
                    val outerCoords = outer?.let { descendants(it, "coordinates").item(0)?.textContent }
                    val outerArray = coordinateArray(outerCoords)
                    if (outerArray.length() >= 4) {
                        rings.put(outerArray)
                        val inner = descendants(polygon, "innerBoundaryIs")
                        for (j in 0 until inner.length) {
                            val node = inner.item(j) as? Element ?: continue
                            val arr = coordinateArray(descendants(node, "coordinates").item(0)?.textContent)
                            if (arr.length() >= 4) rings.put(arr)
                        }
                        JSONObject().put("type", "Polygon").put("coordinates", rings)
                    } else null
                }
                line != null -> {
                    val arr = coordinateArray(descendants(line, "coordinates").item(0)?.textContent)
                    if (arr.length() >= 2) JSONObject().put("type", "LineString").put("coordinates", arr) else null
                }
                point != null -> {
                    val arr = coordinateArray(descendants(point, "coordinates").item(0)?.textContent)
                    if (arr.length() >= 1) JSONObject().put("type", "Point").put("coordinates", arr.getJSONArray(0)) else null
                }
                else -> null
            }
            if (geometry != null) {
                features.put(JSONObject().put("type", "Feature")
                    .put("properties", JSONObject().put("name", name))
                    .put("geometry", geometry))
            }
        }
        return JSONObject().put("type", "FeatureCollection").put("features", features).toString()
    }

    fun appendPolygon(bytes: ByteArray, name: String, points: List<GeoPoint>): ByteArray =
        appendGeometry(bytes, name, points, polygon = true)

    fun appendTrack(bytes: ByteArray, name: String, points: List<GeoPoint>): ByteArray =
        appendGeometry(bytes, name, points, polygon = false)

    private fun appendGeometry(bytes: ByteArray, name: String, points: List<GeoPoint>, polygon: Boolean): ByteArray {
        require(points.size >= if (polygon) 3 else 2) { "عدد النقاط غير كافٍ" }
        val doc = parse(bytes)
        val ns = doc.documentElement.namespaceURI ?: KML_NS
        var container = doc.getElementsByTagNameNS("*", "Document").item(0) as? Element
        if (container == null) {
            container = doc.createElementNS(ns, "Document")
            if (localName(doc.documentElement) == "kml") doc.documentElement.appendChild(container)
            else {
                val root = doc.createElementNS(ns, "kml")
                doc.replaceChild(root, doc.documentElement)
                root.appendChild(container)
            }
        }

        val placemark = doc.createElementNS(ns, "Placemark")
        val nameNode = doc.createElementNS(ns, "name")
        nameNode.appendChild(doc.createTextNode(name))
        placemark.appendChild(nameNode)
        val style = doc.createElementNS(ns, "Style")
        val lineStyle = doc.createElementNS(ns, "LineStyle")
        val color = doc.createElementNS(ns, "color")
        color.appendChild(doc.createTextNode("ff00a5ff"))
        val width = doc.createElementNS(ns, "width")
        width.appendChild(doc.createTextNode("3"))
        lineStyle.appendChild(color); lineStyle.appendChild(width); style.appendChild(lineStyle)
        if (polygon) {
            val polyStyle = doc.createElementNS(ns, "PolyStyle")
            val fill = doc.createElementNS(ns, "color")
            fill.appendChild(doc.createTextNode("5500a5ff"))
            polyStyle.appendChild(fill); style.appendChild(polyStyle)
        }
        placemark.appendChild(style)

        val geometry = if (polygon) doc.createElementNS(ns, "Polygon") else doc.createElementNS(ns, "LineString")
        val coordinateText = buildString {
            val closed = if (polygon && points.first() != points.last()) points + points.first() else points
            closed.forEach { p -> append(String.format(Locale.US, "%.8f,%.8f,0 ", p.lon, p.lat)) }
        }.trim()
        if (polygon) {
            val outer = doc.createElementNS(ns, "outerBoundaryIs")
            val ring = doc.createElementNS(ns, "LinearRing")
            val coords = doc.createElementNS(ns, "coordinates")
            coords.appendChild(doc.createTextNode(coordinateText))
            ring.appendChild(coords); outer.appendChild(ring); geometry.appendChild(outer)
        } else {
            val coords = doc.createElementNS(ns, "coordinates")
            coords.appendChild(doc.createTextNode(coordinateText)); geometry.appendChild(coords)
        }
        placemark.appendChild(geometry)
        container.appendChild(placemark)

        val output = ByteArrayOutputStream()
        val transformer = TransformerFactory.newInstance().newTransformer().apply {
            setOutputProperty(OutputKeys.ENCODING, "UTF-8")
            setOutputProperty(OutputKeys.INDENT, "yes")
            setOutputProperty(OutputKeys.OMIT_XML_DECLARATION, "no")
        }
        transformer.transform(DOMSource(doc), StreamResult(output))
        return output.toByteArray()
    }

    private fun parse(bytes: ByteArray): Document {
        val factory = DocumentBuilderFactory.newInstance().apply {
            isNamespaceAware = true
            setFeature("http://apache.org/xml/features/disallow-doctype-decl", true)
            setFeature("http://xml.org/sax/features/external-general-entities", false)
            setFeature("http://xml.org/sax/features/external-parameter-entities", false)
            setExpandEntityReferences(false)
        }
        return factory.newDocumentBuilder().parse(ByteArrayInputStream(bytes))
    }

    private fun descendants(element: Element, name: String) = element.getElementsByTagNameNS("*", name)
    private fun firstText(element: Element, name: String): String? = descendants(element, name).item(0)?.textContent?.trim()?.takeIf { it.isNotEmpty() }
    private fun localName(node: Node): String = node.localName ?: node.nodeName.substringAfter(':')

    private fun coordinateArray(raw: String?): JSONArray {
        val result = JSONArray()
        raw.orEmpty().trim().split(Regex("\\s+")).forEach { token ->
            val parts = token.split(',')
            if (parts.size >= 2) {
                val lon = parts[0].toDoubleOrNull(); val lat = parts[1].toDoubleOrNull()
                if (lon != null && lat != null && abs(lon) <= 180 && abs(lat) <= 90) {
                    result.put(JSONArray().put(lon).put(lat))
                }
            }
        }
        return result
    }
}
EOF

cat > "$APP_DIR/app/src/main/java/dz/tebessa/mapper/MainActivity.kt" <<'EOF'
package dz.tebessa.mapper

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import org.json.JSONArray
import org.json.JSONObject
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.BackgroundLayer
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.PropertyFactory.circleColor
import org.maplibre.android.style.layers.PropertyFactory.circleRadius
import org.maplibre.android.style.layers.PropertyFactory.fillColor
import org.maplibre.android.style.layers.PropertyFactory.fillOpacity
import org.maplibre.android.style.layers.PropertyFactory.lineColor
import org.maplibre.android.style.layers.PropertyFactory.lineWidth
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.android.style.sources.RasterSource
import java.io.File
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.abs

class MainActivity : AppCompatActivity(), LocationListener {
    private lateinit var mapView: MapView
    private var map: MapLibreMap? = null
    private var currentStyle: Style? = null
    private var importedGeoJson: String? = null
    private lateinit var statusText: TextView
    private lateinit var gpsButton: Button
    private lateinit var saveButton: Button
    private lateinit var reviewButton: Button
    private val executor = Executors.newSingleThreadExecutor()
    private val preferences by lazy { getSharedPreferences("tebessa_mapper", Context.MODE_PRIVATE) }
    private val locationManager by lazy { getSystemService(LOCATION_SERVICE) as LocationManager }

    private var draftPoints: List<GeoPoint> = emptyList()
    private var currentKmlUri: Uri? = null
    private var pendingKmlAction: String = "IMPORT"
    private var pendingPolygonName: String? = null
    private var cameraUri: Uri? = null
    private val gpsTrack = mutableListOf<GeoPoint>()
    private var tracking = false

    private val imagePicker = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri?.let {
            runCatching { contentResolver.takePersistableUriPermission(it, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            processImage(it)
        }
    }
    private val kmlPicker = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            runCatching {
                contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            currentKmlUri = uri
            preferences.edit().putString("last_kml_uri", uri.toString()).apply()
            when (pendingKmlAction) {
                "SAVE" -> {
                    val name = pendingPolygonName ?: "مضلع جديد"
                    savePolygonTo(uri, name)
                    pendingPolygonName = null
                }
                "SAVE_TRACK" -> saveTrackTo(uri)
                else -> importKml(uri)
            }
        }
    }
    private val cameraLauncher = registerForActivityResult(ActivityResultContracts.TakePicture()) { success ->
        if (success && cameraUri != null) processImage(cameraUri!!)
    }
    private val locationPermission = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { grants ->
        val granted = grants[Manifest.permission.ACCESS_FINE_LOCATION] == true || grants[Manifest.permission.ACCESS_COARSE_LOCATION] == true
        if (granted) startTracking() else toast("يلزم السماح بالموقع لاستخدام GPS")
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.WHITE
        window.navigationBarColor = Color.WHITE
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR

        currentKmlUri = preferences.getString("last_kml_uri", null)?.let(Uri::parse)
        buildMapAndControls(savedInstanceState)
    }

    private fun buildMapAndControls(savedInstanceState: Bundle?) {
        MapLibre.getInstance(this)
        val root = FrameLayout(this)
        root.layoutDirection = View.LAYOUT_DIRECTION_RTL
        mapView = MapView(this)
        root.addView(mapView, FrameLayout.LayoutParams(-1, -1))
        mapView.onCreate(savedInstanceState)
        mapView.getMapAsync { mapInstance ->
            map = mapInstance
            mapInstance.setStyle(Style.Builder().fromUri(HYBRID_REFERENCE_STYLE)) { style ->
                currentStyle = style
                addSatelliteRaster(style)
                addDraftLayers(style)
                addImportedLayers(style)
                addTrackLayers(style)
                importedGeoJson?.let(::renderImported)
                renderDraft()
                renderTrack()
                mapInstance.moveCamera(CameraUpdateFactory.newLatLngZoom(LatLng(35.40417, 8.12417), 7.8))
                loadBundledBoundaryIfAvailable()
            }
        }

        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = roundedBackground(Color.WHITE, 220)
        }
        val importButton = makeButton("استيراد KML") { chooseKml("IMPORT") }
        gpsButton = makeButton("📍 تحديد الموقع") { toggleTracking() }
        top.addView(importButton, LinearLayout.LayoutParams(0, dp(48), 1f).apply { marginEnd = dp(6) })
        top.addView(gpsButton, LinearLayout.LayoutParams(0, dp(48), 1f).apply { marginStart = dp(6) })
        root.addView(top, FrameLayout.LayoutParams(-1, -2, Gravity.TOP or Gravity.CENTER_HORIZONTAL).apply {
            setMargins(dp(8), dp(26), dp(8), 0)
        })

        val bottom = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.START
            setPadding(dp(10), dp(10), dp(10), dp(10))
            background = roundedBackground(Color.WHITE, 230)
        }
        val photoButton = makeButton("＋ صورة / كاميرا") { showImageChoices() }
        saveButton = makeButton("💾 حفظ المضلع") { showSaveDialog() }
        reviewButton = makeButton("✎ مراجعة الإحداثيات") { showReviewDialog() }
        statusText = TextView(this).apply {
            text = "ولاية تبسة — جاهز"
            textSize = 13f
            setTextColor(Color.DKGRAY)
            setPadding(dp(8), dp(5), dp(8), dp(5))
        }
        bottom.addView(photoButton, LinearLayout.LayoutParams(dp(190), dp(48)))
        bottom.addView(saveButton, LinearLayout.LayoutParams(dp(190), dp(46)).apply { topMargin = dp(6) })
        bottom.addView(reviewButton, LinearLayout.LayoutParams(dp(190), dp(46)).apply { topMargin = dp(6) })
        bottom.addView(statusText, LinearLayout.LayoutParams(dp(260), -2).apply { topMargin = dp(4) })
        root.addView(bottom, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.START).apply {
            setMargins(dp(10), 0, 0, dp(28))
        })

        val attribution = TextView(this).apply {
            text = "© Esri — Sources: Esri, Maxar, GIS User Community  |  MapLibre"
            textSize = 10f
            setTextColor(Color.WHITE)
            setBackgroundColor(0x99000000.toInt())
            setPadding(dp(5), dp(3), dp(5), dp(3))
        }
        root.addView(attribution, FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM or Gravity.END).apply {
            setMargins(0, 0, dp(6), dp(6))
        })
        setContentView(root)
        updateActionButtons()
    }

    private fun addSatelliteRaster(style: Style) {
        runCatching {
            val sourceId = "esri-imagery-source"
            if (style.getSource(sourceId) == null) {
                style.addSource(RasterSource(sourceId,
                    "https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}", 256))
                val raster = org.maplibre.android.style.layers.RasterLayer("esri-imagery-layer", sourceId)
                val below = style.layers.firstOrNull { it !is BackgroundLayer }?.id
                if (below != null) style.addLayerBelow(raster, below) else style.addLayer(raster)
            }
        }.onFailure { toast("تعذر تهيئة صور Esri: ${it.message}") }
    }

    private fun addDraftLayers(style: Style) {
        if (style.getSource("draft-source") == null) style.addSource(GeoJsonSource("draft-source", emptyFeatureCollection()))
        if (style.getLayer("draft-fill") == null) style.addLayer(FillLayer("draft-fill", "draft-source").withProperties(fillColor("#ff9800"), fillOpacity(0.28f)))
        if (style.getLayer("draft-line") == null) style.addLayer(LineLayer("draft-line", "draft-source").withProperties(lineColor("#e65100"), lineWidth(3.5f)))
        if (style.getLayer("draft-points") == null) style.addLayer(CircleLayer("draft-points", "draft-source").withProperties(circleColor("#d50000"), circleRadius(6f)))
    }

    private fun addImportedLayers(style: Style) {
        if (style.getSource("import-source") == null) style.addSource(GeoJsonSource("import-source", emptyFeatureCollection()))
        if (style.getLayer("import-fill") == null) style.addLayer(FillLayer("import-fill", "import-source").withProperties(fillColor("#1976d2"), fillOpacity(0.18f)))
        if (style.getLayer("import-line") == null) style.addLayer(LineLayer("import-line", "import-source").withProperties(lineColor("#1565c0"), lineWidth(2.5f)))
        if (style.getLayer("import-points") == null) style.addLayer(CircleLayer("import-points", "import-source").withProperties(circleColor("#1565c0"), circleRadius(4f)))
    }

    private fun addTrackLayers(style: Style) {
        if (style.getSource("track-source") == null) style.addSource(GeoJsonSource("track-source", emptyFeatureCollection()))
        if (style.getLayer("track-line") == null) style.addLayer(LineLayer("track-line", "track-source").withProperties(lineColor("#00c853"), lineWidth(4f)))
        if (style.getLayer("track-position") == null) style.addLayer(CircleLayer("track-position", "track-source").withProperties(circleColor("#00c853"), circleRadius(7f)))
    }

    private fun renderDraft() {
        val style = currentStyle ?: return
        val features = JSONArray()
        draftPoints.forEach { p -> features.put(feature("Point", JSONArray().put(p.lon).put(p.lat), "coordinate")) }
        if (draftPoints.size >= 2) {
            val line = JSONArray(); draftPoints.forEach { line.put(JSONArray().put(it.lon).put(it.lat)) }
            features.put(feature("LineString", line, "draft-line"))
        }
        if (draftPoints.size >= 3) {
            val ring = JSONArray(); draftPoints.forEach { ring.put(JSONArray().put(it.lon).put(it.lat)) }
            if (draftPoints.first() != draftPoints.last()) ring.put(JSONArray().put(draftPoints.first().lon).put(draftPoints.first().lat))
            features.put(feature("Polygon", JSONArray().put(ring), "draft-polygon"))
        }
        (style.getSourceAs<GeoJsonSource>("draft-source"))?.setGeoJson(JSONObject().put("type", "FeatureCollection").put("features", features).toString())
        updateStatus()
        updateActionButtons()
        if (draftPoints.isNotEmpty()) {
            val lat = draftPoints.map { it.lat }.average(); val lon = draftPoints.map { it.lon }.average()
            map?.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(lat, lon), if (draftPoints.size == 1) 15.0 else 12.0))
        }
    }

    private fun renderImported(geoJson: String) {
        importedGeoJson = geoJson
        val style = currentStyle ?: return
        (style.getSourceAs<GeoJsonSource>("import-source"))?.setGeoJson(geoJson)
    }

    private fun renderTrack() {
        val style = currentStyle ?: return
        val features = JSONArray()
        if (gpsTrack.size >= 2) {
            val coords = JSONArray(); gpsTrack.forEach { coords.put(JSONArray().put(it.lon).put(it.lat)) }
            features.put(feature("LineString", coords, "gps-track"))
        }
        gpsTrack.lastOrNull()?.let { p -> features.put(feature("Point", JSONArray().put(p.lon).put(p.lat), "gps-current-position")) }
        (style.getSourceAs<GeoJsonSource>("track-source"))?.setGeoJson(JSONObject().put("type", "FeatureCollection").put("features", features).toString())
    }

    private fun feature(type: String, coordinates: JSONArray, name: String): JSONObject = JSONObject()
        .put("type", "Feature")
        .put("properties", JSONObject().put("name", name))
        .put("geometry", JSONObject().put("type", type).put("coordinates", coordinates))

    private fun emptyFeatureCollection() = "{\"type\":\"FeatureCollection\",\"features\":[]}"

    private fun loadBundledBoundaryIfAvailable() {
        executor.execute {
            val bytes = runCatching { assets.open("tebessa_boundary.kml").use { it.readBytes() } }.getOrNull() ?: return@execute
            val geo = runCatching { KmlRepository.toGeoJson(bytes) }.getOrNull() ?: return@execute
            runOnUiThread {
                renderImported(geo)
                zoomToGeoJson(geo)
            }
        }
    }

    private fun zoomToGeoJson(geoJson: String) {
        runCatching {
            val root = JSONObject(geoJson)
            val features = root.optJSONArray("features") ?: JSONArray()
            val coordinates = mutableListOf<Pair<Double, Double>>()
            fun walk(value: Any?) {
                when (value) {
                    is JSONArray -> {
                        if (value.length() >= 2 && value.opt(0) is Number && value.opt(1) is Number) {
                            coordinates.add((value.getDouble(1)) to (value.getDouble(0)))
                        } else for (i in 0 until value.length()) walk(value.opt(i))
                    }
                }
            }
            for (i in 0 until features.length()) {
                walk(features.getJSONObject(i).optJSONObject("geometry")?.opt("coordinates"))
            }
            if (coordinates.isEmpty()) return
            val south = coordinates.minOf { it.first }; val north = coordinates.maxOf { it.first }
            val west = coordinates.minOf { it.second }; val east = coordinates.maxOf { it.second }
            val center = LatLng((south + north) / 2.0, (west + east) / 2.0)
            val lonSpan = (east - west).coerceAtLeast(0.01)
            val latSpan = (north - south).coerceAtLeast(0.01)
            val usableWidth = (resources.displayMetrics.widthPixels * 0.78).coerceAtLeast(320.0)
            val usableHeight = (resources.displayMetrics.heightPixels * 0.72).coerceAtLeast(320.0)
            val zx = kotlin.math.ln(usableWidth * 360.0 / (256.0 * lonSpan)) / kotlin.math.ln(2.0)
            val zy = kotlin.math.ln(usableHeight * 180.0 / (256.0 * latSpan)) / kotlin.math.ln(2.0)
            val zoom = (minOf(zx, zy) - 0.3).coerceIn(5.5, 15.5)
            map?.animateCamera(CameraUpdateFactory.newLatLngZoom(center, zoom.toDouble()))
        }
    }

    private fun showImageChoices() {
        AlertDialog.Builder(this)
            .setTitle("إضافة الإحداثيات من صورة")
            .setItems(arrayOf("التقاط صورة بالكاميرا", "اختيار صورة من الهاتف")) { _, which ->
                if (which == 0) takePhoto() else imagePicker.launch(arrayOf("image/*"))
            }.show()
    }

    private fun takePhoto() {
        val file = File(cacheDir, "coordinate_${System.currentTimeMillis()}.jpg")
        cameraUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        cameraLauncher.launch(cameraUri!!)
    }

    private fun processImage(uri: Uri) {
        statusText.text = "جارٍ تحسين الصورة وقراءة الإحداثيات..."
        saveButton.isEnabled = false; reviewButton.isEnabled = false
        executor.execute {
            val outcome = runCatching {
                val image = ImageOcr.decodeAndCorrectOrientation(this, uri)
                val processed = ImageOcr.preprocess(image)
                try {
                    val ocrText = ImageOcr.recognize(this, processed)
                    Pair(CoordinateParser.parse(ocrText), ocrText)
                } finally {
                    if (processed !== image) processed.recycle()
                    image.recycle()
                }
            }
            runOnUiThread {
                outcome.onSuccess { (points, raw) ->
                    draftPoints = points
                    renderDraft()
                    if (points.isEmpty()) {
                        statusText.text = "لم أتعرف على إحداثيات واضحة؛ افتح المراجعة أو جرّب صورة أوضح."
                        AlertDialog.Builder(this).setTitle("نتيجة OCR").setMessage(raw.take(3500).ifBlank { "لم يتم استخراج نص." })
                            .setPositiveButton("حسناً", null).show()
                    } else {
                        toast("تم استخراج ${points.size} نقطة وإسقاطها على الخريطة")
                    }
                }.onFailure { error ->
                    statusText.text = "فشل التحليل: ${error.message}"
                    AlertDialog.Builder(this).setTitle("تعذر تحليل الصورة").setMessage(error.message ?: "خطأ غير معروف")
                        .setPositiveButton("حسناً", null).show()
                }
                updateActionButtons()
            }
        }
    }

    private fun showReviewDialog() {
        if (draftPoints.isEmpty()) { toast("لا توجد إحداثيات لمراجعتها"); return }
        val editor = EditText(this).apply {
            setText(draftPoints.joinToString("\n") { p ->
                "X=${String.format(Locale.US, "%.7f", p.lon)} Y=${String.format(Locale.US, "%.7f", p.lat)}"
            })
            minLines = 4; textSize = 15f; gravity = Gravity.TOP or Gravity.START
            setPadding(dp(12), dp(12), dp(12), dp(12))
            hint = "كل سطر نقطة: X=خط الطول Y=خط العرض"
        }
        AlertDialog.Builder(this)
            .setTitle("مراجعة الإحداثيات وتعديلها")
            .setMessage("X = Longitude، و Y = Latitude. أضف أو احذف الأسطر ثم أعد الإسقاط.")
            .setView(editor)
            .setPositiveButton("إعادة الإسقاط") { _, _ ->
                val updated = CoordinateParser.parse(editor.text.toString())
                if (updated.isEmpty()) toast("لم أستطع قراءة الإحداثيات؛ تحقق من X وY")
                else { draftPoints = updated; renderDraft(); toast("أعيد إسقاط ${updated.size} نقطة") }
            }
            .setNegativeButton("إلغاء الكل") { _, _ ->
                draftPoints = emptyList(); renderDraft(); toast("تم إلغاء المسودة")
            }
            .setNeutralButton("إغلاق", null)
            .show()
    }

    private fun showSaveDialog() {
        if (draftPoints.size < 3) {
            toast(if (draftPoints.size == 1) "هذه نقطة واحدة وليست مضلعاً؛ لن تُحسب مساحة." else "يلزم ثلاث نقاط على الأقل لحفظ مضلع.")
            return
        }
        val nameInput = EditText(this).apply { hint = "اسم المضلع"; setText("مضلع ${System.currentTimeMillis() % 10000}") }
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding(dp(20), dp(8), dp(20), dp(4))
            addView(nameInput, LinearLayout.LayoutParams(-1, dp(52)))
        }
        val dialog = AlertDialog.Builder(this).setTitle("حفظ المضلع في ملف KML")
            .setMessage("الملف الحالي: ${currentKmlUri?.lastPathSegment ?: "لم يتم اختيار ملف بعد"}")
            .setView(layout)
            .setPositiveButton("حفظ", null)
            .setNeutralButton("اختيار ملف KML", null)
            .setNegativeButton("إلغاء", null)
            .create()
        dialog.setOnShowListener {
            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener {
                val name = nameInput.text.toString().trim().ifBlank { "مضلع جديد" }
                if (currentKmlUri == null) {
                    pendingPolygonName = name; pendingKmlAction = "SAVE"; dialog.dismiss(); chooseKml("SAVE")
                } else {
                    savePolygonTo(currentKmlUri!!, name); dialog.dismiss()
                }
            }
            dialog.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener {
                pendingPolygonName = nameInput.text.toString().trim().ifBlank { "مضلع جديد" }
                dialog.dismiss(); chooseKml("SAVE")
            }
        }
        dialog.show()
    }

    private fun savePolygonTo(uri: Uri, name: String) {
        val snapshot = draftPoints.toList()
        executor.execute {
            val outcome = runCatching {
                val original = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    ?: error("تعذر قراءة ملف KML")
                KmlRepository.appendPolygon(original, name, snapshot)
            }
            runOnUiThread {
                outcome.onSuccess { bytes ->
                    runCatching {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                            ?: error("مزود الملفات لا يسمح بالكتابة إلى هذا الملف")
                    }.onSuccess {
                        toast("تمت إضافة المضلع «$name» إلى ملف KML")
                    }.onFailure { toast("تعذرت الكتابة: ${it.message}") }
                }.onFailure { toast("تعذر تعديل KML: ${it.message}") }
            }
        }
    }

    private fun chooseKml(action: String) {
        pendingKmlAction = action
        kmlPicker.launch(arrayOf("application/vnd.google-earth.kml+xml", "application/xml", "text/xml", "*/*"))
    }

    private fun importKml(uri: Uri) {
        executor.execute {
            val outcome = runCatching {
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("تعذر قراءة KML")
                KmlRepository.toGeoJson(bytes)
            }
            runOnUiThread {
                outcome.onSuccess { geo -> renderImported(geo); zoomToGeoJson(geo); toast("تم استيراد ملف KML") }
                    .onFailure { toast("تعذر قراءة KML: ${it.message}") }
            }
        }
    }

    private fun toggleTracking() {
        if (tracking) stopTrackingAndOfferSave()
        else {
            val fine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            val coarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
            if (fine || coarse) startTracking()
            else locationPermission.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
        }
    }

    private fun startTracking() {
        val fine = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (!fine && !coarse) return
        val provider = when {
            fine && locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER) -> LocationManager.GPS_PROVIDER
            locationManager.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
            else -> LocationManager.GPS_PROVIDER
        }
        gpsTrack.clear(); tracking = true; gpsButton.text = "إيقاف التسجيل"
        try {
            locationManager.requestLocationUpdates(provider, 3000L, 3f, this, Looper.getMainLooper())
            locationManager.getLastKnownLocation(provider)?.let(::onLocationChanged)
            toast("بدأ تسجيل مسار GPS")
        } catch (security: SecurityException) {
            tracking = false; gpsButton.text = "📍 تحديد الموقع"; toast("لا توجد صلاحية للموقع")
        }
    }

    private fun stopTrackingAndOfferSave() {
        tracking = false
        runCatching { locationManager.removeUpdates(this) }
        gpsButton.text = "📍 تحديد الموقع"
        renderTrack()
        if (gpsTrack.size >= 2) {
            AlertDialog.Builder(this).setTitle("تم إيقاف تسجيل المسار")
                .setMessage("تم تسجيل ${gpsTrack.size} نقطة. هل تريد إضافة المسار إلى ملف KML الحالي؟")
                .setPositiveButton("حفظ المسار") { _, _ -> saveTrackToKml() }
                .setNegativeButton("ليس الآن", null).show()
        } else toast("توقف التسجيل؛ لم يتم جمع نقاط كافية لمسار")
    }

    private fun saveTrackToKml() {
        val uri = currentKmlUri
        if (uri == null) {
            toast("اختر ملف KML لحفظ المسار")
            chooseKml("SAVE_TRACK")
            return
        }
        saveTrackTo(uri)
    }

    private fun saveTrackTo(uri: Uri) {
        val snapshot = gpsTrack.toList()
        val name = "مسار GPS ${System.currentTimeMillis()}"
        if (snapshot.size < 2) { toast("المسار لا يحتوي على نقطتين كافيتين"); return }
        executor.execute {
            val outcome = runCatching {
                val original = contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: error("تعذر قراءة KML")
                KmlRepository.appendTrack(original, name, snapshot)
            }
            runOnUiThread {
                outcome.onSuccess { bytes ->
                    runCatching { contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) } ?: error("لا يمكن الكتابة") }
                        .onSuccess { toast("تم حفظ مسار GPS داخل KML") }
                        .onFailure { toast("تعذر حفظ المسار: ${it.message}") }
                }.onFailure { toast("تعذر إنشاء المسار: ${it.message}") }
            }
        }
    }

    override fun onProviderEnabled(provider: String) {}
    override fun onProviderDisabled(provider: String) {}
    @Suppress("DEPRECATION")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}

    override fun onLocationChanged(location: Location) {
        val point = GeoPoint(location.latitude, location.longitude)
        if (!point.isValid()) return
        if (gpsTrack.isEmpty() || distanceMeters(gpsTrack.last(), point) > 1.5) gpsTrack.add(point)
        renderTrack()
        map?.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(point.lat, point.lon), 16.0))
        statusText.text = "GPS: ${"%.6f".format(Locale.US, point.lat)}, ${"%.6f".format(Locale.US, point.lon)} — ${gpsTrack.size} نقطة"
    }

    private fun distanceMeters(a: GeoPoint, b: GeoPoint): Double {
        val result = FloatArray(1)
        Location.distanceBetween(a.lat, a.lon, b.lat, b.lon, result)
        return result[0].toDouble()
    }

    private fun updateStatus() {
        if (draftPoints.isEmpty()) { statusText.text = "ولاية تبسة — جاهز"; return }
        val area = if (draftPoints.size >= 3) polygonArea(draftPoints) else 0.0
        statusText.text = if (draftPoints.size >= 3) {
            "${draftPoints.size} نقطة  |  المساحة: ${formatArea(area)}"
        } else if (draftPoints.size == 1) "نقطة واحدة — لا يوجد مضلع" else "نقطتان — خط فقط"
    }

    /** Spherical polygon area in m². The closing segment is included automatically. */
    private fun polygonArea(points: List<GeoPoint>): Double {
        if (points.size < 3) return 0.0
        val ring = if (points.first() == points.last()) points else points + points.first()
        var sum = 0.0
        for (i in 0 until ring.size - 1) {
            val p1 = ring[i]; val p2 = ring[i + 1]
            sum += Math.toRadians(p2.lon - p1.lon) * (2 + kotlin.math.sin(Math.toRadians(p1.lat)) + kotlin.math.sin(Math.toRadians(p2.lat)))
        }
        return abs(sum) * 6371008.8 * 6371008.8 / 2.0
    }

    private fun formatArea(area: Double): String = when {
        area >= 1_000_000 -> "${"%.3f".format(Locale.US, area / 1_000_000)} كم²"
        area >= 10_000 -> "${"%.2f".format(Locale.US, area / 10_000)} هكتار"
        else -> "${"%.0f".format(Locale.US, area)} م²"
    }

    private fun updateActionButtons() {
        val has = draftPoints.isNotEmpty()
        saveButton.isEnabled = has && draftPoints.size >= 3
        reviewButton.isEnabled = has
        saveButton.alpha = if (saveButton.isEnabled) 1f else 0.5f
        reviewButton.alpha = if (reviewButton.isEnabled) 1f else 0.5f
    }

    private fun makeButton(label: String, action: () -> Unit): Button = Button(this).apply {
        text = label; isAllCaps = false; textSize = 14f
        setTextColor(Color.WHITE); setBackgroundColor(0xFF176B55.toInt())
        layoutDirection = View.LAYOUT_DIRECTION_RTL
        setOnClickListener { action() }
    }

    private fun roundedBackground(color: Int, alpha: Int): android.graphics.drawable.Drawable =
        android.graphics.drawable.GradientDrawable().apply {
            setColor((alpha.coerceIn(0, 255) shl 24) or (color and 0x00FFFFFF))
            cornerRadius = dp(14).toFloat()
        }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
    private fun toast(message: String) = Toast.makeText(this, message, Toast.LENGTH_LONG).show()

    override fun onStart() { super.onStart(); mapView.onStart() }
    override fun onResume() { super.onResume(); mapView.onResume() }
    override fun onPause() { mapView.onPause(); super.onPause() }
    override fun onStop() { if (tracking) stopTrackingSilently(); mapView.onStop(); super.onStop() }
    override fun onDestroy() { runCatching { locationManager.removeUpdates(this) }; executor.shutdown(); mapView.onDestroy(); super.onDestroy() }
    override fun onLowMemory() { super.onLowMemory(); mapView.onLowMemory() }
    override fun onSaveInstanceState(outState: Bundle) { super.onSaveInstanceState(outState); mapView.onSaveInstanceState(outState) }

    private fun stopTrackingSilently() {
        tracking = false
        runCatching { locationManager.removeUpdates(this) }
        if (::gpsButton.isInitialized) gpsButton.text = "📍 تحديد الموقع"
    }

    companion object {
        // Esri Hybrid Reference Layer style, with World Imagery raster inserted beneath its labels/roads.
        private const val HYBRID_REFERENCE_STYLE = "https://cdn.arcgis.com/sharing/rest/content/items/30d6b8271e1849cd9c3042060001f425/resources/styles/root.json"
    }
}
EOF

cat > "$APP_DIR/.github/workflows/android.yml" <<'EOF'
name: Android APK
on:
  push:
    branches: [ "main", "master" ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: android-actions/setup-android@v3
      - name: Install Android SDK packages
        run: sdkmanager "platforms;android-36" "build-tools;35.0.0" "platform-tools"
      - name: Build debug APK
        run: bash ./gradlew --no-daemon assembleDebug
      - uses: actions/upload-artifact@v4
        with:
          name: tebessa-mapper-debug-apk
          path: app/build/outputs/apk/debug/app-debug.apk
EOF

cat > "$APP_DIR/README_AR.md" <<'EOF'
# Tebessa Mapper — نسخة أولية قابلة للتطوير

## إنشاء APK

```bash
./gradlew assembleDebug
```

الناتج:
`app/build/outputs/apk/debug/app-debug.apk`

## الميزات الموجودة في هذا الهيكل

- خريطة MapLibre بمرجع Esri Hybrid: صور World Imagery مع طبقة Hybrid Reference Layer (طرق/حدود/أسماء).
- التقاط صورة أو اختيارها من الهاتف، ثم تحسينها عبر OpenCV (تباين CLAHE، تقليل الضوضاء، تسوية الميل، والعتبة التكيفية).
- OCR عبر Tesseract4Android مع العربية والفرنسية والإنجليزية. تُنزّل ملفات `ara/fra/eng.traineddata` إلى مساحة التطبيق عند أول استعمال لتقليل حجم APK.
- قراءة الإحداثيات العشرية وDMS وUTM، مع تحويل UTM إلى WGS84.
- نقطة واحدة تظهر كعلامة، نقطتان كخط، وثلاث نقاط أو أكثر كمضلع مغلق تلقائياً، مع حساب مساحة كروية تقريبية.
- مراجعة الإحداثيات يدوياً، واستيراد KML وإضافة Polygon أو مسار GPS إلى مستند KML المختار.
- تتبع GPS أثناء بقاء التطبيق مفتوحاً؛ عند إيقافه يمكن حفظ المسار داخل KML.

## ملف حدود ولاية تبسة

ضع ملف KML الرسمي في:
`app/src/main/assets/tebessa_boundary.kml`

ثم أعد البناء. بدون هذا الملف، يبدأ التطبيق من مركز مدينة تبسة بتقريب إقليمي تقريبي؛ لا يمكن ضمان ظهور الحدين الشرقي والغربي بدقة قبل توفير المضلع الرسمي.

## ملاحظات مهمة قبل الاستخدام الميداني

1. هذه نسخة MVP تقنية وليست بعدُ أداة مساحية معتمدة. يجب التحقق من الإحداثيات والمساحة على بيانات مرجعية قبل اعتمادها قانونياً أو هندسياً.
2. تنسيق UTM `31S` يُفسَّر هنا كالنطاق العرضي S (شمال خط الاستواء، وفق تسمية نطاقات UTM)، وهو ملائم لمدى الجزائر. إذا كان المقصود حرفياً نصف الكرة الجنوبي فيلزم تعديل/توضيح الإدخال.
3. كتابة KML تتم بإعادة تسلسل XML DOM؛ تبقى العناصر والـPlacemarks الموجودة دلالياً، لكن قد يتغير تنسيق المسافات والأسطر وترتيب خصائص XML غير المهمة.
4. ملف KML يجب أن يكون ملف KML عاديّاً قابلاً للكتابة، وليس KMZ مضغوطاً. بعض مزودي التخزين السحابي لا يسمحون بالكتابة بعد الاختيار.
5. تسجيل GPS الحالي يعمل أثناء فتح التطبيق فقط، ولا يدّعي استمرار التسجيل في الخلفية. يلزم Foreground Service وإشعار دائم لإضافة تتبع خلفي.
6. خدمة الخرائط تتطلب اتصال إنترنت وتخضع لشروط Esri وحدود الاستخدام. أظهر نسبة المصدر © Esri داخل التطبيق ولا تزلها. قد تتطلب بعض خدمات ArcGIS رمز API حسب نوع الاستخدام/الحساب.
7. OCR يعتمد على وضوح الصورة، اتجاه الجدول وترتيب الأعمدة. يوفّر التطبيق مراجعة يدوية قبل الحفظ، ولا ينبغي حفظ نتيجة غير متحققة.

## حدود الإدخال

- عشري: `36.7538, 3.0588` أو `36.7538 N 3.0588 E` (الترتيب: Latitude ثم Longitude).
- DMS: `36°45'13.7\"N 3°03'31.7\"E`.
- UTM: `31S 456789 4076543` أو `32N 456789 4076543` (Zone + latitude band + Easting + Northing).
- في شاشة المراجعة: `X=3.0588 Y=36.7538` حيث X=Longitude وY=Latitude.

## بناء على GitHub Actions

ادفع المشروع إلى GitHub على فرع `main` أو `master`، أو شغّل Workflow يدوياً من تبويب Actions. ينشر Workflow ملف APK كـArtifact.
EOF

if [[ -e "$APP_DIR/.gitignore" ]]; then
  cat >> "$APP_DIR/.gitignore" <<'EOF'

# Android / Gradle generated files
.gradle/
build/
local.properties
.idea/
*.iml
.DS_Store
EOF
else
  cat > "$APP_DIR/.gitignore" <<'EOF'
.gradle/
build/
local.properties
.idea/
*.iml
.DS_Store
EOF
fi

# Create a Gradle wrapper even on Codespaces images where Gradle is not preinstalled.
GRADLE_VERSION="8.11.1"
if command -v gradle >/dev/null 2>&1; then
  gradle -p "$APP_DIR" wrapper --gradle-version "$GRADLE_VERSION" --distribution-type bin
else
  CACHE_DIR="${HOME}/.cache/tebessa-gradle"
  DIST="$CACHE_DIR/gradle-$GRADLE_VERSION"
  ZIP="$CACHE_DIR/gradle-$GRADLE_VERSION-bin.zip"
  mkdir -p "$CACHE_DIR"
  if [[ ! -x "$DIST/bin/gradle" ]]; then
    echo "Downloading Gradle $GRADLE_VERSION to generate the wrapper..."
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL "https://services.gradle.org/distributions/gradle-$GRADLE_VERSION-bin.zip" -o "$ZIP"
    else
      echo "ERROR: curl is required to download Gradle." >&2; exit 1
    fi
    unzip -q -o "$ZIP" -d "$CACHE_DIR"
  fi
  "$DIST/bin/gradle" -p "$APP_DIR" wrapper --gradle-version "$GRADLE_VERSION" --distribution-type bin
fi

chmod +x "$APP_DIR/gradlew"

echo
echo "Project created: $APP_DIR"
if [[ "$APP_DIR" == "." ]]; then
  echo "Next: ./gradlew assembleDebug"
else
  echo "Next: cd '$APP_DIR' && ./gradlew assembleDebug"
fi
echo "APK: $APP_DIR/app/build/outputs/apk/debug/app-debug.apk"
SDK_DIR="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
if [[ -n "$SDK_DIR" && -d "$SDK_DIR/platforms" ]]; then
  echo "Android SDK detected; building debug APK now..."
  (cd "$APP_DIR" && ./gradlew --no-daemon assembleDebug)
else
  echo "Android SDK not detected in this Codespace. The project is ready; push it to GitHub and the included Actions workflow will build the APK."
fi
