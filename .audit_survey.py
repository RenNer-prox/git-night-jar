import re, json, collections

from pathlib import Path
src = (Path(__file__).resolve().parent / "server.js").read_text(encoding="utf-8")

api_routes = []
for m in re.finditer(r'if \(method === "(GET|POST|PUT|PATCH|DELETE)" && path === "([^"]+)"\)', src):
    api_routes.append((m.group(1), m.group(2)))
for m in re.finditer(r'if \(method === "(GET|POST|PUT|PATCH|DELETE)" && (\w+Match)', src):
    api_routes.append((m.group(1), '<VAR:' + m.group(2) + '>'))

guest_lines = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'(?i)guest', l)]
auth_lines = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'(?i)(password|email|smtp|register|reset|forgot)', l)]
usage_lines = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'(?i)(usage|analytics|monitor|metric|stats)', l)]
audit_lines = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'(?i)(audit|activity|log)', l)]
ping_lines = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'(?i)(ping|latency|response.?time)', l)]

print("== API ROUTES (literal) ==")
for m in re.finditer(r'if \(method === "(GET|POST|PUT|PATCH|DELETE)" && path === "([^"]+)"\)', src):
    print(" ", m.group(1), m.group(2))
print("== API ROUTES (regex var) ==")
for m in re.finditer(r'if \(method === "(GET|POST|PUT|PATCH|DELETE)" && (\w+Match)', src):
    print(" ", m.group(1), '<VAR:' + m.group(2) + '>')
print("== API PATH PREFIXES ==")
prefixes = collections.Counter()
for m in re.finditer(r'path === "(/[^"]*)"', src):
    prefixes[m.group(1)] += 1
for k,v in sorted(prefixes.items()):
    print("  ", k, v)

print("== GUEST LINES ==")
for l in guest_lines: print("  ", l)

print("== AUTH/EMAIL LINES (first 120) ==")
for l in auth_lines[:120]: print("  ", l)

print("== USAGE LINES (first 160) ==")
for l in usage_lines[:160]: print("  ", l)

print("== AUDIT LINES (first 80) ==")
for l in audit_lines[:80]: print("  ", l)

print("== PING LINES (all) ==")
for l in ping_lines: print("  ", l)
