import assert from 'node:assert/strict';
import { test } from 'node:test';
import { needsStatisticsConsent, statisticsPrivacyDraft, supportsStatisticsPrivacy, STATISTICS_DISCLOSURE_VERSION } from '../../frontend/src/utils/statisticsPrivacy.ts';

const version = STATISTICS_DISCLOSURE_VERSION;
const client = '00:11:22:33:44:55';
const state = (overrides = {}) => ({
  enabled: false, privacyPolicyVersion: version, consentVersion: 0,
  cloudSyncStatus: 'off', cloudEnabled: false, cloudNamesEnabled: false, cloudClients: [],
  ...overrides,
});
const off = { local: false, cloud: false, names: false, clients: [] };

test('initial consent is optional and all settings start unchecked', () => {
  assert.equal(needsStatisticsConsent(state()), true);
  assert.deepEqual(statisticsPrivacyDraft(state()), off);
});

test('explicit refusal does not trigger an automatic prompt on later visits', () => {
  const refused = state({ consentVersion: version });
  assert.equal(needsStatisticsConsent(refused), false);
  assert.deepEqual(statisticsPrivacyDraft(refused), off);
  assert.equal(supportsStatisticsPrivacy(refused), true);
});

test('editing existing consent preserves choices without sharing the client array', () => {
  const current = state({ consentVersion: version, enabled: true, cloudEnabled: true, cloudNamesEnabled: true, cloudClients: [client], cloudSyncStatus: 'synced' });
  assert.equal(needsStatisticsConsent(current), false);
  const draft = statisticsPrivacyDraft(current);
  assert.deepEqual(draft, { local: true, cloud: true, names: true, clients: [client] });
  draft.clients.pop();
  assert.deepEqual(current.cloudClients, [client]);
});

test('server reconsent clears cloud choices without removing valid local consent', () => {
  const revoked = state({ consentVersion: version, enabled: true, cloudEnabled: true, cloudNamesEnabled: true, cloudClients: [client], cloudSyncStatus: 'reconsent' });
  assert.equal(needsStatisticsConsent(revoked), true);
  assert.deepEqual(statisticsPrivacyDraft(revoked), { ...off, local: true });
});

test('outdated consent cannot preselect settings under the current disclosure', () => {
  const stale = state({ consentVersion: version - 1, enabled: true, cloudEnabled: true, cloudNamesEnabled: true, cloudClients: [client] });
  assert.equal(needsStatisticsConsent(stale), true);
  assert.deepEqual(statisticsPrivacyDraft(stale), off);
});

test('unsupported future policy is detected and never accepted using older copy', () => {
  const future = state({ privacyPolicyVersion: version + 1, consentVersion: version, enabled: true });
  assert.equal(needsStatisticsConsent(future), true);
  assert.equal(supportsStatisticsPrivacy(future), false);
  assert.deepEqual(statisticsPrivacyDraft(future), off);
  assert.equal(supportsStatisticsPrivacy(state({ privacyPolicyVersion: 0 })), false);
});

test('disabled local or cloud scope cannot preselect dependent options', () => {
  const inconsistent = state({ consentVersion: version, cloudEnabled: true, cloudNamesEnabled: true, cloudClients: [client] });
  assert.deepEqual(statisticsPrivacyDraft(inconsistent), off);
  assert.deepEqual(statisticsPrivacyDraft({ ...inconsistent, enabled: true, cloudEnabled: false }), { ...off, local: true });
});

test('pending server synchronization does not demand repeated consent', () => {
  const pending = state({ consentVersion: version, enabled: true, cloudEnabled: true, cloudSyncStatus: 'pending' });
  assert.equal(needsStatisticsConsent(pending), false);
  assert.equal(statisticsPrivacyDraft(pending).cloud, true);
});
