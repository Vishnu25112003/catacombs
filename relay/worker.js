// Online rooms for Catacombs. The host's phone runs the match; this only hands out
// room codes and passes messages between the host and the guests. Only the list of public rooms is stored, while they are open.
//
//   /host         opens a room. The host is told "code ABCDE", then "+id" / "-id" as guests come and go.
//   /join/ABCDE   enters it. The guest is told "room ABCDE", then "id 123".
//   /play?v=7     enters an open playground, or opens one if there is none: told as a guest or as a host.
//                 not=ABCDE leaves one out.
//   /privacy      the privacy policy, for the store pages.
//   /rooms?v=7    lists the public rooms of that game version.
//   A host makes its room public by sending the text "info {...}", again whenever that changes and every
//   20 seconds; a room not heard of for STALE is no longer listed.
//   Host frames start with the guest's id (uint32, little endian), both ways. Guest frames are bare.
//   For several guests at once the host sends id 0, a count (uint8), their ids, then the message.
import { DurableObject } from "cloudflare:workers";
import privacy from "../legal/privacy.txt"; // the one the game shows

const LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"; // no 0 O 1 I L
const MAX_GUESTS = 63;
const MAX_BYTES = 8192;

const MAX_PER_SECOND = { guest: 120, host: 600 }; // frames; a full room of 64 stays well below
// Public rooms are listed under a game-made name only. As ALIASES in scripts/autoload/net.gd.
const ALIAS = /^(Tallow|Sconce|Wickett|Vesper|Ember|Taper|Cinder|Moth|Beacon|Lantern|Beeswax|Flicker) [1-9]\d$/;

const STALE = 50000;
const MAX_LISTED = 500;

const pick = () => [...crypto.getRandomValues(new Uint32Array(5))].map((n) => LETTERS[n % LETTERS.length]).join("");

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const lobby = env.LOBBY.get(env.LOBBY.idFromName("world"));
    const version = Number(url.searchParams.get("v")) || 0;
    if (url.pathname === "/rooms") return Response.json(await lobby.open(version), { headers: { "Cache-Control": "no-store" } });
    if (url.pathname === "/privacy") return new Response(privacy, { headers: { "Content-Type": "text/plain; charset=utf-8" } });
    if (request.headers.get("Upgrade") !== "websocket") return new Response("Catacombs online rooms\n");
    const path = url.pathname;
    const { success } = await env.DOORS.limit({ key: request.headers.get("CF-Connecting-IP") ?? "local" });
    if (!success) return new Response("Too many tries. Wait a minute.", { status: 429 });
    const enter = (code, role) =>
      env.ROOMS.get(env.ROOMS.idFromName(code)).fetch(new Request(`https://room/${role}/${code}`, request));
    if (path === "/host") {
      for (let tries = 0; tries < 5; tries++) {
        const answer = await enter(pick(), "host");
        if (answer.status !== 409) return answer;
      }
      return new Response("No free room", { status: 503 });
    }
    if (path === "/play") {
      const seat = await lobby.seat(version, url.searchParams.get("not"));
      return enter(seat.code, seat.fresh ? "host" : "join");
    }
    const code = path.match(/^\/join\/([A-Z2-9]{5})$/)?.[1];
    return code ? enter(code, "join") : new Response("Not found", { status: 404 });
  },
};

// The public rooms: code -> { v, name, players, max, minutes, playing, playground, open, seen }.
export class Lobby extends DurableObject {
  async rooms() {
    const all = await this.ctx.storage.list();
    const old = [...all].filter(([, r]) => Date.now() - r.seen > STALE).map(([code]) => code);
    for (const code of old) all.delete(code);
    if (old.length) await this.ctx.storage.delete(old.slice(0, 128));
    return all;
  }

  async open(v) {
    const all = [...(await this.rooms())].filter(([, r]) => r.v === v);
    const rooms = all.filter(([, r]) => r.open && !r.playground).sort(() => Math.random() - 0.5).slice(0, 30);
    return {
      rooms: rooms.map(([code, r]) => ({ code, name: r.name, players: r.players, max: r.max, minutes: r.minutes, playing: r.playing })),
      playground: all.reduce((n, [, r]) => n + (r.playground ? r.players : 0), 0),
    };
  }

  // The fullest playground with a place left, so people end up together; or a new one.
  async seat(v, not) {
    const [best] = [...(await this.rooms())]
      .filter(([code, r]) => r.playground && r.open && r.v === v && code !== not)
      .sort((a, b) => b[1].players - a[1].players);
    if (best) {
      const [code, r] = best;
      r.players++;
      r.open = r.players < r.max;
      await this.ctx.storage.put(code, r);
      return { code, fresh: false };
    }
    const code = pick();
    await this.ctx.storage.put(code, { v, name: "", players: 1, max: 16, minutes: 0, playing: true, playground: true, open: true, seen: Date.now() });
    return { code, fresh: true };
  }

