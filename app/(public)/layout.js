import Link from 'next/link';

export default function PublicLayout({ children }) {
  return (
    <>
      <header className="pub-nav">
        <div className="inner">
          <Link className="logo" href="/">Al-Saef <span>Hotel</span></Link>
          <nav>
            <Link href="/">Home</Link>
            <Link href="/menu">Menu</Link>
            <Link href="/track">Track order</Link>
            <Link className="btn sm" href="/staff">Staff login</Link>
          </nav>
        </div>
      </header>
      {children}
      <footer className="pub-footer">
        <div className="container cols">
          <div>
            <h4>Al-Saef Hotel</h4>
            <p>Traditional Afghan food — Kabuli pulao, rosh and charcoal boti — served on floor seating near the bus terminal. Family area available.</p>
          </div>
          <div>
            <h4>Hours</h4>
            <p>Lunch 12:30 pm – 4:30 pm<br />Dinner 6:00 pm – 2:00 am<br />Busiest Friday – Sunday</p>
          </div>
          <div>
            <h4>Order</h4>
            <p>Dine in with us, or order delivery through <b>Foodpanda</b>.<br /><Link href="/menu">See the menu →</Link></p>
          </div>
        </div>
      </footer>
    </>
  );
}
