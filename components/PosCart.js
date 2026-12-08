'use client';
// Point-of-sale screen: dish tiles + cart. Submits the cart as JSON to the placeOrder server action.
import { useMemo, useState } from 'react';
import { label, rs } from '@/lib/format';

export default function PosCart({ menu, categories, takers, seating, me, action }) {
  const [cart, setCart] = useState({});          // { menu_item_id: qty }
  const [cat, setCat] = useState('');
  const [search, setSearch] = useState('');
  const [type, setType] = useState('dine_in');
  const [busy, setBusy] = useState(false);
  const byId = useMemo(() => Object.fromEntries(menu.map((m) => [m.menu_item_id, m])), [menu]);

  const change = (id, d) => setCart((c) => {
    const q = Math.min(100, (c[id] || 0) + d);
    const next = { ...c };
    if (q <= 0) delete next[id]; else next[id] = q;
    return next;
  });

  const lines = Object.entries(cart).map(([id, q]) => ({ ...byId[id], quantity: q }));
  const total = lines.reduce((s, l) => s + l.quantity * l.current_price, 0);
  const s = search.trim().toLowerCase();
  const visible = menu.filter((m) => (!cat || m.category === cat) && (!s || m.name.toLowerCase().includes(s)));

  return (
    <div className="pos">
      <div>
        <div className="pos-tools">
          <input type="search" placeholder="Search dish…" style={{ maxWidth: 220 }} value={search} onChange={(e) => setSearch(e.target.value)} />
          <button type="button" className={`chip${cat === '' ? ' on' : ''}`} onClick={() => setCat('')}>All</button>
          {categories.map((c) => <button key={c} type="button" className={`chip${cat === c ? ' on' : ''}`} onClick={() => setCat(c)}>{c}</button>)}
        </div>
        <div className="tiles">
          {visible.map((m) => (
            <button key={m.menu_item_id} type="button" className={`tile${cart[m.menu_item_id] ? ' in' : ''}`} onClick={() => change(m.menu_item_id, 1)}>
              <span className="t-qty">{cart[m.menu_item_id] || 0}</span>
              <span className="t-cat">{m.category}</span>
              <span className="t-name">{m.name}</span>
              <span className="t-price">{rs(m.current_price)}</span>
            </button>
          ))}
        </div>
      </div>

      <form action={action} className="card cart" onSubmit={() => setBusy(true)}>
        <h3>Order</h3>
        <div className="seg field">
          <input type="radio" name="order_type" id="t-dine" value="dine_in" checked={type === 'dine_in'} onChange={() => setType('dine_in')} /><label htmlFor="t-dine">Dine-in</label>
          <input type="radio" name="order_type" id="t-fp" value="foodpanda" checked={type === 'foodpanda'} onChange={() => setType('foodpanda')} /><label htmlFor="t-fp">Foodpanda</label>
        </div>
        <div className="grid g2" style={{ gap: '.6rem' }}>
          <div className="field" style={{ visibility: type === 'foodpanda' ? 'hidden' : 'visible' }}>
            <label>Seating</label>
            <select name="seating_area" defaultValue="floor_seating" disabled={type === 'foodpanda'}>
              {seating.map((x) => <option key={x} value={x}>{label(x)}</option>)}
            </select>
          </div>
          <div className="field">
            <label>Taken by</label>
            <select name="taken_by" defaultValue={me}>
              {takers.map((t) => <option key={t.staff_id} value={t.staff_id}>{t.name}</option>)}
            </select>
          </div>
        </div>

        <div className="cart-lines">
          {!lines.length && <p className="empty">No dishes yet.</p>}
          {lines.map((l) => (
            <div className="cart-line" key={l.menu_item_id}>
              <div>{l.name}<br /><small>{rs(l.current_price)} each</small></div>
              <div className="qty">
                <button type="button" onClick={() => change(l.menu_item_id, -1)}>−</button>
                <span>{l.quantity}</span>
                <button type="button" onClick={() => change(l.menu_item_id, 1)}>+</button>
              </div>
              <b className="num">{rs(l.quantity * l.current_price)}</b>
            </div>
          ))}
        </div>
        <div className="cart-total"><span>Total</span><span>{rs(total)}</span></div>

        <details>
          <summary className="muted" style={{ cursor: 'pointer', marginBottom: '.6rem' }}>Customer &amp; notes (optional)</summary>
          <div className="grid g2" style={{ gap: '.6rem' }}>
            <div className="field"><label>Name</label><input name="customer_name" maxLength={150} /></div>
            <div className="field"><label>Phone</label><input name="customer_phone" placeholder="03xx xxxxxxx" maxLength={30} /></div>
          </div>
          <div className="field"><label>Kitchen notes</label><input name="notes" maxLength={300} placeholder="e.g. less chilli" /></div>
        </details>
        <input type="hidden" name="items_json" value={JSON.stringify(lines.map((l) => ({ menu_item_id: l.menu_item_id, quantity: l.quantity })))} />
        <button className="btn primary block lg" disabled={!lines.length || busy}>{busy ? 'Placing…' : 'Place order'}</button>
      </form>
    </div>
  );
}
