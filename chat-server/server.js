// Payly real-time chat. Clients connect with Socket.IO and prove who they are with their Firebase ID token.
// Messages are written to Firestore (same `chats/{id}/messages` collection the app already reads), then pushed
// live to both people. If this server is down the app falls back to writing Firestore directly, so nothing is lost.
const http = require("http");
const { Server } = require("socket.io");
const admin = require("firebase-admin");

const PORT = process.env.PORT || 4000;
const ORIGINS = (process.env.ALLOWED_ORIGINS || "*").split(",");
const DEV = process.env.DEV_NO_FIREBASE === "1"; // local tests only: token = "uid:name", messages kept in memory

let fs = null, verify;
if (DEV) {
  verify = async (t) => { const [uid, name] = String(t).split(":"); if (!uid) throw new Error("bad"); return { uid, name: name || uid }; };
} else {
  // FIREBASE_SERVICE_ACCOUNT = the service-account JSON (plain or base64). Never commit it.
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT || "";
  if (!raw.trim()) { console.error("FIREBASE_SERVICE_ACCOUNT is empty. In Render: Environment, add FIREBASE_SERVICE_ACCOUNT and paste the whole service-account JSON file (Firebase console, Project settings, Service accounts, Generate new private key)."); process.exit(1); }
  const json = raw.trim().startsWith("{") ? raw : Buffer.from(raw, "base64").toString("utf8");
  let cred;
  try { cred = JSON.parse(json); } catch { console.error("FIREBASE_SERVICE_ACCOUNT is not valid JSON. Paste the entire downloaded .json file, from the first { to the last }."); process.exit(1); }
  admin.initializeApp({ credential: admin.credential.cert(cred) });
  fs = admin.firestore();
  verify = async (t) => { const d = await admin.auth().verifyIdToken(String(t)); return { uid: d.uid, name: d.name || "" }; };
}

const chatId = (a, b) => (a < b ? `${a}_${b}` : `${b}_${a}`);
const server = http.createServer((req, res) => {
  if (req.url === "/health") { res.writeHead(200, { "Content-Type": "application/json" }); return res.end(JSON.stringify({ ok: true, online: online.size })); }
  res.writeHead(404); res.end();
});
const io = new Server(server, { cors: { origin: ORIGINS }, pingInterval: 20000, pingTimeout: 20000, maxHttpBufferSize: 10_000 });

const online = new Map(); // uid -> number of connected devices
const buckets = new Map(); // uid -> {n, reset}: 30 messages / 10 s
const limited = (uid) => { const now = Date.now(), b = buckets.get(uid); if (!b || b.reset < now) { buckets.set(uid, { n: 1, reset: now + 10000 }); return false; } return ++b.n > 30; };

io.use(async (socket, next) => {
  try {
    const user = await verify(socket.handshake.auth && socket.handshake.auth.token);
    socket.data.uid = user.uid; socket.data.name = user.name;
    next();
  } catch { next(new Error("unauthorized")); }
});

io.on("connection", (socket) => {
  const uid = socket.data.uid;
  socket.emit("chat:capabilities", { idempotentSend: true });
  socket.join(`u:${uid}`);
  online.set(uid, (online.get(uid) || 0) + 1);
  io.to(`w:${uid}`).emit("presence", { uid, online: true });

  // Start watching someone's online state. Ack returns who is online right now.
  socket.on("watch", (uids, ack) => {
    const list = (Array.isArray(uids) ? uids : []).filter((x) => typeof x === "string").slice(0, 50);
    list.forEach((u) => socket.join(`w:${u}`));
    if (typeof ack === "function") ack(Object.fromEntries(list.map((u) => [u, online.has(u)])));
  });

  socket.on("typing", (d) => {
    if (d && typeof d.to === "string") io.to(`u:${d.to}`).emit("typing", { from: uid, on: !!d.on });
  });

  // d = { to, text, toName?, id? }. Ack: { ok, id, ts } or { ok:false, error }.
  socket.on("send", async (d, ack) => {
    const reply = typeof ack === "function" ? ack : () => {};
    try {
      const to = d && d.to, text = d && typeof d.text === "string" ? d.text.trim() : "";
      if (typeof to !== "string" || !to || to === uid) return reply({ ok: false, error: "bad recipient" });
      if (!text || text.length > 500) return reply({ ok: false, error: "bad text" });
      if (limited(uid)) return reply({ ok: false, error: "slow down" });
      const cid = chatId(uid, to);
      if (d.id != null && (typeof d.id !== "string" || !/^[A-Za-z0-9]{20}$/.test(d.id))) {
        return reply({ ok: false, error: "bad message id" });
      }
      let id = d.id, ts = Date.now(), created = true;
      if (fs) {
        const ref = fs.collection("chats").doc(cid);
        const msg = id ? ref.collection("messages").doc(id) : ref.collection("messages").doc();
        id = msg.id;
        const result = await fs.runTransaction(async (tx) => {
          const existing = (await tx.get(msg)).data();
          if (existing) return { created: false, matches: existing.from === uid && existing.text === text, ts: existing.ts?.toMillis() };
          tx.set(ref, { participants: [uid, to].sort(), names: { [uid]: socket.data.name || "", [to]: String(d.toName || "").slice(0, 60) }, lastMsg: text, lastFrom: uid, lastTs: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
          tx.create(msg, { from: uid, text, ts: admin.firestore.FieldValue.serverTimestamp() });
          return { created: true, matches: true };
        });
        if (!result.matches) return reply({ ok: false, error: "message id is already in use" });
        created = result.created;
        ts = result.ts ?? ts;
      } else id ??= ts + "-" + Math.random().toString(36).slice(2, 8);
      const m = { id, cid, from: uid, to, text, ts };
      if (created) io.to(`u:${to}`).to(`u:${uid}`).emit("message", m);
      reply({ ok: true, id, ts });
    } catch (e) { console.error("send failed", e.message); reply({ ok: false, error: "server error" }); }
  });

  socket.on("disconnect", () => {
    const n = (online.get(uid) || 1) - 1;
    if (n <= 0) { online.delete(uid); io.to(`w:${uid}`).emit("presence", { uid, online: false }); } else online.set(uid, n);
  });
});

server.listen(PORT, () => console.log(`Payly chat server on :${PORT}${DEV ? " (DEV, no Firebase)" : ""}`));
