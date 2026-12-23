package dz.tebessa.mapper

data class GeoPoint(val lat: Double, val lon: Double) {
    fun isValid(): Boolean = lat.isFinite() && lon.isFinite() && lat in -90.0..90.0 && lon in -180.0..180.0
}
