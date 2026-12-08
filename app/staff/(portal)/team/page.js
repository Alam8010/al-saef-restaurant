import Link from 'next/link';
import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { dt, label, rs, todayISO } from '@/lib/format';
import { ROLES } from '@/lib/staff';
import { createStaff } from '../../actions/records';

export const metadata = { title: 'Staff' };

export default async function Team() {
  await requireUser('staff');
  // READ: staff with wage totals and login (if any)
  const team = await query(`
    SELECT s.*, st.phone, st.hired_on, u.user_id, u.username, u.access_level, u.is_active AS login_active
    FROM   v_staff_payroll_summary s
    JOIN   staff st USING (staff_id)
    LEFT   JOIN app_user u USING (staff_id)
    ORDER  BY s.employment_status, array_position($1::varchar[], s.role::varchar), s.name`, [ROLES]);
  return (
    <>
      <div className="page-head"><div><h1>Staff</h1><p>Workers, their weekly wage and who can sign in to the system.</p></div></div>
      <details className="add card">
        <summary className="btn primary">+ Add staff member</summary>
        <form action={createStaff}>
          <div className="formgrid">
            <div><label>Name</label><input name="name" required maxLength={150} /></div>
            <div><label>Role</label><select name="role" defaultValue="waiter">{ROLES.map((r) => <option key={r} value={r}>{label(r)}</option>)}</select></div>
            <div><label>Phone</label><input name="phone" maxLength={30} /></div>
            <div><label>Weekly wage (Rs)</label><input type="number" name="weekly_wage" min="0" step="100" defaultValue={7000} /></div>
            <div><label>Hired on</label><input type="date" name="hired_on" defaultValue={todayISO()} /></div>
            <div><button className="btn primary">Save</button></div>
          </div>
        </form>
      </details>
      <div className="card table-wrap">
        <table>
          <thead><tr><th>Name</th><th>Role</th><th>Phone</th><th className="num">Weekly wage</th><th className="num">Paid to date</th><th>Status</th><th>Login</th><th /></tr></thead>
          <tbody>
            {team.map((s) => (
              <tr key={s.staff_id}>
                <td><b>{s.name}</b><br /><small>since {dt(s.hired_on, 'monthyear')}</small></td>
                <td>{label(s.role)}</td>
                <td>{s.phone || '—'}</td>
                <td className="num">{rs(s.weekly_wage)}</td>
                <td className="num">{rs(s.total_paid)}<br /><small>{s.payments} week(s)</small></td>
                <td><span className={`badge b-${s.employment_status}`}>{label(s.employment_status)}</span></td>
                <td>{s.username
                  ? <><code>{s.username}</code> <span className={`badge b-${s.login_active ? 'yes' : 'no'}`}>{label(s.access_level)}{s.login_active ? '' : ' · off'}</span></>
                  : <small className="muted">no login</small>}</td>
                <td className="num"><Link className="btn sm" href={`/staff/team/${s.staff_id}`}>Manage</Link></td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
