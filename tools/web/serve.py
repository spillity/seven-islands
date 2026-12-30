# Serves the browser test on this computer only, and writes the frame-rate log beside it.
import http.server, functools, os, webbrowser
here = os.path.dirname(os.path.abspath(__file__))
class H(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, '.wasm': 'application/wasm'}
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        self.send_header('Cache-Control', 'no-cache')
        super().end_headers()
    def do_POST(self):
        body = self.rfile.read(min(int(self.headers.get('Content-Length', 0)), 2000))
        with open(os.path.join(here, 'browser-log.txt'), 'ab') as f:
            f.write(body + b'\n')
        self.send_response(204); self.end_headers()
    def log_message(self, *a):
        pass
s = http.server.ThreadingHTTPServer(('127.0.0.1', 8060), functools.partial(H, directory=os.path.join(here, 'web')))
url = 'http://127.0.0.1:8060/'
print('Game is at', url, '- close this window to stop.')
webbrowser.open(url)
s.serve_forever()
