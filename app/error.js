'use client';
export default function Error({ error, reset }) {
  return (
    <section className="section"><div className="container track-box" style={{ textAlign: 'center' }}>
      <h1>Something went wrong</h1>
      <p className="muted">{error?.message || 'Unexpected error.'}</p>
      <button className="btn" onClick={() => reset()}>Try again</button>
    </div></section>
  );
}
