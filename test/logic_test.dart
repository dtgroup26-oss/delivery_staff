import 'package:flutter_test/flutter_test.dart';
import 'package:freshandsafe_rider/models.dart';
import 'package:freshandsafe_rider/services/events.dart';
import 'package:freshandsafe_rider/services/format.dart';
import 'package:freshandsafe_rider/services/links.dart';
import 'package:freshandsafe_rider/services/storage.dart';
import 'package:freshandsafe_rider/services/version.dart';

void main() {
  test('versions', () {
    expect(compareVersions('1.2.10', '1.2.9'), 1);
    expect(compareVersions('v1.2', '1.2.0+5'), 0);
    expect(updateState('1.0.0', latest: '1.1.0', min: '1.0.0'), UpdateState.optional);
    expect(updateState('1.0.0', latest: '1.1.0', min: '1.0.1'), UpdateState.required);
    expect(updateState('1.0.0'), UpdateState.ok);
  });

  test('server address', () {
    expect(normalizeServerUrl(' api.example.com/api/v1/ '), 'https://api.example.com');
    expect(normalizeServerUrl('http://10.0.2.2:8000'), 'http://10.0.2.2:8000');
    expect(Storage.defaultServer, 'https://api.freshandsafeonline.com');
  });

  test('offer deadline does not trust a wrong phone clock', () {
    final now = DateTime.utc(2026, 1, 1, 12);
    Duration left(Json j) => Offer.fromJson(j).deadline(now).difference(now);
    // clock an hour ahead or behind: seconds_left counts
    expect(left({'seconds_left': 45, 'expires_at': '2026-01-01T11:00:00Z'}).inSeconds, 45);
    expect(left({'seconds_left': 45, 'expires_at': '2026-01-01T13:00:00Z'}).inSeconds, 45);
    // a push that arrived late: the earlier time counts
    expect(left({'seconds_left': 45, 'expires_at': '2026-01-01T12:00:20Z'}).inSeconds, 20);
    expect(left({'expires_at': '2026-01-01T12:00:20Z'}).inSeconds, 20);
    expect(left({'timeout_seconds': 30}).inSeconds, 30);
  });

  test('formats', () {
    expect(km(2.345), '2.3 km');
    expect(km(null), '–');
    expect(minutes(75), '1 h 15 min');
    expect(rupees(123456.5), '₹1,23,456.5');
    expect(rupees(450), '₹450');
  });

  test('status labels', () {
    String label(Json j) => statusLook(Order.fromJson(j)).label;
    expect(label({'status': 'preparing'}), 'Store preparing');
    expect(label({'status': 'preparing', 'outlet_ready': true}), 'Ready for pickup');
    expect(label({'status': 'out_for_delivery'}), 'On the way to customer');
    expect(label({'status': 'out_for_delivery', 'failed_reason': 'x'}), 'Could not deliver');
    expect(label({'status': 'cancelled', 'failed_reason': 'x'}), 'Cancelled');
  });

  test('push payload', () {
    expect(eventFromData({'event': '{"type":"new_offer","offer_id":7}'}), {
      'type': 'new_offer',
      'offer_id': 7,
    });
    expect(eventFromData({'event': 'broken'}), null);
    expect(eventFromData({}), null);
  });

  test('missing fields never crash', () {
    expect(Profile.fromJson({}).locationInterval, 15);
    expect(Order.fromJson({}).items, isEmpty);
    expect(
      RoutePlan.fromJson({
        'stops': [
          {'type': 'outlet', 'order_number': 'A1', 'name': 'Kochi'},
        ],
      }).stops.single.title,
      'Pick up #A1 – Kochi',
    );
    expect(
      parseGeometry([
        [9.9, 76.2],
        'bad',
        [1],
      ]),
      [(lat: 9.9, lng: 76.2)],
    );
  });

  test('Google Maps link starts navigation', () {
    expect(withNavigateAction('https://maps/x?a=1'), 'https://maps/x?a=1&dir_action=navigate');
  });
}
