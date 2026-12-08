import { query } from '@/lib/db';
import { rs } from '@/lib/format';
import { CATEGORIES, anchor } from '@/lib/menu';

export const metadata = { title: 'Menu' };

export default async function MenuPage() {
  // READ: full menu, grouped by category in a fixed order
  const items = await query(`
    SELECT menu_item_id, name, category, description, current_price, availability
    FROM   menu_item
    ORDER  BY array_position($1::varchar[], category::varchar), current_price, name`, [CATEGORIES]);
  const grouped = {};
  for (const it of items) (grouped[it.category] ||= []).push(it);

  return (
    <section className="section">
      <div className="container">
        <div className="eyebrow">Prices in Pakistani rupees</div>
        <h1>Our menu</h1>
        <p className="muted">Dishes marked <span className="badge b-no">not available</span> are finished for today.</p>
        <div className="menu-layout mt2">
          <aside className="menu-cats">
            {Object.keys(grouped).map((c) => <a key={c} href={`#${anchor(c)}`}>{c}</a>)}
          </aside>
          <div>
            {Object.entries(grouped).map(([cat, list]) => (
              <section className="menu-section" id={anchor(cat)} key={cat}>
                <h2>{cat}</h2>
                {list.map((it) => (
                  <div className={`menu-line${it.availability ? '' : ' muted'}`} key={it.menu_item_id}>
                    <div>
                      <div className="name">{it.name} {!it.availability && <span className="badge b-no">not available</span>}</div>
                      <div className="desc">{it.description}</div>
                    </div>
                    <div className="price">{rs(it.current_price)}</div>
                  </div>
                ))}
              </section>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}
