#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
set -eu
ROOT_DIR="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
CGI="$ROOT_DIR/root/www/cgi-bin/smartsafehub-install-status"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
[ -x "$CGI" ] || fail 'CGI must be executable'
mkdir -p "$TMP/bin"
cat > "$TMP/bin/ubus" <<'STUB'
#!/bin/sh
[ "$*" = '-t 2 call network.interface.lan status' ] || exit 1
printf '%s\n' "$LAN_JSON"
STUB
cat > "$TMP/bin/ip" <<'STUB'
#!/bin/sh
[ "$*" = "-4 route get $REMOTE_ADDR" ] || exit 1
printf '%s\n' "$ROUTE"
STUB
cat > "$TMP/bin/jsonfilter" <<'STUB'
#!/bin/sh
if [ "$1" = -i ]; then file="$2"; shift 2; else file=-; fi
[ "$1" = -e ] || exit 1
case "$2" in
 '@.up') expr='.up';;
 '@.l3_device') expr='.l3_device';;
 '@["ipv4-address"][*].address') expr='.["ipv4-address"][].address';;
 '@.schema') expr='.schema';;
 '@.device_code') expr='.device_code';;
 '@.build_id') expr='.build_id';;
 *) exit 1;;
esac
if [ "$file" = - ]; then jq -er "$expr"; else jq -er "$expr" "$file"; fi
STUB
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"
export SMARTSAFEHUB_INSTALL_ROM_FILE="$TMP/rom.json" SMARTSAFEHUB_INSTALL_BOARD_FILE="$TMP/board"
export REQUEST_METHOD=GET SERVER_ADDR=192.168.1.1 REMOTE_ADDR=192.168.1.2 HTTP_HOST=192.168.1.1 QUERY_STRING= PATH_INFO=
export LAN_JSON='{"up":true,"l3_device":"br-lan","ipv4-address":[{"address":"192.168.1.1","mask":24}]}'
export ROUTE='192.168.1.2 dev br-lan src 192.168.1.1 uid 0'
write_metadata() { printf '%s\n' "$1" > "$SMARTSAFEHUB_INSTALL_ROM_FILE"; }
expect() {
 "$CGI" > "$TMP/out"
 tr -d '\r' < "$TMP/out" > "$TMP/response"
 grep -Fxq "Status: $1" "$TMP/response" || fail "expected $1: $(cat "$TMP/response")"
 grep -Fxq 'Cache-Control: no-store, max-age=0' "$TMP/response" || fail 'missing cache policy'
 if grep -qi '^Access-Control-Allow-' "$TMP/response"; then fail 'CORS enabled'; fi
 tail -n 1 "$TMP/response" | jq -e "$2" >/dev/null || fail "unexpected response: $(cat "$TMP/response")"
}
export SMARTSAFEHUB_INSTALL_MOUNTS="$TMP/mounts" SMARTSAFEHUB_INSTALL_INIT_MOUNTS="$TMP/init-mounts" SMARTSAFEHUB_INSTALL_SYS="$TMP/sys"
mkdir -p "$TMP/sys/ubi/ubi0" "$TMP/sys/ubi/ubi0_2" "$TMP/sys/mtd/mtd7"
for entry in ubi/ubi0/mtd_num:7 ubi/ubi0/eraseblock_size:126976 ubi/ubi0/ro_mode:0 ubi/ubi0_2/name:rootfs_data ubi/ubi0_2/type:dynamic ubi/ubi0_2/corrupted:0 ubi/ubi0_2/upd_marker:0 mtd/mtd7/name:ubi mtd/mtd7/size:115343360 mtd/mtd7/erasesize:131072; do
 printf '%s\n' "${entry#*:}" > "$TMP/sys/${entry%:*}"
