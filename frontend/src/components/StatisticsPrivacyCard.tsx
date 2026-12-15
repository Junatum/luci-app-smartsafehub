import { useEffect, useState } from 'preact/hooks';
import { setSafeShieldStatisticsPrivacy } from '../api/safeshield';
import type { SafeShieldStatistics } from '../types/safeshield';

export function StatisticsPrivacyCard({ data, refresh, disabled }: {
  data: SafeShieldStatistics;
  refresh: () => Promise<unknown>;
  disabled: boolean;
}) {
  const [local, setLocal] = useState(data.enabled);
  const [cloud, setCloud] = useState(data.cloudEnabled && data.cloudSyncStatus !== 'reconsent');
  const [names, setNames] = useState(data.cloudNamesEnabled && data.cloudSyncStatus !== 'reconsent');
  const [clients, setClients] = useState(data.cloudSyncStatus === 'reconsent' ? [] : data.cloudClients);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  useEffect(() => {
    setLocal(data.enabled);
    setCloud(data.cloudEnabled && data.cloudSyncStatus !== 'reconsent');
    setNames(data.cloudNamesEnabled && data.cloudSyncStatus !== 'reconsent');
    setClients(data.cloudSyncStatus === 'reconsent' ? [] : data.cloudClients);
  }, [data.enabled, data.cloudEnabled, data.cloudNamesEnabled, data.cloudClients.join(","), data.consentVersion, data.cloudSyncStatus]);

  async function save(nextLocal: boolean, nextCloud: boolean, nextNames = false, nextClients: string[] = []) {
    setBusy(true);
    setMessage('');
    try {
      await setSafeShieldStatisticsPrivacy(nextLocal, nextCloud, nextNames, nextClients);
      setLocal(nextLocal);
      setCloud(nextCloud);
      setNames(nextNames);
      setClients(nextClients);
      await refresh();
      setMessage('통계 개인정보 설정을 저장했습니다. 클라우드 동의 변경은 서버 연결 시 반영됩니다.');
    } catch {
      await refresh().catch(() => undefined);
      setMessage('설정 적용을 확인하지 못했습니다. 다시 시도해 주세요.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <section aria-label="네트워크 보호 통계 개인정보 설정" class="mb-5 rounded-2xl border border-slate-200 bg-white p-5 shadow-sm sm:p-6">
      <h2 class="m-0 text-lg font-black text-slate-950">네트워크 보호 통계 개인정보 설정</h2>
      <p class="mt-2 text-sm leading-6 text-slate-600">선택하지 않아도 인터넷 연결과 DNS 차단은 정상적으로 이용할 수 있습니다. 모든 항목은 선택 사항입니다. 동의 안내 버전이 변경되면 다시 선택해야 합니다.</p>
      {data.cloudSyncStatus === 'reconsent' && <p role="status" class="rounded-lg bg-amber-50 p-3 text-sm text-amber-900">서버의 동의 상태가 변경되었습니다. 클라우드 통계를 다시 사용하려면 아래 항목을 확인하고 저장해 주세요.</p>}
      {data.cloudSyncStatus === 'pending' && <p role="status" class="text-sm text-slate-600">클라우드 동의를 서버에 전달하고 있습니다. 확인되기 전에는 통계가 전송되지 않습니다.</p>}
      <fieldset disabled={busy || disabled} class="m-0 grid gap-3 border-0 p-0">
        <label class="flex items-start gap-3 rounded-xl border border-slate-200 p-3">
          <input type="checkbox" checked={local} onChange={(e) => { setLocal(e.currentTarget.checked); if (!e.currentTarget.checked) { setCloud(false); setNames(false); setClients([]); } }} />
          <span class="text-sm leading-6"><strong>공유기 내부 통계 수집 (선택)</strong><br />DNS 요청·차단 건수, 기기 이름, MAC·IP 주소 및 DHCP 식별정보를 공유기 내부에 최대 7일 보관합니다. 일반적으로 60초마다 수집합니다. 끄면 로컬 통계 기록이 삭제됩니다.</span>
        </label>
        <label class="flex items-start gap-3 rounded-xl border border-slate-200 p-3">
          <input type="checkbox" disabled={!local} checked={cloud} onChange={(e) => { setCloud(e.currentTarget.checked); if (!e.currentTarget.checked) { setNames(false); setClients([]); } }} />
          <span class="text-sm leading-6"><strong>클라우드 보호 통계 전송 (선택)</strong><br />최초 동의를 위해 등록된 공유기가 서버에 연결되어 있어야 합니다. 공유기 전체의 시간대별 DNS 요청·차단 건수와 통계 생성 시각을 약 30분마다 SmartSafeHub 서버로 전송합니다. 등록된 공유기 및 계정과 연결되어 처리되며 서버는 접속 IP도 처리합니다. 통계 보관 기준은 Free 7일, Pro 30일입니다. 선택한 기기는 임의 식별자와 시간대별 DNS 요청·차단 건수도 전송합니다. 연결 기기의 원본 MAC·IP 주소, DHCP 식별정보 및 개별 DNS 질의 도메인은 전송하지 않습니다. 동의 이후 새로 시작된 시간대만 전송하므로 첫 전송은 늦어질 수 있습니다.</span>
        </label>
        <label class="flex items-start gap-3 rounded-xl border border-slate-200 p-3">
          <input type="checkbox" disabled={!local || !cloud} checked={names} onChange={(e) => setNames(e.currentTarget.checked)} />
          <span class="text-sm leading-6"><strong>클라우드에 자동 확인된 기기 이름 표시 (선택)</strong><br />아래에서 선택한 기기의 실제 호스트명을 전송합니다. 이름에 개인정보가 포함될 수 있습니다. IP 주소나 MAC 주소로 보이는 이름은 전송하지 않습니다.</span>
        </label>
        {local && cloud && <div class="rounded-xl border border-slate-200 p-3 text-sm">
          <strong>기기별 상세 통계 전송 대상 (선택)</strong>
          <p class="mt-1 text-xs leading-5 text-slate-600">본인의 기기 또는 해당 이용자의 동의 등 적법한 처리 근거가 확보된 기기만 선택하세요. 가족·방문자 및 신규 기기는 자동으로 선택되지 않습니다. 먼저 로컬 통계를 활성화해야 기기 목록이 나타납니다.</p>
          {[...new Set([...data.devices.filter(d => d.identified && /^[0-9a-f]{2}(:[0-9a-f]{2}){5}$/i.test(d.mac)).map(d => d.mac.toLowerCase()), ...clients])].map(mac => {
            const device = data.devices.find(d => d.mac.toLowerCase() === mac);
            return <label key={mac} class="flex items-center gap-2 py-2">
              <input type="checkbox" checked={clients.includes(mac)} disabled={!clients.includes(mac) && clients.length >= 128} onChange={e => { const checked = e.currentTarget.checked; setClients(old => checked ? [...old, mac] : old.filter(v => v !== mac)); }} />
              <span>{device?.hostname || device?.ip || '최근 미확인 기기'} <small class="text-slate-500">{mac}</small></span>
            </label>;
          })}
          {!data.devices.length && !clients.length && <p>확인된 기기가 없습니다. 로컬 통계 저장 후 다시 확인하세요.</p>}
        </div>}
      </fieldset>
      <p class="mt-3 text-xs leading-5 text-slate-600">SafeShield 화면에서 언제든지 전송을 중지하거나 수집 동의를 철회할 수 있습니다. 전송을 끄면 대기 중인 전송 데이터가 삭제됩니다. 이미 서버에 전송된 정보는 개인정보 처리방침 페이지에서 직접 삭제하거나 고객지원에 요청할 수 있습니다. 진행 중인 요청은 완료될 수 있습니다. 기기별 전송 대상을 제외하거나 이름 표시를 끄면 동의 변경이 서버에 전달된 후 해당 기록을 정리합니다. 클라우드 전송을 끄면 서버에 철회가 전달된 후 기존 클라우드 보호 통계가 삭제됩니다. 인터넷 연결이 없으면 변경 이력을 공유기에 저장한 뒤 재연결 시 전달합니다. 회사는 클라우드 동의 문안 버전, 동의·변경·철회 시각과 선택 범위의 검증값을 기록하고 수신 후 1년간 변경 이력을 보관합니다. 현재 동의 상태는 연결 및 처리에 필요한 기간 동안 유지합니다. 공유기 이용자에게 통계 수집 사실을 알려 주세요.</p>
      <div class="flex flex-wrap gap-3"><a class="text-sm font-bold text-teal-700 underline" href="https://www.smartsafehub.com/privacy" target="_blank" rel="noopener noreferrer">개인정보 처리방침 · 서버 통계 삭제</a><a class="text-sm font-bold text-teal-700 underline" href="https://www.smartsafehub.com/terms" target="_blank" rel="noopener noreferrer">이용약관</a></div>
      <div class="mt-4 flex flex-wrap gap-2">
        <button class="rounded-xl bg-teal-700 px-4 py-2 text-sm font-bold text-white" type="button" disabled={busy || disabled} onClick={() => void save(local, cloud, names, clients)}>선택한 설정 저장</button>
        <button class="rounded-xl border border-slate-300 px-4 py-2 text-sm font-bold text-slate-700" type="button" disabled={busy || disabled} onClick={() => void save(false, false)}>모두 사용하지 않기</button>
      </div>
      {message && <p role="status" class="mt-3 mb-0 text-sm text-slate-600">{message}</p>}
    </section>
  );
}
