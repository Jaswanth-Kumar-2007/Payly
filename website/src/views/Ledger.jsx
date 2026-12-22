import { useEffect, useState } from 'react';
import { collection, getDocs, query, where } from 'firebase/firestore';
import { db } from '../firebase.js';

async function sha256(text) {
  const buf = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Verifies the per-sender SHA-256 hash chain written by the app for every outgoing payment. */
export default function Ledger() {
  const [res, setRes] = useState(null);

  useEffect(() => {
    (async () => {
      const s = await getDocs(query(collection(db, 'transfers'), where('type', 'in', ['p2p', 'service'])));
      const bySender = {};
      s.docs.forEach((d) => { const t = d.data(); (bySender[t.from] ||= []).push({ id: d.id, ...t }); });
      let checked = 0;
      const problems = [];
      for (const arr of Object.values(bySender)) {
        arr.sort((a, b) => (a.clientTs || 0) - (b.clientTs || 0));
        let prev = '';
        for (const t of arr) {
          if (!t.hash) { prev = ''; continue; } // created before the ledger feature
          checked++;
          const to = t.type === 'service' ? t.service : t.to;
          const expect = await sha256(`${t.prevHash}|${t.id}|${t.type}|${t.from}|${to}|${t.amount}|${t.clientTs}`);
          if (expect !== t.hash) problems.push(`${t.id}: record was modified (hash mismatch)`);
          else if (t.prevHash !== prev) problems.push(`${t.id}: chain broken (an earlier payment is missing or changed)`);
          prev = t.hash;
        }
      }
      setRes({ checked, senders: Object.keys(bySender).length, problems });
    })();
  }, []);

  return (
    <div className="card">
      <h3 style={{ marginTop: 0 }}>Ledger integrity</h3>
      {!res ? <p className="mut">Checking every outgoing payment…</p> : (
        <>
          <p>{res.checked} chained payments checked across {res.senders} senders.</p>
          {res.problems.length ? (
            <>
              <p><span className="pill no">{res.problems.length} problem(s)</span></p>
              <ul className="mono">{res.problems.map((p) => <li key={p}>{p}</li>)}</ul>
            </>
          ) : (
            <p><span className="pill ok">All records intact</span></p>
          )}
        </>
      )}
      <p className="mut" style={{ fontSize: 13 }}>
        Each outgoing payment stores a SHA-256 hash of its own details plus the previous payment's hash, like blocks in a blockchain.
        Any later edit or deletion breaks the chain and is detected here. This makes tampering visible; it is not a cryptocurrency.
      </p>
    </div>
  );
}
