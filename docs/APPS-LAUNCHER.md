# SmartSafeHub Apps Launcher (Phase 0)

## 구조 및 범위

- 기존 `uhttpd.main.json_script`에서 `HTTP_HOST`가 `apps.smartsafehub.com`인 정확한 `/` 요청만 read-only CGI로 내부 rewrite합니다. 대소문자, 끝의 점, 포트 표기를 처리합니다. 동일 호스트에서는 Launcher CGI 및 정확히 허용된 CSS, JavaScript, QR, 설치 앱 아이콘 경로만 접근할 수 있고, 다른 URL은 403입니다. IP의 `/` 및 관리 화면은 그대로 유지합니다.
- OpenWrt의 `dhcp.lan.interface_name`에 고정 도메인만 추가합니다. dnsmasq의 `interface-name`은 LAN 장치의 현재 주소를 사용하므로 IP 변경 시 별도의 고정 IP 갱신 스크립트가 필요하지 않습니다. 표준 DHCP LAN 구성 기준이며 DHCP 서버를 비활성화하거나 다른 DNS를 사용하는 경우 IP 경로로 접속합니다. 기존 DNS/방화벽/HTTPS 보안 설정을 변경하지 않습니다.
- 기존 검증된 Hub 카탈로그의 정적 웹 UI 승인 정보에서 앱 ID, APK 이름, 표시 이름, 카테고리, 요약 및 승인된 PNG 아이콘 키를 추출하여 `/etc/smartsafehub/apps-launcher.tsv`에 보관합니다. 설치 승인, 패키지 해시 검증, 설치·삭제 정책에는 사용하지 않습니다. 앱 목록 갱신에서만 업데이트하며 내용이 같으면 다시 기록하지 않습니다. CGI는 네트워크 요청 없이 APK 설치 여부와 웹 파일 소유권을 확인합니다. ArcDrop은 별도 CGI가 있는지도 확인합니다.
- 앱 링크는 기존 IP 기반 URL입니다. HTTP와 HTTPS는 브라우저에서 별개 origin이고 LAN IP 변경도 별개 origin이므로 저장 데이터의 자동 이전을 보장하지 않습니다. 현재는 HTTP Launcher에서 기존 HTTP 앱 경로를 유지합니다. 향후 신뢰된 HTTPS와 PWA를 적용할 때 앱 데이터 이전 정책을 검토합니다.
- Launcher는 읽기 전용이며 직접 연결된 LAN의 요청만 허용합니다. 관리자 UI 앱, RPC, 설치/제거 API를 노출하지 않습니다. 사용자 지정 방화벽에서 WAN/guest와 LAN을 개방하지 마세요. 기존 앱 자체 인증 및 보안 정책은 유지합니다. 앱 로고는 아래 로컬 캐시에서 제공하며, 캐시가 없으면 앱 또는 카테고리별 그래픽으로 표시합니다.
- 외부 DNS 레코드 또는 Hub의 공개 안내 페이지는 이 변경에 포함하지 않습니다. 제품 도메인의 HSTS `includeSubDomains`, 브라우저 HTTPS-Only 및 공유기의 `redirect_https=1`은 HTTP 접속을 막을 수 있습니다. 기존 보안 설정을 자동으로 해제하지 않습니다.

## App Space (r15): P0/P1

