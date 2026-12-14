import type { LiveEvent } from './types';

type Listener = (e: LiveEvent) => void;
const listeners = new Set<Listener>();

/** Tiny in-app event bus: WebSocket messages, push notifications and local actions all go through it. */
export const events = {
  emit(e: LiveEvent) {
    listeners.forEach((l) => {
      try {
        l(e);
      } catch (err) {
        console.warn('event listener failed', err);
      }
    });
  },
  on(l: Listener) {
    listeners.add(l);
    return () => {
      listeners.delete(l);
    };
  },
};

/** Events that mean "active orders changed, reload". */
export const ORDER_EVENTS = new Set([
  'order_assigned',
  'order_removed',
  'order_cancelled',
  'order_ready',
  'order_updated',
  'orders_changed', // local
]);
