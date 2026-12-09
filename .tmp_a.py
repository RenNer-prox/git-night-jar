import re
src = open('/run/media/sol/yes1/git-night-jar/server.js').read()
paths = sorted(set(re.findall(r'path === "(/[^"]*)"', src)))
print("ROUTES (path ===):")
for p in paths:
    print(p)
starts = sorted(set(re.findall(r'path\.startsWith\("([^"]*)"\)', src)))
print("STARTSWITH:", starts)
apis = sorted(set(re.findall(r'"(/api/[a-zA-Z0-9_/${}.:-]*)"', src)))
print("API LITERALS:", apis)
guests = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'guest', l, re.I)]
print("GUEST LINES:", guests)
pw = [i+1 for i,l in enumerate(src.splitlines()) if re.search(r'password|Password|PASSWORD|email|Email|SMTP|reset|forgot|register|signup', l, re.I)]
print("PW/EMAIL LINES:", pw)
