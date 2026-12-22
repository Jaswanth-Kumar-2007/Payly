import { useEffect, useState } from 'react';
import { addDoc, collection, deleteField, doc, getDocs, increment, query, serverTimestamp, updateDoc, where, writeBatch } from 'firebase/firestore';
import { auth, db } from '../firebase.js';
import { Avatar, Modal, downloadCsv, rupees, useAdmin, when } from '../ui.jsx';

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
  useEffect(() => {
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
  }, [user.id]);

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
              if (r.kind === 'upi') label = <>UPI app → {r.payeeName} ({r.payeeVpa}) <span className={`pill ${r.status === 'success' ? 'ok' : r.status === 'pending' ? 'wait' : 'no'}`}>{r.status}</span></>;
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

function ManageModal({ user, onClose, open }) {
  const { loadUsers, toast } = useAdmin();
  const [busy, setBusy] = useState(false);
  const me = auth.currentUser?.uid;
  const isMe = user.id === me;

  const run = async (fn, done) => {
    setBusy(true);
    try {
      await fn();
      await loadUsers();
      toast(done);
      onClose();
    } catch (e) {
      toast(e.code === 'permission-denied' ? 'Blocked by Firestore rules. Publish the latest firestore.rules.' : 'Something went wrong. Try again.');
      setBusy(false);
    }
  };

  const rename = () => {
    const n = prompt('New display name', user.name || '');
    if (n && n.trim()) run(() => updateDoc(doc(db, 'users', user.id), { name: n.trim() }), 'Name updated');
  };
  const freeze = () => {
    if (!user.frozen && !confirm(`Put ${user.name}'s account on hold? They will not be able to make payments (they can still receive money).`)) return;
    run(() => updateDoc(doc(db, 'users', user.id), { frozen: !user.frozen }), user.frozen ? 'Account re-enabled' : 'Account on hold');
  };
  const resetPin = () => {
    if (confirm(`Reset ${user.name}'s UPI PIN? They will be asked to create a new one on their next payment.`))
      run(() => updateDoc(doc(db, 'wallets', user.id), { pinHash: deleteField() }), 'PIN reset');
  };
  const toggleAdmin = () => {
    if (isMe) return toast("You can't change your own role");
    const make = user.role !== 'admin';
    if (confirm(make ? `Make ${user.name} an admin?` : `Remove admin rights from ${user.name}?`))
      run(() => updateDoc(doc(db, 'users', user.id), { role: make ? 'admin' : deleteField() }), make ? 'Now an admin' : 'Admin removed');
  };

  return (
    <Modal onClose={onClose}>
      <div className="who" style={{ marginBottom: 8 }}>
        <Avatar name={user.name} />
        <div><b style={{ fontSize: 18 }}>{user.name}</b><small>{user.upiId}</small></div>
        <span style={{ marginLeft: 'auto' }}>
          {user.role === 'admin' && <span className="pill admin">Admin</span>}{' '}
          {user.frozen && <span className="pill no">On hold</span>}
        </span>
      </div>
      <div className="kv">
        <span>Balance</span><b>{rupees(user.balance)}</b>
        <span>Phone</span><div>{user.phone || '—'}</div>
        <span>Joined</span><div>{when(user.createdAt)}</div>
        <span>User ID</span><div className="mono">{user.id}</div>
      </div>
      <div className="actions">
        <button className="btn" onClick={() => open('adj', user)}>Add / deduct money</button>
        <button className="btn sec" onClick={() => open('hist', user)}>Payment history</button>
        <button className="btn sec" onClick={() => open('msg', user)}>Send notification</button>
        <button className="btn sec" disabled={busy} onClick={rename}>Rename</button>
        <button className={`btn ${user.frozen ? 'green' : 'warn'}`} disabled={busy} onClick={freeze}>{user.frozen ? 'Re-enable account' : 'Put on hold'}</button>
        <button className="btn sec" disabled={busy} onClick={resetPin}>Reset UPI PIN</button>
        <button className="btn sec" disabled={busy || isMe} onClick={toggleAdmin}>{user.role === 'admin' ? 'Remove admin' : 'Make admin'}</button>
      </div>
      <p className="mut" style={{ fontSize: 12.5 }}>On hold blocks payments from this account only. Receiving money and logging in still work.</p>
      <p className="right" style={{ margin: 0 }}><button className="btn sec" onClick={onClose}>Close</button></p>
    </Modal>
  );
}

