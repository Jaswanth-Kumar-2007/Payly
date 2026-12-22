import { createContext, useContext } from 'react';

export const rupees = (p) =>
  '₹' + ((p || 0) / 100).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

export const when = (t) =>
  t?.toDate ? t.toDate().toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

/** Shared admin state: users (with balances), a refresh function and a modal opener. */
export const AdminCtx = createContext(null);
export const useAdmin = () => useContext(AdminCtx);

export function Modal({ onClose, children }) {
  return (
    <div className="modal" onClick={(e) => e.target === e.currentTarget && onClose()}>
      <div className="card">{children}</div>
    </div>
  );
}

export function TxTable({ docs, users }) {
  const nm = (id) => users.find((u) => u.id === id)?.name || id || '—';
  return (
    <table>
      <thead>
        <tr><th>When</th><th>Type</th><th>From → To</th><th className="right">Amount</th></tr>
      </thead>
      <tbody>
        {docs.map((d) => {
          const t = d.data();
          let who;
          if (t.type === 'admin') who = `Admin → ${nm(t.to)} (${t.direction})`;
          else if (t.type === 'service') who = `${nm(t.from)} → ${t.service} • ${t.provider}`;
          else who = `${t.fromName} → ${t.toName}`;
          return (
            <tr key={d.id}>
              <td className="mut">{when(t.ts)}</td>
              <td>{t.type}</td>
              <td>{who}</td>
              <td className="right"><b>{rupees(t.amount)}</b></td>
            </tr>
          );
        })}
        {docs.length === 0 && <tr><td colSpan="4" className="mut">Nothing yet</td></tr>}
      </tbody>
    </table>
  );
}
