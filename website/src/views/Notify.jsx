import { useCallback, useEffect, useState } from 'react';
import { addDoc, collection, deleteDoc, doc, getDocs, limit, orderBy, query, serverTimestamp } from 'firebase/firestore';
import { db } from '../firebase.js';
import { useAdmin, when } from '../ui.jsx';

const TEMPLATES = [
  ['Welcome to Payly', 'Thanks for joining. Add money, scan a QR and pay in seconds.'],
  ['Scheduled maintenance', 'Payly will be briefly unavailable tonight for maintenance. Sorry for the trouble.'],
  ['New feature', 'Try the new Budget tracker in Profile to keep an eye on your spending.'],
];

export default function Notify() {
  const { users, toast } = useAdmin();
  const [target, setTarget] = useState('all');
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [err, setErr] = useState('');
  const [sent, setSent] = useState(null);
  const [loadErr, setLoadErr] = useState('');
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    setLoadErr('');
    try {
      const s = await getDocs(query(collection(db, 'notifications'), orderBy('ts', 'desc'), limit(100)));
      setSent(s.docs);
    } catch (e) {
      setSent([]);
      setLoadErr(
        e.code === 'permission-denied'
          ? 'Previous notifications are blocked by the Firestore rules. Publish the latest firestore.rules from the repo (admins can read all notifications) and refresh.'
          : 'Could not load notifications. Check your connection and try again.',
      );
    }
  }, []);
  useEffect(() => { load(); }, [load]);

  const send = async () => {
    if (!title.trim()) return setErr('Title required');
    setBusy(true);
    try {
      await addDoc(collection(db, 'notifications'), { title: title.trim(), body: body.trim(), target, ts: serverTimestamp() });
      setTitle(''); setBody(''); setErr('');
      toast('Notification sent');
      load();
    } catch {
      setErr('Could not send. Check your connection and try again.');
    }
    setBusy(false);
  };

  const remove = async (id) => {
    if (!confirm('Delete this notification for everyone it was sent to?')) return;
    await deleteDoc(doc(db, 'notifications', id));
    toast('Deleted');
    load();
  };

  const nameOf = (t) => (t === 'all' ? 'All users' : users.find((u) => u.id === t)?.name || t);

  return (
    <>
      <div className="card" style={{ marginBottom: 16 }}>
        <h3>Send notification</h3>
        <div className="chips">
          {TEMPLATES.map(([t, b]) => <button key={t} className="chip" onClick={() => { setTitle(t); setBody(b); }}>{t}</button>)}
        </div>
        <select value={target} onChange={(e) => setTarget(e.target.value)}>
          <option value="all">All users</option>
          {users.map((u) => <option key={u.id} value={u.id}>{u.name} ({u.upiId})</option>)}
        </select>
        <input placeholder="Title" value={title} onChange={(e) => setTitle(e.target.value)} />
        <textarea rows="3" placeholder="Message" value={body} onChange={(e) => setBody(e.target.value)} />
        <button className="btn" disabled={busy} onClick={send}>{busy ? 'Sending…' : 'Send'}</button> <span className="err">{err}</span>
        <p className="mut" style={{ fontSize: 13 }}>Users get an Android notification (with a Mark as read button) and see it in Alerts.</p>
      </div>
      <div className="card">
        <div className="row"><h3 style={{ margin: 0 }}>Sent ({sent ? sent.length : '…'})</h3><button className="btn sec sm" style={{ flex: 0 }} onClick={load}>Refresh</button></div>
        {loadErr && <p className="err">{loadErr}</p>}
        {!sent ? <p className="mut">Loading…</p> : (
          <div className="tbl">
            <table>
              <tbody>
                {sent.map((d) => {
                  const n = d.data();
                  return (
                    <tr key={d.id}>
                      <td className="mut" style={{ whiteSpace: 'nowrap' }}>{when(n.ts)}</td>
                      <td><b>{n.title}</b><br />{n.body}</td>
                      <td><span className="pill admin">{nameOf(n.target)}</span></td>
                      <td className="right"><button className="btn sm red" onClick={() => remove(d.id)}>Delete</button></td>
                    </tr>
                  );
                })}
                {sent.length === 0 && !loadErr && <tr><td className="mut">Nothing sent yet</td></tr>}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </>
  );
}
