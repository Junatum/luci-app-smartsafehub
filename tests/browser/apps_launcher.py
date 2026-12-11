#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Offline Chromium layout regression. Requires Python Playwright and Chromium.
Run: python tests/browser/apps_launcher.py [--chromium /path/to/chromium]
"""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / 'root/usr/lib/smartsafehub/launcher'
CGI = ROOT / 'root/www/cgi-bin/smartsafehub-app-launcher'


def fixture():
    # Actual CGI with a fake LAN and fixed app metadata; no network or installs.
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        scripts = {
            'ubus': "echo '{}'",
            'ip': 'echo "$4 dev br-lan src 192.168.1.1"',
            'jsonfilter': '''cat >/dev/null
case "$2" in
  '@.up') echo true;;
  '@.l3_device') echo br-lan;;
  '@["ipv4-address"][0].address'|'@["ipv4-address"][*].address') echo 192.168.1.1;;
esac''',
            'manager': '''[ "$1" = launcher-store ] || exit 1
cat "$ROWS"''',
        }
        for name, source in scripts.items():
            path = tmp / name
            path.write_text('#!/bin/sh\n' + source + '\n')
            path.chmod(0o700)
        rows = [
            ('arcdrop', 'ArcDrop', 'utilities',
             '같은 네트워크의 기기끼리 파일을 직접 전송합니다.', 'installed', 'static'),
            ('retro-arcade', '레트로 아케이드', 'entertainment',
             '클래식 게임을 브라우저에서 즐기세요.', 'installed', 'static'),
            ('jarbis', '자비스 - 당신의 AI 집사', 'smart_home',
             '스마트 기기를 연결하고 제어합니다.', 'installed', 'admin'),
            ('network-usage-monitor', '네트워크 사용량 모니터', 'network',
             '연결된 기기의 사용량을 확인하세요.', 'uninstalled', 'admin'),
            ('image-studio', 'Image Studio', 'utilities',
             '브라우저에서 이미지를 편집하세요.', 'uninstalled', 'static'),
            ('security-test', 'Security test', 'security', 'Security tools', 'unavailable', 'static'),
            ('other-test', 'Other test', 'other', 'Other tools', 'uninstalled', 'static'),
        ]
        rows_path = tmp / 'rows'
        rows_path.write_text(''.join('\t'.join((a, b, c, d, '-', e, f)) + '\n' for a, b, c, d, e, f in rows))
        env = dict(os.environ, PATH=f'{tmp}:{os.environ["PATH"]}', ROWS=str(rows_path),
                   SMARTSAFEHUB_APPS_MANAGER_BIN=str(tmp / 'manager'),
                   SMARTSAFEHUB_LAUNCHER_JOBS_BIN=str(tmp / 'disabled'),
                   SMARTSAFEHUB_LAUNCHER_ASSETS=str(ASSETS), REQUEST_METHOD='GET', PATH_INFO='',
                   QUERY_STRING='', HTTP_HOST='apps.smartsafehub.com', SERVER_ADDR='192.168.1.1',
                   REMOTE_ADDR='192.168.1.2', HTTPS='')
        data = subprocess.check_output(['sh', str(CGI)], env=env)
    headers, payload = data.split(b'\r\n\r\n', 1)
    assert b'Content-Type: text/html' in headers
    html = payload.decode()
    # Inline exact assets for offline layout testing only, not production CSP testing.
    html = html.replace('<link rel="stylesheet" href="/cgi-bin/smartsafehub-app-launcher/style.css">',
                        '<style>' + (ASSETS / 'style.css').read_text() + '</style>')
    html = html.replace('<script type="module" src="/cgi-bin/smartsafehub-app-launcher/launcher.mjs"></script>',
                        '<script type="module">' + (ASSETS / 'launcher.mjs').read_text() + '</script>')
    return html


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--chromium')
    parser.add_argument('--screenshot', type=Path)
    args = parser.parse_args()
    html = fixture()
    count = 0
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=args.chromium, args=['--no-sandbox'])
        for width in (320, 360, 375, 393, 430, 480, 768, 1440):
            for lang in ('ko', 'en', 'ja'):
                for theme in ('light', 'dark'):
                    page = browser.new_page(viewport={'width': width, 'height': 700 if width <= 480 else 900},
                                            is_mobile=width <= 480, has_touch=width <= 480,
                                            color_scheme=theme, locale=lang)
                    page.set_content(html)
                    page.wait_for_selector('.favorite:not([hidden])')
                    page.select_option('#language', lang)
                    page.evaluate('document.documentElement.dataset.theme = ' + repr(theme))
                    assert page.evaluate('document.documentElement.scrollWidth <= innerWidth'), (width, lang, theme)
                    assert page.locator('.app-card:visible').count() == 7
                    assert page.locator('#language-flag').text_content() == {
                        'ko': '🇰🇷', 'en': '🇺🇸', 'ja': '🇯🇵'}[lang]
                    assert page.locator('#share').get_attribute('aria-label') == {
                        'ko': '공유', 'en': 'Share', 'ja': '共有'}[lang]
                    assert page.locator('#language-flag').is_visible()
                    assert page.locator('#language').evaluate(
                        "el => getComputedStyle(el).opacity === '0' && getComputedStyle(el).fontSize === '16px'")
                    for selector in ('.language-control', '#language'):
                        bounds = page.locator(selector).bounding_box()
                        assert bounds['width'] >= 44 and bounds['height'] >= 44
                    assert page.locator('#language').evaluate(
                        'el => { const r = el.getBoundingClientRect(); '
                        'return document.elementFromPoint(r.x + r.width / 2, r.y + r.height / 2) === el; }')
                    if width <= 480:
                        brand = page.locator('.brand').bounding_box()
                        actions = page.locator('.header-actions').bounding_box()
                        assert brand['x'] + brand['width'] <= actions['x'] + 1, (width, lang, theme)
                        assert abs(brand['y'] + brand['height'] / 2 - actions['y'] - actions['height'] / 2) < 2
                        assert page.locator('.brand-text').evaluate('el => el.scrollWidth <= el.clientWidth + 1')
                        assert page.locator('#language-flag').is_visible()
                        assert not page.locator('.share-label').is_visible()
                        assert page.locator('#language').evaluate("el => getComputedStyle(el).fontSize") == '16px'
                        for selector in ('#language', '#theme', '#share'):
                            assert page.locator(selector).bounding_box()['width'] >= 44
                        assert page.locator('.hero').bounding_box()['height'] <= 125
                        assert page.locator('.app-card').first.bounding_box()['y'] < 540, (width, lang, theme)
                        for selector in ('#language', '#theme', '#share', '#sort', '.favorite',
                                         '[data-status-filter]', '[data-filter]:visible'):
                            for element in page.locator(selector).all():
                                assert element.bounding_box()['height'] >= 44, (width, lang, selector)
                        assert page.locator('#search').evaluate("el => getComputedStyle(el).fontSize") == '16px'
                        assert page.locator('#filters').evaluate('el => el.scrollWidth > el.clientWidth')
                        assert page.locator('.app-card').first.bounding_box()['width'] >= width - 28
                        assert page.locator('.app-name').evaluate_all(
                            'els => els.every(el => el.scrollWidth <= el.clientWidth + 1)')
                    else:
                        assert page.locator('.hero p').is_visible()
                        assert page.locator('.share-label').is_visible()
                    if (width, lang, theme) == (1440, 'ko', 'dark'):
                        page.locator('#language').focus()
                        assert page.locator('.language-control').evaluate(
                            "el => getComputedStyle(el).outlineStyle === 'solid'")
                        page.locator('#language').press('ArrowDown')
                        assert page.locator('#language-flag').text_content() == '🇺🇸'
                        page.locator('#language').press('ArrowUp')
                        assert page.locator('#language-flag').text_content() == '🇰🇷'
                        page.locator('#share').click()
                        assert page.locator('#share-dialog').is_visible()
                        page.locator('#close-share').click()
                    if args.screenshot and (width, lang, theme) == (393, 'ko', 'dark'):
                        page.evaluate('window.scrollTo(0,0)')
                        page.screenshot(path=str(args.screenshot))
                    if (width, lang, theme) == (393, 'ko', 'dark'):
                        page.locator('[data-status-filter="installed"]').click()
                        assert page.locator('.app-card:visible').count() == 4  # includes needs-attention app
                        page.locator('[data-status-filter="uninstalled"]').click()
                        assert page.locator('.app-card:visible').count() == 3
                        page.locator('[data-status-filter="all"]').click()
                        page.locator('[data-filter="network"]').click()
                        assert page.locator('.app-card:visible').count() == 1
                        page.locator('[data-filter="all"]').click()
                        page.locator('#search').fill('ArcDrop')
                        assert page.locator('.app-card:visible').count() == 1
                        page.locator('#search').fill('')
                        page.locator('.favorite').first.click()
                        page.locator('[data-filter="favorite"]').click()
                        assert page.locator('.app-card:visible').count() == 1
                        page.locator('[data-filter="all"]').click()
                        page.locator('#share').click()
                        assert page.locator('#share-dialog').is_visible()
                        page.locator('#close-share').click()
                    count += 1
                    print(f"PASS: {width}px {lang} {theme}", flush=True)
                    page.close()
        browser.close()
    print(f'PASS: {count} viewport/language/theme combinations')


if __name__ == '__main__':
    main()
