import Link from 'next/link';
import { query, queryOne } from '@/lib/db';
import { rs } from '@/lib/format';

export default async function Home() {
  // READ: six most-ordered dishes (not bread/drinks) that are currently available
  const featured = await query(`
    SELECT p.name, p.category, m.description, p.current_price, p.qty_sold
    FROM   v_menu_popularity p
    JOIN   menu_item m USING (menu_item_id)
    WHERE  p.availability AND p.category NOT IN ('Bread', 'Drinks')
    ORDER  BY p.qty_sold DESC, p.name
    LIMIT  6`);
  // READ: menu size and category count for the hero strip
  const stats = await queryOne(`
    SELECT COUNT(*) AS dishes, COUNT(DISTINCT category) AS categories
    FROM   menu_item WHERE availability`);

  return (
    <>
      <section className="hero">
        <div className="inner">
          <div>
            <div className="eyebrow">Afghan kitchen · Near the bus terminal</div>
            <h1>Kabuli pulao, slow rosh &amp; <em>charcoal boti</em>.</h1>
            <p className="lead">Al-Saef Hotel serves honest Afghan food from a family-run kitchen near the bus terminal. Sit on traditional floor seating, bring the family, or order in on Foodpanda.</p>
            <div className="cta">
              <Link className="btn primary lg" href="/menu">View the menu</Link>
              <Link className="btn ghost lg" href="/track">Track your order</Link>
            </div>
            <div className="stats-strip">
              <div><b>{stats.dishes}</b><span>dishes today</span></div>
              <div><b>{stats.categories}</b><span>categories</span></div>
              <div><b>2 am</b><span>open late</span></div>
            </div>
          </div>
          <div className="hero-card">
            <h3>Opening hours</h3>
            <ul className="hours">
              <li><span>Lunch</span><span>12:30 pm – 4:30 pm</span></li>
              <li><span>Break</span><span>4:30 pm – 6:00 pm</span></li>
              <li><span>Dinner</span><span>6:00 pm – 2:00 am</span></li>
              <li><span>Friday – Sunday</span><span>Busiest — come early</span></li>
            </ul>
          </div>
        </div>
      </section>

      <section className="section">
        <div className="container">
          <div className="spread" style={{ alignItems: 'flex-end', marginBottom: '1.5rem' }}>
            <div>
              <div className="eyebrow">Most ordered</div>
              <h2 className="mb0">Guests keep coming back for these</h2>
            </div>
            <Link href="/menu">Full menu →</Link>
          </div>
          <div className="dish-grid">
            {featured.map((d) => (
              <article className="dish" key={d.name}>
                <span className="tag">{d.category}</span>
                <div className="top"><h3>{d.name}</h3><span className="price">{rs(d.current_price)}</span></div>
                <p>{d.description}</p>
              </article>
            ))}
          </div>
        </div>
      </section>

      <section className="section" style={{ paddingTop: 0 }}>
        <div className="container feature-row">
          <div className="feature">
            <div className="ico"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><path d="M3 12h18M5 12v7M19 12v7M8 8h8M12 4v4" /></svg></div>
            <h3>Floor seating &amp; family area</h3>
            <p className="muted mb0">Traditional cushions in the main hall, a separate family area, and a rooftop for the summer nights.</p>
          </div>
          <div className="feature">
            <div className="ico"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><circle cx="7" cy="17" r="2" /><circle cx="17" cy="17" r="2" /><path d="M5 17H3V6h11v11H9M14 9h4l3 4v4h-2" /></svg></div>
            <h3>Delivered by Foodpanda</h3>
            <p className="muted mb0">Same kitchen, same pulao — order through the Foodpanda app and track it here with your order number.</p>
          </div>
          <div className="feature">
            <div className="ico"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><rect x="2" y="6" width="20" height="12" rx="2" /><circle cx="12" cy="12" r="2.5" /></svg></div>
            <h3>Cash or online</h3>
            <p className="muted mb0">Pay at the counter in cash, or by JazzCash, Easypaisa or bank transfer.</p>
          </div>
        </div>
      </section>
    </>
  );
}
