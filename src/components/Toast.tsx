import React, { useEffect } from 'react';
import { Pressable, StyleSheet, Text } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { colors, font, radius } from '../theme';

export default function Toast({ message, onHide }: { message: string | null; onHide: () => void }) {
  const insets = useSafeAreaInsets();
  useEffect(() => {
    if (!message) return;
    const t = setTimeout(onHide, 4000);
    return () => clearTimeout(t);
  }, [message, onHide]);
  if (!message) return null;
  return (
    <Pressable onPress={onHide} style={[styles.toast, { bottom: insets.bottom + 24 }]}>
      <Text style={styles.text}>{message}</Text>
    </Pressable>
  );
}

const styles = StyleSheet.create({
  toast: {
    position: 'absolute',
    left: 16,
    right: 16,
    backgroundColor: colors.text,
    borderRadius: radius.md,
    paddingVertical: 14,
    paddingHorizontal: 16,
    elevation: 8,
  },
  text: { color: colors.white, fontSize: font.md, fontWeight: '600', textAlign: 'center' },
});