export default function Users() {
  const { users, loadUsers } = useAdmin();
  const [q, setQ] = useState('');
  const [filter, setFilter] = useState('all');
  const [sort, setSort] = useState('name');
  const [modal, setModal] = useState(null); // {kind, user}
  const close = () => setModal(null);
  const open = (kind, user) => setModal({ kind, user });

  const filters = {
    all: () => true,
    admin: (u) => u.role === 'admin',
    hold: (u) => u.frozen,
    zero: (u) => !u.balance,
  };
  const list = users
    .filter((u) => !q.trim() || `${u.name} ${u.upiId} ${u.phone}`.toLowerCase().includes(q.trim().toLowerCase()))
    .filter(filters[filter])
    .sort((a, b) =>
      sort === 'balance' ? b.balance - a.balance : sort === 'new' ? (b.createdAt?.seconds || 0) - (a.createdAt?.seconds || 0) : (a.name || '').localeCompare(b.name || ''),
    );
  const counts = { all: users.length, admin: users.filter(filters.admin).length, hold: users.filter(filters.hold).length, zero: users.filter(filters.zero).length };

  return (
    <div className="card">
      <div className="row">
        <input placeholder="Search name, mobile or UPI ID" value={q} onChange={(e) => setQ(e.target.value)} />
        <select value={sort} onChange={(e) => setSort(e.target.value)} style={{ maxWidth: 200 }}>
          <option value="name">Sort: Name</option>
          <option value="balance">Sort: Balance (high)</option>
          <option value="new">Sort: Newest</option>
        </select>
        <button className="btn sec" style={{ flex: 0 }} onClick={loadUsers}>Refresh</button>
        <button className="btn sec" style={{ flex: 0, whiteSpace: 'nowrap' }} onClick={() => downloadCsv('payly-users.csv', [['Name', 'Phone', 'UPI ID', 'Balance (INR)', 'Role', 'Status'], ...list.map((u) => [u.name, u.phone, u.upiId, u.balance / 100, u.role || 'user', u.frozen ? 'on hold' : 'active'])])}>Export CSV</button>
      </div>
      <div className="chips">
        {[['all', 'All'], ['admin', 'Admins'], ['hold', 'On hold'], ['zero', 'Zero balance']].map(([k, label]) => (
          <button key={k} className={`chip ${filter === k ? 'on' : ''}`} onClick={() => setFilter(k)}>{label} ({counts[k]})</button>
        ))}
      </div>
      <div className="tbl">
        <table>
          <thead><tr><th>User</th><th>UPI ID</th><th>Status</th><th className="right">Balance</th><th /></tr></thead>
          <tbody>
            {list.map((u) => (
              <tr key={u.id}>
                <td><div className="who"><Avatar name={u.name} /><div><b>{u.name}</b><small>{u.phone}</small></div></div></td>
                <td className="mut">{u.upiId}</td>
                <td>
                  {u.role === 'admin' && <span className="pill admin">Admin</span>}{' '}
                  {u.frozen ? <span className="pill no">On hold</span> : <span className="pill ok">Active</span>}
                </td>
                <td className="right"><b>{rupees(u.balance)}</b></td>
                <td className="right" style={{ whiteSpace: 'nowrap' }}>
                  <button className="btn sm" onClick={() => open('adj', u)}>Balance</button>{' '}
                  <button className="btn sm sec" onClick={() => open('manage', u)}>Manage</button>
                </td>
              </tr>
            ))}
            {list.length === 0 && <tr><td colSpan="5" className="mut">No users match</td></tr>}
          </tbody>
        </table>
      </div>
      {modal?.kind === 'manage' && <ManageModal user={modal.user} onClose={close} open={open} />}
      {modal?.kind === 'adj' && <AdjustModal user={modal.user} onClose={close} />}
      {modal?.kind === 'hist' && <HistoryModal user={modal.user} onClose={close} />}
      {modal?.kind === 'msg' && <NotifyModal user={modal.user} onClose={close} />}
    </div>
  );
}
