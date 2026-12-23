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
