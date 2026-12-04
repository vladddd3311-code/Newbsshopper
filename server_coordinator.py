"""Atomic, loopback-only coordination for Roblox clients on this PC."""
import json
import threading
import time
import uuid
from pathlib import Path


class ServerCoordinator:
    def __init__(self, path=None, clock=time.time, warmup=0):
        self.lock = threading.Lock()
        self.clock = clock
        self.ready_at = clock() + warmup
        self.path = Path(path) if path else None
        self.places = {}
        self.accounts = {}
        self.active = {}
        self.reserved = {}
        if self.path and self.path.exists():
            saved = json.loads(self.path.read_text(encoding='utf-8'))
            for key, value in saved.get('places', {}).items():
                ids = list(dict.fromkeys(str(x).lower() for x in value.get('visited', [])))[:1000]
                self.places[str(key)] = dict(visited=ids, cycle=max(1, int(value.get('cycle', 1))),
                                             last=str(value.get('last', '')).lower())
            for item in saved.get('active', []):
                self.active[(str(item['place']), item['job'])] = dict(account=item['account'], expires=None)
            for item in saved.get('reserved', []):
                self.reserved[(str(item['place']), item['job'])] = dict(account=item['account'], expires=item['expires'])

    def _save(self):
        if self.path:
            temp = self.path.with_suffix('.tmp')
            temp.write_text(json.dumps({'places': self.places,
                'active': [dict(place=p, job=j, account=v['account']) for (p, j), v in self.active.items()],
                'reserved': [dict(place=p, job=j, **v) for (p, j), v in self.reserved.items()]}), encoding='utf-8')
            temp.replace(self.path)

    def _cleanup(self):
        now = self.clock()
        for table in (self.active, self.reserved):
            for key in list(table):
                if table[key]['expires'] is not None and table[key]['expires'] <= now:
                    del table[key]

    def _state(self, place):
        history = self.places.setdefault(place, dict(visited=[], cycle=1, last=''))
        return dict(placeId=place, count=len(history['visited']), cycle=history['cycle'], visited=history['visited'][:] if len(history['visited'])<1000 else [],
                    occupied=[job for (pid, job) in self.active if pid == place],
                    reserved=[job for (pid, job) in self.reserved if pid == place],
                    ready=self.clock() >= self.ready_at)

    def state(self, place):
        with self.lock:
            self._cleanup()
            return self._state(str(place))

    def request(self, action, data):
        with self.lock:
            self._cleanup()
            account = str(data.get('account', ''))
            place = str(data.get('placeId', ''))
            job = str(data.get('jobId', '')).strip().lower()
            if not account.isdigit() or not place.isdigit() or len(job) > 128:
                return dict(ok=False, reason='invalid_request')
            now = self.clock()

            def answer(ok, **extra):
                return dict(ok=ok, **extra, **self._state(place))

            def blocked(target):
                key = (place, target)
                return any(table.get(key, {}).get('account') not in (None, account)
                           for table in (self.active, self.reserved))

            if action == 'register':
                for key in list(self.active):
                    if self.active[key]['account'] == account:
                        del self.active[key]
                token = uuid.uuid4().hex
                self.accounts[account] = dict(token=token, current=None, departing=False)
                for key in list(self.reserved):
                    if self.reserved[key]['account'] == account:
                        del self.reserved[key]
                if not job or blocked(job):
                    self._save()
                    return answer(False, token=token, reason='occupied')
                key = (place, job)
                self.accounts[account]['current'] = key
                self.active[key] = dict(account=account, expires=None)
                if self.reserved.get(key, {}).get('account') == account:
                    del self.reserved[key]
                self._save()
                return answer(True, token=token)

            owner = self.accounts.get(account)
            if not owner:
                return answer(False, reason='register_required')
            if owner['token'] != data.get('token'):
                return answer(False, reason='stale_session')

            if action == 'presence':
                if owner.get('departing') and not data.get('cancelDeparture'):
                    return answer(False, reason='departing')
                if not job or blocked(job):
                    return answer(False, reason='occupied')
                previous = owner.get('current')
                key = (place, job)
                if previous and previous != key and self.active.get(previous, {}).get('account') == account:
                    del self.active[previous]
                owner['current'] = key
                owner['departing'] = False
                self.active[key] = dict(account=account, expires=None)
                if self.reserved.get(key, {}).get('account') == account:
                    del self.reserved[key]
                if previous != key:
                    self._save()
                return answer(True)

            if action == 'claim':
                if now < self.ready_at:
                    return answer(False, reason='warming_up')
                candidates = data.get('candidates', [job])
                if not isinstance(candidates, list) or not 0 < len(candidates) <= 150:
                    return answer(False, reason='invalid_candidates')
                visited = set(self._state(place)['visited'])
                target = None
                for candidate in candidates:
                    candidate = str(candidate).strip().lower()
                    if not candidate or len(candidate) > 128 or owner.get('current') == (place, candidate):
                        continue
                    if candidate in visited and data.get('forTask') is not True:
                        continue
                    if not blocked(candidate):
                        target = candidate
                        break
                if target is None:
                    return answer(False, reason='no_available_server')
                for key in list(self.reserved):
                    if self.reserved[key]['account'] == account:
                        del self.reserved[key]
                self.reserved[(place, target)] = dict(account=account, expires=None)
                self._save()
                return answer(True, jobId=target)

            if action == 'depart':
                owner['departing'] = True
                key = (place, job)
                if self.active.get(key, {}).get('account') == account:
                    del self.active[key]
                if owner.get('current') == key:
                    owner['current'] = None
                self._save()
                return answer(True)

            if action == 'release':
                key = (place, job)
                if self.reserved.get(key, {}).get('account') == account:
                    del self.reserved[key]
                    self._save()
                return answer(True)

            if action == 'checked':
                key = (place, job)
                if owner.get('current') != key or self.active.get(key, {}).get('account') != account:
                    return answer(False, reason='not_present')
                history = self.places[place]
                if len(history['visited']) == 1000 and history['last'] != job:
                    history['visited'] = []
                    history['cycle'] += 1
                if job not in history['visited']:
                    history['visited'].append(job)
                    history['last'] = job
                    self._save()
                return answer(True)
            return answer(False, reason='unknown_action')
