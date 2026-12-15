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
