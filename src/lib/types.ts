// Types follow API.md exactly.

export interface Outlet {
  id: number;
  name: string;
  phone: string;
  address: string;
  lat: number;
  lng: number;
  is_open: boolean;
  closes_at: string | null;
}

export interface RiderDocument {
  document: string;
  expiry: string;
  days_left: number;
  expired: boolean;
}

export interface RiderSettings {
  offer_timeout_seconds: number;
  location_interval_seconds: number;
  require_delivery_otp: boolean;
  max_active_orders: number;
  dispatch_mode: string;
  /** built-in ring chosen by the admin: classic | bell | siren | beep | chime */
  offer_tone?: string;
  /** uploaded ring, a path on the server (e.g. /static/uploads/tones/x.mp3) */
  offer_tone_url?: string | null;
}

export interface AppInfo {
  latest_version: string | null;
  min_version: string | null;
  apk_url: string | null;
}

export interface Profile {
  id: number;
  name: string;
  phone: string;
  vehicle_type: string | null;
  vehicle_number: string | null;
  is_online: boolean;
  app_enabled: boolean;
  outlet: Outlet | null;
  documents: RiderDocument[];
  settings: RiderSettings;
  app: AppInfo;
}

export interface LoginResponse {
  access_token: string;
  token_type: string;
  rider: Profile;
}

export interface LocationPoint {
  lat: number;
  lng: number;
  accuracy: number | null;
  speed: number | null;
  recorded_at: string;
}

export interface LocationResponse {
  ok: boolean;
  saved: number;
  is_online: boolean;
}

export interface Offer {
  offer_id: number;
  order_id: number;
  order_number: string;
  expires_at: string;
  seconds_left: number;
  timeout_seconds: number;
  outlet: { name: string; address: string; lat: number; lng: number };
  customer_area: string;
  customer_lat: number;
  customer_lng: number;
  delivery_distance_km: number | null;
  rider_to_outlet_km: number | null;
  item_count: number;
}

export type OrderStatus =
  | 'confirmed'
  | 'preparing'
  | 'ready_for_pickup'
  | 'out_for_delivery'
  | 'delivered'
  | 'cancelled';

export interface Order {
  id: number;
  order_number: string;
  status: OrderStatus;
  outlet_ready: boolean;
  can_pick_up: boolean;
  picked_up: boolean;
  arrived_at_store: boolean;
  failed_reason: string | null;
  outlet: { name: string; phone: string; address: string; lat: number; lng: number };
  customer: {
    name: string;
    phone: string;
    house: string;
    line1: string;
    line2: string;
    city: string;
    zipcode: string;
    lat: number;
    lng: number;
  };
  total_amount: number;
  payment: string;
  item_count: number;
  delivery_distance_km: number | null;
  route_distance_km: number | null;
  actual_distance_km: number | null;
  accepted_at: string | null;
  picked_up_at: string | null;
  delivered_at: string | null;
  cancelled_at: string | null;
  items: { name: string; quantity: number }[];
  customer_note: string;
  requires_otp: boolean;
  navigate_url: string | null;
  /** only in history */
  minutes_taken?: number | null;
}

export type LatLng = [number, number];

export interface RoutePoint {
  lat: number;
  lng: number;
  [k: string]: unknown;
}

export interface Route {
  leg: 'to_outlet' | 'to_customer' | 'outlet_to_customer';
  distance_km: number | null;
  duration_min: number | null;
  geometry: LatLng[];
  approximate: boolean;
  start: RoutePoint | LatLng | null;
  end: RoutePoint | LatLng | null;
  outlet: RoutePoint | null;
  customer: RoutePoint | null;
  store_to_customer_km: number | null;
  navigate_url: string | null;
}

/** API.md does not define the stop shape; fields are read defensively. */
export interface RoutePlanStop {
  type?: string;
  kind?: string;
  order_id?: number;
  order_number?: string;
  label?: string;
  name?: string;
  address?: string;
  lat: number;
  lng: number;
  [k: string]: unknown;
}

export interface RoutePlan {
  stops: RoutePlanStop[];
  distance_km: number | null;
  duration_min: number | null;
  geometry: LatLng[];
  navigate_url: string | null;
  approximate?: boolean;
}

export interface History {
  orders: Order[];
  total: number;
  page: number;
  pages: number;
}

export interface StatsPeriod {
  deliveries: number;
  delivery_km: number;
  total_km: number;
  avg_minutes: number | null;
  rejected: number;
}

export interface Stats {
  today: StatsPeriod;
  week: StatsPeriod;
  month: StatsPeriod;
}

export type LiveEventType =
  | 'new_offer'
  | 'offer_expired'
  | 'offer_cancelled'
  | 'order_assigned'
  | 'order_removed'
  | 'order_cancelled'
  | 'order_ready'
  | 'order_updated';

export interface LiveEvent {
  type: LiveEventType | string;
  [k: string]: unknown;
}
