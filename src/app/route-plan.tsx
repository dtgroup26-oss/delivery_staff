import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { ActivityIndicator, Linking, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { router } from 'expo-router';
import { api, errorMessage } from '../lib/api';
import { km, minutes } from '../lib/format';
import { currentPosition } from '../lib/location';
import type { RoutePlan, RoutePlanStop } from '../lib/types';
import LeafletMap, { type MapData } from '../components/LeafletMap';
import { Button, Card, ErrorText } from '../components/ui';
import { withNavigateAction } from '../lib/navigation';
import { colors, font, space } from '../theme';

/** API.md does not define the stop object; read the likely fields defensively. */
function stopKind(s: RoutePlanStop): 'outlet' | 'customer' {
  const k = String(s.type ?? s.kind ?? '').toLowerCase();
  return k.includes('outlet') || k.includes('store') || k.includes('pickup') ? 'outlet' : 'customer';
}

function stopTitle(s: RoutePlanStop): string {
  const kind = stopKind(s);
  const name = s.label || s.name || (typeof s.customer_name === 'string' ? s.customer_name : '');
  const num = s.order_number ? `#${s.order_number}` : '';
  if (kind === 'outlet') return `Pick up${num ? ` ${num}` : ''}${name ? ` – ${name}` : ''}`;
  return `Deliver${num ? ` ${num}` : ''}${name ? ` – ${name}` : ''}`;
}

export default function RoutePlanScreen() {
  const [plan, setPlan] = useState<RoutePlan | null>(null);
  const [rider, setRider] = useState<{ lat: number; lng: number } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    setLoading(true);
    try {
      setPlan(await api.routePlan());
      setError(null);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setLoading(false);
    }
    currentPosition().then((p) => p && setRider(p));
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  const mapData = useMemo<MapData>(
    () => ({
      markers: (plan?.stops ?? [])
        .filter((s) => typeof s.lat === 'number' && typeof s.lng === 'number')
        .map((s, i) => ({ kind: 'stop' as const, lat: s.lat, lng: s.lng, number: i + 1, label: stopTitle(s) })),
      line: plan?.geometry ?? [],
      rider,
    }),
    [plan, rider],
  );

  if (loading && !plan) {
    return (
      <View style={styles.center}>
        <ActivityIndicator size="large" color={colors.brand} />
      </View>
    );
  }

  return (
    <ScrollView contentContainerStyle={styles.content}>
      <ErrorText text={error} />
      {plan ? (
        <>
          <Card style={{ padding: 0, overflow: 'hidden' }}>
            <LeafletMap data={mapData} style={{ height: 320, borderRadius: 0 }} />
            <View style={styles.summary}>
              <View style={{ flex: 1 }}>
                <Text style={styles.nums}>
                  {km(plan.distance_km)} · {minutes(plan.duration_min)}
                </Text>
                <Text style={styles.muted}>{plan.stops.length} stops in the suggested order</Text>
                {plan.approximate ? <Text style={styles.approx}>Approximate (straight line)</Text> : null}
              </View>
            </View>
          </Card>
          {plan.navigate_url ? (
            <Button title="Navigate all stops" big onPress={() => Linking.openURL(withNavigateAction(plan.navigate_url!))} />
          ) : null}
          {plan.stops.map((s, i) => (
            <Pressable
              key={`${i}-${s.order_id ?? ''}`}
              disabled={!s.order_id}
              onPress={() => s.order_id && router.push({ pathname: '/order/[id]', params: { id: String(s.order_id) } })}
            >
              <Card style={styles.stop}>
                <View style={styles.num}>
                  <Text style={styles.numText}>{i + 1}</Text>
                </View>
                <View style={{ flex: 1 }}>
                  <Text style={styles.stopTitle}>{stopTitle(s)}</Text>
                  {s.address ? <Text style={styles.muted}>{String(s.address)}</Text> : null}
                </View>
              </Card>
            </Pressable>
          ))}
        </>
      ) : null}
      <Button title="Refresh" variant="outline" onPress={load} loading={loading} />
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  center: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  content: { padding: space.lg, gap: space.md, paddingBottom: 48 },
  summary: { padding: space.md, flexDirection: 'row' },
  nums: { fontSize: font.xl, fontWeight: '900', color: colors.text },
  muted: { fontSize: font.md, color: colors.textMuted },
  approx: { fontSize: font.sm, color: colors.warning, fontWeight: '700' },
  stop: { flexDirection: 'row', alignItems: 'center', gap: space.md },
  num: {
    width: 40,
    height: 40,
    borderRadius: 20,
    backgroundColor: colors.brandDark,
    alignItems: 'center',
    justifyContent: 'center',
  },
  numText: { color: colors.white, fontWeight: '900', fontSize: font.lg },
  stopTitle: { fontSize: font.lg, fontWeight: '800', color: colors.text },
});
