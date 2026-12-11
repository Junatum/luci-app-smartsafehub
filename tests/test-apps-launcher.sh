#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT INT TERM
mkdir -p "$TMP/bin" "$TMP/runtime" "$TMP/lists" "$TMP/www/future-game" "$TMP/www/arcdrop" "$TMP/www/cgi-bin"
export PATH="$TMP/bin:$PATH"
export SMARTSAFEHUB_APPS_RUNTIME_DIR="$TMP/runtime" SMARTSAFEHUB_APPS_LAUNCHER_CACHE="$TMP/launcher.tsv" SMARTSAFEHUB_APPS_WEB_ROOT="$TMP/www" SMARTSAFEHUB_APPS_PACKAGE_LIST_DIR="$TMP/lists"
export SMARTSAFEHUB_APPS_MANAGER_BIN="$ROOT/root/usr/libexec/smartsafehub-apps-manager"
export TEST_LAN_IP=192.168.44.1 TEST_PEER_DEV=br-lan TEST_ROUTE_VIA='' TEST_STATE="$TMP/dns" TEST_RELOAD="$TMP/reloads"
cat > "$TMP/bin/jsonfilter" <<'PY'
#!/usr/bin/python3
import json, re, sys
args=sys.argv[1:]
data=json.load(open(args[args.index('-i')+1])) if '-i' in args else json.load(sys.stdin)
expr=args[args.index('-e')+1][1:]
items=[data]
for part in re.findall(r'\.([\w-]+)|\["([^"]+)"\]|\[(\d+|\*)\]',expr):
    key=next(p for p in part if p)
    new=[]
    for item in items:
        if key=='*' and isinstance(item,list): new.extend(item)
        elif isinstance(item,list) and key.isdigit() and int(key)<len(item): new.append(item[int(key)])
        elif isinstance(item,dict) and key in item: new.append(item[key])
    items=new
for item in items:
    print(str(item).lower() if isinstance(item,bool) else item)
PY
cat > "$TMP/bin/apk" <<'EOF'
#!/bin/sh
[ "$1" = info ] && [ "$2" = -e ] && [ -f "$SMARTSAFEHUB_APPS_PACKAGE_LIST_DIR/$3.list" ]
EOF
cat > "$TMP/bin/ubus" <<'EOF'
#!/bin/sh
printf '{"up":true,"l3_device":"br-lan","ipv4-address":[{"address":"%s"}],"ipv6-prefix-assignment":[{"local-address":{"address":"fd00::1"}}]}\n' "$TEST_LAN_IP"
EOF
cat > "$TMP/bin/ip" <<'EOF'
#!/bin/sh
[ "$2" = route ] && [ "$3" = get ] || exit 1
printf '%s %s dev %s src %s\n' "$4" "$TEST_ROUTE_VIA" "$TEST_PEER_DEV" "$TEST_LAN_IP"
EOF
cat > "$TMP/bin/uci" <<'EOF'
#!/bin/sh
[ "$1" = -q ] && shift
case "$1:$2" in
 get:dhcp.lan) echo dhcp;;
 get:dhcp.lan.interface) echo lan;;
 get:dhcp.lan.interface_name) cat "$TEST_STATE";;
 add_list:dhcp.lan.interface_name=apps.smartsafehub.com) printf ' apps.smartsafehub.com\n' >> "$TEST_STATE";;
 del_list:dhcp.lan.interface_name=apps.smartsafehub.com) printf 'other.home\n' > "$TEST_STATE";;
 commit:dhcp) :;;
 *) exit 1;;
