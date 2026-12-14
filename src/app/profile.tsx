import React, { useEffect, useState } from 'react';
import { Alert, Linking, Platform, ScrollView, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../context/AuthContext';
import { getLocationPermissions, queuedPointCount } from '../lib/location';
import { getServerUrl } from '../lib/storage';
import { appVersion } from '../lib/version';
import { Button, Card, Label } from '../components/ui';
import { UpdateBanner } from '../components/UpdateGate';
import { colors, font, space } from '../theme';

export default function ProfileScreen() {
  const { profile, logout } = useAuth();
  const [server, setServer] = useState('');
  const [perm, setPerm] = useState<string>('');
  const [queued, setQueued] = useState(0);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    getServerUrl().then(setServer);
    getLocationPermissions().then((p) =>
      setPerm(p.background ? 'Allowed all the time' : p.foreground ? 'Only while using the app' : 'Not allowed'),
    );
    queuedPointCount().then(setQueued);
  }, []);

  const confirmLogout = () =>
    Alert.alert('Log out?', 'You will go offline and stop getting orders.', [
      { text: 'Cancel', style: 'cancel' },
      {
        text: 'Log out',
        style: 'destructive',
        onPress: async () => {
          setBusy(true);
          await logout();
        },
      },
    ]);

  const openBattery = async () => {
    if (Platform.OS !== 'android') return;
    try {
      await Linking.sendIntent('android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS');
    } catch {
      Linking.openSettings();
    }
  };

  return (
    <ScrollView contentContainerStyle={styles.content}>
      <UpdateBanner />
      <Card style={{ gap: space.sm }}>
        <Text style={styles.name}>{profile?.name}</Text>
        <Text style={styles.text}>{profile?.phone}</Text>
        <Row k="Vehicle" v={[profile?.vehicle_type, profile?.vehicle_number].filter(Boolean).join(' · ') || '–'} />
        <Row k="Store" v={profile?.outlet?.name ?? '–'} />
        <Row k="Status" v={profile?.is_online ? 'Online' : 'Offline'} />
      </Card>

      {profile?.documents?.length ? (
        <Card style={{ gap: 4 }}>
          <Label>DOCUMENTS</Label>
          {profile.documents.map((d) => (
            <Row
              key={d.document}
              k={d.document}
              v={d.expired ? `Expired ${d.expiry}` : `${d.expiry} (${d.days_left} days)`}
              danger={d.expired || d.days_left <= 15}
            />
          ))}
        </Card>
      ) : null}

      <Card style={{ gap: space.sm }}>
        <Label>PHONE SETTINGS</Label>
        <Row k="Location" v={perm} danger={perm !== 'Allowed all the time'} />
        {queued ? <Row k="Location points waiting" v={String(queued)} /> : null}
        <Button title="App settings (location, notifications)" variant="outline" small onPress={() => Linking.openSettings()} />
        <Button title="Battery optimisation" variant="outline" small onPress={openBattery} />
        <Text style={styles.hint}>
          For orders to ring with the screen off: Location → “Allow all the time”, Notifications → on, Battery → “Don’t
          optimise” / “Unrestricted”.
        </Text>
      </Card>

      <Card style={{ gap: 4 }}>
        <Label>APP</Label>
        <Row k="Version" v={appVersion()} />
        {profile?.app?.latest_version ? <Row k="Latest" v={profile.app.latest_version} /> : null}
        {__DEV__ ? <Row k="Server" v={server} /> : null}
      </Card>

      <Button title="Log out" variant="danger" onPress={confirmLogout} loading={busy} />
    </ScrollView>
  );
}

function Row({ k, v, danger }: { k: string; v: string; danger?: boolean }) {
  return (
    <View style={styles.row}>
      <Text style={styles.k}>{k}</Text>
      <Text style={[styles.v, danger && { color: colors.danger }]} numberOfLines={2}>
        {v}
      </Text>
    </View>
  );
}

const styles = StyleSheet.create({
  content: { padding: space.lg, gap: space.md, paddingBottom: 48 },
  name: { fontSize: font.xxl, fontWeight: '900', color: colors.text },
  text: { fontSize: font.lg, color: colors.text },
  row: { flexDirection: 'row', justifyContent: 'space-between', paddingVertical: 4, gap: space.md },
  k: { fontSize: font.md, color: colors.textMuted },
  v: { fontSize: font.md, fontWeight: '700', color: colors.text, flexShrink: 1, textAlign: 'right' },
  hint: { fontSize: font.sm, color: colors.textMuted },
});
