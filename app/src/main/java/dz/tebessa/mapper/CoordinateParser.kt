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
