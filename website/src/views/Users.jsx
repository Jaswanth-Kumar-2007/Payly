import { useState } from 'react';
import { addDoc, collection, doc, getDocs, increment, query, serverTimestamp, where, writeBatch } from 'firebase/firestore';
import { db } from '../firebase.js';
import { Modal, rupees, useAdmin, when } from '../ui.jsx';

function AdjustModal({ user, onClose }) {
  const { loadUsers } = useAdmin();
  const [amt, setAmt] = useState('');
  const [note, setNote] = useState('Balance update by admin');
  const [err, setErr] = useState('');
  const [busy, setBusy] = useState(false);

  const run = async (credit) => {
    const rupee = parseFloat(amt);
    if (!(rupee > 0)) return setErr('Enter a valid amount');
    const paise = Math.round(rupee * 100);
    if (!credit && paise > user.balance) return setErr('Cannot deduct more than the balance');
    setBusy(true);
    try {
      const b = writeBatch(db);
      b.set(doc(collection(db, 'transfers')), {
        type: 'admin', direction: credit ? 'credit' : 'debit', to: user.id, amount: paise, note, participants: [user.id], ts: serverTimestamp(),
      });
      b.update(doc(db, 'wallets', user.id), { balance: increment(credit ? paise : -paise) });
      await b.commit();
      await loadUsers();
      onClose();
    } catch (e) {
      setErr(e.message);
      setBusy(false);
    }
  };

  return (
    <Modal onClose={onClose}>
      <h3 style={{ marginTop: 0 }}>{user.name} <span className="mut">({user.upiId})</span></h3>
      <p>Current balance: <b>{rupees(user.balance)}</b></p>
      <input type="number" min="1" step="0.01" placeholder="Amount in ₹" value={amt} onChange={(e) => setAmt(e.target.value)} />
      <input placeholder="Note" value={note} onChange={(e) => setNote(e.target.value)} />
      <div className="row" style={{ marginTop: 8 }}>
        <button className="btn" disabled={busy} onClick={() => run(true)}>Add money</button>
        <button className="btn red" disabled={busy} onClick={() => run(false)}>Deduct</button>
        <button className="btn sec" onClick={onClose}>Cancel</button>
      </div>
      <div className="err">{err}</div>
    </Modal>
  );
}

function HistoryModal({ user, onClose }) {
  const [rows, setRows] = useState(null);
  useState(() => {
    (async () => {
      const [w, ext] = await Promise.all([
        getDocs(query(collection(db, 'transfers'), where('participants', 'array-contains', user.id))),
        getDocs(collection(db, 'users', user.id, 'txns')),
      ]);
      setRows(
        [
          ...w.docs.map((d) => ({ ...d.data(), id: d.id, kind: 'wallet' })),
          ...ext.docs.map((d) => ({ ...d.data(), id: d.id, kind: 'upi' })),
        ].sort((a, b) => (b.ts?.seconds || 0) - (a.ts?.seconds || 0)),
      );
    })();
  });

  return (
    <Modal onClose={onClose}>
      <h3 style={{ marginTop: 0 }}>{user.name} — payment history</h3>
      {!rows ? (
        <p className="mut">Loading…</p>
      ) : (
        <table>
          <thead><tr><th>When</th><th>Details</th><th className="right">Amount</th></tr></thead>
          <tbody>
            {rows.map((r) => {
              let label;
              if (r.kind === 'upi') label = <>UPI app → {r.payeeName} ({r.payeeVpa}) <span className={`pill ${r.status === 'success' ? 'ok' : 'no'}`}>{r.status}</span></>;
              else if (r.type === 'admin') label = `Admin ${r.direction} — ${r.note}`;
              else if (r.type === 'service') label = `${r.service} • ${r.provider}`;
              else label = r.from === user.id ? `Sent to ${r.toName}` : `Received from ${r.fromName}`;
              const out = r.kind === 'upi' || r.type === 'service' || (r.type === 'p2p' && r.from === user.id) || r.direction === 'debit';
              // older UPI-app records stored rupees (possibly fractional); newer ones store paise
              const amt = r.kind === 'upi' && !Number.isInteger(r.amount) ? Math.round(r.amount * 100) : r.amount;
              return (
                <tr key={r.id}>
                  <td className="mut">{when(r.ts)}</td>
                  <td>{label}</td>
                  <td className="right"><b>{out ? '−' : '+'}{rupees(amt)}</b></td>
                </tr>
              );
            })}
            {rows.length === 0 && <tr><td colSpan="3" className="mut">No payments</td></tr>}
          </tbody>
        </table>
      )}
      <p className="right"><button className="btn sec" onClick={onClose}>Close</button></p>
    </Modal>
  );
}

function NotifyModal({ user, onClose }) {
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [err, setErr] = useState('');

  const send = async () => {
    if (!title.trim()) return setErr('Title required');
    await addDoc(collection(db, 'notifications'), { title: title.trim(), body: body.trim(), target: user.id, ts: serverTimestamp() });
    onClose();
  };

  return (
    <Modal onClose={onClose}>
      <h3 style={{ marginTop: 0 }}>Notify {user.name}</h3>
      <input placeholder="Title" value={title} onChange={(e) => setTitle(e.target.value)} />
      <textarea rows="3" placeholder="Message" value={body} onChange={(e) => setBody(e.target.value)} />
      <div className="row"><button className="btn" onClick={send}>Send</button><button className="btn sec" onClick={onClose}>Cancel</button></div>
      <div className="err">{err}</div>
    </Modal>
  );
}

export default function Users() {
  const { users, loadUsers } = useAdmin();
  const [q, setQ] = useState('');
  const [modal, setModal] = useState(null); // {kind, user}
  const list = users.filter((u) => !q.trim() || `${u.name} ${u.upiId} ${u.phone}`.toLowerCase().includes(q.trim().toLowerCase()));
  const close = () => setModal(null);

  return (
    <div className="card">
      <div className="row">
        <input placeholder="Search name, mobile or UPI ID" value={q} onChange={(e) => setQ(e.target.value)} />
        <button className="btn sec" style={{ flex: 0 }} onClick={loadUsers}>Refresh</button>
      </div>
      <table>
        <thead><tr><th>Name</th><th>UPI ID</th><th className="right">Balance</th><th /></tr></thead>
        <tbody>
          {list.map((u) => (
            <tr key={u.id}>
              <td>{u.name}</td>
              <td className="mut">{u.upiId}</td>
              <td className="right"><b>{rupees(u.balance)}</b></td>
              <td className="right">
                <button className="btn sm" onClick={() => setModal({ kind: 'adj', user: u })}>Balance</button>{' '}
                <button className="btn sm sec" onClick={() => setModal({ kind: 'hist', user: u })}>History</button>{' '}
                <button className="btn sm sec" onClick={() => setModal({ kind: 'msg', user: u })}>Notify</button>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
      {modal?.kind === 'adj' && <AdjustModal user={modal.user} onClose={close} />}
      {modal?.kind === 'hist' && <HistoryModal user={modal.user} onClose={close} />}
      {modal?.kind === 'msg' && <NotifyModal user={modal.user} onClose={close} />}
    </div>
  );
}
