import { useEffect, useState } from 'react';
import { collection, getDocs, limit, orderBy, query } from 'firebase/firestore';
import { db } from '../firebase.js';
import { TxTable, downloadCsv, txRow, useAdmin } from '../ui.jsx';

export default function Txns() {
  const { users } = useAdmin();
  const [docs, setDocs] = useState(null);
  const [type, setType] = useState('all');
  const [q, setQ] = useState('');
  const [error, setError] = useState('');

  useEffect(() => {
    getDocs(query(collection(db, 'transfers'), orderBy('ts', 'desc'), limit(300)))
      .then((s) => setDocs(s.docs))
      .catch(() => setError('Could not load transactions. Check your connection and the published Firestore rules.'));
  }, []);

  const rows = (docs || []).filter((d) => {
    const t = d.data();
    if (type !== 'all' && t.type !== type) return false;
    if (!q.trim()) return true;
    return txRow(d, users).join(' ').toLowerCase().includes(q.trim().toLowerCase());
  });

  return (
    <div className="card">
      <div className="row">
        <input placeholder="Search name, service, note" value={q} onChange={(e) => setQ(e.target.value)} />
        <button className="btn sec" style={{ flex: 0 }} onClick={() => downloadCsv('payly-transactions.csv', [['When', 'Type', 'Details', 'Amount (INR)', 'Note'], ...rows.map((d) => txRow(d, users))])}>Export CSV</button>
      </div>
      <div className="chips">
        {['all', 'p2p', 'service', 'admin'].map((k) => <button key={k} className={`chip ${type === k ? 'on' : ''}`} onClick={() => setType(k)}>{k === 'all' ? 'All' : k}</button>)}
      </div>
      {error && <p className="err">{error}</p>}
      {docs ? <TxTable docs={rows} users={users} /> : !error && <p className="mut">Loading…</p>}
    </div>
  );
}