- 1280px 최대 콘텐츠 폭, 반응형 앱 카드(모바일 2열), 앱별 색상과 실행 버튼을 제공합니다. 한국어·영어·일본어 및 시스템 테마/수동 테마 전환을 지원합니다. 앱별 번역은 현재 제공되는 공식 앱의 로컬 문구를 사용하며 새 앱은 카탈로그의 원문을 표시합니다. 기존 3열 TSV 캐시는 그대로 읽을 수 있고 다음 카탈로그 갱신 시 새 형식으로 전환합니다.
- 카테고리, 검색, 정렬, 즐겨찾기, 최근 실행을 브라우저에서 처리합니다. 최근 실행은 최대 20개로 제한하고 현재 설치 목록에 없는 앱 기록은 제거합니다. 설정은 해당 브라우저의 localStorage에만 보관하고 Hub로 보내지 않습니다. 저장이 제한된 브라우저에서도 앱 링크는 정상 작동합니다. 실행 기록은 링크를 누른 기록이며 실제 앱 로드 성공을 의미하지 않습니다. IP 대체 경로와 도메인의 저장 공간은 서로 독립적입니다.
- QR 코드는 `http://apps.smartsafehub.com/`을 담은 로컬 SVG입니다. HTTP 환경에서는 클립보드 복사 실패 시 주소를 선택해 직접 복사할 수 있습니다. HTTPS/PWA 전환은 별도 작업이며 QR 주소도 그때 갱신해야 합니다.
- 승인된 카탈로그에 등록된 `https://www.smartsafehub.com/media/app-icons/<32자리 소문자 hex>.png`만 기존 카탈로그 백그라운드 갱신 및 앱 설치 작업에서 다운로드합니다. 최초 r15 배포 후 Apps 메뉴의 앱 목록 새로고침을 한 번 수행하면 아이콘 캐시를 채울 수 있습니다. 네트워크가 없거나 미등록/손상된 아이콘은 로컬 그래픽으로 표시합니다. 브라우저에서 외부 아이콘 요청을 하지 않습니다.
- `/etc/smartsafehub/apps-launcher-icons/`에 PNG만 원자적으로 저장합니다. 개당 최대 2MiB, 전체 최대 4MiB, 다운로드 전에 18MiB 이상 여유 공간이 있어야 하며, 최대 4회/갱신 및 최대 1회/앱 작업(각 3초)으로 제한합니다. 재시작/펌웨어 업데이트 후에도 캐시를 보존하고 앱 제거 또는 카탈로그 변경 시 불필요한 아이콘을 정리합니다. PNG 시그니처 및 IHDR 크기(256~512px)도 확인합니다. 다운로드는 Hub 승인 PNG의 서버 측 정규화를 전제로 하며, 공유기가 이미지 변환을 수행하지 않습니다.
- Launcher 페이지, JS/CSS, QR 및 아이콘은 동일한 CGI의 LAN/Host/Method 검증을 거칩니다. 새로 허용한 URL은 `/cgi-bin/smartsafehub-app-launcher/style.css`, `/launcher.mjs`, `/qr.svg`, `/icon/<설치 앱 ID>` (동일 CGI 접두사)뿐입니다. 루트 IP의 관리 화면, 기존 앱의 IP 주소, SafeShield DNS, r14 복구 정책은 변경하지 않습니다. 새 데몬, npm 패키지, 공유기 런타임 라이브러리 추가가 없습니다.

## 테스트 및 배포

프런트엔드는 기존 규칙에 따라 로컬 Node.js 24 환경에서 `npm ci`, `npm run build`, `npm run build:demo`를 실행하고 변경된 빌드 결과물을 저장소 정책에 맞게 반영합니다. 이 소스 패치는 빌드 결과물을 포함하지 않습니다.

```sh
sh tests/test-apps-launcher.sh
(trap '' PIPE; sh tests/test-apps-launcher.sh)
node --test tests/runtime/apps-launcher.test.mjs
sh tests/test-root-url-rewrite.sh
sh tests/test-apps-launch.sh
sh tests/test-apps-contract.sh
sh tests/test-package-contract.sh
sh tests/test-openwrt-commands.sh
```

CI의 stock uhttpd가 설치된 환경에서는 실제 HTTP 호스트 라우팅도 검증합니다. SafeShield가 사용하는 사용자 지정 dnsmasq와 실제 LAN/WAN 네트워크 동작은 장치에서 별도로 검증해야 합니다.

## AX3000SM Beta 실기기 검증

공유기 SSH에서 다음을 확인합니다. `nslookup`의 서버는 공유기 자체입니다.

```sh
uci -q get dhcp.lan.interface_name
uci -q get uhttpd.main.json_script
uci -q get uhttpd.main.redirect_https
nslookup apps.smartsafehub.com 127.0.0.1
/usr/libexec/smartsafehub-apps-manager launcher-list
```

LAN 클라이언트에서 `LAN_IP`를 공유기의 실제 LAN 주소로 바꿔 테스트합니다.

```sh
LAN_IP=192.168.1.1
curl -i --resolve "apps.smartsafehub.com:80:$LAN_IP" http://apps.smartsafehub.com/
curl -i --resolve "apps.smartsafehub.com:80:$LAN_IP" http://apps.smartsafehub.com/cgi-bin/luci/
curl -i --resolve "apps.smartsafehub.com:80:$LAN_IP" http://apps.smartsafehub.com/ubus
curl -i "http://$LAN_IP/cgi-bin/smartsafehub-app-launcher"
```

