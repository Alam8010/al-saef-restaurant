// Shown instantly while a staff page loads, so a click never looks like it did nothing.
export default function Loading() {
  return (
    <div className="loading-page" role="status" aria-live="polite">
      <span className="spinner" aria-hidden="true" />
      Loading…
    </div>
  );
}
