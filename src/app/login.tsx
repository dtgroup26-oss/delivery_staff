import React, { useEffect, useState } from 'react';
import {
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { useAuth } from '../context/AuthContext';
import { errorMessage } from '../lib/api';
import { defaultServerUrl, getServerUrl } from '../lib/storage';
import { appVersion } from '../lib/version';
import { Banner, Button, ErrorText } from '../components/ui';
import { colors, font, radius, space } from '../theme';

export default function LoginScreen() {
  const { login, loginMessage, clearLoginMessage } = useAuth();
  const [server, setServer] = useState('');
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [showPassword, setShowPassword] = useState(false);
  const [advanced, setAdvanced] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    getServerUrl().then(setServer);
  }, []);

  const submit = async () => {
    setError(null);
    clearLoginMessage();
    if (!phone.trim() || !password) {
      setError('Enter your phone number and password.');
      return;
    }
    if (!server.trim()) {
      setError('Enter the server address under Advanced.');
      setAdvanced(true);
      return;
    }
    setBusy(true);
    try {
      await login(server, phone, password);
    } catch (e) {
      setError(errorMessage(e));
    } finally {
      setBusy(false);
    }
  };

  return (
    <SafeAreaView style={styles.safe}>
      <KeyboardAvoidingView style={{ flex: 1 }} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
          <View style={styles.logo}>
            <Text style={styles.logoText}>Fresh & Safe</Text>
            <Text style={styles.logoSub}>Rider</Text>
          </View>

          {loginMessage ? <Banner tone="danger" text={loginMessage} onClose={clearLoginMessage} /> : null}

          <Text style={styles.label}>Phone number</Text>
          <TextInput
            style={styles.input}
            value={phone}
            onChangeText={setPhone}
            keyboardType="phone-pad"
            autoComplete="tel"
            textContentType="telephoneNumber"
            placeholder="10-digit mobile number"
            placeholderTextColor={colors.grey}
            maxLength={15}
          />

          <Text style={styles.label}>Password</Text>
          <View>
            <TextInput
              style={[styles.input, { paddingRight: 72 }]}
              value={password}
              onChangeText={setPassword}
              secureTextEntry={!showPassword}
              autoCapitalize="none"
              autoCorrect={false}
              autoComplete="password"
              placeholder="Password from your admin"
              placeholderTextColor={colors.grey}
              onSubmitEditing={submit}
              returnKeyType="go"
            />
            <Pressable style={styles.showBtn} onPress={() => setShowPassword((s) => !s)} hitSlop={8}>
              <Text style={styles.showText}>{showPassword ? 'Hide' : 'Show'}</Text>
            </Pressable>
          </View>

          <ErrorText text={error} />

          <Button title="Log in" big onPress={submit} loading={busy} style={{ marginTop: space.lg }} />

          {/* Server address can only be changed in development builds (stops riders being sent to a fake server) */}
          {__DEV__ ? (
          <Pressable onPress={() => setAdvanced((a) => !a)} style={styles.advToggle} hitSlop={8}>
            <Text style={styles.advText}>{advanced ? '▾ Advanced' : '▸ Advanced'}</Text>
          </Pressable>
          ) : null}
          {__DEV__ && advanced ? (
            <View>
              <Text style={styles.label}>Server address</Text>
              <TextInput
                style={styles.input}
                value={server}
                onChangeText={setServer}
                autoCapitalize="none"
                autoCorrect={false}
                keyboardType="url"
                placeholder="https://api.freshandsafeonline.com"
                placeholderTextColor={colors.grey}
              />
              <Pressable onPress={() => setServer(defaultServerUrl())} hitSlop={8}>
                <Text style={styles.reset}>Reset to default ({defaultServerUrl()})</Text>
              </Pressable>
            </View>
          ) : null}

          <Text style={styles.footer}>
            Forgot your password? Ask your admin to reset it.{'\n'}Version {appVersion()}
          </Text>
        </ScrollView>
      </KeyboardAvoidingView>
    </SafeAreaView>
  );
}

const styles = StyleSheet.create({
  safe: { flex: 1, backgroundColor: colors.bg },
  content: { padding: space.xl, gap: space.xs },
  logo: {
    backgroundColor: colors.brand,
    borderRadius: radius.lg,
    paddingVertical: space.xl,
    alignItems: 'center',
    marginBottom: space.lg,
    marginTop: space.lg,
  },
  logoText: { fontSize: 32, fontWeight: '900', color: colors.text },
  logoSub: { fontSize: font.xl, fontWeight: '700', color: colors.text, letterSpacing: 4 },
  label: { fontSize: font.md, fontWeight: '700', color: colors.text, marginTop: space.md, marginBottom: space.xs },
  input: {
    backgroundColor: colors.white,
    borderWidth: 1.5,
    borderColor: colors.border,
    borderRadius: radius.md,
    paddingHorizontal: space.md,
    fontSize: font.lg,
    minHeight: 56,
    color: colors.text,
  },
  showBtn: { position: 'absolute', right: 12, top: 0, bottom: 0, justifyContent: 'center' },
  showText: { color: colors.brandDark, fontWeight: '800', fontSize: font.md },
  advToggle: { marginTop: space.xl, paddingVertical: space.sm },
  advText: { fontSize: font.md, color: colors.textMuted, fontWeight: '700' },
  reset: { color: colors.brandDark, marginTop: space.sm, fontWeight: '600' },
  footer: { marginTop: space.xl, color: colors.textMuted, textAlign: 'center', fontSize: font.sm },
});
