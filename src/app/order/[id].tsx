import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  Linking,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import { router, Stack, useLocalSearchParams } from 'expo-router';
import { useLive } from '../../context/LiveContext';
import { api, errorMessage } from '../../lib/api';
import { events, ORDER_EVENTS } from '../../lib/events';
import { customerAddress, km, minutes, rupees, statusLabel } from '../../lib/format';
import { currentPosition } from '../../lib/location';
import { openNavigation } from '../../lib/navigation';
import { useAuth } from '../../context/AuthContext';
import type { Order, Route } from '../../lib/types';
import LeafletMap, { type MapData } from '../../components/LeafletMap';
import ReasonPicker from '../../components/ReasonPicker';
import Sheet from '../../components/Sheet';
import { Banner, Button, Card, Chip, ErrorText, Label } from '../../components/ui';
import { colors, font, radius, space } from '../../theme';

const FAIL_REASONS = [
  'Customer not answering',
  'Customer not at address',
  'Wrong / incomplete address',
  'Customer refused order',
  'Vehicle breakdown',
];

const LEG_LABEL: Record<string, string> = {
  to_outlet: 'You → store',
  to_customer: 'You → customer',
  outlet_to_customer: 'Store → customer',
};

export default function OrderScreen() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const orderId = Number(id);
  const vehicleType = useAuth().profile?.vehicle_type;
  const { showToast } = useLive();
  const [order, setOrder] = useState<Order | null>(null);
  const [route, setRoute] = useState<Route | null>(null);
  const [rider, setRider] = useState<{ lat: number; lng: number } | null>(null);
  const [loading, setLoading] = useState(true);
  const [refreshing, setRefreshing] = useState(false);
  const [loadError, setLoadError] = useState<string | null>(null);
  const [actionBusy, setActionBusy] = useState<string | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);
  const [otpOpen, setOtpOpen] = useState(false);
  const [failOpen, setFailOpen] = useState(false);

  const load = useCallback(async () => {
    try {
      const o = await api.order(orderId);
      setOrder(o);
      setLoadError(null);
      if (o.status !== 'delivered' && o.status !== 'cancelled') {
        api
          .orderRoute(orderId)
          .then(setRoute)
          .catch(() => setRoute(null));
      } else {
        setRoute(null);
      }
    } catch (e) {
      setLoadError(errorMessage(e));
    } finally {
      setLoading(false);
    }
    currentPosition().then((p) => p && setRider(p));
  }, [orderId]);

  useEffect(() => {
    load();
  }, [load]);

  useEffect(
    () =>
      events.on((e) => {
        if (!ORDER_EVENTS.has(e.type)) return;
        const evId = Number(e.order_id ?? e.id);
        if (!evId || evId === orderId) {
          if ((e.type === 'order_removed' || e.type === 'order_cancelled') && evId === orderId) {
            Alert.alert(
              e.type === 'order_cancelled' ? 'Order cancelled' : 'Order removed',
              typeof e.message === 'string'
                ? e.message
                : e.type === 'order_cancelled'
                  ? 'This order was cancelled.'
                  : 'This order was given to another rider.',
            );
            router.back();
            return;
          }
          load();
        }
      }),
    [orderId, load],
  );

  const onRefresh = async () => {
    setRefreshing(true);
    await load();
    setRefreshing(false);
  };

  const run = async (key: string, fn: () => Promise<Order>, done?: (o: Order) => void) => {
    setActionBusy(key);
    setActionError(null);
    try {
      const o = await fn();
      setOrder(o);
      events.emit({ type: 'orders_changed' });
      done?.(o);
      if (o.status !== 'delivered' && o.status !== 'cancelled') {
        api.orderRoute(orderId).then(setRoute).catch(() => undefined);
      }
    } catch (e) {
      setActionError(errorMessage(e));
      throw e;
    } finally {
      setActionBusy(null);
    }
  };

  const markDelivered = () => {
    if (!order) return;
    if (order.requires_otp) {
      setOtpOpen(true);
      return;
    }
    Alert.alert('Delivered?', `Confirm you handed over order #${order.order_number}.`, [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Yes, delivered',
        onPress: () =>
          run('delivered', () => api.delivered(orderId, null), () => {
            showToast(`Order #${order.order_number} delivered.`);
            router.back();
          }).catch(() => undefined),
      },
    ]);
  };

  const mapData = useMemo<MapData | null>(() => {
    if (!order) return null;
    const markers: MapData['markers'] = [];
    if (order.outlet?.lat != null && order.outlet?.lng != null)
      markers.push({ kind: 'outlet', lat: order.outlet.lat, lng: order.outlet.lng, label: `Store: ${order.outlet.name}` });
    if (order.customer?.lat != null && order.customer?.lng != null)
      markers.push({
        kind: 'customer',
        lat: order.customer.lat,
        lng: order.customer.lng,
        label: order.customer?.name ? `Customer: ${order.customer.name}` : 'Customer',
      });
    return { markers, line: route?.geometry ?? [], rider };
  }, [order, route, rider]);

  if (loading) {
    return (
      <View style={styles.center}>
        <ActivityIndicator size="large" color={colors.brand} />
      </View>
    );
  }
  if (!order) {
    return (
      <View style={styles.center}>
        <ErrorText text={loadError || 'Order not found.'} />
        <Button title="Try again" onPress={load} style={{ marginTop: space.lg }} />
      </View>
    );
  }

  const s = statusLabel(order);
  const finished = order.status === 'delivered' || order.status === 'cancelled';
  const pickedUp = order.picked_up || order.status === 'out_for_delivery';
  const navigateUrl = route?.navigate_url || order.navigate_url;
  // before pickup: to the store; after: to the customer
  const dest = pickedUp ? order.customer : order.outlet;
  const canNavigate = !finished && dest?.lat != null && dest?.lng != null;
  const navigate = () =>
    canNavigate ? openNavigation(dest.lat, dest.lng, vehicleType) : navigateUrl ? Linking.openURL(navigateUrl) : undefined;
  const address = customerAddress(order);

  return (
    <>
      <Stack.Screen options={{ title: `#${order.order_number}` }} />
      <ScrollView
        contentContainerStyle={styles.content}
        refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} colors={[colors.brand]} />}
      >
        <View style={styles.topRow}>
          <Chip label={s.label} color={s.color} bg={s.bg} />
          <Text style={styles.amount}>{rupees(order.total_amount)}</Text>
        </View>
        <Text style={styles.payment}>{order.payment}</Text>

        {order.failed_reason ? (
          <Banner tone="danger" text={`Reported: ${order.failed_reason}. The admin will decide the next step.`} />
        ) : null}

        {/* Map + route */}
        {mapData && !finished ? (
          <Card style={{ padding: 0, overflow: 'hidden' }}>
            <LeafletMap data={mapData} style={styles.map} />
            <View style={styles.routeInfo}>
              <View style={{ flex: 1 }}>
                <Text style={styles.routeLeg}>{route ? LEG_LABEL[route.leg] ?? 'Route' : 'Route'}</Text>
                <Text style={styles.routeNums}>
                  {route ? `${km(route.distance_km)} · ${minutes(route.duration_min)}` : 'Loading route…'}
                </Text>
                {route?.approximate ? <Text style={styles.approx}>Approximate (straight line)</Text> : null}
              </View>
              {canNavigate || navigateUrl ? (
                <Button title="Navigate" onPress={() => void navigate()} style={{ minWidth: 130 }} />
              ) : null}
            </View>
          </Card>
        ) : null}

        {/* Actions */}
        {!finished && !order.failed_reason ? (
          <Card style={{ gap: space.md }}>
            {!pickedUp ? (
              <>
                {!order.arrived_at_store ? (
                  <Button
                    title="Arrived at store"
                    big
                    variant="secondary"
                    loading={actionBusy === 'arrived'}
                    disabled={!!actionBusy}
                    onPress={() => run('arrived', () => api.arrived(orderId)).catch(() => undefined)}
                  />
                ) : (
                  <Text style={styles.done}>✓ You are at the store</Text>
                )}
                <Text style={[styles.readyText, { color: order.outlet_ready ? colors.success : colors.warning }]}>
                  {order.outlet_ready ? '✓ Store says the order is ready' : '… Store is still getting the order ready'}
                </Text>
                <Button
                  title="Picked up"
                  big
                  variant="success"
                  disabled={!order.can_pick_up || !!actionBusy}
                  loading={actionBusy === 'picked'}
                  onPress={() =>
                    run('picked', () => api.pickedUp(orderId), (o) => {
                      // start of the delivery: open Google Maps navigation to the customer straight away
                      if (o.customer?.lat != null && o.customer?.lng != null) {
                        void openNavigation(o.customer.lat, o.customer.lng, vehicleType);
                      }
                    }).catch(() => undefined)
                  }
                />
              </>
            ) : (
              <>
                <Button
                  title="Delivered"
                  big
                  variant="success"
                  disabled={!!actionBusy}
                  loading={actionBusy === 'delivered'}
                  onPress={markDelivered}
                />
                <Button
                  title="Could not deliver"
                  variant="outline"
                  disabled={!!actionBusy}
                  onPress={() => setFailOpen(true)}
                />
              </>
            )}
            <ErrorText text={actionError} />
          </Card>
        ) : null}

        {/* Customer */}
        <Card style={{ gap: space.sm }}>
          <Label>CUSTOMER</Label>
          <Text style={styles.big}>{order.customer?.name || '–'}</Text>
          {order.customer?.house ? <Text style={styles.house}>House / flat: {order.customer.house}</Text> : null}
          {order.customer?.line1 ? <Text style={styles.text}>{order.customer.line1}</Text> : null}
          {order.customer?.line2 ? <Text style={styles.text}>Landmark / area: {order.customer.line2}</Text> : null}
          <Text style={styles.textMuted}>{[order.customer?.city, order.customer?.zipcode].filter(Boolean).join(' – ')}</Text>
          {!address ? <Text style={styles.textMuted}>No address</Text> : null}
          {order.customer_note ? (
            <View style={styles.note}>
              <Text style={styles.noteLabel}>Customer note</Text>
              <Text style={styles.noteText}>{order.customer_note}</Text>
            </View>
          ) : null}
          {order.customer?.phone ? (
            <Button
              title={`Call customer`}
              variant="secondary"
              onPress={() => Linking.openURL(`tel:${order.customer.phone}`)}
            />
          ) : null}
        </Card>

        {/* Store */}
        <Card style={{ gap: space.sm }}>
          <Label>STORE</Label>
          <Text style={styles.big}>{order.outlet?.name}</Text>
          {order.outlet?.address ? <Text style={styles.text}>{order.outlet.address}</Text> : null}
          {order.outlet?.phone ? (
            <Button title="Call store" variant="outline" onPress={() => Linking.openURL(`tel:${order.outlet.phone}`)} />
          ) : null}
        </Card>

        {/* Items */}
        <Card>
          <Label>ITEMS ({order.item_count})</Label>
          {order.items?.map((it, i) => (
            <View key={`${it.name}-${i}`} style={styles.itemRow}>
              <Text style={styles.itemQty}>{it.quantity} ×</Text>
              <Text style={styles.itemName}>{it.name}</Text>
            </View>
          ))}
        </Card>

        <Card style={{ gap: 4 }}>
          <Label>DETAILS</Label>
          <Detail k="Store → customer" v={km(order.delivery_distance_km)} />
          <Detail k="Road distance" v={km(order.route_distance_km)} />
          {order.actual_distance_km != null ? <Detail k="Driven" v={km(order.actual_distance_km)} /> : null}
          {order.accepted_at ? <Detail k="Accepted" v={order.accepted_at} /> : null}
          {order.picked_up_at ? <Detail k="Picked up" v={order.picked_up_at} /> : null}
          {order.delivered_at ? <Detail k="Delivered" v={order.delivered_at} /> : null}
          {order.cancelled_at ? <Detail k="Cancelled" v={order.cancelled_at} /> : null}
        </Card>
      </ScrollView>

      <OtpSheet
        visible={otpOpen}
        onClose={() => setOtpOpen(false)}
        onSubmit={async (otp) => {
          await run('delivered', () => api.delivered(orderId, otp), () => {
            setOtpOpen(false);
            showToast(`Order #${order.order_number} delivered.`);
            router.back();
          });
        }}
      />

      <Sheet visible={failOpen} onClose={() => setFailOpen(false)}>
        <ReasonPicker
          title="Why could you not deliver?"
          reasons={FAIL_REASONS}
          submitLabel="Report"
          onCancel={() => setFailOpen(false)}
          onSubmit={async (reason) => {
            try {
              await run('failed', () => api.failed(orderId, reason), () => {
                setFailOpen(false);
                showToast('Reported. The admin will contact you.');
              });
            } catch (e) {
              throw new Error(errorMessage(e));
            }
          }}
        />
      </Sheet>
    </>
  );
}

