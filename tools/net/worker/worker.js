// The Online room server for the internet, for Cloudflare's free plan.
// wss://<this worker>/room/CODE is the room called CODE; it exists while
// somebody is in it. It does exactly what src/net/room_server.gd does for a
// home network, so keep the two alike. Nothing is stored or logged.

const PROTO = 1;                    // NetPack.PROTO
const MOST = 8;                     // players
const QUIET = 45000;                // ms of silence before someone counts as gone
const LOADING = 180000;             // the same for somebody whose game is still loading the city
const BIGGEST = 8192;               // bytes in one packet
const BUSIEST = 40;                 // packets a second from one player
const CODE = /^\/room\/([A-HJKMNP-Z]{5})$/;

export default {
  async fetch(request, env) {
    const path = CODE.exec(new URL(request.url).pathname);
    if (!path) return new Response("Bombay Tera Adda: rooms are for the game.\n", { status: 404 });
    if (request.headers.get("Upgrade") !== "websocket") return new Response("This door is for the game.\n", { status: 426 });
    return env.ROOMS.get(env.ROOMS.idFromName(path[1])).fetch(request);
  },
};

export class Room {
  constructor() {
    this.peers = new Set();
    this.opened = 0;
    this.sweep = null;
  }

  async fetch() {
    const [client, ws] = Object.values(new WebSocketPair());
    // plain accept: a room full of players talks all the time, so there is
    // nothing for hibernation to save
    ws.accept();
    ws.binaryType = "arraybuffer";
    const p = { ws, id: 0, name: "", look: 0, heard: Date.now(), allowance: BUSIEST, playing: false };
    if (this.peers.size >= MOST * 2) {
      ws.close(1013, "busy");
      return new Response(null, { status: 101, webSocket: client });
    }
    if (this.peers.size === 0) this.opened = Date.now();
    this.peers.add(p);
    ws.addEventListener("message", (e) => this.got(p, e.data));
    ws.addEventListener("close", () => this.drop(p));
    ws.addEventListener("error", () => this.drop(p));
    this.sweep ??= setInterval(() => this.quiet(), 5000);
    return new Response(null, { status: 101, webSocket: client });
  }

  got(p, data) {
    const now = Date.now();
    p.allowance = Math.min(p.allowance + (BUSIEST * (now - p.heard)) / 1000, BUSIEST * 2);
    p.heard = now;
    if (typeof data === "string") {
      if (p.id === 0 && data.length <= BIGGEST) this.hello(p, data);
      return;
    }
    if (data.byteLength > BIGGEST || p.id === 0 || p.allowance < 1) return;
    p.allowance -= 1;
    p.playing = true;
    const out = new Uint8Array(data.byteLength + 1);
    out[0] = p.id;
    out.set(new Uint8Array(data), 1);
    for (const o of this.peers) if (o !== p && o.playing) this.send(o, out);  // no use to somebody still loading
  }

  hello(p, text) {
    let d;
    try { d = JSON.parse(text); } catch { d = null; }
    if (d === null || typeof d !== "object" || d.t !== "hello") return this.refuse(p, "That is not a game.");
    if (d.v !== PROTO) return this.refuse(p, "You and the room have different versions of the game.");
    const taken = new Set([...this.peers].map((o) => o.id));
    let id = 0;
    for (let i = 1; i <= MOST && id === 0; i++) if (!taken.has(i)) id = i;
    if (id === 0) return this.refuse(p, "The room is full.");
    p.name = cleanName(d.name) || `Player ${id}`;
    p.look = Math.min(255, Math.max(0, Math.trunc(Number(d.look)) || 0));
    const peers = [...this.peers].filter((o) => o.id > 0).map((o) => ({ id: o.id, name: o.name, look: o.look }));
    p.id = id;
    this.say(p, { t: "welcome", id, name: p.name, age: (Date.now() - this.opened) / 1000, peers });
    this.tell(p, { t: "join", id, name: p.name, look: p.look });
  }

  refuse(p, why) {
    this.say(p, { t: "no", why });
    this.peers.delete(p);
    try { p.ws.close(4000, why); } catch {}
  }

  drop(p) {
    if (!this.peers.delete(p)) return;
    try { p.ws.close(1000, "bye"); } catch {}
    if (p.id > 0) this.tell(p, { t: "leave", id: p.id });
    if (this.peers.size === 0 && this.sweep !== null) {
      clearInterval(this.sweep);     // an empty room costs nothing
      this.sweep = null;
    }
  }

  quiet() {
    for (const p of [...this.peers]) if (Date.now() - p.heard > (p.playing || p.id === 0 ? QUIET : LOADING)) this.drop(p);
  }

  send(p, what) {
    try { p.ws.send(what); } catch { this.drop(p); }
  }
  say(p, d) { this.send(p, JSON.stringify(d)); }
  tell(but, d) { for (const o of [...this.peers]) if (o !== but && o.id > 0) this.say(o, d); }
}

function cleanName(s) {
  // eslint-disable-next-line no-control-regex
  return [...String(s ?? "").replace(/[\u0000-\u001f\u007f]/g, "").trim()].slice(0, 16).join("").trim();
}
