import { useCallback, useEffect, useState } from 'react';
import { addDoc, collection, deleteDoc, doc, getDocs, limit, orderBy, query, serverTimestamp } from 'firebase/firestore';
import { db } from '../firebase.js';
import { useAdmin, when } from '../ui.jsx';

export default function Notify() {
  const { users } = useAdmin();
  const [target, setTarget] = useState('all');
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [err, setErr] = useState('');
  const [sent, setSent] = useState(null);

  const load = useCallback(async () => {
    const s = await getDocs(query(collection(db, 'notifications'), orderBy('ts', 'desc'), limit(50)));
    setSent(s.docs);
  }, []);
  useEffect(() => { load(); }, [load]);

  const send = async () => {
    if (!title.trim()) return setErr('Title required');
    await addDoc(collection(db, 'notifications'), { title: title.trim(), body: body.trim(), target, ts: serverTimestamp() });
    setTitle(''); setBody(''); setErr('');
    load();
  };

  const remove = async (id) => {
    await deleteDoc(doc(db, 'notifications', id));
    load();
  };

  return (
    <>
      <div className="card" style={{ marginBottom: 16 }}>
        <h3 style={{ marginTop: 0 }}>Send notification</h3>
        <select value={target} onChange={(e) => setTarget(e.target.value)}>
          <option value="all">All users</option>
          {users.map((u) => <option key={u.id} value={u.id}>{u.name} ({u.upiId})</option>)}
        </select>
        <input placeholder="Title" value={title} onChange={(e) => setTitle(e.target.value)} />
        <textarea rows="3" placeholder="Message" value={body} onChange={(e) => setBody(e.target.value)} />
        <button className="btn" onClick={send}>Send</button> <span className="err">{err}</span>
        <p className="mut" style={{ fontSize: 13 }}>Users see it in Alerts and as a pop-up at the top while the app is open.</p>
      </div>
      <div className="card">
        <h3 style={{ marginTop: 0 }}>Sent</h3>
        {!sent ? <p className="mut">Loading…</p> : (
          <table>
            <tbody>
              {sent.map((d) => {
                const n = d.data();
                return (
                  <tr key={d.id}>
                    <td className="mut">{when(n.ts)}</td>
                    <td><b>{n.title}</b><br />{n.body}</td>
                    <td>{n.target === 'all' ? 'All users' : users.find((u) => u.id === n.target)?.name || n.target}</td>
                    <td className="right"><button className="btn sm red" onClick={() => remove(d.id)}>Delete</button></td>
                  </tr>
                );
              })}
              {sent.length === 0 && <tr><td className="mut">Nothing sent yet</td></tr>}
            </tbody>
          </table>
        )}
      </div>
    </>
  );
}
