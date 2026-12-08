'use client';
// A submit button that asks "Are you sure?" first.
export default function ConfirmButton({ message, className = 'btn danger', children, ...rest }) {
  return (
    <button className={className} {...rest} onClick={(e) => { if (!window.confirm(message)) e.preventDefault(); }}>
      {children}
    </button>
  );
}
