import React, { useState } from 'react';
import { Linking, StyleSheet, Text, View } from 'react-native';
import { useAuth } from '../context/AuthContext';
import { appVersion, updateState } from '../lib/version';
import { colors, font, space } from '../theme';
import { Banner, Button } from './ui';

export function useUpdateInfo() {
  const { profile } = useAuth();
  const current = appVersion();
  const app = profile?.app;
  return {
    current,
    latest: app?.latest_version ?? null,
    // Only a secure https link is opened (riders install whatever it points to)
    apkUrl: app?.apk_url && /^https:\/\//i.test(app.apk_url) ? app.apk_url : null,
    state: app ? updateState(current, app.latest_version, app.min_version) : ('ok' as const),
  };
}

/** Blocks the whole app when the installed version is below the server's min_version. */
export function UpdateGate({ children }: { children: React.ReactNode }) {
  const { state, current, latest, apkUrl } = useUpdateInfo();
  if (state !== 'required') return <>{children}</>;
  return (
    <View style={styles.block}>
      <Text style={styles.title}>Update required</Text>
      <Text style={styles.text}>
        This version ({current}) is too old. Please install the new version{latest ? ` (${latest})` : ''} to keep
        receiving orders.
      </Text>
      {apkUrl ? (
        <Button title="Download update" big onPress={() => Linking.openURL(apkUrl)} style={{ alignSelf: 'stretch' }} />
      ) : (
        <Text style={styles.text}>Ask your admin for the new app file.</Text>
      )}
      <Text style={styles.hint}>
        After downloading, open the file and tap Install. If asked, allow installing from this source.
      </Text>
    </View>
  );
}

let dismissedFor: string | null = null;

/** Dismissible banner when a newer (optional) version exists. */
export function UpdateBanner() {
  const { state, latest, apkUrl } = useUpdateInfo();
  const [, force] = useState(0);
  if (state !== 'optional' || !latest || dismissedFor === latest) return null;
  return (
    <Banner
      tone="info"
      text={`New app version ${latest} is available.`}
      action={apkUrl ? 'Download' : undefined}
      onAction={apkUrl ? () => Linking.openURL(apkUrl) : undefined}
      onClose={() => {
        dismissedFor = latest;
        force((n) => n + 1);
      }}
    />
  );
}

const styles = StyleSheet.create({
  block: {
    flex: 1,
    backgroundColor: colors.bg,
    alignItems: 'center',
    justifyContent: 'center',
    padding: space.xl,
    gap: space.lg,
  },
  title: { fontSize: font.xxl, fontWeight: '900', color: colors.text },
  text: { fontSize: font.lg, color: colors.text, textAlign: 'center' },
  hint: { fontSize: font.sm, color: colors.textMuted, textAlign: 'center' },
});
