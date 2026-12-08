'use client';
// Shows ?ok= / ?err= messages after an action, then removes them from the URL.
import { useEffect } from 'react';
import { useSearchParams } from 'next/navigation';

export default function Flash() {
  const params = useSearchParams();
  const ok = params.get('ok');
  const err = params.get('err');
  useEffect(() => {
    if (!ok && !err) return;
    const url = new URL(window.location.href);
    url.searchParams.delete('ok');
    url.searchParams.delete('err');
    window.history.replaceState(window.history.state, '', url.pathname + url.search);
  }, [ok, err]);
  if (!ok && !err) return null;
  return (
    <div className="flashes">
      {ok && <div className="flash success">{ok}</div>}
      {err && <div className="flash error">{err}</div>}
    </div>
  );
}
