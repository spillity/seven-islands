class_name NetServer
extends RefCounted
## Where rooms on the internet are. Empty until there is a room server
## (tools/net/worker): then only play on the same network is offered.

const ROOMS := ""                             ## e.g. "wss://adda.example.workers.dev/room"
const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ"   ## no I, L or O
