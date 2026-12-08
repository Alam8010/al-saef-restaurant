import Link from 'next/link';

export default function NotFound() {
  return (
    <section className="section"><div className="container track-box" style={{ textAlign: 'center' }}>
      <h1>Not found</h1>
      <p className="muted">That page or record does not exist.</p>
      <Link className="btn" href="/">← Home</Link>
    </div></section>
  );
}