esac
EOF
cat > "$TMP/dnsmasq" <<'EOF'
#!/bin/sh
[ "$1" = reload ] && echo reload >> "$TEST_RELOAD"
EOF
chmod +x "$TMP/bin/"* "$TMP/dnsmasq"
export SMARTSAFEHUB_DNSMASQ_INIT="$TMP/dnsmasq"
printf 'other.home\n' > "$TEST_STATE"
DNS="$ROOT/root/usr/libexec/smartsafehub-apps-dns"
"$DNS" --install --reload
"$DNS" --install --reload
[ "$(wc -l < "$TEST_RELOAD" | tr -d ' ')" = 1 ]
grep -q 'other.home' "$TEST_STATE"
grep -q 'apps.smartsafehub.com' "$TEST_STATE"
"$DNS" --remove --reload
"$DNS" --remove --reload
[ "$(wc -l < "$TEST_RELOAD" | tr -d ' ')" = 2 ]
[ "$(cat "$TEST_STATE")" = other.home ]
cat > "$TMP/runtime/apps-catalog.json" <<'JSON'
{"schema":1,"apps":[
{"id":"future-game","name":"<script>alert(1)</script>","runtime":"router","installer":"apk","web_ui":{"type":"static","path":"/future-game/","package":"future-game"},"packages":[{"name":"future-game"}]},
{"id":"arcdrop","name":"ArcDrop","runtime":"router","installer":"apk","web_ui":{"type":"static","path":"/arcdrop/","package":"smartsafehub-app-arcdrop"},"packages":[{"name":"smartsafehub-app-arcdrop"}]},
{"id":"uninstalled","name":"Absent","runtime":"router","installer":"apk","web_ui":{"type":"static","path":"/uninstalled/","package":"uninstalled"},"packages":[{"name":"uninstalled"}]},
{"id":"cgi-bin","name":"Admin","runtime":"router","installer":"apk","web_ui":{"type":"static","path":"/cgi-bin/","package":"cgi-bin"},"packages":[{"name":"cgi-bin"}]},
{"id":"wake-on-lan","name":"Admin UI","runtime":"router","installer":"apk","web_ui":{"type":"luci","path":"/cgi-bin/luci/admin/services/wol","package":"luci-app-wol"},"packages":[{"name":"luci-app-wol"}]},
{"id":"other-game","name":"Wrong route","runtime":"router","installer":"apk","web_ui":{"type":"static","path":"/future-game/","package":"other-game"},"packages":[{"name":"other-game"}]}]}
JSON
printf 'entry\n' > "$TMP/www/future-game/index.html"
printf 'entry\n' > "$TMP/www/arcdrop/index.html"
printf '/www/future-game/index.html\n' > "$TMP/lists/future-game.list"
printf '/www/arcdrop/index.html\n' > "$TMP/lists/smartsafehub-app-arcdrop.list"
manager="$SMARTSAFEHUB_APPS_MANAGER_BIN"
"$manager" launcher-cache
[ "$(wc -l < "$SMARTSAFEHUB_APPS_LAUNCHER_CACHE" | tr -d ' ')" = 3 ]
"$manager" launcher-list > "$TMP/out"
[ "$(wc -l < "$TMP/out" | tr -d ' ')" = 1 ]
grep -q '^future-game' "$TMP/out"
printf '#!/bin/sh\n' > "$TMP/www/cgi-bin/arcdrop"
chmod +x "$TMP/www/cgi-bin/arcdrop"
"$manager" launcher-list | grep -q '^arcdrop'
rm "$TMP/runtime/apps-catalog.json"
"$manager" launcher-list | grep -q '^future-game'
CGI="$ROOT/root/www/cgi-bin/smartsafehub-app-launcher"
export REQUEST_METHOD=GET HTTP_HOST=apps.smartsafehub.com SERVER_ADDR="$TEST_LAN_IP" REMOTE_ADDR=192.168.44.20
"$CGI" > "$TMP/page"
grep -Fq 'href="http://192.168.44.1/future-game/"' "$TMP/page"
grep -Fq '&lt;script&gt;alert(1)&lt;/script&gt;' "$TMP/page"
! grep -Fq '<script>' "$TMP/page" || exit 1
! grep -Fq '/uninstalled/' "$TMP/page" || exit 1
! grep -Fq '/cgi-bin/luci' "$TMP/page" || exit 1
(TEST_LAN_IP=10.20.30.1 SERVER_ADDR=10.20.30.1 REMOTE_ADDR=10.20.30.20 "$CGI") | grep -Fq 'http://10.20.30.1/future-game/'
(SERVER_ADDR=fd00::1 REMOTE_ADDR=fd00::20 "$CGI") | grep -Fq 'http://192.168.44.1/future-game/'
(HTTP_HOST=192.168.44.1 "$CGI") | grep -Fq 'future-game/'
(TEST_PEER_DEV=eth0 "$CGI") | grep -q '403 Forbidden'
(TEST_ROUTE_VIA='via 192.168.44.254' "$CGI") | grep -q '403 Forbidden'
(SERVER_ADDR=203.0.113.1 "$CGI") | grep -q '403 Forbidden'
(HTTP_HOST=evil.example "$CGI") | grep -q '403 Forbidden'
(REQUEST_METHOD=POST "$CGI") | grep -q '405 Method Not Allowed'
(PATH_INFO=/extra "$CGI") | grep -q '404 Not Found'
(QUERY_STRING=foo "$CGI") | grep -q '404 Not Found'
rm "$TMP/lists/future-game.list"
"$manager" launcher-list > "$TMP/out"
! grep -q '^future-game' "$TMP/out" || exit 1
rm "$TMP/lists/smartsafehub-app-arcdrop.list"
"$CGI" | grep -q '열 수 있는 앱이 없습니다'
# Use the real uhttpd JSON script engine in CI. Test the actual CGI separately
# above, with mocked network/APK state; no root or router is required.
if command -v uhttpd >/dev/null 2>&1; then
 python3 - "$ROOT" "$TMP" <<'PY'