function Detail({ k, v }: { k: string; v: string }) {
  return (
    <View style={styles.detailRow}>
      <Text style={styles.textMuted}>{k}</Text>
      <Text style={styles.detailV}>{v}</Text>
    </View>
  );
}

function OtpSheet({
  visible,
  onClose,
  onSubmit,
}: {
  visible: boolean;
  onClose: () => void;
  onSubmit: (otp: string) => Promise<void>;
}) {
  const [otp, setOtp] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (visible) {
      setOtp('');
      setError(null);
    }
  }, [visible]);

  const submit = async () => {
    setBusy(true);
    setError(null);
    try {
      await onSubmit(otp);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <Sheet visible={visible} onClose={onClose}>
      <Text style={styles.sheetTitle}>Delivery code</Text>
      <Text style={styles.text}>Ask the customer for the 4-digit code shown in their order.</Text>
      <TextInput
        style={styles.otp}
        value={otp}
        onChangeText={(t) => setOtp(t.replace(/\D/g, '').slice(0, 4))}
        keyboardType="number-pad"
        maxLength={4}
        autoFocus
        placeholder="••••"
        placeholderTextColor={colors.grey}
        onSubmitEditing={() => otp.length === 4 && submit()}
      />
      <ErrorText text={error} />
      <View style={{ flexDirection: 'row', gap: space.md, marginTop: space.lg }}>
        <Button title="Cancel" variant="outline" onPress={onClose} style={{ flex: 1 }} disabled={busy} />
        <Button
          title="Confirm"
          variant="success"
          onPress={submit}
          disabled={otp.length !== 4}
          loading={busy}
          style={{ flex: 1.4 }}
        />
      </View>
    </Sheet>
  );
}

