"""Local BSS discovery queue. No external services or dependencies."""
import json
import time
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit, parse_qs
from pathlib import Path
from server_coordinator import ServerCoordinator

COORDINATOR = ServerCoordinator(Path(__file__).with_name('shared_servers.json'), warmup=6)

GRAPHICS_FILE = Path(__file__).with_name('searcher_graphics.json')
GRAPHICS_LOCK = threading.Lock()
GRAPHICS = json.loads(GRAPHICS_FILE.read_text(encoding='utf-8')) if GRAPHICS_FILE.exists() else {}
QUEUE = {}
LOCK = threading.Lock()
RANK = dict(basic=1, common=1, moon=2, rare=3, gummy=4, epic=5,
            legendary=6, festive=7, mythic=7, supreme=8)

def snapshot(kind=None):
    now = time.time()
    with LOCK:
        for key in list(QUEUE):
            if QUEUE[key]['expires'] < now:
                del QUEUE[key]
        rows = [dict(item, age=int(now-item['time'])) for item in QUEUE.values()
                if kind is None or item['type'] == kind]
    return sorted(rows, key=lambda x: ({'vicious':0, 'sprout':1, 'puffshroom':2}[x['type']],
                                       -x['priority'], -int(x.get('level') or 0) if str(x.get('level')).isdigit() else 0,
                                       x['age']))

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def reply(self, status, data):
        with GRAPHICS_LOCK:
            data = dict(data, **GRAPHICS)
        body = json.dumps(data).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlsplit(self.path).path
        if path == '/health':
            return self.reply(200, {'ok': True, 'localOnly': True, 'coordination': True})
        if path == '/servers/state':
            place = parse_qs(urlsplit(self.path).query).get('placeId', [''])[0]
            return self.reply(200, COORDINATOR.state(place))
        kinds = {'/queue':'sprout', '/next':'sprout',
                 '/vicious-queue':'vicious', '/vicious-next':'vicious',
                 '/puffshroom-queue':'puffshroom', '/puffshroom-next':'puffshroom'}
        if path not in kinds and path != '/hud':
            return self.reply(404, {'error':'unknown endpoint'})
        rows = snapshot(kinds.get(path))
        if path.endswith('next'):
            return self.reply(200, rows[0] if rows else {'empty':True})
        self.reply(200, {'queue':rows})

    def do_POST(self):
        path = urlsplit(self.path).path
        kinds = {'/report':'sprout', '/vicious':'vicious', '/puffshroom':'puffshroom'}
        try:
            length = int(self.headers.get('Content-Length', '0'))
            if not 0 < length <= 16384:
                raise ValueError('invalid length')
            data = json.loads(self.rfile.read(length))
            if not isinstance(data, dict):
                raise ValueError('object required')
            if path.startswith('/servers/') and 'searcherDisable3d' in data:
                if type(data['searcherDisable3d']) is not bool:
                    raise ValueError('boolean required')
                with GRAPHICS_LOCK:
                    GRAPHICS['searcherDisable3d'] = data['searcherDisable3d']
                    temp = GRAPHICS_FILE.with_suffix('.tmp')
                    temp.write_text(json.dumps(GRAPHICS), encoding='utf-8')
                    temp.replace(GRAPHICS_FILE)
            if path == '/servers/graphics':
                return self.reply(200, dict(ok=True, **COORDINATOR.state(data.get('placeId', ''))))
            if path.startswith('/servers/'):
                return self.reply(200, COORDINATOR.request(path.rsplit('/', 1)[1], data))
            kind = kinds.get(path)
            if kind is None or not isinstance(data.get('jobId'), str):
                raise ValueError('invalid target')
            now = time.time()
            rarity = str(data.get('rarity') or data.get('level') or 'basic').lower()
            key = '|'.join([kind, data['jobId'], str(data.get('fieldName', 'unknown'))])
            item = {k:data.get(k) for k in ('jobId','placeId','fieldName','searcherTag','kind','level')}
            item.update(type=kind, rarity=rarity, time=now,
                        priority=RANK.get(rarity, 1), expires=now+(120 if kind=='vicious' else 240))
            with LOCK:
                QUEUE[key] = item
            self.reply(200, {'ok':True})
        except (ValueError, TypeError):
            self.reply(400, {'error':'invalid request'})

if __name__ == '__main__':
    print('BSS local queue: http://127.0.0.1:18889 (Ctrl+C to stop)', flush=True)
    ThreadingHTTPServer(('127.0.0.1', 18889), Handler).serve_forever()
