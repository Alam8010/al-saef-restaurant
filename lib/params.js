import 'server-only';
import { notFound } from 'next/navigation';

/** Route id -> positive integer, or 404. */
export function toId(v) {
  if (!/^\d{1,12}$/.test(String(v))) notFound();
  return Number(v);
}
