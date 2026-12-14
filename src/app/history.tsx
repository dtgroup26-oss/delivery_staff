import React, { useCallback, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, FlatList, Pressable, RefreshControl, StyleSheet, Text, View } from 'react-native';
import { router } from 'expo-router';
import { api, errorMessage } from '../lib/api';
import { km, minutes, rupees, statusLabel } from '../lib/format';
import type { Order } from '../lib/types';
import { Chip, ErrorText } from '../components/ui';
import { colors, font, radius, space } from '../theme';

const LIMIT = 20;

export default function HistoryScreen() {
  const [orders, setOrders] = useState<Order[]>([]);
  const [page, setPage] = useState(0);
  const [pages, setPages] = useState(1);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(false);
  const [refreshing, setRefreshing] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const busy = useRef(false);

  const loadPage = useCallback(async (p: number, replace: boolean) => {
    if (busy.current) return;
    busy.current = true;
    setLoading(true);
    try {
      const res = await api.history(p, LIMIT);
      setOrders((prev) => {
        const merged = replace ? res.orders : [...prev, ...res.orders];
        const seen = new Set<number>();
        return merged.filter((o) => (seen.has(o.id) ? false : (seen.add(o.id), true)));
      });
      setPage(res.page || p);
      setPages(res.pages || 1);
      setTotal(res.total || 0);
      setError(null);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      busy.current = false;
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadPage(1, true);
  }, [loadPage]);

  const onRefresh = async () => {
    setRefreshing(true);
    await loadPage(1, true);
    setRefreshing(false);
  };

  const onEnd = () => {
    if (!loading && page < pages) loadPage(page + 1, false);
  };

  return (
    <FlatList
      data={orders}
      keyExtractor={(o) => String(o.id)}
      contentContainerStyle={styles.list}
      onEndReached={onEnd}
      onEndReachedThreshold={0.4}
      refreshControl={<RefreshControl refreshing={refreshing} onRefresh={onRefresh} colors={[colors.brand]} />}
      ListHeaderComponent={
        <View>
          {total ? <Text style={styles.total}>{total} orders</Text> : null}
          <ErrorText text={error} />
        </View>
      }
      ItemSeparatorComponent={() => <View style={{ height: space.sm }} />}
      ListEmptyComponent={!loading ? <Text style={styles.empty}>No past orders yet.</Text> : undefined}
      ListFooterComponent={loading && !refreshing ? <ActivityIndicator style={{ margin: space.lg }} color={colors.brand} /> : undefined}
      renderItem={({ item }) => {
        const s = statusLabel(item);
        const when = item.delivered_at || item.cancelled_at || item.accepted_at || '';
        return (
          <Pressable
            onPress={() => router.push({ pathname: '/order/[id]', params: { id: String(item.id) } })}
            style={styles.row}
          >
            <View style={styles.rowTop}>
              <Text style={styles.no}>#{item.order_number}</Text>
              <Chip label={s.label} color={s.color} bg={s.bg} />
            </View>
            <Text style={styles.muted}>{when}</Text>
            <Text style={styles.meta}>
              {km(item.actual_distance_km ?? item.route_distance_km ?? item.delivery_distance_km)}
              {item.minutes_taken != null ? ` · ${minutes(item.minutes_taken)}` : ''} · {rupees(item.total_amount)}
            </Text>
            {item.customer?.name ? <Text style={styles.muted}>{item.customer.name}</Text> : null}
          </Pressable>
        );
      }}
    />
  );
}

const styles = StyleSheet.create({
  list: { padding: space.lg, paddingBottom: 48 },
  total: { fontSize: font.md, color: colors.textMuted, fontWeight: '700', marginBottom: space.sm },
  empty: { textAlign: 'center', marginTop: space.xl, color: colors.textMuted, fontSize: font.md },
  row: {
    backgroundColor: colors.card,
    borderRadius: radius.md,
    padding: space.md,
    borderWidth: 1,
    borderColor: colors.border,
    gap: 2,
  },
  rowTop: { flexDirection: 'row', justifyContent: 'space-between', alignItems: 'center' },
  no: { fontSize: font.lg, fontWeight: '900', color: colors.text },
  muted: { fontSize: font.sm, color: colors.textMuted },
  meta: { fontSize: font.md, fontWeight: '700', color: colors.text },
});
