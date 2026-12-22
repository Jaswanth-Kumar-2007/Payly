import { useEffect, useState } from 'react';
import { collection, getDocs, limit, orderBy, query, where } from 'firebase/firestore';
import { db } from '../firebase.js';
import { Avatar, TxTable, rupees, useAdmin } from '../ui.jsx';

export default function Dashboard() {
  const { users } = useAdmin();
  const [data, setData] = useState(null);
  const [error, setError] = useState('');

  useEffect(() => {
    (async () => {
      try {
        const [t, l] = await Promise.all([
          getDocs(query(collection(db, 'transfers'), orderBy('ts', 'desc'), limit(500))),
          getDocs(query(collection(db, 'loans'), where('status', '==', 'pending'))),
        ]);
        setData({ t, loans: l.size });
      } catch {
        setError('Could not load the dashboard. Check your connection and that the latest Firestore rules are published.');
      }
    })();
  }, []);

  if (error) return <p className="err">{error}</p>;
  if (!data) return <p className="mut">Loading…</p>;

  const total = users.reduce((a, u) => a + u.balance, 0);
  const payments = data.t.docs.filter((d) => d.data().type !== 'admin');
  const volume = payments.reduce((a, d) => a + (d.data().amount || 0), 0);
  const frozen = users.filter((u) => u.frozen).length;

  // last 7 days, payment volume
  const days = [...Array(7)].map((_, i) => {
    const d = new Date();
    d.setHours(0, 0, 0, 0);
    d.setDate(d.getDate() - (6 - i));
    return { d, sum: 0 };
  });
  payments.forEach((x) => {
    const ts = x.data().ts?.toDate?.();
    if (!ts) return;
    const day = days.find((k) => ts >= k.d && ts < new Date(k.d.getTime() + 864e5));
    if (day) day.sum += x.data().amount || 0;
  });
  const max = Math.max(...days.map((k) => k.sum), 1);
  const top = [...users].sort((a, b) => b.balance - a.balance).slice(0, 5);

  return (
    <>
      <div className="grid">
        <div className="card stat hero"><span>Total wallet balance</span><b>{rupees(total)}</b></div>
        <div className="card stat"><span>Users</span><b>{users.length}</b></div>
        <div className="card stat"><span>Payment volume (last 500)</span><b>{rupees(volume)}</b></div>
        <div className="card stat"><span>Payments</span><b>{payments.length}</b></div>
        <div className="card stat"><span>Pending loans</span><b>{data.loans}</b></div>
        <div className="card stat"><span>Accounts on hold</span><b>{frozen}</b></div>
      </div>
      <div className="grid" style={{ gridTemplateColumns: 'repeat(auto-fit,minmax(320px,1fr))' }}>
        <div className="card">
          <h3>Payment volume, last 7 days</h3>
          <div className="bars">
            {days.map((k) => (
              <div key={+k.d} title={rupees(k.sum)}>
                <i style={{ height: `${(k.sum / max) * 100}%` }} />
                {k.d.toLocaleDateString('en-IN', { weekday: 'short' })}
              </div>
            ))}
          </div>
        </div>
        <div className="card">
          <h3>Top balances</h3>
          {top.map((u) => (
            <div className="row nogrow" key={u.id} style={{ justifyContent: 'space-between', padding: '8px 0', flexWrap: 'nowrap' }}>
              <div className="who"><Avatar name={u.name} /><div><b>{u.name}</b><small>{u.upiId}</small></div></div>
              <b>{rupees(u.balance)}</b>
            </div>
          ))}
        </div>
      </div>
      <div className="card">
        <h3>Recent activity</h3>
        <TxTable docs={data.t.docs.slice(0, 10)} users={users} />
      </div>
    </>
  );
}
