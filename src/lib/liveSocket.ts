import { getServerUrl, getToken } from './storage';
import { events } from './events';
import type { LiveEvent } from './types';

const PING_MS = 25000;
const MAX_BACKOFF_MS = 30000;

/**
 * WebSocket to /ws/rider. Logs in with {type:"auth", token} as the first message (the token is not put
 * in the URL, which servers log), pings every 25 s and reconnects with backoff. Code 4401 = login refused.
 * Messages are JSON objects with `type`; they are forwarded to the event bus.
 */
export class LiveSocket {
  private ws: WebSocket | null = null;
  private pingTimer: ReturnType<typeof setInterval> | null = null;
  private retryTimer: ReturnType<typeof setTimeout> | null = null;
  private attempt = 0;
  private stopped = true;
  private authRefused = false;
  /** True while connect() waits for the token: stops start()+kick() opening two sockets. */
  private connecting = false;

  start() {
    if (!this.stopped) return;
    this.stopped = false;
    this.authRefused = false;
    this.attempt = 0;
    void this.connect();
  }

  stop() {
    this.stopped = true;
    this.clearTimers();
    if (this.ws) {
      const ws = this.ws;
      this.ws = null;
      ws.onclose = null;
      ws.onerror = null;
      ws.onmessage = null;
      try {
        ws.close();
      } catch {
        // ignore
      }
    }
  }

  /** Reconnect now (e.g. app came to foreground). */
  kick() {
    if (this.stopped) return;
    if (this.connecting) return;
    if (this.ws && (this.ws.readyState === WebSocket.OPEN || this.ws.readyState === WebSocket.CONNECTING)) return;
    this.clearTimers();
    this.authRefused = false;
    this.attempt = 0;
    void this.connect();
  }

  private clearTimers() {
    if (this.pingTimer) clearInterval(this.pingTimer);
    if (this.retryTimer) clearTimeout(this.retryTimer);
    this.pingTimer = null;
    this.retryTimer = null;
  }

  private async connect() {
    if (this.connecting) return;
    this.connecting = true;
    let token: string | null;
    let server: string;
    try {
      token = await getToken();
      server = await getServerUrl();
    } finally {
      this.connecting = false;
    }
    if (!token || this.stopped) return;
    if (this.ws && (this.ws.readyState === WebSocket.OPEN || this.ws.readyState === WebSocket.CONNECTING)) return;
    const wsUrl = `${server.replace(/^http/i, 'ws')}/ws/rider`;
    let ws: WebSocket;
    try {
      ws = new WebSocket(wsUrl);
    } catch {
      this.scheduleReconnect();
      return;
    }
    this.ws = ws;

    ws.onopen = () => {
      this.attempt = 0;
      try {
        ws.send(JSON.stringify({ type: 'auth', token }));
      } catch {
        // onclose follows
      }
      this.pingTimer = setInterval(() => {
        try {
          if (ws.readyState === WebSocket.OPEN) ws.send('ping');
        } catch {
          // ignore
        }
      }, PING_MS);
    };

    ws.onmessage = (msg) => {
      if (typeof msg.data !== 'string') return;
      if (msg.data === 'pong' || msg.data === 'ping') return;
      try {
        const parsed = JSON.parse(msg.data) as LiveEvent;
        if (parsed && typeof parsed.type === 'string' && parsed.type !== 'auth_ok') events.emit(parsed);
      } catch {
        // not JSON (e.g. "pong"): ignore
      }
    };

    ws.onerror = () => {
      // onclose follows
    };

    ws.onclose = (e) => {
      if (this.pingTimer) clearInterval(this.pingTimer);
      this.pingTimer = null;
      if (this.ws === ws) this.ws = null;
      if (e?.code === 4401) {
        // Logged out / password changed / switched off: stop retrying; the next API call shows the login screen
        this.authRefused = true;
        return;
      }
      this.scheduleReconnect();
    };
  }

  private scheduleReconnect() {
    if (this.stopped || this.authRefused) return;
    const delay = Math.min(MAX_BACKOFF_MS, 1000 * 2 ** this.attempt) + Math.floor(Math.random() * 500);
    this.attempt = Math.min(this.attempt + 1, 6);
    this.retryTimer = setTimeout(() => void this.connect(), delay);
  }
}

export const liveSocket = new LiveSocket();
