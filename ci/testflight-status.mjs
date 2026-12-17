import { sign } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

const buildNumber = process.env.BUILD_NUMBER;
const appStore = process.env.DISTRIBUTION === 'app-store';
const version = '1.0';
if (!/^\d+$/.test(buildNumber)) throw new Error('Enter a numeric TestFlight build number.');

function encode(object) {
  return Buffer.from(JSON.stringify(object)).toString('base64url');
}

async function readApple(resource, filters) {
  const now = Math.floor(Date.now() / 1000);
  const header = encode({ alg: 'ES256', kid: process.env.ASC_KEY_ID, typ: 'JWT' });
  const claims = encode({ iss: process.env.ASC_ISSUER_ID, iat: now, exp: now + 120, aud: 'appstoreconnect-v1' });
  const payload = header + '.' + claims;
  const signature = sign('sha256', Buffer.from(payload), {
    key: process.env.ASC_PRIVATE_KEY, dsaEncoding: 'ieee-p1363'
  }).toString('base64url');
  const url = new URL(resource, 'https://api.appstoreconnect.apple.com/v1/');
  url.search = new URLSearchParams(filters);
  const response = await fetch(url, {
    headers: { Authorization: 'Bearer ' + payload + '.' + signature },
    signal: AbortSignal.timeout(30000)
  });
  if (!response.ok) throw new Error('Apple returned HTTP ' + response.status + ' while checking ' + resource);
  return response.json();
}

const apps = await readApple('apps', { 'filter[bundleId]': 'com.swarittumuluri.spriteisland' });
if (apps.data.length !== 1) throw new Error('Sprite Island was not found for this team.');
const appId = apps.data[0].id;
console.log('TestFlight: https://appstoreconnect.apple.com/apps/' + appId + '/testflight/ios');

// Check only the primary locale. Never log the listing text, URLs or API responses.
const primaryLocale = apps.data[0].attributes?.primaryLocale;
const present = value => value === undefined ? 'unknown' : value?.trim() ? 'present' : 'missing';

async function checkAppInfo() {
  const infos = await readApple(`apps/${appId}/appInfos`, {
    include: 'appInfoLocalizations', 'limit[appInfoLocalizations]': 50,
    'fields[appInfoLocalizations]': 'locale,privacyPolicyUrl'
  });
  // Live and draft app information may coexist.
  for (const info of infos.data) {
    const ids = info.relationships.appInfoLocalizations.data;
    const local = infos.included?.find(item => item.attributes.locale === primaryLocale &&
      ids.some(ref => ref.id === item.id));
    const { state, appStoreState, appStoreAgeRating } = info.attributes;
    console.log(`App info ${state ?? appStoreState}: age rating=${appStoreAgeRating ?? 'unset'}, primary privacy URL=${present(local?.attributes.privacyPolicyUrl)}`);
  }
}

async function checkVersion() {
  const versions = await readApple(`apps/${appId}/appStoreVersions`, {
    'filter[platform]': 'IOS', 'filter[versionString]': version,
    include: 'appStoreVersionLocalizations', 'limit[appStoreVersionLocalizations]': 50,
    'fields[appStoreVersionLocalizations]': 'locale,description,supportUrl,keywords'
  });
  if (!versions.data.length) return console.log(`No iOS App Store version record found for ${version}.`);
  const { id, attributes } = versions.data[0];
  console.log(`iOS ${version} (${id}): ${attributes.appVersionState ?? attributes.appStoreState}, copyright=${present(attributes.copyright)}`);
  const local = versions.included?.find(item => item.attributes.locale === primaryLocale);
  if (!local) return console.log('Primary version localization unavailable.');
  const { description, supportUrl, keywords } = local.attributes;
  console.log(`Primary listing: description=${present(description)}, support URL=${present(supportUrl)}, keywords=${present(keywords)}`);
  const screenshots = await readApple(`appStoreVersionLocalizations/${local.id}/placements`, {
    'filter[placementType]': 'APP_SCREENSHOT', limit: 1
  });
  console.log('Primary screenshot placements: ' + (screenshots.meta?.paging?.total ?? 'unknown'));
}

for (let attempt = 0; attempt < 55; attempt++) {
  const result = await readApple('builds', {
    'filter[app]': appId, 'filter[version]': buildNumber, 'filter[preReleaseVersion.platform]': 'IOS',
    include: 'buildBetaDetail,preReleaseVersion,betaGroups'
  });
  const build = result.data.find(item => result.included?.some(resource =>
    resource.type === 'preReleaseVersions' && resource.attributes.version === version &&
    resource.id === item.relationships.preReleaseVersion.data?.id));
  const detail = result.included?.find(resource => resource.type === 'buildBetaDetails' &&
    resource.id === build?.relationships.buildBetaDetail.data?.id);
  const state = build?.attributes.processingState;
  const internal = detail?.attributes.internalBuildState;
  console.log('Build ' + buildNumber + ': ' + (state || 'awaiting processing') + ', ' + (internal || 'awaiting beta status'));
  if (state === 'FAILED' || state === 'INVALID' || internal === 'PROCESSING_EXCEPTION') {
    throw new Error('Apple reported a processing failure.');
  }
  if (state === 'VALID' && (appStore || (internal && internal !== 'PROCESSING'))) {
    const audience = build.attributes.buildAudienceType;
    console.log('Build audience: ' + (audience ?? 'unknown'));
    console.log('Assigned tester groups: ' + (build.relationships.betaGroups.data?.length ?? 0));
    if (appStore) {
      if (audience !== 'APP_STORE_ELIGIBLE') throw new Error('Apple did not confirm App Store eligibility.');
      await Promise.all([
        checkAppInfo().catch(() => console.warn('App information unavailable.')),
        checkVersion().catch(() => console.warn('Version or screenshot information unavailable.'))
      ]);
    }
    process.exit(0);
  }
  await delay(30000);
}
throw new Error('Apple is still processing this build; check the same build number again later.');
