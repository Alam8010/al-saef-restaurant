// Display helpers (Karachi time, rupees, labels).
const TZ = 'Asia/Karachi';

export const LABELS = {
  dine_in: 'Dine-in', foodpanda: 'Foodpanda',
  family_area: 'Family area', main_hall: 'Main hall', floor_seating: 'Floor seating', rooftop: 'Rooftop',
  placed: 'Placed', preparing: 'Preparing', ready: 'Ready', completed: 'Completed', cancelled: 'Cancelled',
  unpaid: 'Unpaid', partial: 'Part-paid', paid: 'Paid', cash: 'Cash', online: 'Online',
  owner: 'Owner', cashier: 'Cashier', waiter: 'Waiter', cook: 'Cook', grill_worker: 'Grill worker',
  helper: 'Helper', kitchen: 'Kitchen', active: 'Active', inactive: 'Inactive',
};

export function label(v) {
  if (!v) return '';
  return LABELS[v] || v.replace(/_/g, ' ').replace(/\b\w/g, (c) => c.toUpperCase());
}

export function rs(v) {
  if (v === null || v === undefined || v === '') return '—';
  const n = Number(v);
  return 'Rs ' + n.toLocaleString('en-US', { maximumFractionDigits: Number.isInteger(n) ? 0 : 2 });
}

// DATE columns arrive as 'YYYY-MM-DD' strings -> treat as Karachi calendar dates
function toDate(v) {
  if (v instanceof Date) return v;
  if (typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v)) return new Date(`${v}T12:00:00+05:00`);
  return new Date(v);
}

const STYLES = {
  full: { day: '2-digit', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', hour12: true },
  short: { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit', hour12: true },
  time: { hour: '2-digit', minute: '2-digit', hour12: true },
  date: { day: '2-digit', month: 'short', year: 'numeric' },
  daymonth: { day: '2-digit', month: 'short' },
  monthyear: { month: 'short', year: 'numeric' },
  weekday: { weekday: 'short' },
  daynum: { day: '2-digit' },
  long: { weekday: 'long', day: '2-digit', month: 'long', year: 'numeric' },
  wdate: { weekday: 'short', day: '2-digit', month: 'short', year: 'numeric' },
  wdm: { weekday: 'short', day: '2-digit', month: 'short' },
};

export function dt(v, style = 'full') {
  if (v === null || v === undefined) return '—';
  return new Intl.DateTimeFormat('en-GB', { timeZone: TZ, ...STYLES[style] }).format(toDate(v));
}

/** Today's date in Karachi as 'YYYY-MM-DD' */
export function todayISO() {
  return new Intl.DateTimeFormat('en-CA', { timeZone: TZ }).format(new Date());
}

export function addDays(iso, n) {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}
