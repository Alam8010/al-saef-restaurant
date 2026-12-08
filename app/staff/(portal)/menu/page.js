import Link from 'next/link';
import { query } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { can } from '@/lib/access';
import { rs } from '@/lib/format';
import { CATEGORIES } from '@/lib/menu';
import ConfirmButton from '@/components/ConfirmButton';
import { createDish, toggleDish, deleteDish } from '../../actions/records';

export const metadata = { title: 'Menu' };

export default async function MenuAdmin({ searchParams }) {
  const user = await requireUser('menu');
  const cat = CATEGORIES.includes((await searchParams).category) ? (await searchParams).category : '';
  // READ: menu with quantity sold and revenue per dish
  const items = await query(`
    SELECT p.*, m.description
    FROM   v_menu_popularity p JOIN menu_item m USING (menu_item_id)
    WHERE  ($1 = '' OR p.category = $1)
    ORDER  BY array_position($2::varchar[], p.category::varchar), p.name`, [cat, CATEGORIES]);
  const here = cat ? `/staff/menu?category=${encodeURIComponent(cat)}` : '/staff/menu';
  const edit = can(user, 'menu_edit');

  return (
    <>
      <div className="page-head"><div><h1>Menu</h1><p>{items.length} dishes. Price changes apply to new orders only — old bills keep the price they were charged.</p></div></div>
      {edit && (
        <details className="add card">
          <summary className="btn primary">+ Add dish</summary>
          <form action={createDish}>
            <div className="formgrid">
              <div><label>Name</label><input name="name" required maxLength={150} /></div>
              <div><label>Category</label><select name="category">{CATEGORIES.map((c) => <option key={c} value={c}>{c}</option>)}</select></div>
              <div><label>Price (Rs)</label><input type="number" name="current_price" min="1" step="1" required /></div>
              <div style={{ gridColumn: 'span 2' }}><label>Description</label><input name="description" maxLength={300} /></div>
              <div><label className="check"><input type="checkbox" name="availability" defaultChecked /> Available</label></div>
              <div><button className="btn primary">Save dish</button></div>
            </div>
          </form>
        </details>
      )}
      <div className="tabs-inline" style={{ marginBottom: '1rem' }}>
        <Link href="/staff/menu" className={!cat ? 'on' : ''}>All</Link>
        {CATEGORIES.map((c) => <Link key={c} href={`/staff/menu?category=${encodeURIComponent(c)}`} className={cat === c ? 'on' : ''}>{c}</Link>)}
      </div>
      <div className="card table-wrap">
        <table>
          <thead><tr><th>Dish</th><th>Category</th><th className="num">Price</th><th className="num">Sold</th><th className="num">Revenue</th><th>Available</th><th /></tr></thead>
          <tbody>
            {items.map((m) => (
              <tr key={m.menu_item_id}>
                <td><b>{m.name}</b><br /><small>{m.description}</small></td>
                <td>{m.category}</td>
                <td className="num">{rs(m.current_price)}</td>
                <td className="num">{m.qty_sold}</td>
                <td className="num">{rs(m.revenue)}</td>
                <td>
                  <form className="inline" action={toggleDish.bind(null, m.menu_item_id, here)}>
                    <button className={`badge b-${m.availability ? 'yes' : 'no'}`} style={{ border: 0, cursor: 'pointer' }} title="Click to switch">
                      {m.availability ? 'Available' : 'Not available'}
                    </button>
                  </form>
                </td>
                <td className="num nowrap">
                  {edit && <>
                    <Link className="btn sm" href={`/staff/menu/${m.menu_item_id}/edit`}>Edit</Link>{' '}
                    <form className="inline" action={deleteDish.bind(null, m.menu_item_id)}>
                      <ConfirmButton className="btn sm danger" message={`Delete ${m.name}?`}>Delete</ConfirmButton>
                    </form>
                  </>}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
