import React, { useCallback, useEffect, useState } from 'react';
import { RefreshControl, ScrollView, StyleSheet, Text, View } from 'react-native';
import { api, errorMessage } from '../lib/api';
import { km, minutes } from '../lib/format';
import type { Stats, StatsPeriod } from '../lib/types';
import { Card, ErrorText } from '../components/ui';
import { colors, font, space } from '../theme';

export default function StatsScreen() {
  const [stats, setStats] = useState<Stats | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [refreshing, setRefreshing] = useState(false);

  const load = useCallback(async () => {
    try {
      setStats(await api.stats());
      setError(null);
    } catch (e) {
      setError(errorMessage(e));
    }
  }, []);

  useEffect(() => {
    load();
  }, [load]);

  return (
    <ScrollView
      contentContainerStyle={styles.content}
      refreshControl={
        <RefreshControl
          refreshing={refreshing}
          onRefresh={async () => {
            setRefreshing(true);
            await load();
            setRefreshing(false);
          }}
          colors={[colors.brand]}
        />
      }
    >
      <ErrorText text={error} />
      {stats ? (
        <>
          <Period title="Today" p={stats.today} />
          <Period title="This week" p={stats.week} />
          <Period title="This month" p={stats.month} />
        </>
      ) : null}
    </ScrollView>
  );
}

function Period({ title, p }: { title: string; p: StatsPeriod }) {
  return (
    <Card>
      <Text style={styles.title}>{title}</Text>
      <View style={styles.grid}>
        <Cell label="Deliveries" value={String(p?.deliveries ?? 0)} />
        <Cell label="Delivery km" value={km(p?.delivery_km)} />
        <Cell label="Total km on duty" value={km(p?.total_km)} />
        <Cell label="Avg time" value={minutes(p?.avg_minutes)} />
        <Cell label="Rejected" value={String(p?.rejected ?? 0)} />
      </View>
    </Card>
  );
}

function Cell({ label, value }: { label: string; value: string }) {
  return (
    <View style={styles.cell}>
      <Text style={styles.value}>{value}</Text>
      <Text style={styles.label}>{label}</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  content: { padding: space.lg, gap: space.md, paddingBottom: 48 },
  title: { fontSize: font.xl, fontWeight: '900', color: colors.text, marginBottom: space.sm },
  grid: { flexDirection: 'row', flexWrap: 'wrap' },
  cell: { width: '50%', paddingVertical: space.sm },
  value: { fontSize: font.xl, fontWeight: '800', color: colors.text },
  label: { fontSize: font.sm, color: colors.textMuted, fontWeight: '600' },
});
