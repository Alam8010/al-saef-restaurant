import Link from 'next/link';
import { notFound } from 'next/navigation';
import { queryOne } from '@/lib/db';
import { requireUser } from '@/lib/auth';
import { toId } from '@/lib/params';
import { CATEGORIES } from '@/lib/menu';
import { updateDish } from '../../../../actions/records';

export const metadata = { title: 'Edit dish' };

export default async function EditDish({ params }) {
  await requireUser('menu_edit');
  const id = toId((await params).id);
  // READ: one dish
  const item = await queryOne('SELECT * FROM menu_item WHERE menu_item_id = $1', [id]);
  if (!item) notFound();
  return (
    <>
      <div className="page-head"><div><h1>Edit dish</h1><p>{item.name}</p></div><Link className="btn" href="/staff/menu">← Menu</Link></div>
      <form className="card" action={updateDish.bind(null, id)} style={{ maxWidth: 640 }}>
        <div className="field"><label>Name</label><input name="name" defaultValue={item.name} required maxLength={150} /></div>
        <div className="grid g2">
          <div className="field"><label>Category</label><select name="category" defaultValue={item.category}>{CATEGORIES.map((c) => <option key={c} value={c}>{c}</option>)}</select></div>
          <div className="field"><label>Price (Rs)</label><input type="number" name="current_price" min="1" step="1" defaultValue={Math.round(item.current_price)} required /></div>
        </div>
        <div className="field"><label>Description</label><input name="description" defaultValue={item.description || ''} maxLength={300} /></div>
        <div className="field"><label className="check"><input type="checkbox" name="availability" defaultChecked={item.availability} /> Available for ordering</label></div>
        <button className="btn primary">Save changes</button>
      </form>
    </>
  );
}