const styles = StyleSheet.create({
  center: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: space.xl, backgroundColor: colors.bg },
  content: { padding: space.lg, gap: space.md, paddingBottom: 48 },
  topRow: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  amount: { fontSize: font.xxl, fontWeight: '900', color: colors.text },
  payment: { color: colors.success, fontWeight: '700', fontSize: font.md, textAlign: 'right', marginTop: -8 },
  map: { height: 260, borderRadius: 0 },
  routeInfo: { flexDirection: 'row', alignItems: 'center', padding: space.md, gap: space.md },
  routeLeg: { fontSize: font.sm, color: colors.textMuted, fontWeight: '700' },
  routeNums: { fontSize: font.xl, fontWeight: '900', color: colors.text },
  approx: { fontSize: font.sm, color: colors.warning, fontWeight: '700' },
  done: { fontSize: font.lg, color: colors.success, fontWeight: '800', textAlign: 'center' },
  readyText: { fontSize: font.md, fontWeight: '700', textAlign: 'center' },
  big: { fontSize: font.xl, fontWeight: '800', color: colors.text },
  house: { fontSize: font.lg, fontWeight: '800', color: colors.text },
  text: { fontSize: font.md, color: colors.text },
  textMuted: { fontSize: font.md, color: colors.textMuted },
  note: { backgroundColor: colors.warningLight, borderRadius: radius.md, padding: space.md },
  noteLabel: { fontSize: font.sm, fontWeight: '800', color: colors.warning },
  noteText: { fontSize: font.md, color: colors.text, marginTop: 2 },
  itemRow: { flexDirection: 'row', paddingVertical: 6, borderBottomWidth: 1, borderBottomColor: '#eef2f4' },
  itemQty: { width: 48, fontSize: font.lg, fontWeight: '800', color: colors.text },
  itemName: { flex: 1, fontSize: font.lg, color: colors.text },
  detailRow: { flexDirection: 'row', justifyContent: 'space-between', paddingVertical: 2 },
  detailV: { fontSize: font.md, fontWeight: '700', color: colors.text },
  sheetTitle: { fontSize: font.xl, fontWeight: '800', color: colors.text, marginBottom: space.sm },
  otp: {
    marginTop: space.lg,
    borderWidth: 2,
    borderColor: colors.brand,
    borderRadius: radius.md,
    backgroundColor: colors.white,
    fontSize: 36,
    letterSpacing: 16,
    textAlign: 'center',
    fontWeight: '900',
    minHeight: 72,
    color: colors.text,
  },
});
