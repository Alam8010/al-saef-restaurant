import { label } from '@/lib/format';

export function Status({ s }) {
  return <span className={`badge b-${s}`}>{label(s)}</span>;
}
export function Pay({ p }) {
  return <span className={`badge b-${p}`}>{label(p)}</span>;
}
export function OrderType({ o }) {
  return (
    <>
      <span className={`badge b-${o.order_type}`}>{label(o.order_type)}</span>
      {o.seating_area && <> <small>{label(o.seating_area)}</small></>}
    </>
  );
}
