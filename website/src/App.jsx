import { useCallback, useEffect, useState } from 'react';
import { onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import { collection, doc, getDoc, getDocs } from 'firebase/firestore';
import { auth, db } from './firebase.js';
import { AdminCtx } from './ui.jsx';
import Dashboard from './views/Dashboard.jsx';
import Users from './views/Users.jsx';
import Txns from './views/Txns.jsx';
import Notify from './views/Notify.jsx';
import Loans from './views/Loans.jsx';
import Ledger from './views/Ledger.jsx';

const TABS = [
  ['dash', 'Dashboard', Dashboard],
  ['users', 'Users & balance', Users],
  ['txns', 'Transactions', Txns],
  ['notify', 'Notifications', Notify],
  ['loans', 'Loans', Loans],
  ['ledger', 'Ledger check', Ledger],
];

function Login({ error, setError }) {
  const [phone, setPhone] = useState('');
  const [pass, setPass] = useState('');
  const [busy, setBusy] = useState(false);

  const submit = async (e) => {
    e.preventDefault();
    setError('');
    if (!/^\d{10}$/.test(phone.trim())) return setError('Enter the 10-digit admin number');
    setBusy(true);
    try {
      await signInWithEmailAndPassword(auth, `${phone.trim()}@kjk.com`, pass);
    } catch {
      setError('Wrong number or password');
    }
    setBusy(false);
  };

  return (
    <section id="login">
      <form className="card" onSubmit={submit}>
        <div className="logo">P</div>
        <h2 style={{ margin: '4px 0' }}>Payly Admin</h2>
        <p className="mut" style={{ margin: '0 0 12px' }}>Powered by KJK</p>
        <input inputMode="numeric" maxLength={10} placeholder="Admin mobile number" autoComplete="username" value={phone} onChange={(e) => setPhone(e.target.value)} />
        <input type="password" placeholder="Password" autoComplete="current-password" value={pass} onChange={(e) => setPass(e.target.value)} />
        <div className="err">{error}</div>
        <button className="btn" style={{ width: '100%' }} disabled={busy}>{busy ? 'Signing in…' : 'Log in'}</button>
      </form>
    </section>
  );
}

export default function App() {
  const [user, setUser] = useState(undefined); // undefined = loading, null = signed out
  const [phone, setPhone] = useState('');
  const [error, setError] = useState('');
  const [users, setUsers] = useState([]);
  const [tab, setTab] = useState('dash');

  const loadUsers = useCallback(async () => {
    const [us, ws] = await Promise.all([getDocs(collection(db, 'users')), getDocs(collection(db, 'wallets'))]);
    const bal = Object.fromEntries(ws.docs.map((d) => [d.id, d.data().balance || 0]));
    setUsers(
      us.docs
        .map((d) => ({ id: d.id, ...d.data(), balance: bal[d.id] || 0 }))
        .sort((a, b) => (a.name || '').localeCompare(b.name || '')),
    );
  }, []);

  useEffect(
    () =>
      onAuthStateChanged(auth, async (u) => {
        if (!u) return setUser(null);
        const p = (u.email || '').split('@')[0];
        let isAdmin = false;
        try {
          const me = await getDoc(doc(db, 'users', u.uid));
          isAdmin = me.exists() && me.data().role === 'admin';
          if (!isAdmin) isAdmin = (await getDoc(doc(db, 'admins', p))).exists();
        } catch { /* denied */ }
        if (!isAdmin) {
          setError('This account is not an admin');
          await signOut(auth);
          return;
        }
        setPhone(p);
        await loadUsers();
        setUser(u);
      }),
    [loadUsers],
  );

  if (user === undefined) return <p style={{ padding: 24 }} className="mut">Loading…</p>;
  if (user === null) return <Login error={error} setError={setError} />;

  const View = TABS.find((t) => t[0] === tab)[2];
  return (
    <AdminCtx.Provider value={{ users, loadUsers }}>
      <header>
        <h1>Payly Admin</h1>
        <span style={{ color: '#d9ccf5' }}>+91 {phone}</span>
        <button className="btn sec sm" onClick={() => signOut(auth)}>Log out</button>
      </header>
      <nav>
        {TABS.map(([k, label]) => (
          <button key={k} className={tab === k ? 'on' : ''} onClick={() => setTab(k)}>{label}</button>
        ))}
      </nav>
      <main><View key={tab} /></main>
    </AdminCtx.Provider>
  );
}
