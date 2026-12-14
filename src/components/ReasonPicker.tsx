import React, { useState } from 'react';
import { Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { colors, font, radius, space } from '../theme';
import { Button, ErrorText } from './ui';

/** Quick reason chips + "Other" free text. Used for reject-offer and could-not-deliver. */
export default function ReasonPicker({
  title,
  reasons,
  submitLabel,
  submitVariant = 'danger',
  onSubmit,
  onCancel,
}: {
  title: string;
  reasons: string[];
  submitLabel: string;
  submitVariant?: 'danger' | 'primary';
  onSubmit: (reason: string) => Promise<void>;
  onCancel: () => void;
}) {
  const [selected, setSelected] = useState<string | null>(null);
  const [other, setOther] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const isOther = selected === 'Other';
  const reason = isOther ? other.trim() : selected;

  const submit = async () => {
    if (!reason) return;
    setBusy(true);
    setError(null);
    try {
      await onSubmit(reason);
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  };

  return (
    <View>
      <Text style={styles.title}>{title}</Text>
      <View style={styles.chips}>
        {[...reasons, 'Other'].map((r) => {
          const on = selected === r;
          return (
            <Pressable
              key={r}
              onPress={() => setSelected(r)}
              style={[styles.chip, on && styles.chipOn]}
              accessibilityRole="radio"
              accessibilityState={{ selected: on }}
            >
              <Text style={[styles.chipText, on && styles.chipTextOn]}>{r}</Text>
            </Pressable>
          );
        })}
      </View>
      {isOther ? (
        <TextInput
          style={styles.input}
          placeholder="Type the reason"
          placeholderTextColor={colors.grey}
          value={other}
          onChangeText={setOther}
          autoFocus
          maxLength={200}
        />
      ) : null}
      <ErrorText text={error} />
      <View style={styles.actions}>
        <Button title="Back" variant="outline" onPress={onCancel} style={{ flex: 1 }} disabled={busy} />
        <Button
          title={submitLabel}
          variant={submitVariant}
          onPress={submit}
          disabled={!reason}
          loading={busy}
          style={{ flex: 1.4 }}
        />
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  title: { fontSize: font.xl, fontWeight: '800', color: colors.text, marginBottom: space.md },
  chips: { flexDirection: 'row', flexWrap: 'wrap', gap: space.sm },
  chip: {
    borderWidth: 1.5,
    borderColor: colors.border,
    borderRadius: 999,
    paddingVertical: 12,
    paddingHorizontal: 16,
    backgroundColor: colors.white,
  },
  chipOn: { borderColor: colors.brandDark, backgroundColor: colors.brandLight },
  chipText: { fontSize: font.md, color: colors.text, fontWeight: '600' },
  chipTextOn: { color: colors.text, fontWeight: '800' },
  input: {
    marginTop: space.md,
    borderWidth: 1.5,
    borderColor: colors.border,
    borderRadius: radius.md,
    padding: space.md,
    fontSize: font.md,
    color: colors.text,
    minHeight: 52,
  },
  actions: { flexDirection: 'row', gap: space.md, marginTop: space.lg },
});
