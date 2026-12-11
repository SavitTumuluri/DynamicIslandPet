import { sign } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';

const buildNumber = process.env.BUILD_NUMBER;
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

for (let attempt = 0; attempt < 55; attempt++) {
  const result = await readApple('builds', {
    'filter[app]': appId, 'filter[version]': buildNumber,
    include: 'buildBetaDetail,preReleaseVersion,betaGroups'
  });
  const build = result.data.find(item => result.included?.some(resource =>
    resource.type === 'preReleaseVersions' && resource.attributes.version === '1.0' &&
    resource.id === item.relationships.preReleaseVersion.data?.id));
  const detail = result.included?.find(resource => resource.type === 'buildBetaDetails' &&
    resource.id === build?.relationships.buildBetaDetail.data?.id);
  const state = build?.attributes.processingState;
  const internal = detail?.attributes.internalBuildState;
  console.log('Build ' + buildNumber + ': ' + (state || 'awaiting processing') + ', ' + (internal || 'awaiting beta status'));
  if (state === 'FAILED' || state === 'INVALID' || internal === 'PROCESSING_EXCEPTION') {
    throw new Error('Apple reported a processing failure.');
  }
  if (state === 'VALID' && internal && internal !== 'PROCESSING') {
    console.log('Assigned tester groups: ' + (build.relationships.betaGroups.data?.length ?? 0));
    process.exit(0);
  }
  await delay(30000);
}
throw new Error('Apple is still processing this build; check the same build number again later.');
