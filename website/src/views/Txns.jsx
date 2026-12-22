import { useEffect, useState } from 'react';
import { collection, getDocs, limit, orderBy, query } from 'firebase/firestore';
import { db } from '../firebase.js';
import { TxTable, useAdmin } from '../ui.jsx';

export default function Txns() {
  const { users } = useAdmin();
  const [docs, setDocs] = useState(null);

  useEffect(() => {
    getDocs(query(collection(db, 'transfers'), orderBy('ts', 'desc'), limit(200))).then((s) => setDocs(s.docs));
  }, []);

  return (
    <div className="card">
      <h3 style={{ marginTop: 0 }}>Latest 200 transactions</h3>
      {docs ? <TxTable docs={docs} users={users} /> : <p className="mut">Loading…</p>}
    </div>
  );
}