Launcher와 IP 대체 경로 및 허용된 CSS/JS/QR은 200, 앱 호스트의 LuCI 및 ubus는 403이어야 합니다. 미설치 앱 아이콘은 404여야 합니다. 브라우저에서 도메인 접속 및 QR 코드 스캔, 기존 IP 경로 앱 데이터 유지, 앱 제거 후 목록 반영, LAN IP 변경 후 재접속을 확인합니다. SafeShield를 활성화한 상태에서 도메인 해석과 기존 차단 기능이 정상인지 확인합니다. WAN 및 게스트 Wi-Fi에서는 접근 불가해야 합니다. 외부 DNS/DoH, HSTS, HTTPS 강제 전환으로 도메인 접속이 불가능하면 현재 보안 설정을 변경하지 말고 IP 대체 경로를 검증합니다.

## DNS 보강 및 브라우저 접속 진단 (r14)

패키지 실행 환경에서는 UCI 설정 여부와 별개로 공유기 DNS(`127.0.0.1`)가 현재 LAN IPv4 주소를 응답하는지 확인합니다. 설정이 새로 추가됐거나 응답이 없거나 오래된 주소인 경우 실행 중인 dnsmasq를 한 번만 재시작하고 최대 세 번 확인합니다. 정상 상태라면 재시작하거나 UCI를 다시 저장하지 않습니다. LAN이 준비되지 않았거나 dnsmasq가 중지된 상태면 설정만 저장합니다. 실패 원인은 `logread`에 남기며 패키지 설치 자체를 중단하지 않습니다. 첫 부팅 UCI defaults는 기존대로 설정만 저장합니다.

공유기 SSH에서 읽기 전용 확인 및 필요시 수동 복구:

```sh
/usr/libexec/smartsafehub-apps-dns --check
/usr/libexec/smartsafehub-apps-dns --install --reload
logread -e smartsafehub-apps-dns
```

공유기의 DNS 확인 성공은 브라우저의 접속 성공을 보장하지 않습니다. 같은 LAN에 연결된 **PC**에서 아래 명령을 실행하세요. 공유기 자체에서 HTTP 요청하면 LAN 클라이언트 제한에 걸릴 수 있습니다.

```sh
nslookup apps.smartsafehub.com 192.168.1.1
nslookup apps.smartsafehub.com
curl --noproxy '*' -4 -i --max-time 8 --resolve apps.smartsafehub.com:80:192.168.1.1 http://apps.smartsafehub.com/
curl --noproxy '*' -4 -i --max-time 8 http://192.168.1.1/cgi-bin/smartsafehub-app-launcher
curl --noproxy '*' -4 -i --max-time 8 http://apps.smartsafehub.com/
```

- 강제 주소 지정 요청은 200이고 일반 도메인 요청만 실패하면 클라이언트 DNS, 캐시, VPN/프록시 또는 보안 DNS 설정을 확인합니다.
- 두 HTTP 경로 중 CGI만 성공하면 uHTTPd의 실제 JSON handler 로딩 및 호스트 라우팅을 확인합니다 (`ps w | grep '[u]httpd'`, `logread -e uhttpd`).
- CGI도 실패하면 반환된 HTTP 상태와 본문을 확인합니다 (403 LAN 제한, 404 파일/경로, 503 LAN 상태). 보안 검사를 제거하지 않습니다.
- curl HTTP는 성공하지만 브라우저만 실패하면 브라우저 주소창의 실제 scheme과 오류 코드를 확인합니다. 상위 도메인의 HSTS 또는 HTTPS-Only로 HTTPS가 강제되면 신뢰된 인증서 연동 전까지 IP 대체 경로를 이용합니다. 브라우저 보안 설정을 자동으로 변경하지 않습니다.
- A/AAAA를 모두 받는 환경에서는 IPv4/IPv6 경로를 각각 테스트합니다. DNS 재시작만으로는 클라이언트의 음성 DNS 캐시가 즉시 제거되지 않을 수 있습니다.

### r15 아이콘 진단

```sh
/usr/libexec/smartsafehub-apps-manager launcher-details
ls -lh /etc/smartsafehub/apps-launcher-icons/
```

Apps에서 앱 목록을 갱신한 뒤 확인합니다. 아이콘 키가 `-`이면 Hub 카탈로그에 유효한 PNG URL이 없는 것이므로 Hub의 해당 앱 아이콘 등록 상태를 확인합니다. 키는 있으나 파일이 없다면 네트워크/저장공간 제한을 확인합니다. 강제 동기화가 필요하면 `/usr/libexec/smartsafehub-apps-manager launcher-icons`를 실행할 수 있습니다.
