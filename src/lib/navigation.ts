import { Linking } from 'react-native';

/**
 * Opens Google Maps straight in turn-by-turn navigation (no route preview to confirm).
 * Bikes and scooters use Google's two-wheeler mode. If Google Maps is missing, the web
 * directions link opens instead (browser or another maps app).
 */
export async function openNavigation(lat: number, lng: number, vehicleType?: string | null): Promise<void> {
  const twoWheeler = /bike|scooter|motor|two/i.test(vehicleType ?? 'bike');
  const nav = `google.navigation:q=${lat},${lng}&mode=${twoWheeler ? 'l' : 'd'}`;
  try {
    await Linking.openURL(nav);
  } catch {
    await Linking.openURL(
      `https://www.google.com/maps/dir/?api=1&destination=${lat},${lng}&travelmode=${twoWheeler ? 'two-wheeler' : 'driving'}&dir_action=navigate`,
    );
  }
}

/** Multi-stop Google Maps link from the server: ask it to start navigating instead of showing the preview. */
export function withNavigateAction(url: string): string {
  return url.includes('dir_action=') ? url : `${url}${url.includes('?') ? '&' : '?'}dir_action=navigate`;
}
