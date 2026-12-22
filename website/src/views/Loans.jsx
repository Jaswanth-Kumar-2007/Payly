import { useCallback, useEffect, useState } from 'react';
import { collection, doc, getDoc, getDocs, increment, limit, orderBy, query, serverTimestamp, writeBatch } from 'firebase/firestore';
import { db } from '../firebase.js';
import { rupees, useAdmin, when } from '../ui.jsx';

export default function Loans() {
  const { loadUsers } = useAdmin();
  const [docs, setDocs] = useState(null);

  const load = useCallback(async () => {
    const s = await getDocs(query(collection(db, 'loans'), orderBy('ts', 'desc'), limit(100)));
    setDocs(s.docs);
  }, []);
  useEffect(() => { load(); }, [load]);

  const decide = async (id, approve) => {
    const ref = doc(db, 'loans', id);
    const l = (await getDoc(ref)).data();
    const b = writeBatch(db);
    b.update(ref, { status: approve ? 'approved' : 'rejected' });
    if (approve) {
      b.set(doc(collection(db, 'transfers')), { type: 'admin', direction: 'credit', to: l.uid, amount: l.amount, note: 'Loan disbursed', participants: [l.uid], ts: serverTimestamp() });
      b.update(doc(db, 'wallets', l.uid), { balance: increment(l.amount) });
    }
    await b.commit();
    await loadUsers();
    load();
  };

  return (
    <div className="card">
      <h3 style={{ marginTop: 0 }}>Loan applications</h3>
      {!docs ? <p className="mut">Loading…</p> : (
        <table>
          <thead><tr><th>When</th><th>User</th><th>Amount</th><th>Tenure</th><th>EMI</th><th>Status</th><th /></tr></thead>
          <tbody>
            {docs.map((d) => {
              const l = d.data();
              const cls = l.status === 'approved' ? 'ok' : l.status === 'rejected' ? 'no' : 'wait';
              return (
                <tr key={d.id}>
                  <td className="mut">{when(l.ts)}</td>
                  <td>{l.name}<br /><span className="mut">{l.vpa}</span></td>
                  <td>{rupees(l.amount)}</td>
                  <td>{l.months} mo</td>
                  <td>{rupees(l.emi)}</td>
                  <td><span className={`pill ${cls}`}>{l.status}</span></td>
                  <td className="right">
                    {l.status === 'pending' && (
                      <>
                        <button className="btn sm" onClick={() => decide(d.id, true)}>Approve</button>{' '}
                        <button className="btn sm red" onClick={() => decide(d.id, false)}>Reject</button>
                      </>
                    )}
                  </td>
                </tr>
              );
            })}
            {docs.length === 0 && <tr><td colSpan="7" className="mut">No applications</td></tr>}
          </tbody>
        </table>
      )}
    </div>
  );
}
