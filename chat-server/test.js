// Starts the server in DEV mode and checks delivery, presence, typing and rejection of bad tokens.
const { spawn } = require("child_process");
const { io } = require("socket.io-client");
const assert = require("assert");
const PORT = 4137;
const srv = spawn(process.execPath, ["server.js"], { env: { ...process.env, PORT, DEV_NO_FIREBASE: "1" }, stdio: "inherit" });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const once = (s, ev) => new Promise((r) => s.once(ev, r));
const mk = (token) => io(`http://localhost:${PORT}`, { auth: { token }, transports: ["websocket"], reconnection: false });
(async () => {
  try {
    await wait(800);
    const bad = mk(""); const err = await once(bad, "connect_error"); assert.equal(err.message, "unauthorized"); bad.close();
    const a = mk("alice:Alice"), b = mk("bob:Bob"); await Promise.all([once(a, "connect"), once(b, "connect")]);
    const id = "abcdEFGH0123456789ij";
    const delivered = once(b, "message");
    const identified = await new Promise((r) => a.emit("send", { id, to: "bob", text: "idempotent transport" }, r));
    assert.equal(identified.id, id);
    assert.equal((await delivered).id, id);
    const invalid = await new Promise((r) => a.emit("send", { id: "bad/id", to: "bob", text: "invalid" }, r));
    assert.equal(invalid.ok, false);
    const pres = await new Promise((r) => a.emit("watch", ["bob", "carol"], r)); assert.deepEqual(pres, { bob: true, carol: false });
    const got = once(b, "message"), echo = once(a, "message");
    const ack = await new Promise((r) => a.emit("send", { to: "bob", text: "hello bob" }, r));
    assert.ok(ack.ok && ack.id);
    const m = await got; assert.equal(m.text, "hello bob"); assert.equal(m.from, "alice"); assert.equal(m.cid, "alice_bob");
    assert.equal((await echo).id, ack.id); // sender's other devices get it too
    const ty = once(b, "typing"); a.emit("typing", { to: "bob", on: true }); assert.deepEqual(await ty, { from: "alice", on: true });
    const bad2 = await new Promise((r) => a.emit("send", { to: "bob", text: "" }, r)); assert.equal(bad2.ok, false);
    const self = await new Promise((r) => a.emit("send", { to: "alice", text: "x" }, r)); assert.equal(self.ok, false);
    const off = once(a, "presence"); b.close(); assert.deepEqual(await off, { uid: "bob", online: false });
    console.log("chat server tests passed"); a.close(); srv.kill(); process.exit(0);
  } catch (e) { console.error("TEST FAILED", e); srv.kill(); process.exit(1); }
})();
