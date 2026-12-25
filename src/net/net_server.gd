class_name NetServer
extends RefCounted
## Where rooms on the internet are. The room server is tools/net/worker,
## on Aarsh's free Cloudflare plan. Empty, only play on the same network is offered.

const ROOMS := "wss://adda-rooms.bombay-adda.workers.dev/room"
const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ"   ## no I, L or O
