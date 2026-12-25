"""Check generated sample states, relative destinations and localhost responses."""
from functools import partial
from html.parser import HTMLParser
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread
from urllib.parse import unquote, urlsplit
from urllib.request import urlopen
import json
import re

samples = Path(__file__).resolve().parent / "samples"

class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.destinations = []
        self.ids = set()

    def handle_starttag(self, tag, attributes):
        attrs = dict(attributes)
        self.ids.update([attrs["id"]] if "id" in attrs else [])
        self.destinations.extend(attrs[key] for key in ("href", "src") if key in attrs)

pages = {}
for path in samples.rglob("*.html"):
    page = Links()
    page.feed(path.read_text())
    pages[path.resolve()] = page
    for private in ("/Users/", "/private/", "/var/folders/"):
        assert private not in path.read_text(), (path, private)
for path, page in pages.items():
    for destination in page.destinations:
        url = urlsplit(destination)
        if url.scheme or url.netloc:
            continue
        target = (path.parent / unquote(url.path)).resolve() if url.path else path
        assert target.is_relative_to(samples), (path, destination)
        assert target.is_file(), (path, destination)
        if url.fragment and target in pages:
            assert unquote(url.fragment) in pages[target].ids, (path, destination)

def text(relative):
    return (samples / relative).read_text()

for folder, failed in (("swift/tests/a100003", 0), ("native/tests/b100002", 1)):
    totals = json.loads(text(folder + "/totals.json"))
    assert totals["tests"]["total"] == 17 and totals["tests"]["failed"] == failed
    assert [(g["label"], g["counts"]["total"]) for g in totals["testGroups"]] == [
        ("unit", 12), ("smoke", 3), ("e2e", 2)]
    assert 'type="search"' in text(folder + "/tests.html")
assert 'class="change"' not in text("swift/tests/a100001/index.html")
assert 'class="change"' in text("swift/tests/a100003/index.html")
for path in samples.rglob("totals.json"):
    recorded = path.read_text()
    assert '"branches"' not in recorded and '"conditions"' not in recorded, path
assert "Last run with coverage" in text("native/tests/b100003/index.html")
assert "No earlier run has data" in text("first-run/tests/c100001/index.html")
assert "No test results" in text("native/tests/b100004/tests.html")
for tier in ("high", "medium", "low"):
    assert f'class="percent {tier}"' in text("native/tests/b100007/index.html"), tier
for folder in ("swift/tests/a100003", "native/tests/b100007"):
    totals = json.loads(text(folder + "/totals.json"))
    assert 0 < totals["regions"]["covered"] <= totals["regions"]["total"], folder
    assert "Region coverage" in text(folder + "/index.html"), folder
for family in ("swift", "native"):
    assert "trend-regions-swatch" in text(family + "/tests/index.html"), family
native_totals = json.loads(text("native/tests/b100007/totals.json"))
assert native_totals["regions"] == {"covered": 30, "total": 42}
latest = text("native/tests/b100007/index.html")
assert '<h2>Missed regions</h2><p class="value">12</p>' in latest
assert 'class="trend-regions"' in latest
assert 'data-sort="regionPercent" data-first="ascending">Regions</button>' in latest and 'id="compact"' in latest
assert re.search(r"of \d+ regions · \d+ missed</p>", text("native/tests/b100007/coverage/Native/parser.c.html"))
runs_per_history = 7
for family in ("swift", "native"):
    recorded = [json.loads(p.read_text())["date"] for p in samples.glob(family + "/tests/*/totals.json")]
    assert len({date[11:19] for date in recorded}) == runs_per_history, (family, recorded)
durations = re.findall(r"\d+(?:\.\d+)? m?s\b", text("swift/tests/a100003/tests.html"))
assert len(set(durations)) > 10, durations
for family in ("swift", "native"):
    assert len(list(samples.glob(family + "/tests/*/totals.json"))) == runs_per_history
    assert "<svg" in text(family + "/tests/index.html")
    assert 'http-equiv="refresh"' not in text(family + "/tests/index.html")

class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *arguments):
        pass

server = ThreadingHTTPServer(("127.0.0.1", 0), partial(QuietHandler, directory=str(samples)))
thread = Thread(target=server.serve_forever, daemon=True)
thread.start()
try:
    for path in samples.rglob("*"):
        if path.is_file():
            relative = path.relative_to(samples).as_posix()
            with urlopen(f"http://127.0.0.1:{server.server_port}/{relative}") as response:
                assert response.status == 200
finally:
    server.shutdown()
    server.server_close()
    thread.join()
print(f"Verified {len(pages)} HTML pages, links, anchors, sample states and localhost responses")