done
cat > "$TMP/mounts" <<'MOUNTS'
/dev/root /rom squashfs ro 0 0
/dev/ubi0_2 /overlay ubifs rw 0 0
overlayfs:/overlay / overlay rw,lowerdir=/,upperdir=/overlay/upper,workdir=/overlay/work 0 0
MOUNTS
cp "$TMP/mounts" "$TMP/init-mounts"
valid='{"schema":1,"device_code":"iptime-ax3000sm","build_id":"20260913T070000Z-abcdef123456","secret":"never-return"}'
write_metadata "$valid"
printf '%s\n' iptime,ax3000sm > "$SMARTSAFEHUB_INSTALL_BOARD_FILE"
expect '200 OK' '. == {schema:2,device_code:"iptime-ax3000sm",build_id:"20260913T070000Z-abcdef123456"}'
(export QUERY_STRING=schema=3; expect '200 OK' '.schema==3 and .storage=="persistent"')
(export QUERY_STRING=schema=5; expect '400 Bad Request' '.error=="schema"')
(export QUERY_STRING=schema=4; expect '200 OK' '.schema==4 and .storage=="persistent"')
(export QUERY_STRING=schema=2; expect '200 OK' '.schema==2')
(export HTTP_X_SMARTSAFEHUB_INSTALL_SCHEMA=4; expect '200 OK' '.schema==2')
for query in 'schema=99' 'schema=' 'schema=04' 'schema=%34' 'schema=4&schema=4' 'schema=4&x=1' 'schema=4;' 'schema=4+'; do
 (export QUERY_STRING="$query"; expect '400 Bad Request' '.error=="schema"')
done
python3 "$ROOT_DIR/tools/check_cgi_http.py" install-persistent "$CGI"

cp "$TMP/mounts" "$TMP/good"
# Known missing data volume is distinguished from arbitrary RAM or corruption.
mv "$TMP/sys/ubi/ubi0_2" "$TMP/data-volume"
for entry in 0:kernel 1:rootfs 3:kernel2 4:rootfs2; do
 vol="$TMP/sys/ubi/ubi0_${entry%:*}";mkdir "$vol"
 printf '%s\n' "${entry#*:}" > "$vol/name"
 printf 'dynamic\n' > "$vol/type";printf '0\n' > "$vol/corrupted";printf '0\n' > "$vol/upd_marker"
done
printf '704\n' > "$TMP/sys/ubi/ubi0/avail_eraseblocks"
cat > "$TMP/mounts" <<'MOUNTS'
/dev/root /rom squashfs ro 0 0
tmpfs /tmp/root tmpfs rw 0 0
overlayfs:/tmp/root / overlay rw,lowerdir=/,upperdir=/tmp/root/upper,workdir=/tmp/root/work 0 0
MOUNTS
cp "$TMP/mounts" "$TMP/init-mounts"
(export QUERY_STRING=schema=4; expect '200 OK' '.storage=="factory_pending"')
python3 "$ROOT_DIR/tools/check_cgi_http.py" install-pending "$CGI"
(export QUERY_STRING=schema=3; expect '200 OK' '.storage=="volatile"')
expect '503 Service Unavailable' '.error=="unavailable"'
for setting in ubi0_4/name:rootfs_data ubi0_4/corrupted:1 ubi0_4/upd_marker:1 ubi0_4/type:static ubi0/avail_eraseblocks:1 ubi0/ro_mode:1; do
 f="$TMP/sys/ubi/${setting%:*}";old="$(cat "$f")";printf '%s\n' "${setting#*:}" > "$f"
 (export QUERY_STRING=schema=4; expect '200 OK' '.storage!="factory_pending"')
 printf '%s\n' "$old" > "$f"
