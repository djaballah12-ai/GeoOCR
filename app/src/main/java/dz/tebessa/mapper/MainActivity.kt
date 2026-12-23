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
        mapView.addOnDidFailLoadingMapListener { errorMessage ->
            runOnUiThread {
                toast("MapLibre: تعذر تحميل الخريطة — $errorMessage")
            }
        }
        mapView.getMapAsync { mapInstance ->
            map = mapInstance
            mapInstance.setStyle(Style.Builder().fromJson(BASE_STYLE_JSON)) { style ->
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
            text = "© Esri — Sources: Esri, Maxar, HERE, Garmin, OpenStreetMap contributors  |  MapLibre"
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
        // Esri World Imagery: satellite/aerial imagery.
        // Transparent Esri reference overlays: place names/boundaries and roads.
        runCatching {
            addEsriRasterLayer(
                style,
                "esri-imagery-source",
                "esri-imagery-layer",
                "https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}"
            )
            addEsriRasterLayer(
                style,
                "esri-places-source",
                "esri-places-layer",
                "https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}"
            )
            addEsriRasterLayer(
                style,
                "esri-transport-source",
                "esri-transport-layer",
                "https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}"
            )
        }.onFailure { error ->
            android.util.Log.e("TebessaMap", "Failed to add Esri layers", error)
            toast("تعذر تهيئة طبقات Esri: ${error.message}")
        }
    }

    private fun addEsriRasterLayer(
        style: Style,
        sourceId: String,
        layerId: String,
        tileTemplate: String
    ) {
        if (style.getSource(sourceId) == null) {
            style.addSource(RasterSource(sourceId, tileTemplate, 256))
        }
        if (style.getLayer(layerId) == null) {
            style.addLayer(org.maplibre.android.style.layers.RasterLayer(layerId, sourceId))
        }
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
        private const val BASE_STYLE_JSON = """{
            "version": 8,
            "sources": {},
            "layers": [
                {
                    "id": "background",
                    "type": "background",
                    "paint": { "background-color": "#20252b" }
                }
            ]
        }"""
    }
}