from pathlib import Path
import http.client, os, socket, subprocess, sys, time
root, tmp=map(Path,sys.argv[1:]); www=tmp/'http-www'; (www/'cgi-bin').mkdir(parents=True)
for name, marker in [('smartsafehub-app-launcher','LAUNCHER'),('luci','MANAGEMENT'),('arcdrop','PRIVATE')]:
    path=www/'cgi-bin'/name; path.write_text('#!/bin/sh\nprintf "Content-Type: text/plain\\r\\n\\r\\n'+marker+'\\n"\n'); path.chmod(0o755)
(www/'secret.txt').write_text('PRIVATE')
with socket.socket() as s:
    s.bind(('127.0.0.1',0)); port=s.getsockname()[1]
proc=subprocess.Popen(['uhttpd','-f','-p',f'127.0.0.1:{port}','-h',str(www),'-x','/cgi-bin','-H',str(root/'root/etc/uhttpd/smartsafehub-root.json')],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
def request(host,path):
    c=http.client.HTTPConnection('127.0.0.1',port,timeout=3)
    try:
        c.request('GET',path,headers={'Host':host}); res=c.getresponse(); return res.status,res.read()
    finally: c.close()
try:
    for _ in range(50):
        try: request('apps.smartsafehub.com','/'); break
        except OSError: time.sleep(.05)
    for host in ['apps.smartsafehub.com','APPS.SmartSafeHub.COM:80','apps.smartsafehub.com.']:
        status,body=request(host,'/'); assert status==200 and b'LAUNCHER' in body,(host,status,body)
        for path in ['/cgi-bin/luci/','/cgi-bin/arcdrop','/ubus','/secret.txt','/%63gi-bin/luci/','/cgi-bin/smartsafehub-app-launcher/../luci/','/?x=1']:
            status,body=request(host,path); assert status==403 and b'PRIVATE' not in body and b'MANAGEMENT' not in body,(host,path,status,body)
    status,body=request('192.168.1.1','/'); assert status==200 and b'MANAGEMENT' in body,(status,body)
    status,body=request('192.168.1.1','/cgi-bin/smartsafehub-app-launcher'); assert status==200 and b'LAUNCHER' in body
finally:
    proc.terminate(); proc.wait(timeout=5)
PY
else
 [ "${SMARTSAFEHUB_REQUIRE_UHTTPD:-0}" != 1 ] || exit 1
fi
printf 'PASS: Apps launcher DNS lifecycle, offline list, HTML safety, LAN isolation and routing\n'
