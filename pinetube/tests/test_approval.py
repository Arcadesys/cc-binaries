#!/usr/bin/env python3
"""Checks the converter's request-and-approve flow, with no YouTube and no ffmpeg.

    python3 tests/test_approval.py

Pretends yt-dlp found a video, runs the converter on a local port, and plays the
parts: a player asks, the owner approves on the admin page, the player plays.
"""
import json, os, shutil, sys, tempfile, threading
from http.server import ThreadingHTTPServer
from urllib.error import HTTPError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen, build_opener, HTTPRedirectHandler

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'server'))
import pinetube_server as pt

fails = 0


def check(ok, what):
    global fails
    print(('ok   ' if ok else 'FAIL ') + what)
    if not ok:
        fails += 1


VIDEOS = {
    'cat video': {'key': 'abc123', 'title': 'Cat plays piano', 'duration': 95.0, 'url': 'https://www.youtube.com/watch?v=abc123'},
    'https://youtu.be/abc123': {'key': 'abc123', 'title': 'Cat plays piano', 'duration': 95.0, 'url': 'https://www.youtube.com/watch?v=abc123'},
    'dog video': {'key': 'dog999', 'title': 'Dog, <b>surfing</b>', 'duration': 30.0, 'url': 'https://www.youtube.com/watch?v=dog999'},
}


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *a, **k):
        return None


def main():
    lookups = []

    def look_up(q):
        lookups.append(q)
        if q not in VIDEOS:
            raise RuntimeError('could not find that video: no results')
        return dict(VIDEOS[q])
    pt.look_up = look_up
    loads = []

    class FakeJob:
        def info(self):
            return {'id': 'job1', 'status': 'working', 'frames': 0, 'done': False}
    pt.Server.load = lambda self, q, w, h, fps: loads.append(q) or FakeJob()

    tmp = tempfile.mkdtemp()
    server = pt.Server(tmp, None)
    httpd = ThreadingHTTPServer(('127.0.0.1', 0), pt.make_handler(server))
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    base = 'http://127.0.0.1:%d' % httpd.server_address[1]
    key = server.admin_key

    def get(path):
        with urlopen(base + path, timeout=10) as r:
            return r.read().decode()

    def code(path):
        try:
            urlopen(base + path, timeout=10)
            return 200
        except HTTPError as e:
            return e.code

    def press(do, video, k=key):
        body = urlencode({'key': k, 'do': do, 'video': video}).encode()
        try:
            r = build_opener(NoRedirect).open(Request(base + '/admin', data=body), timeout=10)
            return r.status, ''
        except HTTPError as e:
            return e.code, e.headers.get('Location', '')

    try:
        check(json.loads(get('/health'))['approval'] is True, 'approval is on unless --open')
        check(len(key) >= 10, 'an admin key was made')
        check(get('/library') == '', 'the library starts empty')

        r = json.loads(get('/load?q=' + quote('cat video')))
        check('Not approved yet' in r.get('error', '') and 'Cat plays piano' in r['error'],
              '/load of an unapproved video is refused, naming it')
        check(loads == [], 'nothing was converted')
        check(len(server.library.pending) == 1, '... and it became a request')

        check(get('/request?q=' + quote('https://youtu.be/abc123')) == 'requested\tCat plays piano',
              'asking again for the same video (by link) says requested')
        check(len(server.library.pending) == 1, 'the same video is not listed twice')
        check(get('/request?q=' + quote('dog video')) == 'requested\tDog, <b>surfing</b>', 'a second request')
        check(get('/request?q=' + quote('nothing here')).startswith('error\tcould not find'), 'a search with no hit says why')
        check(get('/request?q=').startswith('error\t'), 'an empty request is refused')

        check(code('/admin') == 403 and code('/admin?key=wrong') == 403, 'the admin page needs the key')
        page = get('/admin?key=' + key)
        check('Cat plays piano' in page and 'APPROVE' in page, 'the admin page lists the requests')
        check('<b>surfing</b>' not in page and '&lt;b&gt;surfing' in page, 'titles on the page are escaped')
        check(press('approve', 'abc123', 'wrong')[0] == 403, 'buttons need the key too')

        status, where = press('approve', 'abc123')
        check(status == 303 and 'Approved' in where, 'APPROVE goes back to the page with a note')
        check(loads == ['https://www.youtube.com/watch?v=abc123'], 'approving starts converting it')
        check(get('/library') == 'https://www.youtube.com/watch?v=abc123\tCat plays piano\n', 'the library lists it')
        check(get('/request?q=' + quote('cat video')) == 'approved\tCat plays piano', 'asking for it now says approved')

        n = len(lookups)
        r = json.loads(get('/load?q=' + quote('https://www.youtube.com/watch?v=abc123')))
        check(r.get('id') == 'job1' and len(lookups) == n, 'an approved link plays with no new lookup')
        r = json.loads(get('/load?q=' + quote('cat plays piano')))
        check(r.get('id') == 'job1', 'an approved title plays too')

        press('reject', 'dog999')
        check(server.library.pending == [] and len(server.library.approved) == 1, 'TURN DOWN drops the request')
        press('remove', 'abc123')
        check(get('/library') == '', 'REMOVE takes it out of the library')

        again = pt.Library(tmp)
        check(again.approved == [] and again.pending == [], 'the library is saved to disk')
        press('approve', 'nope')
        check(pt.Server(tmp, None).admin_key == key, 'the admin key stays the same after a restart')

        public = ThreadingHTTPServer(('127.0.0.1', 0), pt.make_handler(server, admin=False))
        threading.Thread(target=public.serve_forever, daemon=True).start()
        pub = 'http://127.0.0.1:%d' % public.server_address[1]
        try:
            urlopen(pub + '/admin?key=' + key, timeout=10); pc = 200
        except HTTPError as e:
            pc = e.code
        check(pc == 404, 'the public port (the tunnel) has no admin page, even with the key')
        try:
            urlopen(Request(pub + '/admin', data=urlencode({'key': key, 'do': 'approve', 'video': 'x'}).encode()), timeout=10); pc = 200
        except HTTPError as e:
            pc = e.code
        check(pc == 404, '... and no admin buttons')
        with urlopen(pub + '/request?q=' + quote('dog video'), timeout=10) as r:
            check(r.read().decode().startswith('requested'), 'requests still work on the public port')
        public.shutdown()

        server.open = True
        loads.clear()
        r = json.loads(get('/load?q=' + quote('anything at all')))
        check(loads == ['anything at all'], '--open plays anything')
    finally:
        httpd.shutdown()
        shutil.rmtree(tmp, ignore_errors=True)
    print('%d failed' % fails if fails else 'all passed')
    sys.exit(1 if fails else 0)


if __name__ == '__main__':
    main()
