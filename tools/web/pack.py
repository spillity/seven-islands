#!/usr/bin/env python3
"""Makes a web export (with sound.pck beside it, from sound_pack.gd) fit Cloudflare's free plan (25 MB a file):
tools/web/pack.py EXPORT_FOLDER SITE_FOLDER

The two big files are gzipped and cut into pieces; a few lines in the page put
them together again while they download. The pieces' names change with what is
in them, so a browser keeps them until there is a new version."""
import gzip, hashlib, os, re, shutil, sys

PIECE = 20_000_000
src, out = sys.argv[1:3]
shutil.rmtree(os.path.join(out, "site"), ignore_errors=True)
site = os.path.join(out, "site")
os.makedirs(site + "/p")
parts = {}
for f in ("index.pck", "index.wasm", "sound.pck"):
    z = gzip.compress(open(os.path.join(src, f), "rb").read(), 9, mtime=0)
    tag = hashlib.sha256(z).hexdigest()[:12]
    parts[f] = []
    for i in range(0, len(z), PIECE):
        n = "p/%s-%02d.bin" % (tag, i // PIECE)
        open(os.path.join(site, n), "wb").write(z[i:i + PIECE])
        parts[f].append(n)
for f in os.listdir(src):
    if f not in parts and f != "index.html":
        shutil.copy(os.path.join(src, f), site)

loader = """<script>
const PIECES = %s;
const plainFetch = window.fetch.bind(window);
window.fetch = (what, how) => {
	const url = typeof what === "string" ? what : what.url;
	const list = PIECES[url.split("?")[0].split("/").pop()];
	if (!list) return plainFetch(what, how);
	let i = 0, reader = null, given = 0, skip = 0, tries = 0;
	const joined = new ReadableStream({
		async pull(c) {
			for (;;) {
				try {
					if (!reader) {
						if (i === list.length) return c.close();
						const r = await plainFetch(list[i]);
						if (!r.ok) throw new Error("status " + r.status);
						reader = r.body.getReader();
						skip = given;            // what the last try already handed over
					}
					let { done, value } = await reader.read();
					if (done) {
						reader = null; i += 1; given = 0; tries = 0;
						continue;
					}
					if (skip > 0) {
						const n = Math.min(skip, value.length);
						skip -= n;
						value = value.subarray(n);
					}
					if (value.length === 0) continue;
					given += value.length;
					return c.enqueue(value);
				} catch (e) {
					reader = null;
					if (++tries > 5) {
						document.body.insertAdjacentHTML("beforeend", "<p style='position:fixed;top:40%%;width:100%%;text-align:center;color:#fff;font:20px sans-serif'>The download stopped. Load this page again to go on.</p>");
						throw e;
					}
					await new Promise((ok) => setTimeout(ok, 1000 * tries));
				}
			}
		},
	});
	return Promise.resolve(new Response(joined.pipeThrough(new DecompressionStream("gzip")), {
		headers: { "Content-Type": url.includes(".wasm") ? "application/wasm" : "application/octet-stream" },
	}));
};
</script>
""" % str(parts).replace("'", '"')
page = open(os.path.join(src, "index.html")).read()
at = page.index("<script src=\"index.js\"")
open(os.path.join(site, "index.html"), "w").write(page[:at] + loader + page[at:])
open(os.path.join(site, "_headers"), "w").write("""/*
  Cross-Origin-Opener-Policy: same-origin
  Cross-Origin-Embedder-Policy: require-corp
  X-Content-Type-Options: nosniff
/p/*
  Cache-Control: public, max-age=31536000, immutable
""")
open(os.path.join(out, "wrangler.toml"), "w").write("""name = "bta"
compatibility_date = "2026-06-01"
workers_dev = true

[assets]
directory = "site"
""")
big = max(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(site) for f in fs)
total = sum(os.path.getsize(os.path.join(d, f)) for d, _, fs in os.walk(site) for f in fs)
print("%.0f MB in all, biggest file %.1f MB" % (total / 1e6, big / 1e6))
assert big < 25 * 1024 * 1024
