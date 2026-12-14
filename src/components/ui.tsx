import React from 'react';
import {
  ActivityIndicator,
  Pressable,
  StyleSheet,
  Text,
  View,
  type StyleProp,
  type TextStyle,
  type ViewStyle,
} from 'react-native';
import { colors, font, radius, space } from '../theme';

type Variant = 'primary' | 'secondary' | 'success' | 'danger' | 'outline' | 'ghost';

const variantStyle: Record<Variant, { bg: string; fg: string; border?: string }> = {
  primary: { bg: colors.brand, fg: colors.text },
  secondary: { bg: colors.brandLight, fg: colors.text, border: colors.brand },
  success: { bg: colors.success, fg: colors.white },
  danger: { bg: colors.danger, fg: colors.white },
  outline: { bg: colors.white, fg: colors.text, border: colors.border },
  ghost: { bg: 'transparent', fg: colors.brandDark },
};

export function Button({
  title,
  onPress,
  variant = 'primary',
  disabled,
  loading,
  style,
  big,
  small,
}: {
  title: string;
  onPress?: () => void;
  variant?: Variant;
  disabled?: boolean;
  loading?: boolean;
  style?: StyleProp<ViewStyle>;
  big?: boolean;
  small?: boolean;
}) {
  const v = variantStyle[variant];
  const isDisabled = disabled || loading;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled: !!isDisabled }}
      onPress={onPress}
      disabled={isDisabled}
      style={({ pressed }) => [
        styles.btn,
        big && styles.btnBig,
        small && styles.btnSmall,
        { backgroundColor: v.bg, borderColor: v.border ?? v.bg },
        isDisabled && styles.disabled,
        pressed && !isDisabled && styles.pressed,
        style,
      ]}
    >
      {loading ? (
        <ActivityIndicator color={v.fg} />
      ) : (
        <Text style={[styles.btnText, big && styles.btnTextBig, small && styles.btnTextSmall, { color: v.fg }]}>
          {title}
        </Text>
      )}
    </Pressable>
  );
}

export function Card({ children, style }: { children: React.ReactNode; style?: StyleProp<ViewStyle> }) {
  return <View style={[styles.card, style]}>{children}</View>;
}

export function Chip({
  label,
  color = colors.text,
  bg = '#e8edf1',
  style,
}: {
  label: string;
  color?: string;
  bg?: string;
  style?: StyleProp<ViewStyle>;
}) {
  return (
    <View style={[styles.chip, { backgroundColor: bg }, style]}>
      <Text style={[styles.chipText, { color }]}>{label}</Text>
    </View>
  );
}

export function Banner({
  text,
  tone = 'warning',
  action,
  onAction,
  onClose,
}: {
  text: string;
  tone?: 'warning' | 'danger' | 'info' | 'success';
  action?: string;
  onAction?: () => void;
  onClose?: () => void;
}) {
  const palette = {
    warning: { bg: colors.warningLight, fg: colors.warning },
    danger: { bg: colors.dangerLight, fg: colors.danger },
    info: { bg: colors.brandLight, fg: colors.brandDark },
    success: { bg: colors.successLight, fg: colors.success },
  }[tone];
  return (
    <View style={[styles.banner, { backgroundColor: palette.bg, borderLeftColor: palette.fg }]}>
      <Text style={[styles.bannerText, { color: colors.text }]}>{text}</Text>
      <View style={styles.bannerActions}>
        {action && onAction ? (
          <Pressable onPress={onAction} hitSlop={10} style={styles.bannerBtn}>
            <Text style={[styles.bannerBtnText, { color: palette.fg }]}>{action}</Text>
          </Pressable>
        ) : null}
        {onClose ? (
          <Pressable onPress={onClose} hitSlop={10} style={styles.bannerBtn} accessibilityLabel="Dismiss">
            <Text style={[styles.bannerBtnText, { color: colors.textMuted }]}>✕</Text>
          </Pressable>
        ) : null}
      </View>
    </View>
  );
}

export function Label({ children, style }: { children: React.ReactNode; style?: StyleProp<TextStyle> }) {
  return <Text style={[styles.label, style]}>{children}</Text>;
}

export function Row({ children, style }: { children: React.ReactNode; style?: StyleProp<ViewStyle> }) {
  return <View style={[styles.row, style]}>{children}</View>;
}

export function ErrorText({ text }: { text: string | null | undefined }) {
  if (!text) return null;
  return <Text style={styles.error}>{text}</Text>;
}

const styles = StyleSheet.create({
  btn: {
    minHeight: 52,
    borderRadius: radius.md,
    paddingHorizontal: space.lg,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: 1.5,
  },
  btnBig: { minHeight: 64 },
  btnSmall: { minHeight: 40, paddingHorizontal: space.md },
  btnText: { fontSize: font.lg, fontWeight: '700' },
  btnTextBig: { fontSize: font.xl },
  btnTextSmall: { fontSize: font.sm },
  disabled: { opacity: 0.45 },
  pressed: { opacity: 0.8 },
  card: {
    backgroundColor: colors.card,
    borderRadius: radius.lg,
    padding: space.lg,
    borderWidth: 1,
    borderColor: colors.border,
  },
  chip: { alignSelf: 'flex-start', paddingHorizontal: 10, paddingVertical: 5, borderRadius: 999 },
  chipText: { fontSize: font.sm, fontWeight: '700' },
  banner: {
    borderRadius: radius.md,
    padding: space.md,
    borderLeftWidth: 5,
    flexDirection: 'row',
    alignItems: 'center',
    gap: space.sm,
  },
  bannerText: { flex: 1, fontSize: font.md, fontWeight: '600' },
  bannerActions: { flexDirection: 'row', alignItems: 'center', gap: space.sm },
  bannerBtn: { paddingHorizontal: 6, paddingVertical: 6 },
  bannerBtnText: { fontSize: font.md, fontWeight: '800' },
  label: { fontSize: font.sm, color: colors.textMuted, fontWeight: '600', marginBottom: 2 },
  row: { flexDirection: 'row', alignItems: 'center', gap: space.sm },
  error: { color: colors.danger, fontSize: font.md, fontWeight: '600', marginTop: space.sm },
});
