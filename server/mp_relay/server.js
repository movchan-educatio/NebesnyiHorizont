const http = require("http");
const crypto = require("crypto");
const { WebSocketServer } = require("ws");

const PORT = parseInt(process.env.PORT || "8080", 10);
const MAX_PLAYERS_PER_ROOM = 8;
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

/** @type {Map<string, {code: string, hostId: string, mapId: string, modeId: string, isPublic: boolean, started: boolean, createdAt: number, clients: Map<string, any>}>} */
const rooms = new Map();
/** @type {Map<string, {id: string, ws: any, name: string, preset: number, roomCode: string | null, alive: boolean}>} */
const peers = new Map();

function randomId() {
  return crypto.randomBytes(4).toString("hex");
}

function generateRoomCode() {
  for (let attempt = 0; attempt < 64; attempt++) {
    let code = "";
    for (let i = 0; i < 4; i++) {
      code += CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)];
    }
    if (!rooms.has(code)) return code;
  }
  return randomId().slice(0, 4).toUpperCase();
}

function sendJson(ws, payload) {
  if (ws && ws.readyState === 1) {
    ws.send(JSON.stringify(payload));
  }
}

function serializeRoom(room) {
  const players = [];
  for (const p of room.clients.values()) {
    players.push({
      id: p.id,
      name: p.name,
      preset: p.preset,
      design_code: p.designCode || "",
      is_host: p.id === room.hostId,
    });
  }
  return {
    code: room.code,
    host_id: room.hostId,
    map_id: room.mapId,
    mode_id: room.modeId,
    is_public: room.isPublic,
    started: room.started,
    max_players: MAX_PLAYERS_PER_ROOM,
    players,
  };
}

function broadcastRoom(room, payload, excludeId = null) {
  const raw = JSON.stringify(payload);
  for (const [id, p] of room.clients.entries()) {
    if (id !== excludeId && p.ws && p.ws.readyState === 1) {
      p.ws.send(raw);
    }
  }
}

function leaveCurrentRoom(peer) {
  if (!peer.roomCode) return;
  const room = rooms.get(peer.roomCode);
  peer.roomCode = null;
  if (!room) return;
  room.clients.delete(peer.id);
  if (room.clients.size === 0) {
    rooms.delete(room.code);
    return;
  }
  if (room.hostId === peer.id) {
    const nextPeer = room.clients.values().next().value;
    room.hostId = nextPeer.id;
  }
  broadcastRoom(room, { t: "peer_left", peer_id: peer.id });
  broadcastRoom(room, { t: "room_update", room: serializeRoom(room) });
}

const server = http.createServer((req, res) => {
  if (req.url === "/health" || req.url === "/") {
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(
      JSON.stringify({
        ok: true,
        service: "sky-horizon-mp-relay",
        rooms: rooms.size,
        players: peers.size,
      })
    );
    return;
  }
  res.writeHead(404);
  res.end("Not found");
});

const wss = new WebSocketServer({ server });

