import Link from 'next/link';
import { notFound } from 'next/navigation';
import { query, queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { toId } from '@/lib/params';
import { dt, label, rs } from '@/lib/format';
import { ROLES, LEVELS } from '@/lib/staff';
import ConfirmButton from '@/components/ConfirmButton';
import { updateStaff, deleteStaff, createLogin, updateLogin, resetPassword, deleteLogin } from '../../../actions/records';

export const metadata = { title: 'Staff member' };

export default async function TeamMember({ params }) {
  await requireUser('staff');
  const id = toId((await params).id);
  // READ: one staff member, their login and wage history
  const person = await queryOne('SELECT * FROM staff WHERE staff_id = $1', [id]);
  if (!person) notFound();
  const login = await queryOne(`SELECT user_id, username, access_level, is_active, last_login
                                FROM app_user WHERE staff_id = $1`, [id]);
  const wages = await query('SELECT * FROM payroll WHERE staff_id = $1 ORDER BY pay_period_end DESC', [id]);

  return (
    <>
      <div className="page-head">
        <div><h1>{person.name}</h1><p>{label(person.role)} · <span className={`badge b-${person.employment_status}`}>{label(person.employment_status)}</span></p></div>
        <Link className="btn" href="/staff/team">← Staff</Link>
      </div>
      <div className="grid g2" style={{ alignItems: 'start' }}>
        <div>
          <form className="card" action={updateStaff.bind(null, id)}>
            <h3>Details</h3>
            <div className="field"><label>Name</label><input name="name" defaultValue={person.name} required maxLength={150} /></div>
            <div className="grid g2">
              <div className="field"><label>Role</label><select name="role" defaultValue={person.role}>{ROLES.map((r) => <option key={r} value={r}>{label(r)}</option>)}</select></div>
              <div className="field"><label>Phone</label><input name="phone" defaultValue={person.phone || ''} maxLength={30} /></div>
              <div className="field"><label>Weekly wage (Rs)</label><input type="number" name="weekly_wage" min="0" step="100" defaultValue={Math.round(person.weekly_wage)} /></div>
              <div className="field"><label>Hired on</label><input type="date" name="hired_on" defaultValue={person.hired_on} /></div>
              <div className="field"><label>Employment</label><select name="employment_status" defaultValue={person.employment_status}>
                <option value="active">Active</option><option value="inactive">Inactive</option></select></div>
            </div>
            <p className="muted"><small>Setting someone inactive also switches off their login (database trigger).</small></p>
            <button className="btn primary">Save</button>
          </form>
          <form className="card" action={deleteStaff.bind(null, id)}>
            <h3>Delete</h3><p className="muted"><small>Only possible for people with no wage history. Otherwise set them to inactive.</small></p>
            <ConfirmButton message={`Delete ${person.name}?`}>Delete staff member</ConfirmButton>
          </form>
        </div>
        <div>
          <div className="card">
            <h3>System login</h3>
            {login ? (
              <>
                <form action={updateLogin.bind(null, id, login.user_id)}>
                  <dl className="kv"><dt>Username</dt><dd><code>{login.username}</code></dd><dt>Last sign-in</dt><dd>{dt(login.last_login)}</dd></dl>
                  <div className="grid g2 mt">
                    <div className="field"><label>Access level</label><select name="access_level" defaultValue={login.access_level}>{LEVELS.map((l) => <option key={l} value={l}>{label(l)}</option>)}</select></div>
                    <div className="field"><label>&nbsp;</label><label className="check"><input type="checkbox" name="is_active" defaultChecked={login.is_active} /> Login enabled</label></div>
                  </div>
                  <button className="btn">Save access</button>
                </form>
                <form action={resetPassword.bind(null, id, login.user_id)} className="row mt" style={{ flexWrap: 'nowrap' }}>
                  <input type="password" name="password" placeholder="New password (min 6)" minLength={6} required autoComplete="new-password" />
                  <button className="btn">Reset password</button>
                </form>
                <form action={deleteLogin.bind(null, id, login.user_id)} className="mt">
                  <ConfirmButton className="btn danger sm" message="Remove this login?">Remove login</ConfirmButton>
                </form>
              </>
            ) : (
              <>
                <p className="muted">This person cannot sign in yet.</p>
                <form action={createLogin.bind(null, id)}>
                  <div className="grid g2">
                    <div className="field"><label>Username</label><input name="username" required pattern="[a-z0-9_.]{3,40}" placeholder="lowercase, e.g. bilal" /></div>
                    <div className="field"><label>Access level</label><select name="access_level" defaultValue="waiter">{LEVELS.map((l) => <option key={l} value={l}>{label(l)}</option>)}</select></div>
                  </div>
                  <div className="field"><label>Password</label><input type="password" name="password" minLength={6} required autoComplete="new-password" /></div>
                  <button className="btn primary">Create login</button>
                </form>
              </>
            )}
          </div>
          <div className="card table-wrap">
            <h3>Wage history</h3>
            <table>
              <thead><tr><th>Week</th><th>Paid on</th><th className="num">Amount</th></tr></thead>
              <tbody>
                {wages.map((w) => (
                  <tr key={w.payroll_id}><td>{dt(w.pay_period_start, 'daymonth')} – {dt(w.pay_period_end, 'date')}</td><td>{dt(w.paid_at, 'date')}</td><td className="num">{rs(w.amount)}</td></tr>
                ))}
                {!wages.length && <tr><td colSpan={3} className="empty">No wages paid yet.</td></tr>}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </>
  );
}
