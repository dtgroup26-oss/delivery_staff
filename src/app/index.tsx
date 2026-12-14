import React, { useCallback, useEffect, useRef, useState } from 'react';
import {
  Alert,
  FlatList,
  Linking,
  Pressable,
  RefreshControl,
  StyleSheet,
  Switch,
  Text,
  View,
} from 'react-native';
import { router, useFocusEffect } from 'expo-router';
import { useAuth } from '../context/AuthContext';
import { useLive } from '../context/LiveContext';
import { api, errorMessage } from '../lib/api';
import { events, ORDER_EVENTS } from '../lib/events';
import { km, minutes, rupees, statusLabel, timeOfDay } from '../lib/format';
import {
  backgroundAskDone,
  ensureLocationServices,
  locationServicesOn,
  markBackgroundAsked,
  requestBackgroundLocation,
  requestLocationPermissions,
} from '../lib/location';
import { ensureNotificationPermission } from '../lib/notifications';
import type { Order, StatsPeriod } from '../lib/types';
import { Banner, Button, Card, Chip, ErrorText } from '../components/ui';
import { UpdateBanner } from '../components/UpdateGate';
import { colors, font, radius, space } from '../theme';

export default function HomeScreen() {
  const { profile, setProfile, refreshProfile } = useAuth();
  const { checkOffer } = useLive();
  const [orders, setOrders] = useState<Order[]>([]);
  const [today, setToday] = useState<StatsPeriod | null>(null);
  const [refreshing, setRefreshing] = useState(false);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [dutyBusy, setDutyBusy] = useState(false);
  const [dutyError, setDutyError] = useState<string | null>(null);
  const [now, setNow] = useState(Date.now());
  const [closedBannerHidden, setClosedBannerHidden] = useState(false);
  const [gpsOff, setGpsOff] = useState(false);

  const online = !!profile?.is_online;

  const loading = useRef<Promise<void> | null>(null);
  const load = useCallback(() => {
    // focus + sign-in can both fire at once: share one request
    if (loading.current) return loading.current;
    loading.current = (async () => {
      try {
        const [o, s] = await Promise.all([api.activeOrders(), api.stats().catch(() => null)]);
        setOrders(o);
        if (s) setToday(s.today);
        setLoadError(null);
      } catch (e) {
        setLoadError(errorMessage(e));
      } finally {
        loading.current = null;
      }
    })();
    return loading.current;
  }, []);

  useFocusEffect(
    useCallback(() => {
      load();
    }, [load]),
  );

  useFocusEffect(
    useCallback(() => {
      if (online) locationServicesOn().then((on) => setGpsOff(!on));
      else setGpsOff(false);
    }, [online, now]),
  );

  // Right after login the screen mounts without a focus event (Stack.Protected switch), so also load per rider.
  const riderId = profile?.id;
  useEffect(() => {
    if (riderId) load();
  }, [riderId, load]);

  useEffect(() => events.on((e) => ORDER_EVENTS.has(e.type) && load()), [load]);

  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 60000);
    return () => clearInterval(t);
  }, []);

  const onRefresh = async () => {
    setRefreshing(true);
    await Promise.all([load(), refreshProfile(), online ? checkOffer() : Promise.resolve()]);
    setRefreshing(false);
  };

  const setDuty = async (goOnline: boolean) => {
    setDutyError(null);
    if (goOnline) {
      // 1. Phone Location switch first: our message, then Android's own "turn on" dialog
      if (!(await locationServicesOn())) {
        const turnOn = await new Promise<boolean>((resolve) =>
          Alert.alert(
            'Turn on location',
            'Location is switched off on this phone. Turn it on to go online: the store uses it to send you nearby orders.',
            [
              { text: 'Cancel', style: 'cancel', onPress: () => resolve(false) },
              { text: 'Turn on location', onPress: () => resolve(true) },
            ],
            { cancelable: true, onDismiss: () => resolve(false) },
          ),
        );
        if (!turnOn || !(await ensureLocationServices())) return;
      }
      // 2. App permission: Android only asks if it was never granted
      const perms = await requestLocationPermissions();
      if (!perms.foreground) {
        Alert.alert(
          'Location needed',
          'You must allow location to go online. The store uses it to send you nearby orders.',
          [
            { text: 'Cancel', style: 'cancel' },
            { text: 'Open settings', onPress: () => Linking.openSettings() },
          ],
        );
        return;
      }
      // 3. "Allow all the time": asked once per install; Profile → App settings changes it later
      if (!perms.background && !(await backgroundAskDone())) {
        Alert.alert(
          'Allow location all the time',
          'To keep getting orders with the screen off, the next screen asks for location access. Choose "Allow all the time".',
          [
            { text: 'Later', style: 'cancel', onPress: () => void markBackgroundAsked() },
            { text: 'Continue', onPress: () => void requestBackgroundLocation() },
          ],
        );
      }
      await ensureNotificationPermission().catch(() => false);
    } else if (orders.some((o) => o.status !== 'delivered' && o.status !== 'cancelled')) {
      const ok = await new Promise<boolean>((resolve) =>
        Alert.alert('Go offline?', 'You still have active orders. You will not get new offers while offline.', [
          { text: 'Stay online', style: 'cancel', onPress: () => resolve(false) },
          { text: 'Go offline', style: 'destructive', onPress: () => resolve(true) },
        ]),
      );
      if (!ok) return;
    }
    setDutyBusy(true);
    try {
      const p = await api.setDuty(goOnline);
      setProfile(p);
      if (p.is_online) checkOffer();
    } catch (e) {
      setDutyError(errorMessage(e));
    } finally {
      setDutyBusy(false);
    }
  };

  // Banners
  const outlet = profile?.outlet;
  const closesAt = outlet?.closes_at ? new Date(outlet.closes_at).getTime() : NaN;
  const pastClosing = !isNaN(closesAt) && now > closesAt;
  const showClosed = online && !!outlet && (!outlet.is_open || pastClosing) && !closedBannerHidden;
  const docWarnings = (profile?.documents ?? []).filter((d) => d.expired || d.days_left <= 15);

  const header = (
    <View style={{ gap: space.md }}>
      <UpdateBanner />

      <Card style={[styles.dutyCard, online ? styles.dutyOn : styles.dutyOff]}>
        <Pressable
          style={styles.dutyRow}
          onPress={() => !dutyBusy && setDuty(!online)}
          accessibilityRole="switch"
          accessibilityState={{ checked: online, disabled: dutyBusy }}
        >
          <View style={{ flex: 1 }}>
            <Text style={styles.dutyTitle}>{online ? 'ONLINE' : 'OFFLINE'}</Text>
            <Text style={styles.dutySub}>
              {dutyBusy ? 'Updating…' : online ? 'You will get new orders' : 'Tap to start your shift'}
            </Text>
          </View>
          <Switch
            value={online}
            onValueChange={(v) => setDuty(v)}
            disabled={dutyBusy}
            trackColor={{ false: '#b7c3cb', true: colors.success }}
            thumbColor={colors.white}
            style={{ transform: [{ scale: 1.5 }], marginRight: 8 }}
          />
        </Pressable>
        <ErrorText text={dutyError} />
      </Card>

      {online && gpsOff ? (
        <Banner
          tone="danger"
          text="Location is switched off on this phone. The store cannot see you or send you nearby orders."
          action="Turn on"
          onAction={() => ensureLocationServices().then((on) => setGpsOff(!on))}
        />
      ) : null}

      {showClosed ? (
        <Banner
          tone="warning"
          text={
            !outlet?.is_open
              ? `${outlet?.name ?? 'Your store'} is closed now. No new orders will come. Go offline?`
              : `${outlet?.name ?? 'Your store'} closed at ${timeOfDay(outlet?.closes_at)}. Go offline?`
          }
          action="Go offline"
          onAction={() => setDuty(false)}
          onClose={() => setClosedBannerHidden(true)}
        />
      ) : null}

      {docWarnings.map((d) => (
        <Banner
          key={d.document}
          tone={d.expired ? 'danger' : 'warning'}
          text={
            d.expired
              ? `${d.document} expired on ${d.expiry}. Renew it and inform your admin.`
              : `${d.document} expires in ${d.days_left} day${d.days_left === 1 ? '' : 's'} (${d.expiry}).`
          }
        />
      ))}

      <View style={styles.stats}>
        <Stat label="Deliveries" value={today ? String(today.deliveries) : '–'} />
        <Stat label="Delivery km" value={today ? km(today.delivery_km).replace(' km', '') : '–'} />
        <Stat label="Avg time" value={today ? minutes(today.avg_minutes) : '–'} />
      </View>

      <View style={styles.navRow}>
        <Button title="History" variant="outline" small onPress={() => router.push('/history')} style={{ flex: 1 }} />
        <Button title="Stats" variant="outline" small onPress={() => router.push('/stats')} style={{ flex: 1 }} />
        <Button title="Profile" variant="outline" small onPress={() => router.push('/profile')} style={{ flex: 1 }} />
      </View>

      <View style={styles.sectionRow}>
        <Text style={styles.section}>Active orders ({orders.length})</Text>
        {orders.length >= 2 ? (
          <Button title="Route plan" small onPress={() => router.push('/route-plan')} />
        ) : null}
      </View>
      <ErrorText text={loadError} />
    </View>
  );

  return (
    <FlatList
      data={orders}
      keyExtractor={(o) => String(o.id)}
      contentContainerStyle={styles.list}
      ListHeaderComponent={header}
      ItemSeparatorComponent={() => <View style={{ height: space.md }} />}
      refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} colors={[colors.brand]} />}
      ListEmptyComponent={
        <Text style={styles.empty}>
          {online ? 'No active orders. New offers will ring here.' : 'Go online to receive orders.'}
        </Text>
      }
      renderItem={({ item }) => <OrderCard order={item} />}
    />
  );
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <View style={styles.stat}>
      <Text style={styles.statValue}>{value}</Text>
      <Text style={styles.statLabel}>{label}</Text>
    </View>
  );
}

