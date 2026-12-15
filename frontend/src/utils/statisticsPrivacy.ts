import type { SafeShieldStatistics } from '../types/safeshield';

// This version identifies the actual disclosure rendered by this frontend.
// Never send an unknown backend version with older disclosure text.
export const STATISTICS_DISCLOSURE_VERSION = 2;

type PrivacyState = Pick<SafeShieldStatistics,
  'enabled' | 'privacyPolicyVersion' | 'consentVersion' | 'cloudSyncStatus' |
  'cloudEnabled' | 'cloudNamesEnabled' | 'cloudClients'>;

export function supportsStatisticsPrivacy(data: PrivacyState): boolean {
  return data.privacyPolicyVersion === STATISTICS_DISCLOSURE_VERSION;
}

export function needsStatisticsConsent(data: PrivacyState): boolean {
  return data.privacyPolicyVersion > 0 && (
    data.consentVersion !== data.privacyPolicyVersion || data.cloudSyncStatus === 'reconsent'
  );
}

export function statisticsPrivacyDraft(data: PrivacyState) {
  const current = supportsStatisticsPrivacy(data) && data.consentVersion === data.privacyPolicyVersion;
  const local = current && data.enabled;
  const cloud = local && data.cloudEnabled && data.cloudSyncStatus !== 'reconsent';
  return {
    local,
    cloud,
    names: cloud && data.cloudNamesEnabled,
    clients: cloud ? [...data.cloudClients] : [],
  };
}

export const MAX_STATISTICS_CLIENTS = 128;

export function statisticsClientMac(value: string): string | null {
  const mac = value.toLowerCase();
  return /^[0-9a-f]{2}(:[0-9a-f]{2}){5}$/.test(mac) ? mac : null;
}

export function statisticsClientScopeKey(data: PrivacyState): string {
  const draft = statisticsPrivacyDraft(data);
  return JSON.stringify([data.privacyPolicyVersion, data.consentVersion,
    draft.local, draft.cloud, draft.names, [...draft.clients].sort()]);
}

export function canEditStatisticsClients(data: PrivacyState): boolean {
  return !needsStatisticsConsent(data) && statisticsPrivacyDraft(data).cloud;
}

export function toggleStatisticsClient(clients: string[], value: string, allowed: boolean): string[] {
  const mac = statisticsClientMac(value);
  if (!mac) return clients;
  if (!allowed) return clients.filter(client => client !== mac);
  if (clients.includes(mac) || clients.length >= MAX_STATISTICS_CLIENTS) return clients;
  return [...clients, mac];
}
