import * as Application from 'expo-application';
import Constants from 'expo-constants';

export function appVersion(): string {
  return Application.nativeApplicationVersion || Constants.expoConfig?.version || '0.0.0';
}

/** Compare dotted versions ("1.2.10" > "1.2.9"). Ignores pre-release/build suffixes. Returns -1, 0, 1. */
export function compareVersions(a: string, b: string): number {
  const parse = (v: string) =>
    v
      .trim()
      .replace(/^v/i, '')
      .split(/[-+]/)[0]
      .split('.')
      .map((p) => parseInt(p, 10) || 0);
  const pa = parse(a);
  const pb = parse(b);
  const len = Math.max(pa.length, pb.length, 3);
  for (let i = 0; i < len; i++) {
    const x = pa[i] ?? 0;
    const y = pb[i] ?? 0;
    if (x !== y) return x < y ? -1 : 1;
  }
  return 0;
}

export type UpdateState = 'ok' | 'optional' | 'required';

export function updateState(current: string, latest?: string | null, min?: string | null): UpdateState {
  if (min && compareVersions(current, min) < 0) return 'required';
  if (latest && compareVersions(current, latest) < 0) return 'optional';
  return 'ok';
}
