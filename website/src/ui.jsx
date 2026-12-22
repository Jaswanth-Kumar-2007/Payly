import { createContext, useCallback, useContext, useState } from 'react';

export const rupees = (p) =>
  '₹' + ((p || 0) / 100).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 });

export const when = (t) =>
  t?.toDate ? t.toDate().toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

/** Shared admin state: users (with balances), a refresh function and a toast helper. */
export const AdminCtx = createContext(null);
export const useAdmin = () => useContext(AdminCtx);

export function useToast() {
  const [msg, setMsg] = useState('');
  const show = useCallback((m) => {
    setMsg(m);
    setTimeout(() => setMsg(''), 2800);
  }, []);
  return [msg, show];
}

const PATHS = {
  dash: '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/>',
  users: '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/>',
  swap: '<polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/>',
  bell: '<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/>',
  cash: '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="12" cy="12" r="2"/><path d="M6 12h.01M18 12h.01"/>',
  shield: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>',
};

export function Icon({ name, size = 19 }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" dangerouslySetInnerHTML={{ __html: PATHS[name] }} />
  );
}

export const Avatar = ({ name }) => <span className="avatar">{(name || '?').trim()[0]?.toUpperCase()}</span>;

export function Modal({ onClose, children }) {
  return (
    <div className="modal" onClick={(e) => e.target === e.currentTarget && onClose()}>
      <div className="card">{children}</div>
    </div>
  );
}

export function downloadCsv(name, rows) {
  const esc = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
  const csv = rows.map((r) => r.map(esc).join(',')).join('\n');
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' }));
  a.download = name;
  a.click();
}

export function TxTable({ docs, users }) {
  const nm = (id) => users.find((u) => u.id === id)?.name || id || '—';
  return (
    <div className="tbl">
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
                <td><span className="pill admin">{t.type}</span></td>
                <td>{who}</td>
                <td className="right"><b>{rupees(t.amount)}</b></td>
              </tr>
            );
          })}
          {docs.length === 0 && <tr><td colSpan="4" className="mut">Nothing yet</td></tr>}
        </tbody>
      </table>
    </div>
  );
}

/** Plain-text row for CSV export, matching TxTable's wording. */
export function txRow(d, users) {
  const nm = (id) => users.find((u) => u.id === id)?.name || id || '';
  const t = d.data();
  let who;
  if (t.type === 'admin') who = `Admin -> ${nm(t.to)} (${t.direction})`;
  else if (t.type === 'service') who = `${nm(t.from)} -> ${t.service} / ${t.provider}`;
  else who = `${t.fromName} -> ${t.toName}`;
  return [t.ts?.toDate ? t.ts.toDate().toISOString() : '', t.type, who, (t.amount || 0) / 100, t.note || ''];
}
