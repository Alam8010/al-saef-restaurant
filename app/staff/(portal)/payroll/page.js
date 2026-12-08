import Link from 'next/link';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { addDays, dt, label, rs } from '@/lib/format';
import ConfirmButton from '@/components/ConfirmButton';
import { runWages, createPayroll, deletePayroll } from '../../actions/records';

export const metadata = { title: 'Wages' };

export default async function Payroll({ searchParams }) {
  await requireUser('payroll');
  const staffFilter = /^\d+$/.test((await searchParams).staff_id || '') ? Number((await searchParams).staff_id) : null;
  // READ: wage payments (optionally for one person)
  const records = await query(`
    SELECT p.*, s.name, s.role FROM payroll p JOIN staff s USING (staff_id)
    WHERE  ($1::bigint IS NULL OR p.staff_id = $1)
    ORDER  BY p.pay_period_end DESC, s.name LIMIT 300`, [staffFilter]);
  // READ: totals per person
  const summary = await query('SELECT * FROM v_staff_payroll_summary ORDER BY employment_status, total_paid DESC');
  // READ: most recent Thursday (Karachi date)
  const { last_thursday: lastThu } = await queryOne(`
    SELECT (d - ((EXTRACT(ISODOW FROM d)::int - 4 + 7) % 7))::text AS last_thursday
    FROM  (SELECT (now() AT TIME ZONE 'Asia/Karachi')::date AS d) x`);
  // READ: active staff who receive a wage
  const active = await query(`SELECT staff_id, name, role, weekly_wage FROM staff
                              WHERE employment_status = 'active' AND weekly_wage > 0 ORDER BY name`);
  const weeklyBill = active.reduce((s, a) => s + a.weekly_wage, 0);

  return (
    <>
      <div className="page-head"><div><h1>Wages</h1><p>Wages are paid every Thursday for the week Friday → Thursday. Weekly wage bill: <b>{rs(weeklyBill)}</b>.</p></div></div>
      <div className="grid g2" style={{ alignItems: 'start' }}>
        <form className="card" action={runWages}>
          <h3>Thursday wage run</h3>
          <p className="muted"><small>Pays every active staff member their weekly wage for the week ending on the chosen Thursday. People already paid for that week are skipped.</small></p>
          <div className="row" style={{ flexWrap: 'nowrap' }}>
            <input type="date" name="period_end" defaultValue={lastThu} required style={{ maxWidth: 200 }} />
            <ConfirmButton className="btn primary" message={`Pay ${active.length} staff for the week ending on the chosen Thursday?`}>Run wages ({active.length} staff)</ConfirmButton>
          </div>
        </form>
        <details className="card" style={{ marginTop: 0 }}>
          <summary style={{ cursor: 'pointer' }}><b>Record a single payment</b> <small className="muted">— advance, part-week, bonus</small></summary>
          <form action={createPayroll} className="mt">
            <div className="formgrid">
              <div><label>Staff</label><select name="staff_id">{active.map((s) => <option key={s.staff_id} value={s.staff_id}>{s.name} ({rs(s.weekly_wage)})</option>)}</select></div>
              <div><label>From</label><input type="date" name="pay_period_start" defaultValue={addDays(lastThu, -6)} required /></div>
              <div><label>To</label><input type="date" name="pay_period_end" defaultValue={lastThu} required /></div>
              <div><label>Amount <small>(blank = weekly wage)</small></label><input type="number" name="amount" min="0" step="100" /></div>
              <div><label>Note</label><input name="notes" maxLength={200} /></div>
              <div><button className="btn primary">Save</button></div>
            </div>
          </form>
        </details>
      </div>

      <div className="grid" style={{ gridTemplateColumns: 'minmax(0,1fr) minmax(0,1.6fr)', alignItems: 'start', marginTop: '1rem' }}>
        <div className="card table-wrap">
          <h3>Totals per person</h3>
          <table>
            <thead><tr><th>Name</th><th className="num">Weeks</th><th className="num">Total</th></tr></thead>
            <tbody>
              {summary.map((s) => (
                <tr key={s.staff_id}><td><Link href={`/staff/payroll?staff_id=${s.staff_id}`}>{s.name}</Link><br /><small>{label(s.role)}{s.employment_status === 'inactive' && ' · inactive'}</small></td>
                  <td className="num">{s.payments}</td><td className="num">{rs(s.total_paid)}</td></tr>
              ))}
            </tbody>
          </table>
        </div>
        <div className="card table-wrap">
          <div className="spread"><h3 className="mb0">Payments</h3>{staffFilter && <Link href="/staff/payroll">Show everyone</Link>}</div>
          <table className="mt">
            <thead><tr><th>Staff</th><th>Week</th><th>Paid on</th><th className="num">Amount</th><th /></tr></thead>
            <tbody>
              {records.map((r) => (
                <tr key={r.payroll_id}>
                  <td>{r.name}<br /><small>{label(r.role)}{r.notes && ` · ${r.notes}`}</small></td>
                  <td className="nowrap">{dt(r.pay_period_start, 'daymonth')} – {dt(r.pay_period_end, 'daymonth')}</td>
                  <td><small>{dt(r.paid_at, 'wdm')}</small></td>
                  <td className="num">{rs(r.amount)}</td>
                  <td><form className="inline" action={deletePayroll.bind(null, r.payroll_id)}>
                    <ConfirmButton className="btn sm danger" message="Delete this wage payment?" title="Delete">✕</ConfirmButton></form></td>
                </tr>
              ))}
              {!records.length && <tr><td colSpan={5} className="empty">No wage payments yet.</td></tr>}
            </tbody>
          </table>
        </div>
      </div>
    </>
  );
}
