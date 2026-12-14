'use client';
// A table row that opens `href` when clicked anywhere (not only on the link inside it).
import { useRouter } from 'next/navigation';

export default function RowLink({ href, children }) {
  const router = useRouter();
  return (
    <tr
      className="rowlink"
      onClick={(e) => {
        if (e.target.closest('a, button, input, select, textarea, form')) return; // let real controls work
        router.push(href);
      }}
      onMouseEnter={() => router.prefetch(href)}
    >
      {children}
    </tr>
  );
}