  async update(code, info) {
    const known = await this.ctx.storage.get(code);
    if (!known && (await this.ctx.storage.list({ limit: MAX_LISTED })).size >= MAX_LISTED) return;
    await this.ctx.storage.put(code, { ...info, seen: Date.now() });
  }

  // missed: someone found no host there. A playground being opened right now deserves a moment.
  async remove(code, missed = false) {
    const known = await this.ctx.storage.get(code);
    if (known && !(missed && Date.now() - known.seen < 5000)) await this.ctx.storage.delete(code);
  }
}

export class Room extends DurableObject {
  rates = new Map(); // socket -> [second, frames in it]

  tooFast(from, most) {
    const now = Math.floor(Date.now() / 1000);
    const [second, count] = this.rates.get(from) ?? [0, 0];
    this.rates.set(from, second === now ? [now, count + 1] : [now, 1]);
    return second === now && count >= most;
  }

  open(tag) {
    return this.ctx.getWebSockets(tag).filter((s) => s.readyState === WebSocket.OPEN);
  }

  get lobby() {
    return this.env.LOBBY.get(this.env.LOBBY.idFromName("world"));
  }

  // The host's word about its room, trimmed to what the list needs.
  async announce(code, text) {
    let raw;
    try { raw = JSON.parse(text); } catch { return; }
    if (typeof raw !== "object" || raw === null) return;
    const number = (n, top) => Math.min(Math.max(Math.trunc(Number(n)) || 0, 0), top);
    await this.lobby.update(code, {
      v: number(raw.v, 1e6), name: ALIAS.test(raw.name) ? raw.name : "", players: number(raw.players, 64), max: number(raw.max, 64),
      minutes: number(raw.minutes, 1000), playing: !!raw.playing, playground: !!raw.playground, open: !!raw.open,
    });
  }

  async fetch(request) {
    const [, role, code] = new URL(request.url).pathname.split("/");
    const [host] = this.open("host");
    if (role === "host" && host) return new Response("Taken", { status: 409 });
    const [client, server] = Object.values(new WebSocketPair());
    const answer = new Response(null, { status: 101, webSocket: client });
    if (role === "host") {
      this.ctx.acceptWebSocket(server, ["host", `c${code}`]);
      server.send(`code ${code}`);
      return answer;
    }
    const full = this.open("guest").length >= MAX_GUESTS;
    if (!host || full) {
      server.accept();
      if (!host) await this.lobby.remove(code, true);
      server.close(host ? 4002 : 4001, host ? "full" : "no such room");
      return answer;
    }
    const id = 2 + (crypto.getRandomValues(new Uint32Array(1))[0] % 0x7ffffff0);
    this.ctx.acceptWebSocket(server, ["guest", `g${id}`]);
    server.serializeAttachment(id);
    server.send(`room ${code}`);
    server.send(`id ${id}`);
    host.send(`+${id}`);
    return answer;
  }

  async webSocketMessage(from, data) {
    const id = from.deserializeAttachment();
    if (this.tooFast(from, id ? MAX_PER_SECOND.guest : MAX_PER_SECOND.host)) return from.close(1008, "too fast");
    if (typeof data === "string") {
      // Only the host sends text: "-id" shows a guest out, "info {...}" lists the room for everyone.
      if (!id && data.startsWith("info ") && data.length < 400) await this.announce(this.ctx.getTags(from)[1].slice(1), data.slice(5));
      if (!id && data[0] === "-") for (const s of this.open(`g${data.slice(1, 12)}`)) s.close(4000, "removed");
      return;
    }
    if (data.byteLength > MAX_BYTES) return from.close(1009, "too big");
    if (id) {
      const [host] = this.open("host");
      if (!host) return;
      const out = new Uint8Array(4 + data.byteLength);
      new DataView(out.buffer).setUint32(0, id, true);
      out.set(new Uint8Array(data), 4);
      host.send(out);
    } else if (data.byteLength >= 4) {
      const view = new DataView(data);
      let to = [view.getUint32(0, true)], start = 4;
      if (to[0] === 0) {
        start = 5 + 4 * (data.byteLength > 4 ? view.getUint8(4) : 0);
        if (start === 5 || data.byteLength < start) return;
        to = Array.from({ length: (start - 5) / 4 }, (_, i) => view.getUint32(5 + 4 * i, true));
      }
      const message = data.slice(start);
      for (const id of to) for (const s of this.open(`g${id}`)) s.send(message);
    }
  }

  async webSocketClose(gone) {
    this.rates.delete(gone);
    try { gone.close(); } catch {}
    const id = gone.deserializeAttachment();
    if (id) for (const s of this.open("host")) s.send(`-${id}`);
    else {
      for (const s of this.open("guest")) s.close(4000, "host left");
      await this.lobby.remove(this.ctx.getTags(gone)[1].slice(1));
    }
  }

  webSocketError(gone) {
    return this.webSocketClose(gone);
  }
}