function OrderCard({ order }: { order: Order }) {
  const s = statusLabel(order);
  return (
    <Pressable
      onPress={() => router.push({ pathname: '/order/[id]', params: { id: String(order.id) } })}
      style={({ pressed }) => [styles.order, pressed && { opacity: 0.85 }]}
    >
      <View style={styles.orderTop}>
        <Text style={styles.orderNo}>#{order.order_number}</Text>
        <Chip label={s.label} color={s.color} bg={s.bg} />
      </View>
      <Text style={styles.orderLine} numberOfLines={1}>
        Store: {order.outlet?.name}
      </Text>
      <Text style={styles.orderLine} numberOfLines={2}>
        To: {order.customer?.name} – {[order.customer?.line1, order.customer?.city].filter(Boolean).join(', ')}
      </Text>
      <Text style={styles.orderMeta}>
        {order.item_count} items · {rupees(order.total_amount)} · {km(order.route_distance_km ?? order.delivery_distance_km)}
      </Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  list: { padding: space.lg, paddingBottom: 48 },
  dutyCard: { padding: space.lg, borderWidth: 2 },
  dutyOn: { backgroundColor: colors.successLight, borderColor: colors.success },
  dutyOff: { backgroundColor: colors.white, borderColor: colors.border },
  dutyRow: { flexDirection: 'row', alignItems: 'center', minHeight: 64 },
  dutyTitle: { fontSize: 30, fontWeight: '900', color: colors.text, letterSpacing: 1 },
  dutySub: { fontSize: font.md, color: colors.textMuted, fontWeight: '600' },
  stats: { flexDirection: 'row', gap: space.sm },
  stat: {
    flex: 1,
    backgroundColor: colors.card,
    borderRadius: radius.md,
    borderWidth: 1,
    borderColor: colors.border,
    paddingVertical: space.md,
    alignItems: 'center',
  },
  statValue: { fontSize: font.xl, fontWeight: '900', color: colors.text },
  statLabel: { fontSize: 13, color: colors.textMuted, fontWeight: '600' },
  navRow: { flexDirection: 'row', gap: space.sm },
  sectionRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', marginTop: space.sm },
  section: { fontSize: font.xl, fontWeight: '800', color: colors.text },
  empty: { textAlign: 'center', color: colors.textMuted, fontSize: font.md, marginTop: space.xl },
  order: {
    backgroundColor: colors.card,
    borderRadius: radius.lg,
    padding: space.lg,
    borderWidth: 1,
    borderColor: colors.border,
    borderLeftWidth: 6,
    borderLeftColor: colors.brand,
    gap: 4,
  },
  orderTop: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center', marginBottom: 4 },
  orderNo: { fontSize: font.xl, fontWeight: '900', color: colors.text },
  orderLine: { fontSize: font.md, color: colors.text },
  orderMeta: { fontSize: font.md, color: colors.textMuted, fontWeight: '600', marginTop: 2 },
});
