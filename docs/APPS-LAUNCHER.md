# SmartSafeHub Apps Launcher (Phase 0)

## 구조 및 범위

- 기존 `uhttpd.main.json_script`에서 `HTTP_HOST`가 `apps.smartsafehub.com`인 정확한 `/` 요청만 read-only CGI로 내부 rewrite합니다. 대소문자, 끝의 점, 포트 표기를 처리합니다. 동일 호스트의 다른 URL은 403입니다. IP의 `/` 및 관리 화면은 그대로 유지합니다.
- OpenWrt의 `dhcp.lan.interface_name`에 고정 도메인만 추가합니다. dnsmasq의 `interface-name`은 LAN 장치의 현재 주소를 사용하므로 IP 변경 시 별도의 고정 IP 갱신 스크립트가 필요하지 않습니다. 표준 DHCP LAN 구성 기준이며 DHCP 서버를 비활성화하거나 다른 DNS를 사용하는 경우 IP 경로로 접속합니다. 기존 DNS/방화벽/HTTPS 보안 설정을 변경하지 않습니다.
- 기존 검증된 Hub 카탈로그의 정적 웹 UI 승인 정보에서 앱 ID, APK 이름, 표시 이름만 추출하여 `/etc/smartsafehub/apps-launcher.tsv`에 보관합니다. 설치 승인, 패키지 해시 검증, 설치·삭제 정책에는 사용하지 않습니다. 앱 목록 갱신에서만 업데이트하며 내용이 같으면 다시 기록하지 않습니다. CGI는 네트워크 요청 없이 APK 설치 여부와 웹 파일 소유권을 확인합니다. ArcDrop은 별도 CGI가 있는지도 확인합니다.
- 앱 링크는 기존 IP 기반 URL입니다. HTTP와 HTTPS는 브라우저에서 별개 origin이고 LAN IP 변경도 별개 origin이므로 저장 데이터의 자동 이전을 보장하지 않습니다. 현재는 HTTP Launcher에서 기존 HTTP 앱 경로를 유지합니다. 향후 신뢰된 HTTPS와 PWA를 적용할 때 앱 데이터 이전 정책을 검토합니다.
- Launcher는 읽기 전용이며 직접 연결된 LAN의 요청만 허용합니다. 관리자 UI 앱, RPC, 설치/제거 API를 노출하지 않습니다. 사용자 지정 방화벽에서 WAN/guest와 LAN을 개방하지 마세요. 기존 앱 자체 인증 및 보안 정책은 유지합니다. 앱 로고는 외부 네트워크 요청을 방지하기 위해 우선 글자 아이콘으로 표시합니다.
- 외부 DNS 레코드 또는 Hub의 공개 안내 페이지는 이 변경에 포함하지 않습니다. 제품 도메인의 HSTS `includeSubDomains`, 브라우저 HTTPS-Only 및 공유기의 `redirect_https=1`은 HTTP 접속을 막을 수 있습니다. 기존 보안 설정을 자동으로 해제하지 않습니다.

## 테스트 및 배포

프런트엔드는 기존 규칙에 따라 로컬 Node.js 24 환경에서 `npm ci`, `npm run build`, `npm run build:demo`를 실행하고 변경된 빌드 결과물을 저장소 정책에 맞게 반영합니다. 이 소스 패치는 빌드 결과물을 포함하지 않습니다.

```sh
sh tests/test-apps-launcher.sh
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

Launcher와 IP 대체 경로는 200, 앱 호스트의 LuCI 및 ubus는 403이어야 합니다. 브라우저에서 도메인 접속 및 QR 코드 스캔, 기존 IP 경로 앱 데이터 유지, 앱 제거 후 목록 반영, LAN IP 변경 후 재접속을 확인합니다. SafeShield를 활성화한 상태에서 도메인 해석과 기존 차단 기능이 정상인지 확인합니다. WAN 및 게스트 Wi-Fi에서는 접근 불가해야 합니다. 외부 DNS/DoH, HSTS, HTTPS 강제 전환으로 도메인 접속이 불가능하면 현재 보안 설정을 변경하지 말고 IP 대체 경로를 검증합니다.
