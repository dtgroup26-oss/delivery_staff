import type { Order, OrderStatus } from './types';
import { colors } from '../theme';

export function km(v: number | null | undefined): string {
  if (v == null || isNaN(Number(v))) return '–';
  return `${Number(v).toFixed(1)} km`;
}

export function minutes(v: number | null | undefined): string {
  if (v == null || isNaN(Number(v))) return '–';
  const m = Math.round(Number(v));
  if (m < 60) return `${m} min`;
  return `${Math.floor(m / 60)} h ${m % 60} min`;
}

export function rupees(v: number | null | undefined): string {
  if (v == null) return '–';
  return `₹${Number(v).toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;
}

export function timeOfDay(iso: string | null | undefined): string {
  if (!iso) return '';
  const d = new Date(iso);
  if (isNaN(d.getTime())) return iso;
  return d.toLocaleTimeString('en-IN', { hour: 'numeric', minute: '2-digit' });
}

export function customerAddress(o: Order): string {
  const c = o.customer;
  return [c.house, c.line1, c.line2, c.city, c.zipcode].filter((p) => p && String(p).trim()).join(', ');
}

/** Human status for the rider, combining the order status with rider-side flags. */
export function statusLabel(o: Order): { label: string; color: string; bg: string } {
  const s: OrderStatus = o.status;
  if (s === 'cancelled') return { label: 'Cancelled', color: colors.danger, bg: colors.dangerLight };
  if (s === 'delivered') return { label: 'Delivered', color: colors.success, bg: colors.successLight };
  if (o.failed_reason) return { label: 'Could not deliver', color: colors.danger, bg: colors.dangerLight };
  if (s === 'out_for_delivery' || o.picked_up)
    return { label: 'On the way to customer', color: colors.brandDark, bg: colors.brandLight };
  if (o.outlet_ready || s === 'ready_for_pickup')
    return { label: 'Ready for pickup', color: colors.success, bg: colors.successLight };
  if (o.arrived_at_store) return { label: 'At store – waiting', color: colors.warning, bg: colors.warningLight };
  if (s === 'preparing') return { label: 'Store preparing', color: colors.warning, bg: colors.warningLight };
  return { label: 'Go to store', color: colors.text, bg: '#e8edf1' };
}
