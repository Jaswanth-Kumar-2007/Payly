import { useEffect, useState } from 'react';
import { collection, getDocs, limit, orderBy, query, where } from 'firebase/firestore';
import { db } from '../firebase.js';
import { TxTable, rupees, useAdmin } from '../ui.jsx';

export default function Dashboard() {
  const { users } = useAdmin();
  const [data, setData] = useState(null);

  useEffect(() => {
    (async () => {
      const [t, l] = await Promise.all([
        getDocs(query(collection(db, 'transfers'), orderBy('ts', 'desc'), limit(500))),
        getDocs(query(collection(db, 'loans'), where('status', '==', 'pending'))),
      ]);
      setData({ t, loans: l.size });
    })();
  }, []);

  if (!data) return <p className="mut">Loading…</p>;
  const total = users.reduce((a, u) => a + u.balance, 0);
  const volume = data.t.docs.filter((d) => d.data().type !== 'admin').reduce((a, d) => a + (d.data().amount || 0), 0);

  return (
    <>
      <div className="grid">
        <div className="card stat"><span>Users</span><b>{users.length}</b></div>
        <div className="card stat"><span>Total wallet balance</span><b>{rupees(total)}</b></div>
        <div className="card stat"><span>Payments (last 500)</span><b>{data.t.size}</b></div>
        <div className="card stat"><span>Payment volume</span><b>{rupees(volume)}</b></div>
        <div className="card stat"><span>Pending loans</span><b>{data.loans}</b></div>
      </div>
      <div className="card">
        <h3 style={{ marginTop: 0 }}>Recent activity</h3>
        <TxTable docs={data.t.docs.slice(0, 10)} users={users} />
      </div>
    </>
  );
}
