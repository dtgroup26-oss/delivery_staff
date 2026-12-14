/**
 * Leaflet + OpenStreetMap inside a WebView (no Google Maps key needed).
 * Data is pushed into the page with injectJavaScript, so the map is not reloaded on every update.
 */
import React, { useEffect, useMemo, useRef, useState } from 'react';
import { StyleSheet, Text, View, type StyleProp, type ViewStyle } from 'react-native';
import { WebView as RNWebView, type WebViewProps } from 'react-native-webview';
import type { LatLng } from '../lib/types';
import { colors } from '../theme';

// react-native-webview's class typings resolve props to `never` with TS 6 (WebViewProps & undefined),
// so re-type the component here.
interface WebViewHandle {
  injectJavaScript: (script: string) => void;
}
const WebView = RNWebView as unknown as React.ComponentType<WebViewProps & React.RefAttributes<WebViewHandle>>;

export interface MapMarker {
  lat: number;
  lng: number;
  kind: 'outlet' | 'customer' | 'stop' | 'rider';
  label?: string;
  /** shown inside the pin for route-plan stops */
  number?: number;
}

export interface MapData {
  markers: MapMarker[];
  line?: LatLng[];
  rider?: { lat: number; lng: number } | null;
}

const HTML = `<!DOCTYPE html>
<html><head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" integrity="sha256-p4NxAoJBhIIN+hmNHrzRCf9tD/miZyoHS5obTRR9BMY=" crossorigin="" />
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js" integrity="sha256-20nQCchB9co0qIjJZRGuk2/Z9VM+kNiyxNV1lvTlZBo=" crossorigin=""></script>
<style>
  html, body, #map { height: 100%; margin: 0; padding: 0; background: #e9eef1; }
  .pin { width: 34px; height: 34px; border-radius: 50% 50% 50% 0; transform: rotate(-45deg);
         border: 3px solid #fff; box-shadow: 0 1px 4px rgba(0,0,0,.45); display: flex; align-items: center; justify-content: center; }
  .pin span { transform: rotate(45deg); color: #fff; font: 800 14px sans-serif; }
  .rider { width: 20px; height: 20px; border-radius: 50%; background: #1a73e8; border: 4px solid #fff; box-shadow: 0 0 0 2px #1a73e8, 0 1px 5px rgba(0,0,0,.4); }
  .err { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; font: 600 15px sans-serif; color: #4a5a66; text-align: center; padding: 20px; }
</style>
</head><body>
<div id="map"></div>
<script>
  var map, layer, pending = null, fitted = false;
  var COLORS = { outlet: '#0f1b24', customer: '#c62828', stop: '#0090ab' };
  function init() {
    if (typeof L === 'undefined') {
      document.body.innerHTML = '<div class="err">Map could not load. Check your internet.</div>';
      return;
    }
    map = L.map('map', { zoomControl: true, attributionControl: true }).setView([10.0, 76.3], 13);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19, attribution: '&copy; OpenStreetMap'
    }).addTo(map);
    layer = L.layerGroup().addTo(map);
    if (pending) { setData(pending); pending = null; }
  }
  function pinIcon(kind, text) {
    var c = COLORS[kind] || '#0090ab';
    return L.divIcon({ className: '', iconSize: [34, 34], iconAnchor: [17, 34], popupAnchor: [0, -30],
      html: '<div class="pin" style="background:' + c + '"><span>' + (text || '') + '</span></div>' });
  }
  function setData(d) {
    if (!map) { pending = d; return; }
    layer.clearLayers();
    var pts = [];
    (d.markers || []).forEach(function (m) {
      if (typeof m.lat !== 'number' || typeof m.lng !== 'number') return;
      var t = m.number != null ? String(m.number) : (m.kind === 'outlet' ? 'S' : m.kind === 'customer' ? 'C' : '');
      var mk = L.marker([m.lat, m.lng], { icon: pinIcon(m.kind, t) }).addTo(layer);
      if (m.label) {
        // Plain text only: labels contain customer-entered names, which must never run as HTML
        var box = document.createElement('div');
        box.textContent = String(m.label);
        mk.bindPopup(box);
      }
      pts.push([m.lat, m.lng]);
    });
    if (d.line && d.line.length > 1) {
      L.polyline(d.line, { color: '#00b8d9', weight: 6, opacity: 0.9 }).addTo(layer);
      d.line.forEach(function (p) { pts.push(p); });
    }
    if (d.rider) {
      L.marker([d.rider.lat, d.rider.lng], { icon: L.divIcon({ className: '', iconSize: [20, 20], iconAnchor: [10, 10], html: '<div class="rider"></div>' }) })
        .addTo(layer).bindPopup('You');
      pts.push([d.rider.lat, d.rider.lng]);
    }
    if (!fitted && pts.length) {
      if (pts.length === 1) map.setView(pts[0], 15);
      else map.fitBounds(pts, { padding: [36, 36], maxZoom: 16 });
      fitted = true;
    }
  }
  window.setData = setData;
  window.refit = function () { fitted = false; };
  init();
</script>
</body></html>`;

export default function LeafletMap({ data, style }: { data: MapData; style?: StyleProp<ViewStyle> }) {
  const ref = useRef<WebViewHandle>(null);
  const [loaded, setLoaded] = useState(false);
  const [failed, setFailed] = useState(false);
  const json = useMemo(() => JSON.stringify(data), [data]);

  useEffect(() => {
    if (!loaded) return;
    ref.current?.injectJavaScript(`window.setData && window.setData(${json}); true;`);
  }, [json, loaded]);

  return (
    <View style={[styles.wrap, style]}>
      <WebView
        ref={ref}
        originWhitelist={['https://localhost']}
        source={{ html: HTML, baseUrl: 'https://localhost/' }}
        // The map page may never navigate away (e.g. to a fake login page)
        onShouldStartLoadWithRequest={(req) => req.url.startsWith('https://localhost') || req.url === 'about:blank'}
        onLoadEnd={() => setLoaded(true)}
        onError={() => setFailed(true)}
        javaScriptEnabled
        domStorageEnabled
        setSupportMultipleWindows={false}
        style={styles.web}
        nestedScrollEnabled
      />
      {failed ? (
        <View style={[StyleSheet.absoluteFill, styles.center]}>
          <Text style={styles.err}>Map could not load.</Text>
        </View>
      ) : null}
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: { overflow: 'hidden', borderRadius: 16, backgroundColor: '#e9eef1' },
  web: { flex: 1, backgroundColor: 'transparent' },
  center: { alignItems: 'center', justifyContent: 'center' },
  err: { color: colors.textMuted, fontWeight: '600' },
});