wss.on("connection", (ws) => {
  const peer = {
    id: randomId(),
    ws,
    name: "PILOT",
    preset: 0,
    designCode: "",
    roomCode: null,
    alive: true,
  };
  peers.set(peer.id, peer);
  sendJson(ws, { t: "welcome", peer_id: peer.id });

  ws.on("pong", () => {
    peer.alive = true;
  });

  ws.on("message", (buf) => {
    let msg;
    try {
      msg = JSON.parse(buf.toString("utf8"));
    } catch {
      return;
    }
    if (!msg || typeof msg.t !== "string") return;

    switch (msg.t) {
      case "hello": {
        if (typeof msg.name === "string" && msg.name.trim()) {
          peer.name = msg.name.trim().slice(0, 20);
        }
        if (typeof msg.preset === "number") {
          peer.preset = Math.max(0, Math.min(32, Math.floor(msg.preset)));
        }
        if (typeof msg.design_code === "string") {
          peer.designCode = msg.design_code.trim().slice(0, 320);
        }
        if (peer.roomCode && rooms.has(peer.roomCode)) {
          const room = rooms.get(peer.roomCode);
          broadcastRoom(room, { t: "room_update", room: serializeRoom(room) });
        }
        break;
      }

      case "list_rooms": {
        const list = [];
        for (const room of rooms.values()) {
          if (room.isPublic && room.clients.size < MAX_PLAYERS_PER_ROOM) {
            list.push(serializeRoom(room));
          }
        }
        sendJson(ws, { t: "rooms_list", rooms: list });
        break;
      }

      case "create_room": {
        leaveCurrentRoom(peer);
        if (typeof msg.name === "string" && msg.name.trim()) {
          peer.name = msg.name.trim().slice(0, 20);
        }
        if (typeof msg.preset === "number") {
          peer.preset = Math.max(0, Math.min(32, Math.floor(msg.preset)));
        }
        if (typeof msg.design_code === "string") {
          peer.designCode = msg.design_code.trim().slice(0, 320);
        }
        const code = generateRoomCode();
        const room = {
          code,
          hostId: peer.id,
          mapId: typeof msg.map_id === "string" ? msg.map_id.slice(0, 32) : "airport",
          modeId: typeof msg.mode_id === "string" ? msg.mode_id.slice(0, 24) : "freestyle",
          isPublic: msg.is_public !== false,
          started: false,
          createdAt: Date.now(),
          clients: new Map([[peer.id, peer]]),
        };
        rooms.set(code, room);
        peer.roomCode = code;
        sendJson(ws, { t: "room_update", room: serializeRoom(room) });
        break;
      }

      case "join_room": {
        const code = String(msg.code || "").trim().toUpperCase();
        const room = rooms.get(code);
        if (!room) {
          sendJson(ws, { t: "error", message: "Room not found: " + code });
          return;
        }
        if (room.clients.size >= MAX_PLAYERS_PER_ROOM) {
          sendJson(ws, { t: "error", message: "Room is full" });
          return;
        }
        leaveCurrentRoom(peer);
        if (typeof msg.name === "string" && msg.name.trim()) {
          peer.name = msg.name.trim().slice(0, 20);
        }
        if (typeof msg.preset === "number") {
          peer.preset = Math.max(0, Math.min(32, Math.floor(msg.preset)));
        }
        if (typeof msg.design_code === "string") {
          peer.designCode = msg.design_code.trim().slice(0, 320);
        }
        room.clients.set(peer.id, peer);
        peer.roomCode = code;
        broadcastRoom(room, { t: "room_update", room: serializeRoom(room) });
        if (room.started) {
          sendJson(ws, {
            t: "start_match",
            map_id: room.mapId,
            mode_id: room.modeId,
            code: room.code,
          });
        }
        break;
      }

      case "leave_room": {
        leaveCurrentRoom(peer);
        sendJson(ws, { t: "left_room" });
        break;
      }

      case "start_match": {
        if (!peer.roomCode) return;
        const room = rooms.get(peer.roomCode);
        if (!room || room.hostId !== peer.id) return;
        if (typeof msg.map_id === "string" && msg.map_id) {
          room.mapId = msg.map_id.slice(0, 32);
        }
        if (typeof msg.mode_id === "string" && msg.mode_id) {
          room.modeId = msg.mode_id.slice(0, 24);
        }
        room.started = true;
        broadcastRoom(room, { t: "room_update", room: serializeRoom(room) });
        broadcastRoom(room, {
          t: "start_match",
          map_id: room.mapId,
          mode_id: room.modeId,
          code: room.code,
        });
        break;
      }

      case "state": {
        if (!peer.roomCode) return;
        const room = rooms.get(peer.roomCode);
        if (!room) return;
        broadcastRoom(
          room,
          {
            t: "state",
            peer_id: peer.id,
            name: peer.name,
            d: msg.d || {},
          },
          peer.id
        );
        break;
      }

      case "event": {
        if (!peer.roomCode) return;
        const room = rooms.get(peer.roomCode);
        if (!room) return;
        broadcastRoom(
          room,
          {
            t: "event",
            peer_id: peer.id,
            name: peer.name,
            ev: msg.ev || {},
          },
          peer.id
        );
        break;
      }
    }
  });

  ws.on("close", () => {
    leaveCurrentRoom(peer);
    peers.delete(peer.id);
  });

  ws.on("error", () => {
    leaveCurrentRoom(peer);
    peers.delete(peer.id);
  });
});

// Keepalive ping every 25s so mobile 4G/5G NATs and Render proxies stay open
setInterval(() => {
  for (const peer of peers.values()) {
    if (!peer.alive) {
      try {
        peer.ws.terminate();
      } catch {}
      continue;
    }
    peer.alive = false;
    try {
      peer.ws.ping();
    } catch {}
  }
}, 25000);

server.listen(PORT, () => {
  console.log(`[SkyHorizon MP Relay] Listening on port ${PORT}`);
});
