import React, { useEffect, useRef, useState } from 'react';
import { Modal, ScrollView, StatusBar, StyleSheet, Text, View, type ScrollViewInstance } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { startOfferAlert, stopOfferAlert } from '../lib/alert';
import { getServerUrl } from '../lib/storage';
import { useAuth } from '../context/AuthContext';
import { km } from '../lib/format';
import type { Offer } from '../lib/types';
import { colors, font, radius, space } from '../theme';
import CountdownRing from './CountdownRing';
import ReasonPicker from './ReasonPicker';
import { Button, ErrorText } from './ui';

const REJECT_REASONS = ['Too far', 'Vehicle problem', 'Carrying other orders', 'Taking a break', 'Low fuel / charge'];

export default function OfferModal({
  offer,
  deadline,
  onAccept,
  onReject,
  onExpire,
}: {
  offer: Offer;
  deadline: number;
  onAccept: () => Promise<void>;
  onReject: (reason: string) => Promise<void>;
  onExpire: () => void;
}) {
  const insets = useSafeAreaInsets();
  const [now, setNow] = useState(Date.now());
  const [mode, setMode] = useState<'offer' | 'reject'>('offer');
  const scrollRef = useRef<ScrollViewInstance>(null);
  const [accepting, setAccepting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const expiredRef = useRef(false);

  const secondsLeft = Math.max(0, (deadline - now) / 1000);
  const total = offer.timeout_seconds || Math.max(1, Math.ceil(offer.seconds_left || 60));

  // Ring + vibrate while open, with the tone the admin chose (uploaded file first, else the built-in one).
  const settings = useAuth().profile?.settings;
  useEffect(() => {
    let cancelled = false;
    (async () => {
      const path = settings?.offer_tone_url;
      const url = path ? (/^https?:\/\//.test(path) ? path : `${(await getServerUrl()).replace(/\/+$/, '')}${path}`) : null;
      if (!cancelled) startOfferAlert({ tone: settings?.offer_tone, url });
    })();
    return () => {
      cancelled = true;
      stopOfferAlert();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    const t = setInterval(() => setNow(Date.now()), 250);
    return () => clearInterval(t);
  }, []);

  useEffect(() => {
    if (secondsLeft <= 0 && !expiredRef.current && !accepting) {
      expiredRef.current = true;
      stopOfferAlert();
      onExpire();
    }
  }, [secondsLeft, accepting, onExpire]);

  const accept = async () => {
    setAccepting(true);
    setError(null);
    stopOfferAlert();
    try {
      await onAccept();
    } catch (e) {
      setError((e as Error).message);
      setAccepting(false);
    }
  };

  return (
    <Modal visible animationType="slide" statusBarTranslucent onRequestClose={() => setMode('reject')}>
      <StatusBar barStyle="dark-content" />
      <ScrollView
        ref={scrollRef}
        // the reason list opens below the fold: bring it (and the Reject button) into view while the timer runs
        onContentSizeChange={() => mode === 'reject' && scrollRef.current?.scrollToEnd({ animated: true })}
        style={styles.root}
        contentContainerStyle={[styles.content, { paddingTop: insets.top + space.lg, paddingBottom: insets.bottom + space.lg }]}
      >
        <Text style={styles.heading}>New order</Text>
        <Text style={styles.orderNo}>#{offer.order_number}</Text>

        <View style={styles.ringWrap}>
          <CountdownRing secondsLeft={secondsLeft} total={total} />
        </View>

        <View style={styles.amountRow}>
          {/* order value is not shown on the offer: the rider decides on distance and items only */}
          <View style={styles.amountBox}>
            <Text style={styles.amount}>{offer.item_count}</Text>
            <Text style={styles.small}>{offer.item_count === 1 ? 'item' : 'items'}</Text>
          </View>
        </View>

        <View style={styles.block}>
          <Text style={styles.label}>PICK UP FROM</Text>
          <Text style={styles.place}>{offer.outlet?.name}</Text>
          {offer.outlet?.address ? <Text style={styles.addr}>{offer.outlet.address}</Text> : null}
          <Text style={styles.dist}>You → store: {km(offer.rider_to_outlet_km)}</Text>
        </View>

        <View style={styles.block}>
          <Text style={styles.label}>DELIVER TO</Text>
          <Text style={styles.place}>{offer.customer_area || '–'}</Text>
          <Text style={styles.dist}>Store → customer: {km(offer.delivery_distance_km)}</Text>
        </View>

        {mode === 'offer' ? (
          <View style={styles.actions}>
            <ErrorText text={error} />
            <Button title="Accept" variant="success" big onPress={accept} loading={accepting} />
            <Button
              title="Reject"
              variant="outline"
              onPress={() => setMode('reject')}
              disabled={accepting}
              style={{ marginTop: space.md }}
            />
          </View>
        ) : (
          <View style={[styles.block, { marginTop: space.lg }]}>
            <ReasonPicker
              title="Why are you rejecting?"
              reasons={REJECT_REASONS}
              submitLabel="Reject order"
              onSubmit={async (reason) => {
                stopOfferAlert();
                await onReject(reason);
              }}
              onCancel={() => setMode('offer')}
            />
          </View>
        )}
      </ScrollView>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: colors.bg },
  content: { paddingHorizontal: space.lg },
  heading: { fontSize: font.xxl, fontWeight: '900', color: colors.text, textAlign: 'center' },
  orderNo: { fontSize: font.md, color: colors.textMuted, textAlign: 'center', fontWeight: '600' },
  ringWrap: { alignItems: 'center', marginVertical: space.lg },
  amountRow: { flexDirection: 'row', gap: space.md },
  amountBox: {
    flex: 1,
    backgroundColor: colors.brandLight,
    borderRadius: radius.lg,
    padding: space.md,
    alignItems: 'center',
  },
  amount: { fontSize: font.xxl, fontWeight: '900', color: colors.text },
  small: { fontSize: font.sm, color: colors.textMuted, fontWeight: '600' },
  block: {
    backgroundColor: colors.card,
    borderRadius: radius.lg,
    padding: space.lg,
    marginTop: space.md,
    borderWidth: 1,
    borderColor: colors.border,
  },
  label: { fontSize: 12, fontWeight: '800', color: colors.textMuted, letterSpacing: 1 },
  place: { fontSize: font.xl, fontWeight: '800', color: colors.text, marginTop: 2 },
  addr: { fontSize: font.md, color: colors.textMuted, marginTop: 2 },
  dist: { fontSize: font.lg, fontWeight: '700', color: colors.brandDark, marginTop: space.sm },
  actions: { marginTop: space.xl },
});