done
mkdir "$TMP/sys/ubi/ubi0_5"
(export QUERY_STRING=schema=4; expect '200 OK' '.storage!="factory_pending"')
rmdir "$TMP/sys/ubi/ubi0_5"
cp "$TMP/good" "$TMP/init-mounts"
(export QUERY_STRING=schema=4; expect '200 OK' '.storage!="factory_pending"')
mv "$TMP/data-volume" "$TMP/sys/ubi/ubi0_2"
cp "$TMP/good" "$TMP/mounts"
printf '%s\n' 'tmpfs /tmp/root tmpfs rw 0 0' > "$TMP/mounts"
(export QUERY_STRING=schema=3; expect '200 OK' '.storage=="volatile"')
expect '503 Service Unavailable' '.error=="unavailable"'
cp "$TMP/good" "$TMP/mounts"
sed 's@workdir=/overlay/work@workdir=/tmp/work@' "$TMP/good" > "$TMP/init-mounts"
(export QUERY_STRING=schema=3; expect '200 OK' '.storage=="invalid"')
cp "$TMP/good" "$TMP/init-mounts"
printf '1\n' > "$TMP/sys/ubi/ubi0_2/corrupted"
(export QUERY_STRING=schema=3; expect '200 OK' '.storage=="invalid"')
printf '0\n' > "$TMP/sys/ubi/ubi0_2/corrupted"
sed 's@/dev/ubi0_2@/dev/ubi0_4@' "$TMP/good" > "$TMP/mounts"
(export QUERY_STRING=schema=3; expect '200 OK' '.storage=="invalid"')
cp "$TMP/good" "$TMP/mounts"
(export SMARTSAFEHUB_INSTALL_MOUNTS="$TMP/nonexistent" QUERY_STRING=schema=3; expect '200 OK' '.storage=="unknown"')
write_metadata '{"schema":1,"device_code":"iptime-ax3000se","build_id":"build-2"}'
printf '%s\n' iptime,ax3000se > "$SMARTSAFEHUB_INSTALL_BOARD_FILE"
expect '200 OK' '. == {schema:2,device_code:"iptime-ax3000se",build_id:"build-2"}'
(export QUERY_STRING=schema=3; expect '200 OK' '.schema==3 and .storage=="unknown"')
printf '%s\n' iptime,ax3000sm > "$SMARTSAFEHUB_INSTALL_BOARD_FILE"
expect '503 Service Unavailable' '.error=="unavailable"'
write_metadata "$valid"
for method in POST HEAD DELETE ''; do (export REQUEST_METHOD="$method"; expect '405 Method Not Allowed' '.error=="method"'); done
(export QUERY_STRING='x=1'; expect '400 Bad Request' '.error=="query"')
for peer in 192.168.2.2 10.0.0.2 192.168.1.1 192.168.1.255 192.168.1.02 192.168.1.0 192.168.1.999 '::1' '192.168.1.2;foo' ''; do (export REMOTE_ADDR="$peer"; expect '403 Forbidden' '.error=="forbidden"'); done
(export HTTP_HOST=example.com; expect '403 Forbidden' '.error=="forbidden"')
(export PATH_INFO=/extra; expect '404 Not Found' '.error=="path"')
(export SERVER_ADDR=10.0.0.1; expect '403 Forbidden' '.error=="forbidden"')
(export HTTP_X_FORWARDED_FOR=192.168.1.2 REMOTE_ADDR=10.0.0.2; expect '403 Forbidden' '.error=="forbidden"')
for route in '192.168.1.2 dev eth0 src 192.168.1.1' '192.168.1.2 via 192.168.1.254 dev br-lan src 192.168.1.1' '192.168.1.2 dev br-lan src 10.0.0.1' 'local 192.168.1.2 dev br-lan src 192.168.1.1' '192.168.1.2 dev br-lan' ''; do (export ROUTE="$route"; expect '403 Forbidden' '.error=="forbidden"'); done
for lan in '{"up":false}' '{"up":true,"l3_device":"br-lan","ipv4-address":[{"address":"10.0.0.1"}]}' '{}'; do (export LAN_JSON="$lan"; expect '403 Forbidden' '.error=="forbidden"'); done
for metadata in '{}' '{"schema":2,"device_code":"iptime-ax3000sm","build_id":"valid"}' '{"schema":1,"device_code":"iptime-ax3000sm","build_id":"../invalid"}' '{"schema":1,"device_code":"iptime-ax3000sm","build_id":"a\"b"}' 'not-json'; do write_metadata "$metadata"; expect '503 Service Unavailable' '.error=="unavailable"'; done
write_metadata "$valid"
printf '%s\n' iptime,a3004t > "$SMARTSAFEHUB_INSTALL_BOARD_FILE"
expect '503 Service Unavailable' '.error=="unavailable"'
printf '%s\n' iptime,ax3000sm > "$SMARTSAFEHUB_INSTALL_BOARD_FILE"
printf "%17000s" x > "$SMARTSAFEHUB_INSTALL_ROM_FILE"
expect '503 Service Unavailable' '.error=="unavailable"'
rm "$SMARTSAFEHUB_INSTALL_ROM_FILE"
expect '503 Service Unavailable' '.error=="unavailable"'
printf 'PASS: installation status validates ROM identity, methods and direct LAN routing\n'
